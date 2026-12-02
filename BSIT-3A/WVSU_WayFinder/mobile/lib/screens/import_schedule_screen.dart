import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/app_scope.dart';
import '../core/search.dart';
import '../core/theme.dart';
import '../core/time.dart';
import '../data/schedule.dart';
import '../data/schedule_import.dart';
import '../data/schedule_documents.dart';
import '../data/browser_schedule.dart';
import '../widgets/schedule_document_preview.dart';
import '../widgets/common.dart';

class ImportScheduleScreen extends StatefulWidget {
  const ImportScheduleScreen({
    super.key,
    this.uploadId,
    this.documents,
    this.saveClasses,
    this.knowsRoom,
    this.roomPlaceIdFor,
    this.savesToAccount = false,
    this.replacesTimetable = false,
  });
  final ScheduleDocumentStore? documents;
  final Future<int?> Function(List<ClassSession>, ScheduleDocument?)?
  saveClasses;
  final bool Function(String)? knowsRoom;

  /// The places row ID for a room code, used as roomPlaceId when saving to a Live account.
  final String? Function(String room)? roomPlaceIdFor;
  final bool savesToAccount;
  final bool replacesTimetable;
  final String? uploadId;

  /// Supplies extracted rows without opening a native picker in widget tests.
  static Future<ScheduleImportResult?> Function()? debugImport;

  @override
  State<ImportScheduleScreen> createState() => _ImportScheduleScreenState();
}

class _ImportScheduleScreenState extends State<ImportScheduleScreen> {
  ScheduleImportResult? _result;
  ScheduleDocument? _document;
  final _recognized = TextEditingController();
  bool _opening = false;
  int? _savedCount;
  final _roomSuggestions = <String, String>{};
  int _reviewVersion = 0;
  bool get _usesLiveTimetable => widget.saveClasses != null;
  ScheduleDocumentStore get _documents =>
      widget.documents ?? AppScope.of(context).documents;
  String get _home => _usesLiveTimetable ? '/home' : '/';
  static const _sampleRows = [
    'IT 311 | Web Systems and Technologies | M | 10:00-11:30 | C8203 | Prof. Ramon Villaflor',
    'IT 311 | Web Systems and Technologies | WF | 10:00-11:30 | CB203 | Prof. Ramon Villaflor',
    'IT 312 | Information Assurance and Security | MW | 13:00-14:30 | ICT302 | Dr. Celine Abad',
    'IT 313 | Systems Integration and Architecture | TTh | 08:00-09:30 | CB105 | Prof. Luis Cruz',
    'IT 314 | Application Development | TTh | 13:00-14:30 | ICT301 | Prof. Ana Reyes',
  ];

  void _sample(bool cor) {
    setState(() {
      _document = null;
      _error = null;
      _filename = cor ? 'Sample COR' : 'Sample IUIS timetable';
    });
    final text = _sampleRows.join('\n');
    _showResult(
      parseScheduleText(cor ? text.replaceAll('C8203', 'CB203') : text),
    );
  }

  Future<void> _checkRooms(int version) async {
    final known = widget.knowsRoom;
    final places = known == null ? AppScope.of(context).places : null;
    Future<bool> hasRoom(String code) async =>
        known?.call(code) ??
        (await places!.search(
              code,
            )).where((p) => p.place.roomCode == code).length ==
            1;
    final corrections = <String, String>{};
    for (final room in _rows.map((r) => r.roomCodeRaw).toSet()) {
      final code = normalizeRoomCode(room);
      final String candidate;
      if (RegExp(r'^OH\d{1,3}$').hasMatch(code)) {
        candidate = code.replaceFirst('OH', 'QH');
      } else if (RegExp(r'^[A-Z]+8\d{2,3}$').hasMatch(code)) {
        candidate = code.replaceFirst('8', 'B');
      } else {
        continue;
      }
      try {
        if (!await hasRoom(code) && await hasRoom(candidate)) {
          corrections[room] = candidate;
        }
      } catch (_) {
        /* A student can always edit a room manually. */
      }
    }
    if (mounted && version == _reviewVersion && corrections.isNotEmpty) {
      setState(() => _roomSuggestions.addAll(corrections));
    }
  }

  void _correct(int i, String room) {
    final c = _rows[i];
    setState(
      () => _rows[i] = ClassSession(
        id: c.id,
        subject: c.subject,
        weekday: c.weekday,
        start: c.start,
        end: c.end,
        roomCodeRaw: room,
        professor: c.professor,
        remindMinutes: c.remindMinutes,
      ),
    );
  }

