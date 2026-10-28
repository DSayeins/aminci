import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:aminci/core/models/profile.dart';
import 'package:aminci/core/models/router.dart';
import 'package:aminci/core/models/voucher.dart';
import 'package:aminci/features/vouchers/data/datasources/voucher_local_datasource.dart';
import 'package:aminci/features/vouchers/data/datasources/voucher_remote_datasource.dart';
import 'package:aminci/features/vouchers/data/repositories/vouchers_repository_impl.dart';

import '../../../helpers/test_database.dart';

/// Remplace uniquement les appels réseau MikroTik ; la base locale reste réelle.
/// `createVouchers` renvoie ce que RouterOS renverrait : les identifiants
/// créés, sans aucun champ local (prix, date d'expiration…).
class _FakeRemote implements VoucherRemoteDatasource {
  @override
  Future<Set<String>> getExistingUsernames(MikroTikRouter router) async => {};

  @override
  Future<List<Voucher>> createVouchers(
    MikroTikRouter router,
    HotspotProfile profile,
    List<({String code, String password})> credentials, {
    String? limitUptime,
    int limitBytesTotal = 0,
    String? comment,
    String? server,
  }) async {
    var n = 0;
    return [
      for (final c in credentials)
        Voucher(
          id: 0,
          routerId: router.id,
          code: c.code,
          password: c.password,
          profileName: profile.mikrotikName,
          price: 0,
          status: VoucherStatus.pending,
          createdAt: DateTime.now(),
          createdBy: '',
          mikrotikId: '*${++n}',
        ),
    ];
  }

  @override
  Future<List<Voucher>> getVouchers(MikroTikRouter router, HotspotProfile profile) async => [];

  @override
  Future<void> deleteVouchers(MikroTikRouter router, List<String> mikrotikIds) async {}
}

const _router = MikroTikRouter(id: 1, name: 'R1', ip: '192.168.88.1', port: 80, username: 'admin', password: 'x');
const _profile = HotspotProfile(id: 1, routerId: 1, mikrotikName: '1h-500', sharedUsers: 1, price: 500);

void main() {
  late Database db;
  late VoucherLocalDatasource local;

  setUp(() async {
    db = await openTestDatabase();
    local = VoucherLocalDatasource(db);
  });

  tearDown(() => db.close());

  test("la génération enregistre la date d'expiration sur chaque voucher du lot", () async {
    final repository = VouchersRepositoryImpl(_FakeRemote(), local);

    final result = await repository.generate(
      _router,
      _profile,
      quantity: 3,
      price: 500,
      createdBy: 'admin',
      expiresAt: DateTime(2026, 11, 30),
    );

    expect(result.isRight(), isTrue, reason: '$result');
    final stored = await local.getByProfile(1, '1h-500');
    expect(stored, hasLength(3));
    expect(stored.map((v) => v.expiresAt), everyElement(DateTime(2026, 11, 30)));
  });
}
