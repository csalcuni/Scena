import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scena/app/router.dart';
import 'package:scena/domain/entities/enums.dart';
import 'package:scena/domain/entities/media_item.dart';
import 'package:scena/features/media/person_credits_page.dart';
import 'package:scena/widgets/media_artwork.dart';

import '../support/test_harness.dart';

class _CreditsRepository extends FakeMediaRepository {
  final personRequests = <({int personId, PersonCreditRole role})>[];

  @override
  Future<MediaDetails> getDetails({
    required MediaType type,
    required int tmdbId,
  }) async {
    final media = FakeMediaRepository.catalog.firstWhere(
      (item) => item.mediaType == type && item.tmdbId == tmdbId,
    );
    return MediaDetails(
      media: media,
      cast: [
        for (var index = 1; index <= 10; index++)
          CastMember(
            id: 100 + index,
            name: 'Interprete $index',
            character: 'Personaggio $index',
          ),
      ],
      directors: const [
        Person(id: 201, name: 'Regista Uno'),
        Person(id: 202, name: 'Regista Due'),
      ],
    );
  }

  @override
  Future<List<MediaItem>> getPersonCredits({
    required int personId,
    required PersonCreditRole role,
  }) async {
    personRequests.add((personId: personId, role: role));
    return [FakeMediaRepository.catalog[3]];
  }
}

void main() {
  Future<void> openDetail(WidgetTester tester, Size viewport) async {
    useViewport(tester, viewport);
    final harness = await TestHarness.create(
      mediaRepository: _CreditsRepository(),
    );
    addTearDown(harness.dispose);

    await pumpScena(tester, harness);
    harness.container.read(routerProvider).go('/media/movie/1');
    await tester.pumpAndSettle();
  }

  testWidgets('il dettaglio mostra regia e cast con nome e personaggio', (
    tester,
  ) async {
    await openDetail(tester, const Size(390, 844));

    expect(find.text('Regia'), findsOneWidget);
    expect(find.text('Regista Uno'), findsOneWidget);
    expect(find.text('Regista Due'), findsOneWidget);

    expect(find.text('Cast'), findsOneWidget);
    expect(find.text('Interprete 1'), findsOneWidget);
    expect(find.text('Personaggio 1'), findsOneWidget);
    expect(find.byType(PersonPortrait), findsWidgets);

    final list = find.byType(ListView);
    expect(list, findsOneWidget);
    final listView = tester.widget<ListView>(list);
    expect(listView.scrollDirection, Axis.horizontal);
    final controller = listView.controller!;
    expect(controller.offset, 0);

    await tester.ensureVisible(list);
    await tester.pumpAndSettle();
    await tester.drag(
      list,
      const Offset(-260, 0),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(controller.offset, greaterThan(0));
  });

  testWidgets('su desktop il cast usa la scrollbar orizzontale', (
    tester,
  ) async {
    await openDetail(tester, const Size(1280, 900));

    final scrollbar = tester.widget<Scrollbar>(find.byType(Scrollbar));
    expect(scrollbar.thumbVisibility, isTrue);

    final list = find.byType(ListView);
    final controller = tester.widget<ListView>(list).controller!;
    expect(controller.position.maxScrollExtent, greaterThan(0));

    final scrollbarRect = tester.getRect(find.byType(Scrollbar));
    final listRect = tester.getRect(list);
    expect(scrollbarRect.bottom, greaterThan(listRect.bottom));
  });

  testWidgets('toccando la regia si apre la pagina della persona', (
    tester,
  ) async {
    useViewport(tester, const Size(390, 844));
    final repository = _CreditsRepository();
    final harness = await TestHarness.create(mediaRepository: repository);
    addTearDown(harness.dispose);

    await pumpScena(tester, harness);
    harness.container.read(routerProvider).go('/media/movie/1');
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Regista Uno'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Regista Uno'));
    await tester.pumpAndSettle();

    expect(find.byType(PersonCreditsPage), findsOneWidget);
    expect(find.text('Film e serie dirette'), findsOneWidget);
    expect(repository.personRequests.single.personId, 201);
    expect(repository.personRequests.single.role, PersonCreditRole.director);
  });

  testWidgets('toccando un interprete del cast si apre la sua pagina', (
    tester,
  ) async {
    useViewport(tester, const Size(390, 844));
    final repository = _CreditsRepository();
    final harness = await TestHarness.create(mediaRepository: repository);
    addTearDown(harness.dispose);

    await pumpScena(tester, harness);
    harness.container.read(routerProvider).go('/media/movie/1');
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Interprete 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Interprete 1'));
    await tester.pumpAndSettle();

    expect(find.byType(PersonCreditsPage), findsOneWidget);
    expect(find.text('Film e serie interpretate'), findsOneWidget);
    expect(repository.personRequests.single.personId, 101);
    expect(repository.personRequests.single.role, PersonCreditRole.cast);
  });
}
