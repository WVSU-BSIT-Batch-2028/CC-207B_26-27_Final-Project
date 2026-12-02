// WayFinder redesign core (design source: ~/Downloads/WayFinder-SVGs, made from the clickable prototype).
// Tokens match src/wf/app.css in the web app; data comes from assets/wf/wayfinder.json (the prototype's data.js,
// campus.js, buildings.js and floors.js).
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'map_catalog.dart';
import '../core/mode.dart';
import '../core/time.dart' show appClock, toMinutes;
import '../data/schedule.dart' show ClassSession;
import '../data/class_notifications.dart';
import '../data/schedule_documents.dart' show ScheduleDocument;
import 'live/student_timetable.dart';
import '../data/campus.dart' show CampusPaths, shortestPath;
import '../data/faculty_repository.dart';
import '../data/processes_repository.dart';
import 'demo/schedule.dart';
import 'live/student_auth.dart';
import 'live/reminder_backend.dart' show liveReminderBackend;
import 'red_walkways.dart';
import 'services.dart';

/* ---------- tokens ---------- */
class C {
  static const gold = Color(0xFFF3B53A), goldSoft = Color(0xFFFCEBC4), goldDeep = Color(0xFFB87900), goldLine = Color(0xFFE9B24A);
  static const navy = Color(0xFF132D6B), navy2 = Color(0xFF1B3C8A), blue = Color(0xFF2E6FB8), sky = Color(0xFF3F8FD2), blueSoft = Color(0xFFE6EEF9);
  static const cream = Color(0xFFFFFBF3), paper = Colors.white, sand = Color(0xFFF5EDDC), line = Color(0xFFE6DCC8), line2 = Color(0xFFD5C8AE);
  static const ink = Color(0xFF132D6B), body = Color(0xFF3B4760), muted = Color(0xFF5A6476), google = Color(0xFF131314);
  static const ok = Color(0xFF13703F), okSoft = Color(0xFFE2F3E8), warn = Color(0xFF7A4E00), warnSoft = Color(0xFFFFF1D2), err = Color(0xFFA3261C);
  static const night = Color(0xFF0C1C47), mapBg = Color(0xFFF2EADB), home2 = Color(0xFFFBF8F1);
}

class T {
  static const display = 'Signika', ui = 'Fira Sans';
  static TextStyle h1([double size = 30]) => TextStyle(fontFamily: display, fontWeight: FontWeight.w600, fontSize: size, height: 1.1, color: C.ink, letterSpacing: -0.3);
  static const h2 = TextStyle(fontFamily: display, fontWeight: FontWeight.w600, fontSize: 21, height: 1.2, color: C.ink);
  static const h3 = TextStyle(fontFamily: ui, fontWeight: FontWeight.w700, fontSize: 16, height: 1.3, color: C.ink);
  static const body = TextStyle(fontFamily: ui, fontSize: 16, height: 1.5, color: C.body);
  static const small = TextStyle(fontFamily: ui, fontSize: 14, height: 1.45, color: C.muted);
  static const label = TextStyle(fontFamily: ui, fontSize: 13, fontWeight: FontWeight.w700, color: C.muted);
  static TextStyle room([double size = 34]) => TextStyle(fontFamily: display, fontWeight: FontWeight.w700, fontSize: size, height: 1, color: C.navy, letterSpacing: -0.3);
  static const eyebrow = TextStyle(fontFamily: ui, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.4, color: C.blue);
}

ThemeData wfTheme() => ThemeData(
      useMaterial3: true,
      fontFamily: T.ui,
      scaffoldBackgroundColor: C.cream,
      colorScheme: ColorScheme.fromSeed(seedColor: C.navy2, primary: C.navy2, secondary: C.gold, surface: C.cream),
      textSelectionTheme: const TextSelectionThemeData(cursorColor: C.navy2),
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      }),
    );

/* ---------- data ---------- */
class WFData {
  WFData(this.wf, this.campus, [Map? mapCatalog, this.redWalkways = const {}, this.mapLabels = const {}]) : catalog = MapCatalog(mapCatalog ?? {});
  final Map<String, dynamic> redWalkways;
  final Map<String, dynamic> mapLabels;
  ({String full, String short, String category, int rank}) mapLabelFor(String name) {
    final label = mapLabels[name] as Map?;
    return (
      full: label?['full'] as String? ?? name,
      short: label?['short'] as String? ?? name,
      category: label?['cat'] as String? ?? 'service',
      rank: label?['rank'] as int? ?? 1,
    );
  }
  late final previewGraph = CampusPaths.fromFixture(redWalkways);
  Map get previewAccess => redWalkways['access'] as Map? ?? const {};
  late final mappedWalkways = RedWalkways(previewGraph, previewAccess);
  final Map<String, dynamic> wf;
  final Map<String, dynamic> campus;
  final MapCatalog catalog;
  late final List<CampusShape> shapes = [for (final s in campus['shapes'] as List) CampusShape.fromJson(s as Map<String, dynamic>)];

  Map<String, dynamic> get places => wf['places'] as Map<String, dynamic>;
  Map<String, dynamic> get offices => wf['offices'] as Map<String, dynamic>;
  Map<String, dynamic> get processes => wf['processes'] as Map<String, dynamic>;
  Map<String, dynamic> get routes => wf['routes'] as Map<String, dynamic>;
  List get schedule => wf['schedule'] as List;
  List get starts => wf['starts'] as List;
  List<String> get labelled => (wf['labelled'] as List).cast<String>();
  int get todayDay => wf['today']['day'] as int;
  int get todayMinutes => wf['today']['minutes'] as int;
  Map<String, dynamic> get reminder => wf['reminderDemo'] as Map<String, dynamic>;
  String day(int d) => (wf['days'] as List)[d] as String;

  CampusShape? shapeBy(String? name) {
    if (name == null) return null;
    for (final s in shapes) { if (!s.line && s.name == name) return s; }
    return null;
  }

