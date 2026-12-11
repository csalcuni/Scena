import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/config/app_config.dart';
import '../core/errors/app_exception.dart';
import '../core/theme/app_theme.dart';
import '../domain/entities/enums.dart';
import '../widgets/scena_logo.dart';
import 'data_refresh.dart';
import 'providers.dart';
import 'router.dart';
import 'session.dart';

class ScenaApp extends ConsumerWidget {
  const ScenaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);

    return session.when(
      loading: () => const _BootstrapScaffold(child: _SplashBody()),
      error: (error, stackTrace) => _BootstrapScaffold(
        child: _BootstrapError(
          title: 'Non riesco a contattare il server',
          icon: Icons.cloud_off_rounded,
          message: userMessageFor(error),
          onRetry: () => ref.invalidate(sessionProvider),
        ),
      ),
      data: (value) {
        final preferences = ref.watch(preferencesProvider);

        return preferences.when(
          // Un refresh fallito non deve nascondere le preferenze già caricate
          // (per esempio tornando in primo piano senza rete).
          skipError: true,
          data: (prefs) => MaterialApp.router(
            title: AppConfig.appName,
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            themeMode: switch (prefs.themeMode) {
              AppThemeMode.system => ThemeMode.system,
              AppThemeMode.light => ThemeMode.light,
              AppThemeMode.dark => ThemeMode.dark,
            },
            locale: const Locale('it'),
            supportedLocales: const [Locale('it')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            routerConfig: ref.watch(routerProvider),
            builder: (context, child) => _ResumeRefresh(
              child: child ?? const SizedBox.shrink(),
            ),
          ),
          loading: () => const _BootstrapScaffold(child: _SplashBody()),
          error: (error, stackTrace) => _BootstrapScaffold(
            child: _BootstrapError(
              title: 'Non riesco a caricare le preferenze',
              icon: Icons.storage_rounded,
              message: userMessageFor(error),
              onRetry: () => ref.invalidate(preferencesProvider),
            ),
          ),
        );
      },
    );
  }
}

/// Alla ripresa dell'app i dati condivisi possono essere cambiati su un altro
/// dispositivo: li ricarichiamo senza toccare la sessione.
class _ResumeRefresh extends ConsumerStatefulWidget {
  const _ResumeRefresh({required this.child});

  final Widget child;

  @override
  ConsumerState<_ResumeRefresh> createState() => _ResumeRefreshState();
}

class _ResumeRefreshState extends ConsumerState<_ResumeRefresh> {
  late final AppLifecycleListener _listener;

  @override
  void initState() {
    super.initState();
    _listener = AppLifecycleListener(
      onResume: () {
        if (AppConfig.usesApi) unawaited(refreshSharedData(ref));
      },
    );
  }

  @override
  void dispose() {
    _listener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _BootstrapScaffold extends StatelessWidget {
  const _BootstrapScaffold({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.system,
      home: child,
    );
  }
}

class _SplashBody extends StatelessWidget {
  const _SplashBody();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const ScenaLogo(size: 64, showWordmark: false),
          const SizedBox(height: 20),
          Text(
            'Scena',
            style: theme.textTheme.displaySmall?.copyWith(
              fontFamily: 'Fraunces',
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Preparo la tua serata…',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 28),
          const SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
        ],
      ),
    );
  }
}

class _BootstrapError extends StatelessWidget {
  const _BootstrapError({
    required this.title,
    required this.icon,
    required this.message,
    required this.onRetry,
  });

  final String title;
  final IconData icon;
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 44,
                color: theme.colorScheme.error,
              ),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Riprova'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
