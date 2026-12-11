import 'package:drift/drift.dart';

import '../../../core/errors/app_exception.dart';
import '../../../domain/entities/dismissed_suggestion.dart';
import '../../../domain/entities/enums.dart';
import '../../../domain/entities/library_entry.dart';
import '../../../domain/entities/library_list.dart';
import '../../../domain/entities/media_item.dart';
import '../../../domain/entities/viewing_event.dart';
import '../../../domain/repositories/library_repository.dart';
import '../drift/app_database.dart';

class DriftLibraryRepository implements LibraryRepository {
  const DriftLibraryRepository(this._database);

  final AppDatabase _database;

  @override
  Stream<List<LibraryEntryWithMedia>> watchAll() {
    final query = _joinQuery()
      ..orderBy([
        OrderingTerm.desc(_database.libraryEntries.lastActivityAt),
      ]);
    return query.watch().map(_mapRows);
  }

  @override
  Future<List<LibraryEntryWithMedia>> getAll() async {
    final query = _joinQuery()
      ..orderBy([
        OrderingTerm.desc(_database.libraryEntries.lastActivityAt),
      ]);
    return _mapRows(await query.get());
  }

  @override
  Future<LibraryEntryWithMedia?> findById(String id) {
    final localId = _localId(id);
    if (localId == null) return Future.value();
    return _find(_database.libraryEntries.id.equals(localId));
  }

  @override
  Future<LibraryEntryWithMedia?> findByMedia({
    required MediaType type,
    required int tmdbId,
  }) {
    return _find(
      _database.mediaItems.tmdbId.equals(tmdbId) &
          _database.mediaItems.mediaType.equals(type.value),
    );
  }

  @override
  Future<LibraryEntryWithMedia> addMedia({
    required MediaItem media,
    required LibraryStatus status,
    int? currentSeason,
    int? currentEpisode,
    Set<String> listIds = const {},
  }) async {
    return _database.transaction(() async {
      final now = DateTime.now();
      final mediaRow = await _upsertMedia(media, now);
      final existingEntry = await (_database.select(_database.libraryEntries)
            ..where((table) => table.mediaItemId.equals(mediaRow.id)))
          .getSingleOrNull();
      if (existingEntry == null) {
        await _database.into(_database.libraryEntries).insert(
              LibraryEntriesCompanion.insert(
                mediaItemId: mediaRow.id,
                status: status.value,
                currentSeason: Value(currentSeason),
                currentEpisode: Value(currentEpisode),
                lastActivityAt: now,
                createdAt: now,
                updatedAt: now,
              ),
            );
      }
      final entryRow = existingEntry ??
          await (_database.select(_database.libraryEntries)
                ..where((table) => table.mediaItemId.equals(mediaRow.id)))
              .getSingle();

      if (existingEntry == null && status == LibraryStatus.inProgress) {
        await _insertEvent(
          entryRow.id,
          ViewingEventType.started,
          season: _mediaFromRow(mediaRow).mediaType == MediaType.tv
              ? currentSeason ?? 1
              : null,
          episode: _mediaFromRow(mediaRow).mediaType == MediaType.tv
              ? currentEpisode ?? 1
              : null,
          occurredAt: now,
        );
      }

      final validListIds = await _validListIds(listIds);
      final targetListIds =
          validListIds.isEmpty ? {await _defaultListId(now)} : validListIds;
      for (final listId in targetListIds) {
        await _database.into(_database.libraryListEntries).insert(
              LibraryListEntriesCompanion.insert(
                listId: listId,
                libraryEntryId: entryRow.id,
                addedAt: now,
              ),
              mode: InsertMode.insertOrIgnore,
            );
      }

      return LibraryEntryWithMedia(
        entry: _entryFromRow(
          entryRow,
          listIds: await _listIdsForEntry(entryRow.id),
        ),
        media: _mediaFromRow(mediaRow),
      );
    });
  }

