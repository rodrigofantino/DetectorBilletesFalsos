import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/catalog.dart';
import '../services/platform_services.dart';
import '../services/app_banner.dart';
import 'app.dart';
import 'ai_review.dart';
import 'security_lines.dart';

class PageFrame extends StatefulWidget {
  const PageFrame({
    super.key,
    required this.title,
    required this.screen,
    required this.children,
    this.placement = 'currency_info',
    this.actions,
    this.bottom,
  });
  final String title, screen, placement;
  final List<Widget> children;
  final List<Widget>? actions;
  final Widget? bottom;
  @override
  State<PageFrame> createState() => _PageFrameState();
}

class _PageFrameState extends State<PageFrame> {
  PlatformServices? _services;
  bool _screenTracked = false;
  bool _trackScheduled = false;
  bool _routeCurrent = true;
  bool _tickerEnabled = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final services = AppScope.of(context).services;
    if (_services != services) {
      _services?.removeListener(_servicesChanged);
      _services = services..addListener(_servicesChanged);
    }
    _routeCurrent = ModalRoute.isCurrentOf(context) ?? true;
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    _scheduleScreenView();
  }

  void _servicesChanged() => _scheduleScreenView();

  void _scheduleScreenView() {
    if (!mounted || _screenTracked || _trackScheduled) return;
    _trackScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _trackScheduled = false;
      final services = _services;
      if (!mounted ||
          _screenTracked ||
          !_routeCurrent ||
          !_tickerEnabled ||
          services == null ||
          !services.analyticsAvailable ||
          services.analyticsConsent != true) {
        return;
      }
      _screenTracked = true;
      unawaited(services.track('screen_view', {'screen_name': widget.screen}));
    });
  }

  @override
  void dispose() {
    _services?.removeListener(_servicesChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.title, style: const TextStyle(fontSize: 18)),
      actions: widget.actions,
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            children: [
              Expanded(
                child: Stack(
                  children: [
                    const Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(painter: SecurityLinesPainter()),
                      ),
                    ),
                    ListView(
                      padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
                      children: widget.children,
                    ),
                  ],
                ),
              ),
              ?widget.bottom,
              AppBanner(
                services: AppScope.of(context).services,
                placement: widget.placement,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool consentRequested = false;
  int lastMessageSequence = 0;
  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final m = scope.model;
    final s = scope.services;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        if (s.analyticsAvailable &&
            s.analyticsConsent == null &&
            !consentRequested) {
          consentRequested = true;
          WidgetsBinding.instance.addPostFrameCallback((_) => _consent());
        }
        if (s.messageKey != null && s.messageSequence != lastMessageSequence) {
          lastMessageSequence = s.messageSequence;
          final message = s.messageKey!;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(m.t(message))));
            }
          });
        }
        return PageFrame(
          title: appDisplayName,
          screen: 'main_menu',
          placement: 'main_menu',
          actions: [
            IconButton(
              tooltip: m.t('menu_more'),
              onPressed: () => openScreen(context, const SettingsScreen()),
              icon: const Icon(Icons.tune_rounded),
            ),
          ],
          children: [
            Text(
              m.t('menu_subtitle'),
              style: Theme.of(context).textTheme.headlineLarge
                  ?.copyWith(fontSize: 34, height: 1.15),
            ),
            const SizedBox(height: 24),
            Card(
              color: const Color(0xff0a352c),
              child: InkWell(
                borderRadius: BorderRadius.circular(22),
                onTap: () => openScreen(context, const SetupScreen()),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Row(
                    children: [
                      SvgPicture.asset(
                        FeatureIcons.guidedReviewAsset,
                        width: 76,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              m.t('menu_guided_review'),
                              style: const TextStyle(
                                color: Color(0xfff5f3eb),
                                fontSize: 22,
                                height: 1.2,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              m.t('guided_review_subtitle'),
                              style: const TextStyle(
                                color: Color(0xffa6c5bc),
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Icon(
                        Icons.arrow_forward_rounded,
                        color: Color(0xffc6f36c),
                        size: 22,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Card(
              color: const Color(0xff123e33),
              child: ListTile(
                contentPadding: const EdgeInsets.all(24),
                leading: const Icon(
                  FeatureIcons.aiAnalysis,
                  color: Color(0xffc6f36c),
                  size: 36,
                ),
                title: Text(
                  m.t('ai_copy_102'),
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                subtitle: Text(m.t('ai_copy_103')),
                trailing: const Icon(Icons.arrow_forward_rounded),
                onTap: () => openScreen(context, const AiReviewScreen()),
              ),
            ),
            const SizedBox(height: 16),
            Card(
              color: const Color(0xff123e33),
              child: ListTile(
                minTileHeight: 144,
                contentPadding: const EdgeInsets.all(24),
                leading: const Icon(FeatureIcons.catalog, size: 36),
                title: Text(
                  m.t('menu_currency'),
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                subtitle: Text(m.t('country_hint')),
                trailing: const Icon(Icons.arrow_forward_rounded),
                onTap: () => openScreen(context, const CatalogScreen()),
              ),
            ),
            const SizedBox(height: 16),
            SectionLabel(m.t('menu_quick_tools')),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: ToolCard(
                      title: m.t('menu_uv'),
                      icon: Icons.flare_rounded,
                      color: const Color(0xff10382e),
                      onTap: () => openScreen(
                        context,
                        const LightScreen(watermark: false),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ToolCard(
                      title: m.t('menu_watermark'),
                      icon: Icons.water_drop_outlined,
                      color: const Color(0xff10382e),
                      onTap: () => openScreen(
                        context,
                        const LightScreen(watermark: true),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _consent() async {
    if (!mounted) return;
    final scope = AppScope.of(context);
    final m = scope.model;
    final enabled = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(m.t('analytics_consent_title')),
        content: Text(m.t('analytics_consent_body')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(m.t('analytics_decline')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(m.t('analytics_allow')),
          ),
        ],
      ),
    );
    await scope.services.setAnalyticsConsent(enabled ?? false);
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 16),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );
}

class ToolCard extends StatelessWidget {
  const ToolCard({
    super.key,
    required this.title,
    required this.icon,
    required this.color,
    required this.onTap,
  });
  final String title;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Card(
    color: color,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 30),
            const SizedBox(height: 24),
            Text(title, style: Theme.of(context).textTheme.titleMedium),
          ],
        ),
      ),
    ),
  );
}

class ActionTile extends StatelessWidget {
  const ActionTile({
    super.key,
    required this.title,
    required this.icon,
    required this.onTap,
    this.subtitle,
  });
  final String title;
  final String? subtitle;
  final IconData icon;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      leading: Icon(icon),
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: const Icon(Icons.arrow_forward_rounded, size: 19),
      onTap: onTap,
    ),
  );
}

class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key, this.selectForReview = false});
  final bool selectForReview;
  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context).model;
    final countries =
        m.catalog.countries
            .where(
              (c) => '${m.countryLabel(c)} $c'.toLowerCase().contains(
                query.toLowerCase(),
              ),
            )
            .toList()
          ..sort((a, b) => m.countryLabel(a).compareTo(m.countryLabel(b)));
    return PageFrame(
      title: m.t('select_country_title'),
      screen: 'country_select',
      placement: widget.selectForReview ? 'manual_selection' : 'currency_info',
      children: [
        Text(m.t('country_hint'), style: Theme.of(context).textTheme.bodyLarge),
        const SizedBox(height: 20),
        TextField(
          onChanged: (v) => setState(() => query = v),
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            labelText: m.t('choose_country'),
          ),
        ),
        const SizedBox(height: 20),
        for (final country in countries)
          ActionTile(
            title: m.countryLabel(country),
            icon: Icons.public_outlined,
            onTap: () => openScreen(
              context,
              CountryScreen(
                country: country,
                selectForReview: widget.selectForReview,
              ),
            ),
          ),
      ],
    );
  }
}

