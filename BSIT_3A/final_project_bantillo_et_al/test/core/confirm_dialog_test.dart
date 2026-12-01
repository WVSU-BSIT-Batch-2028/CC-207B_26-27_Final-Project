import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:orange150_rental/core/widgets/confirm_dialog.dart';

void main() {
  Future<bool?> run(WidgetTester tester, Finder tap) async {
    bool? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showConfirmDialog(
              context,
              title: 'Are you sure you want to cancel this booking?',
              message: 'This action cannot be undone.',
              cancelLabel: 'Keep booking',
              confirmLabel: 'Cancel booking',
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(tap);
    await tester.pumpAndSettle();
    return result;
  }

  testWidgets('confirm returns true', (tester) async {
    expect(await run(tester, find.text('Cancel booking')), isTrue);
  });

  testWidgets('keep and the X return false', (tester) async {
    expect(await run(tester, find.text('Keep booking')), isFalse);
    expect(await run(tester, find.byTooltip('Close')), isFalse);
  });
}
