import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

import 'student_timetable.dart';

Future<bool> signInForTimetable(
  BuildContext context,
  StudentTimetable account, {bool creating = false}
) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) => _AccountDialog(account: account, creating: creating),
    ) ??
    false;

class _AccountDialog extends StatefulWidget {
  const _AccountDialog({required this.account, this.creating = false});
  final bool creating;
  final StudentTimetable account;

  @override
  State<_AccountDialog> createState() => _AccountDialogState();
}

class _AccountDialogState extends State<_AccountDialog> {
  final email = TextEditingController();
  final password = TextEditingController();
  final form = GlobalKey<FormState>();
  late bool creating = widget.creating;
  bool busy = false;
  String? status;

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() {
      busy = true;
      status = null;
    });
    try {
      final account = widget.account;
      if (creating) {
        final signedIn = await account.createAccount(
          email.text.trim(),
          password.text,
        );
        if (!mounted) return;
        if (!signedIn) {
          setState(() {
            creating = false;
            status =
                'Confirm your email using the link we sent, then sign in here.';
          });
          return;
        }
      } else {
        await account.signIn(email.text.trim(), password.text);
      }
      if (mounted) Navigator.pop(context, true);
    } on AuthException catch (error) {
      if (mounted) setState(() => status = error.message);
    } catch (_) {
      if (mounted) setState(() => status = 'Couldn’t connect. Try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(creating ? 'Create your account' : 'Sign in to WayFinder'),
    content: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 400),
      child: SingleChildScrollView(
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Your timetable and original files are private to your account.',
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: email,
                enabled: !busy,
                decoration: const InputDecoration(labelText: 'Email'),
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                validator: (value) => (value ?? '').trim().contains('@')
                    ? null
                    : 'Enter your email.',
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: password,
                enabled: !busy,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Password'),
                autofillHints: creating
                    ? const [AutofillHints.newPassword]
                    : const [AutofillHints.password],
                validator: (value) =>
                    (value ?? '').isEmpty ? 'Enter your password.' : null,
                onFieldSubmitted: (_) => submit(),
              ),
              if (status != null) ...[
                const SizedBox(height: 12),
                Semantics(liveRegion: true, child: Text(status!)),
              ],
              TextButton(
                onPressed: busy
                    ? null
                    : () => setState(() {
                        creating = !creating;
                        status = null;
                      }),
                child: Text(
                  creating ? 'I already have an account' : 'Create an account',
                ),
              ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context, false),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: busy ? null : submit,
        child: Text(
          busy
              ? 'Please wait…'
              : creating
              ? 'Create account'
              : 'Sign in',
        ),
      ),
    ],
  );
}
