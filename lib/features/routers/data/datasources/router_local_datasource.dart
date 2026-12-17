import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:aminci/core/error/exceptions.dart';
import 'package:aminci/core/models/router.dart';
import 'package:aminci/core/security/secret_cipher.dart';

abstract class RouterLocalDatasource {
  Future<List<MikroTikRouter>> getRouters();
  Future<MikroTikRouter> addRouter(MikroTikRouter router);
  Future<MikroTikRouter> updateRouter(MikroTikRouter router);
  Future<void> deleteRouter(int id);
}

class RouterLocalDatasourceImpl implements RouterLocalDatasource {
  final Database _db;
  final SecretCipher _cipher;

  /// Le mot de passe est chiffré par [_cipher] à l'écriture et déchiffré à la
  /// lecture : il n'existe en clair qu'en mémoire.
  const RouterLocalDatasourceImpl(this._db, this._cipher);

  Map<String, dynamic> _toRow(MikroTikRouter router) => {...router.toMap(), 'password': _cipher.protect(router.password)};

  /// Valeur chiffrée → clair (vide si indéchiffrable : autre compte Windows) ;
  /// valeur historique sans marque → lue telle quelle.
  MikroTikRouter _fromRow(Map<String, dynamic> row) {
    final stored = (row['password'] ?? '') as String;
    final password = _cipher.isProtected(stored) ? (_cipher.unprotect(stored) ?? '') : stored;
    return MikroTikRouter.fromMap({...row, 'password': password});
  }

  @override
  Future<List<MikroTikRouter>> getRouters() async {
    try {
      final rows = await _db.query('routers', orderBy: 'created_at ASC');
      return rows.map(_fromRow).toList();
    } catch (e) {
      throw StorageException('Impossible de charger les routeurs : $e');
    }
  }

  @override
  Future<MikroTikRouter> addRouter(MikroTikRouter router) async {
    try {
      final id = await _db.insert('routers', _toRow(router));
      return router.copyWith(id: id);
    } catch (e) {
      throw StorageException('Impossible d\'ajouter le routeur : $e');
    }
  }

  @override
  Future<MikroTikRouter> updateRouter(MikroTikRouter router) async {
    try {
      await _db.update(
        'routers',
        _toRow(router),
        where: 'id = ?',
        whereArgs: [router.id],
      );
      return router;
    } catch (e) {
      throw StorageException('Impossible de modifier le routeur : $e');
    }
  }

  @override
  Future<void> deleteRouter(int id) async {
    try {
      await _db.delete('routers', where: 'id = ?', whereArgs: [id]);
    } catch (e) {
      throw StorageException('Impossible de supprimer le routeur : $e');
    }
  }
}
