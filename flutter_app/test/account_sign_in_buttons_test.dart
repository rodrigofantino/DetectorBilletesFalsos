import 'package:banknote_guide/ui/account_sign_in_buttons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(() async {
    final font = FontLoader('Google Sans')
      ..addFont(rootBundle.load('assets/fonts/GoogleSans-Medium.ttf'));
    await font.load();
  });

  testWidgets('Branded sign-in buttons route taps and can be disabled', (
    tester,
  ) async {
    final actions = <String>[];

    Future<void> show({required bool enabled, required bool showApple}) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AccountSignInButtons(
              spanish: true,
              showApple: showApple,
              onApple: enabled ? () => actions.add('apple') : null,
              onGoogle: enabled ? () => actions.add('google') : null,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    final apple = find.bySemanticsLabel('Continuar con Apple');
    final google = find.text('Continuar con Google');
    await show(enabled: true, showApple: true);
    expect(apple, findsOneWidget);
    expect(google, findsOneWidget);
    expect(
      tester.getSize(find.byType(TextButton)),
      tester.getSize(find.byType(FilledButton)),
    );
    await tester.tap(apple);
    await tester.tap(google);
    expect(actions, ['apple', 'google']);

    await show(enabled: false, showApple: true);
    expect(
      tester.widget<TextButton>(find.byType(TextButton)).onPressed,
      isNull,
    );
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );

    await show(enabled: true, showApple: false);
    expect(apple, findsNothing);
    expect(google, findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
