import 'package:flutter_test/flutter_test.dart';

import 'package:aminci/core/models/router.dart';

void main() {
  const router = MikroTikRouter(id: 1, name: 'Site', ip: '192.168.88.1', port: 80, username: 'admin', password: 'old');

  test('deux routeurs identiques sont égaux', () {
    expect(router.copyWith(), router);
  });

  test('un changement de mot de passe seul rend les routeurs différents', () {
    expect(router.copyWith(password: 'new'), isNot(router));
  });

  test('toString masque le mot de passe mais garde les autres champs', () {
    final text = router.copyWith(password: 'S3cr3t!').toString();

    expect(text, isNot(contains('S3cr3t!')));
    expect(text, contains('192.168.88.1'));
    expect(text, contains('admin'));
  });

  test('toMap / fromMap conservent useHttps et certFingerprint', () {
    final r = router.copyWith(useHttps: true, certFingerprint: 'ab' * 32);
    final back = MikroTikRouter.fromMap({...r.toMap(), 'id': 1});

    expect(back.useHttps, isTrue);
    expect(back.certFingerprint, 'ab' * 32);
  });

  test('fromMap sans les nouvelles colonnes → HTTP sans empreinte', () {
    final back = MikroTikRouter.fromMap({
      'id': 1,
      'name': 'S',
      'ip': '1.1.1.1',
      'port': 80,
      'username': 'a',
      'password': 'p',
    });

    expect(back.useHttps, isFalse);
    expect(back.certFingerprint, isNull);
  });

  test("useHttps et certFingerprint participent à l'égalité", () {
    expect(router.copyWith(useHttps: true), isNot(router));
    expect(router.copyWith(certFingerprint: 'x'), isNot(router));
  });

  test("clearCertFingerprint remet l'empreinte à null", () {
    expect(router.copyWith(certFingerprint: 'x').copyWith(clearCertFingerprint: true).certFingerprint, isNull);
  });

  test('defaultPortFor', () {
    expect(MikroTikRouter.defaultPortFor(false), 80);
    expect(MikroTikRouter.defaultPortFor(true), 443);
  });

  test('portAfterProtocolChange bascule seulement les ports par défaut', () {
    expect(MikroTikRouter.portAfterProtocolChange(80, true), 443);
    expect(MikroTikRouter.portAfterProtocolChange(443, false), 80);
    expect(MikroTikRouter.portAfterProtocolChange(8443, false), 8443);
  });
}
