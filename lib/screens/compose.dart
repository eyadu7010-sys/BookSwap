import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../models/book.dart';
import '../services/shelf.dart';
import '../widgets/actions.dart';
import 'catalog.dart';

class ComposeScreen extends StatefulWidget {
  const ComposeScreen({super.key});
  @override
  State<ComposeScreen> createState() => _ComposeState();
}

class _ComposeState extends State<ComposeScreen> {
  Book? have, want;
  Uint8List? photo;
  String condition = 'Good';
  bool busy = false;
  Future<void> pick(bool offered) async {
    final b = await openPage<Book>(context, const CatalogScreen(choose: true));
    if (b == null || !mounted) return;
    setState(() => offered ? have = b : want = b);
  }

  Future<void> submit() async {
    if (have == null || want == null || have!.key == want!.key) {
      notice(context, 'Choose two different books.');
      return;
    }
    setState(() => busy = true);
    await attempt(context, () async {
      await publish(have!, want!, condition, photo);
      if (mounted) Navigator.pop(context);
    });
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('List a copy')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        ListTile(
          title: const Text('I have'),
          subtitle: Text(have?.title ?? 'Choose your copy'),
          trailing: const Icon(Icons.search),
          onTap: () => pick(true),
        ),
        ListTile(
          title: const Text('I want'),
          subtitle: Text(want?.title ?? 'Choose a book in return'),
          trailing: const Icon(Icons.search),
          onTap: () => pick(false),
        ),
        DropdownButtonFormField<String>(
          initialValue: condition,
          decoration: const InputDecoration(labelText: 'Copy condition'),
          items: [
            'Like new',
            'Good',
            'Well loved',
          ].map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
          onChanged: (s) => setState(() => condition = s!),
        ),
        const SizedBox(height: 12),
        if (photo != null) Image.memory(photo!, height: 160),
        OutlinedButton.icon(
          icon: const Icon(Icons.camera_alt_outlined),
          label: Text(photo == null ? 'Add a photo' : 'Replace photo'),
          onPressed: () => attempt(context, () async {
            final f = await ImagePicker().pickImage(
              source: kIsWeb ? ImageSource.gallery : ImageSource.camera,
              maxWidth: 1400,
              imageQuality: 75,
            );
            if (f == null) return;
            final bytes = await f.readAsBytes();
            if (!mounted) return;
            if (kIsWeb && (bytes.length < 2 || bytes[0] != 255 || bytes[1] != 216)) {
              notice(context, 'Choose a JPEG cover photo.');
              return;
            }
            setState(() => photo = bytes);
          }),
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: busy ? null : submit,
          child: Text(busy ? 'Publishing…' : 'Publish listing'),
        ),
      ],
    ),
  );
}
