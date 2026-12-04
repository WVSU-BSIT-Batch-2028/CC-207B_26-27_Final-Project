import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/processes_repository.dart';
import 'core.dart';
import 'map_catalog.dart' show floorLabel;
import 'process_resources.dart';
import 'ui.dart';
import 'unavailable.dart';

String processCategory(ProcessGuide guide) {
  final name = '${guide.id} ${guide.name}'.toLowerCase();
  if (RegExp(r'scholar|subsidy|financial|grant|tes\b').hasMatch(name)) return 'Scholarships & assistance';
  if (RegExp(r'organization|activity|accreditation|permit').hasMatch(name)) return 'Student activities';
  if (RegExp(r'dormitory|housing|health|counsel').hasMatch(name)) return 'Student services';
  return 'Academic requests';
}

bool matchesProcess(ProcessGuide guide, String query) => [guide.name, guide.summary, guide.beforeYouStart,
  ...guide.documents, ...guide.notes, ...guide.steps.expand((step) => [step.title, step.action])]
    .join(' ').toLowerCase().contains(query.trim().toLowerCase());

const _categories = ['Student activities', 'Academic requests', 'Scholarships & assistance', 'Student services'];
IconData _categoryIcon(String category) => switch (category) {
  'Scholarships & assistance' => Icons.school_outlined,
  'Student activities' => Icons.groups_outlined,
  'Student services' => Icons.support_agent_outlined,
  _ => Icons.assignment_outlined,
};

String _bundledCategory(String id, Map record) {
  if (id == 'activity') return 'Student activities';
  final name = '$id ${record['title'] ?? ''}'.toLowerCase();
  if (RegExp(r'organization|activity|accreditation|permit').hasMatch(name)) return 'Student activities';
  return 'Academic requests';
}

bool _matchesBundled(Map record, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  return [record['title'], record['intro'], ...(record['keywords'] as List? ?? [])].join(' ').toLowerCase().contains(q);
}

class LiveProcessList extends StatefulWidget {
  const LiveProcessList({super.key, required this.query, this.activityStopsSummary, this.onReset});
  final String query;
  final String? activityStopsSummary;
  final VoidCallback? onReset;
  @override
  State<LiveProcessList> createState() => _LiveProcessListState();
}

