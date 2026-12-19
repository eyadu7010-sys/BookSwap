import '../widgets/update_button.dart';
import '../services/shelf.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../widgets/actions.dart';
import 'catalog.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final email = TextEditingController(),
      password = TextEditingController(),
      name = TextEditingController();
  bool create = false, busy = false;
  Future<void> resetPassword() async {
    var address = email.text.trim();
    final confirmed = await confirm(
      context,
      'Reset your password',
      TextFormField(
        initialValue: address,
        autofocus: true,
        keyboardType: TextInputType.emailAddress,
        decoration: const InputDecoration(labelText: 'Account email'),
        onChanged: (value) => address = value.trim(),
      ),
      'Send reset link',
    );
    if (!mounted || !confirmed) return;
    email.text = address;
    if (address.isEmpty) {
      notice(context, 'Enter your account email.');
      return;
    }
    setState(() => busy = true);
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: address);
    } on FirebaseAuthException catch (e) {
      if (e.code != 'user-not-found') {
        if (mounted) notice(context, e.message ?? 'Could not send the link. Try again.');
        return;
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
    if (mounted)
      notice(
        context,
        'If this email has an account, check your inbox or spam folder for the reset link.',
      );
  }

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    name.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (create && name.text.trim().isEmpty) {
      notice(context, 'Enter your display name.');
      return;
    }
    final label = name.text.trim();
    setState(() => busy = true);
    await attempt(context, () async {
      final auth = FirebaseAuth.instance;
      final signingUp = create;
      final authenticate = signingUp
          ? auth.createUserWithEmailAndPassword
          : auth.signInWithEmailAndPassword;
      final result = await authenticate(email: email.text.trim(), password: password.text);
      if (signingUp) {
        await result.user!.updateDisplayName(label);
        await syncReaderName();
      }
    });
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(24),
            children: [
              const Icon(Icons.local_library_outlined, size: 56, color: Color(0xff285546)),
              const SizedBox(height: 16),
              const Text(
                'ShelfCircle',
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: 'serif', fontSize: 46),
              ),
              const Text('Trade books with campus readers.', textAlign: TextAlign.center),
              const SizedBox(height: 32),
              if (create)
                TextField(
                  controller: name,
                  maxLength: 60,
                  decoration: const InputDecoration(labelText: 'Display name'),
                ),
              TextField(
                controller: email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Email'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: password,
                obscureText: true,
                onSubmitted: (_) {
                  if (!busy) submit();
                },
                decoration: const InputDecoration(labelText: 'Password'),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: busy ? null : submit,
                child: Text(
                  busy
                      ? 'Please wait…'
                      : create
                      ? 'Create account'
                      : 'Sign in',
                ),
              ),
              if (!create && !const bool.fromEnvironment('UPDATE_DEMO_BASELINE'))
                TextButton(
                  onPressed: busy ? null : resetPassword,
                  child: const Text('Forgot password?'),
                ),
              TextButton(
                onPressed: busy ? null : () => setState(() => create = !create),
                child: Text(create ? 'I have an account' : 'Create a campus reader account'),
              ),
              TextButton(
                onPressed: () => openPage(context, const CatalogScreen()),
                child: const Text('Browse books as a guest'),
              ),
              const UpdateButton(),
            ],
          ),
        ),
      ),
    ),
  );
}
