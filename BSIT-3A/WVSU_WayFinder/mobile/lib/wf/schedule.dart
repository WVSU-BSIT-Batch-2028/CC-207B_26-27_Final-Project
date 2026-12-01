// 05–16, 06A–06D, 33: Home, scan → review → save, schedule, class, notifications, lock screen, class reminder.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../data/schedule.dart' show ClassSession, newScheduleId;
import 'core.dart';
import 'live/timetable_account_dialog.dart';
import 'map_catalog.dart';
import 'onboarding.dart' show NotificationSettingsCard;
import 'ui.dart';
import 'unavailable.dart';

/* ---------- class reminder banner (slides in from the top) ---------- */
class PushHost extends StatefulWidget { const PushHost({super.key, required this.child, required this.go}); final Widget child; final void Function(String) go; @override State<PushHost> createState() => _PushHostState(); }
class _PushHostState extends State<PushHost> {
  int seen = 0; bool show = false; Timer? t;
  @override void dispose() { t?.cancel(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final s = context.wf;
    if (s.pushStamp != 0 && s.pushStamp != seen) { seen = s.pushStamp; show = true; t?.cancel(); t = Timer(const Duration(seconds: 5), () { if (mounted) setState(() => show = false); }); }
    final r = s.data.reminder, x = s.saved?.where((c) => c.code == r['code']).firstOrNull;
    final m = x?.m[r['meeting'] as int], b = m == null ? null : s.data.places[s.data.catalog.buildingFor(m.room)];
    void go(String to) { setState(() => show = false); widget.go(to); }
    return Stack(children: [widget.child,
      if (x != null && m != null) AnimatedPositioned(duration: const Duration(milliseconds: 600), curve: show ? Curves.easeOutBack : Curves.easeIn, left: 10, right: 10, top: show ? MediaQuery.of(context).padding.top + 10 : -220,
        child: Dismissible(
          key: ValueKey('push-${s.pushStamp}-${show ? 1 : 0}'),
          direction: DismissDirection.up,
          onDismissed: (_) => setState(() => show = false),
          child: Material(color: const Color(0xEBFFFDF8), elevation: 12, shadowColor: const Color(0x73101432), borderRadius: BorderRadius.circular(22), child: Padding(padding: const EdgeInsets.all(14), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(width: 40, height: 40, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(11), boxShadow: const [BoxShadow(color: Color(0x1F000000), blurRadius: 4)]), padding: const EdgeInsets.all(4), child: Image.asset('assets/wf/logo.png')),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Row(children: [Text('WayFinder', style: TextStyle(fontFamily: T.ui, fontWeight: FontWeight.w700, fontSize: 12.5, color: C.ink)), Spacer(), Text('now', style: TextStyle(fontFamily: T.ui, fontSize: 12.5, color: C.muted))]),
              Text('${x.code} in 15 min', style: const TextStyle(fontFamily: T.ui, fontWeight: FontWeight.w700, fontSize: 15, color: C.ink)),
              rich('Moved to **${m.room}**, ${b?['name'] ?? ''}.', style: const TextStyle(fontFamily: T.ui, fontSize: 14, height: 1.35, color: C.body)),
              if (m.professor?.trim().isNotEmpty == true)
                Text('Your professor: ${m.professor!.trim()}', style: const TextStyle(fontFamily: T.ui, fontSize: 12.5, fontWeight: FontWeight.w600, color: C.navy2)),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: Btn('Show on map', icon: Ic.map, small: true, onTap: () => go('/map/route?from=${r['from']}&to=${s.data.catalog.buildingFor(m.room)}&room=${enc(r['room'] as String)}'))), const SizedBox(width: 8),
                Expanded(child: Btn('View class', kind: BK.ghost, small: true, onTap: () => go('/class/${enc(x.code)}/${r['meeting']}'))),
              ]),
            ])),
            IconBtn(Ic.close, label: 'Dismiss', color: C.muted, onTap: () => setState(() => show = false)),
          ]))))),
    ]);
  }
}

