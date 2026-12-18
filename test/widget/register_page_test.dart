import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scena/app/session.dart';
import 'package:scena/core/errors/app_exception.dart';
import 'package:scena/core/theme/app_theme.dart';
import 'package:scena/data/remote/auth_session.dart';
import 'package:scena/features/auth/register_page.dart';
import 'package:scena/features/auth/verify_registration_page.dart';

class _FakeSessionController extends SessionController {
  _FakeSessionController({this.registerFailure, this.verifyFailure});

  final Object? registerFailure;
  final Object? verifyFailure;
  String? registeredEmail;
  String? registeredPassword;
  String? verifiedEmail;
  String? verifiedCode;
  var resent = 0;

  @override
  Future<AuthSession?> build() async => null;

  @override
  Future<void> register({
    required String email,
    required String password,
  }) async {
    registeredEmail = email;
    registeredPassword = password;
    final error = registerFailure;
    if (error != null) throw error;
  }

  @override
  Future<void> resendRegistrationCode({required String email}) async {
    resent += 1;
  }

  @override
  Future<void> verifyRegistration({
    required String email,
    required String code,
  }) async {
    verifiedEmail = email;
    verifiedCode = code;
    final error = verifyFailure;
    if (error != null) throw error;
    state = AsyncData(AuthSession(token: 'token', email: email));
  }
}

Future<void> _pump(
  WidgetTester tester,
  SessionController controller, {
  String initialLocation = '/register',
}) async {
  final router = GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(path: '/register', builder: (_, _) => const RegisterPage()),
      GoRoute(
        path: '/register/verify',
        builder: (_, state) => VerifyRegistrationPage(
          email: state.uri.queryParameters['email'] ?? '',
        ),
      ),
      GoRoute(path: '/login', builder: (_, _) => const Scaffold(body: Text('Login'))),
      GoRoute(path: '/', builder: (_, _) => const Scaffold(body: Text('Home'))),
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
  testWidgets('la registrazione valida i campi vuoti', (tester) async {
    final controller = _FakeSessionController();
    await _pump(tester, controller);

    await tester.tap(find.text('Registrati'));
    await tester.pumpAndSettle();

    expect(find.text('Inserisci l’email.'), findsOneWidget);
    expect(find.text('Inserisci la password.'), findsOneWidget);
    expect(find.text('Conferma la password.'), findsOneWidget);
    expect(controller.registeredEmail, isNull);
  });

  testWidgets('la conferma password deve coincidere', (tester) async {
    final controller = _FakeSessionController();
    await _pump(tester, controller);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'tu@example.com');
    await tester.enterText(fields.at(1), 'password-lunga');
    await tester.enterText(fields.at(2), 'password-diversa');
    await tester.tap(find.text('Registrati'));
    await tester.pumpAndSettle();

    expect(find.text('Le password non coincidono.'), findsOneWidget);
    expect(controller.registeredEmail, isNull);
  });

  testWidgets('con dati validi si passa alla conferma del codice', (
    tester,
  ) async {
    final controller = _FakeSessionController();
    await _pump(tester, controller);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), ' tu@example.com ');
    await tester.enterText(fields.at(1), 'password-lunga');
    await tester.enterText(fields.at(2), 'password-lunga');
    await tester.tap(find.text('Registrati'));
    await tester.pumpAndSettle();

    expect(find.text('Conferma la tua email'), findsOneWidget);
    expect(controller.registeredEmail, 'tu@example.com');
    expect(controller.registeredPassword, 'password-lunga');
  });

  testWidgets('un errore del server resta visibile', (tester) async {
    final controller = _FakeSessionController(
      registerFailure: const ApiConflictException(
        'Esiste già un account con questa email.',
        code: 'email_already_registered',
      ),
    );
    await _pump(tester, controller);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'tu@example.com');
    await tester.enterText(fields.at(1), 'password-lunga');
    await tester.enterText(fields.at(2), 'password-lunga');
    await tester.tap(find.text('Registrati'));
    await tester.pumpAndSettle();

    expect(find.text('Esiste già un account con questa email.'), findsOneWidget);
    expect(find.text('Registrati'), findsOneWidget);
  });

  testWidgets('codice confermato: si entra nella home', (tester) async {
    final controller = _FakeSessionController();
    await _pump(
      tester,
      controller,
      initialLocation: '/register/verify?email=tu%40example.com',
    );

    await tester.enterText(find.byType(TextFormField), '123456');
    await tester.tap(find.text('Conferma'));
    await tester.pumpAndSettle();

    expect(find.text('Home'), findsOneWidget);
    expect(controller.verifiedEmail, 'tu@example.com');
    expect(controller.verifiedCode, '123456');
  });

  testWidgets('codice errato: messaggio del server', (tester) async {
    final controller = _FakeSessionController(
      verifyFailure: const ValidationException(
        'Codice non valido o scaduto. Richiedine uno nuovo.',
      ),
    );
    await _pump(
      tester,
      controller,
      initialLocation: '/register/verify?email=tu%40example.com',
    );

    await tester.enterText(find.byType(TextFormField), '000000');
    await tester.tap(find.text('Conferma'));
    await tester.pumpAndSettle();

    expect(
      find.text('Codice non valido o scaduto. Richiedine uno nuovo.'),
      findsOneWidget,
    );
  });

  testWidgets('reinvia codice: chiama il server e mostra l’avviso', (
    tester,
  ) async {
    final controller = _FakeSessionController();
    await _pump(
      tester,
      controller,
      initialLocation: '/register/verify?email=tu%40example.com',
    );

    await tester.tap(find.text('Non l’hai ricevuto? Reinvia il codice'));
    await tester.pumpAndSettle();

    expect(controller.resent, 1);
    expect(
      find.text('Se l’email è in attesa, ti abbiamo inviato un nuovo codice.'),
      findsOneWidget,
    );
  });
}
