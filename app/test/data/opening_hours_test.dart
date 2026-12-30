import 'package:flutter_test/flutter_test.dart';
import 'package:kevinmaps/data/opening_hours.dart';

const _nineToFive = [(540, 1020)];

/// Weekdays 9 to 5, Friday night until 2, and closed on the weekend.
const _bar = OpeningHours([
  _nineToFive,
  _nineToFive,
  _nineToFive,
  _nineToFive,
  [(1020, 1560)],
  [],
  [],
]);

void main() {
  test('knows when it closes and when it opens', () {
    // December 30, 2026 is a Wednesday.
    final open = _bar.statusAt(DateTime(2026, 12, 30, 12));
    expect((open.isOpen, open.changesAt), (true, DateTime(2026, 12, 30, 17)));
    final early = _bar.statusAt(DateTime(2026, 12, 30, 8));
    expect((early.isOpen, early.changesAt), (false, DateTime(2026, 12, 30, 9)));
    final late = _bar.statusAt(DateTime(2026, 12, 30, 17));
    expect((late.isOpen, late.changesAt), (false, DateTime(2026, 12, 31, 9)));
  });

  test('a night belongs to the day before, and a weekend is skipped', () {
    final night = _bar.statusAt(DateTime(2027, 1, 2, 1));
    expect((night.isOpen, night.changesAt), (true, DateTime(2027, 1, 2, 2)));
    final weekend = _bar.statusAt(DateTime(2027, 1, 2, 2));
    expect((weekend.isOpen, weekend.changesAt), (false, DateTime(2027, 1, 4, 9)));
  });

  test('a place that opens once a week opens again next week', () {
    const market = OpeningHours([[], [], [], [], [], _nineToFive, []]);
    final status = market.statusAt(DateTime(2027, 1, 2, 18));
    expect((status.isOpen, status.changesAt), (false, DateTime(2027, 1, 9, 9)));
  });

  test('day after day without a break is always open', () {
    final always = OpeningHours(List.filled(7, const [(0, 1440)]));
    expect(always.statusAt(DateTime(2026, 12, 30, 12)).changesAt, isNull);
  });

  test('one short break a week is not always open', () {
    const allDay = [(0, 1440)];
    const store = OpeningHours([
      allDay,
      allDay,
      allDay,
      allDay,
      allDay,
      allDay,
      [(0, 1320)],
    ]);
    // January 4, 2027 is a Monday.
    final status = store.statusAt(DateTime(2027, 1, 4, 0, 30));
    expect((status.isOpen, status.changesAt), (true, DateTime(2027, 1, 10, 22)));
  });

  test('reads the week as the server sends it', () {
    final json = [
      for (var day = 0; day < 7; day++)
        [
          [540, 1020],
        ],
    ];
    expect(OpeningHours.fromJson(json)!.week.last, _nineToFive);
    expect(OpeningHours.fromJson(null), isNull);
  });
}
