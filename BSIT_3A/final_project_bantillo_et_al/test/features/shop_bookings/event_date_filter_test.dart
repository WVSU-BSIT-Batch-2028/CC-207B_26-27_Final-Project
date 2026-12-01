import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:orange150_rental/features/shop_bookings/widgets/event_date_filter.dart';

void main() {
  Future<(bool, EventDateRange?)> run(
    WidgetTester tester, {
    DateTime? from,
    DateTime? to,
    required String press,
  }) async {
    final anchor = GlobalKey();
    var done = false;
    EventDateRange? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              key: anchor,
              onPressed: () async {
                result = await showEventDateFilter(
                  context,
                  anchor: anchor,
                  from: from,
                  to: to,
                );
                done = true;
              },
              child: const Text('Filter by date'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Filter by date'));
    await tester.pumpAndSettle();
    expect(find.text('Filter by event date:'), findsOneWidget);
    await tester.tap(find.text(press));
    await tester.pumpAndSettle();
    return (done, result);
  }

  testWidgets('one event day shows as the Event Date and comes back', (
    tester,
  ) async {
    final day = DateTime(2026, 12, 1);
    final (_, result) = await run(tester, from: day, to: day, press: 'Ok');
    expect(result?.from, day);
    expect(result?.to, day);
  });

  testWidgets('Ok with nothing chosen clears; Cancel keeps', (tester) async {
    final (_, cleared) = await run(tester, press: 'Ok');
    expect(cleared, isNotNull);
    expect(cleared!.from, isNull);
    final (done, cancelled) = await run(tester, press: 'Cancel');
    expect(done, isTrue);
    expect(cancelled, isNull);
  });
}
