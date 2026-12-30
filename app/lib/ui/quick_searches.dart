import 'package:material_ui/material_ui.dart';

import '../data/places_on_trip.dart';

/// What people look for on the way: the button, its icon, and the words that
/// find it on the server.
const _quickSearches = [
  ('Gas', Icons.local_gas_station, gasWords),
  ('Food', Icons.restaurant, foodWords),
  ('Coffee', Icons.local_cafe, 'coffee shop'),
  ('Restroom', Icons.wc, restroomWords),
  ('Groceries', Icons.shopping_cart, 'grocery store'),
  ('Charging', Icons.ev_station, 'charging station'),
];

/// Big buttons for the usual stops, and a text field for everything else.
class QuickSearches extends StatelessWidget {
  const QuickSearches({super.key, required this.onSearch});

  final ValueChanged<String> onSearch;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final (label, icon, words) in _quickSearches)
              FilledButton.tonalIcon(
                onPressed: () => onSearch(words),
                style: FilledButton.styleFrom(minimumSize: const Size(110, 60)),
                icon: Icon(icon),
                label: Text(label, style: const TextStyle(fontSize: 17)),
              ),
          ],
        ),
        TextField(
          maxLength: 200,
          textInputAction: TextInputAction.search,
          onSubmitted: onSearch,
          decoration: const InputDecoration(
            hintText: 'Something else',
            counterText: '',
            prefixIcon: Icon(Icons.search),
            border: OutlineInputBorder(),
          ),
        ),
      ],
    );
  }
}
