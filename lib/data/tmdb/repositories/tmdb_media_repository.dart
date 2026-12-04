import '../../../core/errors/app_exception.dart';
import '../../../domain/entities/enums.dart';
import '../../../domain/entities/genre_catalog.dart';
import '../../../domain/entities/media_item.dart';
import '../../../domain/repositories/media_repository.dart';
import '../datasources/tmdb_api_client.dart';
import '../datasources/tmdb_cache_store.dart';
import '../mappers/tmdb_mapper.dart';
import '../models/tmdb_models.dart';

class TmdbMediaRepository implements MediaRepository {
  TmdbMediaRepository({required this.client, required this.cache});

  /// Mercati ammessi nelle liste di Scopri: Stati Uniti, Regno Unito e Italia.
  static const _originCountries = 'US|GB|IT';

  /// Numero massimo di pagine TMDB lette per completare una Top 20 dopo aver
  /// scartato i titoli senza copertina.
  static const _maxTopRatedPages = 5;

  final TmdbApiClient client;
  final TmdbCacheStore cache;

  String get _language => client.language;

  @override
  Future<MediaPage> search({
    required String query,
    required MediaType type,
    int page = 1,
  }) async {
    final normalized = query.trim().toLowerCase();
    final key = 'search:${type.value}:$_language:$normalized:$page';
    final data = await _withCache(
      key,
      () => type == MediaType.movie
          ? client.searchMovies(query, page: page)
          : client.searchTv(query, page: page),
    );
    return _parsePage(type, data);
  }

  @override
  Future<MediaPage> newReleases({
    required MediaType type,
    required DateTime from,
    int page = 1,
  }) async {
    final fromDate = _formatDate(from);
    final key =
        'new_releases:${type.value}:$_language:$_originCountries:$fromDate:$page';
    final data = await _withCache(
      key,
      () => type == MediaType.movie
          ? client.discoverMovies(
              fromDate: fromDate,
              originCountries: _originCountries,
              page: page,
            )
          : client.discoverTv(
              fromDate: fromDate,
              originCountries: _originCountries,
              page: page,
            ),
    );
    return _withPoster(_parsePage(type, data));
  }

  @override
  Future<MediaPage> topRated({required MediaType type, int page = 1}) async {
    final items = <MediaItem>[];
    var currentPage = page;
    var totalPages = page;
    var totalResults = 0;
    var isFromCache = false;
    final lastPage = page + _maxTopRatedPages - 1;

    while (currentPage <= lastPage && items.length < 20) {
      final key =
          'top_rated:${type.value}:$_language:$_originCountries:$currentPage';
      final data = await _withCache(
        key,
        () => type == MediaType.movie
            ? client.topRatedMovies(
                originCountries: _originCountries,
                page: currentPage,
              )
            : client.topRatedTv(
                originCountries: _originCountries,
                page: currentPage,
              ),
      );
      final parsed = _parsePage(type, data);
      totalPages = parsed.totalPages;
      totalResults = parsed.totalResults;
      isFromCache = isFromCache || parsed.isFromCache;
      items.addAll(parsed.items.where(_hasPoster));
      if (parsed.items.isEmpty || currentPage >= parsed.totalPages) break;
      currentPage++;
    }

    return MediaPage(
      items: items.take(20).toList(growable: false),
      page: page,
      totalPages: totalPages,
      totalResults: totalResults,
      isFromCache: isFromCache,
    );
  }

  @override
  Future<MediaDetails> getDetails({
    required MediaType type,
    required int tmdbId,
  }) async {
    final key = 'details:${type.value}:$_language:$tmdbId';
    final data = await _withCache(
      key,
      () => type == MediaType.movie
          ? client.movieDetails(tmdbId)
          : client.tvDetails(tmdbId),
    );
    try {
      final parsed = type == MediaType.movie
          ? TmdbMapper.movieDetails(TmdbMovieDetails.fromJson(data.data))
          : TmdbMapper.tvDetails(TmdbTvDetails.fromJson(data.data));
      if (!data.fromCache) return parsed;
      return MediaDetails(
        media: parsed.media,
        cast: parsed.cast,
        directors: parsed.directors,
        isFromCache: true,
      );
    } on AppException {
      rethrow;
    } on Object catch (error) {
      throw InvalidResponseException(cause: error);
    }
  }

