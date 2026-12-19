import 'package:flutter/material.dart';

void notice(BuildContext context, Object message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message.toString())));
}

Future<void> attempt(BuildContext context, Future<void> Function() action) async {
  try {
    await action();
  } catch (e) {
    if (context.mounted) notice(context, e);
  }
}

class PageHeading extends StatelessWidget {
  final String title, subtitle;
  const PageHeading(this.title, this.subtitle, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontFamily: 'serif',
            fontSize: 36,
            fontWeight: FontWeight.w600,
            height: 1.1,
            color: Color(0xff203e34),
          ),
        ),
        const SizedBox(height: 8),
        Text(subtitle),
      ],
    ),
  );
}

Future<T?> openPage<T>(BuildContext context, Widget page) =>
    Navigator.push<T>(context, MaterialPageRoute<T>(builder: (_) => page));

Future<bool> confirm(
  BuildContext context,
  String title,
  Widget content,
  String accept, {
  String cancel = 'Cancel',
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(title),
      content: content,
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog), child: Text(cancel)),
        FilledButton(onPressed: () => Navigator.pop(dialog, true), child: Text(accept)),
      ],
    ),
  );
  return result == true;
}
