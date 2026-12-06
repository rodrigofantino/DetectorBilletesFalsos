import 'package:banknote_guide/core/app_model.dart';
import 'package:banknote_guide/core/catalog.dart';
import 'package:banknote_guide/services/platform_services.dart';
import 'package:banknote_guide/ui/app.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Catalog catalog;
  setUpAll(() async {
    catalog = Catalog();
    await catalog.load();
  });
  for (final accept in [false, true]) {
    testWidgets(
      'rating invitation ${accept ? 'accepts and falls back' : 'dismisses once'}',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        const review = MethodChannel('dev.britannio.in_app_review');
        const launcher = MethodChannel('plugins.flutter.io/url_launcher');
        final calls = <String>[];
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(review, (call) async {
          calls.add(call.method);
          return false;
        });
        messenger.setMockMethodCallHandler(launcher, (call) async {
          calls.add(call.method);
          return true;
        });
        addTearDown(() {
          messenger.setMockMethodCallHandler(review, null);
          messenger.setMockMethodCallHandler(launcher, null);
        });
        SharedPreferences.setMockInitialValues({
          'ai_completed_report_ids': ['a', 'b', 'c'],
        });
        final prefs = await SharedPreferences.getInstance();
        final model = AppModel(catalog, prefs, systemLocale: 'en');
        final services = PlatformServices(prefs);
        addTearDown(services.dispose);
        late BuildContext pageContext;
        await tester.pumpWidget(
          AppScope(
            model: model,
            services: services,
            child: MaterialApp(
              home: Builder(
                builder: (context) {
                  pageContext = context;
                  return const Scaffold();
                },
              ),
            ),
          ),
        );
        final prompt = maybeRequestRating(pageContext);
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
        await tester.tap(find.text(accept ? 'Rate this app' : 'Not now'));
        await tester.pumpAndSettle();
        await prompt;
        expect(calls, accept ? ['isAvailable', 'launch'] : <String>[]);
        expect(model.canShowCompletionFeedback, false);
        final restored = AppModel(catalog, prefs, systemLocale: 'en');
        expect(restored.canShowCompletionFeedback, false);
      },
    );
  }
}