  @override
  Future<List<Genre>> getGenres(MediaType type) async {
    final key = 'genres:${type.value}:$_language';
    try {
      final data = await _withCache(
        key,
        () => client.genres(type.value),
        allowOfflineFallback: false,
      );
      final response = TmdbGenreResponse.fromJson(data.data);
      final genres = TmdbMapper.genresFromResponse(response);
      return genres.isEmpty
          ? (type == MediaType.movie ? GenreCatalog.movies : GenreCatalog.tv)
          : genres;
    } on Object {
      return type == MediaType.movie ? GenreCatalog.movies : GenreCatalog.tv;
    }
  }

  @override
  Future<ImageConfig> getImageConfig() async {
    const key = 'configuration';
    try {
      final data = await _withCache(
        key,
        client.configuration,
        allowOfflineFallback: false,
      );
      final response = TmdbConfigurationResponse.fromJson(data.data);
      return TmdbMapper.imageConfig(response);
    } on Object {
      final cached = await cache.read(key);
      if (cached != null) {
        try {
          return TmdbMapper.imageConfig(
            TmdbConfigurationResponse.fromJson(cached.data),
          );
        } on Object {
          return fallbackImageConfig;
        }
      }
      return fallbackImageConfig;
    }
  }

  MediaPage _withPoster(MediaPage page) {
    final items = page.items.where(_hasPoster).toList(growable: false);
    if (items.length == page.items.length) return page;
    return MediaPage(
      items: items,
      page: page.page,
      totalPages: page.totalPages,
      totalResults: page.totalResults,
      isFromCache: page.isFromCache,
    );
  }

  static bool _hasPoster(MediaItem item) =>
      item.posterPath?.trim().isNotEmpty ?? false;

  MediaPage _parsePage(MediaType type, _DataWithOrigin data) {
    try {
      final decoded = data.data;
      final parsed = type == MediaType.movie
          ? TmdbMapper.moviePage(TmdbMovieSearchResponse.fromJson(decoded))
          : TmdbMapper.tvPage(TmdbTvSearchResponse.fromJson(decoded));
      if (!data.fromCache) return parsed;
      return MediaPage(
        items: parsed.items,
        page: parsed.page,
        totalPages: parsed.totalPages,
        totalResults: parsed.totalResults,
        isFromCache: true,
      );
    } on Object catch (error) {
      throw InvalidResponseException(cause: error);
    }
  }

  static String _formatDate(DateTime date) {
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '${date.year.toString().padLeft(4, '0')}-$month-$day';
  }

  Future<_DataWithOrigin> _withCache(
    String key,
    Future<Map<String, dynamic>> Function() remote, {
    bool allowOfflineFallback = true,
  }) async {
    try {
      final data = await remote();
      await cache.write(key, data);
      return _DataWithOrigin(data, fromCache: false);
    } on ApiConfigurationException {
      rethrow;
    } on AppException catch (error) {
      if (!allowOfflineFallback) rethrow;
      final cached = await cache.read(key);
      if (cached != null) {
        return _DataWithOrigin(cached.data, fromCache: true);
      }
      if (error is NetworkException) {
        throw OfflineCacheMissException(cause: error);
      }
      rethrow;
    } on Object catch (error) {
      throw InvalidResponseException(cause: error);
    }
  }
}

class _DataWithOrigin {
  const _DataWithOrigin(this.data, {required this.fromCache});

  final Map<String, dynamic> data;
  final bool fromCache;
}

class UnconfiguredMediaRepository implements MediaRepository {
  const UnconfiguredMediaRepository();

  @override
  Future<MediaPage> search({
    required String query,
    required MediaType type,
    int page = 1,
  }) {
    throw const ApiConfigurationException();
  }

  @override
  Future<MediaPage> newReleases({
    required MediaType type,
    required DateTime from,
    int page = 1,
  }) {
    throw const ApiConfigurationException();
  }

  @override
  Future<MediaPage> topRated({required MediaType type, int page = 1}) {
    throw const ApiConfigurationException();
  }

  @override
  Future<MediaDetails> getDetails({
    required MediaType type,
    required int tmdbId,
  }) {
    throw const ApiConfigurationException();
  }

  @override
  Future<List<Genre>> getGenres(MediaType type) async {
    return type == MediaType.movie ? GenreCatalog.movies : GenreCatalog.tv;
  }

  @override
  Future<ImageConfig> getImageConfig() async => ImageConfig.fallback;
}
