import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/guide_client.dart';
import '../core.dart';
import '../ui.dart';

const _suggestions = {
  Lang.en: ['Where is the Registrar?', 'Where is QH 1?', 'How do I request a transcript?'],
  Lang.tl: ['Saan ang Registrar?', 'Saan ang QH 1?', 'Paano ako hihingi ng transcript?'],
  Lang.hil: ['Diin ang Registrar?', 'Diin ang QH 1?', 'Paano ako makapangayo sang transcript?'],
};

String? guideDestination(Citation citation, WFData data) {
  final id = citation.id;
  if (citation.type == 'faculty') return '/directory/faculty/${enc(id)}';
  if (citation.type == 'process') {
    return const ['proc-transcript', 'transcript'].contains(id) ? '/directory/process/transcript' : null;
  }
  final room = (data.catalog.data['rooms'] as List).where((row) => row['id'] == id).firstOrNull;
  if (room != null) {
    final building = (data.catalog.data['buildings'] as List)
        .where((row) => row['id'] == room['building_id']).firstOrNull;
    if (building != null) return '/map/place/${enc(building['app'] as String)}?room=${enc(id)}';
  }
  final place = data.places.entries
      .where((entry) => entry.value['dbId'] == id && entry.value['shape'] != null).firstOrNull;
  return place == null ? null : '/map/place/${enc(place.key)}';
}

String _failureMessage(GuideUnavailable error) => switch (error.reason) {
  'rate-limited' => 'The AI Guide is busy or has reached its usage limit. Please wait before trying again.',
  'timeout' => 'The AI Guide took too long to respond.',
  'private-question' => 'Remove email addresses and personal details, then try again.',
  'bad-response' => 'The AI Guide returned a response that couldn’t be verified.',
  _ => 'The AI Guide couldn’t load an answer. You can retry or browse the directory.',
};

class LiveAskSheet extends StatefulWidget {
  const LiveAskSheet({super.key, required this.askGuide, required this.data, required this.openPage});

  final AskGuide? askGuide;
  final WFData data;
  final ValueChanged<String> openPage;

  @override
  State<LiveAskSheet> createState() => _LiveAskSheetState();
}

class _LiveAskSheetState extends State<LiveAskSheet> {
  final _input = TextEditingController();
  Lang _language = Lang.auto;
  String _question = '';
  bool _loading = false;
  Timer? _cooldown;
  GuideAnswer? _answer;
  GuideUnavailable? _error;

  @override
  void dispose() {
    _input.dispose();
    _cooldown?.cancel();
    super.dispose();
  }

  void _setCooldown(int seconds) {
    _cooldown?.cancel();
    _cooldown = seconds > 0 ? Timer(Duration(seconds: seconds), () => setState(() => _cooldown = null)) : null;
  }

  Future<void> _ask(String input, {bool retry = false}) async {
    final askGuide = widget.askGuide;
    final question = input.trim();
    if (askGuide == null || question.isEmpty || question.length > guideQuestionLimit ||
        _loading || (_cooldown != null && (retry || _error != null))) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _question = question;
      _loading = true;
      _answer = null;
      _error = null;
      _setCooldown(0);
    });
    try {
      final answer = await askGuide(question, _language);
      if (mounted) {
        setState(() {
          _answer = answer;
          _setCooldown(answer.retryAfter);
        });
      }
    } catch (reason) {
      if (!mounted) return;
      final error = reason is GuideUnavailable ? reason : GuideUnavailable('network');
      setState(() {
        _error = error;
        _setCooldown(error.retryAfter);
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final answer = _answer;
    final error = _error;
    final waiting = _cooldown != null;
    return SafeArea(top: false, child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 10, 20, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Grab(),
          Row(children: [
            Container(
              width: 40, height: 40,
              decoration: const BoxDecoration(color: C.navy, shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: C.gold, spreadRadius: 2)]),
              child: const Icon(Ic.ask, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 10),
            const Expanded(child: Text('Ask WayFinder', style: T.h2)),
            IconBtn(Ic.close, label: 'Close', onTap: () => Navigator.of(context).pop()),
          ]),
          const SizedBox(height: 8),
          if (widget.askGuide == null)
            const Text('The AI Guide requires a Supabase connection.', style: T.body)
          else ...[
            const Text('Ask about public campus information. Keep personal details out of your question.', style: T.small),
            Row(children: [
              const Expanded(child: Text('Answer language', style: T.label)),
              DropdownButton<Lang>(
                value: _language,
                onChanged: _loading ? null : (language) { if (language != null) setState(() => _language = language); },
                items: const [
                  DropdownMenuItem(value: Lang.auto, child: Text('Automatic')),
                  DropdownMenuItem(value: Lang.en, child: Text('English')),
                  DropdownMenuItem(value: Lang.tl, child: Text('Filipino')),
                  DropdownMenuItem(value: Lang.hil, child: Text('Hiligaynon')),
                ],
              ),
            ]),
            if (_question.isEmpty)
              for (final suggestion in _suggestions[_language == Lang.auto ? Lang.en : _language]!)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Btn(suggestion, kind: BK.outline, onTap: () => _ask(suggestion)),
                ),
            TextField(
              controller: _input,
              maxLength: guideQuestionLimit,
              textInputAction: TextInputAction.send,
              onSubmitted: _ask,
              decoration: fieldDeco('Ask about a place, faculty member or process',
                suffix: IconBtn(Ic.arrow, label: 'Send', onTap: _loading || (waiting && error != null) ? null : () => _ask(_input.text))),
            ),
          ],
          if (_question.isNotEmpty) ...[
            const SizedBox(height: 12),
            Align(alignment: Alignment.centerRight, child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(color: C.navy2, borderRadius: BorderRadius.circular(20)),
              child: Text(_question, style: const TextStyle(color: Colors.white, fontSize: 16)),
            )),
            const SizedBox(height: 12),
          ],
          if (_loading)
            Semantics(liveRegion: true, child: const Text('Checking verified campus records…', style: T.body)),
          if (error != null) CardBox(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Semantics(liveRegion: true, child: Text(_failureMessage(error), style: T.body)),
            if (error.reason != 'private-question') ...[
              const SizedBox(height: 10),
              if (waiting) const Text('Retry after the cooldown', style: T.small)
              else Btn('Retry', kind: BK.outline, onTap: () => _ask(_question)),
            ],
          ])),
          if (answer != null) CardBox(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (answer.answerMode == 'ai') const Text('AI-assisted answer', style: T.small),
            if (answer.answerMode == 'records') Text(
              answer.fallbackReason == null ? 'Verified records only' : 'AI unavailable · Verified records only',
              style: T.small,
            ),
            Semantics(liveRegion: true, child: Text(answer.answer, style: T.body)),
            const SizedBox(height: 12),
            if (answer.grounded) ...[
              const Text('Verified sources', style: T.label),
              for (final citation in answer.citations) _source(citation),
            ] else LinkBtn('Browse the directory', onTap: () => widget.openPage('/directory')),
            if (answer.fallbackReason != null) ...[
              const SizedBox(height: 10),
              if (waiting) const Text('Retry after the cooldown', style: T.small)
              else Btn('Retry AI answer', kind: BK.outline, onTap: () => _ask(_question, retry: true)),
            ],
          ])),
        ],
      ),
    ));
  }

  Widget _source(Citation citation) {
    final to = guideDestination(citation, widget.data);
    return to == null ? Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(citation.label, style: T.body))
        : LinkBtn(citation.label, onTap: () => widget.openPage(to));
  }
}
