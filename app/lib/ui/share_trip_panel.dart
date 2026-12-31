import 'package:material_ui/material_ui.dart';

import '../data/sharing_api.dart';
import '../data/trip_sharing.dart';
import 'people_choice.dart';
import 'sharing_words.dart';

const _textStyle = TextStyle(fontSize: 17);

/// Chooses who sees the trip.
class ShareTripPanel extends StatefulWidget {
  const ShareTripPanel({
    super.key,
    required this.sharing,
    required this.destination,
    required this.onClose,
  });

  final TripSharing sharing;
  final String destination;
  final VoidCallback onClose;

  @override
  State<ShareTripPanel> createState() => _ShareTripPanelState();
}

class _ShareTripPanelState extends State<ShareTripPanel> {
  List<Person> _chosen = const [];
  String? _problem;
  bool _isSending = false;

  Future<void> _send(Future<String?> Function() send) async {
    setState(() {
      _isSending = true;
      _problem = null;
    });
    final problem = await send();
    if (!mounted) return;
    if (problem == null) {
      widget.onClose();
      return;
    }
    setState(() {
      _isSending = false;
      _problem = problem;
    });
  }

  @override
  Widget build(BuildContext context) {
    final problem = _problem;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          _buildTitle(),
          PeopleChoice(
            findPeople: widget.sharing.findPeople,
            chosenBefore: widget.sharing.people,
            onChanged: (chosen) => setState(() => _chosen = chosen),
          ),
          Text(
            'They see where you are, that you are going to ${widget.destination}, and when you '
            'arrive. It stops by itself when the trip ends.',
            style: _textStyle,
          ),
          ..._buildButtons(),
          if (problem != null) Text(problem, style: _textStyle),
        ],
      ),
    );
  }

  Widget _buildTitle() {
    return Row(
      children: [
        const Expanded(
          child: Text(
            'Share this trip',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
        ),
        IconButton(
          tooltip: 'Close',
          iconSize: 30,
          onPressed: widget.onClose,
          icon: const Icon(Icons.close),
        ),
      ],
    );
  }

  List<Widget> _buildButtons() {
    final chosen = _chosen;
    const size = Size(96, 60);
    return [
      FilledButton(
        onPressed: chosen.isEmpty || _isSending
            ? null
            : () => _send(() => widget.sharing.shareWith(chosen)),
        style: FilledButton.styleFrom(minimumSize: size),
        child: Text(
          chosen.isEmpty ? 'Choose who sees it' : 'Share with ${namesText(chosen)}',
          style: const TextStyle(fontSize: 19),
        ),
      ),
      // Also without a connection, when the people can't be loaded.
      if (widget.sharing.people.isNotEmpty)
        OutlinedButton(
          onPressed: _isSending ? null : () => _send(widget.sharing.stop),
          style: OutlinedButton.styleFrom(minimumSize: size),
          child: const Text('Stop sharing', style: TextStyle(fontSize: 19)),
        ),
    ];
  }
}
