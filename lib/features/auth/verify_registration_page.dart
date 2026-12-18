import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/session.dart';
import '../../core/errors/app_exception.dart';
import '../../widgets/scena_logo.dart';

/// Secondo passo della registrazione: conferma del codice OTP ricevuto per
/// email. Alla conferma il backend apre già la sessione (login automatico).
class VerifyRegistrationPage extends ConsumerStatefulWidget {
  const VerifyRegistrationPage({super.key, required this.email});

  final String email;

  @override
  ConsumerState<VerifyRegistrationPage> createState() =>
      _VerifyRegistrationPageState();
}

class _VerifyRegistrationPageState
    extends ConsumerState<VerifyRegistrationPage> {
  final _formKey = GlobalKey<FormState>();
  final _code = TextEditingController();
  var _busy = false;
  var _resending = false;
  String? _error;
  String? _notice;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      await ref.read(sessionProvider.notifier).verifyRegistration(
            email: widget.email,
            code: _code.text,
          );
      if (!mounted) return;
      context.go('/');
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = userMessageFor(error);
      });
    }
  }

  Future<void> _resend() async {
    if (_busy || _resending) return;

    setState(() {
      _resending = true;
      _error = null;
      _notice = null;
    });
    try {
      await ref
          .read(sessionProvider.notifier)
          .resendRegistrationCode(email: widget.email);
      if (!mounted) return;
      setState(() {
        _resending = false;
        _notice = 'Se l’email è in attesa, ti abbiamo inviato un nuovo codice.';
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _resending = false;
        _error = userMessageFor(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final email = widget.email;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(
                    child: ScenaLogo(size: 72, showWordmark: false),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'Conferma la tua email',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontFamily: 'Fraunces',
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    email.isEmpty
                        ? 'Inserisci il codice che hai ricevuto per email.'
                        : 'Abbiamo inviato un codice a 6 cifre a $email.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 26),
                  if (email.isEmpty)
                    FilledButton(
                      onPressed: () => context.go('/register'),
                      child: const Text('Torna alla registrazione'),
                    )
                  else ...[
                    Material(
                      color: theme.colorScheme.surfaceContainerLow,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: BorderSide(
                          color: theme.colorScheme.outlineVariant,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              TextFormField(
                                controller: _code,
                                enabled: !_busy,
                                keyboardType: TextInputType.number,
                                autofillHints: const [
                                  AutofillHints.oneTimeCode,
                                ],
                                textInputAction: TextInputAction.done,
                                textAlign: TextAlign.center,
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  letterSpacing: 8,
                                  fontWeight: FontWeight.w600,
                                ),
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                  LengthLimitingTextInputFormatter(6),
                                ],
                                onFieldSubmitted: (_) => _submit(),
                                decoration: const InputDecoration(
                                  labelText: 'Codice',
                                  prefixIcon: Icon(Icons.pin_outlined),
                                ),
                                validator: (value) {
                                  final code = value?.trim() ?? '';
                                  if (code.isEmpty) {
                                    return 'Inserisci il codice.';
                                  }
                                  if (code.length != 6) {
                                    return 'Il codice ha 6 cifre.';
                                  }
                                  return null;
                                },
                              ),
                              if (_error != null) ...[
                                const SizedBox(height: 14),
                                Text(
                                  _error!,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.error,
                                  ),
                                ),
                              ],
                              if (_notice != null) ...[
                                const SizedBox(height: 14),
                                Text(
                                  _notice!,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.primary,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 18),
                              FilledButton.icon(
                                onPressed: _busy ? null : _submit,
                                icon: _busy
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.2,
                                        ),
                                      )
                                    : const Icon(Icons.verified_rounded),
                                label: Text(_busy ? 'Conferma…' : 'Conferma'),
                              ),
                              const SizedBox(height: 6),
                              TextButton(
                                onPressed: _busy || _resending ? null : _resend,
                                child: Text(
                                  _resending
                                      ? 'Reinvio…'
                                      : 'Non l’hai ricevuto? Reinvia il codice',
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _busy ? null : () => context.go('/register'),
                      child: const Text('Hai sbagliato email? Torna indietro'),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Text(
                    'Il codice scade dopo 10 minuti.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
