import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:flutter/foundation.dart' show kIsWeb, Uint8List;
import 'package:pdfrx/pdfrx.dart';

import 'schedule.dart';
import 'schedule_layout.dart';
import 'browser_schedule.dart';

/// Extracted document data only; saving the reviewed classes is a separate step.
class ScheduleImportResult {
  const ScheduleImportResult({
    required this.sessions,
    required this.warnings,
    required this.rawText,
  });

  final List<ClassSession> sessions;
  final List<String> warnings;
  final String rawText;
}

typedef ScheduleTextReader = Future<String> Function(String path);

class ScheduleTextPiece {
  const ScheduleTextPiece(this.text, this.bounds);
  final String text;
  final ui.Rect bounds;
}

/// Restores table reading order from positioned PDF characters or OCR lines.
/// Both sources can otherwise return a whole column before the next column.
String assembleScheduleRows(List<ScheduleTextPiece> pieces) {
  return _groupScheduleRows(pieces)
      .map((row) {
        final line = StringBuffer();
        for (var index = 0; index < row.length; index++) {
          if (index > 0) {
            final previous = row[index - 1];
            final gap = row[index].bounds.left - previous.bounds.right;
            final height = math.min(
              row[index].bounds.height,
              previous.bounds.height,
            );
            if (gap > math.max(6, height * 1.5)) {
              line.write(' | ');
            } else if (gap > height * .2) {
              line.write(' ');
            }
          }
          line.write(row[index].text);
        }
        return line.toString();
      })
      .join('\n');
}

List<List<ScheduleTextPiece>> _groupScheduleRows(
  List<ScheduleTextPiece> pieces,
) {
  final sorted =
      pieces
          .where((p) => p.text.trim().isNotEmpty && !p.bounds.isEmpty)
          .toList()
        ..sort((a, b) => a.bounds.top.compareTo(b.bounds.top));
  final rows = <List<ScheduleTextPiece>>[];
  for (final piece in sorted) {
    List<ScheduleTextPiece>? row;
    for (final candidate in rows.reversed) {
      final first = candidate.first.bounds;
      final tolerance = math.max(
        2.0,
        math.min(first.height, piece.bounds.height) * .5,
      );
      if ((first.center.dy - piece.bounds.center.dy).abs() <= tolerance) {
        row = candidate;
        break;
      }
      if (piece.bounds.top - first.bottom > 20) break;
    }
    if (row == null) {
      rows.add([piece]);
    } else {
      row.add(piece);
    }
  }
  for (final row in rows) {
    row.sort((a, b) => a.bounds.left.compareTo(b.bounds.left));
  }
  return rows;
}

final _iuisCourseCode = RegExp(
  r'^(?:\d{1,2}\s*)?([A-Z][A-Z0]{1,8})\s*[- ]?\s*(\d{1,4}[A-Z]?)$',
);
final _iuisGridDays = RegExp(
  r'^(?:Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday)$',
  caseSensitive: false,
);

/// Reconstructs the registrar's subject table from OCR/PDF word positions.
/// The summary supplies explicit times, including separate lecture/lab times.
String? readIuisScheduleTable(List<ScheduleTextPiece> words) {
  final rows = _groupScheduleRows(words);
  final facultyTable = _readIuisFacultyTable(rows);
  if (facultyTable != null) return facultyTable;
  for (final header in rows) {
    ScheduleTextPiece? column(String name) =>
        header.where((p) => p.text.toLowerCase() == name).firstOrNull;
    final description = column('description');
    final units = column('lec') ?? column('lab') ?? column('units');
    final schedule = column('schedule');
    if (description == null || units == null) continue;
    final padding = description.bounds.height * .8;
    final descriptionX = description.bounds.left - padding;
    final unitsX = units.bounds.left - padding;
    if (descriptionX >= unitsX) continue;

    final body = rows
        .where((row) {
          final y = row.first.bounds.center.dy;
          return y > description.bounds.center.dy + padding;
        })
        .takeWhile((row) {
          return row.where((p) => _iuisGridDays.hasMatch(p.text)).length < 3 &&
              !row.any((p) => p.text.toLowerCase() == 'description');
        })
        .toList();
    double? scheduleLeft = schedule?.bounds.left;
    if (scheduleLeft == null &&
        words.any(
          (p) =>
              p.text.toLowerCase() == 'subject' &&
              p.bounds.left < descriptionX &&
              (p.bounds.center.dy - description.bounds.center.dy).abs() <
                  padding * 2,
        )) {
      // An annotation can cover the Schedule heading. Locate the column
      // using the first positioned weekday and time to the right of Units.
      for (final row in body) {
        final right = row
            .where((p) => p.bounds.left > units.bounds.right)
            .toList();
        for (var i = 0; i < right.length; i++) {
          final tail = right.skip(i).map((p) => p.text).join(' ');
          if (_iuisMeeting.matchAsPrefix(_normalizeIuisSchedule(tail)) !=
              null) {
            scheduleLeft = right[i].bounds.left;
            break;
          }
        }
        if (scheduleLeft != null) break;
      }
    }
    if (scheduleLeft == null || scheduleLeft <= units.bounds.right) continue;
    final scheduleX = scheduleLeft - padding;
    final anchors = <({String code, double y})>[];
    for (final row in body) {
      final left = row
          .where((p) => p.bounds.left < descriptionX)
          .map((p) => p.text)
          .join(' ')
          .toUpperCase();
      final code = _iuisCourseCode.firstMatch(left);
      if (code == null) continue;
      anchors.add((
        code: '${code[1]!.replaceAll('0', 'O')} ${code[2]}',
        y: row.first.bounds.center.dy,
      ));
    }
    if (anchors.isEmpty) continue;

    final output = StringBuffer()..writeln(_iuisHeader);
    for (var i = 0; i < anchors.length; i++) {
      final anchor = anchors[i];
      final top = i == 0
          ? double.negativeInfinity
          : (anchors[i - 1].y + anchor.y) / 2;
      final bottom = i == anchors.length - 1
          ? anchor.y + padding * 2.5
          : (anchor.y + anchors[i + 1].y) / 2;
      String field(double left, double right) => body
          .where(
            (row) =>
                row.first.bounds.center.dy >= top &&
                row.first.bounds.center.dy < bottom,
          )
          .expand(
            (row) => row.where(
              (p) => p.bounds.left >= left && p.bounds.left < right,
            ),
          )
          .map((p) => p.text)
          .join(' ')
          .replaceAll(RegExp(r'[|\s]+'), ' ')
          .trim();
      output.writeln(
        '${i + 1} | ${anchor.code} | ${field(descriptionX, unitsX)} | ${field(scheduleX, double.infinity)}',
      );
    }
    final text = output.toString().trimRight();
    if (_parseIuisTable(normalizeScheduleText(text))!.sessions.isNotEmpty) {
      return text;
    }
  }
  return null;
}

