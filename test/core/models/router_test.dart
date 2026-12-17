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
}
