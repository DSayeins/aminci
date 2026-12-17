import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:aminci/core/error/failures.dart';
import 'package:aminci/core/mikrotik/mikrotik_exception.dart';
import 'package:aminci/core/models/router.dart';
import 'package:aminci/features/routers/data/datasources/router_local_datasource.dart';
import 'package:aminci/features/routers/data/datasources/router_remote_datasource.dart';
import 'package:aminci/features/routers/data/repositories/routers_repository_impl.dart';

/// Table `routers` — DDL recopié de `DatabaseHelper._onCreate` (v16), à
/// garder synchronisé.
Future<Database> _openRoutersDatabase() async {
  sqfliteFfiInit();
  final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
  await db.execute('''
    CREATE TABLE routers (
      id               INTEGER PRIMARY KEY AUTOINCREMENT,
      name             TEXT    NOT NULL,
      ip               TEXT    NOT NULL,
      port             INTEGER NOT NULL DEFAULT 8728,
      username         TEXT    NOT NULL,
      password         TEXT    NOT NULL,
      ros_version      TEXT    NOT NULL DEFAULT 'v7',
      use_https        INTEGER NOT NULL DEFAULT 0,
      cert_fingerprint TEXT,
      created_at       INTEGER NOT NULL DEFAULT (strftime('%s', 'now'))
    )
  ''');
  return db;
}

final _relevee = 'cd' * 32;

/// Remplace uniquement le réseau : compte les appels et renvoie une empreinte
/// fixe (ou lève l'erreur fournie).
class _FakeRemote implements RouterRemoteDatasource {
  _FakeRemote({this.error});

  final Exception? error;
  int calls = 0;

  @override
  Future<({String identity, String? fingerprint})> identify(MikroTikRouter router) async {
    calls++;
    if (error != null) throw error!;
    return (identity: 'R', fingerprint: router.useHttps ? _relevee : null);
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
    repository = RoutersRepositoryImpl(RouterLocalDatasourceImpl(db), remote);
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
    repository = RoutersRepositoryImpl(RouterLocalDatasourceImpl(db), remote);

    final result = await repository.create(_router);

    expect(result.fold((f) => f, (_) => null), isA<MikroTikFailure>());
    expect(await db.query('routers'), isEmpty);
  });
}
