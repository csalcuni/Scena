import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/errors/app_exception.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/breakpoints.dart';
import '../../domain/entities/media_item.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/media_artwork.dart';

class PersonCreditsPage extends ConsumerWidget {
  const PersonCreditsPage({
    super.key,
    required this.personId,
    required this.role,
    this.personName = '',
    this.profilePath,
  });

  final int personId;
  final PersonCreditRole role;
  final String personName;
  final String? profilePath;

  bool get _isDirector => role == PersonCreditRole.director;

  String get _roleTitle => _isDirector
      ? 'Film e serie dirette'
      : 'Film e serie interpretate';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = personName.trim();
    if (personId <= 0) {
      return Scaffold(
        appBar: AppBar(title: const Text('Persona non valida')),
        body: ErrorView(
          title: 'Collegamento non valido',
          message: 'L’identificativo della persona non è valido.',
          onRetry: () => context.go('/'),
          retryLabel: 'Torna alla home',
        ),
      );
    }

    final lookup = PersonCreditsLookup(personId: personId, role: role);
    final credits = ref.watch(personCreditsProvider(lookup));

    return Scaffold(
      appBar: AppBar(
        title: Text(
          name.isEmpty ? (_isDirector ? 'Regia' : 'Cast') : name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(personCreditsProvider(lookup)),
        child: credits.when(
          data: (items) => _PersonCreditsBody(
            name: name,
            roleTitle: _roleTitle,
            isDirector: _isDirector,
            profilePath: profilePath,
            items: items,
            onOpen: (media) => context.push(
              '/media/${media.mediaType.value}/${media.tmdbId}',
            ),
          ),
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stackTrace) => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              const SizedBox(height: 48),
              ErrorView(
                title: 'Non riesco a caricare i titoli',
                message: userMessageFor(error),
                onRetry: () =>
                    ref.invalidate(personCreditsProvider(lookup)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PersonCreditsBody extends StatelessWidget {
  const _PersonCreditsBody({
    required this.name,
    required this.roleTitle,
    required this.isDirector,
    required this.profilePath,
    required this.items,
    required this.onOpen,
  });

  final String name;
  final String roleTitle;
  final bool isDirector;
  final String? profilePath;
  final List<MediaItem> items;
  final ValueChanged<MediaItem> onOpen;

  @override
  Widget build(BuildContext context) {
    final header = _PersonHeader(
      name: name,
      roleTitle: roleTitle,
      isDirector: isDirector,
      profilePath: profilePath,
      count: items.length,
    );
    if (items.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: context.pagePadding,
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: Breakpoints.contentMaxWidth,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  header,
                  const SizedBox(height: 24),
                  EmptyState(
                    icon: Icons.movie_filter_outlined,
                    title: 'Nessun titolo trovato',
                    message: isDirector
                        ? 'Non risultano film o serie dirette da questa persona.'
                        : 'Non risultano film o serie interpretati da questa persona.',
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: Breakpoints.contentMaxWidth,
        ),
        child: ListView.separated(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: context.pagePadding,
          itemCount: items.length + 1,
          separatorBuilder: (context, index) =>
              SizedBox(height: index == 0 ? 20 : 10),
          itemBuilder: (context, index) {
            if (index == 0) return header;
            final media = items[index - 1];
            return _PersonCreditCard(
              media: media,
              onTap: () => onOpen(media),
            );
          },
        ),
      ),
    );
  }
}

class _PersonHeader extends StatelessWidget {
  const _PersonHeader({
    required this.name,
    required this.roleTitle,
    required this.isDirector,
    required this.profilePath,
    required this.count,
  });

  final String name;
  final String roleTitle;
  final bool isDirector;
  final String? profilePath;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = name.isEmpty ? (isDirector ? 'Regia' : 'Cast') : name;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PersonPortrait(
          profilePath: profilePath,
          width: context.isCompact ? 86 : 104,
          height: context.isCompact ? 108 : 130,
          borderRadius: 16,
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: (context.isCompact
                        ? theme.textTheme.headlineMedium
                        : theme.textTheme.headlineLarge)
                    ?.copyWith(height: 1.08),
              ),
              const SizedBox(height: 6),
              Text(roleTitle, style: theme.textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(
                count == 0
                    ? 'Nessun titolo disponibile.'
                    : '$count ${count == 1 ? 'titolo' : 'titoli'} · '
                        'dal più recente',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PersonCreditCard extends StatelessWidget {
  const _PersonCreditCard({required this.media, required this.onTap});

  final MediaItem media;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final meta = <String>[
      media.mediaType.label,
      if (media.releaseYear != null) '${media.releaseYear}',
    ];
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MediaPoster(
                media: media,
                width: 78,
                height: 117,
                borderRadius: 10,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            media.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                        if (media.tmdbVoteAverage > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: context.scenaColors.gold.withValues(
                                alpha: 0.14,
                              ),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.star_rounded,
                                  size: 13,
                                  color: context.scenaColors.gold,
                                ),
                                const SizedBox(width: 2),
                                Text(
                                  media.tmdbVoteAverage.toStringAsFixed(1),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      meta.join(' · '),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (media.overview.trim().isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        media.overview.trim(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
