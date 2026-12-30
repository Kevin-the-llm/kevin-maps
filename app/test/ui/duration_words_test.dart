import 'package:flutter_test/flutter_test.dart';
import 'package:kevinmaps/ui/duration_words.dart';

void main() {
  test('says minutes, and hours only when there are some', () {
    expect(durationText(const Duration(seconds: 61)), '2 min');
    expect(durationText(const Duration(minutes: 60)), '1 h');
    expect(durationText(const Duration(minutes: 165)), '2 h 45');
  });
}
