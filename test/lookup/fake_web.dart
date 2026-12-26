// The suppliers, played by a fake HTTP client (no test may reach the network), and the keys a phone holds. The answers
// are the ones the server's own tests play (tippani, internal/metadata, MIT), so the phone is held to the same reading
// of them.
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tippani/metadata/supplier_keys.dart';

/// A keys store with what a test typed in.
class FakeKeys implements SupplierKeyValues {
  FakeKeys([Map<String, String>? values]) : values = values ?? {};

  final Map<String, String> values;

  @override
  Future<void> get ready async {}

  @override
  String value(String field) => values[field] ?? '';

  @override
  bool get googleScrape => values[SupplierField.googleScrape] == 'true';
}

typedef Answer = http.Response Function(http.Request request);

/// Every request made, answered by the first route whose key the address holds; an unrouted address is a test's mistake
/// and answers 599.
class FakeWeb {
  FakeWeb(this.routes);

  final Map<String, Answer> routes;
  final asked = <http.Request>[];

  late final http.Client client = MockClient((request) async {
    asked.add(request);
    for (final route in routes.entries) {
      if ('${request.url}'.contains(route.key)) return route.value(request);
    }
    return http.Response('', 599);
  });

  Iterable<Uri> get urls => asked.map((r) => r.url);
}

Answer json(Object? body, [int status = 200]) =>
    (_) => http.Response.bytes(
      utf8.encode(body is String ? body : jsonEncode(body)),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

Answer status(int code) =>
    (_) => http.Response('', code);

/// A picture's first bytes and enough after them to be a cover.
List<int> jpeg([int size = 600]) => [0xFF, 0xD8, 0xFF, ...List.filled(size, 0)];

Answer picture([int size = 600]) =>
    (_) => http.Response.bytes(
      jpeg(size),
      200,
      headers: {'content-type': 'image/jpeg'},
    );

const googleVolumes = '''{"items":[{"id":"vol1","volumeInfo":{
  "title":"Fooled by Randomness",
  "authors":["Nassim Taleb","Second Author"],
  "description":"On luck.",
  "publishedDate":"2004-04-14",
  "categories":["Business","Psychology"],
  "industryIdentifiers":[
    {"type":"ISBN_10","identifier":"0306406152"},
    {"type":"ISBN_13","identifier":"9780306406157"}],
  "imageLinks":{"thumbnail":"http://books.google.com/thumb?id=vol1"}}}]}''';

const openLibraryDocs = '''{"docs":[{
  "key":"/works/OL123W",
  "title":"Fooled by Randomness",
  "author_name":["Nassim Nicholas Taleb"],
  "first_publish_year":2001,
  "cover_i":240727,
  "subject":["s1","s2","s3","s4","s5","s6","s7","s8"],
  "series":["Incerto #2"]}]}''';

const tmdbResults = '''{"results":[
  {"id":603,"title":"The Matrix","release_date":"1999-03-30","overview":"Neo.","poster_path":"/matrix.jpg"},
  {"id":604,"title":"The Matrix Reloaded","release_date":"2003-05-15","overview":"More Neo."}]}''';

const tmdbRecord =
    '{"id":603,"title":"The Matrix","overview":"Neo.","release_date":"1999-03-30",'
    '"poster_path":"/matrix.jpg","genres":[{"id":28,"name":"Action"},{"id":878,"name":"Science Fiction"}],'
    '"credits":{"crew":[{"job":"Producer","name":"Joel Silver"},'
    '{"job":"Director","name":"Lana Wachowski"},{"job":"Director","name":"Lilly Wachowski"}]}}';
