import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/config/app_config.dart';
import '../domain/entities/media_item.dart';
import '../features/auth/login_page.dart';
import '../features/auth/register_page.dart';
import '../features/auth/verify_registration_page.dart';
import '../features/discover/discover_page.dart';
import '../features/home/home_page.dart';
import '../features/landing/landing_page.dart';
import '../features/library/library_page.dart';
import '../features/media/media_detail_page.dart';
import '../features/media/person_credits_page.dart';
import '../features/onboarding/onboarding_page.dart';
import '../features/search/search_page.dart';
import '../features/settings/settings_page.dart';
import '../widgets/empty_state.dart';
import '../widgets/scena_logo.dart';
import 'providers.dart';
import 'session.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final session = ref.watch(sessionProvider);
  final signedIn = !AppConfig.usesApi || session.value != null;
  final onboardingCompleted = ref.watch(
    preferencesProvider.select(
      (value) => value.value?.onboardingCompleted ?? false,
    ),
  );

  return GoRouter(
    initialLocation: '/',
    redirect: (context, state) {
      final path = state.uri.path;

      if (AppConfig.usesApi) {
        final onAuthPage = path == '/login' ||
            path == '/register' ||
            path == '/register/verify';
        final onWelcome = path == '/welcome';
        if (!signedIn) return onAuthPage || onWelcome ? null : '/welcome';
        if (onAuthPage || onWelcome) return '/';
      }

      final onOnboarding = path == '/onboarding';
      if (!onboardingCompleted && !onOnboarding) return '/onboarding';
      if (onboardingCompleted && onOnboarding) return '/';
      return null;
    },
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AppShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/',
                name: 'home',
                builder: (context, state) => const HomePage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/library',
                name: 'library',
                builder: (context, state) => const LibraryPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/search',
                name: 'search',
                builder: (context, state) {
                  final query = state.uri.queryParameters['q'];
                  final type = state.uri.queryParameters['type'];
                  return SearchPage(
                    initialQuery: query,
                    initialType: type,
                  );
                },
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/discover',
                name: 'discover',
                builder: (context, state) => const DiscoverPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/settings',
                name: 'settings',
                builder: (context, state) => const SettingsPage(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/media/:type/:tmdbId',
        name: 'media',
        builder: (context, state) {
          return MediaDetailPage(
            typeValue: state.pathParameters['type'] ?? 'movie',
            tmdbId:
                int.tryParse(state.pathParameters['tmdbId'] ?? '') ?? 0,
          );
        },
      ),
      GoRoute(
        path: '/person/:personId',
        name: 'person',
        builder: (context, state) {
          final query = state.uri.queryParameters;
          return PersonCreditsPage(
            personId: int.tryParse(state.pathParameters['personId'] ?? '') ?? 0,
            role: query['role'] == PersonCreditRole.director.name
                ? PersonCreditRole.director
                : PersonCreditRole.cast,
            personName: query['name'] ?? '',
            profilePath: query['profile'],
          );
        },
      ),
      GoRoute(
        path: '/onboarding',
        name: 'onboarding',
        builder: (context, state) => const OnboardingPage(),
      ),
      GoRoute(
        path: '/welcome',
        name: 'welcome',
        builder: (context, state) => const LandingPage(),
      ),
      GoRoute(
        path: '/login',
        name: 'login',
        builder: (context, state) => const LoginPage(),
      ),
      GoRoute(
        path: '/register',
        name: 'register',
        builder: (context, state) => const RegisterPage(),
      ),
      GoRoute(
        path: '/register/verify',
        name: 'registerVerify',
        builder: (context, state) => VerifyRegistrationPage(
          email: state.uri.queryParameters['email'] ?? '',
        ),
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      appBar: AppBar(title: const Text('Pagina non trovata')),
      body: Center(
        child: ErrorView(
          title: 'Questa scena non esiste',
          message: 'Il collegamento che hai aperto non porta a nessuna pagina.',
          onRetry: () => context.go('/'),
          retryLabel: 'Torna alla home',
        ),
      ),
    ),
  );
});

class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  static const _destinations = [
    _ShellDestination(
      label: 'Stasera',
      icon: Icons.nightlight_outlined,
      selectedIcon: Icons.nightlight_round,
    ),
    _ShellDestination(
      label: 'Libreria',
      icon: Icons.video_library_outlined,
      selectedIcon: Icons.video_library_rounded,
    ),
    _ShellDestination(
      label: 'Cerca',
      icon: Icons.search_rounded,
      selectedIcon: Icons.search_rounded,
    ),
    _ShellDestination(
      label: 'Scopri',
      icon: Icons.explore_outlined,
      selectedIcon: Icons.explore_rounded,
    ),
    _ShellDestination(
      label: 'Impostazioni',
      icon: Icons.tune_rounded,
      selectedIcon: Icons.tune_rounded,
    ),
  ];

  void _goBranch(int index) {
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isCompact = MediaQuery.sizeOf(context).width < 700;
    final isExpanded = MediaQuery.sizeOf(context).width >= 1100;
    final currentIndex = navigationShell.currentIndex;

    final body = Row(
      children: [
        if (!isCompact) ...[
          NavigationRail(
            selectedIndex: currentIndex,
            onDestinationSelected: _goBranch,
            extended: isExpanded,
            labelType: isExpanded
                ? NavigationRailLabelType.none
                : NavigationRailLabelType.selected,
            groupAlignment: -0.65,
            leading: const Padding(
              padding: EdgeInsets.only(top: 18, bottom: 26),
              child: Center(
                child: ScenaLogo(size: 68, showWordmark: false),
              ),
            ),
            trailing: Expanded(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 18),
                  child: isExpanded
                      ? Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.keyboard_command_key_rounded,
                                size: 16,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Ctrl / ⌘ + K per cercare',
                                style: Theme.of(context)
                                    .textTheme
                                    .labelSmall
                                    ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                    ),
                              ),
                            ],
                          ),
                        )
                      : Tooltip(
                          message: 'Cerca (Ctrl/⌘ + K)',
                          child: IconButton(
                            onPressed: () => _goBranch(2),
                            icon: const Icon(Icons.search_rounded),
                          ),
                        ),
                ),
              ),
            ),
            destinations: [
              for (final destination in _destinations)
                NavigationRailDestination(
                  icon: Icon(destination.icon),
                  selectedIcon: Icon(destination.selectedIcon),
                  label: Text(destination.label),
                ),
            ],
          ),
          VerticalDivider(
            width: 1,
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ],
        Expanded(
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.keyK, control: true):
                  () => _goBranch(2),
              const SingleActivator(LogicalKeyboardKey.keyK, meta: true):
                  () => _goBranch(2),
            },
            child: Focus(
              autofocus: true,
              child: navigationShell,
            ),
          ),
        ),
      ],
    );

    if (!isCompact) {
      return Scaffold(body: body);
    }

    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: currentIndex,
        onDestinationSelected: _goBranch,
        destinations: [
          for (final destination in _destinations)
            NavigationDestination(
              icon: Icon(destination.icon),
              selectedIcon: Icon(destination.selectedIcon),
              label: destination.label,
            ),
        ],
      ),
    );
  }
}

class _ShellDestination {
  const _ShellDestination({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}
