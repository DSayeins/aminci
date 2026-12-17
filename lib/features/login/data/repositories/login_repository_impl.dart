import 'package:dartz/dartz.dart';

import 'package:aminci/core/error/error_mapper.dart';
import 'package:aminci/core/error/exceptions.dart';
import 'package:aminci/core/error/failures.dart';
import 'package:aminci/core/models/user.dart';
import 'package:aminci/core/utils/password_hasher.dart';
import 'package:aminci/features/login/data/datasource/login_local_datasource.dart';
import 'package:aminci/features/login/domain/repository/login_repository.dart';

/// Implémentation sqflite de [LoginRepository].
///
/// Vérification du mot de passe déléguée à [PasswordHasher]. Seuls un
/// utilisateur inconnu ou un mauvais mot de passe donnent une [AuthFailure] ;
/// une erreur de base remonte en [StorageFailure] via [ErrorMapper].
class LoginRepositoryImpl implements LoginRepository {
  final LoginLocalDatasource _datasource;

  const LoginRepositoryImpl(this._datasource);

  @override
  Future<Either<Failure, User>> login({required String username, required String password}) {
    return ErrorMapper.guard(() async {
      final row = await _datasource.findUserByUsername(username);

      if (row == null || !PasswordHasher.verify(password, row['password'] as String)) {
        throw const AuthException('Identifiants incorrects');
      }

      await _datasource.createSession(row['id'] as int);

      return User.fromMap(row);
    });
  }
}
