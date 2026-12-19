import '../widgets/actions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../widgets/update_button.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool sending = false;
  Future<void> reset() async {
    final email = FirebaseAuth.instance.currentUser?.email;
    if (email == null || sending) return;
    final confirmed = await confirm(
      context,
      'Reset your password?',
      Text('Send a password reset link to $email?'),
      'Send reset link',
    );
    if (!confirmed || !mounted) return;
    setState(() => sending = true);
    var message = 'Check your email for the reset link.';
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (e) {
      message = e.message ?? 'Could not send the reset link. Please try again.';
    } finally {
      if (mounted) {
        setState(() => sending = false);
        notice(context, message);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Settings')),
    body: ListView(
      children: [
        if (!const bool.fromEnvironment('UPDATE_DEMO_BASELINE'))
          ListTile(
            leading: const Icon(Icons.lock_reset),
            title: const Text('Forgot password?'),
            onTap: sending ? null : reset,
          ),
        const UpdateButton(),
      ],
    ),
  );
}