/* ---------- Home ---------- */
class HomeScreen extends StatefulWidget { const HomeScreen({super.key, this.returning = false, this.first = false}); final bool returning, first; @override State<HomeScreen> createState() => _HomeState(); }
class _HomeState extends State<HomeScreen> {
  Timer? t; final suite = PageController(viewportFraction: 262 / 390); int card = 0;
  @override
  void initState() {
    super.initState(); final s = context.wfr;
    if (s.demo) {
      if (widget.returning) { s.signed = true; s.saved ??= s.copySchedule(); }
      if (widget.first) { s.firstTime = true; s.saved = null; }
      if (!s.notified && s.saved != null) t = Timer(const Duration(milliseconds: 3500), () { if (mounted) s.sendReminder(); });
    } else {
      t = Timer.periodic(const Duration(seconds: 30), (_) { if (mounted) setState(() {}); });
    }
  }
  @override void dispose() { t?.cancel(); suite.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final s = context.wf, d = s.data, demo = s.demo, list = s.upcoming(), now = s.currentMinutes;
    final next = list.where((it) => mins(it.m.start) > now).firstOrNull, current = list.where((it) => mins(it.m.start) <= now && mins(it.m.end) > now).firstOrNull;
    final startsIn = next == null ? 0 : mins(next.m.start) - now, moved = next == null ? null : s.movedNote(next.x.code, next.mi);
    final hour = now ~/ 60, greet = hour < 12 ? 'Good morning' : hour < 18 ? 'Good afternoon' : 'Good evening';
    var free = 0, lastEnd = -1;
    int? breakStart, breakEnd;
    var gaps = 0;
    for (final item in list) {
      final start = mins(item.m.start), end = mins(item.m.end);
      if (lastEnd >= 0 && start > lastEnd) {
        free += start - lastEnd;
        gaps++;
        breakStart = lastEnd;
        breakEnd = start;
      }
      if (end > lastEnd) lastEnd = end;
    }
    final week = s.saved?.fold<int>(0, (a, x) => a + x.m.length) ?? 0, me = demo ? s.me : s.profile;
    final tomorrow = s.todayDay % 7 + 1;
    var nextDay = tomorrow;
    var later = <Item>[];
    if (week > 0) {
      for (var offset = 1; offset <= 7; offset++) {
        nextDay = (s.todayDay + offset - 1) % 7 + 1;
        later = s.upcoming(day: nextDay);
        if (later.isNotEmpty) break;
      }
    }
    final laterHeading = nextDay == tomorrow
        ? (later.length == 1 ? 'Class tomorrow' : 'Classes tomorrow')
        : nextDay == s.todayDay ? 'Next ${d.day(nextDay)}' : d.day(nextDay);
    final featured = next ?? current ?? later.firstOrNull;
    final inProgress = featured != null && featured == current;
    final futureDay = next == null && current == null && later.isNotEmpty;
    final dayDistance = (nextDay - s.todayDay + 7) % 7;
    final minutesLeft = current == null ? 0 : mins(current.m.end) - now;
    final dialValue = futureDay ? (dayDistance == 0 ? 7 : dayDistance) : inProgress ? minutesLeft : startsIn;
    final dialUnit = futureDay ? (dialValue == 1 ? 'day to start' : 'days to start')
        : inProgress ? 'min left' : 'min to start';
    // A zero-length class would divide by zero, so its span is at least one minute.
    final classSpan = inProgress ? (mins(featured.m.end) - mins(featured.m.start)).clamp(1, 1440) : 1;
    final dialFraction = futureDay ? (8 - dialValue) / 7
        : inProgress ? (1 - minutesLeft / classSpan).clamp(0.0, 1.0)
        : (1 - startsIn / 60).clamp(.06, 1.0);
    final b = featured == null ? null : d.places[d.catalog.buildingFor(featured.m.room)];
    final agenda = futureDay ? later : list;
    final agendaDay = futureDay ? nextDay : s.todayDay;
    final breakLabel = gaps == 1
        ? 'free ${range(fmtMin(breakStart!), fmtMin(breakEnd!))}'
        : 'free between classes';
    final nextCard = featured != null ? Container(margin: const EdgeInsets.only(top: 14), padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: Colors.white, border: Border.all(color: C.blueSoft), borderRadius: BorderRadius.circular(22), boxShadow: const [BoxShadow(color: Color(0x10132D6B), blurRadius: 14, offset: Offset(0, 4))]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [Tag(inProgress ? 'IN CLASS NOW' : 'NEXT CLASS', gold: true, leading: Needle(size: 14)), const Spacer(), TextButton(style: TextButton.styleFrom(minimumSize: const Size(44, 44), tapTargetSize: MaterialTapTargetSize.shrinkWrap), onPressed: () => context.go('/schedule'), child: const Row(children: [Text('My schedule', style: TextStyle(fontFamily: T.ui, fontWeight: FontWeight.w700, fontSize: 14.5, color: C.navy2)), Icon(Ic.chev, size: 18, color: C.navy2)]))]),
        const SizedBox(height: 8),
        Row(children: [Dial(value: dialValue, unit: dialUnit, frac: dialFraction), const SizedBox(width: 14), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(featured.x.code, style: const TextStyle(fontFamily: T.display, fontWeight: FontWeight.w700, fontSize: 24, color: C.navy)), const SizedBox(height: 4),
          Text(featured.x.title, style: const TextStyle(fontFamily: T.ui, fontSize: 14.5, height: 1.3, color: C.body)), const SizedBox(height: 8),
          Text('${d.day(featured.m.day)} · ${range(featured.m.start, featured.m.end)}', style: const TextStyle(fontFamily: T.ui, fontSize: 14, fontWeight: FontWeight.w700, color: C.blue)),
          if (featured.m.professor?.trim().isNotEmpty == true) ...[
            const SizedBox(height: 4),
            Row(children: [
              const Icon(Icons.person_outline, size: 15, color: C.muted),
              const SizedBox(width: 4),
              Expanded(child: Text('Your professor: ${featured.m.professor!.trim()}', maxLines: 1, overflow: TextOverflow.ellipsis, style: T.small)),
            ]),
          ],
        ]))]),
        if (moved != null) ...[const SizedBox(height: 12), NoteBox(rich('Moved today from **${moved.from}** to **${moved.to}**', style: const TextStyle(fontFamily: T.ui, fontSize: 14, color: Color(0xFF5C3A00))), kind: NK.warn, icon: Ic.alert)],
        const SizedBox(height: 14),
        Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), gradient: const LinearGradient(colors: [C.goldSoft, Color(0xFFFFF6E2)]), border: Border.all(color: C.goldLine)),
          child: IntrinsicHeight(child: Row(children: [Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
            const Text('ROOM', style: T.label),
            Text(featured.m.room.isEmpty ? 'TBA' : featured.m.room, style: T.room()),
          ])),
            const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [const Text('BUILDING', style: T.label), Text(b?['name'] ?? 'Not recorded', style: T.h3),
              Text(floorLabel(resolveRoom(b as Map?, featured.m.room)?['floor'] as int?), style: T.small)]))]))),
        const SizedBox(height: 14),
        Btn('Find classroom', icon: Ic.pin, wide: true, to: '/class/${enc(featured.x.code)}/${featured.mi}'),
        if (moved != null) ...[const SizedBox(height: 10), Btn('Show the way from CICT', kind: BK.outline, icon: Ic.route, wide: true, to: '/map/route?from=${d.reminder['from']}&to=${d.catalog.buildingFor(featured.m.room)}&room=${enc(featured.m.room)}')],
      ]))
      : Container(
          margin: const EdgeInsets.only(top: 14),
          padding: const EdgeInsets.all(16),
          decoration: cardDeco(color: Colors.white, border: C.blueSoft, r: 22),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Align(alignment: Alignment.centerLeft, child: Tag('NEXT CLASS', gold: true, leading: Needle(size: 14))),
            const SizedBox(height: 16),
            if (!demo && (s.scheduleLoading || s.scheduleError != null))
              const _TimetableStatus()
            else ...[
              Row(children: [
                Container(width: 76, height: 76,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: C.blueSoft, border: Border.all(color: Colors.white, width: 4)),
                  child: const Icon(Ic.cal, size: 32, color: C.navy2)),
                const SizedBox(width: 14),
                const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Add your class schedule', style: T.h2),
                  SizedBox(height: 4),
                  Text('See when and where your next class meets.', style: T.small),
                ])),
              ]),
              const SizedBox(height: 16),
              Btn(demo ? 'Scan timetable' : 'Add my schedule', icon: Ic.cal, wide: true, to: demo ? '/scan' : '/schedule'),
              const Center(child: LinkBtn('Add a class by hand', to: '/manual')),
            ],
          ]),
        );
    return ColoredBox(color: C.home2, child: Center(child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 600),
      child: Screen(tab: Tab4.home, bg: C.home2, child: ListView(padding: const EdgeInsets.only(bottom: 110), children: [
      Padding(padding: const EdgeInsets.fromLTRB(10, 10, 10, 0), child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(30),
          gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white, Color(0xFFF2F6FD)]),
          border: Border.all(color: const Color(0x14132D6B)),
        ),
        child: ClipRRect(borderRadius: BorderRadius.circular(30), child: DecoratedBox(
          decoration: const BoxDecoration(gradient: RadialGradient(
            center: Alignment(-1, -.56), radius: .9, colors: [Color(0x33F3B53A), Color(0x00F3B53A)],
          )),
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
            decoration: const BoxDecoration(gradient: RadialGradient(
              center: Alignment.topRight, radius: .92, colors: [Color(0x423F8FD2), Color(0x003F8FD2)],
            )),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: BrandEmblem(subtitle: 'WVSU · CAMPUS', size: 42),
              ),
            ),
            const SizedBox(width: 8),
            const HeaderUtilityActions(onHero: true),
          ]),
          const SizedBox(height: 14),
          Text('${d.day(s.todayDay).toUpperCase()} · ${fmtMin(now)}', style: T.eyebrow), const SizedBox(height: 6),
          Text(me == null ? '$greet.' : '$greet, ${me.first}.', style: const TextStyle(fontFamily: T.display, fontWeight: FontWeight.w700, fontSize: 35.1, height: 1.04, letterSpacing: -.7, color: C.navy)), const SizedBox(height: 8),
          rich(current != null && next != null ? '${current.x.code} is on now in ${current.m.room}. Next: **${next.x.code} in $startsIn minutes**.' : next != null ? '${list.length} ${list.length == 1 ? 'class' : 'classes'} today. ${identical(list.first, next) ? 'The first' : 'Next class'} starts in **$startsIn minutes**.' : inProgress ? '${featured.x.code} is on now until **${featured.m.end}**.' : futureDay ? 'Your next class is **${featured!.x.code}** on ${d.day(nextDay)} at **${featured.m.start}**.' : 'Let’s get your classes in one place.', style: const TextStyle(fontFamily: T.ui, fontSize: 16, letterSpacing: 0, height: 1.45, color: C.body), bold: const TextStyle(color: C.navy, fontWeight: FontWeight.w700)),
          const SizedBox(height: 14),
          InkWell(onTap: () => context.push('/map?focus=search'), borderRadius: BorderRadius.circular(16), child: Container(height: 50, padding: const EdgeInsets.symmetric(horizontal: 16), decoration: BoxDecoration(color: const Color(0xE6FFFFFF), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0x14132D6B))),
            child: const Row(children: [Icon(Ic.search, color: C.navy2), SizedBox(width: 10), Expanded(child: Text('Search buildings, rooms, offices', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: T.ui, fontSize: 15.5, color: Color(0xFF6B7488))))]))),
          nextCard,
        ])))))),
      if (week > 0) ...[
        const SizedBox(height: 22),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Row(children: [
          _Stat('${list.length}', 'classes today'), const SizedBox(width: 10),
          _Stat(free > 0 && free % 60 == 0 ? '${free ~/ 60}h' : '${free}m', breakLabel), const SizedBox(width: 10),
          _Stat('$week', 'meetings this week')])),
        const SizedBox(height: 22),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: Row(children: [
          Expanded(child: Text(futureDay ? laterHeading : 'Today', style: T.h2)),
          TextButton(onPressed: () => context.go('/schedule?view=week&day=$agendaDay'),
            child: Text(futureDay ? 'View day in My Schedule' : 'Week view ›',
              style: const TextStyle(fontWeight: FontWeight.w700, color: C.navy2))),
        ])),
        _Today(items: agenda, next: featured),
      ],
      const SizedBox(height: 22),
      const Padding(padding: EdgeInsets.symmetric(horizontal: 20), child: Text('Get around campus', style: T.h2)), const SizedBox(height: 10),
      SizedBox(height: 275 + (MediaQuery.textScalerOf(context).scale(16) - 16).clamp(0, double.infinity) * 8, child: PageView(controller: suite, padEnds: false, onPageChanged: (i) => setState(() => card = i), children: [
        const _Suite(title: 'Walk to Quezon Hall', sub: 'Preview the path from CICT, turn by turn.', tag: 'WALK',
          to: '/map/route?from=cict-building&to=quezon-hall&preview=1', preview: MiniRoute()),
        _Suite(title: 'Directory', sub: 'Find an office and see which building and floor.', tag: 'FIND', to: '/directory', preview: Container(color: const Color(0xFFEEF3FC), padding: const EdgeInsets.all(12), child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          _ScRow('Registrar', 'Admin · F1', first: true), SizedBox(height: 6), _ScRow('Admission Office', 'Admin · F1'), SizedBox(height: 6), _ScRow('CAS-SC Office', 'Student’s Center · F2')]))),
        _Suite(title: 'Ask WayFinder', sub: demo ? 'Ask where and when your classes meet.' : 'Ask about verified places, people and processes.', tag: 'ASK', onTap: () => openAsk(context), preview: Container(color: const Color(0xFFEEF3FC), padding: const EdgeInsets.all(12), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Align(alignment: Alignment.centerRight, child: Container(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8), decoration: const BoxDecoration(color: C.navy2, borderRadius: BorderRadius.only(topLeft: Radius.circular(14), topRight: Radius.circular(14), bottomLeft: Radius.circular(14), bottomRight: Radius.circular(4))),
            child: Text(demo ? 'Where is my Wednesday CIT 213 class?' : 'Where is the Registrar?', style: const TextStyle(fontSize: 12, color: Colors.white)))),
          const SizedBox(height: 8),
          Align(alignment: Alignment.centerLeft, child: Container(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8), decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.only(topLeft: Radius.circular(14), topRight: Radius.circular(14), bottomRight: Radius.circular(14), bottomLeft: Radius.circular(4))),
            child: Row(mainAxisSize: MainAxisSize.min, children: [const Needle(size: 12), const SizedBox(width: 6), Flexible(child: Text(demo ? 'ICT 306 · 7:00 AM' : 'Search the campus directory', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.navy)))]))),
        ]))),
      ])),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [for (var i = 0; i < 3; i++) AnimatedContainer(duration: const Duration(milliseconds: 300), width: i == card ? 22 : 8, height: 8, margin: const EdgeInsets.all(3), decoration: BoxDecoration(color: i == card ? C.navy2 : C.line2, borderRadius: BorderRadius.circular(4)))]),
      if (week > 0) ...[const SizedBox(height: 22), Container(margin: const EdgeInsets.symmetric(horizontal: 12), padding: const EdgeInsets.all(14), decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), gradient: const LinearGradient(colors: [Color(0xFFEAF1FC), Color(0xFFF6F1E6)]), border: Border.all(color: const Color(0x292E6FB8))),
        child: Row(children: [Container(width: 44, height: 44, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)), child: const Icon(Ic.cal, color: C.navy2)), const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(demo ? 'SY 2026–2027 · 1ST SEMESTER' : 'MY TIMETABLE', style: const TextStyle(fontFamily: T.ui, fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: C.blue)), Text('${s.saved!.length} subjects saved', style: T.h3), Text(demo ? 'Read from your timetable photo.' : later.isNotEmpty && nextDay == tomorrow ? '${later.length} ${later.length == 1 ? 'class' : 'classes'} tomorrow · ${later.first.m.start}' : '$week weekly meetings', style: T.small)])),
          Btn(demo ? 'Rescan' : 'View week', kind: BK.outline, small: true, to: demo ? '/scan' : '/schedule?view=week&day=$nextDay')]))],
    ])))));
  }
}
class _Today extends StatelessWidget {
  const _Today({required this.items, required this.next}); final List<Item> items; final Item? next;
  @override
  Widget build(BuildContext context) {
    Widget row(Item it) {
      final isNext = it == next;
      final dot = Container(width: 10, height: 10, margin: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(shape: BoxShape.circle, color: isNext ? C.gold : Colors.white, border: Border.all(color: isNext ? C.gold : C.line2, width: 2.5)));
      final code = Row(children: [
        Flexible(child: Text(it.x.code, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: T.ui, fontWeight: FontWeight.w700, fontSize: 15.5, color: C.ink))),
        if (isNext) ...[const SizedBox(width: 6), const Tag('Next', gold: true)],
      ]);
      return InkWell(
        onTap: () => context.push('/class/${enc(it.x.code)}/${it.mi}'),
        child: Container(
          constraints: const BoxConstraints(minHeight: 62),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: isNext ? const BoxDecoration(gradient: LinearGradient(colors: [Color(0x29F3B53A), Colors.transparent], stops: [0, .8])) : null,
          child: Row(children: [
            SizedBox(width: 62, child: Text(it.m.start, style: TextStyle(fontFamily: T.ui, fontSize: 13, fontWeight: FontWeight.w700, color: isNext ? C.warn : C.muted))),
            dot,
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              code,
              Text(
                it.m.professor?.trim().isNotEmpty == true ? '${it.x.title} · Prof: ${it.m.professor!.trim()}' : it.x.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: T.small,
              ),
            ])),
            ConstrainedBox(constraints: const BoxConstraints(maxWidth: 84), child: Text(it.m.room.isEmpty ? 'TBA' : it.m.room, textAlign: TextAlign.end, maxLines: 2, overflow: TextOverflow.ellipsis, style: T.room(22))),
          ]),
        ),
      );
    }
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12), padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0x12132D6B))),
      child: Column(children: [for (final it in items) row(it)]),
    );
  }
}
class _Stat extends StatelessWidget {
  const _Stat(this.n, this.l); final String n, l;
  @override
  Widget build(BuildContext context) => Expanded(child: Container(constraints: const BoxConstraints(minHeight: 94), padding: const EdgeInsets.fromLTRB(8, 14, 8, 12), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0x0F132D6B)), boxShadow: const [BoxShadow(color: Color(0x59132D6B), blurRadius: 24, offset: Offset(0, 10), spreadRadius: -14)]),
      child: Column(children: [Text(n, style: const TextStyle(fontFamily: T.display, fontWeight: FontWeight.w700, fontSize: 30, height: 1, color: C.blue)), const SizedBox(height: 6), Text(l, textAlign: TextAlign.center, style: const TextStyle(fontFamily: T.ui, fontSize: 12, fontWeight: FontWeight.w600, color: C.muted))])));
}
class _ScRow extends StatelessWidget {
  const _ScRow(this.a, this.b, {this.first = false}); final String a, b; final bool first;
  @override
  Widget build(BuildContext context) => Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: first ? Border.all(color: C.goldLine, width: 1.5) : null),
      child: Row(children: [
        Expanded(child: Text(a, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: C.ink))),
        const SizedBox(width: 6),
        Flexible(child: Text(b, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.end, style: const TextStyle(fontSize: 12, color: C.muted))),
      ]));
}
class _Suite extends StatelessWidget {
  const _Suite({required this.title, required this.sub, required this.tag, required this.preview, this.to, this.onTap}); final String title, sub, tag; final Widget preview; final String? to; final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.fromLTRB(12, 4, 0, 14), child: Material(color: Colors.white, borderRadius: BorderRadius.circular(22), clipBehavior: Clip.antiAlias, elevation: 0,
      child: InkWell(onTap: onTap ?? () => context.push(to!), child: Container(decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), border: Border.all(color: const Color(0x12132D6B))), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(height: 124, width: double.infinity, child: preview),
        Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Flexible(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: T.display, fontWeight: FontWeight.w700, fontSize: 18, color: C.navy))), const Icon(Ic.chev, size: 18, color: C.navy)]),
          const SizedBox(height: 6), Text(sub, style: T.small, maxLines: 2), const SizedBox(height: 8), Tag(tag)])),
      ])))));
}

