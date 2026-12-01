import 'package:banknote_guide/ui/ai_review.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('generic review title includes readable issuer and issue fields', () {
    final title = genericReviewTitle(
      {
        'issuer': 'Example Reserve Bank',
        'country': 'Exampleland',
        'currency': 'XYZ',
        'denomination': '100',
        'series': '2024 issue',
        'issueYear': '2024',
      },
      countryLabel: (value) => 'Country: $value',
      currencyLabel: (value) => 'Currency: $value',
    );

    expect(
      title,
      'Example Reserve Bank · Country: Exampleland · 100 Currency: XYZ · '
      '2024 issue · 2024',
    );
  });

  test('generic review title preserves an explicit unknown currency', () {
    final title = genericReviewTitle(
      {'currency': 'Currency not identified'},
      countryLabel: (value) => value,
      currencyLabel: (value) => value,
    );

    expect(title, 'Currency not identified');
  });

  test(
    'generic review title is absent when no readable fields are supplied',
    () {
      expect(
        genericReviewTitle(
          {'issuer': null, 'country': '', 'currency': null},
          countryLabel: (value) => value,
          currencyLabel: (value) => value,
        ),
        isNull,
      );
    },
  );
}
