import 'package:flutter/material.dart';

import '../data/schedule_documents.dart';
import '../screens/import_schedule_screen.dart';
import 'core.dart';
import 'live/timetable_account_dialog.dart';
import 'map_catalog.dart';

class LiveTimetableImport extends StatefulWidget {
  const LiveTimetableImport({super.key, this.replace = false});
  final bool replace;

  @override
  State<LiveTimetableImport> createState() => _LiveTimetableImportState();
}

class _LiveTimetableImportState extends State<LiveTimetableImport> {
  ScheduleDocumentStore? _documents;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _documents ??= ScheduleDocumentStore(
      temporary: context.wf.timetable != null,
    );
  }

  @override
  void dispose() {
    _documents?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.wf;
    return Scaffold(
      body: SafeArea(
        child: ImportScheduleScreen(
          documents: _documents!,
          savesToAccount: state.timetable != null,
          saveClasses: (classes, document) async {
            final account = state.timetable;
            if (account != null && account.userId == null) {
              if (!await signInForTimetable(context, account) ||
                  !context.mounted) {
                return null;
              }
            }
            if (widget.replace) {
              if (!context.mounted) return null;
              final confirmed = await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
                title: const Text('Replace your timetable?'),
                content: Text('Replace all current classes with these ${classes.length} reviewed meetings? Your current timetable stays until the new one saves successfully.'),
                actions: [TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Cancel')),
                  FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Replace timetable'))],
              ));
              if (confirmed != true) return null;
            }
            return state.importScheduleClasses(classes, document: document, replace: widget.replace);
          },
          knowsRoom: (code) =>
              resolveRoom(
                state.data.places[state.data.catalog.buildingFor(code)],
                code,
              ) !=
              null,
        ),
      ),
    );
  }
}
