import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scena/app/providers.dart';
import 'package:scena/app/reactive_repositories.dart';
import 'package:scena/app/session.dart';
import 'package:scena/data/local/drift/app_database.dart';
import 'package:scena/data/remote/auth_token_store.dart';
import 'package:scena/domain/entities/enums.dart';
import 'package:scena/domain/entities/library_entry.dart';
import 'package:scena/domain/entities/media_item.dart';
import 'package:scena/domain/entities/user_preferences.dart';
import 'package:scena/domain/repositories/library_repository.dart';

import '../support/test_harness.dart';

/// Repository in memoria che conta le letture: serve a verificare che la
/// revisione dei dati condivisi faccia ripartire gli stream dopo una scrittura.
class _MemoryLibraryRepository implements LibraryRepository {
  final items = <LibraryEntryWithMedia>[];
  var reads = 0;

  @override
  Stream<List<LibraryEntryWithMedia>> watchAll() async* {
    reads++;
    yield List.of(items);
  }

  @override
  Future<List<LibraryEntryWithMedia>> getAll() async {
    reads++;
    return List.of(items);
  }

  @override
  Future<LibraryEntryWithMedia?> findById(String id) async {
    for (final item in items) {
      if (item.entry.id == id) return item;
    }
    return null;
  }

  @override
  Future<LibraryEntryWithMedia?> findByMedia({
    required MediaType type,
    required int tmdbId,
  }) async {
    for (final item in items) {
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
    final now = DateTime.utc(2026, 1, 1);
    final entry = LibraryEntry(
      id: 'entry-${items.length + 1}',
      status: status,
      listIds: listIds,
      currentSeason: currentSeason,
      currentEpisode: currentEpisode,
      lastActivityAt: now,
      createdAt: now,
      updatedAt: now,
    );
    final value = LibraryEntryWithMedia(entry: entry, media: media);
    items.add(value);
    return value;
  }

  @override
  Future<LibraryEntry> saveEntry(LibraryEntry entry) async => entry;

  @override
  Future<LibraryEntry> changeStatus({
    required String entryId,
    required LibraryStatus status,
    String? note,
  }) async {
    final item = items.firstWhere((value) => value.entry.id == entryId);
    return item.entry.copyWith(status: status);
  }

  @override
  Future<LibraryEntry> markProgress({
    required String entryId,
    required int season,
    required int episode,
  }) async {
    final item = items.firstWhere((value) => value.entry.id == entryId);
    return item.entry.copyWith(
      currentSeason: season,
      currentEpisode: episode,
    );
  }

  @override
  Future<void> deleteEntry(String id) async {
    items.removeWhere((item) => item.entry.id == id);
  }
}

void main() {
  test(
    'una scrittura fa ricaricare la libreria senza invalidazioni circolari',
    () async {
      final repository = _MemoryLibraryRepository();

      // Stessa composizione usata in modalità API: il decoratore reagisce alle
      // scritture chiedendo il refresh tramite la revisione dei dati.
      final container = ProviderContainer(
        overrides: [
          libraryRepositoryProvider.overrideWith(
            (ref) => ReactiveLibraryRepository(
              repository,
              () => refreshSharedDataAfterWrite(ref),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final values = <List<LibraryEntryWithMedia>>[];
      final subscription = container.listen(
        libraryProvider,
        (_, next) {
          if (next.hasValue) values.add(next.value!);
        },
        fireImmediately: true,
      );
      addTearDown(subscription.close);

      await container.read(libraryProvider.future);
      expect(repository.reads, 1);

      // Con il vecchio `ref.invalidate(libraryProvider)` questa chiamata
      // lanciava CircularDependencyError in debug.
      final added = await container
          .read(addToLibraryProvider)
          .call(testMovie(id: 700, title: 'Film aggiunto'));

      expect(added.media.title, 'Film aggiunto');
      await pumpEventQueue();

      expect(repository.reads, greaterThanOrEqualTo(2));
      expect(values.last.single.media.title, 'Film aggiunto');
    },
  );

  test('il logout non rompe le preferenze già caricate', () async {
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(database),
        authTokenStoreProvider.overrideWithValue(MemoryAuthTokenStore()),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await database.close();
    });

    final subscription = container.listen(
      preferencesProvider,
      (_, _) {},
      fireImmediately: true,
    );
    addTearDown(subscription.close);

    await container.read(preferencesProvider.future);
    await container.read(sessionProvider.notifier).logout();
    await pumpEventQueue();

    expect(container.read(preferencesProvider).value, const UserPreferences());
  });
}
