import 'package:clinch_owner/data/api.dart';
import 'package:clinch_owner/data/owner_controller.dart';
import 'package:clinch_owner/ui/owner_app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _JobController extends OwnerController {
  _JobController() : super(Api('http://127.0.0.1'));

  bool? savedOpen;

  @override
  Future<bool> run(Future<void> Function() action, {bool quiet = false}) async {
    await action();
    return true;
  }

  @override
  Future<void> updateJob(Map<String, dynamic> job, String title, String type,
      String description, bool open) async {
    savedOpen = open;
  }
}

void main() {
  testWidgets(
      'closing and saving a job keeps text controllers alive through '
      'the dialog transition', (tester) async {
    final controller = _JobController();
    addTearDown(() {
      controller.dispose();
      controller.api.dispose();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => jobDialog(context, controller, {
                'id': 'job-1',
                'title': 'Barista',
                'type': 'Part time',
                'description': 'Welcome guests.',
                'open': true,
                'version': 1,
              }),
              child: const Text('Edit job'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Edit job'));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(SwitchListTile));
    await tester.pump();
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();

    expect(controller.savedOpen, isFalse);
    expect(tester.takeException(), isNull);
  });
}
