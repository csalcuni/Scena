import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scena/core/errors/app_exception.dart';
import 'package:scena/data/remote/api_backup_repository.dart';
import 'package:scena/data/remote/api_client.dart';
import 'package:scena/data/remote/api_dismissed_repository.dart';
import 'package:scena/data/remote/api_library_list_repository.dart';
import 'package:scena/data/remote/api_library_repository.dart';
import 'package:scena/data/remote/api_mappers.dart';
import 'package:scena/data/remote/api_preferences_repository.dart';
import 'package:scena/data/tmdb/datasources/tmdb_api_client.dart';
import 'package:scena/domain/entities/dismissed_suggestion.dart';
import 'package:scena/domain/entities/enums.dart';
import 'package:scena/domain/entities/genre_catalog.dart';
import 'package:scena/domain/entities/media_item.dart';
import 'package:scena/domain/entities/user_preferences.dart';

/// Smoke test contro un backend vero. Salta se non ci sono credenziali.
///
/// ```bash
/// cd server
/// npm run create-user -- e2e@scena.test 'password-lunga'
/// cd ..
/// E2E_EMAIL=e2e@scena.test E2E_PASSWORD='password-lunga' \
///   flutter test test/e2e_smoke_test.dart
/// ```
///
/// Usa un titolo con tmdbId 603 e una serie con 1399: vanno bene su qualunque
/// account di test perché il test rimuove le voci che crea.
void main() {
  final email = Platform.environment['E2E_EMAIL'];
  final password = Platform.environment['E2E_PASSWORD'];
  final baseUrl =
      Platform.environment['E2E_API_BASE'] ?? 'http://127.0.0.1:8788';
  final missingCredentials = email == null || password == null;

  test(
    'giro completo sul backend reale',
    () async {
      final client = ScenaApiClient(baseUrl: baseUrl);
      final login = await client.post(
        'auth/login',
        data: {'email': email, 'password': password},
        notifyUnauthorized: false,
      );
      client.token = login['token'] as String;
      expect(jsonMap(login['user'])['email'], email);
      expect((await client.get('auth/me'))['user'], isNotNull);

      final library = ApiLibraryRepository(client);
      final lists = ApiLibraryListRepository(client);
      final preferences = ApiPreferencesRepository(client);
      final dismissed = ApiDismissedSuggestionRepository(client);

      final allLists = await lists.getAll();
      final defaultList = allLists.firstWhere((list) => list.isDefault);
      expect(defaultList.name, 'Da vedere');

      final movie = MediaItem(
        tmdbId: 603,
        mediaType: MediaType.movie,
        title: 'The Matrix (E2E)',
        originalTitle: 'The Matrix',
        overview: 'Test end-to-end.',
        releaseDate: DateTime(1999, 3, 31),
        runtimeMinutes: 136,
        genres: GenreCatalog.byIds(const [28, 878]),
        tmdbVoteAverage: 8.2,
      );

      final added = await library.addMedia(
        media: movie,
        status: LibraryStatus.toWatch,
        listIds: {defaultList.id},
      );
      expect(added.entry.status, LibraryStatus.toWatch);
      expect(added.entry.listIds, contains(defaultList.id));
      expect(added.media.title, movie.title);
      expect(added.media.releaseDate?.year, 1999);

      final duplicate = await library.addMedia(
        media: movie,
        status: LibraryStatus.toWatch,
      );
      expect(duplicate.entry.id, added.entry.id);

      final started = await library.changeStatus(
        entryId: added.entry.id,
        status: LibraryStatus.inProgress,
      );
      expect(started.status, LibraryStatus.inProgress);

      final completed = await library.changeStatus(
        entryId: added.entry.id,
        status: LibraryStatus.completed,
      );
      expect(completed.status, LibraryStatus.completed);

      final saved = await library.saveEntry(
        completed.copyWith(
          personalRating: 9,
          personalNote: 'Note E2E',
          tags: const ['e2e'],
        ),
      );
      expect(saved.personalRating, 9);
      expect(saved.personalNote, 'Note E2E');
      expect(saved.tags, ['e2e']);

      final custom = await lists.create(
        'E2E ${DateTime.now().millisecondsSinceEpoch}',
      );
      await lists.setEntryLists(added.entry.id, {defaultList.id, custom.id});
      final refreshed = await library.findById(added.entry.id);
      expect(
        refreshed?.entry.listIds,
        containsAll([defaultList.id, custom.id]),
      );
      await lists.rename(custom.id, '${custom.name} rinominata');
      await lists.delete(custom.id);
      expect(
        (await lists.getAll()).any((list) => list.id == custom.id),
        isFalse,
      );

      final eventPayload = await client.get(
        'entries/${added.entry.id}/events',
      );
      expect(
        jsonMapList(eventPayload['events']).length,
        greaterThanOrEqualTo(2),
      );

      final series = MediaItem(
        tmdbId: 1399,
        mediaType: MediaType.tv,
        title: 'Il Trono di Spade (E2E)',
        overview: 'Test episodi.',
        releaseDate: DateTime(2011, 4, 17),
        numberOfSeasons: 8,
        numberOfEpisodes: 73,
        episodeRuntimeMinutes: 57,
        genres: GenreCatalog.byIds(const [18, 10765]),
        tmdbVoteAverage: 8.4,
      );
      final seriesAdded = await library.addMedia(
        media: series,
        status: LibraryStatus.inProgress,
        currentSeason: 1,
        currentEpisode: 1,
      );
      final advanced = await library.markProgress(
        entryId: seriesAdded.entry.id,
        season: 1,
        episode: 1,
      );
      expect(advanced.status, LibraryStatus.inProgress);
      expect(advanced.currentSeason, 1);
      expect(advanced.currentEpisode, 2);

      await dismissed.dismiss(
        DismissedSuggestion(
          tmdbId: 999001,
          mediaType: MediaType.movie,
          reason: 'E2E',
          dismissedAt: DateTime.now(),
        ),
      );
      expect(await dismissed.getAll(), hasLength(1));
      await dismissed.clear();
      expect(await dismissed.getAll(), isEmpty);

      await preferences.savePreferences(
        const UserPreferences(
          preferredGenres: [28, 878],
          preferredRuntimeMinutes: 95,
          themeMode: AppThemeMode.dark,
          onboardingCompleted: true,
        ),
      );
      final restored = await preferences.getPreferences();
      expect(restored.preferredGenres, [28, 878]);
      expect(restored.preferredRuntimeMinutes, 95);
      expect(restored.themeMode, AppThemeMode.dark);

      final tmdb = TmdbApiClient(
        TmdbClientOptions(
          baseUrl: '$baseUrl/v1/tmdb',
          language: 'it-IT',
          usesProxy: true,
        ),
        dio: client.tmdbDio,
      );
      final search = await tmdb.searchMovies('matrix');
      expect(search['results'], isA<List>());

      final backup = await ApiBackupRepository(client).exportJson();
      final backupJson = jsonDecode(backup) as Map<String, dynamic>;
      expect(backupJson['format'], 'scena-backup');
      expect(backupJson['version'], 2);
      expect(jsonMapList(backupJson['libraryEntries']), isNotEmpty);
      expect(jsonMapList(backupJson['mediaItems']), isNotEmpty);
      expect(jsonMapList(backupJson['viewingEvents']), isNotEmpty);
      expect(backupJson['preferences'], isA<Map<String, dynamic>>());

      await library.deleteEntry(added.entry.id);
      expect(await library.findById(added.entry.id), isNull);
      await library.deleteEntry(seriesAdded.entry.id);

      await client.post('auth/logout', notifyUnauthorized: false);
      await expectLater(
        client.get('library'),
        throwsA(isA<UnauthorizedException>()),
      );
    },
    skip: missingCredentials
        ? 'Imposta E2E_EMAIL e E2E_PASSWORD con un utente creato dal backend.'
        : false,
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
