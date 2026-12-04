// 17–25E, 28–28E, 34A–35I: campus map, building card, floor plans, blueprints, outlines, start picker, pin, route walk, process stops.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'core.dart';
import 'map_catalog.dart';
import '../data/campus.dart' show CampusPaths, MissingRouteEvidence, missingRouteEvidence, routeBetween, snapToNode, walkingInstructions;
import '../data/location_service.dart';
import 'directory.dart' show procStops, nextOf, stopState, shortOf;
import 'ui.dart';
import 'unavailable.dart';

const _chooseStartLabel = 'Choose a starting point';
Offset? _startPt(WFState s) { final st = s.start; if (st == null) return null; if (st.pt != null) return st.pt; final sh = s.data.shapeBy(st.shape); return sh == null ? null : Offset(sh.cx, sh.cy); }
String _destination(String? room, String? office) => '${room == null ? '' : '&room=${enc(room)}'}${office == null ? '' : '&office=${enc(office)}'}';
String _routeHref(String from, String to, [String destination = '']) => '/map/route?from=${enc(from)}&to=${enc(to)}$destination';
String _routePlaceId(String id) => id == 'main-gate' ? 'outline-entrancemaingate' : id;
String? _swappedRoute(WFData d, String from, String to, bool preview) {
  final start = _routePlaceId(from), destination = _routePlaceId(to);
  if (start == destination || !d.places.containsKey(start) || !d.places.containsKey(destination)) return null;
  return '${_routeHref(destination, start)}${preview ? '&preview=1' : ''}';
}
String _routeCamera(Map<String, String> qp) => ['camX', 'camY'].where(qp.containsKey).map((key) => '&$key=${enc(qp[key]!)}').join();
String _routeOrigin(Map<String, String> qp) => qp['from'] == 'route' ? '&from=route${qp['routeStart'] == null ? '' : '&routeStart=${enc(qp['routeStart']!)}'}${qp['preview'] == '1' ? '&preview=1' : ''}${_routeCamera(qp)}' : '';
void _tapShape(BuildContext context, String name) { final id = context.d.placeByShape(name); if (id != null) { context.push('/map/place/$id'); } else { context.wf.showToast('**$name** · no details recorded yet'); } }

/// Map screen frame: map, floating top bar, bottom sheet, tabs when signed in.
class _MapFrame extends StatelessWidget {
  const _MapFrame({required this.map, this.top, this.sheet, this.sheetMax = .66});
  final Widget map; final Widget? top, sheet; final double sheetMax;
  @override
  Widget build(BuildContext context) => Screen(tab: context.wf.showAppTabs ? Tab4.map : null, child: LayoutBuilder(builder: (_, c) => Stack(children: [
        Positioned.fill(child: map),
        if (top != null) Positioned(left: 12, right: 12, top: 12, child: top!),
        if (sheet != null) Positioned(left: 0, right: 0, bottom: 0, child: ConstrainedBox(constraints: BoxConstraints(maxHeight: c.maxHeight * sheetMax),
          child: TweenAnimationBuilder<double>(tween: Tween(begin: 1, end: 0), duration: const Duration(milliseconds: 460), curve: Curves.easeOutQuart, builder: (_, v, child) => FractionalTranslation(translation: Offset(0, v * .6), child: child),
            child: Container(decoration: const BoxDecoration(color: C.cream, borderRadius: BorderRadius.vertical(top: Radius.circular(26)), boxShadow: [BoxShadow(color: Color(0x293C2800), blurRadius: 30, offset: Offset(0, -10))]),
              child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 10, 20, 20), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [const Grab(), sheet!])))))),
      ])));
}
Widget backPill(BuildContext context, String label, {String? to}) =>
    BackPill(label: label, elevated: true, onTap: () => to != null ? context.go(to) : goBack(context, '/map'));

/* ---------- 18–19 campus map + search ---------- */
/// Colour key for a map category. Each colour matches the building's shape on the campus map.
Color categoryKeyColor(String category) => switch (category) {
  'academic' => const Color(0xFF6F8CC2),
  'green' => const Color(0xFF6E9E4A),
  'parking' => const Color(0xFFCBC2AF),
  _ => const Color(0xFFA99068),
};

class CategoryDot extends StatelessWidget {
  const CategoryDot(this.category, {super.key});
  final String category;
  @override
  Widget build(BuildContext context) => Container(
    width: 12, height: 12,
    decoration: BoxDecoration(shape: BoxShape.circle, color: categoryKeyColor(category)),
  );
}

class MapHomeScreen extends StatefulWidget { const MapHomeScreen({super.key, this.q = '', this.guest = false, this.focus = false, this.routeFrom, this.routePreview = false}); final String? routeFrom; final bool routePreview; final String q; final bool guest, focus; @override State<MapHomeScreen> createState() => _MapHomeState(); }
class _MapHomeState extends State<MapHomeScreen> {
  late final tc = TextEditingController(text: widget.q);
  bool browsing = false;
  String? category;
  static const categories = {
    'academic': 'Colleges & classrooms',
    'service': 'Offices & services',
    'green': 'Sports & open spaces',
  };
  @override void initState() { super.initState(); final s = context.wfr; if (s.demo && widget.guest) s.signed = false; }
  @override void dispose() { tc.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final s = context.wf, d = s.data, q = widget.q.trim().toLowerCase();
    final results = <(String, String, String, bool)>[];
    final routeFrom = widget.routeFrom;
    final preview = widget.routePreview ? '&preview=1' : '';
    String placeLink(String id) => routeFrom == null ? '/map/place/$id' : '${_routeHref(routeFrom, id)}$preview';
    if (q.isNotEmpty) {
      final needle = normalizePlace(q);
      d.places.forEach((id, pl) {
        final name = pl['name'] as String;
        if ([name, ...(pl['aka'] as List? ?? [])].whereType<String>().any((v) => normalizePlace(v).contains(needle))) {
          results.add((name, 'Building', placeLink(id), normalizePlace(name) == needle));
        }
        (pl['rooms'] as Map? ?? {}).forEach((k, r) {
          if (matchesPlace(r as Map, pl as Map, q)) {
            final exact = [r['room_code'], r['label'], r['name']].whereType<String>().any((v) => normalizePlace(v) == needle);
            results.add((roomTitle(r), '$name · ${floorLabel(r['floor'] as int?)}${r['rect'] == null ? ' · position not recorded' : ''}', routeFrom == null ? '/map/place/$id?room=${enc(k as String)}' : '${_routeHref(routeFrom, id, _destination(k as String, null))}$preview', exact));
          }
        });
      });
    }
    final hits = [...results.where((r) => r.$4), ...results.where((r) => !r.$4)];
    final places = <({String shape, String label, String category})>[];
    final seen = <String>{};
    for (final shape in d.shapes.where((shape) => !shape.line)) {
      final meta = d.mapLabelFor(shape.name);
      if (meta.category != 'gate' && seen.add(meta.full)) {
        places.add((shape: shape.name, label: meta.full, category: meta.category == 'parking' ? 'green' : meta.category));
      }
    }
    places.sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
    void selectPlace(String name) {
      final id = d.placeByShape(name);
      if (id != null) context.push(placeLink(id));
      else _tapShape(context, name);
    }
    Widget filter(String label, String? value) => FilterChip(
      label: Text(label),
      avatar: value == null ? null : CategoryDot(value),
      showCheckmark: value == null,
      selected: category == value,
      onSelected: (selected) => setState(() => category = selected ? value : null),
      materialTapTargetSize: MaterialTapTargetSize.padded,
    );
    final showGuestBar = !s.showAppTabs || widget.guest;
    return _MapFrame(map: CampusMap(
      vb: const Rect.fromLTWH(0, 40, 390, 560),
      cover: false,
      startPt: _startPt(s),
      startShape: s.start?.shape,
      controlsTop: showGuestBar ? 132 : 76,
      category: category,
      onTapShape: selectPlace,
    ),
      top: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (showGuestBar) ...[
          Row(children: [
            backPill(context, 'Welcome', to: '/login'),
            const Spacer(),
            Btn(s.demo ? 'Sign in' : 'Home', small: true, to: s.demo ? '/google' : '/home'),
          ]),
          const SizedBox(height: 8),
        ],
        Container(
          decoration: BoxDecoration(
            color: C.paper,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0x1F132D6B)),
            boxShadow: const [BoxShadow(color: Color(0x28132D6B), blurRadius: 18, offset: Offset(0, 6), spreadRadius: -4)],
          ),
          child: TextField(
            controller: tc,
            autofocus: widget.focus,
            textInputAction: TextInputAction.search,
            onSubmitted: (v) => context.replace('/map?q=${enc(v)}${routeFrom == null ? '' : '&routeFrom=${enc(routeFrom)}'}$preview'),
            decoration: fieldDeco(
              'Search buildings, rooms, offices',
              prefix: Padding(
                padding: const EdgeInsets.only(left: 10, right: 6),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  EmblemCrest(size: 30, radius: 9, onTap: s.showAppTabs ? () => context.go('/home') : null),
                  Container(width: 1, height: 20, margin: const EdgeInsets.symmetric(horizontal: 8), color: C.line),
                  const Icon(Ic.search, color: C.navy2, size: 20),
                ]),
              ),
              suffix: q.isNotEmpty
                  ? IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Ic.close, size: 18, color: C.muted),
                      onPressed: () {
                        tc.clear();
                        context.replace('/map${routeFrom == null ? '' : '?routeFrom=${enc(routeFrom)}${preview.isEmpty ? '' : preview}'}');
                      },
                    )
                  : null,
            ).copyWith(
              filled: false,
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: const BorderSide(color: C.navy2, width: 1.5)),
            ),
          ),
        ),
        if (q.isNotEmpty) ...[const SizedBox(height: 8), ConstrainedBox(constraints: const BoxConstraints(maxHeight: 460), child: SingleChildScrollView(child: ListBox(hits.isEmpty
          ? [Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('No place called “${widget.q}” yet', style: T.h3), const Text('Try a building name, a room like QH 1, or an office like Registrar.', style: T.small)]))]
          : [for (final h in hits) Row2(title: h.$1, sub: h.$2, to: h.$3)])))],
      ]),
      sheet: q.isNotEmpty ? null : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Expanded(child: Text('Explore campus', style: T.h2)),
          Btn(browsing ? 'Show map' : 'Browse all', small: true, kind: BK.outline,
            onTap: () => setState(() => browsing = !browsing)),
        ]),
        const SizedBox(height: 4),
        Text('${places.length} places. Tap the map or browse the list.', style: T.small),
        Wrap(spacing: 8, children: [
          filter('Everything', null),
          for (final entry in categories.entries) filter(entry.value, entry.key),
        ]),
        if (browsing)
          for (final entry in categories.entries)
            if (category == null || category == entry.key) ...[
              const SizedBox(height: 8),
              Row(children: [CategoryDot(entry.key), const SizedBox(width: 8), Text(entry.value, style: T.label)]),
              ListBox([
                for (final place in places.where((place) => place.category == entry.key))
                  Row2(title: place.label,
                    leading: CategoryDot(entry.key),
                    sub: (d.places[d.placeByShape(place.shape)]?['plans'] as Map?)?.isNotEmpty == true ? 'Floor plan' : 'Campus map',
                    onTap: () => selectPlace(place.shape)),
              ]),
            ],
      ]),
    );
  }
}