class CountryScreen extends StatelessWidget {
  const CountryScreen({
    super.key,
    required this.country,
    this.selectForReview = false,
  });
  final String country;
  final bool selectForReview;
  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context).model;
    final notes = _denominationNotes(m.catalog, country);
    return PageFrame(
      title: m.countryLabel(country),
      screen: 'currency_info',
      placement: selectForReview ? 'manual_selection' : 'currency_info',
      children: [
        for (final note in notes)
          NoteCard(
            note: note,
            onTap: () => openScreen(
              context,
              selectForReview
                  ? NoteConfirmationScreen(note: note)
                  : NoteScreen(note: note, showAllSeries: true),
            ),
          ),
      ],
    );
  }
}

List<Banknote> _denominationNotes(Catalog catalog, String country) => {
  for (final note in catalog.notes)
    if (note.country == country) catalog.seriesFor(note).first,
}.toList();

class NoteCard extends StatelessWidget {
  const NoteCard({super.key, required this.note, required this.onTap});
  final Banknote note;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context).model;
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              NoteImage(note: note, height: 110),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${note.denomination} ${m.currencyLabel(note.currency)}',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  const Icon(Icons.arrow_forward_rounded, size: 20),
                ],
              ),
              Text(m.countryLabel(note.country)),
              if (note.series.isNotEmpty)
                Text(note.series, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}

