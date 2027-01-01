import 'package:material_ui/material_ui.dart';

import '../data/trip_guide.dart';
import 'distance_words.dart';
import 'turn_icon.dart';

/// The big sign at the top of a trip: how far, which way and onto what.
class TurnBanner extends StatelessWidget {
  const TurnBanner({super.key, required this.update, required this.onTap});

  final TripUpdate update;

  /// Shows all turns. Null while something else is open.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final turn = update.turn;
    final turnAfter = update.turnAfter;
    return Material(
      color: colors.primary,
      elevation: 3,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: IconTheme(
            data: IconThemeData(color: colors.onPrimary),
            child: DefaultTextStyle.merge(
              style: TextStyle(color: colors.onPrimary, fontWeight: FontWeight.w800),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  if (turn == null)
                    const Text('Starting the trip', style: TextStyle(fontSize: 24))
                  else
                    _buildTurn(turn),
                  if (update.lanes.isNotEmpty) _buildLanes(update.lanes, colors.onPrimary),
                  if (turnAfter != null) _buildTurnAfter(turnAfter),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTurn(Turn turn) {
    return Row(
      spacing: 16,
      children: [
        Icon(turnIcon(turn), size: 52),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(turnDistanceText(update.metersToTurn), style: const TextStyle(fontSize: 30)),
              Text(
                turn.text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 22),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// The lanes to take are bright, and the others pale.
  Widget _buildLanes(List<Lane> lanes, Color color) {
    return Wrap(
      spacing: 10,
      children: [
        for (final lane in lanes)
          Icon(
            directionIcon(lane.direction ?? ''),
            size: 32,
            color: lane.leadsToTurn ? color : color.withValues(alpha: 0.35),
            semanticLabel: lane.leadsToTurn ? 'Lane to take' : 'Other lane',
          ),
      ],
    );
  }

  Widget _buildTurnAfter(Turn turnAfter) {
    return Row(
      spacing: 6,
      children: [
        const Text('Then'),
        Icon(turnIcon(turnAfter), size: 20),
        Expanded(child: Text(turnAfter.text, maxLines: 1, overflow: TextOverflow.ellipsis)),
      ],
    );
  }
}
