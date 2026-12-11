import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scena/core/errors/app_exception.dart';
import 'package:scena/data/remote/api_backup_repository.dart';
import 'package:scena/data/remote/api_client.dart';
import 'package:scena/data/remote/api_library_repository.dart';
import 'package:scena/data/remote/api_mappers.dart';
import 'package:scena/domain/entities/enums.dart';
import 'package:scena/domain/entities/genre_catalog.dart';
import 'package:scena/domain/entities/media_item.dart';

void main() {
  group('ScenaApiClient', () {
    late List<RequestOptions> requests;

    ScenaApiClient buildClient(
      Future<ResponseBody> Function(RequestOptions options) handler,
    ) {
      requests = [];
      final dio = Dio();
      dio.httpClientAdapter = _FakeAdapter((options) {
        requests.add(options);
        return handler(options);
      });
      final tmdbDio = Dio();
      tmdbDio.httpClientAdapter = dio.httpClientAdapter;
      return ScenaApiClient(
        baseUrl: 'http://localhost:8788',
        dio: dio,
        tmdbDio: tmdbDio,
      );
    }

    test('usa /v1 e aggiunge il bearer token', () async {
      final client = buildClient(
        (_) async => _json(200, {
          'entries': <dynamic>[],
        }),
      );
      client.token = 'token-123';

      final payload = await client.get('library');

      expect(payload['entries'], isEmpty);
      expect(requests.single.uri.toString(), 'http://localhost:8788/v1/library');
      expect(requests.single.headers['Authorization'], 'Bearer token-123');
    });

    test('traduce un 409 nel conflitto con codice e payload', () async {
      final client = buildClient(
        (_) async => _json(409, {
          'error': 'Titolo già presente in libreria.',
          'code': 'already_in_library',
          'entry': {'id': 'entry-1'},
        }),
      );

      await expectLater(
        client.post('library', data: {'media': {}}),
        throwsA(
          isA<ApiConflictException>()
              .having((error) => error.code, 'code', 'already_in_library')
              .having(
                (error) => error.payload['entry'],
                'entry',
                {'id': 'entry-1'},
              ),
        ),
      );
    });

    test('un 401 chiude la sessione una sola volta', () async {
      final client = buildClient(
        (_) async => _json(401, {
          'error': 'Autenticazione richiesta.',
          'code': 'unauthorized',
        }),
      );
      var closed = 0;
      client.onUnauthorized = () => closed++;

      await expectLater(
        client.get('library'),
        throwsA(isA<UnauthorizedException>()),
      );
      expect(closed, 1);

      // Il login non deve chiudere una sessione che stiamo aprendo.
      await expectLater(
        client.post(
          'auth/login',
          data: const {},
          notifyUnauthorized: false,
        ),
        throwsA(isA<UnauthorizedException>()),
      );
      expect(closed, 1);
    });

    test('la base TMDB punta a /v1/tmdb', () {
      final client = buildClient((_) async => _json(200, const {}));
      expect(
        client.tmdbDio.options.baseUrl,
        'http://localhost:8788/v1/tmdb/',
      );
    });

    test('accetta risposte 204 senza corpo', () async {
      final client = buildClient(
        (_) async => ResponseBody.fromString('', 204),
      );

      await expectLater(client.delete('entries/entry-1'), completes);
    });
  });

  group('Mapper del backend', () {
    test('converte voce, media e liste', () {
      final item = entryFromJson({
        'id': 'entry-1',
        'status': 'in_progress',
        'personalRating': 8,
        'personalNote': 'Bello',
        'tags': ['classico'],
        'listIds': ['list-default', 'list-2'],
        'currentSeason': 2,
        'currentEpisode': 4,
        'lastActivityAt': '2026-05-20T21:00:00.000Z',
        'createdAt': '2026-05-01T10:00:00.000Z',
        'updatedAt': '2026-05-20T21:00:00.000Z',
        'media': {
          'tmdbId': 42,
          'mediaType': 'tv',
          'title': 'La serie',
          'overview': 'Trama',
          'genres': [
            {'id': 35, 'name': 'Commedia'},
          ],
          'tmdbVoteAverage': 8.1,
          'releaseDate': '2024-03-01',
        },
      });

      expect(item.entry.id, 'entry-1');
      expect(item.entry.status, LibraryStatus.inProgress);
      expect(item.entry.listIds, {'list-default', 'list-2'});
      expect(item.entry.currentEpisode, 4);
      expect(item.media.mediaType, MediaType.tv);
      expect(item.media.tmdbId, 42);
      expect(item.media.genres.single.name, 'Commedia');
      expect(item.media.releaseDate, DateTime.utc(2024, 3, 1));
    });

    test('serializza il media con i nomi attesi dal server', () {
      final media = MediaItem(
        tmdbId: 7,
        mediaType: MediaType.movie,
        title: 'Film',
        overview: 'Trama',
        releaseDate: DateTime(2024, 3, 1),
        runtimeMinutes: 120,
        genres: GenreCatalog.byIds(const [GenreCatalog.dramaId]),
        tmdbVoteAverage: 7.4,
      );

      final json = mediaToJson(media);

      expect(json['mediaType'], 'movie');
      expect(json['releaseDate'], '2024-03-01');
      expect(json['genres'], [
        {'id': GenreCatalog.dramaId, 'name': 'Dramma'},
      ]);
    });
  });

  group('ApiLibraryRepository', () {
    test('su 409 restituisce la voce già presente', () async {
      final dio = Dio();
      dio.httpClientAdapter = _FakeAdapter(
        (_) async => _json(409, {
          'error': 'Titolo già presente in libreria.',
          'code': 'already_in_library',
          'entry': _entryJson(id: 'existing'),
        }),
      );
      final repository = ApiLibraryRepository(
        ScenaApiClient(baseUrl: 'http://test', dio: dio),
      );

      final result = await repository.addMedia(
        media: MediaItem(
          tmdbId: 1,
          mediaType: MediaType.movie,
          title: 'Film',
        ),
        status: LibraryStatus.toWatch,
      );

      expect(result.entry.id, 'existing');
      expect(result.media.tmdbId, 1);
    });

    test('cambia stato con la rotta dedicata', () async {
      final requests = <RequestOptions>[];
      final dio = Dio();
      dio.httpClientAdapter = _FakeAdapter((options) async {
        requests.add(options);
        return _json(200, {'entry': _entryJson(id: 'entry-1')});
      });
      final repository = ApiLibraryRepository(
        ScenaApiClient(baseUrl: 'http://test', dio: dio),
      );

      await repository.changeStatus(
        entryId: 'entry-1',
        status: LibraryStatus.completed,
      );

      expect(requests.single.method, 'POST');
      expect(requests.single.uri.path, '/v1/entries/entry-1/status');
      expect(requests.single.data, {'status': 'completed'});
    });
  });

  group('ApiBackupRepository', () {
    ScenaApiClient buildBackupClient() {
      final dio = Dio();
      dio.httpClientAdapter = _FakeAdapter((options) async {
        switch (options.uri.path) {
          case '/v1/library':
            return _json(200, {
              'entries': [
                {
                  ..._entryJson(id: 'entry-1'),
                  'status': 'completed',
                  'personalRating': 9,
                  'personalNote': 'Bello',
                  'tags': ['classico'],
                  'listIds': ['list-default'],
                },
              ],
              'lists': [
                {
                  'id': 'list-default',
                  'name': 'Da vedere',
                  'isDefault': true,
                  'createdAt': '2026-05-01T10:00:00.000Z',
                  'updatedAt': '2026-05-01T10:00:00.000Z',
                },
              ],
            });
          case '/v1/preferences':
            return _json(200, {
              'preferences': {
                'streamingServices': <String>[],
                'preferredGenres': [35],
                'avoidedGenres': <int>[],
                'preferredRuntimeMinutes': 90,
                'hardExclusions': {
                  'keywords': <String>[],
                  'genreIds': <int>[],
                  'mediaTypes': <String>[],
                },
                'themeMode': 'dark',
                'onboardingCompleted': true,
              },
            });
          case '/v1/suggestions/dismissed':
            return _json(200, {
              'suggestions': [
                {
                  'tmdbId': 5,
                  'mediaType': 'movie',
                  'reason': 'Già visto',
                  'dismissedAt': '2026-05-21T20:00:00.000Z',
                },
              ],
            });
          case '/v1/entries/entry-1/events':
            return _json(200, {
              'events': [
                {
                  'id': 'event-1',
                  'libraryEntryId': 'entry-1',
                  'eventType': 'completed',
                  'occurredAt': '2026-05-20T21:00:00.000Z',
                },
              ],
            });
        }
        return _json(404, {'error': 'Rotta non trovata.'});
      });
      return ScenaApiClient(baseUrl: 'http://test', dio: dio, tmdbDio: Dio());
    }

    test('esporta il formato scena-backup v2 leggibile dal Drift', () async {
      final json = await ApiBackupRepository(buildBackupClient()).exportJson();
      final data = jsonDecode(json) as Map<String, dynamic>;

      expect(data['format'], 'scena-backup');
      expect(data['version'], 2);

      final lists = (data['lists'] as List).cast<Map<String, dynamic>>();
      expect(lists.single['name'], 'Da vedere');
      expect(lists.single['isDefault'], isTrue);

      final entries =
          (data['libraryEntries'] as List).cast<Map<String, dynamic>>();
      expect(entries.single['mediaKey'], 'movie:1');
      expect(entries.single['lists'], ['Da vedere']);
      expect(entries.single['personalRating'], 9);
      expect(entries.single['personalNote'], 'Bello');
      expect(entries.single['tags'], ['classico']);

      final media =
          (data['mediaItems'] as List).cast<Map<String, dynamic>>();
      expect(media.single['tmdbId'], 1);
      expect(media.single['adult'], isFalse);
      expect(media.single['genres'], isA<List>());

      final events =
          (data['viewingEvents'] as List).cast<Map<String, dynamic>>();
      expect(events.single['entryMediaKey'], 'movie:1');
      expect(events.single['eventType'], 'completed');

      final dismissed = (data['dismissedSuggestions'] as List)
          .cast<Map<String, dynamic>>();
      expect(dismissed.single['tmdbId'], 5);

      final preferences = data['preferences'] as Map<String, dynamic>;
      expect(preferences['themeMode'], 'dark');
      expect(preferences['onboardingCompleted'], isTrue);
    });

    test('import e cancellazione spiegano che arriveranno con il backend', () {
      final repository = ApiBackupRepository(buildBackupClient());

      expect(
        repository.importJson('{}'),
        throwsA(
          isA<ValidationException>().having(
            (error) => error.message,
            'message',
            contains('non è ancora disponibile'),
          ),
        ),
      );
      expect(
        repository.clearAll(),
        throwsA(isA<ValidationException>()),
      );
    });
  });
}

Map<String, dynamic> _entryJson({required String id}) {
  return {
    'id': id,
    'status': 'to_watch',
    'listIds': <String>[],
    'lastActivityAt': '2026-05-20T21:00:00.000Z',
    'createdAt': '2026-05-20T21:00:00.000Z',
    'updatedAt': '2026-05-20T21:00:00.000Z',
    'media': {
      'tmdbId': 1,
      'mediaType': 'movie',
      'title': 'Film',
      'overview': '',
      'genres': <dynamic>[],
    },
  };
}

ResponseBody _json(int status, Object body) {
  return ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}
