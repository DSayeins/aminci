import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aminci/core/error/failures.dart';
import 'package:aminci/core/models/router.dart';
import 'package:aminci/features/routers/domain/repository/routers_repository.dart';
import 'package:aminci/features/routers/domain/usecases/add_router.dart';
import 'package:aminci/features/routers/domain/usecases/delete_router.dart';
import 'package:aminci/features/routers/domain/usecases/get_routers.dart';
import 'package:aminci/features/routers/domain/usecases/update_router.dart';
import 'package:aminci/features/routers/presentation/bloc/routers_bloc.dart';
import 'package:aminci/features/routers/presentation/widgets/add_router_dialog.dart';

/// Retient le routeur que le dialogue soumet.
class _RecordingRepository implements RoutersRepository {
  MikroTikRouter? submitted;

  @override
  Future<Either<Failure, MikroTikRouter>> update(MikroTikRouter router) async {
    submitted = router;
    return Right(router);
  }

  @override
  Future<Either<Failure, MikroTikRouter>> create(MikroTikRouter router) async {
    submitted = router;
    return Right(router);
  }

  @override
  Future<Either<Failure, List<MikroTikRouter>>> getAll() async => const Right([]);

  @override
  Future<Either<Failure, void>> delete(int id) async => const Right(null);

  @override
  Future<Either<Failure, String>> testConnection(MikroTikRouter router) async => const Right('R');
}

final _httpsRouter = MikroTikRouter(
  id: 1,
  name: 'Site',
  ip: '192.168.88.1',
  port: 443,
  username: 'admin',
  password: 'x',
  useHttps: true,
  certFingerprint: 'ab' * 32,
);

Future<_RecordingRepository> _openEditDialog(WidgetTester tester) async {
  final repository = _RecordingRepository();
  final bloc = RoutersBloc(
    getRouters: GetRouters(repository),
    addRouter: AddRouter(repository),
    updateRouter: UpdateRouter(repository),
    deleteRouter: DeleteRouter(repository),
  );
  addTearDown(bloc.close);
  await tester.pumpWidget(
    MaterialApp(
      home: BlocProvider.value(
        value: bloc,
        child: Builder(
          builder: (context) => Scaffold(
            body: TextButton(onPressed: () => showEditRouterDialog(context, _httpsRouter), child: const Text('ouvrir')),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('ouvrir'));
  await tester.pumpAndSettle();
  return repository;
}

TextField _portField(WidgetTester tester) => tester.widget<TextField>(find.byKey(const Key('router-port-field')));

String _portText(WidgetTester tester) => _portField(tester).controller!.text;

void main() {
  testWidgets('routeur HTTPS en modification : empreinte affichée', (tester) async {
    await _openEditDialog(tester);

    expect(find.text('Oublier le certificat'), findsOneWidget);
  });

  testWidgets('décocher HTTPS bascule le port 443 → 80', (tester) async {
    await _openEditDialog(tester);

    await tester.tap(find.text('Connexion HTTPS'));
    await tester.pump();

    expect(_portText(tester), '80');
  });

  testWidgets("décocher puis recocher HTTPS efface l'empreinte soumise", (tester) async {
    final repository = await _openEditDialog(tester);

    await tester.tap(find.text('Connexion HTTPS'));
    await tester.pump();
    await tester.tap(find.text('Connexion HTTPS'));
    await tester.pump();
    expect(find.text('Oublier le certificat'), findsNothing);

    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();

    expect(repository.submitted?.useHttps, isTrue);
    expect(repository.submitted?.certFingerprint, isNull);
  });

  testWidgets("l'indication du port suit le protocole", (tester) async {
    await _openEditDialog(tester);
    expect(_portField(tester).decoration?.hintText, '443');

    await tester.tap(find.text('Connexion HTTPS'));
    await tester.pump();

    expect(_portField(tester).decoration?.hintText, '80');
  });
}
