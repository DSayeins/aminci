import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aminci/features/routers/presentation/widgets/router_certificate_section.dart';

Future<void> _pump(WidgetTester tester, {VoidCallback? onForget}) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: RouterCertificateSection(fingerprint: 'abcd' * 16, onForget: onForget ?? () {}),
      ),
    ),
  );
}

void main() {
  testWidgets("affiche l'empreinte abrégée", (tester) async {
    await _pump(tester);

    expect(find.text('Certificat : AB:CD:AB:CD:AB:CD:AB:CD…'), findsOneWidget);
  });

  testWidgets('Oublier le certificat appelle onForget', (tester) async {
    var forgotten = 0;
    await _pump(tester, onForget: () => forgotten++);

    await tester.tap(find.text('Oublier le certificat'));

    expect(forgotten, 1);
  });

  testWidgets('certificat reconnu par Windows : libellé dédié', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: RouterCertificateSection(fingerprint: 'system', onForget: null)),
      ),
    );

    expect(find.text('Certificat : reconnu par Windows'), findsOneWidget);
  });

  testWidgets('empreinte trop courte : affichée telle quelle sans planter', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: RouterCertificateSection(fingerprint: 'abc', onForget: null)),
      ),
    );

    expect(find.text('Certificat : ABC'), findsOneWidget);
  });
}
