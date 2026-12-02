import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/faculty_repository.dart';
import 'core.dart';
import 'map_catalog.dart';
import 'ui.dart';

class _FacultyRequest<Result> extends StatefulWidget {
  const _FacultyRequest({this.requestKey, required this.load, required this.builder});
  final Object? requestKey;
  final Future<Result> Function() load;
  final Widget Function(AsyncSnapshot<Result>) builder;

  @override
  State<_FacultyRequest<Result>> createState() => _FacultyRequestState<Result>();
}

class _FacultyRequestState<Result> extends State<_FacultyRequest<Result>> {
  late Future<Result> pending = widget.load();

  @override
  void didUpdateWidget(covariant _FacultyRequest<Result> oldWidget) {
    super.didUpdateWidget(oldWidget);
    final changed = widget.requestKey != null
        ? widget.requestKey != oldWidget.requestKey
        : widget.load != oldWidget.load;
    if (changed) {
      pending = widget.load();
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Result>(future: pending, builder: (context, result) {
    if (result.connectionState != ConnectionState.done) return const Text('Loading faculty…', style: T.body);
    if (result.hasError) {
      return CardBox(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Couldn’t load faculty records.', style: T.body),
        const SizedBox(height: 8),
        Btn('Retry', kind: BK.outline, onTap: () => setState(() => pending = widget.load())),
      ]));
    }
    return widget.builder(result);
  });
}

class FacultyList extends StatefulWidget {
  const FacultyList({super.key, required this.query});
  final String query;

  @override
  State<FacultyList> createState() => _FacultyListState();
}

class _FacultyListState extends State<FacultyList> {
  int visible = 50;

  @override
  Widget build(BuildContext context) {
    final repository = context.wf.faculty;
    if (repository == null) return const Text('Faculty directory requires a Supabase connection.', style: T.body);
    final query = widget.query.isEmpty ? '' : '?q=${enc(widget.query)}';
    return _FacultyRequest<List<Faculty>>(
      requestKey: (repository, widget.query),
      load: () => repository.search(widget.query),
      builder: (result) {
        final records = result.data ?? const [];
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (repository.isDemo) const Text('Sample faculty records', style: T.small),
          if (records.isEmpty) const Text('No faculty records found.', style: T.body)
          else ListBox([for (final member in records.take(visible)) Row2(
            title: member.fullName,
            sub: [member.positionTitle ?? member.department, member.collegeUnit ?? member.collegeCode]
                .whereType<String>().join(' · '),
            to: '/directory/faculty/${enc(member.recordId)}$query',
          )]),
          if (records.length > visible) ...[
            const SizedBox(height: 8),
            Btn('Show more faculty', kind: BK.outline, onTap: () => setState(() => visible += 50)),
          ],
        ]);
      },
    );
  }
}

class FacultyProfileScreen extends StatelessWidget {
  const FacultyProfileScreen({super.key, required this.id, required this.query});
  final String id, query;

  @override
  Widget build(BuildContext context) {
    final state = context.wf;
    final repository = state.faculty;
    final back = '/directory?tab=faculty${query.isEmpty ? '' : '&q=${enc(query)}'}';
    return Screen(tab: state.showAppTabs ? Tab4.directory : null, child: Column(children: [
      TopBar(title: 'Faculty profile', backLabel: 'Faculty', back: back),
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 100), children: [
        if (repository == null) const Text('Faculty directory requires a Supabase connection.', style: T.body)
        else _FacultyRequest<Faculty?>(requestKey: (repository, id), load: () => repository.get(id), builder: (result) {
          final member = result.data;
          if (member == null) return const Text('Faculty profile unavailable.', style: T.body);
          return _FacultyDetails(member);
        }),
      ])),
    ]));
  }
}

class _FacultyDetails extends StatelessWidget {
  const _FacultyDetails(this.member);
  final Faculty member;

  @override
  Widget build(BuildContext context) {
    final state = context.wf;
    final building = member.officeParentId == null ? null
        : state.data.places.entries.where((entry) => entry.value['dbId'] == member.officeParentId).firstOrNull;
    final office = resolveRoom(building?.value as Map?, member.officePlaceId);
    final email = member.officialEmail;
    return CardBox(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (member.isDemo) const Text('Sample faculty record', style: T.small),
      Text(member.fullName, style: T.h1()),
      for (final line in [member.positionTitle, member.department, member.collegeUnit ?? member.collegeCode].whereType<String>())
        Text(line, style: T.body),
      if (email != null) ...[
        const SizedBox(height: 12),
        const Text('Official email', style: T.h3),
        SelectableText(email, style: T.body),
        Btn('Copy email', kind: BK.outline, onTap: () async {
          try {
            await Clipboard.setData(ClipboardData(text: email));
            if (context.mounted) state.showToast('Email copied.');
          } on PlatformException {
            if (context.mounted) state.showToast('Couldn’t copy the email address.');
          }
        }),
      ],
      if (member.officeHours case final hours?) ...[
        const SizedBox(height: 12),
        const Text('Service hours', style: T.h3),
        Text(hours, style: T.body),
      ],
      const SizedBox(height: 12),
      if (member.officeName case final name?) ...[
        const Text('Office', style: T.h3),
        Text([name, member.officeParentName, if (member.officeFloor != null) 'Floor ${member.officeFloor}']
            .whereType<String>().join(' · '), style: T.body),
      ] else const Text('Office location unconfirmed.', style: T.small),
      if (building != null && office != null) LinkBtn('Show office on map', icon: Ic.map,
        to: '/map/place/${building.key}?room=${enc(member.officePlaceId!)}')
      else if (building?.value['shape'] != null) LinkBtn('Show building on map', icon: Ic.map, to: '/map/place/${building!.key}'),
    ]));
  }
}