  String? placeByShape(String name) { for (final e in places.entries) { if (e.value['shape'] == name) return e.key; } return null; }
  String where(Map o) => '${(places[o['place']] as Map?)?['name'] ?? 'Campus'} · ${o['floor'] != null ? 'Floor ${o['floor']}' : 'floor not confirmed'}';
  Map? roomOf(Map pl, String? key) { final r = resolveRoom(pl, key); return r?['rect'] != null ? r : null; }
  Map? routeFor(String? from, String? to) {
    if (from == to) return null;
    final start = previewAccess[from] as Map?, end = previewAccess[to] as Map?;
    final first = start?['nodeId'] as String?, last = end?['nodeId'] as String?;
    if (first == null || last == null) return null;
    final route = shortestPath(previewGraph, first, last);
    if (route == null) return null;
    return {'from': from, 'to': to, 'fromLabel': start!['name'], 'toLabel': end!['name'],
      'toShort': end['name'], 'pts': [for (final (x, y) in route.points) [x, y]],
      'zigzag': from == 'cict-building', 'verified': false, 'meters': route.meters, 'minutes': route.minutes,
      if (from == 'cict-building' && to == 'quezon-hall') 'room': 'QH 1'};
  }

  static Future<WFData> load([AssetBundle? bundle]) async {
    final source = bundle ?? rootBundle;
    final j = jsonDecode(await source.loadString('assets/wf/wayfinder.json')) as Map<String, dynamic>;
    final red = jsonDecode(await source.loadString('assets/wf/red-walkways.json')) as Map<String, dynamic>;
    final catalog = jsonDecode(await source.loadString('assets/wf/map-catalog.json')) as Map;
    final labels = jsonDecode(await source.loadString('assets/wf/map-labels.json')) as Map<String, dynamic>;
    final wf = j['WF'] as Map<String, dynamic>, places = wf['places'] as Map<String, dynamic>;
    // Same merge as the prototype: building photos and blueprints, then checked floor plans and their rooms.
    for (final b in j['BUILDINGS'] as List) {
      final pl = places.putIfAbsent(b['id'], () => {'name': b['name'], 'shape': b['shape'], 'kind': 'Building', 'floors': [], 'about': null, 'entrance': 'none', 'rooms': {}}) as Map;
      pl['photo'] = b['photo']; pl['blueprints'] = b['blueprints']; if (b['note'] != null) pl['note'] = b['note'];
    }
    MapCatalog(catalog).merge(places, j['FLOORS'] as Map);
    for (final shape in j['CAMPUS']['shapes'] as List) {
      final name = shape['name'] as String;
      if (shape['line'] == true || places.values.any((p) => p['shape'] == name)) continue;
      places['outline-${normalizePlace(name)}'] = {'name': name == 'Parking Lot' ? 'Parking Lot 1' : name,
        'aka': name == 'Parking Lot' ? ['Parking Lot'] : [], 'shape': name, 'kind': 'Campus place',
        'floors': [], 'entrance': 'none', 'rooms': {}};
    }
    if (places['rotc-alumni'] case Map rotc) rotc['aka'] = ['Alumni Office'];
    for (final gate in ['Main', 'Second', 'Back']) {
      for (final direction in ['Entrance', 'Exit']) {
        final place = places['outline-${normalizePlace('$direction $gate Gate')}'] as Map;
        place['aka'] = ['$gate Gate ${direction.toLowerCase()}'];
      }
    }
    final mainGate = places['outline-entrancemaingate'] as Map;
    mainGate['dbId'] = 'landmark-entrance-main-gate';
    (mainGate['aka'] as List).add('Main Gate');
    for (final (id, name) in [('research-and-development-center', 'Research and Development Center'), ('college-of-law-old', 'WVSU COL (Old Building)')]) {
      places[id] = {'name': name, 'kind': 'Campus place', 'floors': [], 'entrance': 'none', 'rooms': {},
        'note': 'Location pending confirmation against the outline inventory.'};
    }
    (places['com-annex1']['aka'] as List).add('College of Medicine (Annex 1)');
    (places['com-annex3']['aka'] as List).add('College of Medicine (Annex 3)');
    (wf['officeRooms'] as Map).forEach((oid, key) {
      final o = wf['offices'][oid], pl = o == null ? null : places[o['place']] as Map?, r = resolveRoom(pl, key as String);
      if (r != null) { o['room'] = r['id']; o['floor'] = r['floor']; }
    });
    return WFData(wf, j['CAMPUS'] as Map<String, dynamic>, catalog, red, labels);
  }
}

/// A campus outline from the team's MapTiler dataset. Paths are straight segments (M/L/Z).
class CampusShape {
  CampusShape(this.name, this.line, this.d, this.cx, this.cy);
  final String name; final bool line; final String d; final double cx, cy;
  late final List<Offset> pts = parsePoints(d);
  late final Path path = toPath(d);
  factory CampusShape.fromJson(Map<String, dynamic> j) => CampusShape(j['name'] as String, j['line'] == true, j['d'] as String, (j['cx'] as num).toDouble(), (j['cy'] as num).toDouble());
  static List<Offset> parsePoints(String d) {
    final n = RegExp(r'-?\d+(\.\d+)?').allMatches(d).map((m) => double.parse(m.group(0)!)).toList();
    return [for (var i = 0; i + 1 < n.length; i += 2) Offset(n[i], n[i + 1])];
  }
  static Path toPath(String d) {
    final p = Path(); final tok = RegExp(r'([MLZ])|(-?\d+(?:\.\d+)?)').allMatches(d).map((m) => m.group(0)!).toList();
    var i = 0, cmd = 'M';
    while (i < tok.length) {
      final t = tok[i];
      if (t == 'M' || t == 'L') { cmd = t; i++; continue; }
      if (t == 'Z') { p.close(); i++; continue; }
      final x = double.parse(tok[i]), y = double.parse(tok[i + 1]); i += 2;
      if (cmd == 'M') { p.moveTo(x, y); cmd = 'L'; } else { p.lineTo(x, y); }
    }
    return p;
  }
}

/* ---------- formatting ---------- */
int? tryParseClassMinutes(String raw) {
  final normalized = raw.trim().toUpperCase().replaceAll('.', '');
  final m = RegExp(r'^(\d{1,2})(?::(\d{2}))?\s*(AM|PM)?$').firstMatch(normalized);
  if (m == null) return null;
  var hour = int.parse(m.group(1)!);
  final minute = m.group(2) == null ? 0 : int.parse(m.group(2)!);
  final period = m.group(3);
  if (minute < 0 || minute > 59) return null;
  if (period != null) {
    if (hour < 1 || hour > 12) return null;
    if (period == 'AM' && hour == 12) hour = 0;
    if (period == 'PM' && hour != 12) hour += 12;
  } else {
    if (hour < 0 || hour > 23) return null;
  }
  return hour * 60 + minute;
}
String format24h(int minutes) =>
    '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';
