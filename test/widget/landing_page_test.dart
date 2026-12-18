import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scena/core/theme/app_theme.dart';
import 'package:scena/features/landing/landing_page.dart';

import '../support/test_harness.dart';

Future<void> _pumpLanding(WidgetTester tester) async {
  final router = GoRouter(
    initialLocation: '/welcome',
    routes: [
      GoRoute(path: '/welcome', builder: (_, _) => const LandingPage()),
      GoRoute(
        path: '/login',
        builder: (_, _) => const Scaffold(body: Text('Accesso')),
      ),
      GoRoute(
        path: '/register',
        builder: (_, _) => const Scaffold(body: Text('Registrazione')),
      ),
    ],
  );

  await tester.pumpWidget(
    MaterialApp.router(
      theme: AppTheme.light(),
      routerConfig: router,
      locale: const Locale('it'),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('la landing presenta Scena e le tre fasi', (tester) async {
    useViewport(tester, const Size(1280, 900));
    await _pumpLanding(tester);

    expect(find.textContaining('La serata giusta'), findsOneWidget);
    expect(find.text('Come funziona'), findsOneWidget);
    expect(find.text('Dalla libreria alla serata.'), findsOneWidget);
    expect(find.textContaining('01 / LA LIBRERIA'), findsOneWidget);
    expect(find.textContaining('03 / LE PROPOSTE'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('la landing porta alla registrazione', (tester) async {
    useViewport(tester, const Size(1280, 900));
    await _pumpLanding(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Registrati'));
    await tester.pumpAndSettle();
    expect(find.text('Registrazione'), findsOneWidget);
  });

  testWidgets('la landing porta all’accesso', (tester) async {
    useViewport(tester, const Size(1280, 900));
    await _pumpLanding(tester);

    await tester.tap(find.widgetWithText(TextButton, 'Accedi').first);
    await tester.pumpAndSettle();
    expect(find.text('Accesso'), findsOneWidget);
  });

  testWidgets('la landing si impila su schermo stretto', (tester) async {
    useViewport(tester, const Size(390, 844));
    await _pumpLanding(tester);

    expect(find.textContaining('La serata giusta'), findsOneWidget);
    expect(find.text('Dalla libreria alla serata.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