/* ---------- 20 / 21 / 28 place ---------- */
class PlaceScreen extends StatelessWidget {
  const PlaceScreen({super.key, required this.id, required this.qp}); final String id; final Map<String, String> qp;
  @override
  Widget build(BuildContext context) {
    final s = context.wf, d = s.data, pl = d.places[id] as Map?;
    if (pl == null) return const MapHomeScreen();
    final room = qp['room'], oid = qp['office'], office = oid == null ? null : d.offices[oid] as Map?, from = qp['from'];
    final process = s.processFor(qp['pid']);
    final fromRoute = from == 'route', fromProcess = from == 'process' && process != null, fromOffice = from == 'office' && office != null, fromStops = from == 'stops' && process != null;
    final dest = _destination(room, oid);
    final routeStart = qp['routeStart'];
    final startPicker = '/map/start?for=${enc(id)}$dest';
    final backTo = fromStops ? '/map/stops?pid=${qp['pid']}' : fromProcess ? '/directory/process/${qp['pid']}?step=${qp['step'] ?? 0}' : fromOffice ? '/directory/office/$oid' : fromRoute && routeStart != null ? '${_routeHref(routeStart, id, dest)}&walk=done${qp['preview'] == '1' ? '&preview=1' : ''}${_routeCamera(qp)}' : null;
    final backLabel = fromStops ? 'All stops' : fromProcess ? 'Back to ${process['short']} steps' : fromOffice ? office['name'] as String : fromRoute ? 'Route' : from == 'class' ? 'Class' : from == 'ask' ? 'Answer' : 'Map';
    final floors = (pl['floors'] as List).cast<int>(), shape = pl['shape'] as String?;
    final map = CampusMap(key: ValueKey(shape), focus: shape, sel: shape, controlsTop: 76, onTapShape: (n) => _tapShape(context, n));
    final top = Row(children: [
      backPill(context, backLabel, to: backTo),
      const Spacer(),
      EmblemCrest(size: 36, radius: 11, onTap: s.showAppTabs ? () => context.go('/home') : null),
    ]);

    if (room == null && office == null && qp['floor'] == null) {
      final plans = pl['plans'] != null, bps = (pl['blueprints'] as List? ?? []);
      final planHref = plans && floors.isNotEmpty ? '/map/place/$id?floor=${floors.first}' : bps.isNotEmpty || shape != null ? '/map/blueprint/$id' : null;
      final offices = d.offices.values.where((o) => o['place'] == id).length;
      return _MapFrame(map: map, top: top, sheetMax: .78, sheet: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (pl['photo'] != null) ...[ClipRRect(borderRadius: BorderRadius.circular(18), child: AspectRatio(aspectRatio: 16 / 8, child: Image.asset(asset(pl['photo']['src'] as String), fit: BoxFit.cover))), const SizedBox(height: 12)] else ...[Container(height: 120, alignment: Alignment.center, decoration: BoxDecoration(color: C.sand, borderRadius: BorderRadius.circular(18)), child: Image.asset('assets/wf/logo.png', height: 84, fit: BoxFit.contain, semanticLabel: 'WVSU WayFinder logo')), const SizedBox(height: 12)],
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('BUILDING', style: T.label), Text(pl['name'] as String, style: T.h1(26)), const SizedBox(height: 3),
          Text((pl['about'] ?? (offices > 0 ? '$offices offices' : pl['note'] ?? 'No details recorded yet.')) as String, maxLines: 2, overflow: TextOverflow.ellipsis, style: T.small),
          if (pl['dbId'] != null && pl['plans'] is Map) Text('${(pl['rooms'] as Map?)?.length ?? 0} room records · ${(pl['plans'] as Map).length} floor plans', style: T.small)])), const Pill('Selected', kind: PK.gold, leading: Needle(size: 16))]),
        const SizedBox(height: 14),
        Btn(_chooseStartLabel, icon: Ic.route, wide: true, to: startPicker),
        if (planHref != null) ...[
          const SizedBox(height: 8),
          Btn(plans || bps.isNotEmpty ? 'View floor plan' : 'View outline', kind: BK.outline, wide: true, to: planHref),
        ] else const Padding(padding: EdgeInsets.only(top: 8), child: Text('No floor plan yet', style: T.small)),
      ]));
    }

    final r0 = resolveRoom(pl, room ?? office?['room'] as String?), r = r0?['rect'] != null ? r0 : null;
    final hlName = room != null ? r0 == null ? room : roomTitle(r0) : (office?['short'] ?? office?['name'] ?? '') as String;
    final floor = int.tryParse(qp['floor'] ?? '') ?? (r0?['planFloor'] as int? ?? office?['floor'] as int? ?? floors.firstOrNull ?? 0);
    final sel = r == null || r['planFloor'] != floor ? qp['sel'] : null, selR = d.roomOf(pl, sel);
    final hlR = r?['planFloor'] == floor ? r : selR?['planFloor'] == floor ? selR : null, isDest = r != null && hlR == r;
    final keep = dest + _routeOrigin(qp);
    final plan = (pl['plans'] as Map?)?['$floor'] as Map?, unconfirmed = room != null && r == null, picked = qp['pick'] == '1';
    final onFloor = (pl['rooms'] as Map? ?? const {}).entries.where((e) => e.value['planFloor'] == floor).map((e) => MapEntry(e.key as String, e.value as Map)).toList();
    final ok = onFloor.where((e) => e.value['confirmed'] == true && e.value['rect'] != null).toList(), todo = onFloor.where((e) => !(e.value['confirmed'] == true && e.value['rect'] != null)).toList();
    String label(String? k) { final row = resolveRoom(pl, k); return row == null ? k ?? '' : roomTitle(row); }
    void go(String to) => context.replace(to);
    final base = '/map/place/$id?floor=$floor$keep';
    return _MapFrame(map: map, top: top, sheetMax: s.showAppTabs ? .66 : .72, sheet: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(office != null ? 'OFFICE' : room != null ? (pl['name'] as String).toUpperCase() : 'BUILDING', style: T.label), const SizedBox(height: 4),
        Text.rich(TextSpan(text: room != null ? hlName : (office?['name'] ?? pl['name']) as String, style: room != null ? T.room() : T.h1(26), children: [if (office != null) TextSpan(text: ' · ${floorLabel(office['floor'] as int?)}', style: const TextStyle(fontSize: 18, color: C.muted, fontWeight: FontWeight.w600))])),
        const SizedBox(height: 4),
        Text(room != null ? '${floorLabel(r0?['floor'] as int?)} · ${pl['name']}' : office != null ? pl['name'] as String : (pl['about'] ?? '') as String, style: T.small),
      ])), if (room != null || office != null) const Pill('Destination', kind: PK.gold, leading: Needle(size: 16))]),
      if (unconfirmed) ...[const SizedBox(height: 12), NoteBox(Text(r0 == null ? 'Room location unconfirmed.' : 'Room position not recorded on the floor plan.'), kind: NK.warn)],
      if (floors.length > 1) ...[const SizedBox(height: 12), Seg([for (final f in floors) floorLabel(f)], selected: floors.indexOf(floor), onTap: (i) => go('/map/place/$id?floor=${floors[i]}$keep'))],
      if (r0 != null && r0['planFloor'] != floor) ...[const SizedBox(height: 12), Btn(r0['floor'] == null ? 'Return to room plan' : 'Return to Floor ${r0['floor']}', small: true, icon: Ic.back, onTap: () => go('/map/place/$id?floor=${r0['planFloor']}$keep'))],
      const SizedBox(height: 12),
      if (!(unconfirmed && pl['plans'] == null)) ...[
        if (plan != null) ...[
          FloorPlan(plan: plan, rooms: ok, hl: hlR, hlLabel: isDest ? hlName : label(sel), picked: picked, onTapRoom: (k) => go('$base&sel=${enc(k)}'), onTapHl: () => go(isDest ? '$base&pick=1' : '$base&sel=${enc(sel ?? '')}')),
          const SizedBox(height: 8),
          Row(children: [Expanded(child: rich(hlR != null ? (isDest && !picked ? '**$hlName** is outlined in gold · checked on the floor plan' : '**${isDest ? hlName : label(sel)}** · ${floorLabel(floor)}') : 'Tap a marked room to highlight it.', style: T.small)),
            Btn('Enlarge', kind: BK.ghost, small: true, icon: Ic.plus, to: '/map/floor/$id?floor=$floor$keep${sel != null ? '&sel=${enc(sel)}' : ''}')]),
          const SizedBox(height: 8),
          Theme(data: Theme.of(context).copyWith(dividerColor: Colors.transparent), child: CardBox(r: 14, pad: EdgeInsets.zero, child: ExpansionTile(title: Text('${floor == 0 ? 'Rooms on this plan' : 'Rooms on Floor $floor'} (${onFloor.length})', style: T.h3.copyWith(fontSize: 15)),
            childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12), children: [Wrap(spacing: 6, runSpacing: 6, children: [
              for (final e in ok) ChoiceChip(label: Text(label(e.key)), selected: e.value == hlR, onSelected: (_) => go('$base&sel=${enc(e.key)}'), selectedColor: C.goldSoft),
              for (final e in todo) ActionChip(label: Text('${label(e.key)} · position not recorded'), onPressed: () => go('/map/place/$id?room=${enc(e.key)}')),
            ])]))),
        ] else if ((pl['blueprints'] as List? ?? []).isNotEmpty) CardBox(pad: const EdgeInsets.all(12), onTap: () => context.push('/map/blueprint/$id${oid != null ? '?office=$oid' : ''}'), child: Row(children: [
          ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.asset(asset(pl['blueprints'][0]['src'] as String), width: 64, height: 48, fit: BoxFit.cover)), const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Building blueprint', style: T.h3), Text('${office != null ? '${office['name']}: ${office['floor'] != null ? 'Floor ${office['floor']}' : 'floor not confirmed'}. ' : ''}${(pl['blueprints'] as List).length} sheet${(pl['blueprints'] as List).length > 1 ? 's' : ''}', style: T.small)])), const Icon(Ic.chev, color: C.navy2)]))
        else if (floors.isNotEmpty) Container(padding: const EdgeInsets.all(14), decoration: cardDeco(color: C.sand, border: C.line2), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Floor plan not published yet', style: T.h3), Text(office != null ? (office['floor'] != null ? '${office['name']} is on Floor ${office['floor']}.' : '${office['name']} is in ${pl['name']}. Its floor isn’t confirmed yet.') : 'Rooms will appear here once the plan is checked.', style: T.small)])),
      ],
      if (office != null) ...[const SizedBox(height: 12), ListBox([for (final e in d.offices.entries.where((e) => e.value['place'] == id && (e.value['floor'] == floor || e.value['floor'] == null))) Row2(title: e.value['name'] as String, minH: 52, to: '/directory/office/${e.key}', trailing: e.key == oid ? const Pill('Here', kind: PK.gold) : null)])],
      if (!fromRoute) ...[
        const SizedBox(height: 12),
        Btn(_chooseStartLabel, icon: Ic.route, wide: true, to: startPicker),
      ],
    ]));
  }
}