int mins(String t) {
  final parsed = tryParseClassMinutes(t);
  if (parsed != null) return parsed;
  final parts = t.split(' '), hm = parts[0].split(':'); var h = int.parse(hm[0]); final m = hm.length > 1 ? int.parse(hm[1]) : 0;
  if (parts.length > 1 && parts[1] == 'PM' && h != 12) h += 12;
  if (parts.length > 1 && parts[1] == 'AM' && h == 12) h = 0;
  return h * 60 + m;
}
String range(String a, String b) { final x = a.split(' '), y = b.split(' '); return x.length > 1 && y.length > 1 && x[1] == y[1] ? '${x[0]}–${y[0]} ${y[1]}' : '$a–$b'; }
String fmtMin(int m) { var h = (m ~/ 60) % 24; final mm = m % 60, ap = h >= 12 ? 'PM' : 'AM'; h = h % 12 == 0 ? 12 : h % 12; return '$h${mm > 0 ? ':${mm.toString().padLeft(2, '0')}' : ''} $ap'; }
String fmtShort(int m) { var h = m ~/ 60; final mm = m % 60; h = h % 12 == 0 ? 12 : h % 12; return mm > 0 ? '$h:${mm.toString().padLeft(2, '0')}' : '$h'; }
String enc(String s) => Uri.encodeComponent(s);

/* ---------- schedule ---------- */
class Meeting {
  Meeting(this.day, this.start, this.end, this.room, {this.professor, this.id, this.roomPlaceId});
  int day;
  String start, end, room;
  String? professor;
  final String? id;
  final String? roomPlaceId;
  List toJson() => [day, start, end, room, if (professor != null || id != null || roomPlaceId != null) professor,
    if (id != null || roomPlaceId != null) id, if (roomPlaceId != null) roomPlaceId];
  static Meeting from(List m) => Meeting(
    m[0] as int, m[1] as String, m[2] as String, m[3] as String,
    professor: m.length > 4 ? m[4] as String? : null,
    id: m.length > 5 ? m[5] as String? : null,
    roomPlaceId: m.length > 6 ? m[6] as String? : null,
  );
  Meeting copy() => Meeting(day, start, end, room, professor: professor, id: id, roomPlaceId: roomPlaceId);
}
class Subject { Subject(this.code, this.title, this.row, this.m); final String code, title; final num? row; final List<Meeting> m;
  Map toJson() => {'code': code, 'title': title, 'row': row, 'm': [for (final x in m) x.toJson()]};
  static Subject from(Map j) => Subject(j['code'] as String, j['title'] as String, j['row'] as num?, sortSubjectMeetings([for (final x in j['m'] as List) Meeting.from(x as List)]));
  Subject copy() => Subject(code, title, row, [for (final x in m) x.copy()]); }

List<Meeting> sortSubjectMeetings(List<Meeting> meetings) {
  int startMinutes(Meeting m) {
    try { return mins(m.start); } catch (_) { return 0; }
  }
  meetings.sort((a, b) {
    final dayDiff = a.day.compareTo(b.day);
    return dayDiff != 0 ? dayDiff : startMinutes(a).compareTo(startMinutes(b));
  });
  return meetings;
}
class Item { Item(this.x, this.si, this.mi, this.m); final Subject x; final int si, mi; final Meeting m; }
typedef LiveReminderAlert = ({String key, Item item, int minutesUntil, bool inProgress, int minutesLeft});

({int weekday, int minutes}) campusScheduleClock([DateTime? instant]) {
  final manila = (instant ?? appClock()).toUtc().add(const Duration(hours: 8));
  return (weekday: manila.weekday, minutes: manila.hour * 60 + manila.minute);
}

class Profile {
  Profile({this.role = 'student', this.first = '', this.mi = '', this.last = '', this.id = '', this.college = '', this.program = '', this.year = '', this.section = '', this.campus = '', this.consent = false});
  String role, first, mi, last, id, college, program, year, section, campus; bool consent;
  Map toJson() => {'role': role, 'first': first, 'mi': mi, 'last': last, 'id': id, 'college': college, 'program': program, 'year': year, 'section': section, 'campus': campus, 'consent': consent};
  static Profile from(Map j) => Profile(role: j['role'] ?? 'student', first: j['first'] ?? '', mi: j['mi'] ?? '', last: j['last'] ?? '', id: j['id'] ?? '', college: j['college'] ?? '', program: j['program'] ?? '', year: j['year'] ?? '', section: j['section'] ?? '', campus: j['campus'] ?? '', consent: j['consent'] == true);
  Profile copy() => from(toJson());
  String get name => [first, mi.isNotEmpty ? (mi.endsWith('.') ? mi : '$mi.') : '', last].where((s) => s.isNotEmpty).join(' ');
  String get initials { final a = first.trim(), b = last.trim(); final s = '${a.isNotEmpty ? a[0] : ''}${b.isNotEmpty ? b[0] : ''}'.toUpperCase(); return s.isEmpty ? '?' : s; }
  String get line => [program, year.isNotEmpty ? '$year year' : '', section.isNotEmpty ? 'Section $section' : ''].where((s) => s.isNotEmpty).join(', ');
}

/// Copies only display profile fields; authentication secrets never enter UI state.
Profile profileFromAccount(Map<String, dynamic> metadata, [Map details = const {}]) {
  String read(List<String> keys) {
    for (final source in [details, metadata]) {
      for (final key in keys) {
        final value = source[key];
        if (value is String && value.trim().isNotEmpty) return value.trim();
        if (value is num) return value.toString();
      }
    }
    return '';
  }
  final first = read(['first', 'first_name', 'given_name']);
  final role = read(['role']);
  return Profile(
    first: first.isEmpty ? read(['full_name', 'name', 'display_name']) : first,
    last: read(['last', 'last_name', 'family_name']),
    mi: read(['mi', 'middle_initial', 'middle_name']),
    id: details['id'] is String ? details['id'] as String : read(['student_number', 'student_id', 'employee_number']),
    role: ['student', 'faculty', 'staff'].contains(role) ? role : 'student',
    college: read(['college', 'college_id']), program: read(['program', 'course']),
    year: read(['year', 'year_level']), section: read(['section']),
    campus: read(['campus']), consent: details['consent'] == true,
  );
}

