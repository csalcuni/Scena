import '../../domain/entities/dismissed_suggestion.dart';
import '../../domain/repositories/library_repository.dart';
import 'api_client.dart';
import 'api_mappers.dart';

class ApiDismissedSuggestionRepository implements DismissedSuggestionRepository {
  const ApiDismissedSuggestionRepository(this._client);

  final ScenaApiClient _client;

  @override
  Future<List<DismissedSuggestion>> getAll() async {
    final payload = await _client.get('suggestions/dismissed');
    return jsonMapList(payload['suggestions'])
        .map(dismissedFromJson)
        .toList(growable: false);
  }

  @override
  Future<void> dismiss(DismissedSuggestion suggestion) async {
    await _client.post(
      'suggestions/dismissed',
      data: {
        'tmdbId': suggestion.tmdbId,
        'mediaType': suggestion.mediaType.value,
        'reason': suggestion.reason,
      },
    );
  }

  @override
  Future<void> clear() async {
    await _client.delete('suggestions/dismissed');
  }
}
