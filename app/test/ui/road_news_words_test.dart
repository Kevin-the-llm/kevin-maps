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

  test('warns about winter roads', () {
    final text = roadEventsText([
      _event(RoadEventKind.winter, 'I-35'),
      _event(RoadEventKind.notAdvised, 'US 20'),
    ]);
    expect(text, 'Travel not advised on US 20. Snow, ice or frost on I-35');
    expect(RoadEventKind.byServerName('not_advised'), RoadEventKind.notAdvised);
  });

  test('says what is not known', () {
    expect(routesNoteText(const RoadNews()), 'Without traffic and closures.');
    final news = RoadNews(isKnown: true, avoided: [_event(RoadEventKind.closed, 'Union Rd')]);
    expect(routesNoteText(news), startsWith('Goes around closed roads: Union Rd.'));
    expect(routesNoteText(news), contains('Iowa DOT'));
    expect(routesNoteText(news), contains('Without traffic'));
    const withTraffic = RoadNews(isKnown: true, knowsTraffic: true);
    expect(routesNoteText(withTraffic), startsWith('Traffic only on Iowa’s freeways.'));
  });
}