class Note { Note(this.id, this.kind, this.at, this.title, this.body, {this.map, this.cls, this.room, this.professor, this.read = false}); final String id, kind, at, title, body; final String? map, cls, room, professor; bool read;
  Map toJson() => {'id': id, 'kind': kind, 'at': at, 'title': title, 'body': body, 'map': map, 'cls': cls, 'room': room, if (professor != null) 'professor': professor, 'read': read};
  static Note from(Map j) => Note(j['id'], j['kind'], j['at'], j['title'], j['body'], map: j['map'], cls: j['cls'], room: j['room'], professor: j['professor'] as String?, read: j['read'] == true); }

class Start { Start(this.kind, this.label, {this.id, this.shape, this.pt}); final String kind, label; final String? id, shape; final Offset? pt;
  Map toJson() => {'kind': kind, 'label': label, 'id': id, 'shape': shape, 'pt': pt == null ? null : [pt!.dx, pt!.dy]};
  static Start from(Map j) => Start(j['kind'], j['label'], id: j['id'], shape: j['shape'], pt: j['pt'] == null ? null : Offset((j['pt'][0] as num).toDouble(), (j['pt'][1] as num).toDouble())); }

/* ---------- app state (persisted on the device) ---------- */
class WFState extends ChangeNotifier {
  WFState(this.data, {this.mode = appMode, SharedPreferences? prefs, FacultyRepository? facultyRepository, WayFinderServices? liveServices, ProcessesRepository? processesRepository, this.timetable, this.studentAuth, ClassNotifications? notifications})
      : _prefs = prefs {
    this.notifications = notifications ?? ClassNotifications(backend: liveReminderBackend());
    services = !demo && liveServices != null ? liveServices : servicesFor(mode);
    faculty = facultyRepository ?? services.faculty;
    processes = processesRepository ?? services.processes;
    now = data.todayMinutes;
    weekDay = todayDay;
    _restore();
    if (!demo) {
      syncAccountProfile();
      studentAuth?.addListener(_studentAuthChanged);
    }
  }
  final WFData data; final SharedPreferences? _prefs;
  final AppMode mode;
  final StudentTimetable? timetable;
  late final ClassNotifications notifications;
  bool notificationsWanted = false;
  String get _reminderKey => 'wf-reminders-v1-${timetable?.userId ?? "guest"}';

  bool get needsProfileSetup {
    final p = profile;
    return p == null || p.first.trim().isEmpty || p.last.trim().isEmpty || p.id.trim().isEmpty ||
        p.college.isEmpty || p.campus.isEmpty || !p.consent ||
        (p.role == 'student' && (p.program.isEmpty || p.year.isEmpty || p.section.trim().isEmpty));
  }

  String? _profileOwner;
  bool _disposed = false;
  final Set<String> _seenLiveAlerts = <String>{};

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  void syncAccountProfile() {
    final account = timetable;
    if (account == null) return;
    final owner = account.userId;
    final changed = _profileOwner != owner;
    if (changed) {
      profileDraft = null;
      saved = null;
      draft = null;
      lastEdit = null;
      openSubj = [];
      notes = [];
      moved = null;
      toast = null;
      _seenLiveAlerts.clear();
      notificationsWanted = _prefs?.getBool(_reminderKey) ?? false;
      // Only cancel when a previous owner's schedule was loaded. On cold start the
      // timetable is not loaded yet, so syncing now would cancel valid alarms.
      if (_profileOwner != null || owner == null) unawaited(syncClassReminders());
    }
    _profileOwner = owner;
    signed = owner != null;
    if (owner == null) {
      profile = null;
      return;
    }
    final metadata = account.profileDetails;
    final nested = metadata['wayfinder_profile'];
    final local = _prefs?.getString('wf-profile-v1-$owner');
    Map details = {};
    if (local != null) {
      try { details = jsonDecode(local) as Map; } catch (_) { /* Ignore invalid cache. */ }
    }
    if (nested is Map) details = {...details, ...nested};
    final next = profileFromAccount(metadata, details);
    if (changed || jsonEncode(profile?.toJson()) != jsonEncode(next.toJson())) {
      profile = next;
      profileDraft = null;
    }
  }

  Future<void> saveProfile(Profile value) async {
    final account = timetable;
    final owner = account?.userId;
    if (account != null) {
      if (owner == null) throw StateError('Sign in to save your profile.');
      await account.saveProfileDetails(Map<String, dynamic>.from(value.toJson()));
      if (_disposed) return;
      if (account.userId != owner) throw StateError('Your account changed. Open settings again.');
      await _prefs?.setString('wf-profile-v1-$owner', jsonEncode(value.toJson()));
    }
    if (_disposed) return;
    if (account != null && account.userId != owner) throw StateError('Your account changed.');
    update(() { profile = value.copy(); profileDraft = null; });
  }

  String _notificationTime(String value) {
    final minutes = mins(value);
    return '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';
  }

  List<ClassSession> get notificationClasses => [
    if (!demo && notificationsWanted)
      for (final subject in saved ?? <Subject>[])
        for (var i = 0; i < subject.m.length; i++)
          ClassSession(
            id: subject.m[i].id ?? '${subject.code}:$i',
            subject: '${subject.code} ${subject.title}',
            weekday: subject.m[i].day,
            start: _notificationTime(subject.m[i].start),
            end: _notificationTime(subject.m[i].end),
            roomCodeRaw: subject.m[i].room,
            professor: subject.m[i].professor,
            remindMinutes: 15,
          ),
  ];

  Future<void> enableNotifications() async {
    final owner = timetable?.userId;
    await notifications.enable();
    if (_disposed) return;
    if (notifications.enabled && timetable?.userId == owner) {
      notificationsWanted = true;
      await _prefs?.setBool(_reminderKey, true);
      if (_disposed) return;
      await syncClassReminders();
      notifyListeners();
    }
  }

