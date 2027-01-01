import 'dart:async';

import 'package:kevin_sign_in/kevin_sign_in.dart';
import 'package:material_ui/material_ui.dart';

import '../data/maps_server.dart';
import '../data/models.dart';
import '../data/my_places.dart';
import '../data/search_api.dart';
import 'close_for_sign_in.dart';
import 'my_places_list.dart';
import 'place_row.dart';

/// How long somebody stops typing before the search starts.
const searchDelay = Duration(milliseconds: 300);

/// The longest search that the server takes.
const _maxSearchLength = 200;

/// The search box, and what it finds as the person types. Before that it shows
/// the person's own places. Closes with the
/// [FoundPlace] that the person chose.
class SearchScreen extends StatefulWidget {
  const SearchScreen({
    super.key,
    required this.api,
    required this.myPlaces,
    required this.center,
    this.onShowAll,
  });

  final SearchApi api;
  final MyPlaces myPlaces;

  /// The middle of the map, which the search looks around.
  final GeoPoint center;

  /// Told the search and its results when the person wants them all on the map.
  /// Null where only one place can be chosen.
  final void Function(String text, List<FoundPlace> results)? onShowAll;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _textController = TextEditingController();
  Timer? _delay;

  /// What was typed last. An answer to an older text is dropped.
  String _wantedText = '';

  /// Null until the first answer to a search.
  List<FoundPlace>? _results;
  String? _problem;
  bool _isSearching = false;

  @override
  void dispose() {
    _delay?.cancel();
    _textController.dispose();
    super.dispose();
  }

  void _changeText(String typedText) {
    final text = typedText.trim();
    if (text == _wantedText) return;
    _delay?.cancel();
    setState(() {
      _wantedText = text;
      _problem = null;
      _isSearching = text.isNotEmpty;
      if (text.isEmpty) _results = null;
    });
    if (text.isNotEmpty) _delay = Timer(searchDelay, _search);
  }

  void _clear() {
    _textController.clear();
    _changeText('');
  }

  void _searchNow() {
    _delay?.cancel();
    if (_wantedText.isEmpty) return;
    setState(() {
      _problem = null;
      _isSearching = true;
    });
    unawaited(_search());
  }

  Future<void> _search() async {
    final text = _wantedText;
    List<FoundPlace>? results;
    String? problem;
    try {
      results = await widget.api.search(text, widget.center);
    } on SignInAgain {
      if (mounted) closeForSignIn(context);
      return;
    } on ServerRefused catch (refusal) {
      problem = refusal.message;
    } on NotHome {
      problem = "Can't reach home right now.";
    }
    if (!mounted || text != _wantedText) return;
    setState(() {
      _results = results;
      _problem = problem;
      _isSearching = false;
    });
  }

  void _showAll(List<FoundPlace> results) {
    Navigator.of(context).pop();
    widget.onShowAll!(_wantedText, results);
  }

  void _choose(FoundPlace place) => Navigator.of(context).pop(place);

  void _chooseResult(FoundPlace place) {
    // Only a convenience, so nobody hears about it when that fails.
    unawaited(widget.myPlaces.addRecent(place));
    _choose(place);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: _buildSearchBox(),
                ),
                SizedBox(height: 3, child: _isSearching ? const LinearProgressIndicator() : null),
                Expanded(child: _buildAnswer()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSearchBox() {
    final colors = Theme.of(context).colorScheme;
    final edge = OutlineInputBorder(
      borderRadius: BorderRadius.circular(28),
      borderSide: BorderSide(color: colors.primary, width: 2),
    );
    return TextField(
      controller: _textController,
      autofocus: true,
      maxLength: _maxSearchLength,
      textInputAction: TextInputAction.search,
      onChanged: _changeText,
      onSubmitted: (_) => _searchNow(),
      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      decoration: InputDecoration(
        hintText: 'Search places and addresses',
        counterText: '',
        filled: true,
        fillColor: colors.surfaceContainerLowest,
        enabledBorder: edge,
        focusedBorder: edge,
        prefixIcon: IconButton(
          tooltip: 'Back to the map',
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back),
        ),
        suffixIcon: _wantedText.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear the search',
                onPressed: _clear,
                icon: const Icon(Icons.close),
              ),
      ),
    );
  }

  Widget _buildAnswer() {
    final problem = _problem;
    final results = _results;
    if (problem != null) return _buildProblem(problem);
    if (_wantedText.isEmpty) return MyPlacesList(myPlaces: widget.myPlaces, onChosen: _choose);
    if (results == null) return const SizedBox.shrink();
    if (results.isEmpty) {
      // The older answer says nothing about what is typed now.
      return _isSearching ? const SizedBox.shrink() : _buildNote('Nothing found.');
    }
    return _buildResults(results);
  }

  Widget _buildNote(String text) {
    return Center(
      child: Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17)),
    );
  }

  Widget _buildProblem(String problem) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 16,
        children: [
          Text(problem, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17)),
          FilledButton(onPressed: _searchNow, child: const Text('Try again')),
        ],
      ),
    );
  }

  Widget _buildResults(List<FoundPlace> results) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      itemCount: results.length + 1,
      separatorBuilder: (_, index) => index == 0 ? const SizedBox.shrink() : const Divider(),
      itemBuilder: (_, index) =>
          index == 0 ? _buildHeading(results) : _buildRow(results[index - 1]),
    );
  }

  Widget _buildRow(FoundPlace place) => PlaceRow(place: place, onTap: () => _chooseResult(place));

  Widget _buildHeading(List<FoundPlace> results) {
    final words = Text(
      'Near the middle of the map',
      style: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w800,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
    // While somebody types, the results are still those of the text before.
    final canShowAll = widget.onShowAll != null && results.length > 1 && !_isSearching;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        words,
        if (canShowAll)
          TextButton.icon(
            onPressed: () => _showAll(results),
            icon: const Icon(Icons.map_outlined),
            label: const Text('Show on the map'),
          ),
      ],
    );
  }
}
