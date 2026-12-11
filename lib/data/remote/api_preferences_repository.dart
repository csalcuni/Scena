import '../../domain/entities/user_preferences.dart';
import '../../domain/repositories/preferences_repository.dart';
import 'api_client.dart';
import 'api_mappers.dart';

class ApiPreferencesRepository implements PreferencesRepository {
  const ApiPreferencesRepository(this._client);

  final ScenaApiClient _client;

  @override
  Future<UserPreferences> getPreferences() async {
    final payload = await _client.get('preferences');
    return preferencesFromJson(jsonMap(payload['preferences']));
  }

  @override
  Future<void> savePreferences(UserPreferences preferences) async {
    await _client.put('preferences', data: preferences.toJson());
  }
}