  /// Demo only: remembers the reminder preference on this device. No native alarms are scheduled.
  Future<void> setDemoReminders(bool wanted) async {
    notificationsWanted = wanted;
    await _prefs?.setBool(_reminderKey, wanted);
    notifyListeners();
  }

  Future<void> disableNotifications() async {
    notificationsWanted = false;
    await _prefs?.setBool(_reminderKey, false);
    if (_disposed) return;
    await syncClassReminders();
    notifyListeners();
  }

  Future<void> signOut() async {
    final activeKey = _reminderKey;
    await timetable?.signOut();
    if (_disposed) return;
    if (timetable == null && studentAuth != null && !await studentAuth!.signOut()) {
      throw StateError('Could not sign out.');
    }
    if (_disposed) return;
    reset();
    await _prefs?.setBool(activeKey, false);
    if (activeKey != _reminderKey) {
      await _prefs?.setBool(_reminderKey, false);
    }
    if (_disposed) return;
    await syncClassReminders();
  }

  StreamSubscription<String?>? _scheduleAccount;
  String? _scheduleOwner;
  int _scheduleAccountVersion = 0;
  int _scheduleReadVersion = 0;
  Future<void>? _scheduleRead;
  static const scheduleLoadTimeout = Duration(seconds: 12);
  bool scheduleLoading = false;
  String? scheduleError;
  String? get scheduleAccountId => timetable?.userId;
  int get scheduleAccountVersion => _scheduleAccountVersion;
  bool get scheduleMatchesAccount => _scheduleOwner == scheduleAccountId;

  void startScheduleSync() {
    final account = timetable;
    if (account == null) {
      if (!demo) unawaited(syncClassReminders());
      return;
    }
    _scheduleAccount ??= account.accountChanges.listen((eventOwner) {
      syncAccountProfile();
      if (eventOwner != account.userId) {
        // The session changed again before this event reached the listener.
        _scheduleAccountVersion++;
        _scheduleRead = null;
        _scheduleOwner = null;
        saved = null;
        unawaited(refreshSchedule());
      } else if (_scheduleOwner != account.userId) {
        unawaited(refreshSchedule());
      } else {
        notifyListeners();
      }
    }, onError: (Object _) {
      scheduleError = 'Your account could not be refreshed. Try again.';
      notifyListeners();
    });
    unawaited(refreshSchedule());
  }

  void stopScheduleSync() {
    _scheduleReadVersion++;
    _scheduleRead = null;
    unawaited(_scheduleAccount?.cancel());
    _scheduleAccount = null;
  }

  Future<void> refreshSchedule({bool afterWrite = false}) {
    final account = timetable;
    if (account == null) return Future.value();
    final owner = account.userId;
    final pending = _scheduleRead;
    if (_scheduleOwner == owner && pending != null) {
      if (!afterWrite) return pending;
      final previous = _scheduleReadVersion;
      // An in-flight read may have taken its snapshot before the write.
      return pending.then((_) async {
        if (account.userId != owner) return;
        await refreshSchedule(afterWrite: _scheduleReadVersion == previous);
      });
    }
    final completion = Completer<void>();
    _scheduleRead = completion.future;
    completion.complete(_refreshSchedule(account, owner).whenComplete(() {
      if (identical(_scheduleRead, completion.future)) _scheduleRead = null;
    }));
    return completion.future;
  }

  Future<void> _refreshSchedule(StudentTimetable account, String? owner) async {
    final version = ++_scheduleReadVersion;
    if (_scheduleOwner != owner) {
      _scheduleAccountVersion++;
      saved = null;
      syncAccountProfile();
      if (_scheduleOwner != null || owner == null) unawaited(syncClassReminders());
    }
    _scheduleOwner = owner;
    scheduleLoading = owner != null;
    scheduleError = null;
    notifyListeners();
    if (owner == null) {
      await syncClassReminders();
      return;
    }
    try {
      final rows = await account.load(owner).timeout(scheduleLoadTimeout);
      if (_disposed || version != _scheduleReadVersion || account.userId != owner) return;
      final schedule = <Subject>[];
      _addScheduleClasses(schedule, rows, deduplicate: false);
      saved = schedule;
      unawaited(syncClassReminders());
    } on TimeoutException {
      if (!_disposed && version == _scheduleReadVersion) {
        scheduleError = 'Loading your timetable took too long. Check your connection and try again.';
      }
    } catch (_) {
      if (!_disposed && version == _scheduleReadVersion) {
        scheduleError = 'Your saved timetable couldn’t be loaded. Try again.';
      }
    } finally {
      if (!_disposed && version == _scheduleReadVersion) {
        scheduleLoading = false;
        notifyListeners();
      }
    }
  }

  ClassNotifications get classReminders => notifications;
  Future<void> syncClassReminders() =>
      _disposed || demo || !notifications.supported ? Future.value() : notifications.sync(notificationClasses);

  final StudentAuth? studentAuth;
  void _studentAuthChanged() {
    if (_disposed) return;
    if (timetable == null) {
      signed = studentAuth?.email != null;
    } else {
      syncAccountProfile();
    }
    notifyListeners();
  }
  @override
  void dispose() {
    _disposed = true;
    stopScheduleSync();
    studentAuth?.removeListener(_studentAuthChanged);
    studentAuth?.dispose();
    classReminders.dispose();
    super.dispose();
  }
  bool get demo => mode == AppMode.demo;
  late final WayFinderServices services;
  late final FacultyRepository? faculty;
  late final ProcessesRepository? processes;
  int get todayDay => demo ? data.todayDay : campusScheduleClock().weekday;
  int get currentMinutes => demo ? now : campusScheduleClock().minutes;
  Map? processFor(String? id) {
    final process = data.processes[id] as Map?;
    if (process == null) return null;
    return !demo && process['sample'] == true && id != 'activity' ? null : process;
  }
  bool signed = false, firstTime = false, notified = false, introPlayed = false, orgOpen = false;
  bool get showAppTabs => !demo || signed;
  List<Subject>? saved, draft;
  ({String key, Meeting prev, String label})? lastEdit;
  List<int> openSubj = [];
  Start? start;
  String view = 'today'; late int weekDay; late int now;
  List<String> ask = [];
  Profile? profile, profileDraft;
  List<Note> notes = [];
  ({String code, int mi, String from, String to})? moved;
  Map<String, List<int>> procDone = {};
  String? toast; int pushStamp = 0;

