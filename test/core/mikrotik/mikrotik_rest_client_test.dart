import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aminci/core/mikrotik/mikrotik_exception.dart';
import 'package:aminci/core/mikrotik/mikrotik_rest_client.dart';
import 'package:aminci/core/models/router.dart';

const _certPath = 'test/fixtures/tls/cert.pem';
const _keyPath = 'test/fixtures/tls/key.pem';

/// Relève l'empreinte réellement présentée au client. On ne la calcule pas
/// depuis le PEM : un antivirus qui inspecte TLS (ex. Norton Web Shield)
/// remplace le certificat même en loopback, et c'est alors le sien que le
/// client voit — ce que le pinning doit justement retenir.
Future<String> _observedFingerprint(int port) async {
  final client = MikroTikRestClient.fromRouter(_router(port, https: true), trustOnFirstUse: true);
  try {
    await client.get('/system/identity');
    return client.presentedFingerprint!;
  } finally {
    client.close();
  }
}

void _serveIdentity(HttpServer server) {
  server.listen((request) {
    request.response
      ..headers.contentType = ContentType.json
      ..write(jsonEncode({'name': 'Test'}))
      ..close();
  });
}

MikroTikRouter _router(int port, {bool https = false, String? fingerprint}) => MikroTikRouter(
  id: 1,
  name: 'R',
  ip: '127.0.0.1',
  port: port,
  username: 'admin',
  password: 'x',
  useHttps: https,
  certFingerprint: fingerprint,
);

Matcher _mikrotikError(Object message) =>
    throwsA(isA<MikroTikException>().having((e) => e.message, 'message', message));

void main() {
  late HttpServer httpServer;
  late HttpServer httpsServer;

  setUpAll(() async {
    httpServer = await HttpServer.bind('127.0.0.1', 0);
    _serveIdentity(httpServer);
    final context = SecurityContext()
      ..useCertificateChain(_certPath)
      ..usePrivateKey(_keyPath);
    httpsServer = await HttpServer.bindSecure('127.0.0.1', 0, context);
    _serveIdentity(httpsServer);
  });

  tearDownAll(() async {
    await httpServer.close(force: true);
    await httpsServer.close(force: true);
  });

  test('http : interroge le routeur en clair', () async {
    final client = MikroTikRestClient.fromRouter(_router(httpServer.port));
    addTearDown(client.close);

    expect(await client.get('/system/identity'), [
      {'name': 'Test'},
    ]);
  });

  test('https + empreinte identique : accepte', () async {
    final pinned = await _observedFingerprint(httpsServer.port);
    final client = MikroTikRestClient.fromRouter(_router(httpsServer.port, https: true, fingerprint: pinned));
    addTearDown(client.close);

    expect(await client.get('/system/identity'), [
      {'name': 'Test'},
    ]);
  });

  test('https + empreinte différente : refuse avec le bon message', () async {
    final client = MikroTikRestClient.fromRouter(_router(httpsServer.port, https: true, fingerprint: '00' * 32));
    addTearDown(client.close);

    await expectLater(client.get('/system/identity'), _mikrotikError('Le certificat du routeur a changé'));
  });

  test('https sans empreinte, hors relevé : refuse', () async {
    final client = MikroTikRestClient.fromRouter(_router(httpsServer.port, https: true));
    addTearDown(client.close);

    await expectLater(client.get('/system/identity'), _mikrotikError('Certificat du routeur non enregistré'));
  });

  test("https sans empreinte, trustOnFirstUse : accepte et expose l'empreinte", () async {
    final client = MikroTikRestClient.fromRouter(_router(httpsServer.port, https: true), trustOnFirstUse: true);
    addTearDown(client.close);

    expect(await client.get('/system/identity'), [
      {'name': 'Test'},
    ]);
    expect(client.presentedFingerprint, matches(RegExp(r'^[0-9a-f]{64}$')));
  });

  test('https vers un port fermé : erreur de connexion, pas de certificat', () async {
    final closed = await ServerSocket.bind('127.0.0.1', 0);
    final port = closed.port;
    await closed.close();
    final client = MikroTikRestClient.fromRouter(_router(port, https: true, fingerprint: '00' * 32));
    addTearDown(client.close);

    await expectLater(client.get('/system/identity'), _mikrotikError(startsWith('Connexion impossible')));
  });

  test('fingerprintOf : SHA-256 hex minuscule', () {
    expect(MikroTikRestClient.fingerprintOf(utf8.encode('abc')), sha256.convert(utf8.encode('abc')).toString());
  });

  test('https vers un serveur qui parle HTTP : message HTTPS explicite', () async {
    final client = MikroTikRestClient.fromRouter(_router(httpServer.port, https: true, fingerprint: '00' * 32));
    addTearDown(client.close);

    await expectLater(client.get('/system/identity'), _mikrotikError(startsWith('Connexion HTTPS impossible')));
  });

  test('pinMatches : accepte toute empreinte de la chaîne retenue', () {
    final leaf = 'aa' * 32;
    final ca = 'bb' * 32;

    expect(MikroTikRestClient.pinMatches('$leaf,$ca', ca), isTrue);
    expect(MikroTikRestClient.pinMatches('$leaf,$ca', leaf), isTrue);
    expect(MikroTikRestClient.pinMatches(leaf, leaf), isTrue);
    expect(MikroTikRestClient.pinMatches('$leaf,$ca', 'cc' * 32), isFalse);
  });

  test("après un refus de certificat, une erreur suivante n'est pas prise pour un problème de certificat", () async {
    final context = SecurityContext()
      ..useCertificateChain(_certPath)
      ..usePrivateKey(_keyPath);
    final server = await HttpServer.bindSecure('127.0.0.1', 0, context);
    _serveIdentity(server);
    final client = MikroTikRestClient.fromRouter(_router(server.port, https: true, fingerprint: '00' * 32));
    addTearDown(client.close);

    await expectLater(client.get('/system/identity'), _mikrotikError('Le certificat du routeur a changé'));
    await server.close(force: true);

    await expectLater(client.get('/system/identity'), _mikrotikError(startsWith('Connexion impossible')));
  });
}