/* ---------- 07 scan ---------- */
class ScanScreen extends StatelessWidget {
  const ScanScreen({super.key});
  @override
  Widget build(BuildContext context) => Screen(child: Column(children: [const TopBar(title: 'Scan timetable', backLabel: 'Home', back: '/home'),
        Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 28), children: [
          Text('Scan your timetable', style: T.h1()), const SizedBox(height: 16),
          const Text('Use a photo or screenshot of your WVSU class schedule. You’ll check every class before anything is saved.', style: T.body), const SizedBox(height: 16),
          if (context.wf.saved != null) ...[const NoteBox(Text('Your saved classes stay as they are unless you save a new scan.')), const SizedBox(height: 16)],
          CardBox(pad: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('WORKS BEST WITH', style: T.label), const SizedBox(height: 8),
            for (final t in ['The whole timetable in the frame', 'The subject table and the weekly grid', 'A screenshot from the student portal']) Padding(padding: const EdgeInsets.only(bottom: 6), child: Row(children: [const Icon(Ic.check, size: 18, color: C.ok), const SizedBox(width: 8), Text(t, style: const TextStyle(fontSize: 14.5, color: C.body))]))])),
          const SizedBox(height: 16),
          const Btn('Choose timetable photo', icon: Ic.photo, wide: true, to: '/scan/reading'), const SizedBox(height: 12),
          const Btn('Take a photo', kind: BK.outline, icon: Ic.camera, wide: true, to: '/scan/reading?src=camera'),
          const Center(child: LinkBtn('Add classes by hand instead', to: '/manual')),
        ]))]));
}

/* ---------- 08 reading: a scan line reveals each class row ---------- */
class ReadingScreen extends StatefulWidget { const ReadingScreen({super.key}); @override State<ReadingScreen> createState() => _ReadingState(); }
class _ReadingState extends State<ReadingScreen> with SingleTickerProviderStateMixin {
  late final a = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))..forward();
  @override void dispose() { a.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final sched = context.wf.copySchedule();
    return Screen(child: Column(children: [const TopBar(title: 'Reading timetable', backLabel: 'Cancel', back: '/scan'),
      Expanded(child: AnimatedBuilder(animation: a, builder: (_, __) {
        final x = a.value, pct = x * x * (3 - 2 * x), y = pct * 245, found = sched.where((s) => y >= (s.row ?? 0)).toList(), done = a.isCompleted;
        return ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 28), children: [
          Container(height: 245, decoration: cardDeco(r: 18), clipBehavior: Clip.antiAlias, child: Stack(children: [
            Positioned.fill(child: Image.asset('assets/wf/schedule.png', fit: BoxFit.cover, alignment: Alignment.topCenter)),
            for (final r in found) Positioned(left: 6, right: 6, top: (r.row ?? 0) - 6.0, height: 13, child: Container(decoration: BoxDecoration(color: const Color(0x38F3B53A), borderRadius: BorderRadius.circular(4), border: Border.all(color: C.goldLine, width: 1.5)))),
            if (!done) Positioned(left: 0, right: 0, top: y, child: Column(children: [Container(height: 46, transform: Matrix4.translationValues(0, -46, 0), decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [Color(0x472E6FB8), Color(0x002E6FB8)]))),
              Container(height: 3, transform: Matrix4.translationValues(0, -46, 0), color: C.gold)])),
          ])),
          const SizedBox(height: 16),
          Row(children: [Expanded(child: Text(done ? 'All 7 subjects read · 15 meetings' : 'Reading your timetable…', style: T.h3)), Pill('${found.length} of 7 subjects read')]),
          const SizedBox(height: 8),
          ClipRRect(borderRadius: BorderRadius.circular(3), child: LinearProgressIndicator(value: found.length / 7, minHeight: 6, color: C.navy2, backgroundColor: C.sand)),
          const SizedBox(height: 16),
          if (found.isNotEmpty) ListBox([for (final r in found) Row2(title: r.code, sub: r.title, minH: 52, trailing: Pill('${r.m.length} meetings'))]),
          const SizedBox(height: 16),
          Visibility(visible: done, maintainSize: true, maintainAnimation: true, maintainState: true, child: const Btn('Review 7 subjects', wide: true, to: '/scan/review')),
        ]);
      }))]));
  }
}

/* ---------- 09–11 review ---------- */
class ReviewScreen extends StatefulWidget { const ReviewScreen({super.key}); @override State<ReviewScreen> createState() => _ReviewState(); }
class _ReviewState extends State<ReviewScreen> {
  String? editKey, editError; final room = TextEditingController(), start = TextEditingController(), end = TextEditingController();
  @override
  void dispose() { room.dispose(); start.dispose(); end.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final s = context.wf, D = s.draftOf(), total = D.fold<int>(0, (a, x) => a + x.m.length), allOpen = s.openSubj.length == D.length;
    return Screen(child: Column(children: [const TopBar(title: 'Check your classes', backLabel: 'Retake', back: '/scan'),
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 20), children: [
        Text('${D.length} ${D.length == 1 ? 'subject' : 'subjects'}, $total meetings', style: T.h1()), const SizedBox(height: 8),
        Row(children: [const Expanded(child: Text('Open a subject to check its days, times and rooms.', style: T.small)), LinkBtn(allOpen ? 'Collapse all' : 'Show all $total', onTap: () => s.update(() => s.openSubj = allOpen ? [] : [for (var i = 0; i < D.length; i++) i]))]),
        for (var si = 0; si < D.length; si++) _subj(context, D, si),
      ])),
      Container(padding: const EdgeInsets.fromLTRB(20, 12, 20, 10), decoration: const BoxDecoration(color: C.cream, border: Border(top: BorderSide(color: C.line))), child: Column(children: [
        Btn('Save schedule', icon: Ic.check, wide: true, onTap: () { s.update(() { s.saved = s.draft ?? s.copySchedule(); s.draft = null; s.lastEdit = null; s.firstTime = false; }); context.go('/schedule?view=week&day=1&saved=1'); }),
        FittedBox(child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [const LinkBtn('Retake photo', to: '/scan'), const Text('·', style: TextStyle(color: C.line2)),
          LinkBtn('Cancel', onTap: () { final had = s.saved != null; s.update(() { s.draft = null; s.lastEdit = null; s.toast = 'Scan cancelled. Your schedule didn’t change.'; }); context.go(had ? '/schedule' : '/home'); })])),
      ])),
    ]));
  }
  Widget _subj(BuildContext context, List<Subject> D, int si) {
    final s = context.wf, x = D[si], open = s.openSubj.contains(si), rooms = x.m.map((m) => m.room).toSet().join(', '), editedHere = s.lastEdit != null && s.lastEdit!.key.startsWith('$si-');
    return Padding(padding: const EdgeInsets.only(top: 12), child: Container(decoration: cardDeco(border: editedHere ? C.goldLine : C.line), clipBehavior: Clip.antiAlias, child: Column(children: [
      InkWell(onTap: () => s.update(() => open ? s.openSubj.remove(si) : s.openSubj.add(si)), child: Padding(padding: const EdgeInsets.fromLTRB(16, 14, 14, 14), child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Row(children: [Text(x.code, style: T.h3), if (editedHere) ...[const SizedBox(width: 8), const Pill('Edited', kind: PK.gold)]]),
          Text(x.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.small),
          const SizedBox(height: 2), Text('${x.m.map((m) => s.data.day(m.day).substring(0, 3)).join(' · ')}  |  $rooms', style: const TextStyle(fontFamily: T.ui, fontSize: 13, fontWeight: FontWeight.w700, color: C.navy2))])),
        Column(children: [Text('${x.m.length}', style: const TextStyle(fontFamily: T.display, fontWeight: FontWeight.w700, fontSize: 20, color: C.navy)), Text('meeting${x.m.length > 1 ? 's' : ''}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: C.muted))]),
        const SizedBox(width: 10), AnimatedRotation(turns: open ? .5 : 0, duration: const Duration(milliseconds: 200), child: const Icon(Ic.caret, color: C.navy2)),
      ]))),
      if (open) Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 12), child: Column(children: [for (var mi = 0; mi < x.m.length; mi++) _meeting(context, x, si, mi)])),
    ])));
  }
  Widget _meeting(BuildContext context, Subject x, int si, int mi) {
    final s = context.wf, m = x.m[mi], key = '$si-$mi', edited = s.lastEdit?.key == key, day = s.data.day(m.day);
    if (editKey == key) {
      return Container(margin: const EdgeInsets.only(top: 8), padding: const EdgeInsets.all(14), decoration: cardDeco(color: C.cream, border: C.navy2), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Edit ${x.code} · $day', style: T.h3), const SizedBox(height: 12),
        const Text('Room', style: T.label), const SizedBox(height: 6), TextField(controller: room, autofocus: true, decoration: fieldDeco('')), const SizedBox(height: 12),
        Row(children: [Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Starts', style: T.label), const SizedBox(height: 6), TextField(controller: start, decoration: fieldDeco(''))])), const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Ends', style: T.label), const SizedBox(height: 6), TextField(controller: end, decoration: fieldDeco(''))]))]),
        if (editError != null) ...[const SizedBox(height: 12), NoteBox(Text(editError!), kind: NK.warn)],
        const SizedBox(height: 12),
        Row(children: [Expanded(child: Btn('Cancel', kind: BK.outline, small: true, onTap: () => setState(() { editKey = null; editError = null; }))), const SizedBox(width: 10),
          Expanded(child: Btn('Save meeting', small: true, onTap: () {
            final prev = m.copy();
            final nextStart = start.text.trim().isEmpty ? prev.start : start.text.trim();
            final nextEnd = end.text.trim().isEmpty ? prev.end : end.text.trim();
            // Only validated times are stored; an unparsed time would throw later in mins().
            final from = tryParseClassMinutes(nextStart), to = tryParseClassMinutes(nextEnd);
            if (from == null || to == null || to <= from) {
              setState(() => editError = 'Use times like 7:00 AM, with the end after the start.');
              return;
            }
            s.update(() { final D = s.draftOf(); D[si].m[mi] = Meeting(prev.day, nextStart, nextEnd, room.text.trim().isEmpty ? prev.room : room.text.trim());
              s.lastEdit = (key: key, prev: prev, label: '${x.code} $day'); });
            setState(() { editKey = null; editError = null; });
          }))]),
      ]));
    }
    return Column(children: [
      Container(margin: const EdgeInsets.only(top: 8), padding: const EdgeInsets.fromLTRB(14, 10, 4, 10), decoration: cardDeco(color: edited ? C.goldSoft : C.cream, border: edited ? C.goldLine : C.line, r: 14),
        child: Row(children: [Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(day, style: T.h3.copyWith(fontSize: 15)), Text(range(m.start, m.end), style: T.small)])), Text(m.room, style: T.room(22)),
          IconBtn(Ic.edit, label: 'Edit ${x.code} $day', onTap: () => setState(() { editKey = key; editError = null; room.text = m.room; start.text = m.start; end.text = m.end; }))])),
      if (edited) Padding(padding: const EdgeInsets.only(top: 8), child: NoteBox(Text('Updated ${s.lastEdit!.label}.'), kind: NK.ok, icon: Ic.check,
          trailing: LinkBtn('Undo', icon: Ic.undo, onTap: () => s.update(() { s.draftOf()[si].m[mi] = s.lastEdit!.prev; s.lastEdit = null; })))),
    ]);
  }
}

