import 'package:aminci/core/enum/router_os_version.dart';
import 'package:equatable/equatable.dart';

class MikroTikRouter extends Equatable {
  final int id;
  final String name;
  final String ip;
  final int port;
  final String username;
  final String password;
  final RouterOsVersion rosVersion;

  /// Connexion via le service RouterOS `www-ssl` plutôt que `www`.
  final bool useHttps;

  /// Empreinte(s) SHA-256 (hex minuscule) des certificats retenus à la
  /// première connexion HTTPS, séparées par des virgules quand le routeur
  /// présente une chaîne (CA locale + certificat) ; `null` tant qu'aucun
  /// certificat n'a été accepté.
  final String? certFingerprint;

  const MikroTikRouter({
    required this.id,
    required this.name,
    required this.ip,
    required this.port,
    required this.username,
    required this.password,
    this.rosVersion = RouterOsVersion.v7,
    this.useHttps = false,
    this.certFingerprint,
  });

  /// Port par défaut pour la REST API HTTP (v7+).
  static const int defaultRestPort = 80;

  /// Port par défaut du service `www-ssl`.
  static const int defaultHttpsPort = 443;

  /// Valeur de [certFingerprint] quand le certificat est reconnu par Windows :
  /// aucune empreinte relevée, mais plus rien à relever en modification. Un
  /// certificat non reconnu présenté ensuite est refusé comme « changé ».
  static const String systemTrustedCert = 'system';

  static int defaultPortFor(bool useHttps) => useHttps ? defaultHttpsPort : defaultRestPort;

  /// Port à proposer quand on bascule vers [useHttps] : ne change que si le
  /// port actuel est le port par défaut de l'autre protocole.
  static int portAfterProtocolChange(int currentPort, bool useHttps) =>
      currentPort == defaultPortFor(!useHttps) ? defaultPortFor(useHttps) : currentPort;

  MikroTikRouter copyWith({
    int? id,
    String? name,
    String? ip,
    int? port,
    String? username,
    String? password,
    RouterOsVersion? rosVersion,
    bool? useHttps,
    String? certFingerprint,
    bool clearCertFingerprint = false,
  }) {
    return MikroTikRouter(
      id: id ?? this.id,
      name: name ?? this.name,
      ip: ip ?? this.ip,
      port: port ?? this.port,
      username: username ?? this.username,
      password: password ?? this.password,
      rosVersion: rosVersion ?? this.rosVersion,
      useHttps: useHttps ?? this.useHttps,
      certFingerprint: clearCertFingerprint ? null : (certFingerprint ?? this.certFingerprint),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'ip': ip,
      'port': port,
      'username': username,
      'password': password,
      'ros_version': rosVersion.name,
      'use_https': useHttps ? 1 : 0,
      'cert_fingerprint': certFingerprint,
    };
  }

  factory MikroTikRouter.fromMap(Map<String, dynamic> map) {
    return MikroTikRouter(
      id: (map['id'] ?? 0) as int,
      name: (map['name'] ?? '') as String,
      ip: (map['ip'] ?? '') as String,
      port: (map['port'] ?? defaultRestPort) as int,
      username: (map['username'] ?? '') as String,
      password: (map['password'] ?? '') as String,
      rosVersion: RouterOsVersion.values.byName((map['ros_version'] ?? 'v7') as String),
      useHttps: ((map['use_https'] ?? 0) as int) == 1,
      certFingerprint: map['cert_fingerprint'] as String?,
    );
  }

  @override
  List<Object?> get props => [id, name, ip, port, username, password, rosVersion, useHttps, certFingerprint];

  /// Remplace le `toString` d'Equatable (qui listerait [props] en debug) pour
  /// ne jamais exposer [password] dans les logs.
  @override
  String toString() =>
      'MikroTikRouter(id: $id, name: $name, ip: $ip, port: $port, username: $username, password: ***, rosVersion: ${rosVersion.name}, '
      'useHttps: $useHttps, certFingerprint: $certFingerprint)';
}
