import 'package:flutter_test/flutter_test.dart';
import 'package:scena/data/tmdb/mappers/tmdb_mapper.dart';
import 'package:scena/data/tmdb/models/tmdb_models.dart';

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
}