/* ---------- 33 add a class by hand ---------- */
class ManualScreen extends StatefulWidget { const ManualScreen({super.key}); @override State<ManualScreen> createState() => _ManualState(); }
class _ManualState extends State<ManualScreen> {
  int d0 = 3; final subject = TextEditingController(), start = TextEditingController(), end = TextEditingController(), room = TextEditingController(), professor = TextEditingController();
  String? error;
  bool saving = false;
  @override
  void dispose() {
    for (final controller in [subject, start, end, room, professor]) { controller.dispose(); }
    super.dispose();
  }
  @override
  Widget build(BuildContext context) {
    final s = context.wf;
    Widget f(String l, TextEditingController c, String ph) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(l, style: T.label), const SizedBox(height: 8), TextField(controller: c, decoration: fieldDeco(ph))]);
    return Screen(child: Column(children: [const TopBar(title: 'Add a class', back: '/home'),
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 28), children: [
        Text('Add a class', style: T.h1()), const SizedBox(height: 16),
        f('Subject', subject, 'e.g. CIT 213 Human Computer Interaction 2'), const SizedBox(height: 16),
        const Text('Day', style: T.label), const SizedBox(height: 8),
        Seg([for (var k = 1; k <= 7; k++) s.data.day(k).substring(0, 3)], selected: d0 - 1, onTap: (i) => setState(() => d0 = i + 1)), const SizedBox(height: 16),
        Row(children: [Expanded(child: f('Starts', start, '7:00 AM')), const SizedBox(width: 10), Expanded(child: f('Ends', end, '10:00 AM'))]), const SizedBox(height: 16),
        f('Room', room, 'e.g. ICT 306'), const SizedBox(height: 16),
        f('Professor (optional)', professor, 'e.g. Prof. Ana Reyes'), const SizedBox(height: 16),
        if (error != null) NoteBox(Text(error!), kind: NK.warn),
        Btn(saving ? 'Saving…' : 'Save class', wide: true, onTap: () async {
          if (saving) return;
          final subj = subject.text.trim(), r = room.text.trim(), begins = start.text.trim().toUpperCase(), ends = end.text.trim().toUpperCase(), prof = professor.text.trim();
          final time = RegExp(r'^(?:[1-9]|1[0-2])(?::[0-5]\d)? [AP]M$');
          // Demo validates too: an unparsed time would otherwise reach mins() and throw.
          if (subj.isEmpty || r.isEmpty || !time.hasMatch(begins) || !time.hasMatch(ends) || mins(ends) <= mins(begins)) {
            setState(() => error = 'Enter a subject and room, and use times like 7:00 AM with the end after the start.');
            return;
          }
          final account = s.timetable;
          if (account != null) {
            setState(() {
              saving = true;
              error = null;
            });
            try {
              if (account.userId == null && !await signInForTimetable(context, account, auth: s.studentAuth)) return;
              if (!mounted) return;
              String clock(String value) {
                final minutes = mins(value);
                return '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';
              }
              await s.importScheduleClasses([ClassSession(
                id: newScheduleId(), subject: subj, weekday: d0,
                start: clock(begins), end: clock(ends), roomCodeRaw: r,
                professor: prof.isEmpty ? null : prof,
              )]);
              if (context.mounted) context.go('/schedule?view=week&day=$d0');
            } catch (_) {
              if (mounted) setState(() => error = 'The class couldn’t be saved to your account. Try again.');
            } finally {
              if (mounted) setState(() => saving = false);
            }
            return;
          }
          s.update(() {
            s.saved ??= s.demo ? s.copySchedule() : [];
            if (s.demo) s.signed = true;
            if (subj.isNotEmpty && r.isNotEmpty) {
              final parts = subj.split(RegExp(r'\s+(?=[A-Z][a-z])'));
              final meeting = Meeting(d0, begins.isEmpty ? '7:00 AM' : begins, ends.isEmpty ? '8:00 AM' : ends, r, professor: prof.isEmpty ? null : prof);
              final existing = s.demo ? null : s.saved!.where((x) => x.code == parts.first).firstOrNull;
              if (existing != null) {
                existing.m.add(meeting);
                sortSubjectMeetings(existing.m);
              } else {
                s.saved!.add(Subject(parts.first, parts.length > 1 ? parts.skip(1).join(' ') : subj, null, [meeting]));
              }
            }
            s.toast = 'Class saved';
          });
          context.go(s.demo ? '/schedule' : '/schedule?view=week&day=$d0');
        }),
        const Center(child: LinkBtn('Cancel', to: '/home')),
      ]))]));
  }
}