class NoteImage extends StatelessWidget {
  const NoteImage({
    super.key,
    required this.note,
    this.path,
    this.height = 170,
  });
  final Banknote note;
  final String? path;
  final double height;
  @override
  Widget build(BuildContext context) {
    final asset = (path ?? note.image).replaceFirst('res://', '');
    return SizedBox(
      height: height,
      width: double.infinity,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // BoxFit.scaleDown preserves the official asset's native size.
          if (asset.toLowerCase().endsWith('.svg'))
            SvgNoteArtwork(asset: asset)
          else
            Image(
              image: ExactAssetImage(
                asset,
                scale: MediaQuery.devicePixelRatioOf(context),
              ),
              fit: BoxFit.scaleDown,
              errorBuilder: (_, error, stack) =>
                  const Icon(Icons.broken_image_outlined, size: 40),
            ),
          if (note.country == 'Maldives' || note.currency == 'mvr')
            const IgnorePointer(child: TransformRotateSpecimen()),
        ],
      ),
    );
  }
}

class SvgNoteArtwork extends StatefulWidget {
  const SvgNoteArtwork({super.key, required this.asset});
  final String asset;
  @override
  State<SvgNoteArtwork> createState() => _SvgNoteArtworkState();
}

class _SvgNoteArtworkState extends State<SvgNoteArtwork> {
  late Future<({Size size, String source})> dimensions = readDimensions();
  Future<({Size size, String source})> readDimensions() async {
    final source = await rootBundle.loadString(widget.asset);
    final values = RegExp(r'''viewBox=["']([^"']+)["']''')
        .firstMatch(source)
        ?.group(1)
        ?.split(RegExp(r'[\s,]+'));
    if (values == null || values.length != 4) {
      throw const FormatException('Banknote SVG has no valid viewBox');
    }
    // The official Iceland SVG uses the nonstandard img/png MIME in two
    // embedded images. Normalize only in memory for the Flutter SVG decoder;
    // the official source asset and its hash remain unchanged.
    final normalized = source.replaceAll('data:img/png;', 'data:image/png;');
    return (
      size: Size(double.parse(values[2]), double.parse(values[3])),
      source: normalized,
    );
  }

  @override
  void didUpdateWidget(SvgNoteArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.asset != widget.asset) dimensions = readDimensions();
  }

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<({Size size, String source})>(
        future: dimensions,
        builder: (context, snapshot) {
          final data = snapshot.data;
          if (data == null) return const SizedBox.shrink();
          final ratio = MediaQuery.devicePixelRatioOf(context);
          return SvgPicture.string(
            data.source,
            width: data.size.width / ratio,
            height: data.size.height / ratio,
            fit: BoxFit.scaleDown,
          );
        },
      );
}

class TransformRotateSpecimen extends StatelessWidget {
  const TransformRotateSpecimen({super.key});
  @override
  Widget build(BuildContext context) => Transform.rotate(
    angle: -.5,
    child: const Text(
      'SPECIMEN',
      style: TextStyle(
        fontSize: 32,
        fontWeight: FontWeight.bold,
        color: Color(0xbbd51b25),
      ),
    ),
  );
}

class NoteScreen extends StatelessWidget {
  const NoteScreen({super.key, required this.note, this.showAllSeries = false});

  final Banknote note;
  final bool showAllSeries;

  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context).model;
    final title = '${note.denomination} ${m.currencyLabel(note.currency)}';
    final notes = showAllSeries ? m.catalog.seriesFor(note) : [note];
    final grouped = notes.length > 1;
    return PageFrame(
      title: title,
      screen: 'bill_viewer',
      actions: grouped ? null : [FavoriteButton(note: note)],
      children: [
        Text(
          m.countryLabel(note.country),
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        if (grouped)
          for (final variant in notes) ...[
            const SizedBox(height: 16),
            Card(
              key: ValueKey('note-series-${variant.id}'),
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              variant.series.isEmpty ? title : variant.series,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                        ),
                        FavoriteButton(note: variant),
                      ],
                    ),
                    if (variant.issueYear case final year?) Text('$year'),
                    ..._noteDetails(context, variant, grouped: true),
                  ],
                ),
              ),
            ),
          ]
        else ...[
          if (note.series.isNotEmpty) Text(note.series),
          if (note.issueYear case final year?) Text('$year'),
          ..._noteDetails(context, note, grouped: false),
        ],
        const SizedBox(height: 20),
        NoteNavigation(note: note, showAllSeries: showAllSeries),
      ],
    );
  }
}

