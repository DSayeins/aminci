import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:aminci/core/database/database_helper.dart';
import 'package:aminci/core/enum/user_role.dart';
import 'package:aminci/core/models/router.dart';
import 'package:aminci/core/models/user.dart';
import 'package:aminci/features/setup/data/datasources/setup_local_datasource.dart';

import '../../../helpers/fake_secret_cipher.dart';

void main() {
  test('setup stocke le mot de passe chiffré', () async {
    sqfliteFfiInit();
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(version: 16, onCreate: DatabaseHelper.createSchema),
    );
    addTearDown(db.close);

    await SetupLocalDatasourceImpl(db, const FakeSecretCipher()).create(
      user: const User(id: 0, username: 'admin', password: 'hash', role: UserRole.admin),
      router: const MikroTikRouter(id: 0, name: 'Site', ip: '1.1.1.1', port: 80, username: 'admin', password: 'pw'),
    );

    expect((await db.query('routers')).single['password'], 'fake:pw');
  });
}
