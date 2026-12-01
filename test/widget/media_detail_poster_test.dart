import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scena/app/router.dart';

import '../support/test_harness.dart';

void main() {
  Future<void> openDetail(WidgetTester tester) async {
    useViewport(tester, const Size(390, 844));
    final harness = await TestHarness.create();
    addTearDown(harness.dispose);

    await pumpScena(tester, harness);
    harness.container.read(routerProvider).go('/media/movie/1');
    await tester.pumpAndSettle();
  }

  testWidgets('toccare la locandina apre la vista ingrandita', (tester) async {
    await openDetail(tester);

    final poster = find.bySemanticsLabel(
      'Ingrandisci locandina di Dune - Parte due',
    );
    expect(poster, findsOneWidget);

    await tester.tap(poster);
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.close_rounded), findsOneWidget);
    expect(find.bySemanticsLabel('Chiudi locandina ingrandita'), findsOneWidget);

    await tester.tap(find.byTooltip('Chiudi'));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.close_rounded), findsNothing);
  });

  testWidgets('toccare la locandina ingrandita la chiude', (tester) async {
    await openDetail(tester);

    await tester.tap(
      find.bySemanticsLabel('Ingrandisci locandina di Dune - Parte due'),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Chiudi locandina ingrandita'));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.close_rounded), findsNothing);
  });
}
