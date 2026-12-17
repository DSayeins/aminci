import 'package:aminci/core/security/secret_cipher.dart';

/// Chiffrement factice et lisible pour les tests : `fake:` + clair.
/// [failing] simule une valeur indéchiffrable (autre compte Windows).
class FakeSecretCipher implements SecretCipher {
  const FakeSecretCipher({this.failing = false});

  final bool failing;

  @override
  String protect(String plain) => 'fake:$plain';

  @override
  bool isProtected(String stored) => stored.startsWith('fake:');

  @override
  String? unprotect(String stored) => failing || !isProtected(stored) ? null : stored.substring(5);
}