String? _readIuisFacultyTable(List<List<ScheduleTextPiece>> rows) {
  for (var i = 0; i < rows.length; i++) {
    final header = {
      for (final word in rows[i]) word.text.toLowerCase(): word.bounds,
    };
    final subject = header['subject'], units = header['lec'];
    final schedule = header['schedule'],
        room = header['room'],
        faculty = header['faculty'];
    if (subject == null ||
        units == null ||
        schedule == null ||
        room == null ||
        faculty == null) {
      continue;
    }
    if (!(subject.left < units.left &&
        units.left < schedule.left &&
        schedule.left < room.left &&
        room.left < faculty.left)) {
      continue;
    }
    final text = StringBuffer('Subject | Day | Time | Room | Faculty\n');
    var course = '', professor = '';
    for (final row in rows.skip(i + 1)) {
      String cell(double x0, double x1) => row
          .where((p) => p.bounds.left >= x0 && p.bounds.left < x1)
          .map((p) => p.text.replaceAll('|', ' '))
          .join(' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      final printedSubject = cell(0, units.left - units.height);
      if (printedSubject.isNotEmpty) {
        course = printedSubject;
        professor = cell(faculty.left - faculty.height / 2, double.infinity);
      }
      if (course.isEmpty) continue;
      final timing = _normalizeIuisSchedule(
        cell(schedule.left - schedule.height * 2, room.left - room.height * 2),
      );
      final meeting = _iuisMeeting.matchAsPrefix(timing);
      final time = meeting == null
          ? null
          : _timeRange.matchAsPrefix(timing, meeting.end);
      if (time != null) {
        final classroom = cell(
          room.left - room.height * 2,
          faculty.left - faculty.height / 2,
        );
        text.writeln(
          '$course | ${meeting![1]} | ${time[0]} | $classroom | $professor',
        );
      } else if (timing.isNotEmpty) {
        text.writeln('$course |  | $timing |  | $professor');
      }
    }
    if (parseScheduleText(text.toString()).sessions.isNotEmpty) {
      return text.toString();
    }
  }
  return null;
}

/// Reads the selected file locally. No document contents leave the device.
class ScheduleImportService {
  const ScheduleImportService({this.imageTextReader, this.pdfTextReader});

  final ScheduleTextReader? imageTextReader;
  final ScheduleTextReader? pdfTextReader;

  static const maxFileBytes = 20 * 1024 * 1024;
  static const maxPdfPages = 20;

  Future<ScheduleImportResult> importBrowserFile(
    String name,
    Uint8List bytes,
  ) async {
    if (bytes.isEmpty || bytes.length > maxFileBytes) {
      throw const FormatException('Choose a nonempty schedule up to 20 MB.');
    }
    if (name.toLowerCase().endsWith('.pdf')) {
      await pdfrxFlutterInitialize();
      final document = await PdfDocument.openData(bytes, sourceName: name);
      return parseScheduleText(await _readPages(document));
    }
    return parseScheduleText(await _recognizeBytes(bytes));
  }

  Future<String> _recognizeBytes(Uint8List bytes) async {
    final output = jsonDecode(await recognizeBrowserImage(bytes)) as Map;
    final lines = _browserPieces(output['lines']),
        words = _browserPieces(output['words']);
    final table = readIuisScheduleTable([
      for (final word in words) ScheduleTextPiece(word.text, word.bounds),
    ]);
    if (table != null) return table;
    final imageGrid = await readIuisImageGrid(
      bytes,
      [for (final word in words) ScheduleTextPiece(word.text, word.bounds)],
      width: output['width'] as int?,
      height: output['height'] as int?,
      readCrops: (png, columns, width, height, count) async => [
        for (final p in _browserPieces(
          (jsonDecode(
                await recognizeBrowserCells(png, columns, width, height, count),
              )
              as Map)['words'],
        ))
          ScheduleTextPiece(p.text, p.bounds),
      ],
    );
    if (imageGrid != null) return imageGrid;
    final grid = readWeeklyGrid(lines, words: words);
    if (grid != null && parseScheduleText(grid).sessions.isNotEmpty) {
      return grid;
    }
    final arranged = assembleScheduleRows([
      for (final word in words) ScheduleTextPiece(word.text, word.bounds),
    ]);
    final raw = output['text'] as String;
    return arranged.trim().isNotEmpty &&
            parseScheduleText(arranged).sessions.length >=
                parseScheduleText(raw).sessions.length
        ? arranged
        : raw;
  }

  List<SchedulePiece> _browserPieces(List<dynamic> pieces) => [
    for (final p in pieces)
      (
        text: p[0] as String,
        bounds: ui.Rect.fromLTRB(
          p[1].toDouble(),
          p[2].toDouble(),
          p[3].toDouble(),
          p[4].toDouble(),
        ),
      ),
  ];

  Future<ScheduleImportResult> importFile(String path) async {
    final file = File(path);
    final size = await file.length();
    if (size == 0) throw const FormatException('This file is empty.');
    if (size > maxFileBytes) {
      throw const FormatException('Choose a schedule smaller than 20 MB.');
    }
    final extension = path.split('.').last.toLowerCase();
    final String text;
    if (extension == 'pdf') {
      text = await (pdfTextReader ?? _readPdf)(path);
    } else if ([
      'jpg',
      'jpeg',
      'png',
      'heic',
      'heif',
      'webp',
    ].contains(extension)) {
      text = await (imageTextReader ?? _readImage)(path);
    } else {
      throw const FormatException('Choose a PDF, JPG or PNG schedule.');
    }
    return parseScheduleText(text);
  }

  Future<String> _readImage(String path) async {
    if (!Platform.isAndroid && !Platform.isIOS) {
      throw const FormatException(
        'Photo recognition is available in the Android and iOS app.',
      );
    }
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final recognized = await recognizer.processImage(
        InputImage.fromFilePath(path),
      );
      final lines = [
        for (final block in recognized.blocks)
          for (final line in block.lines) line,
      ];
      final words = [
        for (final line in lines)
          for (final element in line.elements)
            (text: element.text, bounds: element.boundingBox),
      ];
      final table = readIuisScheduleTable([
        for (final word in words) ScheduleTextPiece(word.text, word.bounds),
      ]);
      if (table != null) return table;
      if (words.where((p) => _iuisGridDays.hasMatch(p.text)).length >= 3) {
        final imageGrid = await readIuisImageGrid(
          await File(path).readAsBytes(),
          [for (final word in words) ScheduleTextPiece(word.text, word.bounds)],
          readCrops: (png, _, _, _, _) async {
            final temporary = await Directory.systemTemp.createTemp(
              'wayfinder-grid-',
            );
            try {
              final sheet = await File(
                '${temporary.path}/cells.png',
              ).writeAsBytes(png);
              final result = await recognizer.processImage(
                InputImage.fromFilePath(sheet.path),
              );
              return [
                for (final block in result.blocks)
                  for (final line in block.lines)
                    for (final word in line.elements)
                      ScheduleTextPiece(word.text, word.boundingBox),
              ];
            } finally {
              await temporary.delete(recursive: true);
            }
          },
        );
        if (imageGrid != null) return imageGrid;
      }
      final grid = readWeeklyGrid([
        for (final line in lines) (text: line.text, bounds: line.boundingBox),
      ], words: words);
      if (grid != null) return grid;
      // OCR blocks can be whole table columns. Reassemble horizontal rows before
      // parsing, so a room/professor stays beside its subject and meeting time.
      final assembled = assembleScheduleRows([
        for (final block in recognized.blocks)
          for (final line in block.lines)
            ScheduleTextPiece(line.text, line.boundingBox),
      ]);
      // Keep the recognizer's original text when geometry reconstruction does
      // not produce meetings. This also preserves text for manual correction.
      return parseScheduleText(assembled).sessions.isNotEmpty
          ? assembled
          : recognized.text;
    } finally {
      await recognizer.close();
    }
  }

  Future<String> _readPdf(String path) async {
    await pdfrxFlutterInitialize();
    return _readPages(await PdfDocument.openFile(path));
  }

  Future<String> _readPages(PdfDocument document) async {
    try {
      if (document.pages.length > maxPdfPages) {
        throw const FormatException(
          'Choose only the schedule pages (up to 20 pages).',
        );
      }
      final text = StringBuffer();
      for (final page in document.pages) {
        final raw = await page.loadText();
        var extracted = raw?.fullText ?? '';
        if (raw != null && raw.charRects.length == raw.fullText.length) {
          // PDF character boxes describe glyph ink, not text advances. Joining
          // individual glyphs by their gaps introduces spaces inside times and
          // course codes. Keep each extracted line intact, then reorder its box.
          final pieces = <ScheduleTextPiece>[];
          var line = StringBuffer();
          ui.Rect? lineBounds;
          ui.Rect? previousGlyph;
          void flush() {
            if (lineBounds != null && line.toString().trim().isNotEmpty) {
              pieces.add(ScheduleTextPiece(line.toString(), lineBounds!));
            }
            line = StringBuffer();
            lineBounds = null;
            previousGlyph = null;
          }

          for (var i = 0; i < raw.fullText.length; i++) {
            final character = raw.fullText[i];
            if (character == '\r' || character == '\n') {
              flush();
              continue;
            }
            final box = raw.charRects[i];
            final bounds = ui.Rect.fromLTRB(
              box.left,
              -box.top,
              box.right,
              -box.bottom,
            );
            if (!bounds.isEmpty &&
                previousGlyph != null &&
                bounds.left - previousGlyph!.right >
                    math.max(14, bounds.height * 3)) {
              flush();
            }
            line.write(character);
            if (!bounds.isEmpty) {
              previousGlyph = bounds;
              lineBounds = lineBounds?.expandToInclude(bounds) ?? bounds;
            }
          }
          flush();
          final words = <SchedulePiece>[];
          var word = StringBuffer();
          ui.Rect? wordBounds;
          void flushWord() {
            if (wordBounds != null) {
              words.add((text: word.toString(), bounds: wordBounds!));
            }
            word = StringBuffer();
            wordBounds = null;
          }

          for (var i = 0; i < raw.fullText.length; i++) {
            if (raw.fullText[i].trim().isEmpty) {
              flushWord();
              continue;
            }
            word.write(raw.fullText[i]);
            final b = raw.charRects[i];
            final bounds = ui.Rect.fromLTRB(b.left, -b.top, b.right, -b.bottom);
            if (!bounds.isEmpty) {
              wordBounds = wordBounds?.expandToInclude(bounds) ?? bounds;
            }
          }
          flushWord();
          final grid = readWeeklyGrid([
            for (final p in pieces) (text: p.text, bounds: p.bounds),
          ], words: words);
          final table = readIuisScheduleTable([
            for (final word in words) ScheduleTextPiece(word.text, word.bounds),
          ]);
          final arranged = grid ?? assembleScheduleRows(pieces);
          if (table != null) {
            extracted = table;
          } else if (arranged.trim().isNotEmpty &&
              parseScheduleText(arranged).sessions.length >=
                  parseScheduleText(extracted).sessions.length) {
            extracted = arranged;
          }
        }
        // A scan has no text layer. A badly ordered text layer may not expose a
        // complete row either; raster OCR gives the parser another local input.
        if (parseScheduleText(extracted).sessions.isEmpty &&
            (kIsWeb || Platform.isAndroid || Platform.isIOS)) {
          final scale = math.min(3.0, 2400 / math.max(page.width, page.height));
          final raster = await page.render(
            fullWidth: page.width * scale,
            fullHeight: page.height * scale,
          );
          if (raster != null) {
            try {
              final image = await raster.createImage();
              try {
                final png = await image.toByteData(
                  format: ui.ImageByteFormat.png,
                );
                if (png != null) {
                  final bytes = png.buffer.asUint8List(
                    png.offsetInBytes,
                    png.lengthInBytes,
                  );
                  final ocr = kIsWeb
                      ? await _recognizeBytes(bytes)
                      : await _recognizeTemporaryPng(bytes);
                  if (ocr.trim().isNotEmpty) extracted = ocr;
                }
              } finally {
                image.dispose();
              }
            } finally {
              raster.dispose();
            }
          }
        }
        text.writeln(extracted);
      }
      return text.toString();
    } finally {
      await document.dispose();
    }
  }

  Future<String> _recognizeTemporaryPng(Uint8List bytes) async {
    final temporary = await Directory.systemTemp.createTemp(
      'wayfinder-schedule-',
    );
    try {
      final file = await File('${temporary.path}/page.png').writeAsBytes(bytes);
      return await _readImage(file.path);
    } finally {
      await temporary.delete(recursive: true);
    }
  }
}

