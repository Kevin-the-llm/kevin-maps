import 'package:flutter_test/flutter_test.dart';
import 'package:kevinmaps/data/models.dart';
import 'package:kevinmaps/data/road_news.dart';
import 'package:kevinmaps/ui/road_news_words.dart';

RoadEvent _event(RoadEventKind kind, String road) {
  return RoadEvent(
    kind: kind,
    road: road,
    summary: '',
    point: const GeoPoint(41.6, -93.6),
    kmAhead: 1,
  );
}

void main() {
  test('says the worst first, and each road once', () {
    final text = roadEventsText([
      _event(RoadEventKind.roadwork, 'I-80'),
      _event(RoadEventKind.closed, 'US 63'),
      _event(RoadEventKind.roadwork, 'I-80'),
      _event(RoadEventKind.roadwork, 'IA 14'),
      _event(RoadEventKind.roadwork, 'US 30'),
    ]);
    expect(text, 'Closed: US 63. Roadwork on I-80, IA 14 and US 30');
    expect(roadEventsText(const []), isNull);
  });

  test('says what is not known', () {
    expect(routesNoteText(const RoadNews()), 'Without traffic and closures.');
    final news = RoadNews(isKnown: true, avoided: [_event(RoadEventKind.closed, 'Union Rd')]);
    expect(routesNoteText(news), startsWith('Goes around closed roads: Union Rd.'));
    expect(routesNoteText(news), contains('Iowa DOT'));
  });
}
