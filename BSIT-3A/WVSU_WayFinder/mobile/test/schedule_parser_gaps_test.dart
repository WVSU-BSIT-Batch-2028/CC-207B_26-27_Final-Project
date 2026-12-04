import 'package:flutter_test/flutter_test.dart';
import 'package:wvsu_wayfinder/data/schedule_import.dart';

List<int> _days(String days) => parseScheduleText('CC 207 Programming | $days | 08:00-09:00')
    .sessions
    .map((c) => c.weekday)
    .toList();

void main() {
  test('compact and spelled-out weekday codes are read as days', () {
    expect(_days('MTH'), [1, 4]);
    expect(_days('TF'), [2, 5]);
    expect(_days('MTHF'), [1, 4, 5]);
    expect(_days('MWTH'), [1, 3, 4]);
    expect(_days('WTH'), [3, 4]);
    expect(_days('MW'), [1, 3]);
    expect(_days('Monday and Wednesday'), [1, 3]);
    expect(_days('Tuesday and Thursday'), [2, 4]);
  });

  test('course codes that look like day codes are not read as days', () {
    final sta = parseScheduleText('STS 101 Statistics | MW | 08:00-09:00').sessions;
    expect(sta.map((c) => c.subject), everyElement(startsWith('STS 101')));
    expect(sta.map((c) => c.weekday), [1, 3]);
    final mmw = parseScheduleText('MMW 101 Math in the Modern World | MW | 08:00-09:00').sessions;
    expect(mmw.map((c) => c.weekday), [1, 3]);
    final tcw = parseScheduleText('TCW 101 Purposive Communication | TTH | 08:00-09:00').sessions;
    expect(tcw.map((c) => c.weekday), [2, 4]);
  });

  test('a noon-crossing range without AM/PM is read as afternoon', () {
    final session = parseScheduleText('CC 207 Programming | MW | 11:30-1:00').sessions;
    expect(session, hasLength(2));
    expect(session.map((c) => c.start), everyElement('11:30'));
    expect(session.map((c) => c.end), everyElement('13:00'));
    final afternoon = parseScheduleText('CC 207 Programming | MW | 12:00-1:30').sessions;
    expect(afternoon, hasLength(2));
    expect(afternoon.map((c) => c.start), everyElement('12:00'));
    expect(afternoon.map((c) => c.end), everyElement('13:30'));
  });

  test('an impossible range without AM/PM is still rejected', () {
    expect(parseScheduleText('CC 207 Programming | MW | 9:00-8:00').sessions, isEmpty);
  });
}
