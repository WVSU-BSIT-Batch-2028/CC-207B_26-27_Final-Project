import '../core.dart';

({String text, List<(String, String, bool)> actions, String src, String? time, String? room}) demoAnswer(WFState s, String q) {
  final sch = s.saved;
  if (sch == null) return (text: 'I can answer that once your timetable is saved.', actions: [('Scan timetable', '/scan', true)], src: '', time: null, room: null);
  if (RegExp('registrar', caseSensitive: false).hasMatch(q)) return (text: 'The Registrar’s Office is on Floor 1 of the Administration Building.', actions: [('Show on map', '/map/place/administration?office=registrar&from=ask', true), ('Open in Directory', '/directory/office/registrar', false)], src: 'From the campus directory', time: null, room: null);
  if (RegExp('monday', caseSensitive: false).hasMatch(q)) {
    final items = [for (final x in sch) for (final m in x.m) if (m.day == 1) '${x.code} · ${range(m.start, m.end)} · ${m.room}'], rooms = {for (final x in sch) for (final m in x.m) if (m.day == 1) m.room}.toList();
    return (text: 'On Monday you’re in ${rooms.length > 1 ? '${rooms.sublist(0, rooms.length - 1).join(', ')} and ${rooms.last}' : rooms.join()}:\n${items.join('\n')}', actions: [('Open Monday', '/schedule?view=week&day=1', true)], src: 'From your saved schedule', time: null, room: null);
  }
  final cit = sch.where((x) => x.code == 'CIT 213').firstOrNull ?? sch[1], m = cit.m.length > 1 ? cit.m[1] : cit.m.first;
  return (text: 'Your Wednesday CIT 213 class is ${range(m.start, m.end)} in ${m.room}, CICT Building.\nThe building is confirmed, but ${m.room}’s exact spot isn’t mapped yet, so the map opens on the CICT Building.',
    actions: [('Open CICT Building on map', '/map/place/cict-building?room=${enc(m.room)}&from=ask', true), ('View Wednesday meeting', '/class/CIT%20213/1', false)], src: 'From your saved schedule · CIT 213, Wednesday', time: range(m.start, m.end), room: m.room);
}
