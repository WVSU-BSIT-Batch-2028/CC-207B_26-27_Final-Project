import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:orange150_rental/core/widgets/shop_modal.dart';

void main() {
  Future<void> openAt(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Navigator(
          pages: const [
            MaterialPage(child: Text('home')),
            ShopModalPage<void>(
              key: ValueKey('m'),
              child: Scaffold(
                appBar: ShopModalHeader(title: 'Record Payments'),
                body: Text('form'),
              ),
            ),
          ],
          onDidRemovePage: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('wide windows show the screen as a dialog', (tester) async {
    await openAt(tester, const Size(1200, 900));
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('Record Payments'), findsOneWidget);
  });

  testWidgets('phones show it as a full page', (tester) async {
    await openAt(tester, const Size(390, 800));
    expect(find.byType(Dialog), findsNothing);
    expect(find.text('form'), findsOneWidget);
  });
}