  @override
  Future<LibraryEntry> saveEntry(LibraryEntry entry) async {
    final id = _localId(entry.id);
    if (id == null) {
      throw const ValidationException('Titolo non presente in libreria.');
    }
    await (_database.update(_database.libraryEntries)
          ..where((table) => table.id.equals(id)))
        .write(
      LibraryEntriesCompanion(
        status: Value(entry.status.value),
        personalRating: Value(entry.personalRating),
        personalNote: Value(entry.personalNote),
        tagsJson: Value(LibraryEntry.tagsToJson(entry.tags)),
        currentSeason: Value(entry.currentSeason),
        currentEpisode: Value(entry.currentEpisode),
        lastActivityAt: Value(entry.lastActivityAt),
        updatedAt: Value(entry.updatedAt),
      ),
    );
    return entry;
  }

  @override
  Future<LibraryEntry> changeStatus({
    required String entryId,
    required LibraryStatus status,
    String? note,
  }) async {
    final id = _localId(entryId);
    if (id == null) {
      throw const ValidationException('Titolo non presente in libreria.');
    }
    return _database.transaction(() async {
      final row = await _entryWithMedia(id);
      if (row == null) {
        throw const ValidationException('Titolo non presente in libreria.');
      }
      final entryRow = row.readTable(_database.libraryEntries);
      final isTv = row.readTable(_database.mediaItems).mediaType == 'tv';
      final now = DateTime.now();
      final season = isTv ? (entryRow.currentSeason ?? 1) : entryRow.currentSeason;
      final episode =
          isTv ? (entryRow.currentEpisode ?? 1) : entryRow.currentEpisode;

      await (_database.update(_database.libraryEntries)
            ..where((table) => table.id.equals(id)))
          .write(
        LibraryEntriesCompanion(
          status: Value(status.value),
          currentSeason: Value(season),
          currentEpisode: Value(episode),
          personalNote: note == null
              ? const Value<String?>.absent()
              : Value<String?>(note),
          lastActivityAt: Value(now),
          updatedAt: Value(now),
        ),
      );

      final eventType = _eventForStatus(status, entryRow.status);
      if (eventType != null) {
        await _insertEvent(
          id,
          eventType,
          season: isTv ? season : null,
          episode: isTv ? episode : null,
          note: note,
          occurredAt: now,
        );
      }

      return _entryFromRow(
        await (_database.select(_database.libraryEntries)
              ..where((table) => table.id.equals(id)))
            .getSingle(),
        listIds: await _listIdsForEntry(id),
      );
    });
  }

  @override
  Future<LibraryEntry> markProgress({
    required String entryId,
    required int season,
    required int episode,
  }) async {
    final id = _localId(entryId);
    if (id == null) {
      throw const ValidationException('Titolo non presente in libreria.');
    }
    return _database.transaction(() async {
      final row = await _entryWithMedia(id);
      if (row == null) {
        throw const ValidationException('Titolo non presente in libreria.');
      }
      if (row.readTable(_database.mediaItems).mediaType != 'tv') {
        throw const ValidationException('Solo le serie hanno episodi.');
      }

      final now = DateTime.now();
      await (_database.update(_database.libraryEntries)
            ..where((table) => table.id.equals(id)))
          .write(
        LibraryEntriesCompanion(
          status: Value(LibraryStatus.inProgress.value),
          currentSeason: Value(season),
          currentEpisode: Value(episode + 1),
          lastActivityAt: Value(now),
          updatedAt: Value(now),
        ),
      );

      await _insertEvent(
        id,
        ViewingEventType.episodeWatched,
        season: season,
        episode: episode,
        occurredAt: now,
      );

      return _entryFromRow(
        await (_database.select(_database.libraryEntries)
              ..where((table) => table.id.equals(id)))
            .getSingle(),
        listIds: await _listIdsForEntry(id),
      );
    });
  }

