import 'dart:async';

import 'package:flutter/material.dart';

import 'student_auth.dart';
import 'student_timetable.dart';

Future<bool> signInForTimetable(
  BuildContext context,
  StudentTimetable account, {
  StudentAuth? auth,
}) async {
  if (account.userId != null) return true;
  return await showDialog<bool>(
        context: context,
        builder: (_) => _AccountDialog(account: account, auth: auth),
      ) ??
      false;
}

class _AccountDialog extends StatefulWidget {
  const _AccountDialog({required this.account, this.auth});
  final StudentTimetable account;
  final StudentAuth? auth;

  @override
  State<_AccountDialog> createState() => _AccountDialogState();
}

class _AccountDialogState extends State<_AccountDialog> {
  StreamSubscription<String?>? _accountSub;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    widget.auth?.addListener(_checkSignedIn);
    _accountSub = widget.account.accountChanges.listen((owner) {
      if (owner != null) _complete();
    });
  }

  void _checkSignedIn() {
    if (mounted) setState(() {});
    if (widget.account.userId != null) _complete();
  }

  void _complete() {
    if (_closed || !mounted) return;
    _closed = true;
    Navigator.pop(context, true);
  }

  @override
  void dispose() {
    widget.auth?.removeListener(_checkSignedIn);
    unawaited(_accountSub?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = widget.auth;
    final pending = auth?.pending == true;
    final error = auth?.error;
    return AlertDialog(
      title: const Text('Sign in to My Schedule'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Use your @wvsu.edu.ph Google account to save and sync your timetable privately.',
            ),
            if (auth == null) ...[
              const SizedBox(height: 12),
              const Text(
                'Google sign-in requires an active Supabase connection.',
              ),
            ],
            if (error != null) ...[
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(
                  error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: pending ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        if (auth != null)
          FilledButton(
            onPressed: pending ? null : auth.signIn,
            child: Text(pending ? 'Connecting to Google…' : 'Continue with Google'),
          ),
      ],
    );
  }
}
