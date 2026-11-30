import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:go_router/go_router.dart';

import '../data/processes_repository.dart';
import 'core.dart';
import 'ui.dart';
import 'unavailable.dart';
import 'process_resources.dart';
import 'map_catalog.dart' show floorLabel;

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

const _categories = ['Academic requests', 'Scholarships & assistance', 'Student activities', 'Student services'];
IconData _categoryIcon(String category) => switch (category) {
  'Scholarships & assistance' => Icons.school_outlined,
  'Student activities' => Icons.groups_outlined,
  'Student services' => Icons.support_agent_outlined,
  _ => Icons.assignment_outlined,
};

class LiveProcessList extends StatefulWidget {
  const LiveProcessList({super.key, required this.query});
  final String query;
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
    if (repository == null) return const NoteBox(Text('Connect to Supabase to view university process guides.'));
    return FutureBuilder<List<ProcessGuide>>(future: pending, builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) return const Padding(padding: EdgeInsets.all(24), child: Column(children: [CircularProgressIndicator(), SizedBox(height: 12), Text('Loading process guides…', style: T.small)]));
      if (snapshot.hasError) return _ProcessError(onRetry: refresh);
      final all = snapshot.data ?? [];
      final matches = all.where((guide) => matchesProcess(guide, widget.query)).toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      final visible = matches.where((guide) => category == null || processCategory(guide) == category).toList();
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [const Expanded(child: Text('Process guides', style: T.h2)), IconBtn(Icons.refresh, label: 'Refresh process guides', onTap: refresh)]),
        Text('${all.length} ${repository!.isDemo ? 'sample' : 'published'} guides · Requirements and steps in one place', style: T.small),
        const SizedBox(height: 14),
        const NoteBox(Text('Choose a guide to check what to prepare and follow the steps. Confirm current deadlines and fees with the responsible office.'), icon: Ic.list),
        const SizedBox(height: 16),
        SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
          for (final value in <String?>[null, ..._categories.where((c) => all.any((p) => processCategory(p) == c))])
            Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(
              label: Text(value ?? 'All guides'), selected: category == value,
              onSelected: (_) => setState(() => category = value),
            )),
        ])),
        const SizedBox(height: 16),
        if (all.isEmpty) const CardBox(child: Text('No published process guides yet.', style: T.body))
        else if (visible.isEmpty) CardBox(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('No matching guides', style: T.h3), const SizedBox(height: 6),
          const Text('Try a shorter search or choose All guides.', style: T.small),
          LinkBtn('Show all guides', onTap: () => context.replace('/directory?tab=processes')),
        ]))
        else for (final group in _categories.where((c) => visible.any((p) => processCategory(p) == c))) ...[
          Padding(padding: const EdgeInsets.only(bottom: 10), child: Text('$group (${visible.where((p) => processCategory(p) == group).length})', style: T.h3)),
          for (final guide in visible.where((p) => processCategory(p) == group)) Padding(padding: const EdgeInsets.only(bottom: 12), child: CardBox(
            onTap: () => context.push('/directory/process/${enc(guide.id)}'),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: C.blueSoft, borderRadius: BorderRadius.circular(12)), child: Icon(_categoryIcon(group), color: C.navy2, size: 22)),
                const SizedBox(width: 12), Expanded(child: Text(guide.name, style: T.h3)), const Icon(Ic.chev, color: C.navy2),
              ]),
              if (guide.summary?.isNotEmpty == true) ...[const SizedBox(height: 10), Text(guide.summary!, maxLines: 3, overflow: TextOverflow.ellipsis, style: T.small)],
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [Tag('${guide.steps.length} steps', icon: Ic.list), Tag('${guide.documents.length} documents', icon: Icons.description_outlined), Tag(guide.isDemo ? 'Sample guide' : 'Published', icon: Ic.check)]),
            ]),
          )),
          const SizedBox(height: 8),
        ],
      ]);
    });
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
  Future<ProcessGuide?>? pending;
  final prepared = <int>{};
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = context.wf.processes;
    if (next != repository) { repository = next; pending = next?.get(widget.id); }
  }
  @override
  Widget build(BuildContext context) {
    final state = context.wf;
    if (repository == null) return const UnavailableScreen('University process', 'This process guide is unavailable.', back: '/directory?tab=processes');
    return Screen(tab: state.signed ? Tab4.directory : null, child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: Column(children: [
      const TopBar(title: 'Process guide', backLabel: 'Processes', back: '/directory?tab=processes'),
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 110), children: [
        FutureBuilder<ProcessGuide?>(future: pending, builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError) return _ProcessError(onRetry: () => setState(() { pending = repository!.get(widget.id); }));
          final guide = snapshot.data;
          if (guide == null) return const NoteBox(Text('This guide is no longer published or is unavailable. Return to Processes to choose another guide.'));
          final done = state.procDone[guide.id] ?? [];
          final completed = guide.steps.where((step) => done.contains(step.position)).length;
          final resources = processResources(guide);
          final destinations = {for (final step in guide.steps) for (final office in processDestinations(state.data, step)) office.id: office};
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(padding: const EdgeInsets.all(20), decoration: BoxDecoration(color: C.navy, borderRadius: BorderRadius.circular(24)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(processCategory(guide).toUpperCase(), style: const TextStyle(fontFamily: T.ui, fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.w700, color: C.gold)),
              const SizedBox(height: 10), Text(guide.name, style: T.h1().copyWith(color: Colors.white)),
              if (guide.summary?.isNotEmpty == true) ...[const SizedBox(height: 10), Text(guide.summary!, style: T.body.copyWith(color: Colors.white70))],
              const SizedBox(height: 16), Wrap(spacing: 8, runSpacing: 8, children: [Pill('${guide.steps.length} steps', kind: PK.gold), Pill('${guide.documents.length} documents', kind: PK.gold), Pill('${destinations.length} mapped offices', kind: PK.gold)]),
            ])),
            const SizedBox(height: 16),
            CardBox(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [const Expanded(child: Text('Your progress', style: T.h3)), Text('$completed / ${guide.steps.length}', style: T.small)]), const SizedBox(height: 10), ProgressBar(completed, guide.steps.length),
              const SizedBox(height: 8), const Text('Prepare your documents, then complete each step.', style: T.small),
            ])),
            if (guide.beforeYouStart?.isNotEmpty == true) ...[const SizedBox(height: 20), const Text('Before you start', style: T.h2), const SizedBox(height: 10), NoteBox(Text(guide.beforeYouStart!), icon: Ic.info)],
            const SizedBox(height: 20), Text('Documents to prepare (${guide.documents.length})', style: T.h2), const SizedBox(height: 8),
            if (guide.documents.isEmpty) const Text('No document requirements are listed. Confirm with the responsible office.', style: T.small)
            else ListBox([for (final (index, document) in guide.documents.indexed) Material(color: C.paper, child: CheckboxListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4), controlAffinity: ListTileControlAffinity.leading,
              value: prepared.contains(index), title: Text(document, style: T.body),
              onChanged: (_) => setState(() { prepared.contains(index) ? prepared.remove(index) : prepared.add(index); }),
            ))]),
            const SizedBox(height: 20), const Text('Official forms & references', style: T.h2), const SizedBox(height: 6),
            const Text('Open the latest posted copy. Supporting documents such as grades or medical certificates are obtained from the issuing office.', style: T.small),
            const SizedBox(height: 10),
            for (final resource in resources) Padding(padding: const EdgeInsets.only(bottom: 8), child: _ResourceCard(resource: resource)),
            if (destinations.isNotEmpty) ...[
              const SizedBox(height: 20), const Text('Where to go', style: T.h2), const SizedBox(height: 6),
              const Text('Offices referenced by this guide. Check each step for when to visit.', style: T.small), const SizedBox(height: 12),
              for (final office in destinations.values) Padding(padding: const EdgeInsets.only(bottom: 12), child: CardBox(pad: EdgeInsets.zero, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Semantics(label: 'Campus map showing ${office.buildingName}', child: ExcludeSemantics(child: SizedBox(height: 150, child: ClipRect(child: IgnorePointer(child: CampusMap(vb: _officeViewport(state.data, office), focus: office.shape, sel: office.shape, noNeedle: true)))))),
                Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(office.name, style: T.h3), const SizedBox(height: 4), Text('${office.buildingName} · ${floorLabel(office.floor)}', style: T.small),
                  const SizedBox(height: 12), Btn('View ${office.name} on map', icon: Ic.pin, kind: BK.outline, wide: true, to: office.route),
                ])),
              ]))),
            ],
            if (guide.notes.isNotEmpty) ...[const SizedBox(height: 20), const Text('Important notes', style: T.h2), const SizedBox(height: 8),
              for (final note in guide.notes) Padding(padding: const EdgeInsets.only(bottom: 8), child: NoteBox(Text(note), kind: NK.warn))],
            const SizedBox(height: 20), Row(children: [const Expanded(child: Text('Follow the steps', style: T.h2)), Text('$completed / ${guide.steps.length}', style: T.small)]),
            const SizedBox(height: 10), ProgressBar(completed, guide.steps.length), const SizedBox(height: 14),
            if (guide.steps.isEmpty) const Text('No steps have been published yet.', style: T.small),
            for (final (index, step) in guide.steps.indexed) Padding(padding: const EdgeInsets.only(bottom: 12), child: CardBox(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [CircleAvatar(radius: 16, backgroundColor: done.contains(step.position) ? C.okSoft : C.blueSoft, child: Text('${index + 1}', style: T.h3)), const SizedBox(width: 10), Expanded(child: Text(step.title, style: T.h3))]),
              const SizedBox(height: 10), Text(step.action, style: T.body), const SizedBox(height: 10),
              CheckboxListTile(value: done.contains(step.position), contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading,
                title: const Text('Mark completed', style: T.small), onChanged: (_) => state.update(() {
                  final updated = List<int>.of(state.procDone[guide.id] ?? []);
                  updated.contains(step.position) ? updated.remove(step.position) : updated.add(step.position);
                  state.procDone[guide.id] = updated;
                })),
              for (final office in processDestinations(state.data, step)) LinkBtn('${office.name} · map', icon: Ic.map, to: office.route),
            ]))),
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
  Widget build(BuildContext context) => CardBox(pad: const EdgeInsets.all(14), onTap: () => open(context), child: Row(children: [
    Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: C.blueSoft, borderRadius: BorderRadius.circular(12)), child: Icon(resource.form ? Icons.picture_as_pdf_outlined : Icons.link, color: C.navy2)),
    const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(resource.title, style: T.h3), const SizedBox(height: 3), Text(resource.form ? 'Official WVSU PDF · tap to open' : 'Official WVSU reference · tap to open', style: T.small)])),
    const SizedBox(width: 8), const Icon(Ic.ext, color: C.navy2, size: 18),
  ]));
}

Rect? _officeViewport(WFData data, ProcessDestination office) {
  final shape = data.shapeBy(office.shape);
  if (shape == null) return null;
  return Rect.fromCenter(center: Offset(shape.cx, shape.cy), width: 180, height: 100);
}
