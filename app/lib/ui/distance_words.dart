const _kmPerMile = 1.609344;

const _feetPerMeter = 3.28084;

/// Says how far the next turn is, like "250 ft" or "0.3 mi".
String turnDistanceText(double meters) {
  final feet = meters * _feetPerMeter;
  if (feet >= 1000) return milesText(meters / 1000);
  // A more exact number would change too often to read while driving.
  return '${(feet / 50).round() * 50} ft';
}

/// Says a distance in miles, like "0.8 mi" or "12 mi".
String milesText(double distanceKm) {
  final miles = distanceKm / _kmPerMile;
  if (miles < 0.1) return 'Under 0.1 mi';
  final decimals = miles < 10 ? 1 : 0;
  return '${miles.toStringAsFixed(decimals)} mi';
}
