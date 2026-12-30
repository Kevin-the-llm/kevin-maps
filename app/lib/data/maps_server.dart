import 'dart:convert';

import 'package:kevin_sign_in/kevin_sign_in.dart';

/// The server answered that it can't do this. [message] is for the person.
class ServerRefused implements Exception {
  const ServerRefused(this.message);

  final String message;
}

/// The person's own maps server, asked with Kevin's login.
class MapsServer {
  const MapsServer(this.session);

  final KevinSession session;

  /// Sends [body] to [path], and gives the answer to [read]. Throws
  /// [ServerRefused], or NotHome when the server can't be reached.
  Future<T> ask<T>(
    String path,
    Map<String, Object?> body,
    T Function(Map<String, Object?> answer) read,
  ) async {
    final response = await session.send(
      'POST',
      path,
      body: body,
      headers: const {'Content-Type': 'application/json'},
    );
    return _read(response, read);
  }

  /// Gives the answer at [path] to [read]. Throws the same as [ask].
  Future<T> load<T>(String path, T Function(Map<String, Object?> answer) read) async =>
      _read(await session.send('GET', path), read);

  T _read<T>(HomeResponse response, T Function(Map<String, Object?> answer) read) {
    final answer = _readAnswer(response);
    try {
      return read(answer);
    } on TypeError {
      // A field is missing or of another type, in a much older or newer server.
      throw _doesNotFit;
    } on FormatException {
      // The same for a text of another form, like a date.
      throw _doesNotFit;
    }
  }

  static const _doesNotFit = ServerRefused(
    "This app and the maps server don't fit together. Update both.",
  );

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
      throw ServerRefused(error is String ? error : "That didn't work. Try again.");
    }
    return answer;
  }
}