/* ---------- 21B full-screen floor plan ---------- */
class FloorViewScreen extends StatelessWidget {
  const FloorViewScreen({super.key, required this.id, required this.qp}); final String id; final Map<String, String> qp;
  @override
  Widget build(BuildContext context) {
    final s = context.wf, d = s.data, pl = d.places[id] as Map?;
    if (pl == null) return const MapHomeScreen();
    final room = qp['room'], oid = qp['office'], office = oid == null ? null : d.offices[oid] as Map?, floors = (pl['floors'] as List).cast<int>();
    final r0 = resolveRoom(pl, room ?? office?['room'] as String?), r = r0?['rect'] != null ? r0 : null;
    final hlName = room != null ? r0 == null ? room : roomTitle(r0) : (office?['short'] ?? office?['name'] ?? '') as String;
    final floor = int.tryParse(qp['floor'] ?? '') ?? (r0?['planFloor'] as int? ?? floors.firstOrNull ?? 0);
    final plan = (pl['plans'] as Map?)?['$floor'] as Map?;
    if (plan == null) return PlaceScreen(id: id, qp: qp);
    final keep = _destination(room, oid) + _routeOrigin(qp);
    final sel = r == null || r['planFloor'] != floor ? qp['sel'] : null, selR = d.roomOf(pl, sel);
    final hlR = r?['planFloor'] == floor ? r : selR?['planFloor'] == floor ? selR : null, isDest = r != null && hlR == r;
    final ok = (pl['rooms'] as Map? ?? const {}).entries.where((e) => e.value['planFloor'] == floor && e.value['rect'] != null).map((e) => MapEntry(e.key as String, e.value as Map)).toList();
    final base = '/map/floor/$id?floor=$floor$keep';
    return Screen(tab: s.showAppTabs ? Tab4.map : null, child: Column(children: [TopBar(title: floorLabel(floor), backLabel: pl['name'] as String, back: '/map/place/$id?floor=$floor$keep&settled=1'),
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 20), children: [
        if (floors.length > 1) ...[Seg([for (final f in floors) floorLabel(f)], selected: floors.indexOf(floor), onTap: (i) => context.replace('/map/floor/$id?floor=${floors[i]}$keep')), const SizedBox(height: 12)],
        Container(height: 360, decoration: cardDeco(r: 14), clipBehavior: Clip.antiAlias, child: InteractiveViewer(minScale: 1, maxScale: 4, constrained: false, boundaryMargin: const EdgeInsets.all(40),
          child: SizedBox(width: 360 * (plan['w'] as num) / (plan['h'] as num), height: 360, child: FloorPlan(plan: plan, rooms: ok, hl: hlR, hlLabel: isDest ? hlName : hlR == null ? null : roomTitle(hlR), picked: qp['pick'] == '1',
            onTapRoom: (k) => context.replace('$base&sel=${enc(k)}'), onTapHl: () => context.replace(isDest ? '$base&pick=1' : base))))),
        const SizedBox(height: 10), const Text('Pinch or drag to zoom and move the plan.', style: T.small), const SizedBox(height: 6),
        rich(hlR != null ? (isDest ? '**$hlName** is outlined in gold · checked on the floor plan' : '**${roomTitle(hlR)}** · ${floorLabel(floor)}') : 'Tap a marked room to highlight it.', style: T.small),
      ]))]));
  }
}

