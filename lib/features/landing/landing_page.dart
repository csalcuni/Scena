import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/breakpoints.dart';
import '../../widgets/scena_logo.dart';

/// Pagina pubblica mostrata prima dell'accesso: presenta Scena e porta alla
/// registrazione o al login. Nel router è raggiungibile in modalità backend,
/// quando non c'è una sessione attiva.
class LandingPage extends StatefulWidget {
  const LandingPage({super.key});

  @override
  State<LandingPage> createState() => _LandingPageState();
}

class _LandingPageState extends State<LandingPage> {
  final _howItWorksKey = GlobalKey();

  void _scrollToHowItWorks() {
    final target = _howItWorksKey.currentContext;
    if (target == null) return;
    Scrollable.ensureVisible(
      target,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: Stack(
        children: [
          Positioned(
            top: -180,
            right: -160,
            child: _Glow(
              color: context.scenaColors.glow.withValues(alpha: 0.20),
              size: 520,
            ),
          ),
          Positioned(
            top: 540,
            left: -200,
            child: _Glow(
              color: scheme.secondary.withValues(alpha: 0.10),
              size: 480,
            ),
          ),
          SingleChildScrollView(
            child: Column(
              children: [
                _LandingNav(onHowItWorks: _scrollToHowItWorks),
                const _Hero(),
                _HowItWorks(key: _howItWorksKey),
                const _ClosingCta(),
                const _Footer(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Navigazione
// ---------------------------------------------------------------------------

class _LandingNav extends StatelessWidget {
  const _LandingNav({required this.onHowItWorks});

  final VoidCallback onHowItWorks;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final compact = context.isCompact;
    final showLogin = context.screenWidth >= 400;

    return Container(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
          ),
        ),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: Breakpoints.contentMaxWidth,
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 16 : 40,
              vertical: 12,
            ),
            child: Row(
              children: [
                const ScenaLogo(size: 32),
                const Spacer(),
                if (!compact) ...[
                  TextButton(
                    onPressed: onHowItWorks,
                    child: const Text('Come funziona'),
                  ),
                  const SizedBox(width: 6),
                ],
                if (showLogin)
                  TextButton(
                    onPressed: () => context.push('/login'),
                    child: const Text('Accedi'),
                  ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () => context.push('/register'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    padding: EdgeInsets.symmetric(
                      horizontal: compact ? 16 : 22,
                    ),
                  ),
                  child: const Text('Registrati'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Hero
// ---------------------------------------------------------------------------

class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    final compact = context.isCompact;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: Breakpoints.contentMaxWidth,
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            compact ? 20 : 40,
            compact ? 32 : 64,
            compact ? 20 : 40,
            compact ? 36 : 72,
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 900;
              const copy = _HeroCopy();
              const preview = _TonightPreview();
              if (!wide) {
                return const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    copy,
                    SizedBox(height: 36),
                    Center(child: preview),
                  ],
                );
              }
              return const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 11, child: copy),
                  SizedBox(width: 56),
                  Expanded(flex: 10, child: preview),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _HeroCopy extends StatelessWidget {
  const _HeroCopy();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final gold = context.scenaColors.gold;
    final width = context.screenWidth;
    final headlineSize = width >= 1100
        ? 64.0
        : width >= 700
            ? 52.0
            : 38.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Eyebrow('IL PIANIFICATORE DELLA TUA SERATA'),
        const SizedBox(height: 20),
        Text.rich(
          TextSpan(
            children: [
              const TextSpan(text: 'La serata giusta,\n'),
              TextSpan(
                text: 'senza cercarla.',
                style: TextStyle(color: gold),
              ),
            ],
          ),
          style: theme.textTheme.displayLarge?.copyWith(
            fontSize: headlineSize,
            height: 1.04,
            letterSpacing: -1.6,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 20),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: Text(
            'Scena parte dai film e dalle serie che hai già salvato. '
            'Le racconti com’è la serata — tempo, umore, compagnia — e '
            'ricevi al massimo tre titoli, ognuno con il perché.',
            style: theme.textTheme.bodyLarge?.copyWith(
              fontSize: 17,
              height: 1.55,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(height: 28),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton(
              onPressed: () => context.push('/register'),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 18,
                ),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text('Inizia ora', overflow: TextOverflow.ellipsis),
                  ),
                  SizedBox(width: 10),
                  Icon(Icons.arrow_forward_rounded, size: 18),
                ],
              ),
            ),
            TextButton(
              onPressed: () => context.push('/login'),
              child: const Text('Ho già un account'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.auto_awesome_rounded, size: 14, color: gold),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                'Massimo 3 proposte · La tua libreria resta tua',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Anteprima della serata
// ---------------------------------------------------------------------------

class _TonightPreview extends StatelessWidget {
  const _TonightPreview();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final gold = context.scenaColors.gold;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 540),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: Transform.translate(
              offset: const Offset(10, 10),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: gold.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(28),
                ),
              ),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  scheme.surfaceContainerLowest,
                  scheme.surfaceContainerLow,
                ],
              ),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: scheme.outlineVariant),
              boxShadow: [
                BoxShadow(
                  color: gold.withValues(alpha: 0.10),
                  blurRadius: 48,
                  offset: const Offset(0, 20),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerLow.withValues(alpha: 0.5),
                      border: Border(
                        bottom: BorderSide(
                          color: scheme.outlineVariant.withValues(alpha: 0.6),
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        _TinyPill(label: 'SERATA DI STASERA', color: gold),
                        const Spacer(),
                        Icon(Icons.auto_awesome_rounded, size: 13, color: gold),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            '3 proposte',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Cosa guardiamo stasera?',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontFamily: 'Fraunces',
                            fontSize: 26,
                            height: 1.1,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          '2h · umore leggero · in due',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 16),
                        const _FeaturedSuggestion(),
                        const SizedBox(height: 14),
                        _CompactSuggestion(
                          title: 'Severance',
                          meta: 'Serie TV · S1 · E4',
                          status: 'Riprendi',
                          tone: scheme.secondary,
                          icon: Icons.play_circle_outline_rounded,
                          image: 'assets/posters/severance.jpg',
                        ),
                        Divider(
                          height: 22,
                          color: scheme.outlineVariant.withValues(alpha: 0.5),
                        ),
                        _CompactSuggestion(
                          title: 'Il grande Lebowski',
                          meta: '1998 · 117 min · Commedia',
                          status: 'In lista',
                          tone: context.scenaColors.warning,
                          icon: Icons.movie_outlined,
                          image: 'assets/posters/big_lebowski.jpg',
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Icon(
                              Icons.lightbulb_outline_rounded,
                              size: 14,
                              color: gold,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Massimo 3 proposte, ognuna con il suo perché.',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FeaturedSuggestion extends StatelessWidget {
  const _FeaturedSuggestion();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final gold = context.scenaColors.gold;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.8),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PosterThumb(
            width: 58,
            height: 86,
            color: gold,
            icon: Icons.movie_creation_outlined,
            image: 'assets/posters/warriors.jpg',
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
                        'I guerrieri della notte',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _TinyPill(label: 'DA VEDERE', color: gold),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  '1979 · 93 min · Azione',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: gold.withValues(alpha: 0.09),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.lightbulb_outline_rounded,
                        size: 13,
                        color: gold,
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          '93 minuti, dentro il tempo che hai: si chiude in '
                          'serata.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            height: 1.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactSuggestion extends StatelessWidget {
  const _CompactSuggestion({
    required this.title,
    required this.meta,
    required this.status,
    required this.tone,
    required this.icon,
    this.image,
  });

  final String title;
  final String meta;
  final String status;
  final Color tone;
  final IconData icon;
  final String? image;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        _PosterThumb(
          width: 38,
          height: 56,
          color: tone,
          icon: icon,
          image: image,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                meta,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        _TinyPill(label: status.toUpperCase(), color: tone),
      ],
    );
  }
}

class _PosterThumb extends StatelessWidget {
  const _PosterThumb({
    required this.width,
    required this.height,
    required this.color,
    required this.icon,
    this.image,
  });

  final double width;
  final double height;
  final Color color;
  final IconData icon;
  final String? image;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final placeholder = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            color.withValues(alpha: 0.35),
            scheme.surfaceContainerHigh,
          ],
        ),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      alignment: Alignment.center,
      child: Icon(
        icon,
        size: width * 0.4,
        color: color.withValues(alpha: 0.9),
      ),
    );

    final asset = image;
    if (asset == null) return placeholder;

    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: width,
        height: height,
        child: Image.asset(
          asset,
          fit: BoxFit.cover,
          excludeFromSemantics: true,
          errorBuilder: (context, error, stackTrace) => placeholder,
        ),
      ),
    );
  }
}

class _TinyPill extends StatelessWidget {
  const _TinyPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        maxLines: 1,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
              fontSize: 10,
            ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Come funziona
// ---------------------------------------------------------------------------

class _StepData {
  const _StepData({
    required this.number,
    required this.label,
    required this.icon,
    required this.title,
    required this.message,
  });

  final String number;
  final String label;
  final IconData icon;
  final String title;
  final String message;
}

class _HowItWorks extends StatelessWidget {
  const _HowItWorks({super.key});

  static const _steps = [
    _StepData(
      number: '01',
      label: 'LA LIBRERIA',
      icon: Icons.video_library_outlined,
      title: 'Salva ciò che ami',
      message: 'Film e serie in liste tutte tue: da vedere, in corso, viste. '
          'Anche «Film anni 80».',
    ),
    _StepData(
      number: '02',
      label: 'LA SERATA',
      icon: Icons.tune_rounded,
      title: 'Dimmi com’è stasera',
      message: 'Tempo, umore, compagnia e vincoli: le proposte cambiano con '
          'il momento.',
    ),
    _StepData(
      number: '03',
      label: 'LE PROPOSTE',
      icon: Icons.auto_awesome_rounded,
      title: 'Scegli e guarda',
      message: 'Massimo tre titoli, ognuno con il suo perché. Scarti? Scena '
          'ne tiene conto.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final compact = context.isCompact;
    final width = context.screenWidth;
    final headlineSize = width >= 1100
        ? 48.0
        : width >= 700
            ? 40.0
            : 30.0;
    final hairline = scheme.outlineVariant.withValues(alpha: 0.55);

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow.withValues(alpha: 0.55),
        border: Border.symmetric(
          horizontal: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: 0.45),
          ),
        ),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: Breakpoints.contentMaxWidth,
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 20 : 40,
              vertical: compact ? 32 : 56,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _Eyebrow('COME FUNZIONA'),
                const SizedBox(height: 16),
                Text(
                  'Dalla libreria alla serata.',
                  style: theme.textTheme.displayMedium?.copyWith(
                    fontSize: headlineSize,
                    height: 1.06,
                  ),
                ),
                const SizedBox(height: 10),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Text(
                    'Scena non ti sommerge di titoli: restringe il campo a '
                    'quelli che hai già scelto, poi ti aiuta a decidere.',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: scheme.onSurfaceVariant,
                      height: 1.5,
                    ),
                  ),
                ),
                const SizedBox(height: 34),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 840;
                    if (!wide) {
                      return Column(
                        children: [
                          for (var index = 0;
                              index < _steps.length;
                              index++) ...[
                            Divider(height: 1, color: hairline),
                            const SizedBox(height: 18),
                            _StepTile(data: _steps[index]),
                            if (index < _steps.length - 1)
                              const SizedBox(height: 24),
                          ],
                        ],
                      );
                    }
                    return Column(
                      children: [
                        Divider(height: 1, color: hairline),
                        const SizedBox(height: 22),
                        IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (var index = 0;
                                  index < _steps.length;
                                  index++) ...[
                                if (index > 0)
                                  VerticalDivider(
                                    width: 48,
                                    thickness: 1,
                                    color: hairline,
                                  ),
                                Expanded(
                                  child: _StepTile(data: _steps[index]),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StepTile extends StatelessWidget {
  const _StepTile({required this.data});

  final _StepData data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final gold = context.scenaColors.gold;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              '${data.number} / ${data.label}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: gold,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
              ),
            ),
            const Spacer(),
            Icon(data.icon, size: 18, color: gold),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          data.title,
          style: theme.textTheme.titleLarge?.copyWith(fontSize: 20),
        ),
        const SizedBox(height: 6),
        Text(
          data.message,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            height: 1.5,
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Chiusura e footer
// ---------------------------------------------------------------------------

class _ClosingCta extends StatelessWidget {
  const _ClosingCta();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final compact = context.isCompact;
    final gold = context.scenaColors.gold;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: Breakpoints.contentMaxWidth,
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            compact ? 20 : 40,
            compact ? 36 : 64,
            compact ? 20 : 40,
            compact ? 32 : 56,
          ),
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  scheme.surfaceContainerLow,
                  scheme.surfaceContainer,
                ],
              ),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: Stack(
                children: [
                  Positioned(
                    right: -80,
                    top: -110,
                    child: _Glow(
                      color: context.scenaColors.glow.withValues(alpha: 0.22),
                      size: 320,
                    ),
                  ),
                  if (!compact)
                    Positioned(
                      right: 24,
                      top: 0,
                      bottom: 0,
                      child: Center(
                        child: Icon(
                          Icons.movie_filter_rounded,
                          size: 210,
                          color: gold.withValues(alpha: 0.10),
                        ),
                      ),
                    ),
                  Padding(
                    padding: EdgeInsets.all(compact ? 24 : 44),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const _Eyebrow('IL PROSSIMO PASSO'),
                          const SizedBox(height: 14),
                          Text(
                            'La prossima serata è già in scena.',
                            style: theme.textTheme.headlineLarge?.copyWith(
                              height: 1.12,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Crea il tuo account: libreria, liste e preferenze '
                            'ti seguono su web e telefono.',
                            style: theme.textTheme.bodyLarge?.copyWith(
                              color: scheme.onSurfaceVariant,
                              height: 1.5,
                            ),
                          ),
                          const SizedBox(height: 24),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              FilledButton(
                                onPressed: () => context.push('/register'),
                                style: FilledButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 24,
                                    vertical: 18,
                                  ),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        'Crea il tuo account',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    SizedBox(width: 10),
                                    Icon(
                                      Icons.arrow_forward_rounded,
                                      size: 18,
                                    ),
                                  ],
                                ),
                              ),
                              TextButton(
                                onPressed: () => context.push('/login'),
                                child: const Text('Accedi'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.auto_awesome_rounded,
                                size: 14,
                                color: gold,
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  'Nessun catalogo infinito. Solo la tua '
                                  'libreria, tre proposte alla volta.',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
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

class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final compact = context.isCompact;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
      height: 1.5,
    );

    return Container(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: 0.55),
          ),
        ),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: Breakpoints.contentMaxWidth,
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 20 : 40,
              vertical: 26,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const ScenaLogo(size: 26),
                    const Spacer(),
                    Text(
                      '© ${DateTime.now().year} Scena',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Il pianificatore della tua serata cinematografica. Fatto '
                  'per chi ama il cinema, non i cataloghi infiniti.',
                  style: muted,
                ),
                const SizedBox(height: 6),
                Text(
                  'This product uses the TMDB API but is not endorsed or '
                  'certified by TMDB.',
                  style: muted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Elementi condivisi
// ---------------------------------------------------------------------------

class _Eyebrow extends StatelessWidget {
  const _Eyebrow(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final gold = context.scenaColors.gold;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 24, height: 2, color: gold),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: gold,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.6,
                ),
          ),
        ),
      ],
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.color, required this.size});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color, color.withValues(alpha: 0)],
          ),
        ),
      ),
    );
  }
}
