import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scena/data/tmdb/datasources/tmdb_api_client.dart';

void main() {
  late Dio dio;
  late TmdbApiClient client;
  RequestOptions? captured;

  setUp(() {
    captured = null;
    dio = Dio(BaseOptions(baseUrl: 'https://example.test/'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          captured = options;
          handler.resolve(
            Response<Map<String, dynamic>>(
              requestOptions: options,
              data: const {'results': []},
              statusCode: 200,
            ),
          );
        },
      ),
    );
    client = TmdbApiClient(
      const TmdbClientOptions(
        baseUrl: 'https://example.test',
        language: 'it-IT',
      ),
      dio: dio,
    );
  });

  test(
    'i nuovi film usano la finestra di 90 giorni e i mercati ammessi',
    () async {
      await client.discoverMovies(
        fromDate: '2026-12-04',
        toDate: '2027-03-04',
        originCountries: 'US|GB|IT',
      );

      expect(captured!.path, 'discover/movie');
      expect(
        captured!.queryParameters['primary_release_date.gte'],
        '2026-12-04',
      );
      expect(
        captured!.queryParameters['primary_release_date.lte'],
        '2027-03-04',
      );
      expect(captured!.queryParameters['sort_by'], 'popularity.desc');
      expect(captured!.queryParameters['with_origin_country'], 'US|GB|IT');
      expect(captured!.queryParameters['language'], 'it-IT');
      expect(captured!.queryParameters.containsKey('region'), isFalse);
    },
  );

  test('le nuove serie usano first_air_date e i mercati ammessi', () async {
    await client.discoverTv(
      fromDate: '2026-12-04',
      toDate: '2027-03-04',
      originCountries: 'US|GB|IT',
    );

    expect(captured!.path, 'discover/tv');
    expect(captured!.queryParameters['first_air_date.gte'], '2026-12-04');
    expect(captured!.queryParameters['first_air_date.lte'], '2027-03-04');
    expect(captured!.queryParameters['sort_by'], 'popularity.desc');
    expect(captured!.queryParameters['with_origin_country'], 'US|GB|IT');
    expect(captured!.queryParameters.containsKey('region'), isFalse);
  });

  test('le classifiche usano discover con i filtri di mercato', () async {
    await client.topRatedMovies(originCountries: 'US|GB|IT');
    expect(captured!.path, 'discover/movie');
    expect(captured!.queryParameters['sort_by'], 'vote_average.desc');
    expect(captured!.queryParameters['vote_count.gte'], 5000);
    expect(captured!.queryParameters['without_genres'], '99,10755');
    expect(captured!.queryParameters['with_origin_country'], 'US|GB|IT');
    expect(captured!.queryParameters['page'], 1);

    await client.topRatedTv(originCountries: 'US|GB|IT');
    expect(captured!.path, 'discover/tv');
    expect(captured!.queryParameters['sort_by'], 'vote_average.desc');
    expect(captured!.queryParameters['vote_count.gte'], 2000);
    expect(captured!.queryParameters['with_origin_country'], 'US|GB|IT');
    expect(captured!.queryParameters['page'], 1);
  });
}