  @override
  Future<void> deleteEntry(String id) async {
    final localId = _localId(id);
    if (localId == null) return;
    await (_database.delete(_database.libraryEntries)
          ..where((table) => table.id.equals(localId)))
        .go();
  }

  Future<TypedResult?> _entryWithMedia(int id) async {
    final rows = await (_database.select(_database.libraryEntries).join([
      innerJoin(
        _database.mediaItems,
        _database.mediaItems.id.equalsExp(_database.libraryEntries.mediaItemId),
      ),
    ])
          ..where(_database.libraryEntries.id.equals(id))
          ..limit(1))
        .get();
    return rows.isEmpty ? null : rows.first;
  }

  Future<void> _insertEvent(
    int entryId,
    ViewingEventType eventType, {
    int? season,
    int? episode,
    String? note,
    required DateTime occurredAt,
  }) async {
    await _database.into(_database.viewingEvents).insert(
          ViewingEventsCompanion.insert(
            libraryEntryId: entryId,
            eventType: eventType.value,
            season: Value(season),
            episode: Value(episode),
            occurredAt: occurredAt,
            note: Value(note),
          ),
        );
  }

  ViewingEventType? _eventForStatus(
    LibraryStatus status,
    String previousStatus,
  ) {
    switch (status) {
      case LibraryStatus.inProgress:
        return previousStatus == LibraryStatus.paused.value
            ? ViewingEventType.resumed
            : ViewingEventType.started;
      case LibraryStatus.paused:
        return ViewingEventType.paused;
      case LibraryStatus.completed:
        return ViewingEventType.completed;
      case LibraryStatus.abandoned:
        return ViewingEventType.abandoned;
      case LibraryStatus.toWatch:
        return null;
    }
  }

  int? _localId(String value) => int.tryParse(value);

  JoinedSelectStatement<HasResultSet, dynamic> _joinQuery() {
    return _database.select(_database.libraryEntries).join([
      innerJoin(
        _database.mediaItems,
        _database.mediaItems.id.equalsExp(_database.libraryEntries.mediaItemId),
      ),
      leftOuterJoin(
        _database.libraryListEntries,
        _database.libraryListEntries.libraryEntryId
            .equalsExp(_database.libraryEntries.id),
      ),
    ]);
  }

  Future<LibraryEntryWithMedia?> _find(Expression<bool> predicate) async {
    final query = _joinQuery()..where(predicate);
    final rows = await query.get();
    if (rows.isEmpty) return null;
    return _mapRows(rows).first;
  }

  Future<Set<int>> _listIdsForEntry(int entryId) async {
    final rows = await (_database.select(_database.libraryListEntries)
          ..where((table) => table.libraryEntryId.equals(entryId)))
        .get();
    return rows.map((row) => row.listId).toSet();
  }

  Future<Set<int>> _validListIds(Set<String> listIds) async {
    final numeric = listIds.map(_localId).whereType<int>().toSet();
    if (numeric.isEmpty) return const {};
    final rows = await (_database.select(_database.libraryLists)
          ..where((table) => table.id.isIn(numeric)))
        .get();
    return rows.map((row) => row.id).toSet();
  }

