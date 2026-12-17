import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:aminci/core/database/database_helper.dart';
import 'package:aminci/core/models/router.dart';
import 'package:aminci/features/routers/data/datasources/router_local_datasource.dart';

import '../../../helpers/fake_secret_cipher.dart';

const _router = MikroTikRouter(id: 0, name: 'Site', ip: '192.168.88.1', port: 80, username: 'admin', password: 's3cr3t');

void main() {
  late Database db;

  setUp(() async {
    sqfliteFfiInit();
    db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(version: 16, onCreate: DatabaseHelper.createSchema),
    );
  });

  tearDown(() => db.close());

  Future<String> rawPassword() async => (await db.query('routers')).single['password'] as String;

  test('addRouter stocke le mot de passe chiffré, getRouters le rend en clair', () async {
    final datasource = RouterLocalDatasourceImpl(db, const FakeSecretCipher());

    final saved = await datasource.addRouter(_router);

    expect(saved.password, 's3cr3t');
    expect(await rawPassword(), 'fake:s3cr3t');
    expect((await datasource.getRouters()).single.password, 's3cr3t');
  });

  test('updateRouter stocke le mot de passe chiffré', () async {
    final datasource = RouterLocalDatasourceImpl(db, const FakeSecretCipher());
    final saved = await datasource.addRouter(_router);

    await datasource.updateRouter(saved.copyWith(password: 'n0uveau'));

    expect(await rawPassword(), 'fake:n0uveau');
  });

  test('indéchiffrable → mot de passe vide', () async {
    await db.insert('routers', {..._router.toMap(), 'password': 'fake:x'});

    final routers = await RouterLocalDatasourceImpl(db, const FakeSecretCipher(failing: true)).getRouters();

    expect(routers.single.password, '');
  });

  test('valeur sans préfixe lue telle quelle', () async {
    await db.insert('routers', {..._router.toMap(), 'password': 'clair'});

    final routers = await RouterLocalDatasourceImpl(db, const FakeSecretCipher()).getRouters();

    expect(routers.single.password, 'clair');
  });
}
