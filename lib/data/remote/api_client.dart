import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../../core/errors/app_exception.dart';

/// Client HTTP verso il backend Scena.
///
/// - aggiunge `Authorization: Bearer <token>` a ogni richiesta;
/// - espone una base separata per il proxy TMDB (`/v1/tmdb`);
/// - traduce status e body di errore in [AppException] con messaggi italiani.
class ScenaApiClient {
  ScenaApiClient({
    required String baseUrl,
    Dio? dio,
    Dio? tmdbDio,
    this.timeout = const Duration(seconds: 15),
  }) {
    assert(
      dio == null || tmdbDio == null || !identical(dio, tmdbDio),
      'dio e tmdbDio devono essere istanze distinte: hanno basi diverse.',
    );
    final apiBase = _apiBase(baseUrl);
    final tmdbBase = '${apiBase}tmdb/';

    _dio = _configure(
      dio ?? Dio(),
      apiBase,
    );
    this.tmdbDio = _configure(
      tmdbDio ?? Dio(),
      tmdbBase,
    );
  }

  final Duration timeout;

  late final Dio _dio;
  late final Dio tmdbDio;

  String? token;

  /// Invocata quando il server rifiuta il token. La sessione viene chiusa.
  void Function()? onUnauthorized;

  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, dynamic>? query,
    bool notifyUnauthorized = true,
  }) {
    return _send(
      'GET',
      path,
      query: query,
      notifyUnauthorized: notifyUnauthorized,
    );
  }

  Future<Map<String, dynamic>> post(
    String path, {
    Object? data,
    bool notifyUnauthorized = true,
  }) {
    return _send(
      'POST',
      path,
      data: data,
      notifyUnauthorized: notifyUnauthorized,
    );
  }

  Future<Map<String, dynamic>> patch(
    String path, {
    Object? data,
    bool notifyUnauthorized = true,
  }) {
    return _send(
      'PATCH',
      path,
      data: data,
      notifyUnauthorized: notifyUnauthorized,
    );
  }

  Future<Map<String, dynamic>> put(
    String path, {
    Object? data,
    bool notifyUnauthorized = true,
  }) {
    return _send(
      'PUT',
      path,
      data: data,
      notifyUnauthorized: notifyUnauthorized,
    );
  }

  Future<void> delete(
    String path, {
    bool notifyUnauthorized = true,
  }) async {
    await _send(
      'DELETE',
      path,
      notifyUnauthorized: notifyUnauthorized,
    );
  }

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Object? data,
    Map<String, dynamic>? query,
    bool notifyUnauthorized = true,
  }) async {
    try {
      final response = await _dio.request<dynamic>(
        path,
        data: data,
        queryParameters: query,
        options: Options(
          method: method,
          validateStatus: (_) => true,
        ),
      );

      final status = response.statusCode ?? 0;
      final body = _asMap(response.data);

      if (status >= 200 && status < 300) return body;

      if (status == 401 && notifyUnauthorized) {
        onUnauthorized?.call();
      }
      throw _apiError(status, body);
    } on DioException catch (error) {
      throw _networkError(error);
    }
  }

  Dio _configure(Dio dio, String baseUrl) {
    dio.options = dio.options.copyWith(
      baseUrl: baseUrl,
      connectTimeout: timeout,
      receiveTimeout: timeout,
      sendTimeout: timeout,
      responseType: ResponseType.json,
      contentType: Headers.jsonContentType,
      headers: {
        ...dio.options.headers,
        'Accept': 'application/json',
      },
    );

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final value = token;
          if (value != null && value.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $value';
          }
          handler.next(options);
        },
        onError: (error, handler) {
          if (error.response?.statusCode == 401) {
            onUnauthorized?.call();
          }
          handler.next(error);
        },
      ),
    );
    return dio;
  }

  AppException _apiError(int status, Map<String, dynamic> body) {
    final message = body['error'] as String?;
    final code = body['code'] as String? ?? 'error';

    if (status == 401) {
      return UnauthorizedException(
        message: message ?? 'La sessione è scaduta. Accedi di nuovo.',
      );
    }
    if (status == 404) {
      return NotFoundException(
        message: message ?? 'Il dato richiesto non esiste più.',
      );
    }
    if (status == 409) {
      return ApiConflictException(
        message ?? 'La richiesta entra in conflitto con i dati esistenti.',
        code: code,
        payload: body,
      );
    }
    if (status == 429) {
      return const ServerUnavailableException(
        message: 'Il server sta ricevendo troppe richieste. Riprova tra poco.',
      );
    }
    if (status >= 500) {
      return const ServerUnavailableException(
        message:
            'Il server di Scena ha avuto un problema. Riprova tra qualche '
            'istante.',
      );
    }
    if (message != null && message.isNotEmpty) {
      return ValidationException(message);
    }
    return const ValidationException(
      'Il server non ha accettato la richiesta.',
    );
  }

  AppException _networkError(DioException error) {
    final response = error.response;
    if (response != null) {
      return _apiError(response.statusCode ?? 0, _asMap(response.data));
    }
    return ServerUnavailableException(cause: error);
  }

  static Map<String, dynamic> _asMap(Object? data) {
    if (data == null) return const {};
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    if (data is String) {
      if (data.trim().isEmpty) return const {};
      try {
        final decoded = jsonDecode(data);
        if (decoded is Map<String, dynamic>) return decoded;
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } on FormatException {
        // Risposta non JSON: la trattiamo come errore generico.
      }
    }
    return const {};
  }

  static String _apiBase(String value) {
    var base = value.trim();
    while (base.endsWith('/')) {
      base = base.substring(0, base.length - 1);
    }
    if (!base.endsWith('/v1')) base = '$base/v1';
    return '$base/';
  }
}