List<Widget> _noteDetails(
  BuildContext context,
  Banknote note, {
  required bool grouped,
}) {
  final m = AppScope.of(context).model;
  final rawFeatures = note.localized('security_features', m.locale);
  final features = rawFeatures is List
      ? rawFeatures.map((feature) => feature.toString())
      : const <String>[];
  void openArtwork() => openScreen(context, NoteArtworkScreen(note: note));
  final artwork = InkWell(
    onTap: openArtwork,
    child: NoteImage(note: note),
  );
  return [
    const SizedBox(height: 20),
    if (grouped)
      artwork
    else
      Card(
        child: Padding(padding: const EdgeInsets.all(16), child: artwork),
      ),
    OutlinedButton.icon(
      onPressed: openArtwork,
      icon: const Icon(Icons.fullscreen),
      label: Text(m.t('open_note_viewer')),
    ),
    const SizedBox(height: 16),
    Text(
      note.localized('summary_text', m.locale).toString(),
      style: Theme.of(context).textTheme.bodyLarge,
    ),
    const SizedBox(height: 20),
    FilledButton.icon(
      onPressed: () => openScreen(context, NoteConfirmationScreen(note: note)),
      icon: const Icon(Icons.fact_check_outlined),
      label: Text(m.t('start_review')),
    ),
    const SizedBox(height: 16),
    SectionLabel(m.t('security_features')),
    for (final feature in features)
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.check_rounded, size: 19),
            const SizedBox(width: 12),
            Expanded(child: Text(feature)),
          ],
        ),
      ),
    Text(
      formatText(m.t('watermark_prefix'), [
        note.localized('watermark_text', m.locale).toString(),
      ]),
    ),
    const SizedBox(height: 24),
    SourceButton(note: note),
    Text(note.source, style: Theme.of(context).textTheme.bodySmall),
  ];
}

class _SeriesSelector extends StatelessWidget {
  const _SeriesSelector({required this.note, required this.onSelected});

  final Banknote note;
  final ValueChanged<Banknote> onSelected;

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context).model;
    final variants = model.catalog.seriesFor(note);
    if (variants.length < 2) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final variant in variants)
          Card(
            child: ListTile(
              selected: variant.id == note.id,
              onTap: () => onSelected(variant),
              leading: SizedBox(
                width: 60,
                child: NoteImage(note: variant, height: 40),
              ),
              title: Text(
                variant.series.isNotEmpty
                    ? variant.series
                    : '${variant.denomination} ${model.currencyLabel(variant.currency)}',
              ),
              trailing: variant.id == note.id
                  ? const Icon(Icons.check_circle_outline)
                  : null,
            ),
          ),
      ],
    );
  }
}

class NoteNavigation extends StatelessWidget {
  const NoteNavigation({
    super.key,
    required this.note,
    this.showAllSeries = false,
  });
  final Banknote note;
  final bool showAllSeries;
  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context).model;
    final notes = _denominationNotes(m.catalog, note.country);
    if (notes.length < 2) return const SizedBox.shrink();
    final representative = m.catalog.seriesFor(note).first;
    final index = notes.indexWhere((n) => n.id == representative.id);
    void move(int offset) => Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => NoteScreen(
          note: notes[(index + offset) % notes.length],
          showAllSeries: showAllSeries,
        ),
      ),
    );
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: () => move(-1),
            child: Text(m.t('previous')),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: OutlinedButton(
            onPressed: () => move(1),
            child: Text(m.t('next')),
          ),
        ),
      ],
    );
  }
}

class NoteArtworkScreen extends StatelessWidget {
  const NoteArtworkScreen({super.key, required this.note});
  final Banknote note;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        '${note.denomination} ${AppScope.of(context).model.currencyLabel(note.currency)}',
      ),
    ),
    body: SafeArea(
      child: Center(
        child: NoteImage(
          note: note,
          height: MediaQuery.sizeOf(context).height - 120,
        ),
      ),
    ),
  );
}

