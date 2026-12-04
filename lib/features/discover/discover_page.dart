import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/errors/app_exception.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/breakpoints.dart';
import '../../core/utils/date_formatters.dart';
import '../../domain/entities/enums.dart';
import '../../domain/entities/media_item.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/media_artwork.dart';
import '../../widgets/scena_logo.dart';
import '../../widgets/section_header.dart';
import 'discover_providers.dart';

class DiscoverPage extends StatelessWidget {
  const DiscoverPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const ScenaLogo(size: 30)),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: context.pagePadding,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: Breakpoints.contentMaxWidth,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Scopri', style: theme.textTheme.headlineLarge),
                  const SizedBox(height: 4),
                  Text(
                    'Novità in uscita e titoli più votati nei mercati di Stati '
                    'Uniti, Regno Unito e Italia.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 24),
                  const _DiscoverSection(
                    title: 'Nuovi film in uscita',
                    subtitle:
                        'Film in uscita da oggi nei mercati USA, Regno Unito e '
                        'Italia.',
                    request: DiscoverRequest(
                      type: MediaType.movie,
                      collection: DiscoverCollection.newReleases,
                    ),
                    emptyIcon: Icons.movie_filter_outlined,
                    emptyTitle: 'Nessun film in uscita',
                    emptyMessage:
                        'Al momento non ci sono film con una data di uscita '
                        'da oggi in poi.',
                  ),
                  const SizedBox(height: 30),
                  const _DiscoverSection(
                    title: 'Nuove serie TV in uscita',
                    subtitle:
                        'Prime visioni da oggi nei mercati USA, Regno Unito e '
                        'Italia.',
                    request: DiscoverRequest(
                      type: MediaType.tv,
                      collection: DiscoverCollection.newReleases,
                    ),
                    emptyIcon: Icons.live_tv_outlined,
                    emptyTitle: 'Nessuna serie in uscita',
                    emptyMessage:
                        'Al momento non ci sono serie con una data di uscita '
                        'da oggi in poi.',
                  ),
                  const SizedBox(height: 30),
                  const _DiscoverSection(
                    title: 'Top 20 film più votati',
                    subtitle:
                        'I film più votati su TMDB nei mercati USA, Regno '
                        'Unito e Italia.',
                    request: DiscoverRequest(
                      type: MediaType.movie,
                      collection: DiscoverCollection.topRated,
                    ),
                    emptyIcon: Icons.star_outline_rounded,
                    emptyTitle: 'Nessun film da mostrare',
                    emptyMessage:
                        'Non è stato possibile recuperare la classifica dei '
                        'film più votati.',
                  ),
                  const SizedBox(height: 30),
                  const _DiscoverSection(
                    title: 'Top 20 serie TV più votate',
                    subtitle:
                        'Le serie più votate su TMDB nei mercati USA, Regno '
                        'Unito e Italia.',
                    request: DiscoverRequest(
                      type: MediaType.tv,
                      collection: DiscoverCollection.topRated,
                    ),
                    emptyIcon: Icons.star_outline_rounded,
                    emptyTitle: 'Nessuna serie da mostrare',
                    emptyMessage:
                        'Non è stato possibile recuperare la classifica delle '
                        'serie più votate.',
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DiscoverSection extends ConsumerWidget {
  const _DiscoverSection({
    required this.title,
    required this.subtitle,
    required this.request,
    required this.emptyIcon,
    required this.emptyTitle,
    required this.emptyMessage,
  });

  final String title;
  final String subtitle;
  final DiscoverRequest request;
  final IconData emptyIcon;
  final String emptyTitle;
  final String emptyMessage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(discoverProvider(request));
    final showReleaseDate =
        request.collection == DiscoverCollection.newReleases;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: title,
          subtitle: subtitle,
          action: IconButton(
            onPressed: () => ref.invalidate(discoverProvider(request)),
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Aggiorna',
            visualDensity: VisualDensity.compact,
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: _cardHeight(context),
          child: page.when(
            data: (value) => value.items.isEmpty
                ? Center(
                    child: EmptyState(
                      icon: emptyIcon,
                      title: emptyTitle,
                      message: emptyMessage,
                      compact: true,
                    ),
                  )
                : _DiscoverRow(
                    items: value.items,
                    showReleaseDate: showReleaseDate,
                  ),
            loading: () => const _DiscoverSkeletonRow(),
            error: (error, stackTrace) => Center(
              child: ErrorView(
                message: userMessageFor(error),
                onRetry: () => ref.invalidate(discoverProvider(request)),
                compact: true,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DiscoverRow extends StatefulWidget {
  const _DiscoverRow({required this.items, required this.showReleaseDate});

  final List<MediaItem> items;
  final bool showReleaseDate;

  @override
  State<_DiscoverRow> createState() => _DiscoverRowState();
}

class _DiscoverRowState extends State<_DiscoverRow> {
  final _controller = ScrollController();

  @override
  void initState() {
    super.initState();
    // Il controller notifica solo dopo uno scroll: serve un rebuild iniziale
    // per sapere se la riga è effettivamente scorrevole.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _scrollBy(double delta) {
    if (!_controller.hasClients) return;
    final position = _controller.position;
    final target = (position.pixels + delta)
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();
    _controller.animateTo(
      target,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = _cardWidth(context);
    final height = _cardHeight(context);
    final list = ScrollConfiguration(
      behavior: const _DiscoverScrollBehavior(),
      child: ListView.separated(
        controller: _controller,
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.zero,
        itemCount: widget.items.length,
        separatorBuilder: (context, index) => const SizedBox(width: 12),
        itemBuilder: (context, index) => _DiscoverMediaCard(
          media: widget.items[index],
          width: width,
          height: height,
          showReleaseDate: widget.showReleaseDate,
        ),
      ),
    );

    if (context.isCompact) return list;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final position = _controller.hasClients ? _controller.position : null;
        final canScroll = position != null && position.maxScrollExtent > 0;
        final atStart =
            position == null || position.pixels <= position.minScrollExtent;
        final atEnd =
            position == null || position.pixels >= position.maxScrollExtent;

        return Stack(
          children: [
            Positioned.fill(child: list),
            if (canScroll) ...[
              Positioned(
                left: 2,
                top: 0,
                bottom: 0,
                child: Center(
                  child: _ScrollButton(
                    icon: Icons.chevron_left_rounded,
                    tooltip: 'Scorri a sinistra',
                    onPressed: atStart ? null : () => _scrollBy(-width * 2),
                  ),
                ),
              ),
              Positioned(
                right: 2,
                top: 0,
                bottom: 0,
                child: Center(
                  child: _ScrollButton(
                    icon: Icons.chevron_right_rounded,
                    tooltip: 'Scorri a destra',
                    onPressed: atEnd ? null : () => _scrollBy(width * 2),
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _ScrollButton extends StatelessWidget {
  const _ScrollButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface.withValues(alpha: 0.92),
      shape: const CircleBorder(),
      elevation: 2,
      child: IconButton(
        onPressed: onPressed,
        icon: Icon(icon, size: 20),
        tooltip: tooltip,
        padding: EdgeInsets.zero,
        visualDensity: VisualDensity.compact,
        constraints: const BoxConstraints.tightFor(width: 36, height: 36),
      ),
    );
  }
}

class _DiscoverMediaCard extends StatelessWidget {
  const _DiscoverMediaCard({
    required this.media,
    required this.width,
    required this.height,
    required this.showReleaseDate,
  });

  final MediaItem media;
  final double width;
  final double height;
  final bool showReleaseDate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final posterHeight = width * 1.5;
    return SizedBox(
      width: width,
      height: height,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () =>
              context.push('/media/${media.mediaType.value}/${media.tmdbId}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  MediaPoster(
                    media: media,
                    width: width,
                    height: posterHeight,
                    borderRadius: 0,
                  ),
                  if (media.tmdbVoteAverage > 0)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: _VoteBadge(vote: media.tmdbVoteAverage),
                    ),
                ],
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        media.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          height: 1.2,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        _meta(media, showReleaseDate),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _meta(MediaItem media, bool showReleaseDate) {
    final parts = <String>[];
    if (showReleaseDate && media.releaseDate != null) {
      parts.add(formatShortDate(media.releaseDate));
    } else if (media.releaseYear != null) {
      parts.add('${media.releaseYear}');
    }
    parts.add(media.mediaType.label);
    return parts.join(' · ');
  }
}

class _VoteBadge extends StatelessWidget {
  const _VoteBadge({required this.vote});

  final double vote;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.star_rounded, size: 13, color: context.scenaColors.gold),
          const SizedBox(width: 2),
          Text(
            vote.toStringAsFixed(1),
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _DiscoverSkeletonRow extends StatelessWidget {
  const _DiscoverSkeletonRow();

  static const _itemCount = 4;

  @override
  Widget build(BuildContext context) {
    final width = _cardWidth(context);
    final height = _cardHeight(context);
    return ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: _itemCount,
      separatorBuilder: (context, index) => const SizedBox(width: 12),
      itemBuilder: (context, index) =>
          _DiscoverSkeletonCard(width: width, height: height),
    );
  }
}

class _DiscoverSkeletonCard extends StatelessWidget {
  const _DiscoverSkeletonCard({required this.width, required this.height});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final posterHeight = width * 1.5;
    final lineColor = theme.colorScheme.surfaceContainerHigh;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.55),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: width,
            height: posterHeight,
            decoration: BoxDecoration(
              color: lineColor,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(21),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SkeletonLine(width: width - 20, height: 10, color: lineColor),
                const SizedBox(height: 6),
                _SkeletonLine(
                  width: (width - 20) * 0.65,
                  height: 10,
                  color: lineColor,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SkeletonLine extends StatelessWidget {
  const _SkeletonLine({
    required this.width,
    required this.height,
    required this.color,
  });

  final double width;
  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(999),
      ),
    );
  }
}

double _cardWidth(BuildContext context) => context.isCompact ? 136 : 152;

double _cardHeight(BuildContext context) => _cardWidth(context) * 1.5 + 78;

/// Sul Web/desktop Flutter non include il mouse tra i dispositivi di drag:
/// senza questa configurazione le righe orizzontali non si possono trascinare.
class _DiscoverScrollBehavior extends MaterialScrollBehavior {
  const _DiscoverScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.stylus,
    PointerDeviceKind.invertedStylus,
    PointerDeviceKind.trackpad,
  };
}