/* ---------- 12–14 schedule ---------- */
class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({super.key, this.view, this.day, this.saved = false});
  final String? view;
  final int? day;
  final bool saved;

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  Timer? _clock;
  @override
  void initState() {
    super.initState();
    final state = context.wfr;
    if (state.demo) state.saved ??= state.copySchedule();
    _syncRoutePrefs(state);
    if (!state.demo) _clock = Timer.periodic(const Duration(seconds: 30), (_) { if (mounted) setState(() {}); });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final current = context.wfr;
      if (current.timetable?.userId != null) current.refreshSchedule();
    });
  }
  @override
  void didUpdateWidget(covariant ScheduleScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.view != oldWidget.view || widget.day != oldWidget.day) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncRoutePrefs(context.wfr);
      });
    }
  }
  void _syncRoutePrefs(WFState state) {
    final week = (widget.view ?? state.view) == 'week';
    final selectedDay = (widget.day ?? state.weekDay).clamp(1, 7);
    state.view = week ? 'week' : 'today';
    state.weekDay = selectedDay;
  }
  @override
  void dispose() { _clock?.cancel(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final state = context.wf;
    final data = state.data;
    final week = (widget.view ?? state.view) == 'week';
    final selectedDay = (widget.day ?? state.weekDay).clamp(1, 7);
    final showDay = week ? selectedDay : state.todayDay;
    final schedule = state.saved ?? (state.demo ? state.copySchedule() : <Subject>[]);
    final items = state.upcoming(day: showDay);
    final total = schedule.fold<int>(0, (count, subject) => count + subject.m.length);
    final account = state.timetable;
    final showTimeline = state.demo || total > 0;
    final includeSunday = selectedDay == 7 || schedule.any((s) => s.m.any((m) => m.day == 7));
    final lastEnd = items.isEmpty ? 0 : items.map((it) => mins(it.m.end)).reduce((a, b) => a > b ? a : b);
    final summary = items.isEmpty ? 'No classes scheduled' : '${items.length} ${items.length == 1 ? 'class' : 'classes'}, ${items.first.m.start} to ${fmtMin(lastEnd)}';
    final switcher = Seg(const ['Today', 'Week'], small: true, selected: week ? 1 : 0,
      onTap: (index) => context.go(index == 0 ? '/schedule?view=today' : '/schedule?view=week&day=$selectedDay'));
    return Screen(
      tab: Tab4.schedule,
      child: Column(children: [
        const LockupBar(subtitle: 'WVSU · SCHEDULE'),
        Expanded(child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 110),
          children: [
            const Text('MY TIMETABLE', style: T.eyebrow),
            const SizedBox(height: 4),
            LayoutBuilder(builder: (context, constraints) {
              final title = Text('My schedule', style: T.h1(32));
              return constraints.maxWidth < 340 || MediaQuery.textScalerOf(context).scale(1) > 1.1
                ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [title, const SizedBox(height: 10), switcher])
                : Row(children: [Expanded(child: title), const SizedBox(width: 10), switcher]);
            }),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: Text(
                total > 0
                    ? '${schedule.length} ${schedule.length == 1 ? 'subject' : 'subjects'} · $total weekly ${total == 1 ? 'meeting' : 'meetings'}'
                    : (state.scheduleLoading || state.scheduleError != null)
                        ? 'Saved timetable'
                        : 'Your timetable is empty',
                style: T.small,
              )),
              if (!state.demo && account?.userId != null && state.scheduleError == null)
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: Material(
                    color: Colors.white,
                    shape: const StadiumBorder(side: BorderSide(color: C.line2)),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: state.scheduleLoading ? null : state.refreshSchedule,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.refresh, size: 15, color: state.scheduleLoading ? C.muted : C.navy2),
                          const SizedBox(width: 5),
                          Text('Refresh timetable', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: state.scheduleLoading ? C.muted : C.navy2)),
                        ]),
                      ),
                    ),
                  ),
                ),
            ]),
            const SizedBox(height: 14),
            if (state.demo && widget.saved)
              const NoteBox(Text('Schedule saved.'), kind: NK.ok, icon: Ic.check),
            if (!state.demo) ...[
              const _TimetableStatus(),
              if (total == 0 && !state.scheduleLoading && state.scheduleError == null) ...[
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: cardDeco(r: 22, shadow: true),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      Container(width: 44, height: 44, decoration: BoxDecoration(color: C.blueSoft, borderRadius: BorderRadius.circular(14)),
                        child: const Icon(Ic.cal, color: C.navy2, size: 22)),
                      const SizedBox(width: 14),
                      const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Add your classes', style: T.h3),
                        SizedBox(height: 2),
                        Text('Upload a PDF or photo to build your weekly rail.', style: T.small),
                      ])),
                    ]),
                    const SizedBox(height: 16),
                    const Btn('Upload timetable', icon: Ic.photo, wide: true, to: '/scan'),
                    const SizedBox(height: 4),
                    const Center(child: LinkBtn('Add a class by hand', to: '/manual')),
                  ]),
                ),
              ],
            ],
            if (showTimeline) ...[
              if (week) ...[
                Row(children: [
                  for (var k = 1; k <= (includeSunday ? 7 : 6); k++)
                    Expanded(child: Padding(
                      padding: EdgeInsets.only(right: k == (includeSunday ? 7 : 6) ? 0 : 6),
                      child: _WeekDay(k, on: k == selectedDay, ms: [
                        for (final subject in schedule)
                          ...subject.m.where((meeting) => meeting.day == k),
                      ]),
                    )),
                ]),
                const SizedBox(height: 18),
              ],
              Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                Expanded(child: Text(week ? data.day(showDay) : 'Today · ${data.day(showDay)}', style: T.h2)),
                if (items.isNotEmpty) Text(summary, style: T.small),
              ]),
              if (items.indexed.any((entry) => items.take(entry.$1).any((other) => mins(other.m.end) > mins(entry.$2.m.start)))) ...[
                const SizedBox(height: 10),
                const NoteBox(Text('Some classes overlap. Tap a class to check its time and room.'), kind: NK.warn),
              ],
              const SizedBox(height: 14),
              if (items.isNotEmpty)
                _Rail(items: items, isToday: !week)
              else
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: cardDeco(color: C.sand, border: C.line2, r: 20),
                  child: Column(children: [
                    const Icon(Ic.cal, color: C.muted, size: 26),
                    const SizedBox(height: 8),
                    Text('No classes on ${data.day(showDay)}', style: T.h3),
                    const SizedBox(height: 4),
                    const Text('Pick another day above to see its classes.', style: T.small, textAlign: TextAlign.center),
                  ]),
                ),
            ],
            if (!state.demo && (total > 0 || account != null)) ...[
              const SizedBox(height: 24),
              Container(
                decoration: cardDeco(r: 20, shadow: true),
                clipBehavior: Clip.antiAlias,
                child: Material(
                  color: Colors.transparent,
                  child: ExpansionTile(
                    leading: Container(width: 36, height: 36, decoration: BoxDecoration(color: C.blueSoft, borderRadius: BorderRadius.circular(10)),
                      child: const Icon(Icons.tune, color: C.navy2, size: 18)),
                    title: const Text('Manage timetable', style: T.h3),
                    subtitle: Text(total > 0 ? 'Add, edit, replace or delete classes' : 'Sync your account schedule', style: T.small),
                    shape: const Border(),
                    collapsedShape: const Border(),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (total > 0 || state.scheduleError != null) ...[
                        const Btn('Upload additional classes', icon: Ic.photo, wide: true, to: '/scan'),
                        const SizedBox(height: 8),
                        const Btn('Replace timetable', icon: Icons.swap_horiz, kind: BK.outline, wide: true, to: '/scan?replace=1'),
                        const Center(child: LinkBtn('Add a class by hand', to: '/manual')),
                      ],
                      if (account != null && account.userId == null)
                        TextButton(
                          onPressed: () => signInForTimetable(context, account, auth: state.studentAuth),
                          child: const Text('Sign in to sync your classes'),
                        ),
                    ],
                  ),
                ),
              ),
            ],
            if (state.demo) const Center(child: LinkBtn('Scan a new timetable', to: '/scan')),
          ],
        )))),
      ]),
    );
  }
}
class _TimetableStatus extends StatelessWidget {
  const _TimetableStatus();

  @override
  Widget build(BuildContext context) {
    final state = context.wf;
    if (state.scheduleLoading) {
      return const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Loading your saved timetable…', style: T.small),
          SizedBox(height: 8),
          LinearProgressIndicator(),
        ],
      );
    }
    final message = state.scheduleError;
    if (message == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        NoteBox(Text(message), kind: NK.warn),
        TextButton(
          onPressed: state.refreshSchedule,
          child: const Text('Retry timetable'),
        ),
      ],
    );
  }
}

class _WeekDay extends StatelessWidget {
  const _WeekDay(this.k, {required this.on, required this.ms}); final int k; final bool on; final List<Meeting> ms;
  @override
  Widget build(BuildContext context) {
    final s = context.wf, d = s.data, today = k == s.todayDay;
    final meetings = (s.saved ?? <Subject>[]).expand((subject) => subject.m);
    final s0 = meetings.fold<int>(420, (a, m) => mins(m.start) < a ? mins(m.start) : a);
    final s1 = meetings.fold<int>(1080, (a, m) => mins(m.end) > a ? mins(m.end) : a);
    return Semantics(selected: on, button: true, label: '${d.day(k)}, ${ms.length} classes', child: GestureDetector(onTap: () => context.go('/schedule?view=week&day=$k'), child: Container(padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(color: on ? C.navy2 : Colors.white, borderRadius: BorderRadius.circular(16), border: on ? null : Border.all(color: C.line)),
      child: Column(children: [Text(d.day(k).substring(0, 3), style: TextStyle(fontFamily: T.ui, fontWeight: FontWeight.w700, fontSize: 13.5, color: on ? Colors.white : C.ink)),
        SizedBox(height: 8, child: today ? Center(child: Container(width: 4, height: 4, decoration: const BoxDecoration(color: C.gold, shape: BoxShape.circle))) : null),
        Container(width: 14, height: 64, decoration: BoxDecoration(color: on ? const Color(0x2EFFFFFF) : C.sand, borderRadius: BorderRadius.circular(7)), clipBehavior: Clip.antiAlias,
          child: Stack(children: [for (final m in ms) Positioned(left: 2, right: 2, top: (mins(m.start) - s0) / (s1 - s0) * 64, height: ((mins(m.end) - mins(m.start)) / (s1 - s0) * 64).clamp(3, 64), child: Container(decoration: BoxDecoration(color: on ? C.gold : C.navy2, borderRadius: BorderRadius.circular(3))))])),
        const SizedBox(height: 6), Text(ms.isEmpty ? '–' : '${ms.length}', style: TextStyle(fontFamily: T.ui, fontSize: 12, fontWeight: FontWeight.w700, color: on ? const Color(0xFFD5DEF2) : C.muted))]))));
  }
}
class _Rail extends StatelessWidget {
  const _Rail({required this.items, required this.isToday}); final List<Item> items; final bool isToday;
  @override
  Widget build(BuildContext context) {
    final s = context.wf, now = s.currentMinutes, first = mins(items.first.m.start), last = items.map((it) => mins(it.m.end)).reduce((a, b) => a > b ? a : b);
    // Assign every meeting a column without dropping the reference timeline for overlaps.
    final laneEnds = <int>[];
    final lanes = <Item, int>{};
    for (final item in items) {
      var lane = laneEnds.indexWhere((end) => end <= mins(item.m.start));
      if (lane < 0) { lane = laneEnds.length; laneEnds.add(0); }
      laneEnds[lane] = mins(item.m.end);
      lanes[item] = lane;
    }
    final laneCount = laneEnds.length;
    final start = first < 420 ? first : 420;
    final s0 = ((isToday && now < start && now >= start - 60 ? now : start) ~/ 60) * 60, s1 = ((last > 1080 ? last : 1080) + 59) ~/ 60 * 60; const k = 1.05;
    double y(int m) => (m - s0) * k;
    final next = isToday ? items.where((it) => mins(it.m.start) > now).firstOrNull : null;
    return LayoutBuilder(builder: (context, size) => SizedBox(height: (s1 - s0) * k + 8, child: Stack(clipBehavior: Clip.none, children: [
      for (var h = s0; h <= s1; h += 60) Positioned(left: 0, right: 0, top: y(h) - 8, child: Row(children: [SizedBox(width: 52, child: Text('${fmtShort(h)} ${h < 720 ? 'AM' : 'PM'}', style: const TextStyle(fontFamily: T.ui, fontSize: 11.5, fontWeight: FontWeight.w700, color: C.muted))),
        Expanded(child: Container(height: 1, color: C.line))])),
      for (var i = 1; i < items.length; i++) if (laneCount == 1 && mins(items[i].m.start) - mins(items[i - 1].m.end) >= 30) Builder(builder: (_) { final a = mins(items[i - 1].m.end), b = mins(items[i].m.start), g = b - a;
        return Positioned(left: 52, right: 0, top: y(a), height: (b - a) * k - 6, child: Container(alignment: Alignment.center, decoration: BoxDecoration(color: const Color(0x1FD5C8AE), borderRadius: BorderRadius.circular(14), border: Border.all(color: C.line, width: 1.5)),
          child: Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), decoration: BoxDecoration(color: C.cream, borderRadius: BorderRadius.circular(8)), child: Text('Free for ${g >= 60 ? '${g ~/ 60} h${g % 60 > 0 ? ' ${g % 60} min' : ''}' : '$g min'}', style: const TextStyle(fontFamily: T.ui, fontSize: 12.5, fontWeight: FontWeight.w700, color: C.muted))))); }),
      for (final it in items) Builder(builder: (_) { final a = mins(it.m.start), b = mins(it.m.end), isNext = it == next, past = isToday && b <= now, onNow = isToday && a <= now && b > now, mv = s.movedNote(it.x.code, it.mi);
        final prof = it.m.professor?.trim();
        final hasProf = prof != null && prof.isNotEmpty;
        return Positioned(left: 52 + lanes[it]! * (size.maxWidth - 52) / laneCount, width: (size.maxWidth - 52) / laneCount - (laneCount > 1 ? 4 : 0), top: y(a), height: ((b - a) * k - 6).clamp(28.0, double.infinity), child: Opacity(opacity: past ? .55 : 1, child: MouseRegion(cursor: SystemMouseCursors.click, child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            boxShadow: isNext
                ? const [BoxShadow(color: Color(0x2EF3B53A), blurRadius: 14, offset: Offset(0, 6))]
                : const [BoxShadow(color: Color(0x0D132D6B), blurRadius: 10, offset: Offset(0, 4))],
          ),
          child: Material(borderRadius: BorderRadius.circular(16), clipBehavior: Clip.antiAlias, color: isNext ? C.goldSoft : onNow ? C.blueSoft : Colors.white,
            child: InkWell(onTap: () => context.push('/class/${enc(it.x.code)}/${it.mi}'), child: Container(padding: EdgeInsets.symmetric(horizontal: laneCount > 1 ? 6 : 12, vertical: b - a < 45 ? 2 : (hasProf && b - a < 68 ? 4 : 10)), decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: isNext ? C.gold : onNow ? C.blue : const Color(0x14132D6B), width: isNext || onNow ? 1.5 : 1)),
              child: LayoutBuilder(builder: (context, constraints) {
                final scale = MediaQuery.textScalerOf(context).scale(1);
                final compact = constraints.maxHeight < 66 * scale;
                final narrow = constraints.maxWidth < 140;
                final code = '${it.x.code}${isNext ? ' · next' : onNow ? ' · now' : ''}';
                final room = it.m.room.isEmpty ? 'TBA' : it.m.room;
                return Semantics(button: true, label: '$code, ${it.x.title}, $room, ${range(it.m.start, it.m.end)}${hasProf ? ', Your professor: $prof' : ''}', child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: compact ? MainAxisAlignment.center : MainAxisAlignment.start, children: [
                  if (compact) ...[
                    Row(children: [
                      if (!narrow) ...[Text(code, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: T.ui, fontWeight: FontWeight.w700, fontSize: 12.5, color: C.ink)), const SizedBox(width: 6)],
                      Expanded(child: Text(it.x.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: T.ui, fontWeight: narrow ? FontWeight.w700 : FontWeight.w500, fontSize: 12.5, color: narrow ? C.ink : C.body))),
                      const SizedBox(width: 6),
                      ConstrainedBox(constraints: BoxConstraints(maxWidth: constraints.maxWidth * .38), child: Text(room, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.right, style: T.room(narrow ? 14 : 16))),
                    ]),
                    if (!narrow && hasProf && constraints.maxHeight >= 38 * scale) ...[
                      const SizedBox(height: 1),
                      Flexible(child: Row(children: [
                        const Icon(Icons.person_outline, size: 12, color: C.muted),
                        const SizedBox(width: 3),
                        Expanded(child: Text('Your professor: $prof', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: T.ui, fontSize: 11.5, fontWeight: FontWeight.w600, color: C.muted))),
                      ])),
                    ],
                  ] else if (narrow) ...[
                    Text(code, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.h3),
                    Text(room, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.room(18)),
                    Flexible(child: Text(it.x.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: T.ui, fontSize: 12.5, color: C.body))),
                    if (hasProf) Flexible(child: Text('Prof: $prof', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: T.ui, fontSize: 11, fontWeight: FontWeight.w600, color: C.muted))),
                  ] else Row(children: [Expanded(child: Text(code, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: T.ui, fontWeight: FontWeight.w700, fontSize: 15.5, color: C.ink))),
                    const SizedBox(width: 6), ConstrainedBox(constraints: BoxConstraints(maxWidth: constraints.maxWidth * .43), child: Text(room, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.right, style: T.room(22)))]),
                  if (!compact && !narrow) ...[
                    if (mv != null) Text('Moved from ${mv.from} today', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: C.warn)),
                    const SizedBox(height: 3),
                    Flexible(child: Text(it.x.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: T.ui, fontSize: 13.5, height: 1.3, color: C.body))),
                    const SizedBox(height: 6),
                    Row(children: [
                      Text(range(it.m.start, it.m.end), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: T.ui, fontSize: 13, fontWeight: FontWeight.w700, color: isNext ? C.warn : C.blue)),
                      if (hasProf) ...[
                        const SizedBox(width: 8),
                        const Icon(Icons.person_outline, size: 13, color: C.muted),
                        const SizedBox(width: 3),
                        Expanded(child: Text('Your professor: $prof', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: T.ui, fontSize: 12, fontWeight: FontWeight.w600, color: C.muted))),
                      ],
                    ]),
                  ],
                ]));
              })))))))); }),
      if (isToday && now >= s0 && now <= s1) Positioned(left: 42, right: -4, top: y(now) - 1, child: Row(children: [Container(width: 10, height: 10, decoration: const BoxDecoration(color: C.gold, shape: BoxShape.circle)), Expanded(child: Container(height: 2, color: C.goldDeep)),
        Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2), decoration: BoxDecoration(color: C.goldDeep, borderRadius: BorderRadius.circular(8)), child: Text(fmtMin(now), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white)))])),
    ])));
  }
}