final _course = RegExp(
  r'(?<![A-Za-z0-9])([A-Za-z]{2,8}\s*[- ]?\s*\d{1,3}[A-Za-z]?)(?![A-Za-z0-9])',
);
final _timeRange = RegExp(
  r'(?<![\d:])(\d{3,4}|\d{1,2}(?::\d{2}|\.\d{2})?)\s*(a\.?\s*m\.?|p\.?\s*m\.?)?\s*(?:[-–—]|\bto\b)\s*(\d{3,4}|\d{1,2}(?::\d{2}|\.\d{2})?)\s*(a\.?\s*m\.?|p\.?\s*m\.?)?(?!\d)',
  caseSensitive: false,
);
const _dayToken =
    r'(?:MONDAY|MON|TUESDAY|TUES|TUE|WEDNESDAY|WED|THURSDAY|THURS|THUR|THU|FRIDAY|FRI|SATURDAY|SAT|SUNDAY|SUN|MTWTHF|MTWRF|MTWF|MTW|TTH|TH|MWF|MW|WF|MF|TR|[MTWRFSU])';
// A run written without separators (MTH, TF, MTHF, MWTH, WTH). It is ordered, so it cannot
// repeat a letter the way MMW or STS would need to, and the lookahead requires a day letter first.
const _compactDays = r'(?=[MTWRF])M?T?W?(?:TH|R)?F?';
final _days = RegExp(
  '(?<![A-Za-z])(?:$_compactDays|$_dayToken)(?:(?:[ /,&-]+|\\s+and\\s+)(?:$_compactDays|$_dayToken))*(?![A-Za-z])',
  caseSensitive: false,
);
final _professor = RegExp(
  r'\b(?:professor|prof\.?|instructor|faculty|teacher)\s*[:.]?\s*(.+?)(?=\s*[|;]|$)',
  caseSensitive: false,
);
final _roomLabel = RegExp(
  r'\b(?:classroom|room|rm|venue)\.?\s*[:#-]?\s*(.+?)(?=\s*[|;]|\s+(?:professor|prof\.?|instructor|faculty|teacher)\b|$)',
  caseSensitive: false,
);
final _roomCode = RegExp(
  r'\b(?:[A-Za-z]{1,8}[ -]*\d{1,4}[A-Za-z]?|ONLINE|GYM|TBA|ARRANGED)\b',
  caseSensitive: false,
);

