import '../../../domain/entities/enums.dart';
import '../../../domain/entities/genre_catalog.dart';
import '../../../domain/entities/media_item.dart';
import '../models/tmdb_models.dart';

abstract final class TmdbMapper {
  static MediaPage moviePage(TmdbMovieSearchResponse response) {
    return MediaPage(
      items: response.results.map(movieSummary).toList(growable: false),
      page: response.page,
      totalPages: response.totalPages,
      totalResults: response.totalResults,
    );
  }

  static MediaPage tvPage(TmdbTvSearchResponse response) {
    return MediaPage(
      items: response.results.map(tvSummary).toList(growable: false),
      page: response.page,
      totalPages: response.totalPages,
      totalResults: response.totalResults,
    );
  }

  static MediaItem movieSummary(TmdbMovieSummary dto) {
    return MediaItem(
      tmdbId: dto.id,
      mediaType: MediaType.movie,
      title: dto.title.isEmpty ? dto.originalTitle : dto.title,
      originalTitle: dto.originalTitle,
      posterPath: dto.posterPath,
      backdropPath: dto.backdropPath,
      overview: dto.overview,
      releaseDate: _parseDate(dto.releaseDate),
      genres: GenreCatalog.byIds(dto.genreIds),
      tmdbVoteAverage: dto.voteAverage,
      isAdult: dto.adult,
    );
  }

  static MediaItem tvSummary(TmdbTvSummary dto) {
    return MediaItem(
      tmdbId: dto.id,
      mediaType: MediaType.tv,
      title: dto.name.isEmpty ? dto.originalName : dto.name,
      originalTitle: dto.originalName,
      posterPath: dto.posterPath,
      backdropPath: dto.backdropPath,
      overview: dto.overview,
      releaseDate: _parseDate(dto.firstAirDate),
      genres: GenreCatalog.byIds(dto.genreIds),
      tmdbVoteAverage: dto.voteAverage,
      isAdult: dto.adult,
    );
  }

  static MediaDetails movieDetails(TmdbMovieDetails dto) {
    final genres = dto.genres
        .map((genre) => Genre(id: genre.id, name: genre.name))
        .toList(growable: false);
    final media = MediaItem(
      tmdbId: dto.id,
      mediaType: MediaType.movie,
      title: dto.title.isEmpty ? dto.originalTitle : dto.title,
      originalTitle: dto.originalTitle,
      posterPath: dto.posterPath,
      backdropPath: dto.backdropPath,
      overview: dto.overview,
      releaseDate: _parseDate(dto.releaseDate),
      runtimeMinutes: dto.runtime,
      genres: genres,
      tmdbVoteAverage: dto.voteAverage,
      isAdult: dto.adult,
    );
    return MediaDetails(
      media: media,
      cast: _cast(dto.credits),
      directors: _crewDirectors(dto.credits),
    );
  }

  static MediaDetails tvDetails(TmdbTvDetails dto) {
    final genres = dto.genres
        .map((genre) => Genre(id: genre.id, name: genre.name))
        .toList(growable: false);
    final positiveRuntimes =
        dto.episodeRunTime.where((value) => value > 0).toList(growable: false);
    final episodeRuntime =
        positiveRuntimes.isEmpty ? null : positiveRuntimes.first;
    final directors = _tvDirectors(dto);
    final media = MediaItem(
      tmdbId: dto.id,
      mediaType: MediaType.tv,
      title: dto.name.isEmpty ? dto.originalName : dto.name,
      originalTitle: dto.originalName,
      posterPath: dto.posterPath,
      backdropPath: dto.backdropPath,
      overview: dto.overview,
      releaseDate: _parseDate(dto.firstAirDate),
      genres: genres,
      tmdbVoteAverage: dto.voteAverage,
      numberOfSeasons: dto.numberOfSeasons,
      numberOfEpisodes: dto.numberOfEpisodes,
      episodeRuntimeMinutes: episodeRuntime,
      tvStatus: dto.status,
      isAdult: dto.adult,
    );
    return MediaDetails(
      media: media,
      cast: _cast(dto.credits),
      directors: directors,
    );
  }

