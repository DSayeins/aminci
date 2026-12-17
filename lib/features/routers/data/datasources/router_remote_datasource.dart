import 'package:aminci/core/mikrotik/mikrotik_rest_client.dart';
import 'package:aminci/core/models/router.dart';

/// Accès REST MikroTik pour la feature routers : vérifie qu'un routeur répond
/// et relève l'empreinte de son certificat HTTPS.
abstract class RouterRemoteDatasource {
  /// Interroge `/system/identity`. [fingerprint] est l'empreinte du
  /// certificat vu, relevée seulement pour un routeur HTTPS sans empreinte
  /// enregistrée (première connexion) ; `null` sinon.
  ///
  /// Lance `MikroTikException` si le routeur est injoignable ou refuse.
  Future<({String identity, String? fingerprint})> identify(MikroTikRouter router);
}

class RouterRemoteDatasourceImpl implements RouterRemoteDatasource {
  const RouterRemoteDatasourceImpl();

  @override
  Future<({String identity, String? fingerprint})> identify(MikroTikRouter router) async {
    final firstUse = router.useHttps && router.certFingerprint == null;
    final client = MikroTikRestClient.fromRouter(router, trustOnFirstUse: firstUse);
    try {
      final result = await client.get('/system/identity');
      final identity = (result.firstOrNull?['name'] ?? router.ip) as String;
      return (identity: identity, fingerprint: firstUse ? client.presentedFingerprint : null);
    } finally {
      client.close();
    }
  }
}