/* ---------- 26E–26G blueprint, or the traced outline ---------- */
const _mPerUnit = 110600 / 70245.1;
class BlueprintScreen extends StatelessWidget {
  const BlueprintScreen({super.key, required this.id, required this.qp}); final String id; final Map<String, String> qp;
  @override
  Widget build(BuildContext context) {
    final s = context.wf, d = s.data, pl = d.places[id] as Map?;
    if (pl == null) return const MapHomeScreen();
    final bps = pl['blueprints'] as List? ?? [], off = qp['office'] != null ? d.offices[qp['office']] as Map? : null;
    final back = off != null ? '/map/place/$id?office=${qp['office']}&settled=1' : '/map/place/$id?settled=1';
    final head = Row(children: [pl['photo'] != null ? ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.asset(asset(pl['photo']['src'] as String), width: 48, height: 48, fit: BoxFit.cover)) : Container(width: 48, height: 48, padding: const EdgeInsets.all(6), decoration: BoxDecoration(color: C.sand, borderRadius: BorderRadius.circular(12)), child: Image.asset('assets/wf/logo.png', fit: BoxFit.contain)), const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(pl['name'] as String, style: T.h2), Text(bps.isEmpty ? 'No floor plan yet · outline from the campus map' : off != null ? '${off['name']} · ${off['floor'] != null ? 'Floor ${off['floor']}' : 'floor not confirmed'}' : '${bps.length} sheet${bps.length > 1 ? 's' : ''} from the team’s blueprints', style: T.small)]))]);
    final i = (int.tryParse(qp['i'] ?? '') ?? 0).clamp(0, math.max(0, bps.length - 1)).toInt();
    return Screen(tab: s.showAppTabs ? Tab4.map : null, child: Column(children: [TopBar(title: 'Floor plan', backLabel: off != null ? (off['short'] ?? off['name']) as String : pl['name'] as String, back: back),
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 20), children: [head, const SizedBox(height: 12),
        if (bps.isNotEmpty) ...[
          if (bps.length > 1) ...[Seg([for (var k = 0; k < bps.length; k++) (bps[k]['label'] ?? 'Sheet ${k + 1}') as String], selected: i, onTap: (k) => context.replace('/map/blueprint/$id?i=$k${qp['office'] == null ? '' : '&office=${enc(qp['office']!)}'}')), const SizedBox(height: 12)],
          Container(decoration: cardDeco(r: 14), clipBehavior: Clip.antiAlias, child: InteractiveViewer(maxScale: 4, child: Image.asset(asset(bps[i]['src'] as String)))),
          const SizedBox(height: 10), Text('Blueprint from the team’s records. Room positions on it haven’t been checked yet${(pl['rooms'] as Map?)?['QH 1'] != null ? ', except QH 1' : ''}.', style: T.small),
        ] else _Outline(pl: pl, back: back),
      ]))]));
  }
}
class _Outline extends StatelessWidget {
  const _Outline({required this.pl, required this.back}); final Map pl; final String back;
  @override
  Widget build(BuildContext context) {
    final sh = context.d.shapeBy(pl['shape'] as String?);
    if (sh == null) return Container(padding: const EdgeInsets.all(14), decoration: cardDeco(color: C.sand), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Not on the campus map yet', style: T.h3), Text((pl['note'] ?? 'This building has no outline or floor plan yet.') as String, style: T.small)]));
    final b = sh.path.getBounds(), pts = sh.pts;
    var area = 0.0; for (var k = 0; k < pts.length; k++) { final p = pts[k], q = pts[(k + 1) % pts.length]; area += p.dx * q.dy - q.dx * p.dy; }
    area = area.abs() / 2 * _mPerUnit * _mPerUnit;
    Widget fact(String l, String v) => Expanded(child: Container(padding: const EdgeInsets.all(12), decoration: cardDeco(r: 14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(l, style: T.label), Text(v, style: T.h3)])));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(height: 300, decoration: cardDeco(), child: CustomPaint(painter: _OutlineP(sh))), const SizedBox(height: 12),
      Row(children: [fact('Footprint', '≈ ${area.round()} m²'), const SizedBox(width: 8), fact('Size', '≈ ${(b.width * _mPerUnit).round()} × ${(b.height * _mPerUnit).round()} m'), const SizedBox(width: 8), fact('Corners', '${pts.length - 1}')]),
      const SizedBox(height: 12), Btn('Show on map', kind: BK.outline, icon: Ic.map, wide: true, onTap: () => context.go(back)), const SizedBox(height: 10),
      Text('Outline traced from the team’s MapTiler campus map. Sizes are approximate (±2 m). ${pl['note'] ?? 'Floors and rooms will appear here once a blueprint is added.'}', style: T.small),
    ]);
  }
}
class _OutlineP extends CustomPainter {
  _OutlineP(this.sh); final CampusShape sh;
  @override
  void paint(Canvas c, Size size) {
    final b = sh.path.getBounds(), pad = math.max(b.width, b.height) * .22, span = Rect.fromLTRB(b.left - pad, b.top - pad, b.right + pad, b.bottom + pad);
    final k = math.min(size.width / span.width, size.height / span.height);
    c.translate(size.width / 2, size.height / 2); c.scale(k); c.translate(-span.center.dx, -span.center.dy);
    final grid = Paint()..color = C.line..strokeWidth = .6 / k * 1.5;
    for (var gx = (span.left / 10).ceil() * 10.0; gx < span.right; gx += 10) { c.drawLine(Offset(gx, span.top), Offset(gx, span.bottom), grid); }
    for (var gy = (span.top / 10).ceil() * 10.0; gy < span.bottom; gy += 10) { c.drawLine(Offset(span.left, gy), Offset(span.right, gy), grid); }
    c.drawPath(sh.path, Paint()..color = C.goldSoft); c.drawPath(sh.path, Paint()..color = C.navy..style = PaintingStyle.stroke..strokeWidth = 2.2 / k..strokeJoin = StrokeJoin.round);
    for (final p in sh.pts) { c.drawCircle(p, 2.6 / k, Paint()..color = C.navy); }
  }
  @override bool shouldRepaint(_) => false;
}