class FavoriteButton extends StatelessWidget {
  const FavoriteButton({super.key, required this.note});
  final Banknote note;
  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final m = scope.model;
    final favorite = m.favorites.contains(note.id);
    return IconButton(
      tooltip: m.t(favorite ? 'remove_favorite' : 'add_favorite'),
      icon: Icon(favorite ? Icons.bookmark : Icons.bookmark_border_rounded),
      onPressed: () async {
        final enabled = await m.toggleFavorite(note.id);
        scope.services.track('favorite_toggled', {'enabled': enabled});
      },
    );
  }
}

class SourceButton extends StatelessWidget {
  const SourceButton({super.key, required this.note});
  final Banknote note;
  @override
  Widget build(BuildContext context) {
    final uri = Uri.tryParse(note.sourceUrl);
    if (uri == null ||
        !{'https', 'http'}.contains(uri.scheme) ||
        uri.host.isEmpty) {
      return const SizedBox.shrink();
    }
    return OutlinedButton.icon(
      onPressed: () async {
        final messenger = ScaffoldMessenger.of(context);
        try {
          if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
            messenger.showSnackBar(SnackBar(content: Text(note.sourceUrl)));
          }
        } catch (_) {
          messenger.showSnackBar(SnackBar(content: Text(note.sourceUrl)));
        }
      },
      icon: const Icon(Icons.open_in_new, size: 18),
      label: Text(AppScope.of(context).model.t('open_official_source')),
    );
  }
}

class SetupScreen extends StatelessWidget {
  const SetupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context).model;
    return PageFrame(
      title: m.t('review_setup_title'),
      screen: 'review_setup',
      placement: 'guided_review',
      children: [
        Text(m.t('country_hint'), style: Theme.of(context).textTheme.bodyLarge),
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: () {
            AppScope.of(context).services
                .track('review_started', {'path': 'manual'});
            openScreen(context, const CatalogScreen(selectForReview: true));
          },
          icon: const Icon(FeatureIcons.catalog),
          label: Text(m.t('review_manual_option')),
        ),
      ],
    );
  }
}

class NoteConfirmationScreen extends StatefulWidget {
  const NoteConfirmationScreen({super.key, required this.note});
  final Banknote note;

  @override
  State<NoteConfirmationScreen> createState() => _NoteConfirmationScreenState();
}

class _NoteConfirmationScreenState extends State<NoteConfirmationScreen> {
  Banknote? _selectedNote;

  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context).model;
    final note = _selectedNote ?? widget.note;
    return PageFrame(
      title: m.t('choose_banknote'),
      screen: 'review_setup',
      placement: 'guided_review',
      children: [
        Text(
          '${note.denomination} ${m.currencyLabel(note.currency)}',
          style: Theme.of(context).textTheme.headlineLarge,
        ),
        Text(m.countryLabel(note.country)),
        if (note.series.isNotEmpty) Text(note.series),
        const SizedBox(height: 24),
        NoteImage(note: note),
        _SeriesSelector(
          note: note,
          onSelected: (variant) => setState(() => _selectedNote = variant),
        ),
        const SizedBox(height: 24),
        if (!note.hasSpecificReview)
          Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Text(m.t('generic_guide_notice')),
          ),
        FilledButton.icon(
          onPressed: () => openScreen(context, ReviewScreen(note: note)),
          icon: const Icon(Icons.arrow_forward),
          label: Text(m.t('start_review')),
        ),
        const SizedBox(height: 16),
        SourceButton(note: note),
      ],
    );
  }
}

