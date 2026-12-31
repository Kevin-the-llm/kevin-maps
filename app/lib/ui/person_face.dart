import 'package:material_ui/material_ui.dart';

/// The letter that stands for a person, here and on the map.
String firstLetter(String name) {
  final trimmed = name.trim();
  return trimmed.isEmpty ? '?' : trimmed.characters.first.toUpperCase();
}

/// A dark circle with the first letter of a person's name.
class PersonFace extends StatelessWidget {
  const PersonFace({super.key, required this.name, this.size = 44});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: CircleAvatar(
        radius: size / 2,
        backgroundColor: colors.onSurface,
        foregroundColor: colors.surface,
        child: Text(
          firstLetter(name),
          style: TextStyle(fontSize: size * 0.45, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }
}
