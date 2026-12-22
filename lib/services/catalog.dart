import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/book.dart';

class Catalog {
  final http.Client client;
  Catalog(this.client);
  Future<List<Book>> search(String term, {int page = 1}) async {
    if (term.trim().isEmpty) return [];
    final uri = Uri.https('openlibrary.org', '/search.json', {
      'q': term.trim(),
      'page': '$page',
      'limit': '15',
      'fields': 'key,title,author_name,first_publish_year,cover_i',
    });
    final reply = await client
        .get(
          uri,
          headers: kIsWeb ? null : {'User-Agent': 'ShelfCircle/1.0 (campus book exchange)'},
        )
        .timeout(const Duration(seconds: 12));
    if (reply.statusCode != 200)
      throw http.ClientException('Catalog returned HTTP ${reply.statusCode}', uri);
    final json = jsonDecode(utf8.decode(reply.bodyBytes)) as Map<String, dynamic>;
    return (json['docs'] as List).cast<Map<String, dynamic>>().map(Book.fromJson).toList();
  }
}