/* ---------- 23 start picker ---------- */
class StartScreen extends StatefulWidget { const StartScreen({super.key, required this.qp, this.requestLocation = false}); final Map<String, String> qp; final bool requestLocation; @override State<StartScreen> createState() => _StartState(); }
class _StartState extends State<StartScreen> {
  late bool open = widget.qp['places'] == '1';
  String placeSearch = '';
  String? locationStatus;
  int locationRequest = 0;
  @override
  void initState() {
    super.initState();
    if (widget.requestLocation) WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) locate();
    });
  }

  String get forId => widget.qp['for'] ?? 'quezon-hall';
  String get destination => _destination(widget.qp['room'], widget.qp['office']);

  void pick(Start start) {
    locationRequest++;
    final state = context.wf;
    state.update(() { state.start = start; });
    context.replace(_routeHref(start.id ?? start.kind, forId, destination));
  }

  Future<void> locate() async {
    final data = context.wf.data;
    if (!data.places.containsKey(forId)) return;
    final request = ++locationRequest;
    setState(() => locationStatus = 'Finding your location…');
    final result = await GeolocatorLocationService().current();
    if (!mounted || request != locationRequest) return;
    final fix = result.fix;
    if (fix == null) { setState(() => locationStatus = describeFailure(result.failure!)); return; }
    if (fix.accuracyMeters > 50) { setState(() => locationStatus = 'Location accuracy is too low. Choose a campus place or pick on the map.'); return; }
    pick(Start('gps', 'Your location · ±${fix.accuracyMeters.round()} m', pt: data.catalog.point(fix.lng, fix.lat)));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.wf, d = s.data, pl = d.places[forId] as Map?, room = widget.qp['room'];
    if (pl == null) return const MapHomeScreen();
    final ret = '/map/place/$forId?settled=1$destination';
    final record = resolveRoom(pl, room), title = room == null ? pl['name'] as String : '${record == null ? room : roomTitle(record)} · ${pl['name']}';
    final starts = [...d.starts, for (final b in d.places.entries)
      if (!d.starts.any((s) => s['id'] == b.key)) {'id': b.key, 'label': b.value['name'], 'shape': b.value['shape']}]
      ..sort((a, b) => (a['label'] as String).toLowerCase().compareTo((b['label'] as String).toLowerCase()));
    final needle = normalizePlace(placeSearch);
    final matches = starts.where((st) => [
      st['label'], st['shape'], ...(d.places[st['id']]?['aka'] as List? ?? []),
    ].whereType<String>().any((name) => normalizePlace(name).contains(needle)));
    return Screen(tab: s.showAppTabs ? Tab4.map : null, child: LayoutBuilder(builder: (_, bounds) => Stack(children: [
      Positioned.fill(child: CampusMap(focus: pl['shape'] as String?, sel: pl['shape'] as String?)),
      Positioned.fill(child: GestureDetector(onTap: () => context.replace(ret), child: const ColoredBox(color: Color(0x6B131728)))),
      Positioned(left: 0, right: 0, bottom: 0, child: Container(constraints: BoxConstraints(maxHeight: bounds.maxHeight * .9), padding: const EdgeInsets.fromLTRB(20, 10, 20, 24), decoration: const BoxDecoration(color: C.cream, borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
        child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [const Grab(),
          Row(children: [const Expanded(child: Text(_chooseStartLabel, style: T.h2)), IconBtn(Ic.close, label: 'Close', onTap: () => context.replace(ret))]), const SizedBox(height: 10),
          Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10), decoration: BoxDecoration(color: C.goldSoft, borderRadius: BorderRadius.circular(14), border: Border.all(color: C.goldLine)), child: Row(children: [
            const Needle(), const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('TO', style: T.label), Text(title, style: T.h3)])), const Pill('Destination', kind: PK.gold)])),
          const SizedBox(height: 14),
          ListBox([
            Row2(title: 'Use my location', sub: 'Uses your device location once', leading: const Icon(Ic.gps, color: C.blue), trailing: const SizedBox(), onTap: locate),
            if (locationStatus != null) Padding(padding: const EdgeInsets.all(12), child: Text(locationStatus!, style: T.small)),
            Row2(title: 'Choose a campus place', sub: 'CICT Building, Main Gate, Library…', leading: const Icon(Ic.flag, color: C.navy2), trailing: AnimatedRotation(turns: open ? .5 : 0, duration: const Duration(milliseconds: 200), child: const Icon(Ic.caret, color: C.navy2)), onTap: () => setState(() => open = !open)),
            if (open) Container(color: const Color(0xFFFFFDF8), child: Column(children: [
              Padding(padding: const EdgeInsets.all(8), child: TextField(
                decoration: fieldDeco('Search campus places', prefix: const Icon(Ic.search)),
                onChanged: (value) => setState(() => placeSearch = value),
              )),
              if (matches.isEmpty) const Padding(padding: EdgeInsets.all(14), child: Text('No campus places match that search.', style: T.small)),
              for (final st in matches) Padding(padding: const EdgeInsets.only(left: 36), child: Row2(title: st['label'] as String, minH: 52,
                onTap: () => pick(Start('named', st['label'] as String, id: st['id'] as String, shape: st['shape'] as String?)))),
            ])),
            Row2(title: 'Pick start on map', sub: 'Drop a pin where you are', leading: const Icon(Ic.pin, color: C.navy2), to: '/map/pin?for=$forId$destination'),
          ]),
        ])))),
    ])));
  }
}

/* ---------- 24 pick a point ---------- */
class PinScreen extends StatefulWidget {
  const PinScreen({super.key, required this.qp}); final Map<String, String> qp;
  @override State<PinScreen> createState() => _PinState();
}

class _PinState extends State<PinScreen> {
  Offset? pin;

  @override
  Widget build(BuildContext context) {
    final qp = widget.qp, s = context.wf, forId = qp['for'] ?? 'quezon-hall';
    final query = _destination(qp['room'], qp['office']);
    final ret = '/map/start?for=${enc(forId)}$query';
    if (s.data.places[forId] == null) return const MapHomeScreen();
    final walkways = s.data.mappedWalkways, selected = pin;
    final snap = selected == null ? null : walkways.snap(selected);
    final route = selected == null ? null : walkways.routeFromPin(selected, forId);
    final status = selected == null ? 'Tap near a red walkway to set your start.'
        : snap == null ? 'That pin is too far from a mapped walkway. Tap closer to a red line.'
        : route == null ? 'This walkway doesn’t connect to the selected entrance. Try another point.'
        : 'Your route starts at the highlighted point on the walkway.';
    return _MapFrame(map: CampusMap(vb: const Rect.fromLTWH(0, 40, 390, 560), cover: false, controlsTop: 76,
      pin: selected, sel: s.data.places[forId]['shape'] as String?, noNeedle: true,
      onTapMap: (point) => setState(() => pin = point),
      extra: (canvas, scale) {
        final red = Paint()..color = const Color(0xFFA72E35)..strokeWidth = 2 / scale..strokeCap = StrokeCap.round;
        for (final segment in walkways.segments) {
          canvas.drawLine(segment.a, segment.b, red);
        }
        if (selected != null && snap != null) {
          final offset = selected - snap.point;
          final gap = offset.distance;
          final mark = Paint()..color = C.navy..strokeWidth = 1.5 / scale;
          for (var d = 0.0; d < gap; d += 6 / scale) {
            canvas.drawLine(snap.point + offset * (d / gap),
              snap.point + offset * (math.min(d + 3 / scale, gap) / gap), mark);
          }
          canvas.drawCircle(snap.point, 4 / scale, Paint()..color = Colors.white);
          canvas.drawCircle(snap.point, 4 / scale, mark..style = PaintingStyle.stroke);
        }
      }),
      top: Row(children: [
        backPill(context, 'Cancel', to: ret),
        const Spacer(),
        EmblemCrest(size: 36, radius: 11, onTap: s.showAppTabs ? () => context.go('/home') : null),
      ]),
      sheet: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [const Text('Pick start on map', style: T.h2), const SizedBox(height: 4),
        Semantics(liveRegion: true, child: Text(status, style: T.small)), const SizedBox(height: 14),
        Btn('Use this point', wide: true, onTap: route == null ? null : () {
          s.update(() => s.start = Start('pin', 'Walkway near your pin', pt: selected));
          context.replace(_routeHref('pin', forId, query));
        })]));
  }
}

/* ---------- 25A–25E route walk ---------- */
class RouteScreen extends StatefulWidget {
  const RouteScreen({super.key, required this.qp});
  final Map<String, String> qp;
  @override State<RouteScreen> createState() => _RouteScreenState();
}

