import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'app.dart';
import 'onboarding_intro.dart';
import 'security_lines.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.onDone, this.onSignIn});

  final VoidCallback onDone;
  final VoidCallback? onSignIn;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _goTo(int page) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.jumpToPage(page);
      return;
    }
    _controller.animateToPage(
      page,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context).model;
    final theme = Theme.of(context);
    final spanish = model.locale == 'es';
    final intro = onboardingIntros[model.locale] ?? onboardingIntros['en']!;
    String label(String es, String en) => spanish ? es : en;

    final pages = [
      _OnboardingPage(
        title: intro.title,
        description: intro.description,
        icon: Icons.search_rounded,
        accent: const Color(0xffc6f36c),
      ),
      _OnboardingPage(
        title: spanish ? 'Revisión asistida' : model.t('menu_guided_review'),
        description: spanish
            ? 'Elegí el billete y comprobá sus medidas de seguridad con instrucciones y referencias paso a paso.'
            : model.t('guided_review_subtitle'),
        accent: const Color(0xffc6f36c),
      ),
      _OnboardingPage(
        title: label('Análisis automático con IA', 'Automatic AI analysis'),
        description: label(
          'Fotografiá el frente, el dorso y el billete a contraluz. La IA identifica el billete y genera un informe de las medidas visibles.',
          'Photograph the front, the back and the note held up to a light. AI identifies the note and reports on visible security features.',
        ),
        icon: FeatureIcons.aiAnalysis,
        accent: const Color(0xff7de9cc),
      ),
      _OnboardingPage(
        title: label('Catálogo y herramientas', 'Catalog and tools'),
        description: label(
          'Consultá imágenes y medidas de seguridad de billetes de distintos países. Usá la luz violeta como referencia visual y el visor de marca de agua como fondo luminoso.',
          'Browse banknote images and security features from different countries. Use the violet light as a visual aid and the watermark viewer as a backlight.',
        ),
        icon: FeatureIcons.catalog,
        accent: const Color(0xffd9c5ff),
        tools: [
          (Icons.flare_rounded, model.t('menu_uv')),
          (Icons.water_drop_outlined, model.t('menu_watermark')),
        ],
      ),
    ];
    final last = _page == pages.length - 1;
    final signIn = widget.onSignIn;
    final accent = pages[_page].accent;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          label: label(
                            'Progreso de la introducción',
                            'Intro progress',
                          ),
                          value: label(
                            '${_page + 1} de ${pages.length}',
                            '${_page + 1} of ${pages.length}',
                          ),
                          child: Row(
                            spacing: 5,
                            children: [
                              for (var i = 0; i < pages.length; i++)
                                Expanded(
                                  child: Container(
                                    height: 4,
                                    decoration: BoxDecoration(
                                      color: i <= _page
                                          ? accent
                                          : theme.colorScheme.outlineVariant,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      TextButton(
                        onPressed: widget.onDone,
                        child: Text(label('Saltar', 'Skip')),
                      ),
                    ],
                  ),
                  Expanded(
                    child: PageView(
                      controller: _controller,
                      allowImplicitScrolling: true,
                      onPageChanged: (page) => setState(() => _page = page),
                      children: pages,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    spacing: 12,
                    children: [
                      if (_page > 0)
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => _goTo(_page - 1),
                            child: Text(label('Atrás', 'Back')),
                          ),
                        ),
                      Expanded(
                        child: FilledButton(
                          onPressed: last
                              ? signIn ?? widget.onDone
                              : () => _goTo(_page + 1),
                          child: Text(
                            last
                                ? signIn == null
                                      ? label('Empezar', 'Get started')
                                      : label('Iniciar sesión', 'Sign in')
                                : label('Siguiente', 'Next'),
                          ),
                        ),
                      ),
                    ],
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

class _OnboardingPage extends StatelessWidget {
  const _OnboardingPage({
    required this.title,
    required this.description,
    required this.accent,
    this.icon,
    this.tools = const [],
  });

  final String title;
  final String description;
  final IconData? icon;
  final Color accent;
  final List<(IconData, String)> tools;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: Container(
                height: (constraints.maxHeight * .38).clamp(100.0, 236.0),
                width: double.infinity,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  border: Border.all(color: accent.withValues(alpha: .48)),
                  borderRadius: BorderRadius.circular(28),
                  gradient: RadialGradient(
                    radius: 1.1,
                    colors: [
                      Color.alphaBlend(
                        accent.withValues(alpha: .26),
                        theme.colorScheme.surface,
                      ),
                      theme.colorScheme.surface,
                    ],
                  ),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    const CustomPaint(painter: SecurityLinesPainter()),
                    Center(
                      child: icon == null
                          ? SvgPicture.asset(
                              FeatureIcons.guidedReviewAsset,
                              height: (constraints.maxHeight * .28).clamp(
                                76.0,
                                160.0,
                              ),
                            )
                          : icon == Icons.search_rounded
                          ? Container(
                              width: 96,
                              height: 96,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: accent.withValues(alpha: .10),
                                border: Border.all(
                                  color: accent.withValues(alpha: .45),
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Icon(icon, size: 60, color: accent),
                            )
                          : Icon(icon, size: 72, color: accent),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            Semantics(
              header: true,
              child: Text(title, style: theme.textTheme.headlineLarge),
            ),
            const SizedBox(height: 12),
            Text(description, style: theme.textTheme.bodyLarge),
            if (tools.isNotEmpty) ...[
              const SizedBox(height: 16),
              for (final (toolIcon, name) in tools)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    spacing: 10,
                    children: [
                      Icon(toolIcon, color: accent, size: 20),
                      Expanded(
                        child: Text(name, style: theme.textTheme.titleMedium),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