  List<Subject> copySchedule() => demo ? sampleSchedule(data) : [];
  void update(void Function() fn) { if (_disposed) return; fn(); _persist(); notifyListeners(); }

  bool _containsSavedSubject(Subject subject) {
    final ids = subject.m.map((meeting) => meeting.id).toSet();
    return !ids.contains(null) && saved?.any((course) => course.code == subject.code &&
        course.m.length == ids.length && course.m.every((meeting) => ids.contains(meeting.id))) == true;
  }
  Future<int> importScheduleClasses(
    List<ClassSession> sessions, {
    ScheduleDocument? document,
    bool replace = false,
  }) async {
    if (sessions.isEmpty) {
      if (replace) throw StateError('Choose at least one class before replacing your timetable.');
      return 0;
    }
    for (final session in sessions) { session.validate(); }
    final account = timetable;
    if (account != null) {
      final owner = account.userId;
      if (owner == null) throw StateError('Sign in to save your timetable.');
      final count = await account.save(owner, sessions, document: document, replace: replace);
      if (account.userId != owner) throw StateError('The account changed.');
      await refreshSchedule(afterWrite: true);
      return count;
    }
    final next = replace ? <Subject>[] : saved?.map((subject) => subject.copy()).toList() ?? <Subject>[];
    final added = _addScheduleClasses(next, sessions);
    if (added != 0) await _saveDeviceTimetable(next);
    return added;
  }

  Future<void> editClassDetails(
    Subject subject,
    int index,
    String description,
    String room, {
    String? newCode,
    int? day,
    String? start,
    String? end,
  }) async {
    final title = description.trim();
    final classroom = room.trim();
    final rawCode = newCode?.trim().replaceAll(RegExp(r'\s+'), ' ');
    final upperCode = rawCode?.toUpperCase();
    final code = rawCode == null
        ? subject.code
        : _scheduleSubjectCode.hasMatch(upperCode!)
        ? upperCode
        : rawCode;
    if (code != subject.code && (!_scheduleSubjectCode.hasMatch(code) || saved?.any((course) => course.code == code) == true)) {
      throw const FormatException('Enter a unique class code.');
    }
    if (index < 0 || index >= subject.m.length) throw StateError('Reload your timetable before editing.');
    if (title.isEmpty) throw const FormatException('Enter a class description.');
    final meeting = subject.m[index];
    final nextDay = day ?? meeting.day;
    if (nextDay < 1 || nextDay > 7) throw const FormatException('Choose a valid day.');
    final currentStart = tryParseClassMinutes(meeting.start) ?? mins(meeting.start);
    final currentEnd = tryParseClassMinutes(meeting.end) ?? mins(meeting.end);
    final startMin = start == null ? currentStart : tryParseClassMinutes(start);
    final endMin = end == null ? currentEnd : tryParseClassMinutes(end);
    if (startMin == null || endMin == null) {
      throw const FormatException('Enter a valid start and end time (e.g. 8:00 AM).');
    }
    if (endMin <= startMin) {
      throw const FormatException('End time must be after start time.');
    }
    final nextStart = fmtMin(startMin);
    final nextEnd = fmtMin(endMin);
    final dayChanged = nextDay != meeting.day;
    final timeChanged = startMin != currentStart || endMin != currentEnd;
    final account = timetable;
    if (account != null) {
      final owner = account.userId;
      final meetingId = meeting.id;
      if (owner == null || owner != _scheduleOwner || meetingId == null || !_containsSavedSubject(subject)) {
        throw StateError('Reload your timetable before editing.');
      }
      final hasCode = _scheduleSubjectCode.hasMatch(code);
      final label = !hasCode
          ? title
          : title.toUpperCase() == code
          ? code
          : '$code $title';
      if (dayChanged || timeChanged) {
        await account.editClass(
          owner,
          subject.m.map((m) => m.id!).toList(),
          meetingId,
          label,
          classroom,
          weekday: dayChanged ? nextDay : null,
          startTime: timeChanged ? format24h(startMin) : null,
          endTime: timeChanged ? format24h(endMin) : null,
        );
      } else {
        await account.editClass(owner, subject.m.map((m) => m.id!).toList(), meetingId, label, classroom);
      }
      if (account.userId != owner) throw StateError('The account changed.');
      await refreshSchedule(afterWrite: true);
      return;
    }
    final next = (saved ?? (demo ? copySchedule() : null))?.map((course) => course.copy()).toList();
    final course = next?.where((course) => course.code == subject.code).firstOrNull;
    if (next == null || course == null || index >= course.m.length) {
      throw StateError('Reload your timetable before editing.');
    }
    final meetings = course.m;
    meetings[index] = Meeting(
      nextDay,
      nextStart,
      nextEnd,
      classroom,
      professor: meeting.professor,
      id: meeting.id,
      roomPlaceId: classroom == meeting.room ? meeting.roomPlaceId : null,
    );
    sortSubjectMeetings(meetings);
    next[next.indexOf(course)] = Subject(code, title, course.row, meetings);
    if (moved != null && moved!.code == subject.code && (moved!.mi == index || dayChanged || timeChanged)) {
      moved = null;
    }
    await _saveDeviceTimetable(next);
  }

  Future<void> deleteClassMeeting(Subject subject, int index) async {
    if (index < 0 || index >= subject.m.length) throw StateError('Reload your timetable before deleting.');
    final account = timetable;
    if (account != null) {
      final owner = account.userId;
      final meetingId = subject.m[index].id;
      if (owner == null || owner != _scheduleOwner || meetingId == null || !_containsSavedSubject(subject)) {
        throw StateError('Reload your timetable before deleting.');
      }
      await account.deleteMeetings(owner, [meetingId]);
      if (account.userId != owner) throw StateError('The account changed.');
      await refreshSchedule(afterWrite: true);
      return;
    }
    final next = (saved ?? (demo ? copySchedule() : null))?.map((course) => course.copy()).toList();
    final course = next?.where((course) => course.code == subject.code).firstOrNull;
    if (next == null || course == null || index >= course.m.length) {
      throw StateError('Reload your timetable before deleting.');
    }
    course.m.removeAt(index);
    if (course.m.isEmpty) next.remove(course);
    if (moved != null && moved!.code == subject.code) moved = null;
    await _saveDeviceTimetable(next);
  }