class _RouteScreenState extends State<RouteScreen> {
  late final Future<CampusPaths> Function()? loadGraph;
  Future<CampusPaths>? loading;
  @override
  void initState() {
    super.initState();
    loadGraph = context.wfr.services.walkingGraph;
    loading = loadGraph?.call();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.wf, d = s.data, qp = widget.qp, from = qp['from'] ?? '', to = qp['to'] ?? '', preview = qp['preview'] == '1';
    final dest = d.places[to] as Map?, start = d.places[_routePlaceId(from)] as Map?;
    final swap = _swappedRoute(d, from, to, preview);
    if (dest == null) return const MapHomeScreen();
    return FutureBuilder<CampusPaths>(future: loading, builder: (_, snapshot) {
      final paths = s.demo ? d.catalog.paths : snapshot.data;
      final startId = start?['dbId'] as String?;
      final destId = dest['dbId'] as String?;
      final samePlace = _routePlaceId(from) == _routePlaceId(to);
      final point = (from == 'pin' || from == 'gps') && s.start?.kind == from ? s.start?.pt : null;
      final coords = point == null ? null : d.catalog.geographicPoint(point);
      final node = paths == null || coords == null ? null : snapToNode(paths, coords.$1, coords.$2);
      final result = paths != null && (!s.demo || !preview && from != 'pin') && destId != null && !samePlace
          ? routeBetween(paths, fromBuildingId: startId, fromNodeId: node?.id, toBuildingId: destId) : null;
      final evidence = paths == null || result != null ? null :
        missingRouteEvidence(paths, fromBuildingId: startId, fromNodeId: node?.id, toBuildingId: destId);
      final allowEstimate = !samePlace && (s.demo || loadGraph == null || evidence == MissingRouteEvidence.missingCoverage) && !snapshot.hasError;
      final pinRoute = point != null && (from == 'pin' || !s.demo) && allowEstimate ? d.mappedWalkways.routeFromPin(point, to) : null;
      final sketch = d.routeFor(from, to);
      final r = result != null && result.route.points.length >= 2 ? {
        'from': from, 'to': to, 'fromLabel': point == null ? (start?['name'] ?? 'Campus start') : s.start!.label, 'toLabel': result.entrance.name, 'toShort': result.entrance.name,
        'pts': result.route.points.map((p) { final o = d.catalog.point(p.$1, p.$2); return [o.dx, o.dy]; }).toList(), 'verified': true, 'instructions': walkingInstructions(result.route).toList(),
        'meters': result.route.meters, 'minutes': result.route.minutes,
      } : result == null && allowEstimate ? pinRoute == null ? sketch : {
        ...pinRoute, 'from': from, if (from == 'gps') 'fromLabel': 'Walkway near your location',
      } : null;
      if (r != null && (r['pts'] as List).length > 1) return _RouteWalk(key: ValueKey((preview, r['verified'], from, to)), qp: qp, route: r);
      final query = _destination(qp['room'], qp['office']), details = '/map/place/$to?settled=1$query';
      final missing = [from, to].where((id) => id.isNotEmpty && d.previewAccess[id]?['nodeId'] == null)
          .map((id) => d.places[id]?['name'] ?? id).join(' and ');
      final previewMessage = (sketch?['pts'] as List?)?.length == 1 ? 'Both places share the same estimated walkway access.'
          : 'Route preview unavailable. Entrance connection needs a field check${missing.isEmpty ? '' : ' for $missing'}.';
      final message = samePlace ? 'Your starting point is already at this destination.'
          : result?.route.points.length == 1 ? 'Arrive at the shared entrance. ${result!.entrance.name}'
          : snapshot.hasError ? 'Couldn’t load verified walkways.'
          : loading != null && paths == null ? 'Loading verified walkways…'
          : !s.demo && evidence == MissingRouteEvidence.restrictions ? 'Walking route unavailable because of known walkway restrictions.'
          : !s.demo && evidence == MissingRouteEvidence.disconnected ? 'Walking route unavailable. The verified walkways are disconnected between these locations.'
          : from == 'pin' && (pinRoute?['pts'] as List?)?.length == 1 ? 'Your pin is already at the mapped entrance.'
          : from == 'pin' ? 'Pick a new start close to a mapped walkway that connects to this destination.'
          : from == 'gps'
          ? 'Walking route unavailable. A walkable connection from this point could not be established. Choose a campus place.'
          : preview || (r?['pts'] as List?)?.length == 1 ? previewMessage : 'Walking route unavailable. No mapped walkway links this start and entrance.';
      return _MapFrame(map: CampusMap(focus: dest['shape'] as String?, sel: dest['shape'] as String?,
        startPt: from == 'pin' || from == 'gps' ? _startPt(context.wf) : null),
        top: Row(children: [Expanded(child: backPill(context, dest['name'] as String, to: details))]),
        sheet: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(preview ? 'Route preview' : 'Walking directions', style: T.h2), const SizedBox(height: 8), Text(message, style: T.body), const SizedBox(height: 12),
          if (snapshot.hasError) Btn('Retry', kind: BK.outline, onTap: () => setState(() => loading = loadGraph?.call())),
          if (from == 'pin') Btn('Pick start on map', kind: BK.outline, to: '/map/pin?for=${enc(to)}$query'),
          Btn('Change start', kind: BK.outline, to: '/map/start?for=$to$query'),
          Btn('Change destination', kind: BK.outline, to: '/map?focus=1&routeFrom=${enc(from)}${preview ? '&preview=1' : ''}'),
          if (swap != null) Btn('Swap', icon: Icons.swap_horiz, kind: BK.outline, onTap: () => context.replace(swap)),
          Btn(query.isEmpty ? 'View building' : 'View destination details', to: details),
        ]));
    });
  }
}

class _RouteWalk extends StatefulWidget {
  const _RouteWalk({super.key, required this.qp, required this.route});
  final Map<String, String> qp;
  final Map route;
  @override State<_RouteWalk> createState() => _RouteState();
}

class _RouteState extends State<_RouteWalk> with SingleTickerProviderStateMixin {
  late final Map r; late final List<Offset> pts; late final List<double> seg, cum; late final AnimationController a;
  String state = 'idle'; Offset pan = Offset.zero;
  @override
  void initState() {
    super.initState();
    r = widget.route;
    pts = [for (final q in r['pts'] as List) Offset((q[0] as num).toDouble(), (q[1] as num).toDouble())];
    seg = [for (var i = 0; i < pts.length - 1; i++) (pts[i + 1] - pts[i]).distance]; cum = [0]; for (final x in seg) { cum.add(cum.last + x); }
    a = AnimationController(vsync: this, duration: Duration(milliseconds: 400 + (cum.last * 23).round()))..addStatusListener((st) { if (st == AnimationStatus.completed) setState(() => state = 'done'); });
    pan = Offset(double.tryParse(widget.qp['camX'] ?? '') ?? 0, double.tryParse(widget.qp['camY'] ?? '') ?? 0);
    if (widget.qp['walk'] == 'done') { state = 'done'; a.value = 1; }
  }
  @override void dispose() { a.dispose(); super.dispose(); }
  double get drawn => state == 'idle' ? cum.last : Curves.easeInOut.transform(a.value) * cum.last;
  int get passed { var i = 0; while (i < seg.length - 1 && drawn > cum[i + 1]) { i++; } return i; }
  String status() {
    final turns = seg.length - 1, p = passed;
    if (state == 'idle') return r['verified'] == true ? 'Walking route along verified walkways' : 'Follows the red-line map to estimated walkway access. Confirm the door on campus.';
    if (state == 'done' || a.value >= 1) return 'End of the ${r['verified'] == true ? 'walking route' : 'preview'} at ${r['toLabel']}.';
    if (a.value < .03) return 'Leaving ${r['fromLabel']}';
    if (r['zigzag'] == true && p < 2) return 'Zigzag out of CICT · turn ${p + 1} of $turns · ${_turn(p)}';
    return p < turns ? _turn(p) : 'Last stretch to the ${r['toLabel']}';
  }
  void _showSteps(BuildContext context) {
    final steps = r['instructions'] as List? ?? [for (var i = 0; i < pts.length - 2; i++) _turn(i)];
    showModalBottomSheet<void>(context: context, builder: (context) => SafeArea(child: ListView(
      padding: const EdgeInsets.all(16), children: [
        const Text('Walking steps', style: T.h2),
        ListTile(title: Text('Start at ${r['fromLabel']}')),
        for (final step in steps) ListTile(title: Text(step as String)),
        ListTile(title: Text('Arrive at ${r['toLabel']}')),
      ],
    )));
  }
  String _turn(int i) {
    final a = pts[i + 1] - pts[i], b = pts[i + 2] - pts[i + 1];
    final turn = math.atan2(a.dx * b.dy - a.dy * b.dx, a.dx * b.dx + a.dy * b.dy);
    if (turn.abs() < math.pi * 25 / 180) return 'Continue along the walkway';
    if (turn.abs() > math.pi * 155 / 180) return 'Turn around';
    return turn > 0 ? 'Turn right' : 'Turn left';
  }