class _LiveProcessListState extends State<LiveProcessList> {
  ProcessesRepository? repository;
  Future<List<ProcessGuide>>? pending;
  String? category;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = context.wf.processes;
    if (repository != next) { repository = next; pending = next?.list(''); }
  }
  void refresh() => setState(() { pending = repository!.list(''); });
  @override
  Widget build(BuildContext context) {
    final state = context.wf;
    if (repository == null) return const NoteBox(Text('Connect to Supabase to view university process guides.'));
    final bundled = [
      for (final entry in state.data.processes.entries)
        if (state.processFor(entry.key) != null && !state.demo && entry.key == 'activity')
          (id: entry.key, record: entry.value as Map, category: _bundledCategory(entry.key, entry.value as Map)),
    ];
    final matchingBundled = bundled.where((item) => _matchesBundled(item.record, widget.query)).toList();
    return FutureBuilder<List<ProcessGuide>>(future: pending, builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Padding(padding: EdgeInsets.symmetric(vertical: 32), child: Column(children: [
          CircularProgressIndicator(color: C.navy2), SizedBox(height: 14), Text('Loading process guides…', style: T.small),
        ]));
      }
      if (snapshot.hasError) return _ProcessError(onRetry: refresh);
      final all = (snapshot.data ?? []).where((guide) => !guide.isDemo).toList();
      final matches = all.where((guide) => matchesProcess(guide, widget.query)).toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      final visible = matches.where((guide) => category == null || processCategory(guide) == category).toList();
      final visibleBundled = matchingBundled.where((item) => category == null || item.category == category).toList();
      final activeCategories = _categories.where((c) => all.any((p) => processCategory(p) == c) || bundled.any((b) => b.category == c)).toList();
      final totalCount = all.length + bundled.length;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Process guides', style: T.h2),
          ])),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(color: C.blueSoft, borderRadius: BorderRadius.circular(99)),
            child: Text('$totalCount ${repository!.isDemo ? 'sample' : 'guides'}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: C.navy2)),
          ),
          const SizedBox(width: 4),
          IconBtn(Icons.refresh, label: 'Refresh process guides', onTap: refresh),
        ]),
        const SizedBox(height: 2),
        const Text('Requirements, official WVSU forms, and building stops in one place.', style: T.small),
        const SizedBox(height: 14),
        SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
          for (final value in <String?>[null, ...activeCategories]) Builder(builder: (_) {
            final selected = category == value;
            final count = value == null ? totalCount : all.where((p) => processCategory(p) == value).length + bundled.where((b) => b.category == value).length;
            return Padding(padding: const EdgeInsets.only(right: 8), child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                decoration: BoxDecoration(
                  color: selected ? C.navy2 : Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: selected ? null : Border.all(color: C.line2),
                  boxShadow: selected ? const [BoxShadow(color: Color(0x24132D6B), blurRadius: 8, offset: Offset(0, 3))] : null,
                ),
                child: Material(color: Colors.transparent, borderRadius: BorderRadius.circular(14), clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => setState(() => category = value),
                    child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9), child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(value == null ? Icons.apps_rounded : _categoryIcon(value), size: 16, color: selected ? C.gold : C.navy2),
                      const SizedBox(width: 7),
                      Text(value ?? 'All guides', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: selected ? Colors.white : C.navy2)),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(color: selected ? const Color(0x29FFFFFF) : C.sand, borderRadius: BorderRadius.circular(99)),
                        child: Text('$count', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: selected ? Colors.white : C.muted)),
                      ),
                    ])),
                  ),
                ),
              ),
            ));
          }),
        ])),
        const SizedBox(height: 16),
        if (totalCount == 0) const CardBox(child: Text('No published process guides yet.', style: T.body))
        else if (visible.isEmpty && visibleBundled.isEmpty) CardBox(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('No matching guides', style: T.h3), const SizedBox(height: 6),
          const Text('Try a shorter search or choose All guides.', style: T.small),
          const SizedBox(height: 8),
          Btn('Show all guides', kind: BK.outline, small: true, onTap: () {
            setState(() => category = null);
            if (widget.onReset != null) { widget.onReset!(); }
            else { context.replace('/directory?tab=processes'); }
          }),
        ]))
        else for (final group in _categories.where((c) => visible.any((p) => processCategory(p) == c) || visibleBundled.any((b) => b.category == c))) ...[
          Builder(builder: (_) {
            final groupGuides = visible.where((p) => processCategory(p) == group).toList();
            final groupBundled = visibleBundled.where((b) => b.category == group).toList();
            final count = groupGuides.length + groupBundled.length;
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(padding: const EdgeInsets.only(bottom: 10), child: Row(children: [
                Container(width: 28, height: 28, decoration: BoxDecoration(color: C.blueSoft, borderRadius: BorderRadius.circular(8)),
                  child: Icon(_categoryIcon(group), size: 16, color: C.navy2)),
                const SizedBox(width: 10),
                Text('$group ($count)', style: T.h3),
              ])),
              for (final item in groupBundled) Padding(padding: const EdgeInsets.only(bottom: 12), child: item.id == 'activity'
                ? _FeaturedActivityCard(record: item.record, stopsSummary: widget.activityStopsSummary, doneCount: (state.procDone[item.id] ?? []).length)
                : _BundledGuideCard(
                    id: item.id,
                    record: item.record,
                    group: group,
                    stopsSummary: widget.activityStopsSummary,
                    doneCount: (state.procDone[item.id] ?? []).length,
                  )),
              for (final guide in groupGuides) Padding(padding: const EdgeInsets.only(bottom: 12), child: _PublishedGuideCard(
                guide: guide,
                group: group,
                doneCount: (state.procDone[guide.id] ?? []).length,
              )),
              const SizedBox(height: 8),
            ]);
          }),
        ],
        const NoteBox(Text('Choose a guide to check what to prepare and follow the steps. Confirm current deadlines and fees with the responsible office.'), icon: Ic.info),
      ]);
    });
  }
}

class _FeaturedActivityCard extends StatelessWidget {
  const _FeaturedActivityCard({required this.record, this.stopsSummary, required this.doneCount});
  final Map record;
  final String? stopsSummary;
  final int doneCount;

