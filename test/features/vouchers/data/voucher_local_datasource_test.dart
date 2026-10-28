import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:aminci/core/models/voucher.dart';
import 'package:aminci/features/vouchers/data/datasources/voucher_local_datasource.dart';

import '../../../helpers/test_database.dart';

Voucher _voucher({String mikrotikId = '*1', DateTime? expiresAt}) => Voucher(
  id: 0,
  routerId: 1,
  code: 'ABC123',
  password: 'pw',
  profileName: '1h-500',
  price: 500,
  status: VoucherStatus.pending,
  createdAt: DateTime(2026, 10, 28, 9),
  createdBy: 'admin',
  mikrotikId: mikrotikId,
  expiresAt: expiresAt,
);

void main() {
  late Database db;
  late VoucherLocalDatasource datasource;

  setUp(() async {
    db = await openTestDatabase();
    datasource = VoucherLocalDatasource(db);
  });

  tearDown(() => db.close());

  test("enregistre la date d'expiration du voucher", () async {
    await datasource.insertVoucher(_voucher(expiresAt: DateTime(2026, 11, 30)));

    final vouchers = await datasource.getByProfile(1, '1h-500');

    expect(vouchers.single.expiresAt, DateTime(2026, 11, 30));
  });

  test("la synchronisation avec le routeur conserve la date d'expiration locale", () async {
    await datasource.insertVoucher(_voucher(expiresAt: DateTime(2026, 11, 30)));

    // RouterOS ne connaît pas la date d'expiration : le voucher distant n'en a pas.
    await datasource.syncFromRemote(1, '1h-500', [_voucher()]);

    final vouchers = await datasource.getByProfile(1, '1h-500');
    expect(vouchers.single.expiresAt, DateTime(2026, 11, 30));
  });
}