  @override
  Widget build(BuildContext context) {
    final s = context.wf, d = s.data, from = (d.places[_routePlaceId(r['from'] as String)] as Map?) ?? {}, to = d.places[r['to']] as Map, room = widget.qp['room'] ?? r['room'] as String?, oid = widget.qp['office'];
    final query = _destination(room, oid), rr = resolveRoom(to, room);
    final previewQuery = widget.qp['preview'] == '1' ? '&preview=1' : '';
    final swap = _swappedRoute(d, r['from'] as String, r['to'] as String, previewQuery.isNotEmpty);
    final rOff = oid != null && d.offices[oid]?['place'] == r['to'] ? d.offices[oid] as Map : null;
    Widget arrival() {
      final floor = rr?['planFloor'] ?? rOff?['floor'] ?? (room == null ? (to['floors'] as List).firstOrNull : null);
      final hasPlan = (to['plans'] as Map?)?['$floor'] != null;
      return Btn(hasPlan ? floor == 0 ? 'Open floor plan' : 'Open Floor $floor' : 'View destination details',
        to: '/map/place/${r['to']}?settled=1$query${floor == null ? '' : '&floor=$floor'}&from=route&routeStart=${enc(r['from'] as String)}$previewQuery&camX=${pan.dx}&camY=${pan.dy}');
    }
    return Screen(tab: s.showAppTabs ? Tab4.map : null, child: LayoutBuilder(builder: (_, c) {
      final sheetH = math.min(350.0, c.maxHeight * .52);
      const topH = 70.0;
      final size = Size(c.maxWidth, c.maxHeight), mapH = math.max(1.0, size.height - sheetH - topH);
      final pad = EdgeInsets.fromLTRB(math.min(70.0, c.maxWidth * .2), math.min(40.0, mapH * .2), math.min(44.0, c.maxWidth * .15), math.min(46.0, mapH * .2));
      final f = fitPoints(pts, Size(size.width, mapH), pad);
      final vb = Rect.fromLTWH(f.o.dx - pan.dx / f.k, f.o.dy - topH / f.k - pan.dy / f.k, size.width / f.k, size.height / f.k);
      return Stack(children: [
        Positioned.fill(child: GestureDetector(onPanUpdate: state == 'play' ? null : (e) => setState(() => pan += e.delta), child: AnimatedBuilder(animation: a, builder: (_, __) => CampusMap(vb: vb, cover: false, sel: to['shape'] as String?, startShape: from['shape'] as String?, hide: [from['shape'], to['shape']].whereType<String>().toList(), noNeedle: true,
          extra: (cv, k) => _paintRoute(cv, k))))),
        Positioned(left: 12, right: 12, top: 12, child: Row(children: [
          backPill(context, 'Destination', to: '/map/place/${r['to']}?settled=1$query'),
          const SizedBox(width: 10),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(color: C.goldSoft, borderRadius: BorderRadius.circular(20), border: Border.all(color: C.goldLine)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Needle(size: 16),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      rr != null ? roomTitle(rr) : room ?? (rOff?['short'] ?? rOff?['name'] ?? to['shortName'] ?? 'Building') as String,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: T.small,
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ])),
        if (pan != Offset.zero) Positioned(right: 12, bottom: sheetH + 12, child: Material(color: C.cream, shape: const CircleBorder(), elevation: 4, child: IconBtn(Ic.target, label: 'Show the whole route', onTap: () => setState(() => pan = Offset.zero)))),
        Positioned(left: 0, right: 0, bottom: 0, child: Container(constraints: BoxConstraints(maxHeight: sheetH), decoration: const BoxDecoration(color: C.cream, borderRadius: BorderRadius.vertical(top: Radius.circular(26)), boxShadow: [BoxShadow(color: Color(0x293C2800), blurRadius: 30, offset: Offset(0, -10))]),
          child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
          child: AnimatedBuilder(animation: a, builder: (_, __) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [const Grab(),
            Text(r['verified'] == true ? 'Verified walking directions' : 'Route preview', style: T.label),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(flex: 4, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('FROM', style: T.label), Row(children: [Container(width: 12, height: 12, decoration: const BoxDecoration(color: C.blue, shape: BoxShape.circle)), const SizedBox(width: 7), Flexible(child: Text(r['fromLabel'] as String, style: T.h3.copyWith(fontSize: 15.5)))])])),
              const Padding(padding: EdgeInsets.only(top: 20, left: 6, right: 6), child: Icon(Ic.arrow, size: 20, color: C.muted)),
              Expanded(flex: 5, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('TO', style: T.label), Row(children: [Container(width: 12, height: 12, decoration: BoxDecoration(color: C.gold, shape: BoxShape.circle, border: Border.all(color: C.navy, width: 2))), const SizedBox(width: 7), Flexible(child: Text(r['toLabel'] as String, style: T.h3.copyWith(fontSize: 15.5)))])])),
            ]),
            Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: SizedBox(height: 38, child: Text(status(), maxLines: 2, style: TextStyle(fontFamily: T.ui, fontSize: 14, height: 1.3, color: state == 'idle' ? C.body : C.navy, fontWeight: state == 'idle' ? FontWeight.w400 : FontWeight.w700)))),
            if (r['meters'] case final num meters when state == 'idle')
              Text("${r['verified'] == true ? 'Walkway distance' : 'Estimated walkway distance'} · ${meters.round()} m · about ${r['minutes']} min", style: T.small),
            if (state != 'play') Row(children: [
              if (swap != null) ...[
                Expanded(child: Btn('Swap', icon: Icons.swap_horiz, kind: BK.outline, onTap: () => context.replace(swap))),
                const SizedBox(width: 8),
              ],
              Expanded(child: Btn('Change destination', kind: BK.outline, to: '/map?focus=1&routeFrom=${enc(r['from'] as String)}$previewQuery')),
            ]),
            if (state != 'play') TextButton(onPressed: () => _showSteps(context), child: const Text('Walking steps')),
            if (state == 'done') LinkBtn('Change start', to: '/map/start?for=${r['to']}$query'),
            if (state == 'play') Btn('Skip to entrance', kind: BK.outline, wide: true, onTap: () { a.value = 1; setState(() => state = 'done'); })
            else Row(children: state == 'done'
              ? [Expanded(flex: 4, child: Btn('Replay', kind: BK.outline, icon: Ic.undo, onTap: () { setState(() => state = 'play'); if (MediaQuery.disableAnimationsOf(context)) { a.value = 1; setState(() => state = 'done'); } else { a.forward(from: 0); } })), const SizedBox(width: 10), Expanded(flex: 5, child: arrival())]
              : [Expanded(flex: 5, child: Btn('Preview walk', icon: Ic.route, onTap: () { setState(() { state = 'play'; pan = Offset.zero; }); if (MediaQuery.disableAnimationsOf(context)) { a.value = 1; setState(() => state = 'done'); } else { a.forward(from: 0); } })), const SizedBox(width: 10), Expanded(flex: 4, child: Btn('Change start', kind: BK.outline, to: '/map/start?for=${r['to']}$query'))]),
          ]))))),
      ]);
    }));
  }
  void _paintRoute(Canvas c, double k) {
    final path = Path()..moveTo(pts[0].dx, pts[0].dy); for (final p in pts.skip(1)) { path.lineTo(p.dx, p.dy); }
    final m = path.computeMetrics().first, part = m.extractPath(0, drawn.clamp(.01, m.length));
    c.drawPath(part, Paint()..color = C.cream..style = PaintingStyle.stroke..strokeWidth = 9 / k..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round);
    c.drawPath(part, Paint()..color = const Color(0xFF123A9C)..style = PaintingStyle.stroke..strokeWidth = 5 / k..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round);
    final s0 = pts.first, e0 = pts.last;
    c.drawCircle(s0, 14 / k, Paint()..color = C.blue.withValues(alpha: .18)); c.drawCircle(s0, 7.5 / k, Paint()..color = C.blue); c.drawCircle(s0, 7.5 / k, Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 3 / k);
    c.drawCircle(e0, 10.5 / k, Paint()..color = C.gold); c.drawCircle(e0, 10.5 / k, Paint()..color = C.navy..style = PaintingStyle.stroke..strokeWidth = 2.5 / k);
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: e0, width: 6 / k, height: 9 / k), Radius.circular(1 / k)), Paint()..color = C.navy);
    final inset = math.min(27 / k, m.length / 3), along = state == 'idle' ? inset : drawn.clamp(inset, m.length - inset), tan = m.getTangentForOffset(along);
    if (tan != null) { c.save(); c.translate(tan.position.dx, tan.position.dy); c.rotate(-tan.angle); c.scale(.27 / k); arrowhead(c); c.restore(); }
    _label(c, k, s0, r['fromLabel'] as String, 'Start', below: true);
    _label(c, k, e0, (r['toShort'] ?? context.d.places[r['to']]['name']) as String, r['verified'] == true ? 'Entrance' : 'Estimated access', left: e0.dx > s0.dx);
  }
  void _label(Canvas c, double k, Offset at, String l1, String l2, {bool below = false, bool left = false}) {
    final t1 = TextPainter(text: TextSpan(text: l1, style: TextStyle(fontFamily: T.ui, fontSize: 12.5 / k, fontWeight: FontWeight.w700, color: C.navy)), textDirection: TextDirection.ltr)..layout();
    final t2 = TextPainter(text: TextSpan(text: l2, style: TextStyle(fontFamily: T.ui, fontSize: 11 / k, fontWeight: FontWeight.w600, color: C.muted)), textDirection: TextDirection.ltr)..layout();
    final w = math.max(t1.width, t2.width) + 18 / k, h = 36 / k, ox = below ? -w / 2 : left ? -w + 6 / k : -6 / k, oy = below ? 16 / k : -h - 16 / k;
    final rect = Rect.fromLTWH(at.dx + ox, at.dy + oy, w, h);
    c.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(8 / k)), Paint()..color = C.cream);
    c.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(8 / k)), Paint()..color = C.navy.withValues(alpha: .18)..style = PaintingStyle.stroke..strokeWidth = 1 / k);
    t1.paint(c, rect.topLeft + Offset(9 / k, 4 / k)); t2.paint(c, rect.topLeft + Offset(9 / k, 19 / k));
  }
}

