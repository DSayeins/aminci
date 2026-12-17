import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';

import 'package:aminci/core/mikrotik/mikrotik_exception.dart';
import 'package:aminci/core/models/router.dart';

class MikroTikRestClient {
  /// Seul point de construction à utiliser : HTTP ou HTTPS selon
  /// [MikroTikRouter.useHttps].
  ///
  /// En HTTPS, le certificat présenté n'est accepté que si son empreinte
  /// égale [MikroTikRouter.certFingerprint]. Sans empreinte enregistrée, il
  /// n'est accepté que si [trustOnFirstUse] (relevé à l'ajout du routeur) ;
  /// l'empreinte vue est alors exposée par [presentedFingerprint].
  factory MikroTikRestClient.fromRouter(MikroTikRouter router, {bool trustOnFirstUse = false}) {
    return MikroTikRestClient._(
      ip: router.ip,
      port: router.port,
      username: router.username,
      password: router.password,
      useHttps: router.useHttps,
      pinnedFingerprint: router.certFingerprint,
      trustOnFirstUse: trustOnFirstUse,
    );
  }

  MikroTikRestClient._({
    required String ip,
    required int port,
    required String username,
    required String password,
    bool useHttps = false,
    String? pinnedFingerprint,
    bool trustOnFirstUse = false,
  }) : _pinnedFingerprint = pinnedFingerprint,
       _trustOnFirstUse = trustOnFirstUse,
       _dio = Dio(
         BaseOptions(
           baseUrl: '${useHttps ? 'https' : 'http'}://$ip:$port/rest',
           connectTimeout: const Duration(seconds: 10),
           receiveTimeout: const Duration(seconds: 10),
           headers: {
             'Authorization': 'Basic ${base64Encode(utf8.encode('$username:$password'))}',
             'Content-Type': 'application/json',
             'Accept': 'application/json',
           },
         ),
       ) {
    if (useHttps) {
      // Vérification pendant la poignée de main TLS, avant l'envoi de la
      // requête (et donc du Basic Auth) — jamais via validateCertificate,
      // appelé après coup.
      _dio.httpClientAdapter = IOHttpClientAdapter(
        createHttpClient: () => HttpClient()..badCertificateCallback = _acceptCertificate,
      );
    }
  }

  final Dio _dio;
  final String? _pinnedFingerprint;
  final bool _trustOnFirstUse;
  final List<String> _presentedFingerprints = [];
  bool _certificateRejected = false;

  /// Empreinte du certificat présenté par le routeur lors de la dernière
  /// poignée de main HTTPS (renseignée si le certificat n'est pas reconnu
  /// par Windows, cas normal d'un MikroTik auto-signé).
  ///
  /// Le callback est appelé une fois par certificat en erreur de la chaîne
  /// (ex. CA locale puis certificat du routeur) : toutes les empreintes vues
  /// sont retenues, séparées par des virgules, pour être comparées en bloc.
  String? get presentedFingerprint => _presentedFingerprints.isEmpty ? null : _presentedFingerprints.join(',');

  /// SHA-256 du certificat DER, en hex minuscule.
  static String fingerprintOf(List<int> der) => sha256.convert(der).toString();

  /// Vrai si [presented] fait partie des empreintes retenues [pinned]
  /// (une ou plusieurs, séparées par des virgules).
  static bool pinMatches(String pinned, String presented) => pinned.split(',').contains(presented);

  bool _acceptCertificate(X509Certificate cert, String host, int port) {
    final fingerprint = fingerprintOf(cert.der);
    if (!_presentedFingerprints.contains(fingerprint)) _presentedFingerprints.add(fingerprint);
    final pinned = _pinnedFingerprint;
    final accepted = pinned == null ? _trustOnFirstUse : pinMatches(pinned, fingerprint);
    if (!accepted) _certificateRejected = true;
    return accepted;
  }

  /// Valide la connexion via GET /rest/system/identity.
  /// Lance [MikroTikException] si la connexion échoue.
  Future<void> connect() async {
    await get('/system/identity');
  }

  /// [query] applique un filtre RouterOS côté serveur (égalité stricte par
  /// propriété, ex: `{'profile': 'default'}` → `?profile=default`).
  Future<List<Map<String, dynamic>>> get(String path, {Map<String, dynamic>? query}) async {
    _certificateRejected = false;
    try {
      final response = await _dio.get<dynamic>(path, queryParameters: query);
      final data = response.data;
      if (data is List) return data.cast<Map<String, dynamic>>();
      if (data is Map<String, dynamic>) return [data];
      return [];
    } on DioException catch (e) {
      throw _toMikroTikException(e);
    }
  }

  Future<Map<String, dynamic>> put(String path, Map<String, dynamic> body) async {
    _certificateRejected = false;
    try {
      final response = await _dio.put<dynamic>(path, data: body);
      return (response.data as Map<String, dynamic>?) ?? {};
    } on DioException catch (e) {
      throw _toMikroTikException(e);
    }
  }

  Future<Map<String, dynamic>> patch(String path, Map<String, dynamic> body) async {
    _certificateRejected = false;
    try {
      final response = await _dio.patch<dynamic>(path, data: body);
      return (response.data as Map<String, dynamic>?) ?? {};
    } on DioException catch (e) {
      throw _toMikroTikException(e);
    }
  }

  Future<void> delete(String path) async {
    _certificateRejected = false;
    try {
      await _dio.delete<dynamic>(path);
    } on DioException catch (e) {
      throw _toMikroTikException(e);
    }
  }

  void close() => _dio.close(force: false);

  // ---------------------------------------------------------------------------

  MikroTikException _toMikroTikException(DioException e) {
    if (_certificateRejected) {
      return MikroTikException(
        message: _pinnedFingerprint == null
            ? 'Certificat du routeur non enregistré'
            : 'Le certificat du routeur a changé',
      );
    }

    // Dio ne classe en connectionError que les SocketException : un échec de
    // poignée de main TLS (port qui parle HTTP, connexion coupée…) arriverait
    // sinon en « Erreur inconnue ».
    if (e.error is TlsException) {
      return MikroTikException(
        message: 'Connexion HTTPS impossible : vérifiez le port et le service www-ssl du routeur (${e.error})',
      );
    }

    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.connectionError) {
      return MikroTikException(message: 'Connexion impossible : ${e.message}');
    }

    final statusCode = e.response?.statusCode;
    if (statusCode == 401) {
      return const MikroTikException(statusCode: 401, message: 'Identifiants incorrects');
    }

    final detail = _extractError(e.response?.data);
    return MikroTikException(statusCode: statusCode, message: detail);
  }

  String _extractError(dynamic data) {
    if (data is Map<String, dynamic>) {
      return (data['detail'] ?? data['message'] ?? 'Erreur inconnue').toString();
    }
    return data?.toString().isNotEmpty == true ? data.toString() : 'Erreur inconnue';
  }
}
