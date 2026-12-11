import 'package:flutter/foundation.dart';

/// Sessione autenticata verso il backend Scena.
@immutable
class AuthSession {
  const AuthSession({
    required this.token,
    required this.email,
    this.expiresAt,
    this.isLocal = false,
  });

  /// Sessione fittizia usata quando l'app gira ancora sul database locale.
  const AuthSession.local()
      : token = '',
        email = 'Archivio locale',
        expiresAt = null,
        isLocal = true;

  final String token;
  final String email;
  final DateTime? expiresAt;

  /// `true` quando non c'è un vero utente remoto (modalità locale transitoria).
  final bool isLocal;

  Map<String, dynamic> toJson() => {
        'token': token,
        'email': email,
        if (expiresAt != null) 'expiresAt': expiresAt!.toUtc().toIso8601String(),
      };

  factory AuthSession.fromJson(Map<String, dynamic> json) {
    final rawToken = json['token'];
    final rawEmail = json['email'];
    final rawExpiry = json['expiresAt'];
    return AuthSession(
      token: rawToken is String ? rawToken : '',
      email: rawEmail is String ? rawEmail : '',
      expiresAt: rawExpiry is String ? DateTime.tryParse(rawExpiry) : null,
    );
  }

  bool get hasExpired {
    final expiry = expiresAt;
    return expiry != null && expiry.isBefore(DateTime.now());
  }
}
