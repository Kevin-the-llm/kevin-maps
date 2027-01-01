import 'package:material_ui/material_ui.dart';

import '../data/trip_time.dart';

/// How far ahead a trip can be.
const _farthestDay = Duration(days: 365);

/// What the person chose. Without a [tripTime] they leave now.
class TripTimeChoice {
  const TripTimeChoice(this.tripTime);

  final TripTime? tripTime;
}

/// Asks when the person wants to leave or to arrive. Closes with a
/// [TripTimeChoice], or with null when nothing changes.
class TripTimeDialog extends StatefulWidget {
  const TripTimeDialog({super.key, required this.tripTime});

  /// What they chose before, or null.
  final TripTime? tripTime;

  @override
  State<TripTimeDialog> createState() => _TripTimeDialogState();
}

class _TripTimeDialogState extends State<TripTimeDialog> {
  late DateTime _time = widget.tripTime?.time ?? DateTime.now();
  late bool _isArrival = widget.tripTime?.isArrival ?? true;

  Future<void> _chooseDay() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final day = await showDatePicker(
      context: context,
      // A choice from yesterday is no longer one of the days.
      initialDate: _time.isBefore(today) ? today : _time,
      firstDate: today,
      lastDate: today.add(_farthestDay),
    );
    if (day == null || !mounted) return;
    setState(() => _time = DateTime(day.year, day.month, day.day, _time.hour, _time.minute));
  }

  Future<void> _chooseClock() async {
    final clock = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_time),
    );
    if (clock == null || !mounted) return;
    setState(() {
      _time = DateTime(_time.year, _time.month, _time.day, clock.hour, clock.minute);
    });
  }

  void _close(TripTime? tripTime) => Navigator.of(context).pop(TripTimeChoice(tripTime));

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('When do you go?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: false, label: Text('Leave at')),
              ButtonSegment(value: true, label: Text('Arrive by')),
            ],
            selected: {_isArrival},
            onSelectionChanged: (choices) => setState(() => _isArrival = choices.single),
          ),
          ListTile(
            leading: const Icon(Icons.calendar_today),
            title: Text(MaterialLocalizations.of(context).formatMediumDate(_time)),
            onTap: _chooseDay,
          ),
          ListTile(
            leading: const Icon(Icons.schedule),
            title: Text(TimeOfDay.fromDateTime(_time).format(context)),
            onTap: _chooseClock,
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => _close(null), child: const Text('Leave now')),
        FilledButton(
          onPressed: () => _close(TripTime(time: _time, isArrival: _isArrival)),
          child: const Text('Done'),
        ),
      ],
    );
  }
}
