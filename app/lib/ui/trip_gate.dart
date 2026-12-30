import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/ongoing_trip.dart';
import '../data/trips.dart';
import 'trip_screen.dart';

/// Opens the trip screen when a trip begins, and goes back to [child] when it
/// ends. It doesn't matter whether the phone or the car started the trip.
class TripGate extends StatefulWidget {
  const TripGate({super.key, required this.trips, required this.buildTrip, required this.child});

  final Trips trips;
  final Widget Function(OngoingTrip trip) buildTrip;

  /// The app's first screen.
  final Widget child;

  @override
  State<TripGate> createState() => _TripGateState();
}

class _TripGateState extends State<TripGate> {
  OngoingTrip? _shownTrip;

  @override
  void initState() {
    super.initState();
    widget.trips.addListener(_showTrip);
    // The car can have started one before the phone's app opened.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _showTrip();
    });
  }

  @override
  void dispose() {
    widget.trips.removeListener(_showTrip);
    // This goes away when the login ends, and a trip belongs to its login.
    widget.trips.end();
    super.dispose();
  }

  void _showTrip() {
    final trip = widget.trips.current;
    if (trip == _shownTrip) return;
    final navigator = Navigator.of(context);
    navigator.popUntil((route) => route.isFirst);
    _shownTrip = trip;
    if (trip == null) return;
    unawaited(
      navigator.push<void>(
        MaterialPageRoute(
          settings: const RouteSettings(name: TripScreen.routeName),
          builder: (_) => widget.buildTrip(trip),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
