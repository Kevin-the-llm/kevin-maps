import 'dart:convert';
import 'dart:typed_data';

import 'package:kevin_sign_in/kevin_sign_in.dart';
import 'package:kevinmaps/data/maps_server.dart';

/// A login that always has the same token.
class FakeLogin implements Login {
  @override
  Future<String> token() async => 'token';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Gives one answer, and keeps what was sent.
class FakeHttp implements HomeHttp {
  FakeHttp(this.status, this.answer);

  final int status;
  final String answer;
  late Uri url;
  late String body;

  @override
  Future<HomeResponse> send(
    String method,
    Uri url, {
    Map<String, String> headers = const {},
    String? body,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    this.url = url;
    this.body = body ?? '';
    return HomeResponse(status, Uint8List.fromList(utf8.encode(answer)));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The maps server, answering as [http] says.
MapsServer serverWith(FakeHttp http) => MapsServer(
  KevinSession(
    http: http,
    login: FakeLogin(),
    kevinAddress: 'https://kevin.example',
    serviceAddress: 'https://maps.example',
  ),
);
