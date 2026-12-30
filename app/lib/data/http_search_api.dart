import 'dart:convert';

import 'package:kevin_sign_in/kevin_sign_in.dart';

import 'models.dart';
import 'search_api.dart';

/// The real search: a call to the maps server with Kevin's login.
class HttpSearchApi implements SearchApi {
  HttpSearchApi(this.session);

  final KevinSession session;

  @override
  Future<List<FoundPlace>> search(String text, SearchCenter center) async {
    final response = await session.send(
      'POST',
      '/v1/search',
      body: {'text': text, 'latitude': center.latitude, 'longitude': center.longitude},
      headers: const {'Content-Type': 'application/json'},
    );
    final answer = _readAnswer(response);
    try {
      final results = answer['results'] as List<Object?>;
      return [for (final result in results) FoundPlace.fromJson(result as Map<String, Object?>)];
    } on TypeError {
      // A field is missing or of another type, in a much older or newer server.
      throw const SearchRefused("This app and the maps server don't fit together. Update both.");
    }
  }

  /// Returns the JSON of a good answer, and throws for any other.
  Map<String, Object?> _readAnswer(HomeResponse response) {
    final Object? answer;
    try {
      answer = jsonDecode(response.body);
    } on FormatException {
      // Not the maps server: a proxy's or a sign-in page's HTML.
      throw const NotHome();
    }
    if (answer is! Map<String, Object?>) throw const NotHome();
    if (response.status >= 400) {
      final error = answer['error'];
      throw SearchRefused(error is String ? error : "That didn't work. Try again.");
    }
    return answer;
  }
}