class ReviewScreen extends StatefulWidget {
  const ReviewScreen({super.key, required this.note});
  final Banknote note;
  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  final startedAt = DateTime.now();
  final Map<String, String> answers = {};
  int index = 0;
  bool finishing = false;
  Future<void> answer(String answer, List<Map<String, dynamic>> steps) async {
    if (finishing) return;
    final scope = AppScope.of(context);
    final step = steps[index];
    answers[step['step_id'].toString()] = answer;
    scope.services.track('guide_step_answered', {
      'method': step['method'] ?? 'visual',
    });
    if (index < steps.length - 1) {
      setState(() => index++);
      return;
    }
    if (answers.length != steps.length) return;
    setState(() => finishing = true);
    final interstitial = await scope.model.recordReview(
      widget.note.id,
      startedAt,
      !widget.note.hasSpecificReview,
    );
    scope.services.track('guide_completed', {
      'guide_kind': widget.note.hasSpecificReview ? 'specific' : 'generic',
    });
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => ResultScreen(
          note: widget.note,
          answers: Map.of(answers),
          interstitial: interstitial,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context).model;
    final steps = widget.note.reviewSteps(m.locale);
    final step = steps[index];
    return PageFrame(
      title: m.t('review_title'),
      screen: 'guided_review',
      placement: 'guided_review',
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${widget.note.denomination} ${m.currencyLabel(widget.note.currency)}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Text(formatText(m.t('step_progress'), [index + 1, steps.length])),
          ],
        ),
        const SizedBox(height: 16),
        LinearProgressIndicator(
          value: (index + 1) / steps.length,
          minHeight: 5,
          borderRadius: BorderRadius.circular(8),
        ),
        const SizedBox(height: 28),
        Text(
          step['title'].toString(),
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 12),
        Text(
          step['instruction'].toString(),
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        const SizedBox(height: 20),
        NoteImage(note: widget.note, path: step['reference_path']?.toString()),
        Text(
          m.t('review_reference_caption'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 20),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Text(
              step['expected'].toString(),
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (final value in ['observed', 'mismatch', 'unable'])
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: value == 'observed'
                ? FilledButton.icon(
                    onPressed: finishing ? null : () => answer(value, steps),
                    icon: const Icon(Icons.check),
                    label: Text(m.t(value)),
                  )
                : OutlinedButton.icon(
                    onPressed: finishing ? null : () => answer(value, steps),
                    icon: Icon(
                      value == 'mismatch' ? Icons.close : Icons.help_outline,
                    ),
                    label: Text(m.t(value)),
                  ),
          ),
        if (index > 0)
          TextButton(
            onPressed: finishing ? null : () => setState(() => index--),
            child: Text(m.t('previous')),
          ),
        SourceButton(note: widget.note),
      ],
    );
  }
}

class ResultScreen extends StatefulWidget {
  const ResultScreen({
    super.key,
    required this.note,
    required this.answers,
    required this.interstitial,
  });
  final Banknote note;
  final Map<String, String> answers;
  final bool interstitial;
  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  bool prompted = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!prompted) {
      prompted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => afterCompletion());
    }
  }

  Future<void> afterCompletion() async {
    if (!mounted) return;
    final scope = AppScope.of(context);
    if (widget.interstitial) {
      await scope.services.showReviewInterstitial();
      return;
    }
    if (!scope.model.canShowCompletionFeedback) return;
    await scope.model.markCompletionFeedbackShown();
    if (!mounted) return;
    final open = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(scope.model.t('completion_feedback_title')),
        content: Text(scope.model.t('completion_feedback_body')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(scope.model.t('completion_feedback_not_now')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(scope.model.t('completion_feedback_open_play')),
          ),
        ],
      ),
    );
    if (open == true) await scope.services.openStore();
  }

  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context).model;
    return PageFrame(
      title: m.t('review_result_title'),
      screen: 'review_result',
      placement: 'review_result',
      actions: [FavoriteButton(note: widget.note)],
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 20),
          child: Icon(Icons.fact_check_outlined, size: 64),
        ),
        Text(
          m.t('review_result_title'),
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 8),
        Text(
          '${m.countryLabel(widget.note.country)} · ${widget.note.denomination} ${m.currencyLabel(widget.note.currency)}',
        ),
        const SizedBox(height: 24),
        for (final value in ['observed', 'mismatch', 'unable'])
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                formatText(m.t('result_$value'), [
                  widget.answers.values.where((v) => v == value).length,
                ]),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
        const SizedBox(height: 16),
        Text(
          m.t('review_disclaimer'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        Text(m.t('review_result_advice')),
        const SizedBox(height: 24),
        SourceButton(note: widget.note),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: () {
            Navigator.popUntil(context, (r) => r.isFirst);
            openScreen(context, const SetupScreen());
          },
          child: Text(m.t('review_another')),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: () => Navigator.popUntil(context, (r) => r.isFirst),
          child: Text(m.t('return_home')),
        ),
      ],
    );
  }
}

