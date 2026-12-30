import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kevin_sign_in/kevin_sign_in.dart';
import 'package:kevinmaps/data/http_search_api.dart';
import 'package:kevinmaps/data/models.dart';
import 'package:kevinmaps/data/search_api.dart';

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
    this.body = body!;
    return HomeResponse(status, Uint8List.fromList(utf8.encode(answer)));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

HttpSearchApi _apiWith(FakeHttp http) => HttpSearchApi(
  KevinSession(
    http: http,
    login: FakeLogin(),
    kevinAddress: 'https://kevin.example',
    serviceAddress: 'https://maps.example',
  ),
);

/// An answer as the server writes it. server/tests/test_api.py checks its side.
const _oneAddress = '''
{"results": [{"kind": "address", "name": "12 56th Street", "category_name": "",
  "address": "12 56th Street", "city": "Ames", "state": "IA", "postcode": "50010",
  "phone": "", "website": "", "latitude": 42.03, "longitude": -93.63, "distance_km": 2}]}
''';

void main() {
  test('sends the search in the body, not in the address', () async {
    final http = FakeHttp(200, _oneAddress);
    final results = await _apiWith(http).search('12 56th', downtownDesMoines);
    expect(http.url.toString(), 'https://maps.example/v1/search');
    expect(jsonDecode(http.body), {'text': '12 56th', 'latitude': 41.5868, 'longitude': -93.625});
    expect(results.single.name, '12 56th Street');
    expect(results.single.isAddress, isTrue);
    expect(results.single.distanceKm, 2);
  });

  test("a refusal has the server's words", () async {
    final http = FakeHttp(503, '{"error": "The map isn\'t ready yet."}');
    final refusal = isA<SearchRefused>().having(
      (refused) => refused.message,
      'message',
      "The map isn't ready yet.",
    );
    await expectLater(_apiWith(http).search('coffee', downtownDesMoines), throwsA(refusal));
  });

  test('an error of another shape still refuses', () async {
    final http = FakeHttp(502, '{"error": {"code": 502}}');
    final search = _apiWith(http).search('coffee', downtownDesMoines);
    await expectLater(search, throwsA(isA<SearchRefused>()));
  });

  test('a page from something else means the server is out of reach', () async {
    final search = _apiWith(FakeHttp(200, '<html>')).search('coffee', downtownDesMoines);
    await expectLater(search, throwsA(isA<NotHome>()));
  });

  test('an answer without results asks for an update', () async {
    final search = _apiWith(FakeHttp(200, '{}')).search('coffee', downtownDesMoines);
    await expectLater(search, throwsA(isA<SearchRefused>()));
  });
}
