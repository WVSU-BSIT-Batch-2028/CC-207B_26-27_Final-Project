import '../../data/guide_client.dart';
import '../core.dart';
import '../map_catalog.dart';

enum PersonalPeriod {
  next,
  current,
  today,
  tomorrow,
  classroom,
  previous,
  unsupported,
}

enum PersonalDetail { meeting, room, professor, start, countdown }

enum TimetableAccess { guest, loading, error, ready }

enum PersonalAction { retry, schedule }

typedef PersonalIntent = ({
  PersonalPeriod period,
  PersonalDetail detail,
  String? origin,
});

class PersonalAnswer {
  const PersonalAnswer(
    this.message, {
    this.meetings = const [],
    this.meetingId,
    this.action,
    this.origin,
  });

  final String message;
  final List<Item> meetings;
  final String? meetingId;
  final PersonalAction? action;
  final String? origin;
}

String _words(String value) => value
    .toLowerCase()
    .replaceAll(RegExp(r"[’']"), '')
    .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
    .trim();

PersonalIntent? personalIntent(
  String question, {
  bool followsPersonal = false,
}) {
  final q = _words(question);
  PersonalIntent intent(
    PersonalPeriod period,
    PersonalDetail detail, {
    String? origin,
  }) => (period: period, detail: detail, origin: origin);
  if (followsPersonal) {
    final origin =
        RegExp(
              r'^(?:(?:(?:how|what) about|(?:(?:can|could) you )?(?:take|guide) me there) )?from (.+)$',
            )
            .firstMatch(q)
            ?.group(1)
            ?.replaceFirst(RegExp(r'^the '), '')
            .replaceFirst(RegExp(r' please$'), '');
    if (origin != null &&
        (origin == 'where i am' ||
            !RegExp(
              r'\b(to|where|how|what|when|why|who|which|is|are|does|do|can|could|should|will)\b',
            ).hasMatch(origin))) {
      return intent(
        PersonalPeriod.previous,
        PersonalDetail.room,
        origin: origin,
      );
    }
    if (RegExp(
      r'^(where is (that|it)|((can|could) you )?(take|guide) me there)$',
    ).hasMatch(q)) {
      return intent(PersonalPeriod.previous, PersonalDetail.room);
    }
    if (RegExp(
      r'^who (teaches (it|that)|is (the|its) professor)$',
    ).hasMatch(q)) {
      return intent(PersonalPeriod.previous, PersonalDetail.professor);
    }
    if (RegExp(
      r'^(what time does (it|that) start|when does (it|that) start)$',
    ).hasMatch(q)) {
      return intent(PersonalPeriod.previous, PersonalDetail.start);
    }
  }
  final school = RegExp(
    r'\b(class(es|room)?|klase|subjects?|schedule|timetable|professors?|instructors?|teachers?)\b',
  );
  final personal =
      RegExp(
        r'\bmy ((own|current|next|first|last|upcoming|saved|class|weekly|student|school|semester) )*(class(es|room)?|subjects?|schedule|timetable|professors?|instructors?|teachers?)\b',
      ).hasMatch(q) ||
      RegExp(
        r'\b(class(es|room)?|klase|subjects?|schedule|timetable|professor|instructor|teacher) (ko|nako)\b',
      ).hasMatch(q) ||
      RegExp(
        r'\b(aking|akon) (mga )?(klase|class(es|room)?|schedule|timetable|subjects?)\b',
      ).hasMatch(q) ||
      RegExp(
        r'\b((do i have|i have|am i in) (a |any |more |another )?(class(es)?|subjects?)|class(es)? (do i have|am i in|am i taking|am i attending)|may(roon)? (mga )?(class(es)?|klase|subjects?) (ba|bala) (ako|ko)|may ara (ako|ko))\b',
      ).hasMatch(q) ||
      RegExp(
        r'\b(may(roon)? ba (akong|ako|ko)|may (class(es)?|klase) (ako|ko)|may ara bala ako)\b',
      ).hasMatch(q);
  if (!personal || !school.hasMatch(q)) return null;
  if (RegExp(
        r'\b(professor|instructor|teacher)s? (s )?(office|email|contact)\b',
      ).hasMatch(q) &&
      !RegExp(r'\b(class(es|room)?|klase|schedule|timetable)\b').hasMatch(q)) {
    return null;
  }
  final detail =
      RegExp(
        r'\b(how long|how many minutes|until|ilang minuto|pila ka minuto)\b',
      ).hasMatch(q)
      ? PersonalDetail.countdown
      : RegExp(
          r'\b(where|room|classroom|saan|diin|navigate|directions|take me|guide me|dalhin|pakadto)\b',
        ).hasMatch(q)
      ? PersonalDetail.room
      : RegExp(
          r'\b(professor|instructor|teacher|teaches|nagtuturo|nagaturo)\b',
        ).hasMatch(q)
      ? PersonalDetail.professor
      : PersonalDetail.meeting;
  if (RegExp(r'\b(tomorrow|bukas|buwas|bwas)\b').hasMatch(q)) {
    return intent(PersonalPeriod.tomorrow, detail);
  }
  if (RegExp(r'\b(next|upcoming|susunod|sunod)\b').hasMatch(q)) {
    return intent(PersonalPeriod.next, detail);
  }
  if (RegExp(r'\b(today|ngayong araw|karong adlawa)\b').hasMatch(q)) {
    return intent(PersonalPeriod.today, detail);
  }
  if (RegExp(
    r'\b(right now|now|current|currently|subong|ngayon)\b',
  ).hasMatch(q)) {
    final period = RegExp(r'\b(schedule|timetable)\b').hasMatch(q)
        ? PersonalPeriod.today
        : PersonalPeriod.current;
    return intent(period, detail);
  }
  if (RegExp(r'\bclassroom\b').hasMatch(q) ||
      (detail == PersonalDetail.room &&
          RegExp(r'\b(class|klase)\b').hasMatch(q))) {
    return intent(PersonalPeriod.classroom, detail);
  }
  return intent(PersonalPeriod.unsupported, detail);
}

