import '../../core/errors/app_exception.dart';
import '../../domain/entities/enums.dart';
import '../../domain/entities/library_entry.dart';
import '../../domain/entities/media_item.dart';
import '../../domain/entities/viewing_event.dart';
import '../../domain/repositories/library_repository.dart';
import 'api_client.dart';
import 'api_mappers.dart';

/// Libreria e storia di visione servite dal backend condiviso.
///
/// Il server non espone stream: ogni lettura è una GET e la UI aggiorna lo
/// stato con `ref.invalidate` dopo le scritture.
class ApiLibraryRepository implements LibraryRepository {
  const ApiLibraryRepository(this._client);

  final ScenaApiClient _client;

  @override
  Stream<List<LibraryEntryWithMedia>> watchAll() async* {
    yield await getAll();
  }

  @override
  Future<List<LibraryEntryWithMedia>> getAll() async {
    final payload = await _client.get('library');
    return jsonMapList(payload['entries'])
        .map(entryFromJson)
        .toList(growable: false);
  }

  @override
  Future<LibraryEntryWithMedia?> findById(String id) async {
    for (final item in await getAll()) {
      if (item.entry.id == id) return item;
    }
    return null;
  }

  @override
  Future<LibraryEntryWithMedia?> findByMedia({
    required MediaType type,
    required int tmdbId,
  }) async {
    for (final item in await getAll()) {
      if (item.media.mediaType == type && item.media.tmdbId == tmdbId) {
        return item;
      }
    }
    return null;
  }

  @override
  Future<LibraryEntryWithMedia> addMedia({
    required MediaItem media,
    required LibraryStatus status,
    int? currentSeason,
    int? currentEpisode,
    Set<String> listIds = const {},
  }) async {
    try {
      final payload = await _client.post(
        'library',
        data: {
          'media': mediaToJson(media),
          'status': status.value,
          'listIds': listIds.toList(growable: false),
          'currentSeason': ?currentSeason,
          'currentEpisode': ?currentEpisode,
        },
      );
      return entryFromJson(jsonMap(payload['entry']));
    } on ApiConflictException catch (error) {
      if (error.code == 'already_in_library') {
        final existing = jsonMap(error.payload['entry']);
        if (existing.isNotEmpty) return entryFromJson(existing);
      }
      rethrow;
    }
  }

  @override
  Future<LibraryEntry> saveEntry(LibraryEntry entry) async {
    final payload = await _client.patch(
      'entries/${entry.id}',
      data: {
        'personalRating': entry.personalRating,
        'personalNote': entry.personalNote,
        'tags': entry.tags,
        'currentSeason': entry.currentSeason,
        'currentEpisode': entry.currentEpisode,
      },
    );
    return entryFromJson(jsonMap(payload['entry'])).entry;
  }

  @override
  Future<LibraryEntry> changeStatus({
    required String entryId,
    required LibraryStatus status,
    String? note,
  }) async {
    final payload = await _client.post(
      'entries/$entryId/status',
      data: {
        'status': status.value,
        'note': ?note,
      },
    );
    return entryFromJson(jsonMap(payload['entry'])).entry;
  }

  @override
  Future<LibraryEntry> markProgress({
    required String entryId,
    required int season,
    required int episode,
  }) async {
    final payload = await _client.post(
      'entries/$entryId/progress',
      data: {'season': season, 'episode': episode},
    );
    return entryFromJson(jsonMap(payload['entry'])).entry;
  }

  @override
  Future<void> deleteEntry(String id) async {
    await _client.delete('entries/$id');
  }
}

class ApiViewingEventRepository implements ViewingEventRepository {
  const ApiViewingEventRepository(this._client);

  final ScenaApiClient _client;

  @override
  Future<void> add(ViewingEvent event) async {
    await _client.post(
      'entries/${event.libraryEntryId}/events',
      data: {
        'eventType': event.eventType.value,
        'season': ?event.season,
        'episode': ?event.episode,
        'occurredAt': event.occurredAt.toUtc().toIso8601String(),
        'note': ?event.note,
      },
    );
  }

  @override
  Future<List<ViewingEvent>> forEntry(String libraryEntryId) async {
    final payload = await _client.get('entries/$libraryEntryId/events');
    return jsonMapList(payload['events'])
        .map(eventFromJson)
        .toList(growable: false);
  }

  @override
  Stream<List<ViewingEvent>> watchForEntry(String libraryEntryId) async* {
    yield await forEntry(libraryEntryId);
  }
}
