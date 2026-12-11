import 'dart:convert';

import '../../core/errors/app_exception.dart';
import '../../domain/repositories/backup_repository.dart';
import 'api_client.dart';
import 'api_mappers.dart';

/// Esporta i dati presenti sul server nello stesso formato JSON usato dal
/// vecchio archivio locale (`scena-backup` v2), così un backup resta leggibile
/// anche dopo la migrazione.
///
/// L'importazione e la cancellazione totale arriveranno con l'endpoint di
/// import del backend: per ora sono disabilitate dall'interfaccia.
class ApiBackupRepository implements BackupRepository {
  const ApiBackupRepository(this._client);

  static const String format = 'scena-backup';
  static const int backupVersion = 2;

  final ScenaApiClient _client;

  @override
  Future<String> exportJson() async {
    final libraryPayload = await _client.get('library');
    final entries =
        jsonMapList(libraryPayload['entries']).map(entryFromJson).toList();
    final lists = jsonMapList(libraryPayload['lists']).map(listFromJson).toList();

    final preferencesPayload = await _client.get('preferences');
    final preferences = preferencesFromJson(
      jsonMap(preferencesPayload['preferences']),
    );

    final dismissedPayload = await _client.get('suggestions/dismissed');
    final dismissed = jsonMapList(dismissedPayload['suggestions']);

    final eventsPayloads = await Future.wait(
      entries.map(
        (item) => _client.get('entries/${item.entry.id}/events'),
      ),
    );

    final mediaByKey = <String, Map<String, dynamic>>{};
    for (final item in entries) {
      mediaByKey.putIfAbsent(item.media.key, () {
        final json = mediaToJson(item.media)
          ..['adult'] = item.media.isAdult
          ..['createdAt'] = item.media.createdAt?.toUtc().toIso8601String()
          ..['updatedAt'] = item.media.updatedAt?.toUtc().toIso8601String();
        return json;
      });
    }

    final listNameById = {for (final list in lists) list.id: list.name};
    final mediaKeyByEntry = {
      for (final item in entries) item.entry.id: item.media.key,
    };

    final events = <Map<String, dynamic>>[];
    for (var index = 0; index < entries.length; index++) {
      final mediaKey = mediaKeyByEntry[entries[index].entry.id];
      for (final event in jsonMapList(eventsPayloads[index]['events'])) {
        events.add({
          'entryMediaKey': mediaKey,
          'eventType': event['eventType'],
          'season': event['season'],
          'episode': event['episode'],
          'occurredAt': event['occurredAt'],
          'note': event['note'],
        });
      }
    }

    final data = <String, dynamic>{
      'format': format,
      'version': backupVersion,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'preferences': preferences.toJson(),
      'lists': lists
          .map(
            (list) => {
              'name': list.name,
              'isDefault': list.isDefault,
              'createdAt': list.createdAt.toUtc().toIso8601String(),
              'updatedAt': list.updatedAt.toUtc().toIso8601String(),
            },
          )
          .toList(growable: false),
      'mediaItems': mediaByKey.values.toList(growable: false),
      'libraryEntries': entries
          .map(
            (item) => {
              'mediaKey': item.media.key,
              'status': item.entry.status.value,
              'personalRating': item.entry.personalRating,
              'personalNote': item.entry.personalNote,
              'tags': item.entry.tags,
              'lists': item.entry.listIds
                  .map((id) => listNameById[id])
                  .whereType<String>()
                  .toList(growable: false),
              'currentSeason': item.entry.currentSeason,
              'currentEpisode': item.entry.currentEpisode,
              'lastActivityAt':
                  item.entry.lastActivityAt.toUtc().toIso8601String(),
              'createdAt': item.entry.createdAt.toUtc().toIso8601String(),
              'updatedAt': item.entry.updatedAt.toUtc().toIso8601String(),
            },
          )
          .toList(growable: false),
      'viewingEvents': events,
      'dismissedSuggestions': dismissed
          .map(
            (item) => {
              'tmdbId': item['tmdbId'],
              'mediaType': item['mediaType'],
              'reason': item['reason'],
              'dismissedAt': item['dismissedAt'],
            },
          )
          .toList(growable: false),
    };

    return const JsonEncoder.withIndent('  ').convert(data);
  }

  @override
  Future<BackupImportSummary> importJson(String json) async {
    throw const ValidationException(
      'L’importazione di un backup sul server condiviso non è ancora '
      'disponibile.',
    );
  }

  @override
  Future<void> clearAll() async {
    throw const ValidationException(
      'La cancellazione totale dal server condiviso non è ancora disponibile.',
    );
  }
}
