import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scena/app/providers.dart';
import 'package:scena/data/tmdb/repositories/mock_media_repository.dart';
import 'package:scena/domain/entities/enums.dart';
import 'package:scena/domain/entities/media_item.dart';
import 'package:scena/domain/repositories/media_repository.dart';
import 'package:scena/features/discover/discover_providers.dart';

class _DiscoverMediaRepository implements MediaRepository {
  MediaType? requestedType;
  DateTime? requestedFrom;
  MediaType? topRatedType;

  static const _movie = MediaItem(
    tmdbId: 501,
    mediaType: MediaType.movie,
    title: 'Nuovo film',
    releaseDate: null,
    tmdbVoteAverage: 7.8,
  );

  static const _series = MediaItem(
    tmdbId: 502,
    mediaType: MediaType.tv,
    title: 'Nuova serie',
    tmdbVoteAverage: 8.1,
  );

  @override
  Future<MediaPage> newReleases({
    required MediaType type,
    required DateTime from,
    int page = 1,
  }) async {
    requestedType = type;
    requestedFrom = from;
    return MediaPage(
      items: [type == MediaType.movie ? _movie : _series],
      page: 1,
      totalPages: 1,
      totalResults: 1,
    );
  }

  @override
  Future<MediaPage> topRated({required MediaType type, int page = 1}) async {
    topRatedType = type;
    return MediaPage(
      items: [type == MediaType.movie ? _movie : _series],
      page: 1,
      totalPages: 1,
      totalResults: 1,
    );
  }

  @override
  Future<MediaPage> search({
    required String query,
    required MediaType type,
    int page = 1,
  }) async {
    return const MediaPage(items: [], page: 1, totalPages: 0, totalResults: 0);
  }

  @override
  Future<MediaDetails> getDetails({
    required MediaType type,
    required int tmdbId,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<List<MediaItem>> getPersonCredits({
    required int personId,
    required PersonCreditRole role,
  }) async => const [];

  @override
  Future<List<Genre>> getGenres(MediaType type) async => const [];

  @override
  Future<ImageConfig> getImageConfig() async => ImageConfig.fallback;
}

void main() {
  test('Scopri chiede i nuovi film a partire dalla data odierna', () async {
    final repository = _DiscoverMediaRepository();
    final container = ProviderContainer(
      overrides: [mediaRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);

    final page = await container.read(
      discoverProvider(
        const DiscoverRequest(
          type: MediaType.movie,
          collection: DiscoverCollection.newReleases,
        ),
      ).future,
    );

    final now = DateTime.now();
    expect(page.items.single.title, 'Nuovo film');
    expect(repository.requestedType, MediaType.movie);
    expect(repository.requestedFrom, DateTime(now.year, now.month, now.day));
  });

  test('Scopri chiede le serie TV più votate', () async {
    final repository = _DiscoverMediaRepository();
    final container = ProviderContainer(
      overrides: [mediaRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);

    final page = await container.read(
      discoverProvider(
        const DiscoverRequest(
          type: MediaType.tv,
          collection: DiscoverCollection.topRated,
        ),
      ).future,
    );

    expect(page.items.single.title, 'Nuova serie');
    expect(repository.topRatedType, MediaType.tv);
  });

  test('il mock espone le classifiche ordinate per voto', () async {
    final repository = MockMediaRepository(latency: Duration.zero);
    final page = await repository.topRated(type: MediaType.movie);

    expect(page.items.length, lessThanOrEqualTo(20));
    final votes = page.items.map((item) => item.tmdbVoteAverage).toList();
    final sorted = [...votes]..sort((a, b) => b.compareTo(a));
    expect(votes, orderedEquals(sorted));
  });

  test('il mock espone solo titoli in uscita da oggi', () async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final repository = MockMediaRepository(latency: Duration.zero);

    final movies = await repository.newReleases(
      type: MediaType.movie,
      from: today,
    );
    final series = await repository.newReleases(
      type: MediaType.tv,
      from: today,
    );

    expect(movies.items, isNotEmpty);
    expect(series.items, isNotEmpty);
    expect(
      movies.items.every(
        (item) =>
            item.releaseDate != null && !item.releaseDate!.isBefore(today),
      ),
      isTrue,
    );
    expect(
      series.items.every(
        (item) =>
            item.releaseDate != null && !item.releaseDate!.isBefore(today),
      ),
      isTrue,
    );
  });
}