/* ---------- 15–16 class ---------- */
class ClassScreen extends StatelessWidget {
  const ClassScreen({super.key, required this.code, required this.mi, this.flash = false, this.fromAnswer = false}); final String code; final int mi; final bool flash, fromAnswer;
  @override
  Widget build(BuildContext context) {
    final s = context.wf, d = s.data, list = s.saved ?? (s.demo ? s.copySchedule() : <Subject>[]);
    final x = list.where((c) => c.code == code).firstOrNull ?? (s.demo ? s.copySchedule().elementAtOrNull(1) : null);
    final m = x?.m.elementAtOrNull(mi) ?? (s.demo ? x?.m.firstOrNull : null);
    if (x == null || m == null) return const UnavailableScreen('Class details', 'This class meeting is not in your saved schedule.', back: '/schedule');
    final bid = d.catalog.buildingFor(m.room), b = d.places[bid], mv = s.movedNote(x.code, mi);
    Future<void> openEditDetails() async {
      final edited = await showDialog<bool>(
        context: context,
        builder: (_) => _ClassDetailsDialog(state: s, subject: x, index: mi),
      );
      if (edited == true && context.mounted) context.go('/schedule');
    }
    Future<void> openDeleteClass() async {
      final deleted = await showDialog<bool>(
        context: context,
        builder: (_) => _DeleteClassDialog(state: s, subject: x, index: mi),
      );
      if (deleted == true && context.mounted) {
        s.showToast('Class deleted');
        context.go('/schedule');
      }
    }
    Widget tile(String l, Widget v, {VoidCallback? onTap}) => Expanded(
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: TweenAnimationBuilder<Color?>(
            key: ValueKey('$mi$l'),
            tween: ColorTween(begin: flash ? C.goldSoft : Colors.white, end: Colors.white),
            duration: const Duration(milliseconds: 900),
            builder: (_, c, child) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(18), border: Border.all(color: C.line)),
              child: child,
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text(l, style: T.label),
                if (onTap != null) ...[const Spacer(), const Icon(Icons.edit_outlined, size: 14, color: C.navy2)],
              ]),
              const SizedBox(height: 6),
              v,
            ]),
          ),
        ),
      ),
    );
    return Screen(tab: Tab4.schedule, child: Column(children: [TopBar(title: x.code, backLabel: fromAnswer ? 'Answer' : 'Schedule', back: '/schedule'),
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 110), children: [
        Text(x.title, style: T.h1()), const SizedBox(height: 8), Text('${x.code} · ${x.m.length} meetings a week', style: T.small), const SizedBox(height: 16),
        Seg([for (final q in x.m) d.day(q.day)], selected: mi, onTap: (i) => context.replace('/class/${enc(x.code)}/$i?flash=1')), const SizedBox(height: 16),
        Row(children: [tile('TIME', Text(range(m.start, m.end), style: T.h2), onTap: openEditDetails), const SizedBox(width: 10), tile('ROOM', Text(m.room.isEmpty ? 'TBA' : m.room, style: T.room()), onTap: openEditDetails)]),
        const SizedBox(height: 14),
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: CardBox(
            shadow: true,
            pad: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            onTap: openEditDetails,
            child: Row(children: [
              Container(width: 40, height: 40, decoration: BoxDecoration(color: C.blueSoft, borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.edit_outlined, color: C.navy2, size: 20)),
              const SizedBox(width: 12),
              const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Edit class details', style: T.h3),
                Text('Code, description, time, and room', style: T.small),
              ])),
              const Icon(Ic.chev, color: C.navy2),
            ]),
          ),
        ),
        const SizedBox(height: 10),
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: CardBox(
            shadow: true,
            pad: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            onTap: () => showDialog<void>(
              context: context, builder: (_) => _ProfessorDialog(state: s, subject: x, current: m.professor),
            ),
            child: Row(children: [
              Container(width: 40, height: 40, decoration: BoxDecoration(color: C.goldSoft, borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.person_outline, color: C.goldDeep, size: 20)),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(m.professor ?? 'Add a professor', style: T.h3),
                Text(m.professor == null ? 'Assign a professor for this subject' : 'Your professor for this class', style: T.small),
              ])),
              const Icon(Icons.edit_outlined, color: C.navy2, size: 18),
            ]),
          ),
        ),
        const SizedBox(height: 10),
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: CardBox(
            shadow: true,
            pad: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            onTap: openDeleteClass,
            child: Row(children: [
              Container(width: 40, height: 40, decoration: BoxDecoration(color: const Color(0xFFFDECEC), borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.delete_outline, color: C.err, size: 20)),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Delete class', style: TextStyle(fontFamily: T.ui, fontSize: 15.5, fontWeight: FontWeight.w700, color: C.err)),
                Text(x.m.length > 1 ? 'Remove this meeting or the whole subject' : 'Remove from your schedule', style: T.small),
              ])),
              const Icon(Ic.chev, color: C.err),
            ]),
          ),
        ),
        if (mv != null) ...[const SizedBox(height: 16), NoteBox(rich('Today only: moved from **${mv.from}** to **${mv.to}**.', style: const TextStyle(fontFamily: T.ui, fontSize: 14, color: Color(0xFF5C3A00))), kind: NK.warn, icon: Ic.alert)],
        const SizedBox(height: 16), Text('${b?['name'] ?? 'Building not recorded'} · ${d.day(m.day)}s', style: T.body), const SizedBox(height: 16),
        Btn('Find classroom', icon: Ic.pin, wide: true, to: bid != null ? '/map/place/$bid?room=${enc(m.room)}&from=class' : '/map?q=${enc(m.room)}'), const SizedBox(height: 12),
        Btn(s.demo ? 'Ask about this class' : 'Ask about campus', kind: BK.outline, wide: true, onTap: () => openAsk(context)),
      ]))]));
  }
}

class _ClassDetailsDialog extends StatefulWidget {
  const _ClassDetailsDialog({required this.state, required this.subject, required this.index});
  final WFState state;
  final Subject subject;
  final int index;

  @override
  State<_ClassDetailsDialog> createState() => _ClassDetailsDialogState();
}

class _ClassDetailsDialogState extends State<_ClassDetailsDialog> {
  final form = GlobalKey<FormState>();
  late final code = TextEditingController(text: widget.subject.code);
  late final description = TextEditingController(text: widget.subject.title);
  late final room = TextEditingController(text: widget.subject.m[widget.index].room);
  late final start = TextEditingController(text: widget.subject.m[widget.index].start);
  late final end = TextEditingController(text: widget.subject.m[widget.index].end);
  late int day = widget.subject.m[widget.index].day;
  bool saving = false;
  String? error;

  @override
  void dispose() {
    code.dispose();
    description.dispose();
    room.dispose();
    start.dispose();
    end.dispose();
    super.dispose();
  }

