import 'models.dart';

/// The link that opens the phone's dialer, or null without a number.
Uri? phoneLink(FoundPlace place) {
  if (place.phone.isEmpty) return null;
  return Uri(scheme: 'tel', path: place.phone);
}

/// The place's website, or null without one. The addresses come from public
/// data, so only a web address counts, and never one that opens another app.
Uri? websiteLink(FoundPlace place) {
  final link = Uri.tryParse(place.website);
  if (link == null || link.host.isEmpty) return null;
  final isWebAddress = link.isScheme('https') || link.isScheme('http');
  return isWebAddress ? link : null;
}

/// What sharing the place sends. The link is to OpenStreetMap, because the
/// other person can't open this home's own server.
String shareText(FoundPlace place) {
  final latitude = place.point.latitude.toStringAsFixed(5);
  final longitude = place.point.longitude.toStringAsFixed(5);
  final lines = [
    place.name,
    place.whereText,
    'https://www.openstreetmap.org/?mlat=$latitude&mlon=$longitude#map=17/$latitude/$longitude',
  ];
  return lines.where((line) => line.isNotEmpty).join('\n');
}