class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context).model;
    return PageFrame(
      title: m.t('library_title'),
      screen: 'review_library',
      placement: 'guided_review',
      children: [
        SectionLabel(m.t('library_favorites')),
        if (m.favorites.isEmpty) Text(m.t('library_empty')),
        for (final id in m.favorites)
          if (m.catalog.byId(id) case final Banknote note)
            NoteCard(
              note: note,
              onTap: () => openScreen(context, NoteScreen(note: note)),
            ),
        const SizedBox(height: 20),
        SectionLabel(m.t('library_recent')),
        if (m.recents.isEmpty) Text(m.t('library_empty')),
        for (final id in m.recents)
          if (m.catalog.byId(id) case final Banknote note)
            NoteCard(
              note: note,
              onTap: () => openScreen(context, NoteScreen(note: note)),
            ),
        if (m.recents.isNotEmpty)
          TextButton.icon(
            onPressed: () => _clear(context),
            icon: const Icon(Icons.history),
            label: Text(m.t('clear_history')),
          ),
      ],
    );
  }

  Future<void> _clear(BuildContext context) async {
    final m = AppScope.of(context).model;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(m.t('clear_history')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(m.t('back')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(m.t('clear_history')),
          ),
        ],
      ),
    );
    if (confirmed == true) await m.clearHistory();
  }
}

class LightScreen extends StatefulWidget {
  const LightScreen({super.key, required this.watermark});
  final bool watermark;
  @override
  State<LightScreen> createState() => _LightScreenState();
}

