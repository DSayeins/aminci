import 'package:dartz/dartz.dart';

import 'package:aminci/core/error/error_mapper.dart';
import 'package:aminci/core/error/failures.dart';
import 'package:aminci/core/models/router.dart';
import 'package:aminci/features/routers/data/datasources/router_local_datasource.dart';
import 'package:aminci/features/routers/data/datasources/router_remote_datasource.dart';
import 'package:aminci/features/routers/domain/repository/routers_repository.dart';

class RoutersRepositoryImpl implements RoutersRepository {
  final RouterLocalDatasource _local;
  final RouterRemoteDatasource _remote;

  const RoutersRepositoryImpl(this._local, this._remote);

  @override
  Future<Either<Failure, List<MikroTikRouter>>> getAll() {
    return ErrorMapper.guard(_local.getRouters, fallbackMessage: 'Impossible de charger les routeurs');
  }

  /// Vérifie la connexion avant de persister ; en HTTPS sans empreinte,
  /// enregistre celle du certificat vu (première connexion).
  @override
  Future<Either<Failure, MikroTikRouter>> create(MikroTikRouter router) {
    return ErrorMapper.guard(
      () async => _local.addRouter(await _identified(router)),
      fallbackMessage: "Impossible d'ajouter le routeur",
    );
  }

  /// Ne contacte le routeur que s'il faut relever une empreinte (passage en
  /// HTTPS ou empreinte oubliée) ; sinon simple mise à jour locale.
  @override
  Future<Either<Failure, MikroTikRouter>> update(MikroTikRouter router) {
    return ErrorMapper.guard(() async {
      final toSave = _needsFingerprint(router) ? await _identified(router) : router;
      return _local.updateRouter(toSave);
    }, fallbackMessage: 'Impossible de modifier le routeur');
  }

  @override
  Future<Either<Failure, void>> delete(int id) {
    return ErrorMapper.guard(() => _local.deleteRouter(id), fallbackMessage: 'Impossible de supprimer le routeur');
  }

  @override
  Future<Either<Failure, String>> testConnection(MikroTikRouter router) {
    return ErrorMapper.guard(() async => (await _remote.identify(router)).identity);
  }

  bool _needsFingerprint(MikroTikRouter router) => router.useHttps && router.certFingerprint == null;

  Future<MikroTikRouter> _identified(MikroTikRouter router) async {
    final result = await _remote.identify(router);
    if (!_needsFingerprint(router)) return router;
    // Pas d'empreinte relevée = certificat reconnu par Windows.
    return router.copyWith(certFingerprint: result.fingerprint ?? MikroTikRouter.systemTrustedCert);
  }
}
