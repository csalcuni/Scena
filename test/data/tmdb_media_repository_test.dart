import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scena/data/tmdb/datasources/tmdb_api_client.dart';
import 'package:scena/data/tmdb/datasources/tmdb_cache_store.dart';
import 'package:scena/data/tmdb/repositories/tmdb_media_repository.dart';
import 'package:scena/domain/entities/enums.dart';
import 'package:scena/domain/entities/media_item.dart';

Map<String, dynamic> _movie(int id, {String? poster = '/poster.jpg'}) {
  return {
    'id': id,
    'title': 'Film $id',
    'original_title': 'Film $id',
    'poster_path': poster,
    'release_date': '2026-12-10',
    'vote_average': 8.0,
    'genre_ids': <int>[],
  };
}

Map<String, dynamic> _movieDetails(int id, {String? poster = '/poster.jpg'}) {
  return {
    'id': id,
    'title': 'Film $id',
    'original_title': 'Film $id',
    'poster_path': poster,
    'release_date': '2026-12-10',
    'vote_average': 8.0,
    'genres': <Map<String, dynamic>>[],
    'credits': {
      'cast': <Map<String, dynamic>>[],
      'crew': <Map<String, dynamic>>[],
    },
  };
}

void main() {
  late List<int> requestedPages;
  late List<int> requestedDetails;
  late List<int> requestedPersonCredits;
  late Map<int, String?> detailPosters;
  late TmdbMediaRepository repository;

  setUp(() {
    requestedPages = [];
    requestedDetails = [];
    requestedPersonCredits = [];
    detailPosters = {};
    final dio = Dio(BaseOptions(baseUrl: 'https://example.test/'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final personMatch = RegExp(
            r'^person/(\d+)/combined_credits$',
          ).firstMatch(options.path);
          if (personMatch != null) {
            requestedPersonCredits.add(int.parse(personMatch.group(1)!));
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: options,
                data: {
                  'cast': [
                    {
                      'id': 1,
                      'media_type': 'movie',
                      'title': 'Più vecchio',
                      'release_date': '2000-01-01',
                    },
                    {
                      'id': 2,
                      'media_type': 'tv',
                      'name': 'Più recente',
                      'first_air_date': '2024-01-01',
                    },
                  ],
                  'crew': <Map<String, dynamic>>[],
                },
                statusCode: 200,
              ),
            );
            return;
          }

          final detailMatch = RegExp(r'^movie/(\d+)$').firstMatch(options.path);
          if (detailMatch != null) {
            final id = int.parse(detailMatch.group(1)!);
            requestedDetails.add(id);
            final poster = detailPosters.containsKey(id)
                ? detailPosters[id]
                : '/poster.jpg';
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: options,
                data: _movieDetails(id, poster: poster),
                statusCode: 200,
              ),
            );
            return;
          }

          final page = options.queryParameters['page'] as int? ?? 1;
          requestedPages.add(page);
          final results = switch (page) {
            1 => [
              for (var id = 1; id <= 10; id++) _movie(id),
              for (var id = 11; id <= 20; id++) _movie(id, poster: null),
            ],
            _ => [for (var id = 21; id <= 30; id++) _movie(id)],
          };
          handler.resolve(
            Response<Map<String, dynamic>>(
              requestOptions: options,
              data: {
                'page': page,
                'results': results,
                'total_pages': 5,
                'total_results': 100,
              },
              statusCode: 200,
            ),
          );
        },
      ),
    );
    repository = TmdbMediaRepository(
      client: TmdbApiClient(
        const TmdbClientOptions(
          baseUrl: 'https://example.test',
          language: 'it-IT',
        ),
        dio: dio,
      ),
      cache: MemoryTmdbCacheStore(),
    );
  });

  test('i nuovi film escludono i titoli senza copertina', () async {
    final page = await repository.newReleases(
      type: MediaType.movie,
      from: DateTime(2026, 12, 4),
    );

    expect(page.items, hasLength(10));
    expect(
      page.items.every((item) => item.posterPath?.isNotEmpty ?? false),
      isTrue,
    );
    expect(requestedPages, [1]);
    expect(requestedDetails, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]);
  });

  test('i nuovi film escludono chi non ha copertina nel dettaglio', () async {
    detailPosters[1] = null;
    detailPosters[2] = null;

    final page = await repository.newReleases(
      type: MediaType.movie,
      from: DateTime(2026, 12, 4),
    );

    expect(page.items, hasLength(8));
    expect(page.items.map((item) => item.tmdbId), isNot(contains(1)));
    expect(page.items.map((item) => item.tmdbId), isNot(contains(2)));
  });

  test('la Top 20 legge più pagine finché non ha 20 copertine', () async {
    final page = await repository.topRated(type: MediaType.movie);

    expect(page.items, hasLength(20));
    expect(
      page.items.every((item) => item.posterPath?.isNotEmpty ?? false),
      isTrue,
    );
    expect(requestedPages, [1, 2]);
  });

  test('i crediti della persona vengono letti dal proxy e ordinati', () async {
    final credits = await repository.getPersonCredits(
      personId: 55,
      role: PersonCreditRole.cast,
    );

    expect(credits.map((item) => item.tmdbId), [2, 1]);
    expect(requestedPersonCredits, [55]);
  });
}
