import 'package:material_ui/material_ui.dart';

import '../data/turn_list.dart';
import 'distance_words.dart';
import 'turn_icon.dart';

/// All turns of a trip, each with how far the road goes on after it.
class TurnList extends StatelessWidget {
  const TurnList({super.key, required this.turns, required this.onClose});

  final List<RouteTurn> turns;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      // The map, or what is below, stays in sight.
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 8, 4),
            child: Row(
              children: [
                const Expanded(
                  child: Text('Turns', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                ),
                IconButton(
                  tooltip: 'Close the turns',
                  onPressed: onClose,
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              padding: const EdgeInsets.only(bottom: 16),
              itemCount: turns.length,
              itemBuilder: (_, index) => _buildTurn(turns[index]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTurn(RouteTurn routeTurn) {
    final meters = routeTurn.metersAfter;
    return ListTile(
      leading: Icon(turnIcon(routeTurn.turn), size: 32),
      title: Text(
        routeTurn.turn.text,
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      ),
      subtitle: meters > 0 ? Text('Then ${turnDistanceText(meters)}') : null,
    );
  }
}
