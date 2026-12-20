import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:foodwise/utils/app_feedback.dart';

void main() {
  for (final entry in {
    'email_not_confirmed': 'Verify your email address',
    'email_exists': 'Email already registered',
    'weak_password': 'Choose a stronger password',
    'over_request_rate_limit': 'Too many requests',
    'otp_expired': 'Verification expired',
    'session_expired': 'Session expired',
  }.entries) {
    test(
      'translates auth code ${entry.key}',
      () => expect(
        AppFeedback.fromError(
          AuthException('private backend detail', code: entry.key),
        ).title,
        entry.value,
      ),
    );
  }
  test('unknown errors do not expose backend details', () {
    final feedback = AppFeedback.fromError(
      Exception('private token and database query'),
      fallback: 'Try again',
    );
    expect(feedback.message, 'Try again');
    expect(feedback.type, FeedbackType.error);
  });
  test('timeout and database errors have actionable feedback', () {
    expect(
      AppFeedback.fromError(TimeoutException('private')).title,
      'Request timed out',
    );
    expect(
      AppFeedback.fromError(
        const PostgrestException(message: 'private', code: '23505'),
      ).title,
      'Already saved',
    );
    expect(
      AppFeedback.fromError(
        const PostgrestException(message: 'private', code: '42501'),
      ).title,
      'Access restricted',
    );
  });
}
