import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shelfcircle/models/book.dart';
import 'package:shelfcircle/services/catalog.dart';

Listing copy(
  String owner,
  String book,
  String wants, {
  String status = 'open',
}) => Listing(
  '$owner-$book',
  owner,
  book,
  book,
  wants,
  wants,
  'Good',
  '',
  status,
  owner,
);

void main() {
  final a = copy('Ana', 'Dune', 'Emma'),
      b = copy('Bo', 'Emma', 'It'),
      c = copy('Cy', 'It', 'Dune');
  test(
    'returns a closed exchange in reading order',
    () => expect(cyclesFor('Ana', [c, b, a]).single, [a, b, c]),
  );
  test(
    'excludes reserved copies',
    () => expect(
      cyclesFor('Ana', [a, b, copy('Cy', 'It', 'Dune', status: 'reserved')]),
      isEmpty,
    ),
  );
  test(
    'requires three different owners',
    () => expect(cyclesFor('Ana', [a, b, copy('Ana', 'It', 'Dune')]), isEmpty),
  );
  test('excludes open chains and unrelated observers', () {
    expect(cyclesFor('Ana', [a, b, copy('Cy', 'It', 'Atlas')]), isEmpty);
    expect(cyclesFor('Outsider', [a, b, c]), isEmpty);
  });
  test('sends encoded search and page; decodes optional fields', () async {
    final api = Catalog(
      MockClient((r) async {
        expect(r.url.queryParameters['q'], 'books & maps');
        expect(r.url.queryParameters['page'], '2');
        return http.Response(
          jsonEncode({
            'docs': [
              {'key': '/works/1', 'title': 'Atlas'},
            ],
          }),
          200,
        );
      }),
    );
    final book = (await api.search(' books & maps ', page: 2)).single;
    expect(book.author, 'Unknown author');
    expect(book.cover, isNull);
  });
  test(
    'supports empty results',
    () async => expect(
      await Catalog(
        MockClient((_) async => http.Response('{"docs":[]}', 200)),
      ).search('rare'),
      isEmpty,
    ),
  );
  test(
    'propagates server error for retry',
    () async => expect(
      Catalog(MockClient((_) async => http.Response('', 503))).search('Dune'),
      throwsA(isA<http.ClientException>()),
    ),
  );
  test(
    'propagates offline errors',
    () async => expect(
      Catalog(
        MockClient((_) async => throw http.ClientException('offline')),
      ).search('Dune'),
      throwsA(isA<http.ClientException>()),
    ),
  );
}
