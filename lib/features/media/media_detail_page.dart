import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/errors/app_exception.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/breakpoints.dart';
import '../../core/utils/snackbars.dart';
import '../../domain/entities/enums.dart';
import '../../domain/entities/library_entry.dart';
import '../../domain/entities/library_list.dart';
import '../../domain/entities/media_item.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/media_artwork.dart';
import '../../widgets/status_pill.dart';
import '../library/entry_editor_sheet.dart';
import '../library/list_target_selector.dart';

class MediaDetailPage extends ConsumerStatefulWidget {
  const MediaDetailPage({
    super.key,
    required this.typeValue,
    required this.tmdbId,
  });

  final String typeValue;
  final int tmdbId;

  @override
  ConsumerState<MediaDetailPage> createState() => _MediaDetailPageState();
}

class _MediaDetailPageState extends ConsumerState<MediaDetailPage> {
  var _busy = false;
  String? _targetListId;

  MediaType? get _type {
    for (final type in MediaType.values) {
      if (type.value == widget.typeValue) return type;
    }
    return null;
  }

  MediaLookup get _lookup => MediaLookup(type: _type!, tmdbId: widget.tmdbId);

  LibraryEntryWithMedia? _entryFor(
    List<LibraryEntryWithMedia> library,
    MediaType type,
  ) {
    for (final item in library) {
      if (item.media.tmdbId == widget.tmdbId &&
          item.media.mediaType == type) {
        return item;
      }
    }
    return null;
  }

