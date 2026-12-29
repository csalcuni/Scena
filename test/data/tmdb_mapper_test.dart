import 'package:flutter_test/flutter_test.dart';
import 'package:scena/data/tmdb/mappers/tmdb_mapper.dart';
import 'package:scena/data/tmdb/models/tmdb_models.dart';
import 'package:scena/domain/entities/enums.dart';
import 'package:scena/domain/entities/media_item.dart';

void main() {
  test('i dettagli film riportano le foto di cast e regia', () {
    final details = TmdbMapper.movieDetails(
      TmdbMovieDetails.fromJson({
        'id': 1,
        'title': 'Film',
        'credits': {
          'cast': [
            {
              'id': 10,
              'name': 'Attrice',
              'character': 'Ruolo',
              'profile_path': '/attrice.jpg',
              'order': 0,
            },
          ],
          'crew': [
            {
              'id': 20,
              'name': 'Regista',
              'job': 'Director',
              'profile_path': '/regista.jpg',
            },
          ],
        },
      }),
    );

    expect(details.cast, hasLength(1));
    expect(details.cast.single.name, 'Attrice');
    expect(details.cast.single.character, 'Ruolo');
    expect(details.cast.single.profilePath, '/attrice.jpg');
    expect(details.directors, hasLength(1));
    expect(details.directors.single.name, 'Regista');
    expect(details.directors.single.profilePath, '/regista.jpg');
  });

  test('le serie uniscono creatori e registi senza duplicati', () {
    final details = TmdbMapper.tvDetails(
      TmdbTvDetails.fromJson({
        'id': 2,
        'name': 'Serie',
        'created_by': [
          {'id': 30, 'name': 'Creatore', 'profile_path': '/creatore.jpg'},
        ],
        'credits': {
          'cast': <Map<String, dynamic>>[],
          'crew': [
            {
              'id': 31,
              'name': 'Creatore',
              'job': 'Director',
              'profile_path': null,
            },
            {
              'id': 32,
              'name': 'Altro Regista',
              'job': 'Director',
              'profile_path': null,
            },
          ],
        },
      }),
    );

    expect(
      details.directors.map((person) => person.name),
      ['Creatore', 'Altro Regista'],
    );
    expect(details.directors.first.profilePath, '/creatore.jpg');
  });

  test('i crediti di una persona sono ordinati dal più recente', () {
    final response = TmdbCombinedCreditsResponse.fromJson({
      'cast': [
        {
          'id': 1,
          'media_type': 'movie',
          'title': 'Film vecchio',
          'release_date': '2001-03-10',
        },
        {
          'id': 2,
          'media_type': 'tv',
          'name': 'Serie recente',
          'first_air_date': '2024-09-01',
        },
        {
          'id': 2,
          'media_type': 'tv',
          'name': 'Serie recente duplicata',
          'first_air_date': '2024-09-01',
        },
        {'id': 3, 'media_type': 'person', 'name': 'Da ignorare'},
      ],
      'crew': [
        {
          'id': 10,
          'media_type': 'movie',
          'title': 'Regia 2018',
          'release_date': '2018-06-01',
          'job': 'Director',
        },
        {
          'id': 11,
          'media_type': 'movie',
          'title': 'Sceneggiatura 2025',
          'release_date': '2025-01-01',
          'job': 'Writer',
        },
        {
          'id': 12,
          'media_type': 'tv',
          'name': 'Serie creata 2022',
          'first_air_date': '2022-02-02',
          'job': 'Creator',
        },
      ],
    });

    final acted = TmdbMapper.personCredits(response, PersonCreditRole.cast);
    expect(acted.map((item) => item.tmdbId), [2, 1]);
    expect(acted.first.mediaType, MediaType.tv);
    expect(acted.first.title, 'Serie recente');
    expect(acted.last.mediaType, MediaType.movie);

    final directed =
        TmdbMapper.personCredits(response, PersonCreditRole.director);
    expect(directed.map((item) => item.tmdbId), [12, 10]);
    expect(directed.first.title, 'Serie creata 2022');
  });
}