/// Parses common row-based IUIS/COR exports. Ambiguous or incomplete meetings
/// remain warnings for review rather than guessed class times.
ScheduleImportResult _parseLegacyScheduleText(String text) {
  final warnings = <String>[];
  final sessions = <ClassSession>[];
  final seen = <String>{};
  final chunks = <String>[];
  var current = '';
  for (var line in text.replaceAll('\r', '\n').split('\n')) {
    line = line
        .replaceAll('\t', ' | ')
        .replaceAll(RegExp(r'\s{2,}'), ' | ')
        .trim();
    if (line.isEmpty) continue;
    if (RegExp(
      r'^(?:academic year|school year|semester|total(?: units)?|page\s+\d|printed|date generated|student\s+(?:name|number|id)|AY|SY)\b',
      caseSensitive: false,
    ).hasMatch(line)) {
      continue;
    }
    final match = _findCourse(line);
    final firstLineTime = _timeRange.firstMatch(line);
    final isRoom =
        match != null &&
        RegExp(
          r'^(?:CB|CL|IT|ICT|EB|SB|AB|LB|NB|MB|LAB|COMLAB|ROOM|RM|BLDG|LIB)(?=[ -]*\d)',
          caseSensitive: false,
        ).hasMatch(match.group(1)!) &&
        !_timeRange.hasMatch(line) &&
        current.isNotEmpty &&
        _timeRange.hasMatch(current) &&
        line.substring(match.end).replaceAll(RegExp(r'[|;\s]'), '').isEmpty;
    // "MWF 08:00-09:00" starts with letters and digits too, but its
    // apparent course number is already part of the meeting time.
    final isMeetingContinuation =
        match != null &&
        firstLineTime != null &&
        firstLineTime.start < match.end;
    if (match != null && !isRoom && !isMeetingContinuation) {
      if (current.isNotEmpty) chunks.add(current);
      current = line;
    } else if (current.isNotEmpty) {
      current += ' | $line';
    }
  }
  if (current.isNotEmpty) chunks.add(current);

  for (final chunk in chunks) {
    final course = _findCourse(chunk)!;
    final code = course.group(1)!.replaceAll(RegExp(r'\s+'), ' ').toUpperCase();
    final ranges = _timeRange
        .allMatches(chunk)
        .where((range) => range.start >= course.end)
        .toList();
    if (ranges.isEmpty) {
      warnings.add(
        '$code: no readable meeting time. Add this class manually if needed.',
      );
      continue;
    }
    final firstTime = ranges.first;
    final before = chunk.substring(course.end, firstTime.start);
    final firstDay = _days.firstMatch(before);
    var title = before
        .substring(0, firstDay?.start ?? before.length)
        .replaceAll(
          RegExp(
            r'\b(?:units?|credits?|lec|lab)\s*[:.]?\s*\d*(?:\.\d+)?',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll(RegExp(r'(?:[|;,\s]+\d+(?:\.\d+)?)+[|;,\s]*$'), '')
        .replaceAll(RegExp(r'[|;]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    title = title.replaceAll(RegExp(r'^[\s:,-]+|[\s:,-]+$'), '');
    final subject = title.isEmpty ? code : '$code $title';
    final globalProfessor = _professor.firstMatch(chunk)?.group(1)?.trim();
    for (var index = 0; index < ranges.length; index++) {
      final range = ranges[index];
      final previousEnd = index == 0 ? course.end : ranges[index - 1].end;
      final leading = chunk.substring(previousEnd, range.start);
      final leadingDay = _days.allMatches(leading).lastOrNull;
      final nextStart = index + 1 < ranges.length
          ? ranges[index + 1].start
          : chunk.length;
      var trailing = chunk.substring(range.end, nextStart);
      // A day belongs to this meeting only when adjacent to its time column.
      // This distinguishes "MWF 08-09 CB203 | F 10-12 LAB1" from
      // "08-09 MWF CB203 | 10-12 F LAB1" without reusing the previous days.
      final trailingDay = _days.firstMatch(trailing);
      final separators = RegExp(r'^[\s|;,:/-]*$');
      bool meetingGap(String gap) =>
          separators.hasMatch(gap) ||
          gap
              .replaceAll(_roomLabel, '')
              .replaceAll(_roomCode, '')
              .replaceAll(
                RegExp(
                  r'\b(?:time|schedule|days?|units?|credits?)\b',
                  caseSensitive: false,
                ),
                '',
              )
              .replaceAll(RegExp(r'[\d\s|;,:./-]'), '')
              .isEmpty;
      final hasLeadingDay =
          leadingDay != null && meetingGap(leading.substring(leadingDay.end));
      final hasTrailingDay =
          trailingDay != null &&
          meetingGap(trailing.substring(0, trailingDay.start));
      final immediateLeadingDay =
          leadingDay != null &&
          separators.hasMatch(leading.substring(leadingDay.end));
      final immediateTrailingDay =
          trailingDay != null &&
          separators.hasMatch(trailing.substring(0, trailingDay.start));
      final dayAfterTime =
          (!immediateLeadingDay && immediateTrailingDay) ||
          (!hasLeadingDay && hasTrailingDay);
      final dayMatch = dayAfterTime
          ? trailingDay
          : hasLeadingDay
          ? leadingDay
          : null;
      final weekdays = dayMatch == null
          ? <int>[]
          : _parseDays(dayMatch.group(0)!);
      final times = _parseRange(range);
      if (weekdays.isEmpty || times == null) {
        warnings.add(
          '$code: a meeting has an unreadable day or time. Check the original document.',
        );
        continue;
      }
      if (dayAfterTime) {
        trailing = trailing.replaceRange(
          trailingDay.start,
          trailingDay.end,
          ' ',
        );
      } else if (index + 1 < ranges.length &&
          trailingDay != null &&
          separators.hasMatch(trailing.substring(trailingDay.end))) {
        // In day-before-time rows the final weekday belongs to the next range.
        trailing = trailing.substring(0, trailingDay.start);
      }
      final beforeMeeting = leadingDay == null
          ? ''
          : leading.substring(leadingDay.end);
      final metadata = '$trailing | $beforeMeeting';
      final explicitRoom = _roomLabel.firstMatch(metadata);
      final roomMatch = _roomCode.firstMatch(metadata);
      var room =
          explicitRoom?.group(1)?.trim() ?? roomMatch?.group(0)?.trim() ?? '';
      if (room.isEmpty) {
        final numberRoom = RegExp(r'^[\s|;,]*(\d{2,4})\b').firstMatch(trailing);
        room = numberRoom?.group(1) ?? '';
      }
      String? professor =
          _professor.firstMatch(metadata)?.group(1)?.trim() ?? globalProfessor;
      if (professor == null &&
          roomMatch != null &&
          roomMatch.end <= trailing.length) {
        final remaining = metadata
            .substring(roomMatch.end)
            .replaceAll(RegExp(r'^[\s|;,:-]+|[\s|;,:-]+$'), '')
            .trim();
        if (remaining.isNotEmpty &&
            !RegExp(
              r'\d|\b(?:units?|TBA|ARR)\b',
              caseSensitive: false,
            ).hasMatch(remaining)) {
          professor = remaining.replaceAll(RegExp(r'\s*[|;]\s*'), ' ').trim();
        }
      }
      if (professor != null &&
          RegExp(
            r'^(?:TBA|ARR|ARRANGED|TO BE ANNOUNCED)$',
            caseSensitive: false,
          ).hasMatch(professor)) {
        professor = null;
      }
      if (room.isEmpty ||
          RegExp(r'^(?:TBA|ARRANGED)$', caseSensitive: false).hasMatch(room)) {
        warnings.add('$code: confirm the classroom before saving.');
      }
      if (professor == null || professor.isEmpty) {
        warnings.add('$code: professor was not detected.');
      }
      for (final day in weekdays) {
        final signature =
            '$subject|$day|${times.$1}|${times.$2}|${room.toUpperCase().replaceAll(' ', '')}';
        if (!seen.add(signature)) continue;
        sessions.add(
          ClassSession(
            id: newScheduleId(),
            subject: subject,
            weekday: day,
            start: times.$1,
            end: times.$2,
            roomCodeRaw: room,
            professor: professor == null || professor.isEmpty
                ? null
                : professor,
            remindMinutes: 15,
          ),
        );
      }
    }
  }
  if (sessions.isEmpty) {
    warnings.add(
      'No complete class meetings were detected. Try a clearer schedule or add the classes manually.',
    );
  }
  return ScheduleImportResult(
    sessions: sessions,
    warnings: warnings.toSet().toList(),
    rawText: text,
  );
}

List<int> _parseDays(String value) {
  final normalized = value.toUpperCase();
  final result = <int>{};
  final token = RegExp(_dayToken, caseSensitive: false);
  for (final match in token.allMatches(normalized)) {
    final day = match.group(0)!;
    if (day == 'MTWTHF' || day == 'MTWRF') {
      result.addAll([1, 2, 3, 4, 5]);
    } else if (day == 'MTWF') {
      result.addAll([1, 2, 3, 5]);
    } else if (day == 'MTW') {
      result.addAll([1, 2, 3]);
    } else if (day == 'MWF') {
      result.addAll([1, 3, 5]);
    } else if (day == 'MW') {
      result.addAll([1, 3]);
    } else if (day == 'MF') {
      result.addAll([1, 5]);
    } else if (day == 'WF') {
      result.addAll([3, 5]);
    } else if (day == 'TTH' || day == 'TR') {
      result.addAll([2, 4]);
    } else if (day.startsWith('MON') || day == 'M') {
      result.add(1);
    } else if (day.startsWith('TUE') || day == 'T') {
      result.add(2);
    } else if (day.startsWith('WED') || day == 'W') {
      result.add(3);
    } else if (day.startsWith('TH') || day == 'R') {
      result.add(4);
    } else if (day.startsWith('FRI') || day == 'F') {
      result.add(5);
    } else if (day.startsWith('SAT') || day == 'S') {
      result.add(6);
    } else if (day.startsWith('SUN') || day == 'U') {
      result.add(7);
    }
  }
  return result.toList()..sort();
}

(String, String)? _parseRange(RegExpMatch match, {int maxHours = 8}) {
  String? meridiem(String? input) =>
      input?.toLowerCase().replaceAll(RegExp(r'[^apm]'), '');
  final startMeridiem = meridiem(match.group(2));
  final endMeridiem = meridiem(match.group(4));
  int? minutes(String input, String? suffix) {
    final parts = input.replaceAll('.', ':').split(':');
    int hour;
    int minute;
    if (parts.length == 2) {
      hour = int.parse(parts[0]);
      minute = int.parse(parts[1]);
    } else if (input.length >= 3) {
      final compact = int.parse(input);
      hour = compact ~/ 100;
      minute = compact % 100;
    } else {
      hour = int.parse(input);
      minute = 0;
    }
    if (minute > 59 ||
        hour > 23 ||
        (suffix != null && (hour < 1 || hour > 12))) {
      return null;
    }
    if (suffix != null) hour = hour % 12 + (suffix == 'pm' ? 12 : 0);
    return hour * 60 + minute;
  }

  var start = minutes(match.group(1)!, startMeridiem ?? endMeridiem);
  var end = minutes(match.group(3)!, endMeridiem ?? startMeridiem);
  if (start == null || end == null) return null;
  // With the meridiem printed once, 11:00–1:00 PM crosses noon, not midnight.
  if (start >= end &&
      startMeridiem == null &&
      endMeridiem == 'pm' &&
      start >= 12 * 60) {
    start -= 12 * 60;
  }
  if (start >= end &&
      endMeridiem == null &&
      startMeridiem == 'am' &&
      end < 12 * 60) {
    end += 12 * 60;
  }
  // With no AM/PM at all, 11:30-1:00 is a morning start running across noon into early afternoon.
  if (start >= end &&
      startMeridiem == null &&
      endMeridiem == null &&
      start >= 7 * 60 &&
      end < 7 * 60) {
    end += 12 * 60;
  }
  if (end <= start || end - start > maxHours * 60) return null;
  String clock(int value) =>
      '${(value ~/ 60).toString().padLeft(2, '0')}:${(value % 60).toString().padLeft(2, '0')}';
  return (clock(start), clock(end));
}

/// Normalize common OCR spacing while preserving row and column boundaries.
String normalizeScheduleText(String input) => input
    .replaceAll('\u00a0', ' ')
    .replaceAll(RegExp('[\u2010-\u2015\u2212]'), '-')
    .replaceAll(RegExp(r'(?<=\d)\s*[:：]\s*(?=\d)'), ':')
    .replaceAllMapped(
      RegExp(r'\b([ap])\s*[.]?\s*m\b[.]?', caseSensitive: false),
      (m) => '${m[1]}M',
    )
    .replaceAll('\r\n', '\n')
    .replaceAll('\r', '\n');

RegExpMatch? _findCourse(String line) {
  for (final match in _course.allMatches(line)) {
    final code = match.group(1)!;
    if (RegExp(
      r'^(?:BSIT|BSCS|BSIS|SECTION|AY|SY)\b',
      caseSensitive: false,
    ).hasMatch(code)) {
      continue;
    }
    final prefix = RegExp(r'^[A-Za-z]+').stringMatch(code)!.toUpperCase();
    if ([
      'BSIT',
      'BSCS',
      'BSIS',
      'BSED',
      'BSBA',
      'SECTION',
      'SEC',
      'BLOCK',
    ].contains(prefix)) {
      continue;
    }
    if ([
      'MON',
      'TUE',
      'WED',
      'THU',
      'FRI',
      'SAT',
      'SUN',
      'MWF',
      'TTH',
      'TH',
      'MW',
      'WF',
      'MTWTHF',
    ].contains(prefix)) {
      continue;
    }
    if (_timeRange
        .allMatches(line)
        .any((time) => match.start < time.end && match.end > time.start)) {
      continue;
    }
    // An unrelated classroom before a later course column is not the subject.
    if ([
      'CB',
      'CL',
      'LAB',
      'COMLAB',
      'ROOM',
      'RM',
      'BLDG',
      'LIB',
    ].contains(prefix)) {
      continue;
    }
    return match;
  }
  return null;
}

/// Prefer declared columns/labels: the SQL subject field is text and does not
/// require a course-code pattern. Fall back to row heuristics only without them.
ScheduleImportResult parseScheduleText(String text) {
  final normalized = normalizeScheduleText(text);
  final structured =
      _parseIuisTable(normalized) ??
      _parseDeclaredColumns(normalized) ??
      _parseLabeledMeetings(normalized);
  var result = structured ?? _parseLegacyScheduleText(normalized);
  if (structured == null) {
    final titled = _parseTitleRows(normalized);
    if (titled != null) {
      result = _declaredResult(
        normalized,
        [...result.sessions, ...titled.sessions],
        [
          ...result.warnings.where((w) => !w.startsWith('No complete')),
          ...titled.warnings,
        ],
      );
    }
  }
  return ScheduleImportResult(
    sessions: result.sessions,
    warnings: result.warnings,
    rawText: text,
  );
}

const _iuisHeader = '# | Subject Code | Description | Schedule';
const _iuisGridNotice = 'Meetings read from the weekly grid.';
const unreadScheduleSubject = 'Subject needs review';
typedef GridCropReader =
    Future<List<ScheduleTextPiece>> Function(
      Uint8List bytes,
      int columns,
      int width,
      int height,
      int count,
    );
const _iuisUnreadGridPrefix = 'Unreadable grid cells: ';
typedef _GridCell = ({
  int day,
  int start,
  int end,
  List<String> text,
  ui.Rect? ink,
});

/// Reads a cropped IUIS grid when the registrar's subject table is absent.
/// Times require both a printed clock axis and visible cell borders.
Future<String?> readIuisImageGrid(
  Uint8List bytes,
  List<ScheduleTextPiece> words, {
  int? width,
  int? height,
  GridCropReader? readCrops,
}) async {
  final rows = _groupScheduleRows(words);
  const weekdays = [
    'monday',
    'tuesday',
    'wednesday',
    'thursday',
    'friday',
    'saturday',
    'sunday',
  ];
  final header = rows
      .map(
        (row) => [
          for (final word in row)
            if (weekdays.indexOf(word.text.toLowerCase()) case final index
                when index >= 0)
              (day: index, box: word.bounds),
        ],
      )
      .where((row) => row.length >= 3)
      .firstOrNull;
  if (header == null) return null;
  double median(List<double> numbers) => (numbers..sort())[numbers.length ~/ 2];
  final widths = [
    for (var i = 0; i < header.length; i++)
      for (final other in header.skip(i + 1))
        if (other.day > header[i].day)
          (other.box.center.dx - header[i].box.center.dx) /
              (other.day - header[i].day),
  ];
  if (widths.isEmpty) return null;
  final columnWidth = median(widths);
  if (columnWidth <= 0) return null;
  final monday = median([
    for (final day in header) day.box.center.dx - day.day * columnWidth,
  ]);
  final aligned = header
      .where(
        (day) =>
            (day.box.center.dx - monday - day.day * columnWidth).abs() <
            columnWidth * .12,
      )
      .toList();
  if (aligned.length < 3) return null;
  final first = aligned.first, last = aligned.last;
  final axisRight = monday - columnWidth / 2;
  final clockLabel = RegExp(
    r'(?<!\d)(\d{1,2})[:.]30\s*([AP])M\b',
    caseSensitive: false,
  );
  final clocks = <({double y, int minutes})>[];
  for (final row in rows) {
    final axis = row.where((p) => p.bounds.center.dx < axisRight).toList();
    if (axis.isEmpty || axis.first.bounds.top <= first.box.bottom) continue;
    final timeWord = axis.indexWhere(
      (p) => RegExp(r'\d{1,2}[:.]30').hasMatch(p.text),
    );
    if (timeWord < 0) continue;
    final time = clockLabel.firstMatch(
      axis.skip(timeWord).map((p) => p.text).join(' '),
    );
    if (time == null) continue;
    final hour = int.parse(time[1]!);
    if (hour < 1 || hour > 12) continue;
    clocks.add((
      minutes: (hour % 12 + (time[2]!.toUpperCase() == 'P' ? 12 : 0)) * 60 + 30,
      y: axis[timeWord].bounds.center.dy,
    ));
  }
  if (clocks.length < 3) return null;
  final slopes = [
    for (var i = 0; i < clocks.length; i++)
      for (final other in clocks.skip(i + 1))
        if (other.minutes > clocks[i].minutes)
          (other.y - clocks[i].y) / (other.minutes - clocks[i].minutes),
  ];
  if (slopes.isEmpty) return null;
  final scale = median(slopes);
  if (scale <= 0) return null;
  final offset = median([for (final c in clocks) c.y - c.minutes * scale]);
  if (clocks
          .where((c) => (c.y - offset - c.minutes * scale).abs() < scale * 8)
          .length <
      3) {
    return null;
  }

  final codec = await ui.instantiateImageCodec(
    bytes,
    targetWidth: width,
    targetHeight: height,
  );
  try {
    final image = (await codec.getNextFrame()).image;
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (data == null) return null;
      final pixels = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      final output = StringBuffer()
        ..writeln(_iuisHeader)
        ..writeln(_iuisGridNotice);
      final cells = <_GridCell>[];
      ui.Rect? findInk(int left, int top, int right, int bottom) {
        var xMin = right, xMax = left, yMin = bottom, yMax = top, count = 0;
        for (var y = top; y < bottom; y++) {
          var start = right, end = left, dark = 0;
          for (var x = left; x < right; x++) {
            final p = (y * image.width + x) * 4;
            if (pixels[p] >= 130 ||
                pixels[p + 1] >= 130 ||
                pixels[p + 2] >= 130) {
              continue;
            }
            start = math.min(start, x);
            end = math.max(end, x);
            dark++;
          }
          if (dark < 2 || dark > (right - left) * .55) continue;
          count += dark;
          xMin = math.min(xMin, start);
          xMax = math.max(xMax, end);
          yMin = math.min(yMin, y);
          yMax = math.max(yMax, y);
        }
        if (count < 14 || xMax - xMin < 6 || yMax - yMin < 5) return null;
        return ui.Rect.fromLTRB(xMin - 1, yMin - 1, xMax + 2, yMax + 2);
      }

      for (var day = 0; day <= last.day; day++) {
        final center = monday + day * columnWidth;
        final x0 = (center - columnWidth * .35).round();
        final x1 = (center + columnWidth * .35).round();
        if (x0 < 0 || x1 >= image.width) continue;
        final borders = <int>[];
        for (var y = first.box.bottom.ceil(); y < image.height; y++) {
          var dark = 0, samples = 0, run = 0, longest = 0;
          for (var x = x0; x < x1; x += 2) {
            final p = (y * image.width + x) * 4;
            if (pixels[p] < 170 && pixels[p + 1] < 170 && pixels[p + 2] < 170) {
              dark++;
              longest = math.max(longest, ++run);
            } else {
              run = 0;
            }
            samples++;
          }
          if (samples > 0 &&
              dark / samples >= .7 &&
              longest >= .55 * samples &&
              (borders.isEmpty || y - borders.last >= 4)) {
            borders.add(y);
          }
        }
        final column = [
          for (final row in rows)
            [
              for (final word in row)
                if ((word.bounds.center.dx - center).abs() < columnWidth * .49)
                  word,
            ],
        ].where((row) => row.isNotEmpty).toList();
        int? gridMinutes(int y) {
          final time = (y - offset) / scale;
          final snapped = (time / 15).round() * 15;
          return (snapped - time).abs() <= 7 &&
                  snapped >= 0 &&
                  snapped < 24 * 60
              ? snapped
              : null;
        }

        for (var i = 1; i < borders.length; i++) {
          final top = borders[i - 1], bottom = borders[i];
          final start = gridMinutes(top), end = gridMinutes(bottom);
          if (start == null || end == null || end - start < 30) continue;
          final cell = [
            for (final row in column)
              if (row.first.bounds.center.dy > top &&
                  row.first.bounds.center.dy < bottom)
                row.map((p) => p.text).join(' ').toUpperCase().trim(),
          ];
          final ink = readCrops == null
              ? null
              : findInk(
                  math.max(0, (center - columnWidth * .43).round()),
                  top + 3,
                  math.min(image.width, (center + columnWidth * .43).round()),
                  bottom - 3,
                );
          if (cell.isNotEmpty || ink != null) {
            cells.add((day: day, start: start, end: end, text: cell, ink: ink));
          }
        }
      }

      final crops = readCrops == null
          ? <int, List<String>>{}
          : await _readGridCrops(image, cells, readCrops);
      final originals = cells.map((cell) => _gridClass(cell.text)).toList();
      final focused = [
        for (var i = 0; i < cells.length; i++) _gridClass(crops[i] ?? const []),
      ];
      final votes = <String, int>{};
      for (var i = 0; i < cells.length; i++) {
        for (final code in {
          originals[i]?.code,
          focused[i]?.code,
        }.whereType<String>()) {
          votes.update(code, (count) => count + 1, ifAbsent: () => 1);
        }
      }
      var count = 0;
      final unread = <String>[];
      String clock(int minutes) =>
          '${minutes ~/ 60}:${(minutes % 60).toString().padLeft(2, '0')}';
      for (final (i, cell) in cells.indexed) {
        final original = originals[i], crop = focused[i];
        final chosen =
            original != null &&
                crop != null &&
                (votes[original.code] ?? 0) >= (votes[crop.code] ?? 0)
            ? original
            : crop ?? original;
        final code = chosen?.code ?? unreadScheduleSubject;
        if (chosen == null) {
          if (cell.ink == null) continue;
          unread.add(
            '${weekdays[cell.day]} ${clock(cell.start)}–${clock(cell.end)}',
          );
        }
        final room =
            (crop?.room.isNotEmpty == true ? crop?.room : null) ??
            original?.room ??
            _gridRoomFromLines(crops[i] ?? cell.text);
        output.writeln(
          '${++count} | $code |  | '
          '${weekdays[cell.day]} ${clock(cell.start)}-${clock(cell.end)} $room',
        );
      }
      if (unread.isNotEmpty) {
        output.writeln('$_iuisUnreadGridPrefix${unread.join(', ')}.');
      }
      return count == 0 ? null : output.toString();
    } finally {
      image.dispose();
    }
  } finally {
    codec.dispose();
  }
}

final _gridRoom = RegExp(r'^(?:[A-Z]{1,8}\s*\d{1,4}[A-Z]?|TBA)$');

String _gridRoomFromLines(List<String> lines) =>
    lines
        .skip(1)
        .map((line) => line.replaceFirst(RegExp(r'[;:,]+$'), '').trim())
        .where(_gridRoom.hasMatch)
        .lastOrNull ??
    '';

({String code, String room})? _gridClass(List<String> lines) {
  if (lines.isEmpty) return null;
  final code = _iuisCourseCode.firstMatch(lines.first.trim());
  if (code == null) return null;
  return (
    code: '${code[1]!.replaceAll('0', 'O')} ${code[2]}',
    room: _gridRoomFromLines(lines),
  );
}

/// Re-read class cells without the grid lines or text from adjacent days.
/// Keep the full-page OCR as a fallback if this extra pass fails.
Future<Map<int, List<String>>> _readGridCrops(
  ui.Image image,
  List<_GridCell> cells,
  GridCropReader recognize,
) async {
  const columns = 5, cellWidth = 300, cellHeight = 132;
  final indexes = [
    for (final (index, cell) in cells.indexed)
      if (cell.ink != null) index,
  ];
  final output = <int, List<String>>{};
  for (var start = 0; start < indexes.length; start += 50) {
    final batch = indexes.skip(start).take(50).toList();
    final picture = ui.PictureRecorder();
    final canvas = ui.Canvas(picture);
    canvas.drawColor(const ui.Color(0xffffffff), ui.BlendMode.src);
    final height = ((batch.length + columns - 1) ~/ columns) * cellHeight;
    for (final (i, index) in batch.indexed) {
      final source = cells[index].ink!;
      final scale = math.min(
        (cellWidth - 32) / source.width,
        (cellHeight - 28) / source.height,
      );
      final dest = ui.Rect.fromCenter(
        center: ui.Offset(
          (i % columns + .5) * cellWidth,
          (i ~/ columns + .5) * cellHeight,
        ),
        width: source.width * scale,
        height: source.height * scale,
      );
      canvas.drawImageRect(
        image,
        source,
        dest,
        ui.Paint()..filterQuality = ui.FilterQuality.medium,
      );
    }
    final recorded = picture.endRecording();
    final sheet = await recorded.toImage(columns * cellWidth, height);
    recorded.dispose();
    try {
      final png = await sheet.toByteData(format: ui.ImageByteFormat.png);
      if (png == null) continue;
      final words = await recognize(
        png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
        columns,
        cellWidth,
        cellHeight,
        batch.length,
      );
      final grouped = <int, List<ScheduleTextPiece>>{};
      for (final piece in words) {
        final x = piece.bounds.center.dx ~/ cellWidth,
            y = piece.bounds.center.dy ~/ cellHeight;
        final index = y * columns + x;
        if (x >= 0 && x < columns && index >= 0 && index < batch.length) {
          grouped.putIfAbsent(index, () => []).add(piece);
        }
      }
      for (final entry in grouped.entries) {
        output[batch[entry.key]] = _groupScheduleRows(entry.value)
            .map((row) => row.map((p) => p.text).join(' ').toUpperCase().trim())
            .toList();
      }
    } catch (_) {
      // A failed refinement must not discard meetings read in the first pass.
    } finally {
      sheet.dispose();
    }
  }
  return output;
}

final _iuisMeeting = RegExp(
  '(?<![A-Za-z])($_dayToken(?:[ /,&-]+$_dayToken)*)(?![A-Za-z])\\s*(?=${_timeRange.pattern})',
  caseSensitive: false,
);

String _normalizeIuisSchedule(String input) => normalizeScheduleText(input)
    // Stray strokes from boxes can be recognized as a glyph between a
    // weekday and an otherwise intact time (e.g. MI10:00 or TO07:00).
    .replaceAllMapped(
      RegExp(r'(?<![A-Za-z])([MTWRFSU]|TH)[IO](?=\d{2}:\d{2})'),
      (match) => '${match[1]} ',
    )
    .replaceAll(RegExp(r'(?<=\d)f(?=TH\s*\d)', caseSensitive: false), '/');

ScheduleImportResult? _parseIuisTable(String text) {
  if (!text.split('\n').any((line) => line.trim() == _iuisHeader)) return null;
  final sessions = <ClassSession>[];
  final warnings = <String>[];
  if (text.split('\n').contains(_iuisGridNotice)) {
    warnings.add(
      'Review the course codes, rooms and times read from the weekly grid.',
    );
  }
  for (final line
      in text
          .split('\n')
          .where((line) => line.startsWith(_iuisUnreadGridPrefix))) {
    warnings.add(
      'Enter the subject for these meetings: ${line.substring(_iuisUnreadGridPrefix.length)}',
    );
  }
  for (final line in text.split('\n')) {
    final cells = _cells(line);
    if (cells.length != 4 || int.tryParse(cells[0]) == null) continue;
    final code = cells[1];
    final schedule = _normalizeIuisSchedule(cells[3]);
    final meetings = _iuisMeeting.allMatches(schedule).toList();
    final ranges = _timeRange.allMatches(schedule).toList();
    if (meetings.isEmpty ||
        meetings.length != ranges.length ||
        schedule.substring(0, meetings.first.start).trim().isNotEmpty) {
      warnings.add('$code: check the schedule column for unreadable meetings.');
    }
    for (var i = 0; i < meetings.length; i++) {
      final meeting = meetings[i];
      final time = _timeRange.matchAsPrefix(schedule, meeting.end)!;
      var end = i + 1 < meetings.length
          ? meetings[i + 1].start
          : schedule.length;
      // Stop at an unpaired time as well, so it does not become part of
      // the preceding meeting's classroom.
      final nextTime = ranges
          .where((range) => range.start >= time.end)
          .firstOrNull;
      if (nextTime != null) end = math.min(end, nextTime.start);
      final room = schedule
          .substring(time.end, end)
          .replaceAll(RegExp(r'^[\s/;,(){}\[\]]+|[\s/;,(){}\[\]]+$'), '');
      if (RegExp(r'^OH\s*\d{1,3}$', caseSensitive: false).hasMatch(room)) {
        warnings.add('$code: double-check the classroom code read as $room.');
      }
      _addDeclaredMeeting(
        {
          'code': code,
          'subject': cells[2].replaceAll('&amp;', '&'),
          'day': meeting.group(1)!,
          'time': time.group(0)!,
          'room': room,
        },
        sessions,
        warnings,
        expectProfessor: false,
        maxHours: 16,
      );
    }
  }
  final ordered = sessions.toList()..sort((a, b) => a.start.compareTo(b.start));
  for (var i = 0; i < ordered.length; i++) {
    final first = ordered[i];
    for (final second in ordered.skip(i + 1)) {
      if (second.start.compareTo(first.end) >= 0) break;
      if (first.weekday != second.weekday || first.subject == second.subject) {
        continue;
      }
      warnings.add(
        '${first.subject.split(' ').take(2).join(' ')} and '
        '${second.subject.split(' ').take(2).join(' ')} overlap on weekday ${first.weekday}.',
      );
    }
  }
  return _declaredResult(text, sessions, warnings);
}

String _headerKey(String input) {
  final label = input.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
  if (['subjectcode', 'coursecode', 'code'].contains(label)) return 'code';
  if ([
    'subject',
    'subjectname',
    'course',
    'coursename',
    'description',
    'coursedescription',
    'subjectdescription',
    'descriptivetitle',
    'title',
  ].contains(label)) {
    return 'subject';
  }
  if (['day', 'days', 'weekday', 'weekdays', 'meetingdays'].contains(label)) {
    return 'day';
  }
  if (['time', 'classtime', 'meetingtime', 'timerange'].contains(label)) {
    return 'time';
  }
  if (['schedule', 'daysandtime', 'daytime'].contains(label)) return 'schedule';
  if (['start', 'starttime', 'starts', 'from'].contains(label)) return 'start';
  if (['end', 'endtime', 'ends', 'to'].contains(label)) return 'end';
  if ([
    'room',
    'roomcode',
    'roomcoderaw',
    'classroom',
    'venue',
    'location',
  ].contains(label)) {
    return 'room';
  }
  if ([
    'professor',
    'professorname',
    'instructor',
    'faculty',
    'teacher',
  ].contains(label)) {
    return 'professor';
  }
  return '';
}

List<String> _cells(String line) => line
    .trim()
    .split(RegExp(r'\s*\|\s*|\t+| {2,}'))
    .map((cell) => cell.trim())
    .toList();

ScheduleImportResult? _parseDeclaredColumns(String text) {
  List<String>? keys;
  final sessions = <ClassSession>[];
  final warnings = <String>[];
  for (final line in text.split('\n')) {
    if (line.trim().isEmpty) continue;
    final cells = _cells(line);
    final proposed = cells.map(_headerKey).toList();
    if ((proposed.contains('subject') || proposed.contains('code')) &&
        (proposed.contains('day') || proposed.contains('schedule')) &&
        (proposed.contains('time') ||
            proposed.contains('start') ||
            proposed.contains('schedule'))) {
      keys = proposed;
      continue;
    }
    if (keys == null) continue;
    if (RegExp(
      r'^(?:total|academic year|school year|student|semester|page)\b',
      caseSensitive: false,
    ).hasMatch(line.trim())) {
      continue;
    }
    // Never shift a missing field into a different semantic column.
    if (cells.length != keys.length) {
      if (_timeRange.hasMatch(line)) {
        warnings.add(
          'A table row has wrapped or missing columns. Review the recognized text for that meeting.',
        );
      }
      continue;
    }
    final fields = <String, String>{};
    for (var i = 0; i < keys.length; i++) {
      if (keys[i].isNotEmpty) fields[keys[i]] = cells[i];
    }
    _addDeclaredMeeting(fields, sessions, warnings);
  }
  if (keys == null) return null;
  return _declaredResult(text, sessions, warnings);
}

ScheduleImportResult? _parseLabeledMeetings(String text) {
  final sessions = <ClassSession>[];
  final warnings = <String>[];
  var fields = <String, String>{};
  var recognized = false;
  void flush() {
    if (fields.containsKey('subject') || fields.containsKey('code')) {
      recognized = true;
      _addDeclaredMeeting(fields, sessions, warnings);
    }
    fields = {};
  }

  for (final line in text.split('\n')) {
    // SQL-style snake_case labels and ordinary form labels share the schema.
    final match = RegExp(r'^\s*([A-Za-z_ ]+)\s*:\s*(.+)$').firstMatch(line);
    if (match == null) continue;
    final key = _headerKey(match.group(1)!);
    if (key.isEmpty) continue;
    if ((key == 'subject' || key == 'code') && fields.containsKey(key)) flush();
    fields[key] = match.group(2)!.trim();
  }
  flush();
  return recognized ? _declaredResult(text, sessions, warnings) : null;
}

void _addDeclaredMeeting(
  Map<String, String> fields,
  List<ClassSession> sessions,
  List<String> warnings, {
  bool expectProfessor = true,
  int maxHours = 8,
}) {
  final subject = [
    fields['code'] ?? '',
    fields['subject'] ?? '',
  ].where((s) => s.trim().isNotEmpty).join(' ').trim();
  if (subject.isEmpty) return;
  final schedule = fields['schedule'] ?? '';
  final day = fields['day'] ?? _days.firstMatch(schedule)?.group(0) ?? '';
  final matchedDay = _days.firstMatch(day);
  final weekdays = RegExp(r'^[1-7]$').hasMatch(day.trim())
      ? [int.parse(day.trim())]
      : matchedDay == null
      ? <int>[]
      : _parseDays(matchedDay.group(0)!);
  final time =
      fields['time'] ??
      (fields.containsKey('start') && fields.containsKey('end')
          ? '${fields['start']}-${fields['end']}'
          : schedule);
  final range = _timeRange.firstMatch(time);
  final times = range == null ? null : _parseRange(range, maxHours: maxHours);
  if (weekdays.isEmpty || times == null) {
    warnings.add(
      '$subject: a declared day or time is missing or unreadable. Correct the recognized text or enter this meeting manually.',
    );
    return;
  }
  final room = fields['room']?.trim() ?? '';
  final professor = fields['professor']?.trim();
  if (room.isEmpty || room.toUpperCase() == 'TBA') {
    warnings.add(
      '$subject: classroom was not detected; confirm it before saving.',
    );
  }
  if (expectProfessor && (professor == null || professor.isEmpty)) {
    warnings.add('$subject: professor was not detected.');
  }
  for (final weekday in weekdays) {
    sessions.add(
      ClassSession(
        id: newScheduleId(),
        subject: subject,
        weekday: weekday,
        start: times.$1,
        end: times.$2,
        roomCodeRaw: room,
        professor: professor == null || professor.isEmpty ? null : professor,
        remindMinutes: 15,
      ),
    );
  }
}

ScheduleImportResult _declaredResult(
  String text,
  List<ClassSession> sessions,
  List<String> warnings,
) {
  final seen = <String>{};
  final unique = sessions
      .where(
        (s) => seen.add(
          '${s.subject.toLowerCase()}|${s.weekday}|${s.start}|${s.end}|${s.roomCodeRaw.toLowerCase().replaceAll(' ', '')}',
        ),
      )
      .toList();
  if (unique.isEmpty) {
    warnings.add(
      'No class meetings matched the recognized table columns. Review the extracted text or enter a meeting manually.',
    );
  }
  return ScheduleImportResult(
    sessions: unique,
    warnings: warnings.toSet().toList(),
    rawText: text,
  );
}

ScheduleImportResult? _parseTitleRows(String text) {
  final sessions = <ClassSession>[];
  final warnings = <String>[];
  for (final line in text.split('\n')) {
    if (_findCourse(line) != null) continue;
    final range = _timeRange.firstMatch(line);
    final day = _days.firstMatch(line);
    if (range == null || day == null) continue;
    final cutoff = math.min(range.start, day.start);
    var title = line.substring(0, cutoff).trim();
    title = title
        .replaceAll(_roomLabel, '')
        .replaceAll(_roomCode, '')
        .replaceAll(RegExp(r'^[\d|; .)-]+|[|; ,:-]+$'), '')
        .trim();
    if (RegExp(r'[A-Za-z]{2,}').allMatches(title).length < 2 ||
        RegExp(
          r'^(?:student|academic|school|semester|printed|total|generated|certificate|time|room|professor|instructor)\b',
          caseSensitive: false,
        ).hasMatch(title)) {
      continue;
    }
    final remainder = line.substring(cutoff);
    final room =
        _roomLabel.firstMatch(remainder)?.group(1)?.trim() ??
        _roomCode.firstMatch(remainder)?.group(0)?.trim() ??
        '';
    final professor = _professor.firstMatch(remainder)?.group(1)?.trim();
    _addDeclaredMeeting(
      {
        'subject': title,
        'day': day.group(0)!,
        'time': range.group(0)!,
        'room': room,
        if (professor != null) 'professor': professor,
      },
      sessions,
      warnings,
    );
  }
  return sessions.isEmpty ? null : _declaredResult(text, sessions, warnings);
}
