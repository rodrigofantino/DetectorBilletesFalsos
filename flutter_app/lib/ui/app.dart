import 'package:flutter/material.dart';

import 'dart:async';

import 'package:flutter_localizations/flutter_localizations.dart';

import '../core/app_model.dart';
import '../services/guest_session.dart';
import '../services/platform_services.dart';
import '../services/ai_account.dart';
import 'ai_review.dart';
import 'onboarding.dart';
import 'screens.dart';

const appDisplayName = 'Fake Banknote Detector';

abstract final class FeatureIcons {
  static const guidedReviewAsset = 'assets/ui/security_mark.svg';
  static const aiAnalysis = Icons.auto_awesome_rounded;
  static const catalog = Icons.library_books_rounded;
}

class BanknoteApp extends StatelessWidget {
  const BanknoteApp({
    super.key,
    required this.model,
    required this.services,
    this.restoreAccountSession = AiAccount.hasSession,
  });

  final AppModel model;
  final PlatformServices services;
  final Future<bool> Function() restoreAccountSession;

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
        home: GuestSession.enabled
            ? const _GuestWelcome()
            : _AccountWelcome(restoreAccountSession: restoreAccountSession),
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

class _GuestWelcomeState extends State<_GuestWelcome> {
  static const _seenKey = 'guest_onboarding_seen';
  bool _completed = false;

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

class _AccountWelcome extends StatefulWidget {
  const _AccountWelcome({required this.restoreAccountSession});

  final Future<bool> Function() restoreAccountSession;

  @override
  State<_AccountWelcome> createState() => _AccountWelcomeState();
}

class _AccountWelcomeState extends State<_AccountWelcome> {
  static const _sessionRestoreTimeout = Duration(seconds: 8);
  bool? _showHome;

  @override
  void initState() {
    super.initState();
    unawaited(_restoreSession());
  }

  Future<void> _restoreSession() async {
    bool signedIn;
    try {
      signedIn = await widget.restoreAccountSession().timeout(
        _sessionRestoreTimeout,
      );
    } catch (_) {
      signedIn = false;
    }
    if (mounted) setState(() => _showHome = signedIn);
  }

  void _finish() {
    if (!mounted) return;
    setState(() => _showHome = true);
  }

  Future<void> _openSignIn() async {
    final finished = await openScreen<bool>(
      context,
      Builder(
        builder: (routeContext) => AiReviewScreen(
          onboardingDone: () {
            if (ModalRoute.of(routeContext)?.isCurrent == true) {
              Navigator.of(routeContext).pop(true);
            }
          },
        ),
      ),
    );
    if (finished == true) _finish();
  }

  @override
  Widget build(BuildContext context) {
    if (_showHome == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_showHome == true) return const HomeScreen();
    return OnboardingScreen(
      onDone: _finish,
      onSignIn: AiAccount.endpoint.isEmpty ? null : _openSignIn,
    );
  }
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
