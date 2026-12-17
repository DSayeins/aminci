import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:aminci/core/error/failures.dart';
import 'package:aminci/core/utils/password_hasher.dart';
import 'package:aminci/features/login/data/datasource/login_local_datasource.dart';
import 'package:aminci/features/login/data/repositories/login_repository_impl.dart';

/// Tables `users` et `active_session` — DDL recopié de
/// `DatabaseHelper._onCreate`, à garder synchronisé.
Future<Database> _openLoginDatabase() async {
  sqfliteFfiInit();
  final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
  await db.execute('''
    CREATE TABLE users (
      id            INTEGER PRIMARY KEY AUTOINCREMENT,
      name          TEXT    NOT NULL DEFAULT '',
      username      TEXT    NOT NULL UNIQUE,
      password      TEXT    NOT NULL,
      role          TEXT    NOT NULL CHECK(role IN ('admin', 'operator')),
      created_at    INTEGER NOT NULL DEFAULT (strftime('%s', 'now'))
    )
  ''');
  await db.execute('''
    CREATE TABLE active_session (
      id         INTEGER PRIMARY KEY CHECK(id = 1),
      user_id    INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      created_at INTEGER NOT NULL DEFAULT (strftime('%s', 'now')),
      expires_at INTEGER NOT NULL DEFAULT (strftime('%s', 'now') + 86400)
    )
  ''');
  return db;
}

void main() {
  late Database db;
  late LoginRepositoryImpl repository;

  setUp(() async {
    db = await _openLoginDatabase();
    await db.insert('users', {'username': 'admin', 'password': PasswordHasher.hash('secret'), 'role': 'admin'});
    repository = LoginRepositoryImpl(LoginLocalDatasource(db));
  });

  tearDown(() async {
    if (db.isOpen) await db.close();
  });

  test('utilisateur inconnu → AuthFailure', () async {
    final result = await repository.login(username: 'nobody', password: 'secret');

    expect(result.fold((f) => f, (_) => null), isA<AuthFailure>());
  });

  test('mauvais mot de passe → AuthFailure', () async {
    final result = await repository.login(username: 'admin', password: 'wrong');

    expect(result.fold((f) => f, (_) => null), isA<AuthFailure>());
  });

  test('identifiants valides → utilisateur et session active créée', () async {
    final result = await repository.login(username: 'admin', password: 'secret');

    expect(result.fold((_) => null, (u) => u.username), 'admin');
    final sessions = await db.query('active_session');
    expect(sessions, hasLength(1));
  });

  test("base inaccessible → StorageFailure, pas un message d'identifiants", () async {
    await db.close();

    final result = await repository.login(username: 'admin', password: 'secret');

    final failure = result.fold((f) => f, (_) => null);
    expect(failure, isA<StorageFailure>());
    expect(failure!.message, isNot('Identifiants incorrects'));
  });
}