  @override
  Widget build(BuildContext context) {
    final steps = record['steps'] as List;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: Material(
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push('/directory/process/activity'),
          child: Ink(
            decoration: BoxDecoration(
              gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF1E4497), C.navy, C.night]),
              borderRadius: BorderRadius.circular(22),
              boxShadow: const [BoxShadow(color: Color(0x33132D6B), blurRadius: 20, offset: Offset(0, 10))],
            ),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(color: const Color(0x29F3B53A), borderRadius: BorderRadius.circular(99), border: Border.all(color: const Color(0x66F3B53A))),
                    child: const Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Ic.route, size: 13, color: C.gold),
                      SizedBox(width: 6),
                      Text('STEP-BY-STEP CAMPUS ROUTE', style: TextStyle(fontFamily: T.ui, fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: .9, color: C.gold)),
                    ]),
                  ),
                  const Spacer(),
                  const Icon(Ic.chev, color: Colors.white),
                ]),
                const SizedBox(height: 12),
                Text(record['title'] as String, style: T.h2.copyWith(color: Colors.white, fontSize: 22)),
                const SizedBox(height: 6),
                Text(record['intro'] as String, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: T.ui, fontSize: 13.5, height: 1.45, color: Color(0xD9FFFFFF))),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(color: const Color(0x1AFFFFFF), borderRadius: BorderRadius.circular(12)),
                  child: const Row(children: [
                    Icon(Ic.pin, size: 15, color: C.gold),
                    SizedBox(width: 8),
                    Expanded(child: Text('CICT Building → Student’s Center → Administration', style: TextStyle(fontFamily: T.ui, fontSize: 12.5, fontWeight: FontWeight.w600, color: Colors.white))),
                  ]),
                ),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  Pill('${steps.length} steps', kind: PK.gold),
                  if (stopsSummary != null) Pill(stopsSummary!, kind: PK.gold),
                  if (doneCount > 0) Pill('$doneCount of ${steps.length} done', kind: PK.ok),
                ]),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _BundledGuideCard extends StatelessWidget {
  const _BundledGuideCard({required this.id, required this.record, required this.group, this.stopsSummary, required this.doneCount});
  final String id, group;
  final Map record;
  final String? stopsSummary;
  final int doneCount;

  @override
  Widget build(BuildContext context) {
    final steps = record['steps'] as List;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: CardBox(
        shadow: true,
        border: C.goldLine,
        onTap: () => context.push('/directory/process/${enc(id)}'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: C.goldSoft, borderRadius: BorderRadius.circular(12)), child: Icon(_categoryIcon(group), color: C.navy, size: 22)),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(record['title'] as String, style: T.h3),
              if (record['intro'] is String) ...[const SizedBox(height: 4), Text(record['intro'] as String, maxLines: 2, overflow: TextOverflow.ellipsis, style: T.small)],
            ])),
            const SizedBox(width: 6),
            const Icon(Ic.chev, color: C.navy2),
          ]),
          if (doneCount > 0) ...[
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: ProgressBar(doneCount, steps.length, h: 6)),
              const SizedBox(width: 10),
              Text('$doneCount of ${steps.length} done', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: C.ok)),
            ]),
          ],
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            Tag('${steps.length} steps', icon: Ic.list),
            if (stopsSummary != null) Tag(stopsSummary!, icon: Ic.map, gold: true),
            const Tag('Interactive stops map', icon: Ic.pin),
          ]),
        ]),
      ),
    );
  }
}

class _PublishedGuideCard extends StatelessWidget {
  const _PublishedGuideCard({required this.guide, required this.group, required this.doneCount});
  final ProcessGuide guide;
  final String group;
  final int doneCount;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: CardBox(
        shadow: true,
        onTap: () => context.push('/directory/process/${enc(guide.id)}'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: C.blueSoft, borderRadius: BorderRadius.circular(12)), child: Icon(_categoryIcon(group), color: C.navy2, size: 22)),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(guide.name, style: T.h3),
              if (guide.summary?.isNotEmpty == true) ...[const SizedBox(height: 4), Text(guide.summary!, maxLines: 2, overflow: TextOverflow.ellipsis, style: T.small)],
            ])),
            const SizedBox(width: 6),
            const Icon(Ic.chev, color: C.navy2),
          ]),
          if (doneCount > 0 && guide.steps.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: ProgressBar(doneCount, guide.steps.length, h: 6)),
              const SizedBox(width: 10),
              Text('$doneCount of ${guide.steps.length} done', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: C.ok)),
            ]),
          ],
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            Tag('${guide.steps.length} steps', icon: Ic.list),
            Tag('${guide.documents.length} documents', icon: Icons.description_outlined),
            Tag(guide.isDemo ? 'Sample guide' : 'Published', icon: Ic.check),
          ]),
        ]),
      ),
    );
  }
}

