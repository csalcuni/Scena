import '../entities/enums.dart';
import '../entities/media_item.dart';

abstract interface class MediaRepository {
  Future<MediaPage> search({
    required String query,
    required MediaType type,
    int page = 1,
  });

  /// Titoli in uscita a partire da [from], senza vincoli di mercato.
  Future<MediaPage> newReleases({
    required MediaType type,
    required DateTime from,
    int page = 1,
  });

  /// I titoli con il voto TMDB più alto, senza vincoli di mercato.
  Future<MediaPage> topRated({required MediaType type, int page = 1});

  Future<MediaDetails> getDetails({
    required MediaType type,
    required int tmdbId,
  });

  /// Film e serie legati a una persona, dal più recente al più vecchio.
  Future<List<MediaItem>> getPersonCredits({
    required int personId,
    required PersonCreditRole role,
  });

  Future<List<Genre>> getGenres(MediaType type);

  Future<ImageConfig> getImageConfig();
}
