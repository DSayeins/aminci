import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aminci/core/models/voucher.dart';
import 'package:aminci/features/vouchers/presentation/voucher_filter.dart';
import 'package:aminci/features/vouchers/presentation/widgets/voucher_filter_bar.dart';

void main() {
  late VoucherFilters? changed;

  Future<void> pump(WidgetTester tester, {VoucherFilters filters = const VoucherFilters()}) {
    changed = null;
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: VoucherFilterBar(
            searchController: TextEditingController(),
            filters: filters,
            commentOptions: const [AllComments(), NamedComment('lot A'), NoComment()],
            onChanged: (f) => changed = f,
          ),
        ),
      ),
    );
  }

  testWidgets('Date dépassée met à jour le filtre expiration sans toucher aux autres', (tester) async {
    await pump(tester, filters: const VoucherFilters(status: VoucherStatus.active));

    await tester.tap(find.text('Date dépassée'));

    expect(changed, const VoucherFilters(status: VoucherStatus.active, expiry: ExpiryFilter.past));
  });

  testWidgets('choisir un commentaire dans la liste met à jour le filtre commentaire', (tester) async {
    await pump(tester);

    await tester.tap(find.text('Tous les commentaires'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('lot A').last);
    await tester.pumpAndSettle();

    expect(changed, const VoucherFilters(comment: NamedComment('lot A')));
  });

  testWidgets('un statut met à jour le filtre statut', (tester) async {
    await pump(tester);

    await tester.tap(find.text('Actifs'));

    expect(changed, const VoucherFilters(status: VoucherStatus.active));
  });
}