  Future<void> deleteSubject(Subject subject) async {
    final account = timetable;
    if (account != null) {
      final owner = account.userId;
      final ids = subject.m.map((m) => m.id).whereType<String>().toList();
      if (owner == null || owner != _scheduleOwner || ids.length != subject.m.length || !_containsSavedSubject(subject)) {
        throw StateError('Reload your timetable before deleting.');
      }
      await account.deleteMeetings(owner, ids);
      if (account.userId != owner) throw StateError('The account changed.');
      await refreshSchedule(afterWrite: true);
      return;
    }
    final next = (saved ?? (demo ? copySchedule() : null))?.map((course) => course.copy()).toList();
    final course = next?.where((course) => course.code == subject.code).firstOrNull;
    if (next == null || course == null) throw StateError('Reload your timetable before deleting.');
    next.remove(course);
    if (moved != null && moved!.code == subject.code) moved = null;
    await _saveDeviceTimetable(next);
  }

  Future<void> editProfessor(Subject subject, String name) async {
    final professor = name.trim().isEmpty ? null : name.trim();
    final account = timetable;
    if (account != null) {
      final owner = account.userId;
      if (owner == null || owner != _scheduleOwner || !_containsSavedSubject(subject)) {
        throw StateError('Sign in to edit your timetable.');
      }
      await account.setProfessor(owner, subject.m.map((meeting) => meeting.id!).toList(), professor);
      if (account.userId != owner) throw StateError('The account changed.');
      await refreshSchedule(afterWrite: true);
      return;
    }
    final next = (saved ?? (demo ? copySchedule() : null))?.map((course) => course.copy()).toList();
    final course = next?.where((course) => course.code == subject.code).firstOrNull;
    if (next == null || course == null) throw StateError('Open a saved subject.');
    for (final meeting in course.m) {
      meeting.professor = professor;
    }
    await _saveDeviceTimetable(next);
  }

  Future<void> _saveDeviceTimetable(List<Subject> next) async {
    final preferences = _prefs;
    if (preferences != null && !await preferences.setString(_key, _encodedState(next))) {
      throw StateError('The timetable could not be saved.');
    }
    saved = next;
    unawaited(syncClassReminders());
    notifyListeners();
  }

  static final _scheduleSubjectCode = RegExp(r'^[A-Za-z]{2,9}\s*[- ]?\s*\d{1,4}[A-Za-z]?\b');

  int _addScheduleClasses(List<Subject> next, List<ClassSession> sessions,
      {bool deduplicate = true}) {
    String roomKey(String room) => room.replaceAll(RegExp(r'\s+'), '').toUpperCase();
    final grouped = {for (final subject in next) subject.code: subject};
    var added = 0;
    for (final session in sessions) {
      session.validate();
      final name = session.subject.trim();
      final match = _scheduleSubjectCode.firstMatch(name);
      final code = match?.group(0)?.replaceAll(RegExp(r'\s+'), ' ').toUpperCase() ?? name;
      final title = match == null ? name : name.substring(match.end).trim();
      final subject = grouped.putIfAbsent(code, () {
        final course = Subject(code, title.isEmpty ? code : title, null, []);
        next.add(course);
        return course;
      });
      final start = fmtMin(toMinutes(session.start)), end = fmtMin(toMinutes(session.end));
      if (deduplicate && subject.m.any((meeting) => meeting.day == session.weekday &&
          mins(meeting.start) == mins(start) && mins(meeting.end) == mins(end) &&
          roomKey(meeting.room) == roomKey(session.roomCodeRaw))) {
        continue;
      }
      subject.m.add(Meeting(session.weekday, start, end, session.roomCodeRaw,
          professor: session.professor, id: session.id, roomPlaceId: session.roomPlaceId));
      sortSubjectMeetings(subject.m);
      added++;
    }
    return added;
  }

  void reset() { profileDraft = null; notificationsWanted = false; _seenLiveAlerts.clear(); _scheduleReadVersion++; _scheduleRead = null; _scheduleOwner = null; _profileOwner = null; signed = false; firstTime = false; notified = false; saved = null; draft = null; lastEdit = null; openSubj = []; start = null; ask = []; profile = null; notes = []; moved = null; procDone = {}; toast = null; pushStamp = 0; now = data.todayMinutes; _persist(); notifyListeners(); }
  void showToast(String t) => update(() => toast = t);

  void setProcessDone(String processId, Iterable<int> positions) {
    final sorted = positions.toSet().toList()..sort();
    update(() {
      if (sorted.isEmpty) {
        procDone.remove(processId);
      } else {
        procDone[processId] = sorted;
      }
    });
  }

  void toggleProcessStep(String processId, int position) {
    final updated = Set<int>.of(procDone[processId] ?? const []);
    if (!updated.remove(position)) updated.add(position);
    setProcessDone(processId, updated);
  }

  List<Item> upcoming({int? day}) {
    final s = saved; if (s == null) return [];
    final out = <Item>[];
    final today = day ?? todayDay;
    for (var si = 0; si < s.length; si++) { for (var mi = 0; mi < s[si].m.length; mi++) { if (s[si].m[mi].day == today) out.add(Item(s[si], si, mi, s[si].m[mi])); } }
    out.sort((a, b) => mins(a.m.start) - mins(b.m.start));
    return out;
  }

  /// Active and upcoming classes for today in Asia/Manila time, used for live notifications.
  List<LiveReminderAlert> liveClassAlerts({DateTime? instant}) {
    if (demo) return const [];
    final manila = (instant ?? appClock()).toUtc().add(const Duration(hours: 8));
    final weekday = manila.weekday;
    final nowMin = manila.hour * 60 + manila.minute;
    final dayKey = '${manila.year}-${manila.month}-${manila.day}';
    final out = <LiveReminderAlert>[];
    for (final item in upcoming(day: weekday)) {
      final startMin = mins(item.m.start);
      final endMin = mins(item.m.end);
      final inProgress = nowMin >= startMin && nowMin < endMin;
      final minutesUntil = startMin - nowMin;
      if (!inProgress && minutesUntil <= 0) continue;
      final idPart = item.m.id ?? '${item.x.code}:${item.m.day}:${item.m.start}';
      out.add((
        key: '$dayKey:$idPart',
        item: item,
        minutesUntil: minutesUntil,
        inProgress: inProgress,
        minutesLeft: endMin - nowMin,
      ));
    }
    return out;
  }

