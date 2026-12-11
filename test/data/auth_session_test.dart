import 'package:flutter_test/flutter_test.dart';
import 'package:scena/data/remote/auth_session.dart';
import 'package:scena/data/remote/auth_token_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('AuthSession', () {
    test('sopravvive al giro JSON', () {
      final session = AuthSession(
        token: 'abc',
        email: 'tu@example.com',
        expiresAt: DateTime.utc(2027, 1, 8, 16, 50),
      );

      final restored = AuthSession.fromJson(session.toJson());

      expect(restored.token, 'abc');
      expect(restored.email, 'tu@example.com');
      expect(restored.expiresAt, DateTime.utc(2027, 1, 8, 16, 50));
      expect(restored.isLocal, isFalse);
    });

    test('riconosce una sessione scaduta', () {
      final expired = AuthSession(
        token: 'abc',
        email: 'tu@example.com',
        expiresAt: DateTime.now().subtract(const Duration(minutes: 1)),
      );

      expect(expired.hasExpired, isTrue);
      expect(const AuthSession.local().hasExpired, isFalse);
    });
  });

  group('MemoryAuthTokenStore', () {
    test('scrive, legge e cancella la sessione', () async {
      final store = MemoryAuthTokenStore();
      const session = AuthSession(token: 'abc', email: 'tu@example.com');

      expect(await store.read(), isNull);
      await store.write(session);
      expect((await store.read())?.token, 'abc');
      await store.clear();
      expect(await store.read(), isNull);
    });
  });

  group('SharedPreferencesAuthTokenStore', () {
    test('conserva la sessione fra le letture', () async {
      SharedPreferences.setMockInitialValues({});
      final store = SharedPreferencesAuthTokenStore();
      const session = AuthSession(token: 'abc', email: 'tu@example.com');

      await store.write(session);

      final restored = await SharedPreferencesAuthTokenStore().read();
      expect(restored?.token, 'abc');
      expect(restored?.email, 'tu@example.com');

      await store.clear();
      expect(await store.read(), isNull);
    });

    test('ignora valori corrotti o senza token', () async {
      SharedPreferences.setMockInitialValues({
        'scena.session': 'non-json',
      });
      expect(await SharedPreferencesAuthTokenStore().read(), isNull);

      SharedPreferences.setMockInitialValues({
        'scena.session': '{"email":"tu@example.com"}',
      });
      expect(await SharedPreferencesAuthTokenStore().read(), isNull);

      SharedPreferences.setMockInitialValues({
        'scena.session': '{"token":5,"email":true}',
      });
      expect(await SharedPreferencesAuthTokenStore().read(), isNull);
    });
  });
}
