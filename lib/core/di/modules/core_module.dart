import 'package:get_it/get_it.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:aminci/core/database/database_helper.dart';
import 'package:aminci/core/security/dpapi_secret_cipher.dart';
import 'package:aminci/core/security/secret_cipher.dart';

void registerCoreModule(GetIt sl) {
  sl.registerSingletonAsync<Database>(() => DatabaseHelper.instance.database);
  sl.registerLazySingleton<SecretCipher>(() => const DpapiSecretCipher());
}