class _LightScreenState extends State<LightScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController controller;
  bool paused = false;
  bool enabled = false;
  PlatformServices? lightServices;
  bool screenTracked = false;
  bool trackScheduled = false;
  bool routeCurrent = true;
  bool tickerEnabled = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 7143),
    )..repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final services = AppScope.of(context).services;
    if (lightServices != services) {
      lightServices?.removeListener(_servicesChanged);
      lightServices = services..addListener(_servicesChanged);
    }
    routeCurrent = ModalRoute.isCurrentOf(context) ?? true;
    tickerEnabled = TickerMode.valuesOf(context).enabled;
    if (!enabled) {
      enabled = true;
      unawaited(lightServices!.setLightMode(true));
      unawaited(AppScope.of(context).model.recordSuccessfulUse());
    }
    _scheduleScreenView();
  }

  void _servicesChanged() => _scheduleScreenView();

  void _scheduleScreenView() {
    if (!mounted || screenTracked || trackScheduled) return;
    trackScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      trackScheduled = false;
      final services = lightServices;
      if (!mounted ||
          screenTracked ||
          !routeCurrent ||
          !tickerEnabled ||
          services == null ||
          !services.analyticsAvailable ||
          services.analyticsConsent != true) {
        return;
      }
      screenTracked = true;
      unawaited(
        services.track('screen_view', {
          'screen_name': widget.watermark ? 'watermark_viewer' : 'uv_detector',
        }),
      );
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    lightServices?.setLightMode(state == AppLifecycleState.resumed);
    if (state == AppLifecycleState.resumed && !paused) {
      controller.repeat();
    } else {
      controller.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    lightServices?.removeListener(_servicesChanged);
    unawaited(lightServices?.setLightMode(false) ?? Future<void>.value());
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final m = scope.model;
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) unawaited(scope.services.setLightMode(false));
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            m.t(widget.watermark ? 'watermark_title' : 'uv_title'),
            style: const TextStyle(fontSize: 18),
          ),
        ),
        body: SafeArea(
          child: Column(
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * .36,
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    m.t(widget.watermark ? 'watermark_message' : 'uv_message'),
                  ),
                ),
              ),
              Expanded(
                child: AnimatedBuilder(
                  animation: controller,
                  builder: (_, _) {
                    final color = widget.watermark
                        ? HSVColor.fromAHSV(
                            1,
                            controller.value * 360,
                            .72,
                            .95,
                          ).toColor()
                        : HSVColor.fromAHSV(
                            1,
                            230 + 18 * math.sin(controller.value * math.pi * 2),
                            .85,
                            .4,
                          ).toColor();
                    return ColoredBox(
                      color: color,
                      child: const SizedBox.expand(),
                    );
                  },
                ),
              ),
              if (widget.watermark)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: OutlinedButton.icon(
                    onPressed: () => setState(() {
                      paused = !paused;
                      paused ? controller.stop() : controller.repeat();
                    }),
                    icon: Icon(paused ? Icons.play_arrow : Icons.pause),
                    label: Text(m.t(paused ? 'resume' : 'pause')),
                  ),
                ),
              AppBanner(services: scope.services, placement: 'tool'),
            ],
          ),
        ),
      ),
    );
  }
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final m = scope.model;
    return ListenableBuilder(
      listenable: scope.services,
      builder: (context, _) {
        final plan = scope.services.activeSubscriptionPlan;
        final validUntil = scope.services.activeSubscriptionValidUntil;
        return PageFrame(
          title: m.t('menu_more'),
          screen: 'about',
          placement: 'main_menu',
          children: [
            SectionLabel(m.t('language_label')),
            OutlinedButton.icon(
              onPressed: () => _language(context),
              icon: const Icon(Icons.translate),
              label: Text(m.locale),
            ),
            const SizedBox(height: 24),
            ActionTile(
              title: m.t('ai_copy_049'),
              subtitle: m.t('ai_copy_105'),
              icon: FeatureIcons.aiAnalysis,
              onTap: () =>
                  openScreen(context, const AiReviewScreen.subscriptions()),
            ),
            if (scope.services.hasPurchaseStore &&
                plan != null &&
                validUntil != null)
              Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  leading: const Icon(Icons.verified_outlined),
                  title: Text(
                    m.t(plan == 'month' ? 'ai_copy_019' : 'ai_copy_020'),
                  ),
                  subtitle: Text(
                    '${MaterialLocalizations.of(context).formatMediumDate(validUntil.toLocal())} · '
                    '${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(validUntil.toLocal()))}',
                  ),
                ),
              ),
            if (scope.services.hasPurchaseStore)
              ActionTile(
                title: m.t('ai_copy_107'),
                icon: Icons.restore,
                onTap: scope.services.restoringPurchases
                    ? null
                    : () => _restorePurchases(context),
              ),
            ActionTile(
              title: m.t('rate_this_app'),
              icon: Icons.star_outline_rounded,
              onTap: scope.services.requestReview,
            ),
            ActionTile(
              title: m.t('menu_library'),
              icon: Icons.bookmarks_outlined,
              onTap: () => openScreen(context, const LibraryScreen()),
            ),
            if (scope.services.analyticsAvailable)
              SwitchListTile(
                value: scope.services.analyticsConsent ?? false,
                onChanged: scope.services.setAnalyticsConsent,
                title: Text(
                  m.t(
                    scope.services.analyticsConsent == true
                        ? 'analytics_disable'
                        : 'analytics_enable',
                  ),
                ),
              ),
            if (scope.services.isIOS) ...[
              ActionTile(
                title: m.locale == 'es'
                    ? 'Política de privacidad'
                    : 'Privacy Policy',
                icon: Icons.privacy_tip_outlined,
                onTap: () => launchUrl(
                  Uri.parse('https://app-simple.com.ar/privacy/'),
                  mode: LaunchMode.externalApplication,
                ),
              ),
              ActionTile(
                title: m.locale == 'es' ? 'Términos de uso' : 'Terms of Use',
                icon: Icons.description_outlined,
                onTap: () => launchUrl(
                  Uri.parse(
                    'https://www.apple.com/legal/internet-services/itunes/dev/stdeula/',
                  ),
                  mode: LaunchMode.externalApplication,
                ),
              ),
            ],
            const SizedBox(height: 24),
            SectionLabel(m.t('about_title')),
            Text(m.t('about_body')),
            const SizedBox(height: 12),
            Text(formatText(m.t('about_version_label'), ['2.128'])),
          ],
        );
      },
    );
  }

  Future<void> _restorePurchases(BuildContext context) async {
    final scope = AppScope.of(context);
    if (scope.services.restoringPurchases) return;
    final status = await scope.services.restorePurchases();
    if (!context.mounted) return;
    final model = scope.model;
    final message = switch (status) {
      PurchaseRestoreResult.restored => model.t('ai_copy_108'),
      PurchaseRestoreResult.none => model.t('ai_copy_109'),
      PurchaseRestoreResult.noAppStoreProducts => model.t('ai_copy_110'),
      PurchaseRestoreResult.unavailable => model.t('ai_copy_111'),
    };
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _language(BuildContext context) async {
    final m = AppScope.of(context).model;
    // The locale list is exported verbatim from the original AppState.
    final locales = m.catalog.supportedLocales;
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .75,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  m.t('language_label'),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              Expanded(
                child: ListView(
                  children: [
                    ListTile(
                      title: Text(m.t('follow_phone_language')),
                      onTap: () => Navigator.pop(context, ''),
                    ),
                    for (final locale in locales)
                      ListTile(
                        title: Text(m.catalog.localeDisplayName(locale)),
                        trailing: locale == m.locale
                            ? const Icon(Icons.check)
                            : null,
                        onTap: () => Navigator.pop(context, locale),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (selected != null) await m.setLocale(selected);
  }
}
