import 'package:kevinmaps/data/location_access.dart';
import 'package:kevinmaps/data/models.dart';
import 'package:kevinmaps/ui/map_view.dart';
import 'package:material_ui/material_ui.dart';

/// Stands in for the map, which needs a phone or a browser to draw in.
class FakeMap extends StatelessWidget {
  const FakeMap({
    super.key,
    required this.serverAddress,
    required this.place,
    required this.move,
    required this.showsMyLocation,
    required this.onCenterChanged,
    required this.onMyLocation,
  });

  final String? serverAddress;
  final FoundPlace? place;
  final MapMove? move;
  final bool showsMyLocation;
  final ValueChanged<GeoPoint> onCenterChanged;
  final ValueChanged<GeoPoint> onMyLocation;

  @override
  Widget build(BuildContext context) => Text('Map of ${place?.name}');
}

/// Gives the answer that a test sets, and remembers whether it was asked.
class FakeLocationAccess implements LocationAccess {
  FakeLocationAccess({this.wasAllowed = false, this.allowsWhenAsked = false});

  final bool wasAllowed;
  final bool allowsWhenAsked;
  bool wasAsked = false;

  @override
  Future<bool> isAllowed() async => wasAllowed;

  @override
  Future<bool> ask() async {
    wasAsked = true;
    return wasAllowed || allowsWhenAsked;
  }
}
