import 'package:clinch_owner/ui/owner_app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('booking conflict shows the server reason and review actions',
      (tester) async {
    var retried = false;
    var discarded = false;

    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: BookingConflictNotice(
      message: 'Seat is already reserved.',
      code: 'overlap',
      waitingForSync: false,
      onRetry: () => retried = true,
      onDiscard: () => discarded = true,
    ))));

    expect(find.text('Booking conflict · not confirmed'), findsOneWidget);
    expect(find.text('Seat is already reserved.'), findsOneWidget);
    expect(find.text('Code: overlap'), findsOneWidget);
    expect(find.text('Retry original'), findsOneWidget);
    expect(find.text('Discard conflict'), findsOneWidget);

    await tester.tap(find.text('Retry original'));
    await tester.tap(find.text('Discard conflict'));
    expect(retried, isTrue);
    expect(discarded, isTrue);
  });

  testWidgets('unconfirmed retry stays queued without conflict actions',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: BookingConflictNotice(
      message: 'Previous conflict',
      waitingForSync: true,
      onRetry: () {},
      onDiscard: () {},
    ))));

    expect(find.text('Booking retry · not confirmed'), findsOneWidget);
    expect(
        find.text(
            'The booking is still queued and has not received a server result.'),
        findsOneWidget);
    expect(find.text('Retry original'), findsNothing);
    expect(find.text('Discard conflict'), findsNothing);
  });
}
