import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wvsu_wayfinder/core/mode.dart';
import 'package:wvsu_wayfinder/data/schedule.dart';
import 'package:wvsu_wayfinder/wf/core.dart';

ClassSession meeting(String id, String code, {int day = 1}) => ClassSession(
  id: id, subject: '$code Description', weekday: day, start: '09:00', end: '10:00', roomCodeRaw: 'ICT 306');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('uploaded class edits persist with the room changed only for the selected meeting', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final data = await WFData.load();
    final state = WFState(data, mode: AppMode.live, prefs: prefs);
    await state.importScheduleClasses([meeting('one', 'CIT 213'), meeting('two', 'CIT 213', day: 3)]);
    await state.editClassDetails(state.saved!.single, 1, 'New description', 'QH 1', newCode: 'CIT 214');
    final restored = WFState(data, mode: AppMode.live, prefs: prefs);
    final course = restored.saved!.single;
    expect(course.code, 'CIT 214');
    expect(course.title, 'New description');
    expect(course.m.map((m) => m.room), ['ICT 306', 'QH 1']);
  });
  test('additional uploads append; replacement replaces; invalid replacement preserves the timetable', () async {
    final data = await WFData.load();
    final state = WFState(data, mode: AppMode.live);
    await state.importScheduleClasses([meeting('one', 'CIT 213')]);
    await state.importScheduleClasses([meeting('two', 'CIT 214')]);
    expect(state.saved, hasLength(2));
    await expectLater(state.importScheduleClasses([], replace: true), throwsStateError);
    expect(state.saved, hasLength(2));
    await state.importScheduleClasses([meeting('three', 'CIT 215')], replace: true);
    expect(state.saved!.single.code, 'CIT 215');
  });
}
