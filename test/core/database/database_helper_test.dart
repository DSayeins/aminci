import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:aminci/core/database/database_helper.dart';

Future<List<String>> _routerColumns(Database db) async =>
    [for (final c in await db.rawQuery('PRAGMA table_info(routers)')) c['name'] as String]..sort();

void main() {
  setUpAll(sqfliteFfiInit);

  test('migration 15 → 16 : routeurs existants en HTTP sans empreinte, schéma identique à une base neuve', () async {
    final upgraded = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    addTearDown(upgraded.close);
    // Table `routers` telle qu'en v15.
    await upgraded.execute('''
      CREATE TABLE routers (
        id          INTEGER PRIMARY KEY AUTOINCREMENT,
        name        TEXT    NOT NULL,
        ip          TEXT    NOT NULL,
        port        INTEGER NOT NULL DEFAULT 8728,
        username    TEXT    NOT NULL,
        password    TEXT    NOT NULL,
        ros_version TEXT    NOT NULL DEFAULT 'v7',
        created_at  INTEGER NOT NULL DEFAULT (strftime('%s', 'now'))
      )
    ''');
    await upgraded.insert('routers', {'name': 'R', 'ip': '1.1.1.1', 'port': 80, 'username': 'a', 'password': 'p'});

    await DatabaseHelper.upgradeSchema(upgraded, 15, 16);

    final row = (await upgraded.query('routers')).single;
    expect(row['use_https'], 0);
    expect(row['cert_fingerprint'], isNull);

    final fresh = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(version: 16, onCreate: DatabaseHelper.createSchema),
    );
    addTearDown(fresh.close);
    expect(await _routerColumns(upgraded), await _routerColumns(fresh));
  });
}