/// The meeting a follow-up such as "where is that?" refers to. Answers that
/// name no single meeting (guest, empty, or several classes) leave no context,
/// so the next question goes to the AI Guide.
({String? meetingId})? personalContextAfter(PersonalAnswer answer) =>
    answer.meetingId == null ? null : (meetingId: answer.meetingId);

PersonalAnswer scheduleAnswer(
  PersonalIntent intent,
  WFState? state, {
  DateTime? instant,
  String? previousId,
}) {
  final access = timetableAccess(state);
  if (access == TimetableAccess.guest) {
    return const PersonalAnswer(
      'Sign in with a student account to ask about your personal timetable.',
    );
  }
  if (access == TimetableAccess.loading) {
    return const PersonalAnswer(
      'Your timetable is loading. Ask again in a moment.',
    );
  }
  if (access == TimetableAccess.error) {
    return const PersonalAnswer(
      'Your timetable is unavailable. Refresh it and ask again.',
      action: PersonalAction.retry,
    );
  }
  final account = state!;
  if (!account.saved!.any((subject) => subject.m.isNotEmpty)) {
    return const PersonalAnswer(
      'You have no saved timetable. Open My Schedule to import your classes.',
      action: PersonalAction.schedule,
    );
  }
  final (weekday: today, minutes: now) = campusScheduleClock(instant);
  final (:period, :detail, :origin) = intent;
  PersonalAnswer show(List<Item> meetings, String message) => PersonalAnswer(
    message,
    meetings: meetings,
    meetingId: meetings.length == 1 ? meetings.single.m.id : null,
  );

  if (period == PersonalPeriod.previous) {
    final meeting = findScheduledMeeting(account.saved, previousId);
    if (meeting == null) {
      return const PersonalAnswer(
        'I couldn’t identify that meeting in your current timetable. Ask about your next class again.',
      );
    }
    final message = switch (detail) {
      PersonalDetail.start =>
        'It is scheduled to start at ${meeting.m.start} on ${account.data.day(meeting.m.day)}.',
      PersonalDetail.professor =>
        'Here is the professor information from your timetable.',
      _ => 'Here is the classroom from your timetable.',
    };
    return PersonalAnswer(
      message,
      meetings: [meeting],
      meetingId: meeting.m.id,
      origin: origin,
    );
  }
  if (period == PersonalPeriod.today || period == PersonalPeriod.tomorrow) {
    final meetings = account.upcoming(
      day: period == PersonalPeriod.today ? today : today % 7 + 1,
    );
    return show(
      meetings,
      meetings.isEmpty
          ? 'You have no classes scheduled for ${period.name}.'
          : 'Your scheduled classes for ${period.name}.',
    );
  }
  if (period == PersonalPeriod.current || period == PersonalPeriod.classroom) {
    final meetings = account
        .upcoming(day: today)
        .where((item) => mins(item.m.start) <= now && now < mins(item.m.end))
        .toList();
    if (period == PersonalPeriod.current || meetings.isNotEmpty) {
      return show(
        meetings,
        meetings.length > 1
            ? 'Your timetable has overlapping classes scheduled right now.'
            : meetings.isNotEmpty
            ? 'This class is scheduled right now.'
            : 'You have no class scheduled right now.',
      );
    }
  }
  if (period == PersonalPeriod.unsupported) {
    return const PersonalAnswer(
      'Ask about your next class, your current class, or your classes today or tomorrow.',
      action: PersonalAction.schedule,
    );
  }

  // Offset 7 includes next week's occurrence of a meeting that has already started today.
  for (var offset = 0; offset <= 7; offset++) {
    final weekday = (today - 1 + offset) % 7 + 1;
    final dayMeetings = account.upcoming(day: weekday);
    final first = dayMeetings
        .where((item) => offset > 0 || mins(item.m.start) > now)
        .firstOrNull;
    if (first == null) continue;
    final minutes = offset * 1440 + mins(first.m.start) - now;
    final duration = [
      if (minutes ~/ 60 > 0) '${minutes ~/ 60} hr',
      if (minutes % 60 > 0) '${minutes % 60} min',
    ].join(' ');
    final meetings = dayMeetings
        .where((item) => mins(item.m.start) == mins(first.m.start))
        .toList();
    final heading = meetings.length > 1
        ? 'Your next classes are scheduled at the same time'
        : 'Your next class is scheduled';
    final when = offset == 0
        ? 'today'
        : offset == 7
        ? 'next ${account.data.day(weekday)}'
        : 'on ${account.data.day(weekday)}';
    return show(
      meetings,
      detail == PersonalDetail.countdown
          ? '$heading in $duration.'
          : '$heading $when.',
    );
  }
  return const PersonalAnswer(
    'You have no upcoming classes in your saved timetable.',
  );
}