  static List<MediaItem> personCredits(
    TmdbCombinedCreditsResponse response,
    PersonCreditRole role,
  ) {
    final credits = role == PersonCreditRole.cast
        ? response.cast
        : response.crew.where((credit) {
            final job = credit.job.toLowerCase();
            return job == 'director' || job == 'creator';
          });
    final byKey = <String, MediaItem>{};
    for (final credit in credits) {
      final mediaType = switch (credit.mediaType) {
        'movie' => MediaType.movie,
        'tv' => MediaType.tv,
        _ => null,
      };
      if (mediaType == null) continue;
      final isTv = mediaType == MediaType.tv;
      final title = isTv ? credit.name : credit.title;
      final originalTitle =
          isTv ? credit.originalName : credit.originalTitle;
      final media = MediaItem(
        tmdbId: credit.id,
        mediaType: mediaType,
        title: title.isEmpty ? originalTitle : title,
        originalTitle: originalTitle,
        posterPath: credit.posterPath,
        backdropPath: credit.backdropPath,
        overview: credit.overview,
        releaseDate: _parseDate(
          isTv ? credit.firstAirDate : credit.releaseDate,
        ),
        genres: GenreCatalog.byIds(credit.genreIds),
        tmdbVoteAverage: credit.voteAverage,
        isAdult: credit.adult,
      );
      byKey.putIfAbsent(media.key, () => media);
    }
    final items = byKey.values.toList(growable: false)
      ..sort((a, b) {
        final aDate = a.releaseDate;
        final bDate = b.releaseDate;
        if (aDate == null && bDate == null) {
          return a.title.compareTo(b.title);
        }
        if (aDate == null) return 1;
        if (bDate == null) return -1;
        final byDate = bDate.compareTo(aDate);
        return byDate == 0 ? a.title.compareTo(b.title) : byDate;
      });
    return items;
  }

  static List<Genre> genresFromResponse(TmdbGenreResponse response) {
    return response.genres
        .map((genre) => Genre(id: genre.id, name: genre.name))
        .toList(growable: false);
  }

  static ImageConfig imageConfig(TmdbConfigurationResponse response) {
    final images = response.images;
    if (images == null) return ImageConfig.fallback;
    final baseUrl = images.secureBaseUrl.isNotEmpty
        ? images.secureBaseUrl
        : images.baseUrl.isNotEmpty
            ? images.baseUrl
            : ImageConfig.fallback.baseUrl;
    return ImageConfig(
      baseUrl: baseUrl.endsWith('/') ? baseUrl : '$baseUrl/',
      posterSize: _pickSize(images.posterSizes, 'w500'),
      backdropSize: _pickSize(images.backdropSizes, 'w780'),
      profileSize: _pickSize(images.profileSizes, 'w185'),
    );
  }

  static List<CastMember> _cast(TmdbCredits? credits) {
    final cast = credits?.cast ?? const <TmdbCastMember>[];
    return cast
        .take(8)
        .map(
          (member) => CastMember(
            id: member.id,
            name: member.name,
            character: member.character,
            profilePath: member.profilePath,
          ),
        )
        .toList(growable: false);
  }

  static List<Person> _crewDirectors(TmdbCredits? credits) {
    final crew = credits?.crew ?? const <TmdbCrewMember>[];
    return _mergePeople(
      crew
          .where((member) => member.job.toLowerCase() == 'director')
          .map(
            (member) => Person(
              id: member.id,
              name: member.name,
              profilePath: member.profilePath,
            ),
          ),
    );
  }

  static List<Person> _tvDirectors(TmdbTvDetails dto) {
    final creators = dto.createdBy.map(
      (creator) => Person(
        id: creator.id,
        name: creator.name,
        profilePath: creator.profilePath,
      ),
    );
    return _mergePeople([...creators, ..._crewDirectors(dto.credits)]);
  }

  /// Mantiene l'ordine di arrivo ed elimina i duplicati per nome, tenendo la
  /// foto profilo se almeno una delle occorrenze la riporta.
  static List<Person> _mergePeople(Iterable<Person> people) {
    final byName = <String, Person>{};
    for (final person in people) {
      final name = person.name.trim();
      if (name.isEmpty) continue;
      final existing = byName[name];
      if (existing == null) {
        byName[name] = person;
      } else if (existing.profilePath == null &&
          person.profilePath != null) {
        byName[name] = Person(
          id: existing.id,
          name: existing.name,
          profilePath: person.profilePath,
        );
      }
    }
    return byName.values.toList(growable: false);
  }

  static DateTime? _parseDate(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    return DateTime.tryParse(value);
  }

  static String _pickSize(List<String> sizes, String preferred) {
    if (sizes.contains(preferred)) return preferred;
    if (sizes.contains('original')) return 'original';
    if (sizes.isEmpty) return preferred;
    return sizes.last;
  }
}
