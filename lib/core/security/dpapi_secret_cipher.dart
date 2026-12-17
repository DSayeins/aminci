import 'dart:convert';
import 'dart:ffi';
import 'dart:math';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'package:aminci/core/security/secret_cipher.dart';

/// [SecretCipher] via DPAPI Windows, portée **compte utilisateur** : seule la
/// session Windows qui a chiffré peut déchiffrer. Aucune clé à stocker.
///
/// Format stocké : `dpapi:` + base64 du blob DPAPI.
class DpapiSecretCipher implements SecretCipher {
  const DpapiSecretCipher();

  static const prefix = 'dpapi:';

  /// Entropie propre à Aminci : un autre programme du même compte ne peut pas
  /// déchiffrer par un simple appel DPAPI sans la connaître.
  static final List<int> _entropy = utf8.encode('aminci.router-password.v1');

  /// Jamais de fenêtre Windows ; pas de CRYPTPROTECT_LOCAL_MACHINE (portée
  /// utilisateur).
  static const int _uiForbidden = 0x1;

  static final DynamicLibrary _crypt32 = DynamicLibrary.open('crypt32.dll');
  static final DynamicLibrary _kernel32 = DynamicLibrary.open('kernel32.dll');

  static final _CryptDart _cryptProtectData = _crypt32.lookupFunction<_CryptNative, _CryptDart>('CryptProtectData');
  static final _CryptDart _cryptUnprotectData = _crypt32.lookupFunction<_CryptNative, _CryptDart>(
    'CryptUnprotectData',
  );
  static final Pointer<Void> Function(Pointer<Void>) _localFree = _kernel32
      .lookupFunction<Pointer<Void> Function(Pointer<Void>), Pointer<Void> Function(Pointer<Void>)>('LocalFree');

  @override
  String protect(String plain) {
    final blob = _call(_cryptProtectData, utf8.encode(plain));
    if (blob == null) throw StateError('Chiffrement DPAPI impossible');
    return '$prefix${base64.encode(blob)}';
  }

  @override
  String? unprotect(String stored) {
    if (!isProtected(stored)) return null;
    final Uint8List encrypted;
    try {
      encrypted = base64.decode(stored.substring(prefix.length));
    } on FormatException {
      return null;
    }
    final plain = _call(_cryptUnprotectData, encrypted);
    if (plain == null) return null;
    try {
      return utf8.decode(plain);
    } on FormatException {
      return null;
    }
  }

  @override
  bool isProtected(String stored) => stored.startsWith(prefix);

  /// Appelle [fn] (protect ou unprotect) ; `null` si DPAPI échoue.
  static Uint8List? _call(_CryptDart fn, List<int> input) {
    return using((arena) {
      final inBlob = _blob(arena, input);
      final entropy = _blob(arena, _entropy);
      final out = arena<_DataBlob>();
      if (fn(inBlob, nullptr, entropy, nullptr, nullptr, _uiForbidden, out) == 0) return null;
      final data = out.ref.pbData;
      try {
        return data == nullptr ? Uint8List(0) : Uint8List.fromList(data.asTypedList(out.ref.cbData));
      } finally {
        if (data != nullptr) _localFree(data.cast());
      }
    });
  }

  static Pointer<_DataBlob> _blob(Arena arena, List<int> bytes) {
    // Au moins un octet alloué : DPAPI refuse un pointeur nul même vide.
    final data = arena<Uint8>(max(bytes.length, 1));
    data.asTypedList(bytes.length).setAll(0, bytes);
    final blob = arena<_DataBlob>();
    blob.ref
      ..cbData = bytes.length
      ..pbData = data;
    return blob;
  }
}

final class _DataBlob extends Struct {
  @Uint32()
  external int cbData;

  external Pointer<Uint8> pbData;
}

typedef _CryptNative =
    Int32 Function(Pointer<_DataBlob>, Pointer<Void>, Pointer<_DataBlob>, Pointer<Void>, Pointer<Void>, Uint32, Pointer<_DataBlob>);
typedef _CryptDart =
    int Function(Pointer<_DataBlob>, Pointer<Void>, Pointer<_DataBlob>, Pointer<Void>, Pointer<Void>, int, Pointer<_DataBlob>);
