import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scena/domain/entities/enums.dart';
import 'package:scena/domain/entities/media_item.dart';

import '../support/test_harness.dart';

class _ManyMediaRepository extends FakeMediaRepository {
  @override
  Future<MediaPage> newReleases({
    required MediaType type,
    required DateTime from,
    int page = 1,
  }) async {
    return _page(type);
  }

  @override
  Future<MediaPage> topRated({required MediaType type, int page = 1}) async {
    return _page(type);
  }

  MediaPage _page(MediaType type) {
    final items = List.generate(
      20,
      (index) => MediaItem(
        tmdbId: 1000 + index,
        mediaType: type,
        title: 'Titolo $index',
        releaseDate: DateTime(2026, 12, 10),
        tmdbVoteAverage: 8,
      ),
    );
    return MediaPage(
      items: items,
      page: 1,
      totalPages: 1,
      totalResults: items.length,
    );
  }
}

void main() {
  testWidgets('Scopri mostra le quattro liste orizzontali', (tester) async {
    useViewport(tester, const Size(390, 844));
    final harness = await TestHarness.create();
    addTearDown(harness.dispose);

    await pumpScena(tester, harness);
    await tester.tap(find.text('Scopri'));
    await tester.pumpAndSettle();

    expect(find.text('Nuovi film in uscita'), findsOneWidget);
    expect(find.text('Nuove serie TV in uscita'), findsOneWidget);
    expect(find.text('Top 20 film più votati'), findsOneWidget);
    expect(find.text('Top 20 serie TV più votate'), findsOneWidget);

    final rows = tester.widgetList<ListView>(find.byType(ListView)).toList();
    expect(rows, hasLength(4));
    expect(rows.every((row) => row.scrollDirection == Axis.horizontal), isTrue);
  });

  testWidgets('una card di Scopri apre il dettaglio del titolo', (
    tester,
  ) async {
    useViewport(tester, const Size(390, 844));
    final harness = await TestHarness.create();
    addTearDown(harness.dispose);

    await pumpScena(tester, harness);
    await tester.tap(find.text('Scopri'));
    await tester.pumpAndSettle();

    final firstCard = find
        .descendant(
          of: find.byType(ListView).first,
          matching: find.byType(InkWell),
        )
        .first;
    await tester.tap(firstCard);
    await tester.pumpAndSettle();

    expect(find.text('Non è ancora nella tua libreria'), findsOneWidget);
    expect(find.text('Aggiungi alla libreria'), findsOneWidget);
  });

  testWidgets('le righe di Scopri si trascinano con il mouse', (tester) async {
    useViewport(tester, const Size(390, 844));
    final harness = await TestHarness.create();
    addTearDown(harness.dispose);

    await pumpScena(tester, harness);
    await tester.tap(find.text('Scopri'));
    await tester.pumpAndSettle();

    final row = find.byType(ListView).first;
    final controller = tester.widget<ListView>(row).controller!;
    expect(controller.offset, 0);

    await tester.drag(
      row,
      const Offset(-260, 0),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();

    expect(controller.offset, greaterThan(0));
  });

  testWidgets('su desktop le righe di Scopri usano la scrollbar', (
    tester,
  ) async {
    useViewport(tester, const Size(1280, 900));
    final harness = await TestHarness.create(
      mediaRepository: _ManyMediaRepository(),
    );
    addTearDown(harness.dispose);

    await pumpScena(tester, harness);
    await tester.tap(find.text('Scopri'));
    await tester.pumpAndSettle();

    final scrollbars = tester
        .widgetList<Scrollbar>(find.byType(Scrollbar))
        .toList();
    expect(scrollbars, hasLength(4));
    expect(
      scrollbars.every((scrollbar) => scrollbar.thumbVisibility ?? false),
      isTrue,
    );
    expect(find.byTooltip('Scorri a destra'), findsNothing);
    expect(find.byTooltip('Scorri a sinistra'), findsNothing);

    final row = find.byType(ListView).first;
    final controller = tester.widget<ListView>(row).controller!;
    expect(controller.hasClients, isTrue);
    expect(controller.position.maxScrollExtent, greaterThan(0));

    final scrollbarRect = tester.getRect(find.byType(Scrollbar).first);
    final listRect = tester.getRect(row);
    expect(scrollbarRect.bottom, greaterThan(listRect.bottom));
  });

  testWidgets('Scopri resta usabile su viewport desktop', (tester) async {
    useViewport(tester, const Size(1280, 900));
    final harness = await TestHarness.create();
    addTearDown(harness.dispose);

    await pumpScena(tester, harness);
    await tester.tap(find.text('Scopri'));
    await tester.pumpAndSettle();

    expect(find.text('Nuovi film in uscita'), findsOneWidget);
    expect(find.text('Top 20 serie TV più votate'), findsOneWidget);
    expect(find.byType(NavigationRail), findsOneWidget);
  });
}
