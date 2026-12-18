import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scena/app/session.dart';
import 'package:scena/core/errors/app_exception.dart';
import 'package:scena/core/theme/app_theme.dart';
import 'package:scena/data/remote/auth_session.dart';
import 'package:scena/features/auth/login_page.dart';

class _FakeSessionController extends SessionController {
  _FakeSessionController({this.failure});

  final Object? failure;
  String? lastEmail;
  String? lastPassword;

  @override
  Future<AuthSession?> build() async => null;

  @override
  Future<void> login({
    required String email,
    required String password,
  }) async {
    lastEmail = email;
    lastPassword = password;
    final error = failure;
    if (error != null) throw error;
    state = AsyncData(AuthSession(token: 'token', email: email.trim()));
  }
}

Future<void> _pumpLogin(
  WidgetTester tester,
  SessionController controller,
) async {
  final router = GoRouter(
    initialLocation: '/login',
    routes: [
      GoRoute(path: '/login', builder: (_, _) => const LoginPage()),
      GoRoute(
        path: '/',
        builder: (_, _) => const Scaffold(body: Text('Home')),
      ),
      GoRoute(
        path: '/register',
        builder: (_, _) => const Scaffold(body: Text('Registrazione')),
      ),
    ],
  );

  await tester.pumpWidget(
    ProviderScope(
      overrides: [sessionProvider.overrideWith(() => controller)],
      child: MaterialApp.router(
        theme: AppTheme.light(),
        routerConfig: router,
        locale: const Locale('it'),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('la schermata di accesso valida i campi vuoti', (tester) async {
    final controller = _FakeSessionController();
    await _pumpLogin(tester, controller);

    expect(find.text('Accedi a Scena'), findsOneWidget);
    await tester.tap(find.text('Accedi'));
    await tester.pumpAndSettle();

    expect(find.text('Inserisci l’email.'), findsOneWidget);
    expect(find.text('Inserisci la password.'), findsOneWidget);
    expect(controller.lastEmail, isNull);
  });

  testWidgets('un errore del server resta visibile nella pagina', (
    tester,
  ) async {
    final controller = _FakeSessionController(
      failure: const ValidationException('Email o password non corretti.'),
    );
    await _pumpLogin(tester, controller);

    await tester.enterText(
      find.byType(TextFormField).first,
      'tu@example.com',
    );
    await tester.enterText(find.byType(TextFormField).last, 'segreta');
    await tester.tap(find.text('Accedi'));
    await tester.pumpAndSettle();

    expect(find.text('Email o password non corretti.'), findsOneWidget);
    expect(find.text('Accedi'), findsOneWidget);
    expect(controller.lastEmail, 'tu@example.com');
    expect(controller.lastPassword, 'segreta');
  });

  testWidgets('con credenziali valide si entra nella home', (tester) async {
    final controller = _FakeSessionController();
    await _pumpLogin(tester, controller);

    await tester.enterText(
      find.byType(TextFormField).first,
      ' tu@example.com ',
    );
    await tester.enterText(find.byType(TextFormField).last, 'segreta');
    await tester.tap(find.text('Accedi'));
    await tester.pumpAndSettle();

    expect(find.text('Home'), findsOneWidget);
    expect(controller.lastEmail, ' tu@example.com ');
    expect(controller.lastPassword, 'segreta');
  });

  testWidgets('il pulsante Registrati apre la registrazione', (tester) async {
    await _pumpLogin(tester, _FakeSessionController());

    await tester.tap(find.text('Registrati'));
    await tester.pumpAndSettle();

    expect(find.text('Registrazione'), findsOneWidget);
  });
}