class _ProcessError extends StatelessWidget {
  const _ProcessError({required this.onRetry});
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => CardBox(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    const Text('Couldn’t load process guides.', style: T.h3), const SizedBox(height: 6),
    const Text('Check your connection and try again.', style: T.small), const SizedBox(height: 12),
    Btn('Retry', kind: BK.outline, onTap: onRetry),
  ]));
}

class LiveProcessScreen extends StatefulWidget {
  const LiveProcessScreen({super.key, required this.id});
  final String id;
  @override
  State<LiveProcessScreen> createState() => _LiveProcessScreenState();
}

class _LiveProcessScreenState extends State<LiveProcessScreen> {
  ProcessesRepository? repository;
  String? _loadedId;
  Future<ProcessGuide?>? pending;
  final prepared = <int>{};

  void _loadProgress(WFState state) {
    unawaited(ProgressStore().get(widget.id).then((stored) {
      if (mounted && stored.isNotEmpty && (state.procDone[widget.id]?.isEmpty ?? true)) {
        state.setProcessDone(widget.id, stored);
      }
    }));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = context.wf;
    final next = state.processes;
    if (next != repository || _loadedId != widget.id) {
      repository = next;
      _loadedId = widget.id;
      pending = next?.get(widget.id);
      _loadProgress(state);
    }
  }

