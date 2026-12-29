import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scena/app/router.dart';
import 'package:scena/domain/entities/media_item.dart';
import 'package:scena/features/media/media_detail_page.dart';
import 'package:scena/features/media/person_credits_page.dart';

import '../support/test_harness.dart';

class _PersonCreditsRepository extends FakeMediaRepository {
  final requests = <({int personId, PersonCreditRole role})>[];

  @override
  Future<List<MediaItem>> getPersonCredits({
    required int personId,
    required PersonCreditRole role,
  }) async {
    requests.add((personId: personId, role: role));
    return [
      FakeMediaRepository.catalog[3],
      FakeMediaRepository.catalog[0],
    ];
  }
}

void main() {
  testWidgets('la pagina persona elenca i titoli e apre il dettaglio', (
    tester,
  ) async {
    useViewport(tester, const Size(390, 844));
    final repository = _PersonCreditsRepository();
    final harness = await TestHarness.create(mediaRepository: repository);
    addTearDown(harness.dispose);

    await pumpScena(tester, harness);
    harness.container.read(routerProvider).go(
          '/person/101?role=cast&name=Interprete%20Demo',
        );
    await tester.pumpAndSettle();

    expect(find.byType(PersonCreditsPage), findsOneWidget);
    expect(find.text('Interprete Demo'), findsWidgets);
    expect(find.text('Film e serie interpretate'), findsOneWidget);
    expect(find.text('The Bear'), findsOneWidget);
    expect(find.text('Dune - Parte due'), findsOneWidget);

    final newerTop = tester.getTopLeft(find.text('The Bear')).dy;
    final olderTop = tester.getTopLeft(find.text('Dune - Parte due')).dy;
    expect(newerTop, lessThan(olderTop));

    await tester.tap(find.text('Dune - Parte due'));
    await tester.pumpAndSettle();

    expect(find.byType(MediaDetailPage), findsOneWidget);
    expect(repository.requests.single.personId, 101);
    expect(repository.requests.single.role, PersonCreditRole.cast);
  });

  testWidgets('la pagina regia mostra il ruolo corretto', (tester) async {
    useViewport(tester, const Size(390, 844));
    final repository = _PersonCreditsRepository();
    final harness = await TestHarness.create(mediaRepository: repository);
    addTearDown(harness.dispose);

    await pumpScena(tester, harness);
    harness.container.read(routerProvider).go(
          '/person/201?role=director&name=Regista%20Uno',
        );
    await tester.pumpAndSettle();

    expect(find.text('Regista Uno'), findsWidgets);
    expect(find.text('Film e serie dirette'), findsOneWidget);
    expect(repository.requests.single.personId, 201);
    expect(repository.requests.single.role, PersonCreditRole.director);
  });
}
