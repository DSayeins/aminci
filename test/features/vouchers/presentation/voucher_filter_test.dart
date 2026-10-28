import 'package:flutter_test/flutter_test.dart';

import 'package:aminci/core/models/voucher.dart';
import 'package:aminci/features/vouchers/presentation/voucher_filter.dart';

Voucher _v(
  int id, {
  String code = 'CODE',
  VoucherStatus status = VoucherStatus.pending,
  String? comment,
  DateTime? expiresAt,
}) => Voucher(
  id: id,
  routerId: 1,
  code: code,
  password: 'pw',
  profileName: '1h-500',
  price: 500,
  status: status,
  createdAt: DateTime(2026, 10, 1),
  createdBy: 'admin',
  comment: comment,
  expiresAt: expiresAt,
);

List<int> _ids(List<Voucher> vouchers) => vouchers.map((v) => v.id).toList();

final _now = DateTime(2026, 11, 30, 15);

void main() {
  group('applyVoucherFilters', () {
    test('sans filtre, garde tout', () {
      final vouchers = [_v(1), _v(2, comment: 'lot A')];
      expect(_ids(applyVoucherFilters(vouchers, const VoucherFilters(), now: _now)), [1, 2]);
    });

    test('statut', () {
      final vouchers = [_v(1, status: VoucherStatus.active), _v(2), _v(3, status: VoucherStatus.active)];
      final filters = const VoucherFilters(status: VoucherStatus.active);
      expect(_ids(applyVoucherFilters(vouchers, filters, now: _now)), [1, 3]);
    });

    test('recherche sur le code, insensible à la casse', () {
      final vouchers = [_v(1, code: 'ABC123'), _v(2, code: 'XYZ789')];
      final filters = const VoucherFilters(query: 'abc');
      expect(_ids(applyVoucherFilters(vouchers, filters, now: _now)), [1]);
    });

    test('un commentaire précis', () {
      final vouchers = [_v(1, comment: 'lot A'), _v(2, comment: 'lot B'), _v(3, comment: 'lot A')];
      final filters = const VoucherFilters(comment: NamedComment('lot A'));
      expect(_ids(applyVoucherFilters(vouchers, filters, now: _now)), [1, 3]);
    });

    test('sans commentaire inclut les commentaires vides', () {
      final vouchers = [_v(1, comment: 'lot A'), _v(2), _v(3, comment: '')];
      final filters = const VoucherFilters(comment: NoComment());
      expect(_ids(applyVoucherFilters(vouchers, filters, now: _now)), [2, 3]);
    });

    test("date dépassée : valable jusqu'à la fin du jour d'expiration", () {
      final vouchers = [
        _v(1, expiresAt: DateTime(2026, 11, 29)),
        _v(2, expiresAt: DateTime(2026, 11, 30)),
        _v(3, expiresAt: DateTime(2026, 12, 1)),
        _v(4),
      ];
      final filters = const VoucherFilters(expiry: ExpiryFilter.past);
      expect(_ids(applyVoucherFilters(vouchers, filters, now: _now)), [1]);
    });

    test("sans date d'expiration", () {
      final vouchers = [_v(1, expiresAt: DateTime(2026, 11, 29)), _v(2)];
      final filters = const VoucherFilters(expiry: ExpiryFilter.none);
      expect(_ids(applyVoucherFilters(vouchers, filters, now: _now)), [2]);
    });

    test('les filtres se combinent', () {
      final vouchers = [
        _v(1, comment: 'lot A', expiresAt: DateTime(2026, 11, 1)),
        _v(2, comment: 'lot A', expiresAt: DateTime(2026, 12, 31)),
        _v(3, comment: 'lot B', expiresAt: DateTime(2026, 11, 1)),
      ];
      final filters = const VoucherFilters(comment: NamedComment('lot A'), expiry: ExpiryFilter.past);
      expect(_ids(applyVoucherFilters(vouchers, filters, now: _now)), [1]);
    });
  });

  group('commentFilterOptions', () {
    test('Tous, puis les commentaires distincts triés, puis Sans commentaire', () {
      final vouchers = [_v(1, comment: 'lot B'), _v(2), _v(3, comment: 'lot A'), _v(4, comment: 'lot B')];
      expect(commentFilterOptions(vouchers, const AllComments()), const [
        AllComments(),
        NamedComment('lot A'),
        NamedComment('lot B'),
        NoComment(),
      ]);
    });

    test("pas de Sans commentaire si tous en ont un", () {
      final vouchers = [_v(1, comment: 'lot A')];
      expect(commentFilterOptions(vouchers, const AllComments()), const [AllComments(), NamedComment('lot A')]);
    });

    test('garde le commentaire sélectionné même sans voucher', () {
      final vouchers = [_v(1, comment: 'lot B')];
      expect(commentFilterOptions(vouchers, const NamedComment('lot A')), const [
        AllComments(),
        NamedComment('lot A'),
        NamedComment('lot B'),
      ]);
    });
  });
}