  @override
  void didUpdateWidget(covariant LiveProcessScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.id != oldWidget.id) {
      prepared.clear();
      _loadedId = widget.id;
      pending = repository?.get(widget.id);
      _loadProgress(context.wfr);
    }
  }
  @override
  Widget build(BuildContext context) {
    final state = context.wf;
    if (repository == null) return const UnavailableScreen('University process', 'This process guide is unavailable.', back: '/directory?tab=processes');
    return Screen(tab: state.showAppTabs ? Tab4.directory : null, child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: Column(children: [
      const TopBar(title: 'Process guide', backLabel: 'Processes', back: '/directory?tab=processes'),
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 110), children: [
        FutureBuilder<ProcessGuide?>(future: pending, builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) return const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator(color: C.navy2)));
          if (snapshot.hasError) return _ProcessError(onRetry: () => setState(() { pending = repository!.get(widget.id); }));
          final guide = snapshot.data;
          if (guide == null) return const NoteBox(Text('This guide is no longer published or is unavailable. Return to Processes to choose another guide.'));
          final done = state.procDone[guide.id] ?? [];
          final completed = guide.steps.where((step) => done.contains(step.position)).length;
          final nextStep = guide.steps.where((step) => !done.contains(step.position)).firstOrNull;
          final destinations = {for (final step in guide.steps) for (final office in processDestinations(state.data, step)) office.id: office};
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                gradient: const RadialGradient(center: Alignment(.8, -.6), radius: 1.4, colors: [Color(0xFF214A9F), C.navy, C.night]),
                borderRadius: BorderRadius.circular(24),
                boxShadow: const [BoxShadow(color: Color(0x33132D6B), blurRadius: 24, offset: Offset(0, 12))],
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(processCategory(guide).toUpperCase(), style: const TextStyle(fontFamily: T.ui, fontSize: 11, letterSpacing: 1.3, fontWeight: FontWeight.w800, color: C.gold)),
                const SizedBox(height: 10),
                Text(guide.name, style: T.h1().copyWith(color: Colors.white)),
                if (guide.summary?.isNotEmpty == true) ...[const SizedBox(height: 10), Text(guide.summary!, style: T.body.copyWith(color: const Color(0xD9FFFFFF)))],
                const SizedBox(height: 16),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  Pill('${guide.steps.length} steps', kind: PK.gold),
                  Pill('${guide.documents.length} documents', kind: PK.gold),
                  Pill('${destinations.length} mapped offices', kind: PK.gold),
                ]),
              ]),
            ),
            const SizedBox(height: 16),
            CardBox(shadow: true, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Expanded(child: Text('Your progress', style: T.h3)),
                Pill(completed == guide.steps.length && guide.steps.isNotEmpty ? 'All done' : '$completed / ${guide.steps.length}', kind: completed == guide.steps.length && guide.steps.isNotEmpty ? PK.ok : PK.plain),
              ]),
              const SizedBox(height: 10),
              ProgressBar(completed, guide.steps.length),
              const SizedBox(height: 8),
              Text(nextStep != null ? 'Next up: ${nextStep.title}' : 'Prepare your documents, then complete each step.', style: T.small),
            ])),
            if (guide.beforeYouStart?.isNotEmpty == true) ...[const SizedBox(height: 20), const Text('Before you start', style: T.h2), const SizedBox(height: 10), NoteBox(Text(guide.beforeYouStart!), icon: Ic.info)],
            const SizedBox(height: 20),
            Row(children: [
              Expanded(child: Text('Documents to prepare (${guide.documents.length})', style: T.h2)),
              if (guide.documents.isNotEmpty) Text('${prepared.length} ready', style: T.small),
            ]),
            const SizedBox(height: 8),
            if (guide.documents.isEmpty) const Text('No document requirements are listed. Confirm with the responsible office.', style: T.small)
            else ListBox([for (final (index, document) in guide.documents.indexed) Material(
              color: prepared.contains(index) ? C.okSoft : C.paper,
              child: CheckboxListTile(
                activeColor: C.ok,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                controlAffinity: ListTileControlAffinity.leading,
                value: prepared.contains(index),
                title: Text(document, style: T.body.copyWith(color: prepared.contains(index) ? C.ok : C.ink, decoration: prepared.contains(index) ? TextDecoration.lineThrough : null)),
                onChanged: (_) => setState(() { prepared.contains(index) ? prepared.remove(index) : prepared.add(index); }),
              ),
            )]),
            ...liveProcessExtras(context, state.data, guide),
            if (guide.notes.isNotEmpty) ...[const SizedBox(height: 20), const Text('Important notes', style: T.h2), const SizedBox(height: 8),
              for (final note in guide.notes) Padding(padding: const EdgeInsets.only(bottom: 8), child: NoteBox(Text(note), kind: NK.warn))],
            const SizedBox(height: 20), Row(children: [const Expanded(child: Text('Follow the steps', style: T.h2)), Text('$completed / ${guide.steps.length}', style: T.small)]),
            const SizedBox(height: 10), ProgressBar(completed, guide.steps.length), const SizedBox(height: 14),
            if (guide.steps.isEmpty) const Text('No steps have been published yet.', style: T.small),
            for (final (index, step) in guide.steps.indexed) Builder(builder: (_) {
              final isDone = done.contains(step.position);
              return Padding(padding: const EdgeInsets.only(bottom: 12), child: CardBox(
                shadow: true,
                border: isDone ? const Color(0xFF9ED4B4) : C.line,
                color: isDone ? const Color(0xFFF6FCF8) : C.paper,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    CircleAvatar(radius: 16, backgroundColor: isDone ? C.ok : C.blueSoft, child: isDone ? const Icon(Ic.check, size: 16, color: Colors.white) : Text('${index + 1}', style: T.h3)),
                    const SizedBox(width: 10),
                    Expanded(child: Text(step.title, style: T.h3.copyWith(color: isDone ? C.ok : C.ink))),
                  ]),
                  const SizedBox(height: 10), Text(step.action, style: T.body), const SizedBox(height: 10),
                  CheckboxListTile(value: isDone, activeColor: C.ok, contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading,
                    title: Text(isDone ? 'Completed' : 'Mark completed', style: T.small.copyWith(fontWeight: FontWeight.w600, color: isDone ? C.ok : C.muted)),
                    onChanged: (_) {
                      state.toggleProcessStep(guide.id, step.position);
                      unawaited(ProgressStore().setDone(guide.id, state.procDone[guide.id] ?? const []));
                    }),
                  for (final office in processDestinations(state.data, step)) LinkBtn('${office.name} · map', icon: Ic.map, to: office.route),
                ]),
              ));
            }),
            if (guide.source?.isNotEmpty == true) ...[const SizedBox(height: 16), const Text('Source', style: T.h3), const SizedBox(height: 8), SelectableText(guide.source!, style: T.small),
              LinkBtn('Copy source reference', icon: Icons.copy_outlined, onTap: () async {
                await Clipboard.setData(ClipboardData(text: guide.source!));
                state.showToast('Source reference copied.');
              })],
          ]);
        }),
      ])),
    ]))));
  }
}

