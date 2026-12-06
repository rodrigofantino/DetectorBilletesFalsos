import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../core/app_model.dart';
import '../services/platform_services.dart';
import 'onboarding.dart';
import 'screens.dart';

const appDisplayName = 'Fake Banknote Detector';

abstract final class FeatureIcons {
  static const guidedReviewAsset = 'assets/ui/security_mark.svg';
  static const aiAnalysis = Icons.auto_awesome_rounded;
  static const catalog = Icons.library_books_rounded;
}

class BanknoteApp extends StatelessWidget {
  const BanknoteApp({super.key, required this.model, required this.services});

  final AppModel model;
  final PlatformServices services;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: model,
    builder: (context, _) => AppScope(
      model: model,
      services: services,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        title: appDisplayName,
        locale: _materialLocale(model.locale),
        supportedLocales: [
          for (final locale in model.catalog.supportedLocales)
            _materialLocale(locale),
        ],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: appTheme(),
        builder: (context, child) => Directionality(
          textDirection: {'ar', 'fa', 'he', 'ur', 'ps'}.contains(model.locale)
              ? TextDirection.rtl
              : TextDirection.ltr,
          child: child!,
        ),
        home: const _GuestWelcome(),
      ),
    ),
  );

  Locale _materialLocale(String code) {
    if (code == 'zh_hant') {
      return const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant');
    }
    if (code == 'no') return const Locale('nb');
    final locale = Locale(code);
    return GlobalMaterialLocalizations.delegate.isSupported(locale)
        ? locale
        : const Locale('en');
  }
}

class _GuestWelcome extends StatefulWidget {
  const _GuestWelcome();

  @override
  State<_GuestWelcome> createState() => _GuestWelcomeState();
}

class _GuestWelcomeState extends State<_GuestWelcome>
    with WidgetsBindingObserver {
  static const _seenKey = 'guest_onboarding_seen';
  bool _completed = false;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      _recordDay();
    }
    if (ModalRoute.isCurrentOf(context) == true) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _recordDay();
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _recordDay();
  }

  Future<void> _recordDay() async {
    final scope = AppScope.of(context);
    await scope.model.recordUsageDay();
    if (!mounted ||
        !(_completed || scope.model.prefs.getBool(_seenKey) == true))
      return;
    if (ModalRoute.isCurrentOf(context) != true) return;
    await maybeRequestRating(context);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prefs = AppScope.of(context).model.prefs;
    if (_completed || prefs.getBool(_seenKey) == true) {
      return const HomeScreen();
    }
    return OnboardingScreen(
      onDone: () {
        unawaited(prefs.setBool(_seenKey, true));
        setState(() => _completed = true);
      },
    );
  }
}

Future<void> maybeRequestRating(BuildContext context) async {
  final scope = AppScope.of(context);
  if (!scope.services.supportsAds || !scope.model.canShowCompletionFeedback)
    return;
  await scope.model.markCompletionFeedbackShown();
  if (!context.mounted) return;
  final open = await showDialog<bool>(
    context: context,
    builder: (_) => AlertDialog(
      title: Text(scope.model.t('completion_feedback_title')),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(scope.model.t('completion_feedback_not_now')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(scope.model.t('rate_this_app')),
        ),
      ],
    ),
  );
  if (open == true) await scope.services.requestReview();
}

ThemeData appTheme() {
  const ink = Color(0xfff2f5ec);
  const paper = Color(0xff062821);
  return ThemeData(
    useMaterial3: true,
    fontFamily: 'Manrope',
    brightness: Brightness.dark,
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xffc6f36c),
      brightness: Brightness.dark,
      surface: paper,
      primary: const Color(0xffc6f36c),
      onPrimary: const Color(0xff102b22),
    ),
    scaffoldBackgroundColor: paper,
    appBarTheme: const AppBarTheme(
      backgroundColor: paper,
      foregroundColor: ink,
      centerTitle: false,
      scrolledUnderElevation: 0,
    ),
    textTheme: const TextTheme(
      headlineLarge: TextStyle(
        fontSize: 38,
        height: 1.1,
        fontWeight: FontWeight.w500,
        letterSpacing: -1.5,
        color: ink,
      ),
      headlineMedium: TextStyle(
        fontSize: 28,
        height: 1.15,
        fontWeight: FontWeight.w500,
        letterSpacing: -.7,
        color: ink,
      ),
      titleLarge: TextStyle(
        fontSize: 21,
        fontWeight: FontWeight.w600,
        color: ink,
      ),
      bodyLarge: TextStyle(fontSize: 16, height: 1.5, color: ink),
      bodyMedium: TextStyle(
        fontSize: 14,
        height: 1.5,
        color: Color(0xffa6c5bc),
      ),
    ),
    cardTheme: CardThemeData(
      color: const Color(0xff0a3028),
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: Color(0xff28564a)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
        minimumSize: const Size(48, 56),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        minimumSize: const Size(48, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0xff123a30),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
    ),
    dividerTheme: const DividerThemeData(color: Color(0xff28564a)),
  );
}

class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.model,
    required this.services,
    required super.child,
  });
  final AppModel model;
  final PlatformServices services;
  static AppScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!;
  @override
  bool updateShouldNotify(AppScope oldWidget) => true;
}

Future<T?> openScreen<T>(BuildContext context, Widget screen) {
  return Navigator.of(context)
      .push<T>(MaterialPageRoute(builder: (_) => screen));
}

String formatText(String text, List<Object> values) {
  for (final value in values) {
    text = text.replaceFirst(RegExp(r'%[sd]'), value.toString());
  }
  return text;
}
