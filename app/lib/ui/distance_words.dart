const _kmPerMile = 1.609344;

/// Says a distance in miles, like "0.8 mi" or "12 mi".
String milesText(double distanceKm) {
  final miles = distanceKm / _kmPerMile;
  if (miles < 0.1) return 'Under 0.1 mi';
  final decimals = miles < 10 ? 1 : 0;
  return '${miles.toStringAsFixed(decimals)} mi';
}