List<Widget> liveProcessExtras(BuildContext context, WFData data, ProcessGuide guide) {
  final resources = processResources(guide);
  final destinations = {
    for (final step in guide.steps)
      for (final office in processDestinations(data, step)) office.id: office,
  };
  return [
    const SizedBox(height: 20),
    const Text('Official forms & references', style: T.h2),
    const SizedBox(height: 6),
    const Text(
      'Open the latest posted copy. Supporting documents such as grades or medical certificates are obtained from the issuing office.',
      style: T.small,
    ),
    const SizedBox(height: 10),
    for (final resource in resources)
      Padding(padding: const EdgeInsets.only(bottom: 8), child: _ResourceCard(resource: resource)),
    if (destinations.isNotEmpty) ...[
      const SizedBox(height: 20),
      const Text('Where to go', style: T.h2),
      const SizedBox(height: 6),
      const Text('Offices referenced by this guide. Check each step for when to visit.', style: T.small),
      const SizedBox(height: 12),
      for (final office in destinations.values)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: CardBox(
            shadow: true,
            pad: EdgeInsets.zero,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Semantics(
                label: 'Campus map showing ${office.buildingName}',
                child: ExcludeSemantics(
                  child: SizedBox(
                    height: 150,
                    child: Stack(children: [
                      Positioned.fill(
                        child: ClipRect(
                          child: IgnorePointer(
                            child: CampusMap(
                              vb: _officeViewport(data, office),
                              focus: office.shape,
                              sel: office.shape,
                              noNeedle: true,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 12,
                        bottom: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(color: const Color(0xCC132D6B), borderRadius: BorderRadius.circular(10)),
                          child: Text(office.buildingName, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(office.name, style: T.h3),
                  const SizedBox(height: 4),
                  Text('${office.buildingName} · ${floorLabel(office.floor)}', style: T.small),
                  const SizedBox(height: 12),
                  Btn('View ${office.name} on map', icon: Ic.pin, kind: BK.outline, wide: true, to: office.route),
                ]),
              ),
            ]),
          ),
        ),
    ],
  ];
}

class _ResourceCard extends StatelessWidget {
  const _ResourceCard({required this.resource});
  final ProcessResource resource;
  Future<void> open(BuildContext context) async {
    try {
      final opened = await launchUrl(Uri.parse(resource.url), mode: LaunchMode.externalApplication);
      if (opened || !context.mounted) return;
    } catch (_) { if (!context.mounted) return; }
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: const Text('Could not open the document. Copy the link and open it in your browser.'), action: SnackBarAction(label: 'Copy link', onPressed: () => Clipboard.setData(ClipboardData(text: resource.url)))));
  }
  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.click,
    child: CardBox(shadow: true, pad: const EdgeInsets.all(14), onTap: () => open(context), child: Row(children: [
      Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: C.blueSoft, borderRadius: BorderRadius.circular(12)), child: Icon(resource.form ? Icons.picture_as_pdf_outlined : Icons.link, color: C.navy2)),
      const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(resource.title, style: T.h3), const SizedBox(height: 3), Text(resource.form ? 'Official WVSU PDF · tap to open' : 'Official WVSU reference · tap to open', style: T.small)])),
      const SizedBox(width: 8), const Icon(Ic.ext, color: C.navy2, size: 18),
    ])),
  );
}

Rect? _officeViewport(WFData data, ProcessDestination office) {
  final shape = data.shapeBy(office.shape);
  if (shape == null) return null;
  return Rect.fromCenter(center: Offset(shape.cx, shape.cy), width: 180, height: 100);
}