/* ---------- 28D all stops of a process ---------- */
class StopsScreen extends StatelessWidget {
  const StopsScreen({super.key, required this.pid}); final String? pid;
  @override
  Widget build(BuildContext context) {
    final s = context.wf, d = s.data, id = s.demo && d.processes[pid] == null ? 'activity' : pid ?? '';
    final pr = s.processFor(id), stops = pr == null ? null : procStops(pr);
    final mapped = [
      for (final stp in stops ?? const [])
        if (d.places[stp.place] case final Map pl)
          if (d.shapeBy(pl['shape'] as String?) case final CampusShape shape)
            (stop: stp, shape: shape),
    ];
    if (pr == null || mapped.isEmpty) return const UnavailableScreen('Campus stops', 'This process guide is unavailable.', back: '/directory?tab=processes');
    final done = s.procDone[id] ?? [], nextStep = nextOf(pr, done);
    final pts = [for (final item in mapped) Offset(item.shape.cx, item.shape.cy)];
    final stopShapes = [for (final item in mapped) item.shape.name];
    return Screen(tab: s.showAppTabs ? Tab4.map : null, child: LayoutBuilder(builder: (_, c) {
      final sheetH = math.min(330.0, c.maxHeight * .52), mapH = math.max(1.0, c.maxHeight - sheetH - 70);
      final pad = EdgeInsets.symmetric(horizontal: math.min(60.0, c.maxWidth * .18), vertical: math.min(60.0, mapH * .2));
      final f = fitPoints(pts, Size(c.maxWidth, mapH), pad), k = math.min(math.max(0.01, f.k), 5.5);
      final vb = Rect.fromCenter(center: Offset((pts.map((p) => p.dx).reduce(math.min) + pts.map((p) => p.dx).reduce(math.max)) / 2, (pts.map((p) => p.dy).reduce(math.min) + pts.map((p) => p.dy).reduce(math.max)) / 2 + (sheetH - 70) / 2 / k), width: c.maxWidth / k, height: c.maxHeight / k);
      return Stack(children: [
        Positioned.fill(child: CampusMap(vb: vb, cover: false, noNeedle: true, hide: stopShapes, stopShapes: stopShapes, extra: (cv, kk) {
          for (var i = 1; i < pts.length; i++) { final p = Path()..moveTo(pts[i - 1].dx, pts[i - 1].dy)..lineTo(pts[i].dx, pts[i].dy); for (final m in p.computeMetrics()) { var x = 0.0; while (x < m.length) { cv.drawPath(m.extractPath(x, x + 7 / kk), Paint()..color = const Color(0xFF123A9C)..style = PaintingStyle.stroke..strokeWidth = 3 / kk..strokeCap = StrokeCap.round); x += 13 / kk; } } }
          for (var i = 0; i < pts.length; i++) { final st = stopState(mapped[i].stop, done, nextStep), fill = st == 'done' ? C.ok : st == 'now' ? C.gold : C.navy2;
            cv.drawCircle(pts[i], 19 / kk, Paint()..color = C.cream.withValues(alpha: .92)); cv.drawCircle(pts[i], 14 / kk, Paint()..color = fill); cv.drawCircle(pts[i], 14 / kk, Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 2.5 / kk);
            final tp = TextPainter(text: TextSpan(text: st == 'done' ? '✓' : '${i + 1}', style: TextStyle(fontFamily: T.ui, fontWeight: FontWeight.w800, fontSize: 14 / kk, color: st == 'now' ? C.navy : Colors.white)), textDirection: TextDirection.ltr)..layout();
            tp.paint(cv, pts[i] - Offset(tp.width / 2, tp.height / 2)); }
        })),
        Positioned(left: 12, right: 12, top: 12, child: Row(children: [
          backPill(context, 'Back to ${pr['short']} steps', to: '/directory/process/$id'),
          const Spacer(),
          EmblemCrest(size: 36, radius: 11, onTap: s.showAppTabs ? () => context.go('/home') : null),
        ])),
        Positioned(left: 0, right: 0, bottom: 0, child: Container(constraints: BoxConstraints(maxHeight: sheetH), padding: const EdgeInsets.fromLTRB(20, 10, 20, 16), decoration: const BoxDecoration(color: C.cream, borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
          child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [const Grab(),
            Row(children: [const Expanded(child: Text('Buildings to walk to', style: T.h2)), Text('${done.length} of ${(pr['steps'] as List).length} steps done', style: T.small)]), const SizedBox(height: 10),
            ProgressBar(done.length, (pr['steps'] as List).length), const SizedBox(height: 10),
            for (var i = 0; i < mapped.length; i++) _stopRow(context, mapped[i].stop, i, stopState(mapped[i].stop, done, nextStep), id),
            const SizedBox(height: 8), const Text('Dashed lines show the order of stops, not a surveyed walkway.', style: T.small),
          ])))),
      ]);
    }));
  }
}
Widget _stopRow(BuildContext context, ({String place, List<int> steps, List<String> offices}) stp, int i, String st, String pid) {
  final d = context.d, pl = d.places[stp.place] as Map?;
  if (pl == null) return const SizedBox.shrink();
  return InkWell(onTap: () => context.push('/map/place/${stp.place}?${stp.offices.isNotEmpty ? 'office=${stp.offices.first}&' : ''}from=stops&pid=$pid&settled=1'), child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Row(children: [
    Container(width: 30, height: 30, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, color: st == 'done' ? C.ok : st == 'now' ? C.gold : Colors.white, border: Border.all(color: st == 'todo' ? C.navy2 : Colors.transparent, width: 2)),
      child: st == 'done' ? const Icon(Ic.check, size: 16, color: Colors.white) : Text('${i + 1}', style: TextStyle(fontWeight: FontWeight.w800, color: st == 'now' ? C.navy : C.navy2))),
    const SizedBox(width: 12),
    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(pl['name'] as String, style: T.h3), Text('Step${stp.steps.length > 1 ? 's' : ''} ${stp.steps.join(' and ')}${stp.offices.isNotEmpty ? ' · ${stp.offices.toSet().map((o) => shortOf(d, o)).join(', ')}' : ''}', style: T.small)])),
    st == 'now' ? const Pill('Next', kind: PK.gold) : const Icon(Ic.chev, color: C.navy2)])));
}
