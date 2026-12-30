import '../data/road_news.dart';

const _kindWords = {
  RoadEventKind.closed: 'Closed:',
  RoadEventKind.notAdvised: 'Travel not advised on',
  RoadEventKind.crash: 'Crash on',
  RoadEventKind.winter: 'Snow, ice or frost on',
  RoadEventKind.lane: 'Lane closed on',
  RoadEventKind.slow: 'Slow traffic on',
  RoadEventKind.roadwork: 'Roadwork on',
};

/// Joins names like "US 63, IA 14 and I-80". Says each only once.
String joinedNames(Iterable<String> names) {
  final each = names.toSet().toList();
  if (each.length < 2) return each.join();
  return '${each.sublist(0, each.length - 1).join(', ')} and ${each.last}';
}

/// Says what happens on a route, the worst first, or null when nothing does.
String? roadEventsText(List<RoadEvent> events) {
  final sentences = <String>[];
  for (final MapEntry(key: kind, value: words) in _kindWords.entries) {
    final roads = [
      for (final event in events)
        if (event.kind == kind) event.road,
    ];
    if (roads.isNotEmpty) sentences.add('$words ${joinedNames(roads)}');
  }
  if (sentences.isEmpty) return null;
  return sentences.join('. ');
}

/// Says what the times under the routes leave out, and where the news are from.
String routesNoteText(RoadNews news) {
  // Short, so that the Start button below stays in sight.
  if (!news.isKnown) return 'Without traffic and closures.';
  final traffic = news.knowsTraffic ? 'Traffic only on Iowa’s freeways.' : 'Without traffic.';
  final source = '$traffic Closures from the Iowa DOT.';
  if (news.avoided.isEmpty) return source;
  final roads = joinedNames([for (final closure in news.avoided) closure.road]);
  return 'Goes around closed roads: $roads. $source';
}