  void markLiveAlertsRead({DateTime? instant, int leadMinutes = 15}) {
    if (demo) return;
    var added = false;
    for (final alert in liveClassAlerts(instant: instant)) {
      if ((alert.inProgress || alert.minutesUntil <= leadMinutes) && _seenLiveAlerts.add(alert.key)) {
        added = true;
      }
    }
    if (added) notifyListeners();
  }

  ({String code, int mi, String from, String to})? movedNote(String code, int mi) => moved != null && moved!.code == code && moved!.mi == mi ? moved : null;
  int get unread => demo
      ? notes.where((n) => !n.read).length
      : liveClassAlerts().where((a) => (a.inProgress || a.minutesUntil <= 15) && !_seenLiveAlerts.contains(a.key)).length;
  String get email => timetable?.email ?? (demo ? data.wf['student']['email'] as String : '');
  Profile get me => profile ?? Profile(first: demo ? data.wf['student']['first'] : '', last: demo ? data.wf['student']['last'] : '', campus: (data.wf['campuses'] as List).first);

  Note? reminderNote() => demo ? sampleReminder(this) : null;
  void addNote(Note n) { notes = [n, ...notes.where((x) => x.id != n.id)]; }
  void sendReminder({bool force = false}) {
    if (!demo || !signed || saved == null) return;
    if (!force && notified) return;
    update(() { notified = true; now = data.reminder['at'] as int; final n = reminderNote(); if (n != null) addNote(n); pushStamp = DateTime.now().millisecondsSinceEpoch; });
  }
  List<Subject> draftOf() => draft ??= copySchedule();

  String get _key => timetable == null ? studentStorageKey(mode) : '${studentStorageKey(mode)}-account-ui';
  void _persist() {
    final p = _prefs; if (p == null) return;
    p.setString(_key, _encodedState(saved));
  }
  String _encodedState(List<Subject>? timetable) => jsonEncode({
      'signed': demo && signed, 'firstTime': firstTime, 'notified': notified, 'introPlayed': introPlayed, 'orgOpen': orgOpen,
      'saved': this.timetable == null ? timetable?.map((s) => s.toJson()).toList() : null, 'start': start?.kind == 'named' ? start?.toJson() : null, 'view': view, 'weekDay': weekDay, 'now': now,
      'profile': this.timetable == null ? profile?.toJson() : null, 'notes': this.timetable == null ? [for (final n in notes) n.toJson()] : [], 'procDone': procDone,
      'moved': this.timetable != null || moved == null ? null : {'code': moved!.code, 'mi': moved!.mi, 'from': moved!.from, 'to': moved!.to},
    });
  void _restore() {
    notificationsWanted = _prefs?.getBool(_reminderKey) ?? false;
    final raw = _prefs?.getString(_key); if (raw == null) return;
    try {
      final j = jsonDecode(raw) as Map;
      signed = j['signed'] == true; firstTime = j['firstTime'] == true; notified = j['notified'] == true; introPlayed = j['introPlayed'] == true; orgOpen = j['orgOpen'] == true;
      saved = timetable == null ? (j['saved'] as List?)?.map((s) => Subject.from(s as Map)).toList() : null;
      start = j['start']?['kind'] == 'named' ? Start.from(j['start'] as Map) : null;
      view = j['view'] ?? 'today'; weekDay = j['weekDay'] ?? todayDay; now = j['now'] ?? data.todayMinutes;
      profile = timetable != null || j['profile'] == null ? null : Profile.from(j['profile'] as Map);
      if (timetable == null) notes = [for (final n in (j['notes'] as List? ?? [])) Note.from(n as Map)];
      procDone = {for (final e in (j['procDone'] as Map? ?? {}).entries) e.key as String: (e.value as List).cast<int>()};
      final mv = timetable == null ? j['moved'] : null; if (mv != null) moved = (code: mv['code'] as String, mi: mv['mi'] as int, from: mv['from'] as String, to: mv['to'] as String);
    } catch (_) {/* a bad saved state starts fresh */}
  }
}

/// Gives every screen the data and the state.
class WF extends InheritedNotifier<WFState> {
  const WF({super.key, required WFState state, required super.child}) : super(notifier: state);
  static WFState of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<WF>()!.notifier!;
}
extension WFx on BuildContext {
  /// The state, rebuilding this widget when it changes. Use [wfr] in initState, dispose and callbacks.
  WFState get wf => WF.of(this);
  WFState get wfr => getInheritedWidgetOfExactType<WF>()!.notifier!;
  WFData get d => wfr.data;
}

/// Prototype asset paths ("assets/…") live under assets/wf/.
String asset(String src) => 'assets/wf/${src.replaceFirst(RegExp(r'^assets/'), '')}';

/// The campus map's whole-route viewBox helper: returns the scale and origin that fit [pts] into [size] with margins.
({double k, Offset o}) fitPoints(List<Offset> pts, Size size, EdgeInsets m) {
  if (pts.isEmpty) return (k: 1.0, o: Offset.zero);
  final xs = pts.map((p) => p.dx), ys = pts.map((p) => p.dy);
  final x0 = xs.reduce(math.min), x1 = xs.reduce(math.max), y0 = ys.reduce(math.min), y1 = ys.reduce(math.max);
  final availW = math.max(1.0, size.width - m.horizontal);
  final availH = math.max(1.0, size.height - m.vertical);
  final rawK = [availW / (x1 - x0 == 0 ? 1 : x1 - x0), availH / (y1 - y0 == 0 ? 1 : y1 - y0)].reduce(math.min);
  final k = math.max(0.01, rawK);
  final ax = size.width > m.horizontal ? m.left + availW / 2 : size.width / 2;
  final ay = size.height > m.vertical ? m.top + availH / 2 : size.height / 2;
  return (k: k, o: Offset((x0 + x1) / 2 - ax / k, (y0 + y1) / 2 - ay / k));
}

