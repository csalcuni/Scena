import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config/app_config.dart';
import '../core/errors/app_exception.dart';
import '../data/remote/auth_session.dart';
import '../data/remote/auth_token_store.dart';
import 'providers.dart';

/// Stato di autenticazione verso il backend.
///
/// In modalità locale (senza `SCENA_API_BASE_URL`) restituisce una sessione
/// fittizia, così l'app continua a funzionare mentre Drift non è ancora stato
/// rimosso.
class SessionController extends AsyncNotifier<AuthSession?> {
  @override
  Future<AuthSession?> build() async {
    if (!AppConfig.usesApi) return const AuthSession.local();

    final client = ref.watch(apiClientProvider);
    final store = ref.watch(authTokenStoreProvider);
    client.onUnauthorized = handleUnauthorized;

    final saved = await store.read();
    if (saved == null) {
      client.token = null;
      return null;
    }

    if (saved.hasExpired) {
      client.token = null;
      await store.clear();
      return null;
    }

    client.token = saved.token;
    try {
      final payload = await client.get(
        'auth/me',
        notifyUnauthorized: false,
      );
      final user = _map(payload['user']);
      return AuthSession(
        token: saved.token,
        email: user['email'] as String? ?? saved.email,
        expiresAt: saved.expiresAt,
      );
    } on UnauthorizedException {
      client.token = null;
      await store.clear();
      return null;
    }
  }

  Future<void> login({
    required String email,
    required String password,
  }) async {
    final client = ref.read(apiClientProvider);
    final store = ref.read(authTokenStoreProvider);
    final previous = state;

    try {
      final payload = await client.post(
        'auth/login',
        data: {'email': email.trim(), 'password': password},
        notifyUnauthorized: false,
      );
      final token = payload['token'] as String? ?? '';
      if (token.isEmpty) {
        throw const ValidationException('Il server non ha restituito la sessione.');
      }
      final user = _map(payload['user']);
      final session = AuthSession(
        token: token,
        email: user['email'] as String? ?? email.trim(),
        expiresAt: _parseDate(payload['expiresAt']),
      );
      client.token = token;
      await store.write(session);
      _resetAccountData();
      state = AsyncData(session);
    } on Object {
      state = previous;
      rethrow;
    }
  }

  Future<void> logout() async {
    final store = ref.read(authTokenStoreProvider);
    if (AppConfig.usesApi) {
      final client = ref.read(apiClientProvider);
      try {
        // La revoca sul server non deve bloccare l'uscita se la rete è lenta.
        await client
            .post('auth/logout', notifyUnauthorized: false)
            .timeout(const Duration(seconds: 5));
      } on Object {
        // Anche se il server non risponde, in locale la sessione va chiusa.
      }
      client.token = null;
    }
    await store.clear();
    _resetAccountData();
    state = const AsyncData(null);
  }

  void handleUnauthorized() {
    if (!ref.mounted) return;
    if (state.value == null) return;
    final client = ref.read(apiClientProvider);
    client.token = null;
    unawaited(ref.read(authTokenStoreProvider).clear());
    _resetAccountData();
    state = const AsyncData(null);
  }

  /// Evita che i dati di un utente restino visibili dopo un cambio di account.
  void _resetAccountData() {
    ref.invalidate(libraryProvider);
    ref.invalidate(libraryListsProvider);
    ref.invalidate(dismissedSuggestionsProvider);
    ref.invalidate(imageConfigProvider);
    ref.invalidate(eveningRequestProvider);
    ref.invalidate(surpriseProvider);
    // `preferencesProvider` dipende da questa sessione: si ricarica da solo
    // quando lo stato qui cambia. Invalidarlo da qui crea una dipendenza
    // circolare (Riverpod la segnala in debug).
  }
}

final authTokenStoreProvider = Provider<AuthTokenStore>((ref) {
  return SharedPreferencesAuthTokenStore();
});

final sessionProvider = AsyncNotifierProvider<SessionController, AuthSession?>(
  SessionController.new,
);

Map<String, dynamic> _map(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return Map<String, dynamic>.from(value);
  return const {};
}

DateTime? _parseDate(Object? value) {
  if (value is String) return DateTime.tryParse(value);
  return null;
}
