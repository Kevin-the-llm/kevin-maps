import 'package:material_ui/material_ui.dart';

import '../data/road_news.dart';
import 'distance_words.dart';
import 'road_news_words.dart';

/// Tells the driver about the next closure, crash or roadwork.
class RoadEventSign extends StatelessWidget {
  const RoadEventSign({super.key, required this.event, required this.metersAhead});

  final RoadEvent event;
  final double metersAhead;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDangerous = event.kind.isDangerous;
    final textColor = isDangerous ? colors.onErrorContainer : colors.onSurface;
    return Material(
      color: isDangerous ? colors.errorContainer : colors.surfaceContainerLowest,
      elevation: 3,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          spacing: 12,
          children: [
            Icon(isDangerous ? Icons.block : Icons.warning_amber, color: textColor),
            Expanded(
              child: Text(
                '${roadEventsText([event])}, ${turnDistanceText(metersAhead)}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: textColor),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