TimetableAccess timetableAccess(WFState? state) {
  if (state == null || state.demo || state.scheduleAccountId == null) {
    return TimetableAccess.guest;
  }
  if (!state.scheduleMatchesAccount || state.scheduleLoading) {
    return TimetableAccess.loading;
  }
  if (state.scheduleError != null || state.saved == null) {
    return TimetableAccess.error;
  }
  return TimetableAccess.ready;
}

Item? findScheduledMeeting(List<Subject>? saved, String? id) {
  if (saved == null || id == null) return null;
  for (final (si, subject) in saved.indexed) {
    final mi = subject.m.indexWhere((meeting) => meeting.id == id);
    if (mi >= 0) return Item(subject, si, mi, subject.m[mi]);
  }
  return null;
}

String? recordedValue(String? value) {
  final trimmed = value?.trim();
  return trimmed == null ||
          trimmed.isEmpty ||
          RegExp(
            r'^(tba|tbd|n/?a|none|unassigned|not (assigned|recorded|available)|to be (announced|assigned)|[-–—]+)$',
            caseSensitive: false,
          ).hasMatch(trimmed)
      ? null
      : trimmed;
}

({bool current, List<Start> options}) personalOrigins(
  WFData data,
  String phrase,
) {
  if (RegExp(
    r'^(?:(?:my )?(?:current location|location)|where i am|here)$',
  ).hasMatch(phrase)) {
    return (current: true, options: []);
  }
  final exact = <Start>[], partial = <Start>[];
  for (final entry in data.places.entries) {
    final id = entry.key,
        place = entry.value,
        shape = place['shape'] as String?;
    if (shape == null) continue;
    final name =
        data.starts
                .where(
                  (start) =>
                      start['id'] == id ||
                      (start['id'] == 'main-gate' && start['shape'] == shape),
                )
                .firstOrNull?['label']
            as String?;
    final names = [
      place['name'],
      shape,
      name,
      ...(place['aka'] as List? ?? []),
    ].whereType<String>().map(_words);
    final label = id == 'outline-entrancemaingate'
        ? name ?? place['name'] as String
        : place['name'] as String;
    final start = Start('named', label, id: id, shape: shape);
    if (names.contains(phrase)) {
      exact.add(start);
    } else if (names.any((value) => ' $value '.contains(' $phrase '))) {
      partial.add(start);
    }
  }
  return (current: false, options: exact.isEmpty ? partial : exact);
}

List<GuideNavigation> classroomDestinations(
  WFData data,
  String value, {
  String? roomPlaceId,
  bool fromCurrent = false,
}) {
  final query = normalizePlace(value);
  if (query.isEmpty && roomPlaceId == null) return [];
  final rooms = (data.catalog.data['rooms'] as List? ?? []).cast<Map>();
  final buildings = {
    for (final b in data.catalog.data['buildings'] as List? ?? [])
      b['id']: b as Map,
  };
  final exact = rooms
      .where((room) => room['id'] == (roomPlaceId ?? value))
      .firstOrNull;
  final matches = roomPlaceId != null || exact != null
      ? [if (exact != null) exact]
      : rooms.where((room) {
          final place =
              data.places[buildings[room['building_id']]?['app']] as Map?;
          // Check exact names as well as the alias index, which omits ambiguous aliases.
          return [
                room['room_code'],
                room['name'],
                room['room_label'],
                ...(room['aka'] as List? ?? []),
              ].whereType<String>().any(
                (name) => normalizePlace(name) == query,
              ) ||
              resolveRoom(place, value)?['id'] == room['id'];
        });
  return [
    for (final room in matches)
      GuideNavigation(
        destination: CampusRef(CampusRefKind.place, room['id'] as String),
        destinationLabel: (room['room_label'] ?? room['name']) as String,
        buildingId: room['building_id'] as String,
        buildingLabel: buildings[room['building_id']]?['name'] as String?,
        indoorKind: room['type'] == 'office' ? 'office' : 'room',
        roomCode: room['room_code'] as String?,
        floor: room['floor'] as int?,
        origin: CampusRef(
          fromCurrent ? CampusRefKind.current : CampusRefKind.selected,
          null,
        ),
        actions: [
          if (!fromCurrent) ...[
            NavigationAction.directions,
            NavigationAction.change_start,
          ],
          NavigationAction.current_location,
          NavigationAction.details,
          NavigationAction.floor_plan,
        ],
      ),
  ];
}