  void _chooseAgain() {
    setState(() {
      _reviewVersion++;
      _result = null;
      _document = null;
      _filename = null;
      _error = null;
      _rows.clear();
      _recognized.clear();
      _roomSuggestions.clear();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_opening && widget.uploadId != null) {
      _opening = true;
      // Defer past the build pass so setState inside _openSaved is not called during build.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openSaved(widget.uploadId!);
      });
    }
  }

  Future<void> _openSaved(String id) async {
    final documents = _documents;
    setState(() => _busy = true);
    try {
      await documents.load();
      final document = documents.byId(id);
      if (document == null) {
        throw const FormatException(
          'Saved document not found. Choose the file again.',
        );
      }
      if (!mounted) return;
      setState(() {
        _document = document;
        _filename = document.name;
      });
      final result = document.text.trim().isEmpty
          ? kIsWeb
                ? await ScheduleImportService().importBrowserFile(
                    document.storagePath,
                    await getBrowserFile(document.storagePath),
                  )
                : await ScheduleImportService().importFile(document.path)
          : parseScheduleText(document.text);
      if (mounted) _showResult(result);
      try {
        await documents.updateText(id, result.rawText);
      } catch (_) {
        if (mounted) {
          setState(
            () => _error =
                'Classes were read, but the recognized text could not be cached. You can still review and save the classes.',
          );
        }
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'The saved file could not be read. You can still enter its class details below or choose it again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showResult(ScheduleImportResult result) {
    setState(() {
      _roomSuggestions.clear();
      _result = result;
      _recognized.text = result.rawText;
      _rows
        ..clear()
        ..addAll(result.sessions);
    });
    _checkRooms(++_reviewVersion);
  }

  Future<void> _readText() async {
    setState(() => _error = null);
    final documents = _documents;
    final result = parseScheduleText(_recognized.text);
    _showResult(result);
    if (_document != null) {
      try {
        await documents.updateText(_document!.id, result.rawText);
      } catch (_) {
        if (mounted) {
          setState(
            () => _error = 'The corrected text could not be saved. Try again.',
          );
        }
      }
    }
  }

  @override
  void dispose() {
    _recognized.dispose();
    super.dispose();
  }

  final _rows = <ClassSession>[];
  bool _busy = false;
  bool _enableReminders = true;
  String? _error;
  String? _filename;

  /// Drops a document whose classes could not be read, so the screen returns to the upload step.
  void _clearUnreadDocument() {
    _document = null;
    _filename = null;
    _result = null;
    _rows.clear();
    _recognized.clear();
  }

  Future<void> _pick() async {
    final documents = _documents;
    setState(() {
      _busy = true;
      _error = null;
    });
    var showingNewDocument = false;
    try {
      ScheduleImportResult? result;
      String? name;
      if (ImportScheduleScreen.debugImport != null) {
        result = await ImportScheduleScreen.debugImport!();
        name = 'Test schedule';
      } else {
        final picked = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: ['pdf', 'png', 'jpg', 'jpeg', 'webp'],
          allowMultiple: false,
          withData: true,
        );
        if (picked == null) return;
        final file = picked.files.single;
        if (file.size > 20 * 1024 * 1024) {
          throw const FormatException('Choose a schedule smaller than 20 MB.');
        }
        final bytes = file.bytes;
        if (bytes == null && (kIsWeb || file.path == null)) {
          throw const FormatException(
            'The file picker could not open this file. Choose it again.',
          );
        }
        name = file.name;
        final document = bytes != null
            ? await documents.addBytes(bytes, name: file.name)
            : await documents.addFile(file.path!, name: file.name);
        if (!mounted) return;
        setState(() {
          _document = document;
          _filename = name;
          _result = null;
          _rows.clear();
          _recognized.clear();
        });
        showingNewDocument = true;
        result = kIsWeb
            ? await ScheduleImportService().importBrowserFile(
                document.storagePath,
                bytes!,
              )
            : await ScheduleImportService().importFile(document.path);
        try {
          await documents.updateText(document.id, result.rawText);
        } catch (_) {
          if (mounted) {
            setState(
              () => _error =
                  'Classes were read, but the recognized text could not be cached. You can still review and save the classes.',
            );
          }
        }
      }
      if (!mounted || result == null) return;
      setState(() => _filename = name);
      _showResult(result);
    } on FormatException catch (e) {
      if (mounted) setState(() {
        // A failed read must not leave an empty review (Step 1) behind.
        if (showingNewDocument) _clearUnreadDocument();
        _error = e.message;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          if (showingNewDocument) _clearUnreadDocument();
          _error =
              'This schedule couldn’t be read. Try a clear screenshot or an unlocked PDF, or add classes manually.';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool _valid(ClassSession c) {
    try {
      c.validate();
      return c.subject != unreadScheduleSubject;
    } on FormatException {
      return false;
    }
  }

  Future<void> _save() async {
    if (_rows.isEmpty) return;
    if (_rows.any((c) => !_valid(c))) {
      setState(
        () => _error =
            'Complete the subject, day and valid times for each selected class. Tap Edit to correct a row.',
      );
      return;
    }
    if (widget.replacesTimetable) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Replace your timetable?'),
          content: const Text('The reviewed classes will replace all classes currently in My Schedule.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Replace timetable')),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    final scope = _usesLiveTimetable ? null : AppScope.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // Only query the public campus directory for room codes; documents stay local.
      final resolved = <String, String?>{};
      final classes = <ClassSession>[];
      for (final c in _rows) {
        final room = c.roomCodeRaw.trim();
        if (!resolved.containsKey(room)) {
          String? placeId;
          if (scope != null && looksLikeRoomCode(room)) {
            try {
              final hits = (await scope.places.search(room))
                  .where((p) => p.place.roomCode == normalizeRoomCode(room))
                  .toList();
              if (hits.length == 1) placeId = hits.single.place.id;
            } catch (_) {
              /* An unmatched room remains available for manual lookup. */
            }
          }
          // Live saves have no AppScope; the caller resolves rooms from the campus catalog.
          if (scope == null && room.isNotEmpty) placeId = widget.roomPlaceIdFor?.call(room);
          resolved[room] = placeId;
        }
        classes.add(
          ClassSession(
            id: newScheduleId(),
            uploadId: _document?.id,
            subject: c.subject.trim(),
            weekday: c.weekday,
            start: c.start,
            end: c.end,
            roomCodeRaw: room,
            roomPlaceId: resolved[room],
            professor: c.professor?.trim().isEmpty == true
                ? null
                : c.professor?.trim(),
            remindMinutes: !_usesLiveTimetable && _enableReminders ? 15 : null,
          ),
        );
      }
      final saveClasses = widget.saveClasses;
      final count = saveClasses == null
          ? await scope!.schedule.importClasses(classes)
          : await saveClasses(classes, _document);
      if (count == null) return;
      if (scope != null &&
          _enableReminders &&
          scope.notifications.supported &&
          !scope.notifications.enabled) {
        await scope.notifications.enable();
      }
      if (!mounted) return;
      setState(() => _savedCount = count);
    } on ScheduleSaveFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Your schedule couldn’t be saved. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit([int? i]) async {
    final session = i == null
        ? ClassSession(
            id: newScheduleId(),
            subject: '',
            weekday: DateTime.now().weekday,
            start: '',
            end: '',
            roomCodeRaw: '',
          )
        : _rows[i];
    final edited = await showDialog<ClassSession>(
      context: context,
      builder: (_) => _ReviewClassDialog(session: session),
    );
    if (edited != null && mounted) {
      setState(() {
        if (i == null) {
          _rows.add(edited);
        } else {
          _rows[i] = edited;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final reviewing = _result != null || _document != null;
    final step = _savedCount != null
        ? 2
        : reviewing
        ? 1
        : 0;
    final next = _usesLiveTimetable
        ? null
        : nextClass(AppScope.of(context).schedule.classes, appClock());
    final days = _rows.map((c) => c.weekday).toSet().length;
    final flagged = _rows
        .where(
          (c) =>
              _roomSuggestions.containsKey(c.roomCodeRaw) ||
              c.roomCodeRaw.isEmpty ||
              c.subject == unreadScheduleSubject,
        )
        .length;
    const titleStyle = TextStyle(
      fontSize: 18,
      fontWeight: FontWeight.w800,
      color: navy,
      letterSpacing: -0.25,
    );
    const surfaceBg = Color(0xFFFFFBF4);
    const lineSoft = Color(0xFFE5DEC9);
    final headerTitle = widget.replacesTimetable
        ? 'Replace timetable'
        : _usesLiveTimetable
        ? 'Import timetable'
        : 'Add my Schedule';

    Widget backButton() => MouseRegion(
      cursor: SystemMouseCursors.click,
      child: Container(
        decoration: BoxDecoration(
          color: surfaceBg,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0xFFD0C6AD), width: 1.1),
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: _busy ? null : () => context.go(step == 2 ? _home : '/schedule'),
            borderRadius: BorderRadius.circular(22),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 38),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 7, 13, 7),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.chevron_left, size: 20, color: Color(0xFF1E3F8D)),
                    const SizedBox(width: 2),
                    Text(
                      step == 2 ? 'Home' : 'My Schedule',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        color: Color(0xFF1E3F8D),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    Widget emblemBadge() => Container(
      width: 34,
      height: 34,
      padding: const EdgeInsets.all(4.5),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: blueSoft, width: 1.2),
        boxShadow: const [
          BoxShadow(color: Color(0x16132D6B), blurRadius: 8, offset: Offset(0, 2)),
        ],
      ),
      child: Image.asset(
        'assets/wf/logo.png',
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => const Icon(Icons.explore_outlined, size: 18, color: navy),
      ),
    );

    void openFullPreview() {
      if (_document == null) return;
      showDialog<void>(
        context: context,
        builder: (dialog) => Dialog.fullscreen(
          child: Scaffold(
            backgroundColor: surfaceBg,
            appBar: AppBar(
              backgroundColor: Colors.white,
              foregroundColor: navy,
              title: Text(_filename ?? 'Original schedule', maxLines: 1, overflow: TextOverflow.ellipsis),
              leading: IconButton(
                icon: const Icon(Icons.close),
                tooltip: 'Close preview',
                onPressed: () => Navigator.pop(dialog),
              ),
            ),
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: InteractiveViewer(
                  minScale: 0.8,
                  maxScale: 4.0,
                  child: SizedBox(
                    height: MediaQuery.sizeOf(dialog).height * 0.78,
                    child: ScheduleDocumentPreview(document: _document!),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget fileInspector() => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_document != null) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: lineSoft),
              boxShadow: const [
                BoxShadow(color: Color(0x0A132D6B), blurRadius: 12, offset: Offset(0, 4)),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Material(
              type: MaterialType.transparency,
              child: Theme(
                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  initiallyExpanded: _rows.isEmpty,
                leading: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: blueSoft,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(Icons.document_scanner_outlined, color: navy, size: 20),
                ),
                title: const Text(
                  'Original schedule',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: navy),
                ),
                subtitle: Text(
                  _filename ?? 'Compare your uploaded file while checking classes',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5, color: muted),
                ),
                childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: surfaceBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: lineSoft),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: ScheduleDocumentPreview(document: _document!),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.open_in_full, size: 16),
                      label: const Text('Inspect larger'),
                      onPressed: openFullPreview,
                    ),
                  ),
                ],
              ),
            ),
            ),
          ),
        ],
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _rows.isEmpty ? gold : lineSoft, width: _rows.isEmpty ? 1.5 : 1),
            boxShadow: const [
              BoxShadow(color: Color(0x0A132D6B), blurRadius: 12, offset: Offset(0, 4)),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Material(
            type: MaterialType.transparency,
            child: Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                key: const Key('recognized-text-panel'),
              initiallyExpanded: _rows.isEmpty,
              leading: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: _rows.isEmpty ? goldSoft : const Color(0xFFF3EFE4),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  Icons.text_snippet_outlined,
                  color: _rows.isEmpty ? const Color(0xFF915C00) : navy,
                  size: 20,
                ),
              ),
              title: const Text(
                'Review recognized text',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: navy),
              ),
              subtitle: Text(
                _rows.isEmpty
                    ? 'Edit or paste class rows, then re-read'
                    : 'Missing a class? Fix OCR text and re-read',
                style: TextStyle(
                  fontSize: 12.5,
                  color: _rows.isEmpty ? const Color(0xFF915C00) : muted,
                  fontWeight: _rows.isEmpty ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
              childrenPadding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              children: [
                Text(
                  _recognized.text.trim().isEmpty
                      ? 'No readable text was found. You can type or paste the class details from your schedule here.'
                      : 'If classes are missing, correct the text below and read it again. Each class needs a subject, day and time.',
                  style: const TextStyle(fontSize: 13.5, color: Color(0xFF475569), height: 1.4),
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const Key('recognized-text'),
                  controller: _recognized,
                  minLines: 5,
                  maxLines: 12,
                  enabled: !_busy,
                  style: const TextStyle(fontSize: 13.5, height: 1.45),
                  decoration: InputDecoration(
                    labelText: 'Schedule text',
                    alignLabelWithHint: true,
                    filled: true,
                    fillColor: surfaceBg,
                    hintText:
                        'Subject | Day | Time | Room | Professor\nCC 207 | MWF | 08:00-09:00 | CB203 | Prof. Cruz',
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: lineSoft, width: 1.2),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: navy, width: 1.5),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: OutlinedButton.icon(
                    key: const Key('read-schedule-text'),
                    onPressed: _busy ? null : _readText,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Read these details'),
                  ),
                ),
              ],
            ),
            ),
          ),
        ),
      ],
    );

    return ColoredBox(
      color: surfaceBg,
      child: Column(
        children: [
          Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(bottom: BorderSide(color: lineSoft)),
              boxShadow: [
                BoxShadow(color: Color(0x0D132D6B), blurRadius: 12, offset: Offset(0, 3), spreadRadius: -4),
              ],
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    children: [
                      backButton(),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          headerTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: navy,
                            letterSpacing: -0.25,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      emblemBadge(),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: ListView(
                  key: ValueKey(step),
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 28),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: lineSoft),
                      ),
                      child: Row(
                        children: [
                          for (final (i, label) in ['Choose', 'Review', 'Done'].indexed)
                            Expanded(
                              child: Container(
                                margin: EdgeInsets.only(right: i < 2 ? 6 : 0),
                                padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
                                decoration: BoxDecoration(
                                  color: i == step ? navy : i < step ? const Color(0xFFEDF7F1) : Colors.transparent,
                                  borderRadius: BorderRadius.circular(11),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    CircleAvatar(
                                      radius: 10,
                                      backgroundColor: i == step
                                          ? gold
                                          : i < step
                                          ? const Color(0xFF17794B)
                                          : blueSoft,
                                      child: i < step
                                          ? const Icon(Icons.check, size: 13, color: Colors.white)
                                          : Text(
                                              '${i + 1}',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w800,
                                                color: navy,
                                              ),
                                            ),
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                          color: i == step
                                              ? Colors.white
                                              : i < step
                                              ? const Color(0xFF145C39)
                                              : muted,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (step == 0) ...[
                      const Text(
                        'TIMETABLE SCAN',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.1,
                          color: Color(0xFFB87900),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Choose your IUIS timetable or Certificate of Registration. Review every meeting before saving.',
                        style: const TextStyle(fontSize: 14.5, color: Color(0xFF475569), height: 1.45),
                      ),
                      if (widget.savesToAccount) ...[
                        const SizedBox(height: 8),
                        const Notice(
                          'Sign in to save the confirmed timetable to your private account.',
                          info: true,
                        ),
                      ],
                      const SizedBox(height: 14),
                      if (_busy) _ScanningCard(filename: _filename),
                      if (_usesLiveTimetable)
                        Container(
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Colors.white, Color(0xFFF3F7FD)],
                            ),
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(color: const Color(0xFFBBD0EE), width: 1.4),
                            boxShadow: const [
                              BoxShadow(color: Color(0x12132D6B), blurRadius: 20, offset: Offset(0, 8), spreadRadius: -6),
                            ],
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      width: 48,
                                      height: 48,
                                      decoration: BoxDecoration(
                                        color: navy,
                                        borderRadius: BorderRadius.circular(14),
                                        boxShadow: const [
                                          BoxShadow(color: Color(0x28132D6B), blurRadius: 10, offset: Offset(0, 4)),
                                        ],
                                      ),
                                      child: const Icon(Icons.upload_file_outlined, color: gold, size: 24),
                                    ),
                                    const SizedBox(width: 14),
                                    const Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text('Upload a photo, screenshot or PDF', style: titleStyle),
                                          SizedBox(height: 3),
                                          Text('PDF, PNG, JPG or WebP · Up to 20 MB', style: TextStyle(fontSize: 13, color: muted)),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 16),
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: lineSoft),
                                  ),
                                  child: const Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'BEST SCAN RESULTS',
                                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 0.9, color: muted),
                                      ),
                                      SizedBox(height: 6),
                                      Row(children: [
                                        Icon(Icons.check_circle_outline, size: 16, color: Color(0xFF17794B)),
                                        SizedBox(width: 8),
                                        Expanded(child: Text('Keep the full subject code, day, time and room columns visible', style: TextStyle(fontSize: 13, color: Color(0xFF334155)))),
                                      ]),
                                      SizedBox(height: 4),
                                      Row(children: [
                                        Icon(Icons.check_circle_outline, size: 16, color: Color(0xFF17794B)),
                                        SizedBox(width: 8),
                                        Expanded(child: Text('Unlocked PDFs or sharp portal screenshots extract cleanly', style: TextStyle(fontSize: 13, color: Color(0xFF334155)))),
                                      ]),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 16),
                                FilledButton.icon(
                                  key: const Key('choose-schedule'),
                                  onPressed: _busy ? null : _pick,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: navy,
                                    minimumSize: const Size.fromHeight(50),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                  ),
                                  icon: const Icon(Icons.folder_open_outlined),
                                  label: Text(_busy ? 'Reading timetable…' : 'Choose file', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5)),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: lineSoft),
                            boxShadow: const [BoxShadow(color: Color(0x0A132D6B), blurRadius: 12, offset: Offset(0, 4))],
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Material(
                            type: MaterialType.transparency,
                            child: ListTile(
                              key: const Key('choose-schedule'),
                              onTap: _busy ? null : _pick,
                              leading: Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(color: blueSoft, borderRadius: BorderRadius.circular(11)),
                                child: const Icon(Icons.file_upload_outlined, color: navy),
                              ),
                              title: const Text('Upload a photo, screenshot or PDF', style: TextStyle(fontWeight: FontWeight.w700, color: navy)),
                              subtitle: const Text('PDF, PNG, JPG or WebP · Up to 20 MB'),
                              trailing: const Icon(Icons.chevron_right, color: navy),
                            ),
                          ),
                        ),
                      if (!_usesLiveTimetable) ...[
                        const SizedBox(height: 18),
                        const Text('Or use a sample file', style: titleStyle),
                        const SizedBox(height: 8),
                        for (final cor in [false, true])
                          Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: lineSoft),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Material(
                              type: MaterialType.transparency,
                              child: ListTile(
                                onTap: _busy ? null : () => _sample(cor),
                                leading: const Icon(Icons.description_outlined, color: navy),
                                title: Text(
                                  cor ? 'Certificate of Registration (COR)' : 'IUIS timetable screenshot',
                                  style: const TextStyle(fontWeight: FontWeight.w700, color: navy),
                                ),
                                subtitle: Text(cor ? 'Sample PDF timetable' : 'Sample image timetable'),
                                trailing: const Text('Use file', style: TextStyle(color: navy, fontWeight: FontWeight.w700)),
                              ),
                            ),
                          ),
                      ],
                    ],
                    if (_error != null && step != 1) Notice(_error!),
                    if (step == 1 && _busy && _result == null) ...[
                      _ScanningCard(filename: _filename, document: _document),
                    ] else if (step == 1) ...[
                      if (_busy)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 10),
                          child: ClipRRect(
                            borderRadius: BorderRadius.all(Radius.circular(4)),
                            child: LinearProgressIndicator(
                              minHeight: 5,
                              color: navy,
                              backgroundColor: blueSoft,
                            ),
                          ),
                        ),
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Colors.white, Color(0xFFF3F7FD)],
                          ),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: lineSoft),
                          boxShadow: const [
                            BoxShadow(color: Color(0x12132D6B), blurRadius: 16, offset: Offset(0, 6), spreadRadius: -4),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (_filename != null || _document != null) ...[
                              Row(
                                children: [
                                  if (_filename != null)
                                    Flexible(
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                        decoration: BoxDecoration(
                                          color: blueSoft,
                                          borderRadius: BorderRadius.circular(99),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(Icons.insert_drive_file_outlined, size: 14, color: navy),
                                            const SizedBox(width: 6),
                                            Flexible(
                                              child: Text(
                                                'From $_filename',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: navy),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  if (_document != null) ...[
                                    const SizedBox(width: 8),
                                    if (_filename == null) const Spacer(),
                                    ActionChip(
                                      avatar: const Icon(Icons.document_scanner_outlined, size: 15, color: navy),
                                      label: const Text('Inspect file', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: navy)),
                                      backgroundColor: Colors.white,
                                      side: const BorderSide(color: lineSoft),
                                      onPressed: openFullPreview,
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 10),
                            ],
                            Text(
                              'We found ${_rows.length} ${_rows.length == 1 ? 'class' : 'classes'} on $days ${days == 1 ? 'day' : 'days'}',
                              style: const TextStyle(
                                fontSize: 21,
                                fontWeight: FontWeight.w800,
                                color: navy,
                                letterSpacing: -0.3,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                _StatChip(icon: Icons.event_note_outlined, label: '${_rows.length} meetings'),
                                _StatChip(icon: Icons.calendar_today_outlined, label: '$days ${days == 1 ? 'day' : 'days'}'),
                                _StatChip(
                                  icon: flagged > 0 ? Icons.warning_amber_rounded : Icons.verified_outlined,
                                  label: flagged > 0
                                      ? '$flagged ${flagged == 1 ? 'class needs' : 'classes need'} a room check.'
                                      : 'All rooms matched',
                                  bg: flagged > 0 ? goldSoft : const Color(0xFFDFF5E6),
                                  fg: flagged > 0 ? const Color(0xFF7A4E00) : const Color(0xFF11663A),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      for (final w in _result?.warnings ?? <String>[])
                        Notice(w, info: true),
                      if (_rows.isEmpty && !_busy) ...[
                        const SizedBox(height: 14),
                        fileInspector(),
                        const SizedBox(height: 14),
                        const Notice(
                          'No complete meetings matched automatically. Review the uploaded file or edit the text above, or add a class manually.',
                        ),
                      ],
                      for (int d = 1; d <= 7; d++)
                        if (_rows.any((r) => r.weekday == d)) ...[
                          Padding(
                            padding: const EdgeInsets.only(top: 18, bottom: 8),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: navy,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    weekdays[d - 1].toUpperCase(),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: gold,
                                      fontSize: 11,
                                      letterSpacing: 0.9,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${_rows.where((r) => r.weekday == d).length} ${_rows.where((r) => r.weekday == d).length == 1 ? 'meeting' : 'meetings'}',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: muted),
                                ),
                                const SizedBox(width: 10),
                                const Expanded(child: Divider(color: lineSoft, height: 1)),
                              ],
                            ),
                          ),
                          for (final i
                              in ([
                                for (var i = 0; i < _rows.length; i++)
                                  if (_rows[i].weekday == d) i,
                              ]..sort(
                                (a, b) => _rows[a].start.compareTo(_rows[b].start),
                              ))) ...[
                            Builder(builder: (_) {
                              final row = _rows[i];
                              final suggestion = _roomSuggestions[row.roomCodeRaw];
                              final missingRoom = row.roomCodeRaw.trim().isEmpty;
                              final isFlagged = suggestion != null || missingRoom || row.subject == unreadScheduleSubject;
                              return Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                decoration: BoxDecoration(
                                  color: suggestion != null ? goldSoft : Colors.white,
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: isFlagged ? gold : lineSoft,
                                    width: isFlagged ? 1.4 : 1,
                                  ),
                                  boxShadow: const [
                                    BoxShadow(color: Color(0x0D132D6B), blurRadius: 12, offset: Offset(0, 4), spreadRadius: -2),
                                  ],
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: IntrinsicHeight(
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      Container(
                                        width: 4.5,
                                        color: isFlagged ? gold : wayBlue,
                                      ),
                                      Expanded(
                                        child: Padding(
                                          padding: const EdgeInsets.fromLTRB(14, 13, 12, 10),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              SizedBox(
                                                width: double.infinity,
                                                child: Wrap(
                                                  spacing: 8,
                                                  runSpacing: 6,
                                                  alignment: WrapAlignment.spaceBetween,
                                                  crossAxisAlignment: WrapCrossAlignment.center,
                                                  children: [
                                                    Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                                      decoration: BoxDecoration(
                                                        color: blueSoft,
                                                        borderRadius: BorderRadius.circular(8),
                                                      ),
                                                      child: Row(
                                                        mainAxisSize: MainAxisSize.min,
                                                        children: [
                                                          const Icon(Icons.schedule_outlined, size: 13.5, color: navy),
                                                          const SizedBox(width: 5),
                                                          Text(
                                                            '${formatClock(row.start)}–${formatClock(row.end)}',
                                                            style: const TextStyle(
                                                              fontWeight: FontWeight.w800,
                                                              fontSize: 12.5,
                                                              color: navy,
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                    Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                                      decoration: BoxDecoration(
                                                        color: missingRoom ? const Color(0xFFF3EFE4) : const Color(0xFFEAF3FF),
                                                        borderRadius: BorderRadius.circular(8),
                                                      ),
                                                      child: Row(
                                                        mainAxisSize: MainAxisSize.min,
                                                        children: [
                                                          Icon(
                                                            missingRoom ? Icons.help_outline : Icons.meeting_room_outlined,
                                                            size: 13.5,
                                                            color: missingRoom ? muted : navy,
                                                          ),
                                                          const SizedBox(width: 5),
                                                          Flexible(
                                                            child: Text(
                                                              missingRoom ? 'Room not specified' : row.roomCodeRaw,
                                                              maxLines: 1,
                                                              overflow: TextOverflow.ellipsis,
                                                              style: TextStyle(
                                                                fontWeight: FontWeight.w800,
                                                                fontSize: 12.5,
                                                                color: missingRoom ? muted : navy,
                                                              ),
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              const SizedBox(height: 10),
                                              Text(row.subject, style: titleStyle),
                                              if (row.professor != null) ...[
                                                const SizedBox(height: 4),
                                                Row(
                                                  children: [
                                                    const Icon(Icons.person_outline, size: 15, color: muted),
                                                    const SizedBox(width: 5),
                                                    Expanded(
                                                      child: Text(
                                                        row.professor!,
                                                        maxLines: 1,
                                                        overflow: TextOverflow.ellipsis,
                                                        style: const TextStyle(fontSize: 13.5, color: Color(0xFF475569)),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ],
                                              if (suggestion != null) ...[
                                                const SizedBox(height: 8),
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                                  decoration: BoxDecoration(
                                                    color: Colors.white,
                                                    borderRadius: BorderRadius.circular(10),
                                                    border: Border.all(color: gold),
                                                  ),
                                                  child: Row(
                                                    children: [
                                                      const Icon(Icons.auto_fix_high, size: 15, color: Color(0xFF915C00)),
                                                      const SizedBox(width: 6),
                                                      const Expanded(
                                                        child: Text(
                                                          'Possible room typo detected',
                                                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF5C3A00)),
                                                        ),
                                                      ),
                                                      TextButton(
                                                        onPressed: _busy ? null : () => _correct(i, suggestion),
                                                        style: TextButton.styleFrom(
                                                          backgroundColor: gold,
                                                          foregroundColor: navy,
                                                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                                                          minimumSize: const Size(0, 30),
                                                        ),
                                                        child: Text('Use $suggestion', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                              const SizedBox(height: 6),
                                              const Divider(color: lineSoft, height: 1),
                                              Row(
                                                mainAxisAlignment: MainAxisAlignment.end,
                                                children: [
                                                  TextButton.icon(
                                                    onPressed: _busy ? null : () => _edit(i),
                                                    icon: const Icon(Icons.edit_outlined, size: 17),
                                                    label: const Text('Edit', style: TextStyle(fontWeight: FontWeight.w700)),
                                                  ),
                                                  IconButton(
                                                    tooltip: 'Remove class from import',
                                                    onPressed: _busy
                                                        ? null
                                                        : () => setState(() {
                                                            _rows.removeAt(i);
                                                          }),
                                                    icon: const Icon(Icons.delete_outline, color: Color(0xFFB42318), size: 20),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }),
                          ],
                        ],
                      if (_rows.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        fileInspector(),
                      ],
                      if (!_usesLiveTimetable)
                        Container(
                          margin: const EdgeInsets.only(top: 6),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: lineSoft),
                          ),
                          child: Material(
                            color: Colors.transparent,
                            child: SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('Enable class reminders', style: TextStyle(fontWeight: FontWeight.w700, color: navy)),
                              subtitle: const Text(
                                'Allow notifications when prompted to get a reminder 15 minutes before each class.',
                              ),
                              value: _enableReminders,
                              onChanged: _busy
                                  ? null
                                  : (value) => setState(() => _enableReminders = value),
                            ),
                          ),
                        ),
                    ],
                    if (step < 2)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Center(
                          child: TextButton.icon(
                            onPressed: _busy
                                ? null
                                : step == 1
                                ? () => _edit()
                                : () => context.go(_usesLiveTimetable ? '/manual' : '/schedule/new'),
                            icon: const Icon(Icons.add_circle_outline, size: 18),
                            label: Text(
                              step == 1 ? 'Add a missing meeting' : 'Add a class manually',
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                      ),
                    if (step == 2)
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: lineSoft),
                          boxShadow: const [
                            BoxShadow(color: Color(0x14132D6B), blurRadius: 20, offset: Offset(0, 8), spreadRadius: -6),
                          ],
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(22),
                          child: Column(
                            children: [
                              const CircleAvatar(
                                radius: 26,
                                backgroundColor: Color(0xffdff3e8),
                                child: Icon(Icons.check_rounded, color: Color(0xFF17794B), size: 30),
                              ),
                              const SizedBox(height: 12),
                              const Text('Your schedule is saved', style: titleStyle),
                              const SizedBox(height: 4),
                              Text(
                                _savedCount == 0
                                    ? 'These classes are already in your schedule.'
                                    : widget.savesToAccount
                                    ? '$_savedCount meetings added to your account.'
                                    : '$_savedCount class meetings added.',
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 14.5, color: Color(0xFF475569)),
                              ),
                              if (!_usesLiveTimetable && _enableReminders) ...[
                                const SizedBox(height: 6),
                                Text(
                                  AppScope.of(context).notifications.statusText,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 13, color: muted),
                                ),
                              ],
                              if (next != null) ...[
                                const SizedBox(height: 14),
                                Card(
                                  color: blueSoft,
                                  child: ListTile(
                                    title: Text(next.session.subject),
                                    subtitle: Text(
                                      '${weekdays[next.session.weekday - 1]} · ${formatClock(next.session.start)} · ${next.session.roomCodeRaw.isEmpty ? 'Room not specified' : next.session.roomCodeRaw}',
                                    ),
                                    leading: const Icon(Icons.event),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 16),
                              Wrap(
                                spacing: 10,
                                runSpacing: 8,
                                alignment: WrapAlignment.center,
                                children: [
                                  FilledButton(
                                    onPressed: () => context.go(_home),
                                    style: FilledButton.styleFrom(backgroundColor: navy),
                                    child: const Text('Go to Home'),
                                  ),
                                  OutlinedButton(
                                    onPressed: () => context.go('/schedule?view=week'),
                                    child: const Text('View my week'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (step == 1)
            Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: lineSoft)),
                boxShadow: [
                  BoxShadow(color: Color(0x14132D6B), blurRadius: 16, offset: Offset(0, -4)),
                ],
              ),
              child: SafeArea(
                top: false,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Save errors appear here, where the student is looking, not only at the top of the list.
                          if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Notice(_error!)),
                          Row(
                        children: [
                          OutlinedButton(
                            onPressed: _busy ? null : _chooseAgain,
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 48),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            child: const Text('Cancel'),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton(
                              key: const Key('save-import'),
                              onPressed: _busy || _rows.isEmpty ? null : _save,
                              style: FilledButton.styleFrom(
                                backgroundColor: navy,
                                minimumSize: const Size.fromHeight(48),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                              child: Text(
                                widget.savesToAccount
                                    ? 'Save ${_rows.length} ${_rows.length == 1 ? 'meeting' : 'meetings'} to account'
                                    : 'Confirm ${_rows.length} ${_rows.length == 1 ? 'class' : 'classes'}',
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                              ),
                            ),
                          ),
                        ],
                      ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ScanningCard extends StatelessWidget {
  const _ScanningCard({this.filename, this.document});

  final String? filename;
  final ScheduleDocument? document;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFEEF4FD), Colors.white],
      ),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: wayBlue.withValues(alpha: 0.45), width: 1.5),
      boxShadow: const [
        BoxShadow(color: Color(0x14132D6B), blurRadius: 16, offset: Offset(0, 6)),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: navy,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.document_scanner_outlined, color: gold, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Reading your schedule…',
                    style: TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800, color: navy),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    filename == null
                        ? 'Reading subjects, days, times, rooms and instructors'
                        : 'Scanning $filename for classes and rooms',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, color: muted),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (document != null) ...[
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFFFFFBF4),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE5DEC9)),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              children: [
                ScheduleDocumentPreview(document: document!),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    height: 36,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [Color(0xB3132D6B), Colors.transparent],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        const ClipRRect(
          borderRadius: BorderRadius.all(Radius.circular(4)),
          child: LinearProgressIndicator(
            minHeight: 6,
            color: navy,
            backgroundColor: blueSoft,
          ),
        ),
      ],
    ),
  );
}

class _StatChip extends StatelessWidget {
  const _StatChip({
    required this.icon,
    required this.label,
    this.bg = const Color(0xFFF3EFE4),
    this.fg = navy,
  });

  final IconData icon;
  final String label;
  final Color bg, fg;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: fg),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: fg),
          ),
        ),
      ],
    ),
  );
}

class _ReviewClassDialog extends StatefulWidget {
  const _ReviewClassDialog({required this.session});
  final ClassSession session;
  @override
  State<_ReviewClassDialog> createState() => _ReviewClassDialogState();
}

class _ReviewClassDialogState extends State<_ReviewClassDialog> {
  final _form = GlobalKey<FormState>();
  late final _subject = TextEditingController(
    text: widget.session.subject == unreadScheduleSubject
        ? ''
        : widget.session.subject,
  );
  late final _room = TextEditingController(text: widget.session.roomCodeRaw);
  late final _prof = TextEditingController(text: widget.session.professor);
  late final _start = TextEditingController(text: widget.session.start);
  late final _end = TextEditingController(text: widget.session.end);
  late int _day = widget.session.weekday;
  String? _timeOrderError;

  @override
  void dispose() {
    for (final c in [_subject, _room, _prof, _start, _end]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _time(String? s) =>
      RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(s ?? '')
      ? null
      : 'Use HH:mm (24h)';
  Widget _field(
    String label,
    TextEditingController c, {
    bool required = false,
    bool time = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: c,
      decoration: InputDecoration(labelText: label),
      validator: (v) => time
          ? _time(v)
          : required && (v ?? '').trim().isEmpty
          ? 'Required'
          : null,
    ),
  );

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Review class'),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _field('Subject', _subject, required: true),
              DropdownButtonFormField<int>(
                initialValue: _day,
                decoration: const InputDecoration(labelText: 'Day'),
                items: [
                  for (var d = 1; d <= 7; d++)
                    DropdownMenuItem(value: d, child: Text(weekdays[d - 1])),
                ],
                onChanged: (d) => _day = d ?? _day,
              ),
              _field('Starts (24h)', _start, time: true),
              _field('Ends (24h)', _end, time: true),
              _field('Room (optional)', _room),
              _field('Professor', _prof),
              if (_timeOrderError != null) Notice(_timeOrderError!),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          if (!_form.currentState!.validate()) return;
          if (toMinutes(_end.text) <= toMinutes(_start.text)) {
            // Shown inside the dialog: a SnackBar would render behind this modal.
            setState(() => _timeOrderError = 'End time must be after start time.');
            return;
          }
          setState(() => _timeOrderError = null);
          Navigator.pop(
            context,
            ClassSession(
              id: widget.session.id,
              subject: _subject.text.trim(),
              weekday: _day,
              start: _start.text,
              end: _end.text,
              roomCodeRaw: _room.text.trim(),
              professor: _prof.text.trim().isEmpty ? null : _prof.text.trim(),
              remindMinutes: 15,
            ),
          );
        },
        child: const Text('Apply'),
      ),
    ],
  );
}
