import 'package:material_ui/material_ui.dart';

import '../data/location_access.dart';
import '../data/sharing_api.dart';
import 'sharing_words.dart';

const _steps = ['Tap the button below', 'Choose “Allow all the time”', 'Come back to Kevin Maps'];

/// Explains what Android asks next, before it asks.
class AllowAlwaysScreen extends StatelessWidget {
  const AllowAlwaysScreen({super.key, required this.people, required this.locationAccess});

  final List<Person> people;
  final LocationAccess locationAccess;

  Future<void> _ask(BuildContext context) async {
    final navigator = Navigator.of(context);
    if (await locationAccess.askAlways()) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    const size = Size(96, 60);
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const Text(
              'Allow your location all the time',
              style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 16),
            Text(
              'Then ${namesText(people)} can see where you are while your phone is in your '
              'pocket. While the app is closed, it uses your location only for this.',
              style: const TextStyle(fontSize: 18),
            ),
            const SizedBox(height: 16),
            for (final (index, step) in _steps.indexed)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(child: Text('${index + 1}')),
                title: Text(step, style: const TextStyle(fontSize: 18)),
              ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => _ask(context),
              style: FilledButton.styleFrom(minimumSize: size),
              child: const Text('Open Android’s settings', style: TextStyle(fontSize: 19)),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              style: TextButton.styleFrom(minimumSize: size),
              child: const Text('Not now', style: TextStyle(fontSize: 19)),
            ),
          ],
        ),
      ),
    );
  }
}