  Future<void> _add(
    MediaItem media, {
    LibraryStatus status = LibraryStatus.toWatch,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final targetListId = _targetListId;
      final result = await ref.read(addToLibraryProvider).call(
            media,
            status: status,
            listIds: targetListId == null ? const {} : {targetListId},
          );
      if (!mounted) return;
      final lists = ref.read(libraryListsProvider).value ??
          const <LibraryList>[];
      final list = lists.where(
        (item) => targetListId == null ? item.isDefault : item.id == targetListId,
      );
      final listName = list.isEmpty ? LibraryList.defaultName : list.first.name;
      final statusPart = result.entry.status == LibraryStatus.toWatch
          ? ''
          : ' come «${result.entry.status.label}»';
      showScenaSnackBar(
        context,
        '«${media.title}» aggiunto a «$listName»$statusPart.',
      );
    } on Object catch (error) {
      if (!mounted) return;
      showScenaSnackBar(context, userMessageFor(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _changeStatus(
    LibraryEntryWithMedia item,
    LibraryStatus status,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref.read(changeLibraryStatusProvider).call(item, status);
      if (!mounted) return;
      showScenaSnackBar(context, 'Stato aggiornato: ${status.label}.');
    } on Object catch (error) {
      if (!mounted) return;
      showScenaSnackBar(context, userMessageFor(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _markEpisode(LibraryEntryWithMedia item) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final updated = await ref.read(markEpisodeWatchedProvider).call(item);
      if (!mounted) return;
      showScenaSnackBar(
        context,
        'Episodio segnato. Prossimo: ${updated.entry.nextEpisodeLabel ?? '—'}.',
      );
    } on Object catch (error) {
      if (!mounted) return;
      showScenaSnackBar(context, userMessageFor(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _markWatched(LibraryEntryWithMedia item) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref.read(markWatchedProvider).call(item);
      if (!mounted) return;
      showScenaSnackBar(context, '«${item.media.title}» segnato come visto.');
    } on Object catch (error) {
      if (!mounted) return;
      showScenaSnackBar(context, userMessageFor(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(LibraryEntryWithMedia item) async {
    final confirmed = await confirmAction(
      context,
      title: 'Rimuovere dalla libreria?',
      message: '«${item.media.title}» e i suoi eventi verranno eliminati.',
      confirmLabel: 'Rimuovi',
      destructive: true,
    );
    if (!confirmed) return;
    try {
      await ref.read(libraryRepositoryProvider).deleteEntry(item.entry.id);
      if (!mounted) return;
      showScenaSnackBar(context, 'Titolo rimosso dalla libreria.');
    } on Object catch (error) {
      if (!mounted) return;
      showScenaSnackBar(context, userMessageFor(error));
    }
  }

  void _openPerson(Person person, PersonCreditRole role) {
    final name = person.name.trim();
    final uri = Uri(
      path: '/person/${person.id}',
      queryParameters: {
        'role': role.name,
        if (name.isNotEmpty) 'name': name,
        if (person.profilePath != null) 'profile': person.profilePath,
      },
    );
    context.push(uri.toString());
  }

  void _showPosterViewer(MediaItem media) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.92),
      builder: (context) => _PosterViewer(
        media: media,
        heroTag: 'poster:${media.key}',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final type = _type;
    if (type == null || widget.tmdbId <= 0) {
      return Scaffold(
        appBar: AppBar(title: const Text('Titolo non valido')),
        body: ErrorView(
          title: 'Collegamento non valido',
          message: 'Il tipo di contenuto o l’identificativo non sono validi.',
          onRetry: () => context.go('/'),
          retryLabel: 'Torna alla home',
        ),
      );
    }

    final library = ref.watch(libraryProvider).value ?? const [];
    final entry = _entryFor(library, type);
    final details = ref.watch(mediaDetailsProvider(_lookup));

    return details.when(
      data: (value) => _buildPage(value, entry),
      loading: () {
        if (entry != null) {
          return _buildPage(
            MediaDetails(media: entry.media),
            entry,
            loadingOverlay: true,
          );
        }
        return Scaffold(
          appBar: AppBar(),
          body: const Center(child: CircularProgressIndicator()),
        );
      },
      error: (error, stackTrace) {
        if (entry != null) {
          return _buildPage(
            MediaDetails(media: entry.media),
            entry,
            errorMessage: userMessageFor(error),
          );
        }
        return Scaffold(
          appBar: AppBar(),
          body: ErrorView(
            title: 'Non riesco a caricare il titolo',
            message: userMessageFor(error),
            onRetry: () => ref.invalidate(mediaDetailsProvider(_lookup)),
          ),
        );
      },
    );
  }

  Widget _buildPage(
    MediaDetails details,
    LibraryEntryWithMedia? entry, {
    bool loadingOverlay = false,
    String? errorMessage,
  }) {
    final media = details.media;
    final theme = Theme.of(context);
    final isTv = media.mediaType == MediaType.tv;
    final backdrop = media.backdropPath;
    final poster = media.posterPath;

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(mediaDetailsProvider(_lookup)),
        child: CustomScrollView(
          slivers: [
            SliverAppBar(
              pinned: true,
              expandedHeight: context.isCompact ? 270 : 350,
              backgroundColor: theme.colorScheme.surface,
              leading: IconButton.filledTonal(
                onPressed: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/library');
                  }
                },
                icon: const Icon(Icons.arrow_back_rounded),
                tooltip: 'Indietro',
              ),
              flexibleSpace: FlexibleSpaceBar(
                background: Stack(
                  fit: StackFit.expand,
                  children: [
                    MediaArtwork(
                      path: backdrop ?? poster,
                      backdrop: backdrop != null,
                      borderRadius: 0,
                      fit: BoxFit.cover,
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            theme.colorScheme.surface.withValues(alpha: 0.18),
                            theme.colorScheme.surface.withValues(alpha: 0.55),
                            theme.colorScheme.surface,
                          ],
                          stops: const [0, 0.62, 1],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: Breakpoints.contentMaxWidth,
                  ),
                  child: Padding(
                    padding: context.pagePadding.copyWith(top: 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (loadingOverlay) const LinearProgressIndicator(),
                        if (errorMessage != null) ...[
                          _InfoBanner(
                            message:
                                'Dati TMDB non disponibili ora: mostro i '
                                'metadati salvati. $errorMessage',
                            warning: true,
                          ),
                          const SizedBox(height: 14),
                        ],
                        if (details.isFromCache) ...[
                          const _InfoBanner(
                            message:
                                'Dettagli dalla cache locale: potrebbero non '
                                'essere aggiornati.',
                          ),
                          const SizedBox(height: 14),
                        ],
                        _HeaderSection(
                          media: media,
                          entry: entry,
                          isTv: isTv,
                          onPosterTap: () => _showPosterViewer(media),
                        ),
                        const SizedBox(height: 22),
                        _ActionsSection(
                          media: media,
                          entry: entry,
                          busy: _busy,
                          targetListId: _targetListId,
                          onTargetListChanged: (listId) =>
                              setState(() => _targetListId = listId),
                          onAdd: (status) => _add(media, status: status),
                          onStatus: (status) =>
                              entry == null ? null : _changeStatus(entry, status),
                          onMarkEpisode: () =>
                              entry == null ? null : _markEpisode(entry),
                          onMarkWatched: () =>
                              entry == null ? null : _markWatched(entry),
                          onEdit: entry == null
                              ? null
                              : () => showLibraryEditor(context, entry),
                          onDelete: entry == null ? null : () => _delete(entry),
                        ),
                        if (entry != null &&
                            (entry.entry.personalNote?.trim().isNotEmpty ??
                                false)) ...[
                          const SizedBox(height: 20),
                          _PersonalNote(entry: entry),
                        ],
                        const SizedBox(height: 24),
                        _Section(
                          title: 'Trama',
                          child: Text(
                            media.overview.trim().isEmpty
                                ? 'Nessuna trama disponibile.'
                                : media.overview.trim(),
                            style: theme.textTheme.bodyLarge?.copyWith(
                              height: 1.55,
                            ),
                          ),
                        ),
                        if (media.genres.isNotEmpty) ...[
                          const SizedBox(height: 24),
                          _Section(
                            title: 'Generi',
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final genre in media.genres)
                                  Chip(label: Text(genre.name)),
                              ],
                            ),
                          ),
                        ],
                        if (details.directors.isNotEmpty) ...[
                          const SizedBox(height: 24),
                          _Section(
                            title: isTv ? 'Creato da' : 'Regia',
                            child: Wrap(
                              spacing: 12,
                              runSpacing: 12,
                              children: [
                                for (final person in details.directors)
                                  _PersonCard(
                                    name: person.name,
                                    profilePath: person.profilePath,
                                    width: _personCardWidth(context),
                                    imageHeight: _personImageHeight(context),
                                    height: _personImageHeight(context) +
                                        _directorTextHeight,
                                    onTap: () => _openPerson(
                                      person,
                                      PersonCreditRole.director,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                        if (details.cast.isNotEmpty) ...[
                          const SizedBox(height: 24),
                          _Section(
                            title: 'Cast',
                            child: _CastRow(
                              members: details.cast,
                              onPersonTap: (member) =>
                                  _openPerson(member, PersonCreditRole.cast),
                            ),
                          ),
                        ],
                        const SizedBox(height: 32),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CastRow extends StatefulWidget {
  const _CastRow({required this.members, required this.onPersonTap});

  final List<CastMember> members;
  final ValueChanged<CastMember> onPersonTap;

  @override
  State<_CastRow> createState() => _CastRowState();
}

class _CastRowState extends State<_CastRow> {
  final _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = _personCardWidth(context);
    final imageHeight = _personImageHeight(context);
    final cardHeight = imageHeight + _castTextHeight;
    final list = ScrollConfiguration(
      behavior: const _PersonScrollBehavior(),
      child: ListView.separated(
        controller: _controller,
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.zero,
        itemCount: widget.members.length,
        separatorBuilder: (context, index) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final member = widget.members[index];
          return _PersonCard(
            name: member.name,
            character: member.character,
            profilePath: member.profilePath,
            width: width,
            imageHeight: imageHeight,
            height: cardHeight,
            onTap: () => widget.onPersonTap(member),
          );
        },
      ),
    );

    final row = context.isCompact
        ? list
        : Scrollbar(
            controller: _controller,
            thumbVisibility: true,
            trackVisibility: true,
            interactive: true,
            thickness: 6,
            radius: const Radius.circular(3),
            scrollbarOrientation: ScrollbarOrientation.bottom,
            child: Padding(
              padding: const EdgeInsets.only(bottom: _castScrollbarGap),
              child: list,
            ),
          );

    return SizedBox(
      height: cardHeight + (context.isCompact ? 0 : _castScrollbarGap),
      child: row,
    );
  }
}

class _PersonCard extends StatelessWidget {
  const _PersonCard({
    required this.name,
    required this.width,
    required this.height,
    required this.imageHeight,
    required this.onTap,
    this.character,
    this.profilePath,
  });

  final String name;
  final String? character;
  final String? profilePath;
  final double width;
  final double height;
  final double imageHeight;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final characterText = character?.trim();
    return SizedBox(
      width: width,
      height: height,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PersonPortrait(
                profilePath: profilePath,
                width: width,
                height: imageHeight,
                borderRadius: 0,
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          height: 1.2,
                        ),
                      ),
                      if (characterText != null && characterText.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          characterText,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            height: 1.25,
                          ),
                        ),
                      ],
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
}

double _personCardWidth(BuildContext context) =>
    context.isCompact ? 136 : 152;

double _personImageHeight(BuildContext context) =>
    _personCardWidth(context) * 1.5;

const double _directorTextHeight = 64;
const double _castTextHeight = 96;
const double _castScrollbarGap = 12;

/// Sul Web/desktop Flutter non include il mouse tra i dispositivi di drag:
/// senza questa configurazione la lista del cast non si può trascinare.
class _PersonScrollBehavior extends MaterialScrollBehavior {
  const _PersonScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.stylus,
        PointerDeviceKind.invertedStylus,
        PointerDeviceKind.trackpad,
      };
}

class _HeaderSection extends StatelessWidget {
  const _HeaderSection({
    required this.media,
    required this.entry,
    required this.isTv,
    required this.onPosterTap,
  });

  final MediaItem media;
  final LibraryEntryWithMedia? entry;
  final bool isTv;
  final VoidCallback onPosterTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final meta = <String>[
      if (media.releaseYear != null) '${media.releaseYear}',
      if (isTv) ...[
        if (media.numberOfSeasons != null) '${media.numberOfSeasons} stagioni',
        if (media.numberOfEpisodes != null) '${media.numberOfEpisodes} episodi',
        media.durationLabel(),
      ] else
        media.durationLabel(),
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          button: true,
          label: 'Ingrandisci locandina di ${media.title}',
          child: GestureDetector(
            onTap: onPosterTap,
            child: Stack(
              children: [
                Hero(
                  tag: 'poster:${media.key}',
                  child: MediaPoster(
                    media: media,
                    width: context.isCompact ? 108 : 160,
                    height: context.isCompact ? 162 : 240,
                    borderRadius: 16,
                  ),
                ),
                const Positioned(
                  right: 8,
                  bottom: 8,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Color(0x99000000),
                        shape: BoxShape.circle,
                      ),
                      child: Padding(
                        padding: EdgeInsets.all(6),
                        child: Icon(
                          Icons.zoom_in_rounded,
                          size: 16,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                media.title,
                style: (context.isCompact
                        ? theme.textTheme.headlineMedium
                        : theme.textTheme.displaySmall)
                    ?.copyWith(height: 1.05),
              ),
              if (media.originalTitle != null &&
                  media.originalTitle!.trim().isNotEmpty &&
                  media.originalTitle != media.title) ...[
                const SizedBox(height: 4),
                Text(
                  media.originalTitle!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Text(
                meta.join(' · '),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (media.tmdbVoteAverage > 0)
                    _RatingBadge(
                      icon: Icons.star_rounded,
                      label:
                          'TMDB ${media.tmdbVoteAverage.toStringAsFixed(1)}/10',
                      color: context.scenaColors.gold,
                    ),
                  if (entry != null)
                    LibraryStatusPill(status: entry!.entry.status),
                  if (entry?.entry.personalRating != null)
                    _RatingBadge(
                      icon: Icons.person_rounded,
                      label: '${entry!.entry.personalRating}/10',
                      color: theme.colorScheme.secondary,
                    ),
                  if (entry?.entry.nextEpisodeLabel != null)
                    _RatingBadge(
                      icon: Icons.play_circle_outline_rounded,
                      label: entry!.entry.nextEpisodeLabel!,
                      color: theme.colorScheme.primary,
                    ),
                ],
              ),
              if (media.tvStatus != null && isTv) ...[
                const SizedBox(height: 8),
                Text(
                  'Stato serie: ${media.tvStatus}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Locandina ingrandita: condivide l'Hero con il dettaglio e si chiude
/// toccando l'immagine o il pulsante in alto a destra.
class _PosterViewer extends StatelessWidget {
  const _PosterViewer({required this.media, required this.heroTag});

  final MediaItem media;
  final String heroTag;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      shadowColor: Colors.transparent,
      clipBehavior: Clip.none,
      insetPadding: const EdgeInsets.all(16),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final screen = MediaQuery.sizeOf(context);
          final maxWidth =
              constraints.hasBoundedWidth ? constraints.maxWidth : screen.width;
          final maxHeight = constraints.hasBoundedHeight
              ? constraints.maxHeight
              : screen.height;
          final posterRatio = 2 / 3;
          var width = maxWidth;
          var height = width / posterRatio;
          if (height > maxHeight) {
            height = maxHeight;
            width = height * posterRatio;
          }

          return Stack(
            alignment: Alignment.center,
            children: [
              GestureDetector(
                onTap: () => Navigator.of(context).pop(),
                child: Semantics(
                  container: true,
                  button: true,
                  label: 'Chiudi locandina ingrandita',
                  child: Hero(
                    tag: heroTag,
                    child: MediaArtwork(
                      path: media.posterPath,
                      width: width,
                      height: height,
                      borderRadius: 20,
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 8,
                top: 8,
                child: IconButton.filledTonal(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                  tooltip: 'Chiudi',
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: const BorderRadius.vertical(
                        bottom: Radius.circular(20),
                      ),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.75),
                        ],
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 24, 16, 14),
                      child: Text(
                        media.title,
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _RatingBadge extends StatelessWidget {
  const _RatingBadge({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
          ),
        ],
      ),
    );
  }
}

class _ActionsSection extends StatelessWidget {
  const _ActionsSection({
    required this.media,
    required this.entry,
    required this.busy,
    required this.targetListId,
    required this.onTargetListChanged,
    required this.onAdd,
    required this.onStatus,
    required this.onMarkEpisode,
    required this.onMarkWatched,
    required this.onEdit,
    required this.onDelete,
  });

  final MediaItem media;
  final LibraryEntryWithMedia? entry;
  final bool busy;
  final String? targetListId;
  final ValueChanged<String?> onTargetListChanged;
  final ValueChanged<LibraryStatus> onAdd;
  final ValueChanged<LibraryStatus>? onStatus;
  final VoidCallback? onMarkEpisode;
  final VoidCallback? onMarkWatched;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isTv = media.mediaType == MediaType.tv;
    if (entry == null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: theme.colorScheme.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Non è ancora nella tua libreria',
                style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Salvalo per includerlo nelle proposte della serata.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            ListTargetSelector(
              value: targetListId,
              onChanged: onTargetListChanged,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                FilledButton.icon(
                  onPressed: busy ? null : () => onAdd(LibraryStatus.toWatch),
                  icon: const Icon(Icons.bookmark_add_outlined),
                  label: const Text('Aggiungi alla libreria'),
                ),
                OutlinedButton.icon(
                  onPressed: busy
                      ? null
                      : () => onAdd(
                            isTv
                                ? LibraryStatus.inProgress
                                : LibraryStatus.completed,
                          ),
                  icon: Icon(
                    isTv
                        ? Icons.play_arrow_rounded
                        : Icons.check_circle_outline_rounded,
                  ),
                  label: Text(isTv ? 'Inizia a guardare' : 'Ho già visto'),
                ),
              ],
            ),
          ],
        ),
      );
    }

    final item = entry!;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              LibraryStatusPill(status: item.entry.status),
              const SizedBox(width: 8),
              if (item.entry.nextEpisodeLabel != null)
                Text(
                  'Prossimo: ${item.entry.nextEpisodeLabel}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              const Spacer(),
              if (busy)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (isTv)
                FilledButton.icon(
                  onPressed: busy ? null : onMarkEpisode,
                  icon: const Icon(Icons.skip_next_rounded),
                  label: const Text('Segna episodio'),
                )
              else
                FilledButton.icon(
                  onPressed: busy ? null : onMarkWatched,
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('Segna come visto'),
                ),
              OutlinedButton.icon(
                onPressed: busy ? null : onEdit,
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Modifica'),
              ),
              PopupMenuButton<LibraryStatus>(
                enabled: !busy,
                onSelected: onStatus,
                tooltip: 'Cambia stato',
                itemBuilder: (context) => [
                  for (final status in LibraryStatus.values)
                    PopupMenuItem(
                      value: status,
                      child: Row(
                        children: [
                          if (status == item.entry.status)
                            Icon(
                              Icons.check_rounded,
                              size: 18,
                              color: context.scenaColors.gold,
                            )
                          else
                            const SizedBox(width: 18),
                          const SizedBox(width: 8),
                          Text(status.label),
                        ],
                      ),
                    ),
                ],
                child: const _MenuButtonLabel(
                  icon: Icons.swap_horiz_rounded,
                  label: 'Cambia stato',
                ),
              ),
              TextButton.icon(
                onPressed: busy ? null : onDelete,
                style: TextButton.styleFrom(
                  foregroundColor: theme.colorScheme.error,
                ),
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Rimuovi'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MenuButtonLabel extends StatelessWidget {
  const _MenuButtonLabel({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18),
          const SizedBox(width: 8),
          Text(
            label,
            style: theme.textTheme.labelLarge,
          ),
        ],
      ),
    );
  }
}

class _PersonalNote extends StatelessWidget {
  const _PersonalNote({required this.entry});

  final LibraryEntryWithMedia entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _Section(
      title: 'La tua nota',
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          entry.entry.personalNote!,
          style: theme.textTheme.bodyMedium?.copyWith(
            height: 1.45,
            fontStyle: FontStyle.italic,
          ),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 10),
        child,
      ],
    );
  }
}

class _InfoBanner extends StatelessWidget {
  const _InfoBanner({required this.message, this.warning = false});

  final String message;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color =
        warning ? context.scenaColors.warning : theme.colorScheme.secondary;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            warning ? Icons.warning_amber_rounded : Icons.info_outline_rounded,
            size: 18,
            color: color,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(message, style: theme.textTheme.bodySmall),
          ),
        ],
      ),
    );
  }
}
