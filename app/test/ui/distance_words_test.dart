import 'package:flutter_test/flutter_test.dart';
import 'package:kevinmaps/ui/distance_words.dart';

void main() {
  test('says miles, with a decimal only for short ways', () {
    expect(milesText(0.05), 'Under 0.1 mi');
    expect(milesText(1.3), '0.8 mi');
    expect(milesText(40), '25 mi');
  });
}
