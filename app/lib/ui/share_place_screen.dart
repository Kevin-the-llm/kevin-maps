import 'package:material_ui/material_ui.dart';

import '../data/location_access.dart';
import '../data/place_sharing.dart';
import '../data/sharing_api.dart';
import 'people_choice.dart';
import 'sharing_words.dart';

const _textStyle = TextStyle(fontSize: 17);

/// How long the person shares where they are.
enum SharingTime {
  hour('1 hour'),
  today('Today'),
  always('Until I stop');

  const SharingTime(this.words);

  final String words;

  /// Returns when it ends, or null for never.
  DateTime? endAfter(DateTime now) => switch (this) {
    hour => now.add(const Duration(hours: 1)),
    // Not 24 hours later: a day in March or November is shorter or longer.
    today => DateTime(now.year, now.month, now.day + 1),
    always => null,
  };
}

/// Chooses who sees where this person is, and how long. Closes with true once
/// it is shared.
class SharePlaceScreen extends StatefulWidget {
  const SharePlaceScreen({
    super.key,
    required this.sharing,
    required this.sharingApi,
    required this.locationAccess,
  });

  final PlaceSharing sharing;
  final SharingApi sharingApi;
  final LocationAccess locationAccess;

  @override
  State<SharePlaceScreen> createState() => _SharePlaceScreenState();
}

class _SharePlaceScreenState extends State<SharePlaceScreen> {
  List<Person> _chosen = const [];
  SharingTime _time = SharingTime.today;
  String? _problem;
  bool _isSending = false;

  Future<void> _share() async {
    setState(() {
      _isSending = true;
      _problem = null;
    });
    final problem = await _shareIfAllowed();
    if (!mounted) return;
    if (problem == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _isSending = false;
      _problem = problem;
    });
  }

  /// Returns why it can't, or null.
  Future<String?> _shareIfAllowed() async {
    if (!await widget.locationAccess.ask()) {
      return "Kevin Maps may not see where you are. Allow it in your phone's settings.";
    }
    final until = _time.endAfter(DateTime.now());
    return widget.sharing.share(SharingChoice(people: _chosen, until: until));
  }

  @override
  Widget build(BuildContext context) {
    final problem = _problem;
    return Scaffold(
      appBar: AppBar(title: const Text('Share where you are')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            PeopleChoice(
              findPeople: widget.sharingApi.findPeople,
              chosenBefore: widget.sharing.choice?.people ?? const [],
              onChanged: (chosen) => setState(() => _chosen = chosen),
            ),
            const SizedBox(height: 16),
            _buildTimes(),
            const SizedBox(height: 16),
            const Text(
              'To save battery, your phone tells where you are only about every 15 minutes, and '
              'less often while it lies still.',
              style: _textStyle,
            ),
            const SizedBox(height: 16),
            _buildShareButton(),
            if (problem != null) ...[const SizedBox(height: 16), Text(problem, style: _textStyle)],
          ],
        ),
      ),
    );
  }

  Widget _buildTimes() {
    return SegmentedButton<SharingTime>(
      showSelectedIcon: false,
      style: SegmentedButton.styleFrom(minimumSize: const Size(0, 56)),
      segments: [
        for (final time in SharingTime.values)
          ButtonSegment(
            value: time,
            label: Text(time.words, style: const TextStyle(fontSize: 17)),
          ),
      ],
      selected: {_time},
      onSelectionChanged: (times) => setState(() => _time = times.single),
    );
  }

  Widget _buildShareButton() {
    return FilledButton(
      onPressed: _chosen.isEmpty || _isSending ? null : _share,
      style: FilledButton.styleFrom(minimumSize: const Size(96, 60)),
      child: Text(
        _chosen.isEmpty ? 'Choose who sees it' : 'Share with ${namesText(_chosen)}',
        style: const TextStyle(fontSize: 19),
      ),
    );
  }
}
