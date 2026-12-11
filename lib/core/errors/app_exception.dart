/// Errori applicativi con un messaggio già pronto per l'interfaccia.
sealed class AppException implements Exception {
  const AppException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() => '$runtimeType: $message';
}

final class ApiConfigurationException extends AppException {
  const ApiConfigurationException({
    String message =
        'TMDB non è configurato. Sul web avvia il proxy e passa la sua URL '
        'con --dart-define=TMDB_PROXY_BASE_URL.',
    super.cause,
  }) : super(message);
}

final class NetworkException extends AppException {
  const NetworkException({
    String message =
        'Non riusciamo a raggiungere TMDB. Controlla la connessione e riprova.',
    super.cause,
  }) : super(message);
}

final class RateLimitException extends AppException {
  const RateLimitException({
    String message = 'Troppe richieste a TMDB. Riprova tra qualche istante.',
    super.cause,
  }) : super(message);
}

final class InvalidResponseException extends AppException {
  const InvalidResponseException({
    String message = 'TMDB ha restituito dati non validi.',
    super.cause,
  }) : super(message);
}

final class OfflineCacheMissException extends AppException {
  const OfflineCacheMissException({
    String message =
        'Sei offline e questa ricerca non è ancora nella cache locale.',
    super.cause,
  }) : super(message);
}

final class StorageException extends AppException {
  const StorageException({
    String message = 'Non è stato possibile salvare i dati sul dispositivo.',
    super.cause,
  }) : super(message);
}

final class ValidationException extends AppException {
  const ValidationException(super.message);
}

/// Sessione assente, scaduta o revocata dal server.
final class UnauthorizedException extends AppException {
  const UnauthorizedException({
    String message = 'La sessione è scaduta. Accedi di nuovo.',
    super.cause,
  }) : super(message);
}

/// Il server è raggiungibile ma non risponde o rifiuta la richiesta.
final class ServerUnavailableException extends AppException {
  const ServerUnavailableException({
    String message =
        'Non riusciamo a raggiungere il server di Scena. Controlla la '
        'connessione e riprova.',
    super.cause,
  }) : super(message);
}

final class NotFoundException extends AppException {
  const NotFoundException({
    String message = 'Il dato richiesto non esiste più.',
    super.cause,
  }) : super(message);
}

/// Conflitto applicativo (es. titolo già in libreria, nome lista già usato).
final class ApiConflictException extends AppException {
  const ApiConflictException(
    super.message, {
    required this.code,
    this.payload = const {},
  });

  final String code;
  final Map<String, dynamic> payload;
}

String userMessageFor(Object error) {
  if (error is AppException) return error.message;
  return 'Si è verificato un errore imprevisto. Riprova.';
}
