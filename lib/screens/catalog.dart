import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import '../models/book.dart';
import '../services/catalog.dart';
import '../widgets/actions.dart';

class CatalogScreen extends StatefulWidget {
  final bool choose;
  const CatalogScreen({super.key, this.choose = false});
  @override
  State<CatalogScreen> createState() => _CatalogState();
}

class _CatalogState extends State<CatalogScreen> {
  final query = TextEditingController(), client = http.Client();
  List<Book> books = [];
  String term = '', error = '';
  bool busy = false, more = false, scanning = false;
  int page = 0, request = 0, failedPage = 1;
  @override
  void dispose() {
    client.close();
    query.dispose();
    super.dispose();
  }

  Future<void> search(int next) async {
    final q = next == 1 ? query.text.trim() : term;
    if (q.isEmpty) return;
    final ticket = ++request;
    setState(() {
      error = '';
      busy = true;
      if (next == 1) {
        term = q;
        books = [];
        page = 0;
        more = false;
      }
    });
    try {
      final batch = await Catalog(client).search(q, page: next);
      if (mounted && ticket == request)
        setState(() {
          books = [...books, ...batch];
          page = next;
          more = batch.length == 15;
        });
    } catch (e) {
      if (mounted && ticket == request)
        setState(() {
          failedPage = next;
          error = e is TimeoutException
              ? 'The catalog took too long.'
              : 'Could not reach the catalog. Check your connection.';
        });
    } finally {
      if (mounted && ticket == request) setState(() => busy = false);
    }
  }

  Future<void> scan() async {
    setState(() => scanning = true);
    await attempt(context, () async {
      final image = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 1800);
      if (image == null) return;
      final reader = TextRecognizer();
      try {
        final result = await reader.processImage(InputImage.fromFilePath(image.path));
        if (!mounted) return;
        final lines = result.blocks
            .expand((b) => b.lines)
            .map((l) => l.text.trim())
            .where((t) => t.isNotEmpty)
            .toList();
        if (lines.isEmpty) {
          notice(context, 'No readable text. Try a brighter photo.');
          return;
        }
        final line = await showDialog<String>(
          context: context,
          builder: (c) => SimpleDialog(
            title: const Text('Choose cover text'),
            children: lines
                .map(
                  (s) =>
                      SimpleDialogOption(onPressed: () => Navigator.pop(c, s), child: Text(s)),
                )
                .toList(),
          ),
        );
        if (line != null && mounted) {
          query.text = line;
          await search(1);
        }
      } finally {
        await reader.close();
      }
    });
    if (mounted) setState(() => scanning = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.choose ? 'Choose a book' : 'Book catalog')),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            controller: query,
            onSubmitted: (_) => search(1),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              labelText: 'Title, author, or ISBN',
              suffixIcon: IconButton(
                tooltip: 'Search',
                onPressed: () => search(1),
                icon: const Icon(Icons.search),
              ),
            ),
          ),
        ),
        if (!kIsWeb)
          TextButton.icon(
            onPressed: scanning ? null : scan,
            icon: const Icon(Icons.document_scanner_outlined),
            label: Text(scanning ? 'Reading cover…' : 'Scan a book cover'),
          ),
        if (busy) const LinearProgressIndicator(),
        if (error.isNotEmpty)
          ListTile(
            title: Text(error),
            trailing: TextButton(
              onPressed: () => search(failedPage),
              child: const Text('Retry'),
            ),
          ),
        Expanded(
          child: books.isEmpty
              ? Center(
                  child: Text(
                    busy
                        ? 'Searching…'
                        : error.isNotEmpty
                        ? ''
                        : term.isEmpty
                        ? 'Find a book in Open Library.'
                        : 'No matches. Try an author or ISBN.',
                  ),
                )
              : ListView.builder(
                  itemCount: books.length + (more && error.isEmpty ? 1 : 0),
                  itemBuilder: (c, i) {
                    if (i == books.length)
                      return TextButton(
                        onPressed: busy ? null : () => search(page + 1),
                        child: const Text('More books'),
                      );
                    final b = books[i];
                    return ListTile(
                      leading: SizedBox(
                        width: 42,
                        child: b.cover == null
                            ? const Icon(Icons.menu_book)
                            : Image.network(
                                'https://covers.openlibrary.org/b/id/${b.cover}-S.jpg',
                                fit: BoxFit.contain,
                                errorBuilder: (_, __, ___) => const Icon(Icons.menu_book),
                              ),
                      ),
                      title: Text(b.title),
                      subtitle: Text(
                        [b.author, if (b.year != null) b.year.toString()].join(' · '),
                      ),
                      trailing: widget.choose ? const Icon(Icons.add) : null,
                      onTap: widget.choose
                          ? () => Navigator.pop(context, b)
                          : () => showDialog(
                              context: context,
                              builder: (c) => AlertDialog(
                                title: Text(b.title),
                                content: Text(
                                  '${b.author}\nFirst published: ${b.year ?? "Unknown"}\nOpen Library: ${b.key}',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(c),
                                    child: const Text('Close'),
                                  ),
                                ],
                              ),
                            ),
                    );
                  },
                ),
        ),
      ],
    ),
  );
}
