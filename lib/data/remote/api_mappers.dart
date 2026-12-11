import '../../domain/entities/dismissed_suggestion.dart';
import '../../domain/entities/enums.dart';
import '../../domain/entities/library_entry.dart';
import '../../domain/entities/library_list.dart';
import '../../domain/entities/media_item.dart';
import '../../domain/entities/user_preferences.dart';
import '../../domain/entities/viewing_event.dart';

/// Traduce il JSON del backend (camelCase, UUID, date ISO-8601) nelle entità di
/// dominio. Le conversioni stanno in un solo punto, così i repository restano
/// leggeri.

Map<String, dynamic> _map(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return Map<String, dynamic>.from(value);
  return const {};
}

List<Map<String, dynamic>> _mapList(Object? value) {
  if (value is! List) return const [];
  return value.map(_map).toList(growable: false);
}

/// Varianti pubbliche usate dai repository per navigare il JSON grezzo.
Map<String, dynamic> jsonMap(Object? value) => _map(value);

List<Map<String, dynamic>> jsonMapList(Object? value) => _mapList(value);

DateTime _date(Object? value, {DateTime? fallback}) {
  return _parseDate(value) ??
      fallback ??
      DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
}

DateTime? _nullableDate(Object? value) => _parseDate(value);

DateTime? _parseDate(Object? value) {
  if (value is! String) return null;
  final raw = value.trim();
  if (raw.isEmpty) return null;
  if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(raw)) {
    return DateTime.tryParse('${raw}T00:00:00Z');
  }
  return DateTime.tryParse(raw);
}

int? _int(Object? value) => value is num ? value.toInt() : null;

List<String> _strings(Object? value) {
  if (value is! List) return const [];
  return value.whereType<String>().toList(growable: false);
}

MediaItem mediaFromJson(Map<String, dynamic> json) {
  final genresValue = json['genres'];
  final genres = genresValue is List
      ? genresValue
          .whereType<Map>()
          .map((item) => Genre.fromJson(Map<String, dynamic>.from(item)))
          .toList(growable: false)
      : const <Genre>[];

  return MediaItem(
    localId: _int(json['localId']),
    tmdbId: _int(json['tmdbId']) ?? 0,
    mediaType: MediaType.fromValue(json['mediaType'] as String? ?? 'movie'),
    title: json['title'] as String? ?? '',
    originalTitle: json['originalTitle'] as String?,
    posterPath: json['posterPath'] as String?,
    backdropPath: json['backdropPath'] as String?,
    overview: json['overview'] as String? ?? '',
    releaseDate: _nullableDate(json['releaseDate']),
    runtimeMinutes: _int(json['runtimeMinutes']),
    genres: genres,
    tmdbVoteAverage: (json['tmdbVoteAverage'] as num?)?.toDouble() ?? 0,
    numberOfSeasons: _int(json['numberOfSeasons']),
    numberOfEpisodes: _int(json['numberOfEpisodes']),
    episodeRuntimeMinutes: _int(json['episodeRuntimeMinutes']),
    tvStatus: json['tvStatus'] as String?,
    isAdult: json['isAdult'] as bool? ?? false,
    createdAt: _nullableDate(json['createdAt']),
    updatedAt: _nullableDate(json['updatedAt']),
  );
}

LibraryEntryWithMedia entryFromJson(Map<String, dynamic> json) {
  final entry = LibraryEntry(
    id: json['id'] as String? ?? '',
    status: LibraryStatus.fromValue(json['status'] as String? ?? 'to_watch'),
    personalRating: _int(json['personalRating']),
    personalNote: json['personalNote'] as String?,
    tags: _strings(json['tags']),
    listIds: _strings(json['listIds']).toSet(),
    currentSeason: _int(json['currentSeason']),
    currentEpisode: _int(json['currentEpisode']),
    lastActivityAt: _date(json['lastActivityAt']),
    createdAt: _date(json['createdAt']),
    updatedAt: _date(json['updatedAt']),
  );
  return LibraryEntryWithMedia(
    entry: entry,
    media: mediaFromJson(_map(json['media'])),
  );
}

LibraryList listFromJson(Map<String, dynamic> json) {
  return LibraryList(
    id: json['id'] as String? ?? '',
    name: json['name'] as String? ?? '',
    isDefault: json['isDefault'] as bool? ?? false,
    createdAt: _date(json['createdAt']),
    updatedAt: _date(json['updatedAt']),
  );
}

ViewingEvent eventFromJson(Map<String, dynamic> json) {
  return ViewingEvent(
    id: json['id'] as String?,
    libraryEntryId: json['libraryEntryId'] as String? ?? '',
    eventType: ViewingEventType.fromValue(
      json['eventType'] as String? ?? 'started',
    ),
    season: _int(json['season']),
    episode: _int(json['episode']),
    occurredAt: _date(json['occurredAt']),
    note: json['note'] as String?,
  );
}

DismissedSuggestion dismissedFromJson(Map<String, dynamic> json) {
  return DismissedSuggestion(
    id: json['id'] as String?,
    tmdbId: _int(json['tmdbId']) ?? 0,
    mediaType: MediaType.fromValue(json['mediaType'] as String? ?? 'movie'),
    reason: json['reason'] as String? ?? '',
    dismissedAt: _date(json['dismissedAt']),
  );
}

UserPreferences preferencesFromJson(Map<String, dynamic> json) {
  return UserPreferences.fromJson(json);
}

/// Corpo di `POST /v1/library`: solo i campi che il server conosce.
Map<String, dynamic> mediaToJson(MediaItem media) {
  return {
    'tmdbId': media.tmdbId,
    'mediaType': media.mediaType.value,
    'title': media.title,
    'originalTitle': media.originalTitle,
    'posterPath': media.posterPath,
    'backdropPath': media.backdropPath,
    'overview': media.overview,
    'releaseDate': _dateOnly(media.releaseDate),
    'runtimeMinutes': media.runtimeMinutes,
    'numberOfSeasons': media.numberOfSeasons,
    'numberOfEpisodes': media.numberOfEpisodes,
    'episodeRuntimeMinutes': media.episodeRuntimeMinutes,
    'tvStatus': media.tvStatus,
    'tmdbVoteAverage': media.tmdbVoteAverage,
    'isAdult': media.isAdult,
    'genres': media.genres
        .map((genre) => {'id': genre.id, 'name': genre.name})
        .toList(growable: false),
  };
}

String? _dateOnly(DateTime? value) {
  if (value == null) return null;
  final year = value.year.toString().padLeft(4, '0');
  final month = value.month.toString().padLeft(2, '0');
  final day = value.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}
