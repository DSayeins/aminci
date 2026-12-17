/// Chiffrement réversible d'un secret à stocker (ex. mot de passe routeur,
/// nécessaire en clair pour le Basic Auth — donc chiffré, pas haché).
abstract interface class SecretCipher {
  /// Chiffre [plain] en une valeur stockable (texte).
  String protect(String plain);

  /// Déchiffre une valeur produite par [protect] ; `null` si elle est
  /// indéchiffrable (autre compte Windows, autre PC, valeur corrompue).
  String? unprotect(String stored);

  /// Vrai si [stored] porte la marque de ce chiffrement (sinon : valeur
  /// historique en clair).
  bool isProtected(String stored);
}
