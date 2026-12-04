import '../core.dart';

List<Subject> sampleSchedule(WFData data) =>
    [for (final row in data.schedule) Subject.from(row as Map)];

/// The existing demonstration moves CIT 251 to QH 1.
Note? sampleReminder(WFState state) {
  final reminder = state.data.reminder;
  final subject = state.saved?.where((item) => item.code == reminder['code']).firstOrNull;
  final index = reminder['meeting'] as int;
  final meeting = subject?.m.elementAtOrNull(index);
  if (subject == null || meeting == null) return null;

  state.moved ??= (code: subject.code, mi: index, from: meeting.room, to: reminder['room'] as String);
  meeting.room = state.moved!.to;
  final building = state.data.catalog.buildingFor(meeting.room);
  final name = state.data.places[building]?['name'] ?? '';
  return Note(
    'remind', 'class', fmtMin(reminder['at'] as int),
    '${subject.code} in 15 min', 'Moved to ${meeting.room}, $name.',
    map: '/map/route?from=${reminder['from']}&to=$building&room=${enc(meeting.room)}',
    cls: '/class/${enc(subject.code)}/$index',
    room: meeting.room,
    professor: meeting.professor,
  );
}
