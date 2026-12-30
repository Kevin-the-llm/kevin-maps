// The look of Kevin Maps: the cream, ink and Nunito of the Kevin apps with a plum
// accent, so it is obvious which app you are in.
import 'package:material_ui/material_ui.dart';

/// The plum of the accent and of the app's icon.
const plum = Color(0xFF6E3A7E);

/// The colors of one brightness.
class MapsPalette {
  const MapsPalette({
    required this.page,
    required this.card,
    required this.ink,
    required this.quietInk,
    required this.edge,
    required this.accent,
    required this.onAccent,
  });

  static const light = MapsPalette(
    page: Color(0xFFFFF6EC),
    card: Color(0xFFFFFFFF),
    ink: Color(0xFF3B2219),
    quietInk: Color(0xFF7A5A4C),
    edge: Color(0xFFEAD9C6),
    accent: plum,
    onAccent: Color(0xFFFFFFFF),
  );

  static const dark = MapsPalette(
    page: Color(0xFF1D1613),
    card: Color(0xFF2A211C),
    ink: Color(0xFFF6E9DC),
    quietInk: Color(0xFFCDB5A6),
    edge: Color(0xFF4A3A2F),
    accent: Color(0xFFDBAEE8),
    onAccent: Color(0xFF3A1746),
  );

  final Color page;
  final Color card;
  final Color ink;
  final Color quietInk;
  final Color edge;
  final Color accent;
  final Color onAccent;
}

/// The theme for light or dark. Screens read its colors from the color scheme.
ThemeData mapsTheme(Brightness brightness) {
  final palette = brightness == Brightness.dark ? MapsPalette.dark : MapsPalette.light;
  return ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: plum,
      brightness: brightness,
      primary: palette.accent,
      onPrimary: palette.onAccent,
      surface: palette.page,
      surfaceContainerLowest: palette.card,
      onSurface: palette.ink,
      onSurfaceVariant: palette.quietInk,
      outlineVariant: palette.edge,
    ),
    fontFamily: 'Nunito',
    scaffoldBackgroundColor: palette.page,
    dividerTheme: DividerThemeData(color: palette.edge, space: 1, thickness: 1),
  );
}
