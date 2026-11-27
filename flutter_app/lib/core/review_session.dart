import 'catalog.dart';

/// A review records user observations; it never infers authenticity.
class ReviewSession {
  ReviewSession(this.note, String locale, {DateTime? startedAt})
    : steps = note.reviewSteps(locale),
      startedAt = startedAt ?? DateTime.now();
  final Banknote note;
  final List<Map<String, dynamic>> steps;
  final DateTime startedAt;
  final Map<String, String> answers = {};
  int index = 0;
  bool recorded = false;
  bool get generic => !note.hasSpecificReview;
  Map<String, dynamic> get currentStep => steps[index];
  bool get complete =>
      steps.isNotEmpty &&
      steps.every((step) => answers.containsKey(step['step_id']));
  Map<String, int> get counts => {
    for (final value in const ['observed', 'mismatch', 'unable'])
      value: answers.values.where((answer) => answer == value).length,
  };
  bool answer(String value) {
    if (!const ['observed', 'mismatch', 'unable'].contains(value) ||
        steps.isEmpty) {
      return false;
    }
    answers[currentStep['step_id'].toString()] = value;
    if (index < steps.length - 1) index++;
    return true;
  }

  void previous() {
    if (index > 0) index--;
  }
}
