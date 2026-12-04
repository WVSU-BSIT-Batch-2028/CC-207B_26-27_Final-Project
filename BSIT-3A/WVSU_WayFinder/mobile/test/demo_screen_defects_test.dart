import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wvsu_wayfinder/core/mode.dart';
import 'package:wvsu_wayfinder/wf/app.dart';
import 'package:wvsu_wayfinder/wf/core.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('demo manual class rejects an unparsed time instead of saving it', (t) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final data = await t.runAsync(WFData.load);
    final state = WFState(data!, mode: AppMode.demo, prefs: prefs);
    await t.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(WFApp(state: state, initial: '/manual'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).at(0), 'CIT 215 Security');
    await t.enterText(find.byType(TextField).at(1), 'soon');
    await t.enterText(find.byType(TextField).at(2), '8:30 AM');
    await t.enterText(find.byType(TextField).at(3), 'ICT 306');
    await t.ensureVisible(find.text('Save class'));
    await t.tap(find.text('Save class'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.textContaining('Enter a subject and room'), findsOneWidget);
  });

  testWidgets('demo review counts the real subjects and rejects an unparsed edited time', (t) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final data = await t.runAsync(WFData.load);
    final state = WFState(data!, mode: AppMode.demo, prefs: prefs);
    final subjects = state.draftOf();
    state.openSubj = [0];
    await t.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(WFApp(state: state, initial: '/scan/review'));
    await t.pumpAndSettle();
    expect(find.textContaining('${subjects.length} ${subjects.length == 1 ? 'subject' : 'subjects'},'), findsOneWidget);
    expect(find.textContaining('7 subjects,'), subjects.length == 7 ? findsOneWidget : findsNothing);

    final first = subjects.first;
    final day = state.data.day(first.m.first.day);
    await t.tap(find.byTooltip('Edit ${first.code} $day'));
    await t.pumpAndSettle();
    final times = find.byType(TextField);
    await t.enterText(times.at(1), 'soon');
    await t.ensureVisible(find.text('Save meeting'));
    await t.tap(find.text('Save meeting'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.textContaining('Use times like 7:00 AM'), findsOneWidget);
  });

  testWidgets('demo reminder switch is remembered and opening notifications marks them read', (t) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final data = await t.runAsync(WFData.load);
    final state = WFState(data!, mode: AppMode.demo, prefs: prefs);
    await t.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(WFApp(state: state, initial: '/notifications'));
    await t.pumpAndSettle();
    expect(state.notes.any((n) => !n.read), isFalse);
    expect(state.notificationsWanted, isFalse);
    await t.ensureVisible(find.byType(Switch));
    await t.pumpAndSettle();
    await t.tap(find.byType(Switch));
    await t.pumpAndSettle();
    expect(state.notificationsWanted, isTrue);
    expect(prefs.getBool('wf-reminders-v1-guest'), isTrue);
    expect(find.text('15 min before each class'), findsOneWidget);
  });
}
