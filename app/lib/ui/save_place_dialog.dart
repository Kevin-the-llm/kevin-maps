import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/places_api.dart';

/// The longest name that the server takes.
const _maxNameLength = 300;

/// Asks what a place is to the person. Closes with the label and the name, or
/// with null.
class SavePlaceDialog extends StatefulWidget {
  const SavePlaceDialog({super.key, required this.place});

  final FoundPlace place;

  @override
  State<SavePlaceDialog> createState() => _SavePlaceDialogState();
}

class _SavePlaceDialogState extends State<SavePlaceDialog> {
  late final _nameController = TextEditingController(text: widget.place.name);
  PlaceLabel _label = PlaceLabel.other;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _save() {
    final typedName = _nameController.text.trim();
    final hasOwnName = _label == PlaceLabel.other && typedName.isNotEmpty;
    Navigator.of(context).pop((_label, hasOwnName ? typedName : widget.place.name));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Save this place'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 16,
        children: [
          SegmentedButton<PlaceLabel>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: PlaceLabel.home, label: Text('Home')),
              ButtonSegment(value: PlaceLabel.work, label: Text('Work')),
              ButtonSegment(value: PlaceLabel.other, label: Text('Other')),
            ],
            selected: {_label},
            onSelectionChanged: (labels) => setState(() => _label = labels.single),
          ),
          if (_label == PlaceLabel.other)
            TextField(
              controller: _nameController,
              maxLength: _maxNameLength,
              decoration: const InputDecoration(labelText: 'Name', counterText: ''),
            )
          else
            Text('This replaces the ${_label.name} you saved before, if there is one.'),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