  Future<void> pickTime(TextEditingController controller) async {
    final current = tryParseClassMinutes(controller.text) ?? 8 * 60;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
    );
    if (picked != null && mounted) {
      setState(() => controller.text = fmtMin(picked.hour * 60 + picked.minute));
    }
  }

  Future<void> save() async {
    if (saving || !form.currentState!.validate()) return;
    setState(() { saving = true; error = null; });
    try {
      await widget.state.editClassDetails(
        widget.subject,
        widget.index,
        description.text,
        room.text,
        newCode: code.text,
        day: day,
        start: start.text,
        end: end.text,
      );
      if (mounted) Navigator.pop(context, true);
    } on FormatException catch (e) {
      if (mounted) {
        setState(() {
          saving = false;
          error = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          saving = false;
          error = 'Couldn’t save the class. Reload your timetable and try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final days = widget.state.data;
    return AlertDialog(
      title: const Text('Edit class details'),
      scrollable: true,
      content: Form(
        key: form,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextFormField(
            controller: code,
            enabled: !saving,
            maxLength: 24,
            decoration: const InputDecoration(labelText: 'Class code', helperText: 'Applies to this subject'),
          ),
          TextFormField(
            controller: description,
            enabled: !saving,
            maxLength: 150,
            decoration: const InputDecoration(labelText: 'Class description', helperText: 'Applies to this subject'),
            validator: (value) => value == null || value.trim().isEmpty ? 'Enter a description' : null,
          ),
          DropdownButtonFormField<int>(
            initialValue: day,
            decoration: const InputDecoration(labelText: 'Day', helperText: 'Applies to this meeting'),
            items: [for (var k = 1; k <= 7; k++) DropdownMenuItem(value: k, child: Text(days.day(k)))],
            onChanged: saving ? null : (v) => setState(() => day = v ?? day),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: start,
            enabled: !saving,
            decoration: InputDecoration(
              labelText: 'Start time',
              hintText: '8:00 AM',
              suffixIcon: IconButton(
                tooltip: 'Pick start time',
                onPressed: saving ? null : () => pickTime(start),
                icon: const Icon(Icons.schedule),
              ),
            ),
            validator: (value) => value == null || tryParseClassMinutes(value) == null ? 'Use time like 8:00 AM' : null,
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: end,
            enabled: !saving,
            decoration: InputDecoration(
              labelText: 'End time',
              hintText: '9:30 AM',
              suffixIcon: IconButton(
                tooltip: 'Pick end time',
                onPressed: saving ? null : () => pickTime(end),
                icon: const Icon(Icons.schedule),
              ),
            ),
            validator: (value) {
              final endMin = value == null ? null : tryParseClassMinutes(value);
              if (endMin == null) return 'Use time like 9:30 AM';
              final startMin = tryParseClassMinutes(start.text);
              if (startMin != null && endMin <= startMin) return 'End must be after start';
              return null;
            },
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: room,
            enabled: !saving,
            maxLength: 60,
            decoration: const InputDecoration(labelText: 'Classroom code', helperText: 'Applies to this meeting'),
          ),
          if (error != null) NoteBox(Text(error!), kind: NK.warn),
        ]),
      ),
      actions: [
        TextButton(onPressed: saving ? null : () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: saving ? null : save, child: Text(saving ? 'Saving…' : 'Save changes')),
      ],
    );
  }
}

class _DeleteClassDialog extends StatefulWidget {
  const _DeleteClassDialog({required this.state, required this.subject, required this.index});
  final WFState state;
  final Subject subject;
  final int index;

  @override
  State<_DeleteClassDialog> createState() => _DeleteClassDialogState();
}

class _DeleteClassDialogState extends State<_DeleteClassDialog> {
  bool deleting = false;
  String? error;

  Future<void> runDelete({required bool allMeetings}) async {
    if (deleting) return;
    setState(() { deleting = true; error = null; });
    try {
      if (allMeetings) {
        await widget.state.deleteSubject(widget.subject);
      } else {
        await widget.state.deleteClassMeeting(widget.subject, widget.index);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() {
          deleting = false;
          error = 'Couldn’t delete the class. Reload your timetable and try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final subject = widget.subject;
    final meeting = subject.m[widget.index];
    final dayLabel = widget.state.data.day(meeting.day);
    final multi = subject.m.length > 1;
    return AlertDialog(
      title: Text(multi ? 'Delete ${subject.code}?' : 'Delete ${subject.code}?'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          multi
              ? '${subject.code} meets ${subject.m.length} times a week. Delete only $dayLabel (${range(meeting.start, meeting.end)}) or all ${subject.m.length} meetings?'
              : 'Remove $dayLabel · ${range(meeting.start, meeting.end)} from your schedule?',
        ),
        if (error != null) ...[
          const SizedBox(height: 12),
          NoteBox(Text(error!), kind: NK.warn),
        ],
      ]),
      actions: [
        TextButton(onPressed: deleting ? null : () => Navigator.pop(context), child: const Text('Cancel')),
        if (multi)
          OutlinedButton(
            onPressed: deleting ? null : () => runDelete(allMeetings: false),
            child: Text(deleting ? 'Deleting…' : 'Delete this meeting'),
          ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: C.err, foregroundColor: Colors.white),
          onPressed: deleting ? null : () => runDelete(allMeetings: multi),
          child: Text(deleting ? 'Deleting…' : (multi ? 'Delete all ${subject.m.length}' : 'Confirm delete')),
        ),
      ],
    );
  }
}

class _ProfessorDialog extends StatefulWidget {
  const _ProfessorDialog({required this.state, required this.subject, this.current});
  final WFState state;
  final Subject subject;
  final String? current;

  @override
  State<_ProfessorDialog> createState() => _ProfessorDialogState();
}

class _ProfessorDialogState extends State<_ProfessorDialog> {
  late final name = TextEditingController(text: widget.current);
  bool saving = false;
  String? error;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (saving) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.state.editProfessor(widget.subject, name.text);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) setState(() => error = 'Couldn’t save the professor. Reload your schedule and try again.');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Professor for ${widget.subject.code}'),
    content: Column(mainAxisSize: MainAxisSize.min, children: [
      const Text('This updates all meetings for this subject. Clear the name to remove it.'),
      const SizedBox(height: 12),
      TextField(
        autofocus: true,
        enabled: !saving,
        controller: name,
        maxLength: 150,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(labelText: 'Professor name'),
        onSubmitted: (_) => save(),
      ),
      if (error != null) NoteBox(Text(error!), kind: NK.warn),
    ]),
    actions: [
      TextButton(onPressed: saving ? null : () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(onPressed: saving ? null : save, child: Text(saving ? 'Saving…' : 'Save professor')),
    ],
  );
}

/* ---------- 06D notifications ---------- */
class NotificationsScreen extends StatefulWidget { const NotificationsScreen({super.key}); @override State<NotificationsScreen> createState() => _NotesState(); }
class _NotesState extends State<NotificationsScreen> {
  late final WFState s;
  @override
  void initState() {
    super.initState(); s = context.wfr; s.saved ??= s.copySchedule();
    if (s.notes.isEmpty) { final n = s.reminderNote(); if (n != null) { s.addNote(Note('saved', 'info', '6:30 AM', 'Schedule saved', '${s.saved!.length} subjects', read: true)); s.addNote(n); s.now = s.data.reminder['at'] as int; } }
    // Opening the list marks notes read once they have been shown, persisted and notified (not silently in dispose).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && s.notes.any((n) => !n.read)) s.update(() { for (final n in s.notes) { n.read = true; } });
    });
  }
  // The screen reads the reminder state without subscribing to it, so it rebuilds itself once a change completes.
  void _toggleReminders(bool v) {
    final change = s.demo ? s.setDemoReminders(v) : v ? s.enableNotifications() : s.disableNotifications();
    setState(() {});
    change.whenComplete(() { if (mounted) setState(() {}); });
  }
  @override
  Widget build(BuildContext context) => Screen(tab: Tab4.home, child: Column(children: [const TopBar(title: 'Notifications', backLabel: 'Home', back: '/home'),
        Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 110), children: [
          Text('Notifications', style: T.h1()), const SizedBox(height: 16),
          if (s.notes.isEmpty) Container(padding: const EdgeInsets.all(18), decoration: cardDeco(color: C.sand), child: const Column(children: [Text('You’re all caught up', style: T.h3), Text('Reminders show up here.', style: T.small)]))
          else ...[const Text('Today', style: T.label), const SizedBox(height: 10), for (final n in s.notes) Padding(padding: const EdgeInsets.only(bottom: 12), child: _noteCard(context, n))],
          CardBox(pad: const EdgeInsets.all(16), child: Row(children: [Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Class reminders', style: T.h3), Text(s.notificationsWanted ? '15 min before each class' : 'Off', style: T.small)])),
            // Demo remembers the choice on this device; Live schedules or cancels the native alarms.
            Switch(value: s.notificationsWanted, activeTrackColor: C.ok, onChanged: _toggleReminders)])),
        ]))]));
  Widget _noteCard(BuildContext context, Note n) {
    if (n.kind != 'class') {
      return CardBox(pad: const EdgeInsets.all(14), child: Row(children: [Container(width: 32, height: 32, decoration: const BoxDecoration(color: C.okSoft, shape: BoxShape.circle), child: const Icon(Ic.check, color: C.ok, size: 18)), const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(n.title, style: T.h3), Text(n.body, style: T.small)])), Text(n.at, style: T.small)]));
    }
    return Container(padding: const EdgeInsets.all(16), decoration: cardDeco(border: n.read ? C.line : C.goldLine, shadow: true), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [Container(width: 34, height: 34, padding: const EdgeInsets.all(3), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(9), boxShadow: const [BoxShadow(color: Color(0x1F000000), blurRadius: 4)]), child: Image.asset('assets/wf/logo.png')),
        const SizedBox(width: 10), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Class reminder', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.ink)), Text(n.at, style: const TextStyle(fontSize: 12, color: C.muted))])),
        if (!n.read) Container(width: 10, height: 10, decoration: const BoxDecoration(color: C.gold, shape: BoxShape.circle))]),
      const SizedBox(height: 10), Text(n.title, style: const TextStyle(fontFamily: T.display, fontWeight: FontWeight.w700, fontSize: 20, color: C.navy)), const SizedBox(height: 4), Text(n.body, style: T.body),
      if (n.professor?.trim().isNotEmpty == true) ...[
        const SizedBox(height: 6),
        Row(children: [
          const Icon(Icons.person_outline, size: 15, color: C.navy2),
          const SizedBox(width: 6),
          Expanded(child: Text('Your professor: ${n.professor!.trim()}', style: T.small)),
        ]),
      ],
      const SizedBox(height: 12),
      ClipRRect(borderRadius: BorderRadius.circular(14), child: SizedBox(height: 110, child: Stack(children: [const Positioned.fill(child: MiniRoute()), if (n.room != null) Positioned(left: 8, bottom: 8, child: Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)), child: Text('CICT → ${n.room}', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: C.navy))))]))),
      const SizedBox(height: 14),
      Row(children: [Expanded(child: Btn('Show on map', icon: Ic.map, to: n.map)), const SizedBox(width: 10), Expanded(child: Btn('View class', kind: BK.outline, to: n.cls))]),
    ]));
  }
}

