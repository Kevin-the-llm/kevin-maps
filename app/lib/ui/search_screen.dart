import 'dart:async';

import 'package:kevin_sign_in/kevin_sign_in.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/search_api.dart';
import 'place_row.dart';

/// How long somebody stops typing before the search starts.
const searchDelay = Duration(milliseconds: 300);

/// The longest search that the server takes.
const _maxSearchLength = 200;

/// The search box, and what it finds as the person types. Closes with the
/// [FoundPlace] that the person chose.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, required this.api, required this.center});

  final SearchApi api;

  /// The middle of the map, which the search looks around.
  final GeoPoint center;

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

  /// The sign-in screen comes by itself, but under this one.
  void _closeForSignIn() {
    // A search that the person already left must not close the map too.
    if (!mounted || !ModalRoute.of(context)!.isCurrent) return;
    Navigator.of(context).pop();
  }

  Future<void> _search() async {
    final text = _wantedText;
    List<FoundPlace>? results;
    String? problem;
    try {
      results = await widget.api.search(text, widget.center);
    } on SignInAgain {
      _closeForSignIn();
      return;
    } on SearchRefused catch (refusal) {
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
      itemBuilder: (_, index) => index == 0 ? _buildHeading() : _buildRow(results[index - 1]),
    );
  }

  Widget _buildRow(FoundPlace place) =>
      PlaceRow(place: place, onTap: () => Navigator.of(context).pop(place));

  Widget _buildHeading() {
    return Text(
      'Near the middle of the map',
      style: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w800,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }
}
