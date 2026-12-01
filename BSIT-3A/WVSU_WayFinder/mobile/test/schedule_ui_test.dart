import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wvsu_wayfinder/core/mode.dart';
import 'package:wvsu_wayfinder/wf/app.dart';
import 'package:wvsu_wayfinder/wf/core.dart';
import 'wf_smoke_test.dart' show loadFonts;

void main() {
  setUpAll(loadFonts);
  for (final week in [false, true]) {
    testWidgets('reference schedule ${week ? 'Week' : 'Today'}', (t) async {
      final data = await t.runAsync(WFData.load);
      final state = WFState(data!, mode: AppMode.demo);
      final boundary = GlobalKey();
      await t.binding.setSurfaceSize(const Size(390, 1200));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(RepaintBoundary(key: boundary, child: WFApp(state: state, initial: week ? '/schedule?view=week&day=3' : '/schedule?view=today')));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await t.pumpAndSettle();
      expect(find.text('My schedule'), findsOneWidget);
      expect(find.textContaining('4 classes,'), findsOneWidget);
      expect(t.takeException(), isNull);
      if (const bool.fromEnvironment('SCHEDULE_SCREENSHOTS')) {
        await t.runAsync(() async {
          final image = await (boundary.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('/tmp/wf-schedule-${week ? 'week' : 'today'}.png').writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
      await t.pumpWidget(const SizedBox());
    });
  }
  testWidgets('narrow schedule supports short meetings and Sunday selection', (t) async {
    final data = await t.runAsync(WFData.load);
    final state = WFState(data!, mode: AppMode.live);
    state.saved = [Subject('CIT 213', 'Programming', null, [Meeting(7, '9 AM', '9:30 AM', 'ICT 306')]), Subject('BIO 257', 'Biology', null, [Meeting(7, '9 AM', '10 AM', 'RH 201')])];
    await t.binding.setSurfaceSize(const Size(320, 760));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(WFApp(state: state, initial: '/schedule?view=week&day=7'));
    await t.pumpAndSettle();
    expect(find.text('Sun'), findsOneWidget);
    expect(find.textContaining('2 classes,'), findsOneWidget);
    expect(find.textContaining('Some classes overlap'), findsOneWidget);
    expect(find.text('Programming'), findsOneWidget);
    expect(find.text('Biology'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
}