class LiveNotificationsScreen extends StatefulWidget {
  const LiveNotificationsScreen({super.key});
  @override
  State<LiveNotificationsScreen> createState() => _LiveNotificationsScreenState();
}

class _LiveNotificationsScreenState extends State<LiveNotificationsScreen> {
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) {
        setState(() {});
        context.wfr.markLiveAlertsRead();
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = context.wfr;
      state.markLiveAlertsRead();
      if (state.timetable?.userId != null && state.saved == null && !state.scheduleLoading) {
        state.refreshSchedule();
      }
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  String _untilText(int minutesUntil) {
    if (minutesUntil < 60) return 'in $minutesUntil min';
    final hours = minutesUntil ~/ 60, rem = minutesUntil % 60;
    return rem == 0 ? 'in $hours h' : 'in $hours h $rem min';
  }

  Widget _alertCard(BuildContext context, WFState state, LiveReminderAlert alert) {
    final item = alert.item, m = item.m, d = state.data;
    final bid = d.catalog.buildingFor(m.room), b = d.places[bid] as Map?;
    final floor = floorLabel(resolveRoom(b, m.room)?['floor'] as int?);
    final location = [if (b?['name'] != null) b!['name'] as String, if (floor != 'Floor not recorded') floor].join(' · ');
    final statusLabel = alert.inProgress
        ? (alert.minutesLeft <= 1 ? 'ENDS IN 1 MIN' : 'IN CLASS NOW · ${alert.minutesLeft} MIN LEFT')
        : 'CLASS IN ${alert.minutesUntil} MIN';
    final mapTo = bid != null ? '/map/place/$bid?room=${enc(m.room)}' : '/map?q=${enc(m.room)}';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: cardDeco(border: C.goldLine, shadow: true),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Tag(statusLabel, gold: true, leading: const Needle(size: 14)),
          const Spacer(),
          Text(range(m.start, m.end), style: T.small),
        ]),
        const SizedBox(height: 10),
        Text(item.x.code, style: const TextStyle(fontFamily: T.display, fontWeight: FontWeight.w700, fontSize: 21, color: C.navy)),
        if (item.x.title.isNotEmpty && item.x.title != item.x.code) ...[
          const SizedBox(height: 2),
          Text(item.x.title, style: T.body),
        ],
        const SizedBox(height: 8),
        Row(children: [
          const Icon(Ic.pin, size: 16, color: C.goldDeep),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              [m.room.isEmpty ? 'Room TBA' : m.room, if (location.isNotEmpty) location].join(' · '),
              style: T.small,
            ),
          ),
        ]),
        if (m.professor?.trim().isNotEmpty == true) ...[
          const SizedBox(height: 6),
          Row(children: [
            const Icon(Icons.person_outline, size: 16, color: C.navy2),
            const SizedBox(width: 6),
            Expanded(child: Text('Your professor: ${m.professor!.trim()}', style: T.small)),
          ]),
        ],
        const SizedBox(height: 12),
        Row(children: [
          if (m.room.trim().isNotEmpty) ...[
            Expanded(child: Btn('Show on map', icon: Ic.map, small: true, to: mapTo)),
            const SizedBox(width: 10),
          ],
          Expanded(child: Btn('View class', kind: BK.outline, small: true, to: '/class/${enc(item.x.code)}/${item.mi}')),
        ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.wf, d = s.data, today = s.todayDay, now = s.currentMinutes;
    final schedule = s.saved ?? <Subject>[];
    final hasClasses = schedule.any((subject) => subject.m.isNotEmpty);
    final alerts = s.liveClassAlerts();
    final urgent = alerts.where((a) => a.inProgress || a.minutesUntil <= 15).toList();
    final laterToday = alerts.where((a) => !a.inProgress && a.minutesUntil > 15).toList();
    Item? nextLater;
    var nextDay = today;
    if (hasClasses && urgent.isEmpty && laterToday.isEmpty) {
      for (var offset = 1; offset <= 7; offset++) {
        nextDay = (today + offset - 1) % 7 + 1;
        final dayItems = s.upcoming(day: nextDay);
        if (dayItems.isNotEmpty) {
          nextLater = dayItems.first;
          break;
        }
      }
    }
    return Screen(
      tab: Tab4.home,
      child: Column(children: [
        const TopBar(title: 'Notifications', backLabel: 'Home', back: '/home'),
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 110),
                children: [
                  Row(children: [
                    Expanded(child: Text('Notifications', style: T.h1())),
                    const Tag('Live updates', leading: Icon(Icons.bolt, size: 14, color: C.navy)),
                  ]),
                  const SizedBox(height: 4),
                  Text('${d.day(today)} · ${fmtMin(now)} (Asia/Manila)', style: T.small),
                  const SizedBox(height: 16),
                  if (s.scheduleLoading || (s.scheduleError != null && !hasClasses))
                    const _TimetableStatus()
                  else if (s.timetable?.userId == null && !hasClasses)
                    CardBox(
                      shadow: true,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        const Text('Sign in for live class alerts', style: T.h3),
                        const SizedBox(height: 6),
                        const Text('Sign in with your WVSU account or add classes to see real-time 15-minute reminders here.', style: T.small),
                        const SizedBox(height: 14),
                        Row(children: [
                          const Expanded(child: Btn('Go to sign-in', small: true, to: '/login')),
                          const SizedBox(width: 10),
                          Expanded(child: Btn('Add a class', kind: BK.outline, small: true, to: '/manual')),
                        ]),
                      ]),
                    )
                  else if (!hasClasses)
                    CardBox(
                      shadow: true,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        const Text('No classes in your timetable', style: T.h3),
                        const SizedBox(height: 6),
                        const Text('Upload your schedule or add classes to receive live reminders before each class.', style: T.small),
                        const SizedBox(height: 14),
                        const Btn('Add my schedule', icon: Ic.cal, wide: true, to: '/schedule'),
                      ]),
                    )
                  else ...[
                    if (urgent.isNotEmpty) ...[
                      const Text('HAPPENING NOW & STARTING SOON', style: T.label),
                      const SizedBox(height: 10),
                      for (final alert in urgent) _alertCard(context, s, alert),
                    ],
                    if (laterToday.isNotEmpty) ...[
                      const Text('LATER TODAY', style: T.label),
                      const SizedBox(height: 10),
                      ListBox([
                        for (final alert in laterToday)
                          Row2(
                            title: alert.item.x.code,
                            sub: [
                              range(alert.item.m.start, alert.item.m.end),
                              alert.item.m.room.isEmpty ? 'TBA' : alert.item.m.room,
                              if (alert.item.m.professor?.trim().isNotEmpty == true)
                                'Professor: ${alert.item.m.professor!.trim()}',
                            ].join(' · '),
                            trailing: Pill(_untilText(alert.minutesUntil), kind: PK.plain),
                            to: '/class/${enc(alert.item.x.code)}/${alert.item.mi}',
                          ),
                      ]),
                      const SizedBox(height: 16),
                    ],
                    if (urgent.isEmpty && laterToday.isEmpty) ...[
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: cardDeco(color: C.sand, border: C.line2, r: 18),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          const Text('No more classes today', style: T.h3),
                          const SizedBox(height: 4),
                          Text(
                            nextLater == null
                                ? 'Live reminders appear here 15 minutes before each scheduled class.'
                                : 'Next class: ${nextLater.x.code} · ${d.day(nextDay)}, ${nextLater.m.start}${nextLater.m.room.isEmpty ? '' : ' in ${nextLater.m.room}'}${nextLater.m.professor?.trim().isNotEmpty == true ? ' · Professor: ${nextLater.m.professor!.trim()}' : ''}',
                            style: T.small,
                          ),
                          if (nextLater != null) ...[
                            const SizedBox(height: 10),
                            LinkBtn('View next class', to: '/class/${enc(nextLater.x.code)}/${nextLater.mi}'),
                          ],
                        ]),
                      ),
                      const SizedBox(height: 16),
                    ],
                  ],
                  const SizedBox(height: 8),
                  const Text('DEVICE REMINDERS', style: T.label),
                  const SizedBox(height: 10),
                  const NotificationSettingsCard(),
                ],
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/* ---------- 06C lock screen ---------- */
class LockScreen extends StatefulWidget { const LockScreen({super.key}); @override State<LockScreen> createState() => _LockState(); }
class _LockState extends State<LockScreen> {
  @override
  void initState() { super.initState(); final s = context.wfr; s.saved ??= s.copySchedule(); if (!s.notes.any((n) => n.id == 'remind')) { final n = s.reminderNote(); if (n != null) s.addNote(n); } s.now = s.data.reminder['at'] as int; }
  @override
  Widget build(BuildContext context) {
    final s = context.wf, n = s.notes.where((x) => x.id == 'remind').firstOrNull, t = fmtMin(s.data.reminder['at'] as int).replaceAll(RegExp(r' (AM|PM)'), '');
    const w = TextStyle(fontFamily: T.ui, color: Colors.white);
    return Scaffold(body: Container(decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF1E4497), C.navy, C.night])), child: SafeArea(child: Column(children: [
      const SizedBox(height: 30), const Icon(Ic.lock, color: Colors.white, size: 18), const SizedBox(height: 6),
      Text(s.data.day(s.data.todayDay), style: w.copyWith(fontSize: 18, fontWeight: FontWeight.w600)),
      Text(t, style: const TextStyle(fontFamily: T.display, fontSize: 86, fontWeight: FontWeight.w700, height: 1, color: Colors.white)),
      const SizedBox(height: 28),
      if (n != null) Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: const Color(0xE6FFFDF8), borderRadius: BorderRadius.circular(22)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Container(width: 30, height: 30, padding: const EdgeInsets.all(3), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)), child: Image.asset('assets/wf/logo.png')), const SizedBox(width: 8), const Text('WayFinder', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.ink)), const Spacer(), const Text('now', style: TextStyle(fontSize: 12.5, color: C.muted))]),
        const SizedBox(height: 8), Text(n.title, style: const TextStyle(fontFamily: T.ui, fontSize: 16, fontWeight: FontWeight.w700, color: C.ink)), Text(n.body, style: const TextStyle(fontSize: 14.5, color: C.body)), const SizedBox(height: 10),
        ClipRRect(borderRadius: BorderRadius.circular(14), child: const SizedBox(height: 120, child: MiniRoute())), const SizedBox(height: 10),
        Row(children: [Expanded(child: Btn('Show on map', icon: Ic.map, small: true, to: n.map)), const SizedBox(width: 8), Expanded(child: Btn('View class', kind: BK.ghost, small: true, to: n.cls))]),
      ]))),
      const Spacer(), Text('Tap an action to open WayFinder', style: w.copyWith(fontSize: 12, color: const Color(0x99FFFFFF))), const SizedBox(height: 8),
      Container(width: 130, height: 5, margin: const EdgeInsets.only(bottom: 10), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(3))),
    ]))));
  }
}
