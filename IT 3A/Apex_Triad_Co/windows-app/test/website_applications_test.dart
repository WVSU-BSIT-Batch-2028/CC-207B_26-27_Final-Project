import 'package:clinch_owner/data/api.dart';
import 'package:clinch_owner/data/owner_controller.dart';
import 'package:clinch_owner/ui/owner_app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Workspace shows website applicant details', (tester) async {
    final controller = OwnerController(Api('http://127.0.0.1'))
      ..snapshot = {
        'user': {'name': 'Owner', 'email': 'owner@example.test'},
        'jobs': [
          {'id': 'job-1', 'title': 'Barista'}
        ],
        'applications': [
          {
            'id': 'job-1_firebase-customer-1',
            'jobId': 'job-1',
            'customerId': 'firebase-customer-1',
            'customerName': 'Avery Stone',
            'message': 'I would love to help the Clinch team.',
            'status': 'received',
            'createdAt': '2026-12-01T10:00:00.000Z',
            'source': 'website'
          }
        ]
      };
    addTearDown(() {
      controller.dispose();
      controller.api.dispose();
    });

    await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: Workspace(c: controller))));
    await tester.scrollUntilVisible(find.text('Avery Stone'), 300,
        scrollable: find.byType(Scrollable).first);

    expect(find.text('RECRUITMENT APPLICATIONS'), findsOneWidget);
    expect(find.text('Avery Stone'), findsOneWidget);
    expect(find.text('Applying for Barista'), findsOneWidget);
    expect(find.text('I would love to help the Clinch team.'), findsOneWidget);
    expect(find.text('received'), findsOneWidget);
  });
}
