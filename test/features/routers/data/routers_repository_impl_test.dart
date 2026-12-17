import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:aminci/core/database/database_helper.dart';
import 'package:aminci/core/error/failures.dart';
import 'package:aminci/core/mikrotik/mikrotik_exception.dart';
import 'package:aminci/core/models/router.dart';
import 'package:aminci/features/routers/data/datasources/router_local_datasource.dart';
import 'package:aminci/features/routers/data/datasources/router_remote_datasource.dart';
import 'package:aminci/features/routers/data/repositories/routers_repository_impl.dart';

import '../../../helpers/fake_secret_cipher.dart';

/// Base en mémoire avec le vrai schéma de [DatabaseHelper].
Future<Database> _openRoutersDatabase() async {
  sqfliteFfiInit();
  return databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(version: 16, onCreate: DatabaseHelper.createSchema),
  );
}

final _relevee = 'cd' * 32;

/// Remplace uniquement le réseau : compte les appels et renvoie une empreinte
/// fixe (ou lève l'erreur fournie).
/// Datasource locale qui échoue de façon imprévue (hors StorageException).
class _BrokenLocal implements RouterLocalDatasource {
  @override
  Future<List<MikroTikRouter>> getRouters() => throw StateError('boom');
  @override
  Future<MikroTikRouter> addRouter(MikroTikRouter router) => throw StateError('boom');
  @override
  Future<MikroTikRouter> updateRouter(MikroTikRouter router) => throw StateError('boom');
  @override
  Future<void> deleteRouter(int id) => throw StateError('boom');
}

class _FakeRemote implements RouterRemoteDatasource {
  _FakeRemote({this.error, this.systemTrusted = false});

  final Exception? error;

  /// Simule un certificat reconnu par Windows : le callback n'est pas appelé,
  /// aucune empreinte n'est relevée.
  final bool systemTrusted;
  int calls = 0;

  @override
  Future<({String identity, String? fingerprint})> identify(MikroTikRouter router) async {
    calls++;
    if (error != null) throw error!;
    return (identity: 'R', fingerprint: router.useHttps && !systemTrusted ? _relevee : null);
  }
}

const _router = MikroTikRouter(id: 0, name: 'Site', ip: '192.168.88.1', port: 443, username: 'admin', password: 'x');

void main() {
  late Database db;
  late _FakeRemote remote;
  late RoutersRepositoryImpl repository;

  setUp(() async {
    db = await _openRoutersDatabase();
    remote = _FakeRemote();
    repository = RoutersRepositoryImpl(RouterLocalDatasourceImpl(db, const FakeSecretCipher()), remote);
  });

  tearDown(() => db.close());

  Future<MikroTikRouter> stored(int id) async =>
      MikroTikRouter.fromMap((await db.query('routers', where: 'id = ?', whereArgs: [id])).single);

  test("create https sans empreinte → enregistré avec l'empreinte relevée", () async {
    final result = await repository.create(_router.copyWith(useHttps: true));

    final saved = result.getOrElse(() => throw StateError('Left'));
    expect(saved.certFingerprint, _relevee);
    expect((await stored(saved.id)).certFingerprint, _relevee);
  });

  test('create http → identify appelé, empreinte null', () async {
    final result = await repository.create(_router.copyWith(port: 80));

    final saved = result.getOrElse(() => throw StateError('Left'));
    expect(remote.calls, 1);
    expect((await stored(saved.id)).certFingerprint, isNull);
  });

  test('update https sans empreinte → relève et enregistre', () async {
    final id = await db.insert('routers', _router.toMap());

    await repository.update(_router.copyWith(id: id, useHttps: true));

    expect(remote.calls, 1);
    expect((await stored(id)).certFingerprint, _relevee);
  });

  test('update https avec empreinte → aucun appel réseau, empreinte gardée', () async {
    final existing = _router.copyWith(useHttps: true, certFingerprint: 'ab' * 32);
    final id = await db.insert('routers', existing.toMap());

    await repository.update(existing.copyWith(id: id, name: 'Renommé'));

    expect(remote.calls, 0);
    final after = await stored(id);
    expect(after.name, 'Renommé');
    expect(after.certFingerprint, 'ab' * 32);
  });

  test('create : échec de identify → MikroTikFailure, rien en base', () async {
    remote = _FakeRemote(error: const MikroTikException(message: 'Connexion impossible : refus'));
    repository = RoutersRepositoryImpl(RouterLocalDatasourceImpl(db, const FakeSecretCipher()), remote);

    final result = await repository.create(_router);

    expect(result.fold((f) => f, (_) => null), isA<MikroTikFailure>());
    expect(await db.query('routers'), isEmpty);
  });

  test('certificat reconnu par Windows → valeur system, plus de relevé en modification', () async {
    remote = _FakeRemote(systemTrusted: true);
    repository = RoutersRepositoryImpl(RouterLocalDatasourceImpl(db, const FakeSecretCipher()), remote);

    final saved = (await repository.create(_router.copyWith(useHttps: true))).getOrElse(() => throw StateError('Left'));
    expect((await stored(saved.id)).certFingerprint, MikroTikRouter.systemTrustedCert);

    await repository.update((await stored(saved.id)).copyWith(name: 'Renommé'));
    expect(remote.calls, 1);
  });

  test('erreur imprévue → messages de repli explicites', () async {
    repository = RoutersRepositoryImpl(_BrokenLocal(), remote);
    String message(Either<Failure, Object?> r) => r.fold((f) => f.message, (_) => '');

    expect(message(await repository.create(_router)), "Impossible d'ajouter le routeur");
    expect(message(await repository.update(_router)), 'Impossible de modifier le routeur');
    expect(message(await repository.delete(1)), 'Impossible de supprimer le routeur');
  });
}
