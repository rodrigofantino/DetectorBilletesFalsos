import 'package:banknote_guide/ui/ai_review.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('wear notice requires an explicit affected check', () {
    expect(hasWearLimitedChecks([]), isFalse);
    expect(
      hasWearLimitedChecks([
        {'status': 'unverified'},
      ]),
      isFalse,
    );
    expect(
      hasWearLimitedChecks([
        {'wearLimitsCheck': false},
      ]),
      isFalse,
    );
    expect(
      hasWearLimitedChecks([
        {'wearLimitsCheck': true},
      ]),
      isTrue,
    );
  });

  test('visual assessment excludes unsupported checks and uses a majority', () {
    List<Map> features(List<String> statuses) => [
      for (final status in statuses) {'status': status},
    ];
    expect(visualAssessmentLevel([]), 0);
    expect(visualAssessmentLevel(features(['unverified'])), 0);
    expect(
      visualAssessmentLevel([
        {'observation': 'old report'},
      ]),
      0,
    );
    expect(visualAssessmentLevel(features(['consistent'])), 0);
    expect(visualAssessmentLevel(features(['consistent', 'partial'])), 2);
    expect(
      visualAssessmentLevel(
        features(['consistent', 'consistent', 'partial', 'unverified']),
      ),
      3,
    );
    expect(
      visualAssessmentLevel(
        features(['consistent', 'consistent', 'inconsistent']),
      ),
      2,
    );
    // Older reports cannot prove that differences are independent measures.
    expect(
      visualAssessmentLevel(
        features(['inconsistent', 'inconsistent', 'inconsistent']),
      ),
      2,
    );
  });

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