  Future<int> _defaultListId(DateTime now) async {
    final existingDefault = await (_database.select(_database.libraryLists)
          ..where((table) => table.isDefault.equals(true)))
        .getSingleOrNull();
    if (existingDefault != null) return existingDefault.id;

    final namedDefault = await (_database.select(_database.libraryLists)
          ..where(
            (table) => table.name.lower().equals(
                  LibraryList.defaultName.toLowerCase(),
                ),
          ))
        .getSingleOrNull();
    if (namedDefault != null) {
      await (_database.update(_database.libraryLists)
            ..where((table) => table.id.equals(namedDefault.id)))
          .write(const LibraryListsCompanion(isDefault: Value(true)));
      return namedDefault.id;
    }

    return _database.into(_database.libraryLists).insert(
          LibraryListsCompanion.insert(
            name: LibraryList.defaultName,
            isDefault: const Value(true),
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  Future<MediaItemRow> _upsertMedia(MediaItem media, DateTime now) async {
    final existing = await (_database.select(_database.mediaItems)
          ..where(
            (table) =>
                table.tmdbId.equals(media.tmdbId) &
                table.mediaType.equals(media.mediaType.value),
          ))
        .getSingleOrNull();
    final companion = MediaItemsCompanion.insert(
      tmdbId: media.tmdbId,
      mediaType: media.mediaType.value,
      title: media.title,
      originalTitle: Value(media.originalTitle),
      posterPath: Value(media.posterPath),
      backdropPath: Value(media.backdropPath),
      overview: Value(media.overview),
      releaseDate: Value(media.releaseDate?.toIso8601String()),
      runtimeMinutes: Value(media.runtimeMinutes),
      genresJson: Value(Genre.listToJson(media.genres)),
      tmdbVoteAverage: Value(media.tmdbVoteAverage),
      numberOfSeasons: Value(media.numberOfSeasons),
      numberOfEpisodes: Value(media.numberOfEpisodes),
      episodeRuntimeMinutes: Value(media.episodeRuntimeMinutes),
      tvStatus: Value(media.tvStatus),
      isAdult: Value(media.isAdult),
      createdAt: now,
      updatedAt: now,
    );
    if (existing == null) {
      final id = await _database.into(_database.mediaItems).insert(companion);
      return (await (_database.select(_database.mediaItems)
                ..where((table) => table.id.equals(id)))
              .getSingle());
    }
    await (_database.update(_database.mediaItems)
          ..where((table) => table.id.equals(existing.id)))
        .write(
      companion.copyWith(
        createdAt: Value(existing.createdAt),
        updatedAt: Value(now),
      ),
    );
    return (await (_database.select(_database.mediaItems)
              ..where((table) => table.id.equals(existing.id)))
          .getSingle());
  }

  List<LibraryEntryWithMedia> _mapRows(
    List<TypedResult> rows,
  ) {
    final order = <int>[];
    final mediaByEntry = <int, MediaItem>{};
    final entryById = <int, LibraryEntryRow>{};
    final listIdsByEntry = <int, Set<int>>{};

    for (final row in rows) {
      final entryRow = row.readTable(_database.libraryEntries);
      final mediaRow = row.readTable(_database.mediaItems);
      final listRow = row.readTableOrNull(_database.libraryListEntries);

      if (!entryById.containsKey(entryRow.id)) {
        order.add(entryRow.id);
        entryById[entryRow.id] = entryRow;
        mediaByEntry[entryRow.id] = _mediaFromRow(mediaRow);
        listIdsByEntry[entryRow.id] = <int>{};
      }
      if (listRow != null) {
        listIdsByEntry[entryRow.id]!.add(listRow.listId);
      }
    }

    return order
        .map(
          (id) => LibraryEntryWithMedia(
            entry: _entryFromRow(
              entryById[id]!,
              listIds: listIdsByEntry[id] ?? const {},
            ),
            media: mediaByEntry[id]!,
          ),
        )
        .toList(growable: false);
  }

  LibraryEntry _entryFromRow(
    LibraryEntryRow row, {
    Set<int> listIds = const {},
  }) {
    return LibraryEntry(
      id: row.id.toString(),
      mediaItemId: row.mediaItemId,
      status: LibraryStatus.fromValue(row.status),
      personalRating: row.personalRating,
      personalNote: row.personalNote,
      tags: LibraryEntry.tagsFromJson(row.tagsJson),
      listIds: listIds.map((id) => id.toString()).toSet(),
      currentSeason: row.currentSeason,
      currentEpisode: row.currentEpisode,
      lastActivityAt: row.lastActivityAt,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
    );
  }

  MediaItem _mediaFromRow(MediaItemRow row) {
    return MediaItem(
      localId: row.id,
      tmdbId: row.tmdbId,
      mediaType: MediaType.fromValue(row.mediaType),
      title: row.title,
      originalTitle: row.originalTitle,
      posterPath: row.posterPath,
      backdropPath: row.backdropPath,
      overview: row.overview,
      releaseDate: _parseDate(row.releaseDate),
      runtimeMinutes: row.runtimeMinutes,
      genres: Genre.listFromJson(row.genresJson),
      tmdbVoteAverage: row.tmdbVoteAverage,
      numberOfSeasons: row.numberOfSeasons,
      numberOfEpisodes: row.numberOfEpisodes,
      episodeRuntimeMinutes: row.episodeRuntimeMinutes,
      tvStatus: row.tvStatus,
      isAdult: row.isAdult,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
    );
  }

  DateTime? _parseDate(String? value) {
    if (value == null || value.isEmpty) return null;
    return DateTime.tryParse(value);
  }
}

class DriftViewingEventRepository implements ViewingEventRepository {
  const DriftViewingEventRepository(this._database);

  final AppDatabase _database;

  @override
  Future<void> add(ViewingEvent event) async {
    final entryId = int.tryParse(event.libraryEntryId);
    if (entryId == null) return;
    await _database.into(_database.viewingEvents).insert(
          ViewingEventsCompanion.insert(
            libraryEntryId: entryId,
            eventType: event.eventType.value,
            season: Value(event.season),
            episode: Value(event.episode),
            occurredAt: event.occurredAt,
            note: Value(event.note),
          ),
        );
  }

  @override
  Future<List<ViewingEvent>> forEntry(String libraryEntryId) async {
    final id = int.tryParse(libraryEntryId);
    if (id == null) return const [];
    final query = _database.select(_database.viewingEvents)
      ..where((table) => table.libraryEntryId.equals(id))
      ..orderBy([(table) => OrderingTerm.desc(table.occurredAt)]);
    return (await query.get()).map(_map).toList(growable: false);
  }

  @override
  Stream<List<ViewingEvent>> watchForEntry(String libraryEntryId) {
    final id = int.tryParse(libraryEntryId);
    if (id == null) return Stream.value(const []);
    final query = _database.select(_database.viewingEvents)
      ..where((table) => table.libraryEntryId.equals(id))
      ..orderBy([(table) => OrderingTerm.desc(table.occurredAt)]);
    return query.watch().map(
          (rows) => rows.map(_map).toList(growable: false),
        );
  }

  ViewingEvent _map(ViewingEventRow row) {
    return ViewingEvent(
      id: row.id.toString(),
      libraryEntryId: row.libraryEntryId.toString(),
      eventType: ViewingEventType.fromValue(row.eventType),
      season: row.season,
      episode: row.episode,
      occurredAt: row.occurredAt,
      note: row.note,
    );
  }
}

class DriftDismissedSuggestionRepository
    implements DismissedSuggestionRepository {
  const DriftDismissedSuggestionRepository(this._database);

  final AppDatabase _database;

  @override
  Future<List<DismissedSuggestion>> getAll() async {
    final query = _database.select(_database.dismissedSuggestions)
      ..orderBy([(table) => OrderingTerm.desc(table.dismissedAt)]);
    final rows = await query.get();
    return rows
        .map(
          (row) => DismissedSuggestion(
            id: row.id.toString(),
            tmdbId: row.tmdbId,
            mediaType: MediaType.fromValue(row.mediaType),
            reason: row.reason,
            dismissedAt: row.dismissedAt,
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<void> dismiss(DismissedSuggestion suggestion) async {
    await _database.into(_database.dismissedSuggestions).insert(
          DismissedSuggestionsCompanion.insert(
            tmdbId: suggestion.tmdbId,
            mediaType: suggestion.mediaType.value,
            reason: suggestion.reason,
            dismissedAt: suggestion.dismissedAt,
          ),
        );
  }

  @override
  Future<void> clear() async {
    await _database.delete(_database.dismissedSuggestions).go();
  }
}
