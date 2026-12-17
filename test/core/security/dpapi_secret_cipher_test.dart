import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:aminci/core/security/dpapi_secret_cipher.dart';

void main() {
  const cipher = DpapiSecretCipher();

  test('aller-retour', () {
    expect(cipher.unprotect(cipher.protect('s3cr3t')), 's3cr3t');
  });

  test('aller-retour mot de passe vide', () {
    expect(cipher.unprotect(cipher.protect('')), '');
  });

  test('aller-retour accents et emoji', () {
    expect(cipher.unprotect(cipher.protect('pässwörd✓🔑')), 'pässwörd✓🔑');
  });

  test('format dpapi: + base64, sans le clair', () {
    final stored = cipher.protect('s3cr3t');

    expect(stored, startsWith('dpapi:'));
    expect(stored, isNot(contains('s3cr3t')));
    expect(() => base64.decode(stored.substring(6)), returnsNormally);
  });

  test('valeur corrompue → null', () {
    expect(cipher.unprotect('dpapi:AAAA'), isNull);
  });

  test('base64 invalide → null', () {
    expect(cipher.unprotect('dpapi:%%%'), isNull);
  });

  test('isProtected', () {
    expect(cipher.isProtected(cipher.protect('x')), isTrue);
    expect(cipher.isProtected('clair'), isFalse);
  });
}
