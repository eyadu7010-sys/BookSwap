import 'package:flutter/foundation.dart' show kIsWeb;
import 'actions.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

class UpdateButton extends StatefulWidget {
  final bool compact;
  const UpdateButton({super.key, this.compact = false});
  @override
  State<UpdateButton> createState() => _UpdateButtonState();
}

class _UpdateButtonState extends State<UpdateButton> {
  static const platform = MethodChannel('shelfcircle/updates');
  bool checking = false;

  Future<void> check() async {
    setState(() => checking = true);
    try {
      final installed = await platform.invokeMethod<int>('installedBuild');
      final reply = await http
          .get(Uri.https('api.github.com', '/repos/eyadu7010-sys/BookSwap/releases/latest'))
          .timeout(const Duration(seconds: 15));
      if (reply.statusCode != 200) throw const FormatException();
      final release = jsonDecode(reply.body) as Map<String, dynamic>;
      final tag = release['tag_name'] as String;
      final match = RegExp(r'^v(\d+\.\d+\.\d+)\+(\d+)$').firstMatch(tag);
      if (match == null ||
          installed == null ||
          !(release['assets'] as List).any(
            (a) => a['name'] == 'ShelfCircle.apk' && a['state'] == 'uploaded',
          )) {
        throw const FormatException();
      }
      if (!mounted) return;
      if (int.parse(match.group(2)!) <= installed) {
        notice(context, 'ShelfCircle is up to date.');
        return;
      }
      final agreed = await confirm(
        context,
        'Update to ShelfCircle ${match.group(1)}?',
        const Text('Download the APK, then open it and confirm the update in Android.'),
        'Download update',
        cancel: 'Later',
      );
      if (agreed && mounted) await platform.invokeMethod<void>('download', {'tag': tag});
    } catch (_) {
      if (mounted) notice(context, 'Could not check or open the update. Please try again.');
    } finally {
      if (mounted) setState(() => checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) return const SizedBox.shrink();
    final icon = checking
        ? const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : const Icon(Icons.system_update);
    return widget.compact
        ? IconButton(
            tooltip: 'Check for updates',
            icon: icon,
            onPressed: checking ? null : check,
          )
        : TextButton.icon(
            icon: icon,
            label: const Text('Check for updates'),
            onPressed: checking ? null : check,
          );
  }
}
