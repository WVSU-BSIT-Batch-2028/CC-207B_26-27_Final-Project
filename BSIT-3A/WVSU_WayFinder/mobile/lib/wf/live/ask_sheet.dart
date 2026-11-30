import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/guide_client.dart';
import '../core.dart';
import '../ui.dart';
import 'navigation_actions.dart';

const _suggestions = {
  Lang.en: [
    'Where is the Registrar?',
    'Where is QH 1?',
    'Where is CICT Building?',
    'How do I apply for LOA?',
  ],
  Lang.tl: ['Saan ang Registrar?', 'Saan ang QH 1?', 'Saan ang CICT Building?', 'Paano mag-apply ng LOA?'],
  Lang.hil: [
    'Diin ang Registrar?',
    'Diin ang QH 1?',
    'Diin ang CICT Building?',
    'Ano ang kinahanglanon para sa LOA?',
  ],
};
const _processLabels = {
  Lang.en: ('View Full Procedure', 'Source'),
  Lang.tl: ('Tingnan ang Buong Proseso', 'Pinagmulan'),
  Lang.hil: ('Tan-awa ang Bug-os nga Proseso', 'Ginkuhaan'),
};

String? guideDestination(Citation citation, WFData data) {
  final id = citation.id;
  if (citation.type == 'faculty') return '/directory/faculty/${enc(id)}';
  if (citation.type == 'process') {
    return const ['proc-transcript', 'transcript'].contains(id)
        ? '/directory/process/transcript'
        : null;
  }
  final room = (data.catalog.data['rooms'] as List)
      .where((row) => row['id'] == id)
      .firstOrNull;
  if (room != null) {
    final building = (data.catalog.data['buildings'] as List)
        .where((row) => row['id'] == room['building_id'])
        .firstOrNull;
    if (building != null) {
      return '/map/place/${enc(building['app'] as String)}?room=${enc(id)}';
    }
  }
  final place = data.places.entries
      .where(
        (entry) => entry.value['dbId'] == id && entry.value['shape'] != null,
      )
      .firstOrNull;
  return place == null ? null : '/map/place/${enc(place.key)}';
}

String _failureMessage(GuideUnavailable error) => switch (error.reason) {
  'rate-limited' =>
    'The AI Guide is busy or has reached its usage limit. Please wait before trying again.',
  'timeout' => 'The AI Guide took too long to respond.',
  'private-question' =>
    'Remove email addresses and personal details, then try again.',
  'bad-response' =>
    'The AI Guide returned a response that couldn’t be verified.',
  _ =>
    'The AI Guide couldn’t load an answer. You can retry or browse the directory.',
};

class LiveAskSheet extends StatefulWidget {
  const LiveAskSheet({
    super.key,
    required this.askGuide,
    required this.data,
    required this.openPage,
    this.useLocation,
    this.conversation,
    this.selectedStart,
  });

  final AskGuide? askGuide;
  final WFData data;
  final ValueChanged<String> openPage;
  final ValueChanged<String>? useLocation;
  final LiveGuideConversation? conversation;
  final Start? selectedStart;

  @override
  State<LiveAskSheet> createState() => _LiveAskSheetState();
}

class _Turn {
  _Turn(this.question, this.language, this.context, this.label);
  final String question;
  final String? label;
  final Lang language;
  final Map<String, dynamic>? context;
  GuideAnswer? answer;
  GuideUnavailable? error;
}

class LiveGuideConversation {
  final _turns = <_Turn>[];
  Lang _language = Lang.auto;
}

class _LiveAskSheetState extends State<LiveAskSheet> {
  final _input = TextEditingController();
  final _history = ScrollController();
  late final _conversation = widget.conversation ?? LiveGuideConversation();
  List<_Turn> get _turns => _conversation._turns;
  Lang get _language => _conversation._language;
  set _language(Lang value) => _conversation._language = value;
  Object? _attempt;
  Timer? _cooldown;

  @override
  void dispose() {
    _turns.removeWhere((turn) => turn.answer == null && turn.error == null);
    _input.dispose();
    _history.dispose();
    _cooldown?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    if (_turns.isNotEmpty) _scrollToLatest();
  }

  void _setCooldown(int seconds) {
    _cooldown?.cancel();
    _cooldown = seconds > 0
        ? Timer(
            Duration(seconds: seconds),
            () => setState(() => _cooldown = null),
          )
        : null;
  }

  void _scrollToLatest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _history.hasClients) {
        _history.jumpTo(_history.position.maxScrollExtent);
      }
    });
  }

  void _reset() {
    setState(() {
      _attempt = null;
      _turns.clear();
      _input.clear();
    });
    _scrollToLatest();
  }

  Future<void> _ask(String input, {_Turn? retry, String? label}) async {
    final askGuide = widget.askGuide;
    final question = input.trim();
    if (askGuide == null ||
        question.isEmpty ||
        question.length > guideQuestionLimit ||
        _attempt != null ||
        (_cooldown != null &&
            (retry != null || _turns.lastOrNull?.error != null))) {
      return;
    }
    final turn =
        retry ??
        _Turn(
          question,
          _language,
          _turns.reversed
              .where((entry) => entry.answer != null)
              .firstOrNull
              ?.answer
              ?.context,
          label,
        );
    final attempt = Object();
    setState(() {
      _attempt = attempt;
      turn.answer = null;
      turn.error = null;
      if (retry == null) {
        _turns.add(turn);
        _input.clear();
      }
    });
    _scrollToLatest();
    try {
      final answer = await askGuide(
        question,
        turn.language,
        context: turn.context,
      );
      if (mounted && identical(_attempt, attempt)) {
        setState(() {
          turn.answer = answer;
          if (answer.retryAfter > 0) _setCooldown(answer.retryAfter);
        });
      }
    } catch (reason) {
      if (!mounted || !identical(_attempt, attempt)) return;
      final error = reason is GuideUnavailable
          ? reason
          : GuideUnavailable('network');
      setState(() {
        turn.error = error;
        if (error.retryAfter > 0) _setCooldown(error.retryAfter);
      });
    } finally {
      if (mounted && identical(_attempt, attempt)) {
        setState(() => _attempt = null);
        _scrollToLatest();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final waiting = _cooldown != null;
    final loading = _attempt != null;
    final connected = widget.askGuide != null;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: LayoutBuilder(
        builder: (context, constraints) => SizedBox(
          height: (constraints.maxHeight - 12).clamp(0, 740).toDouble(),
          child: ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
            child: ColoredBox(
              color: C.cream,
              child: SafeArea(
                top: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _header(),
                    if (connected) _languageBar(loading),
                    Expanded(
                      child: DecoratedBox(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [C.cream, C.sand],
                          ),
                        ),
                        child: Scrollbar(
                          controller: _history,
                          child: SingleChildScrollView(
                            key: const ValueKey('live-chat-history'),
                            controller: _history,
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (!connected)
                                  Semantics(
                                    liveRegion: true,
                                    child: const Text(
                                      'The AI Guide requires a Supabase connection.',
                                      style: T.body,
                                    ),
                                  )
                                else if (_turns.isEmpty)
                                  _emptyConversation(),
                                for (final turn in _turns)
                                  ..._messages(turn, loading, waiting),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (connected)
                      _composer(
                        loading ||
                            (waiting && _turns.lastOrNull?.error != null),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    decoration: const BoxDecoration(
      color: C.navy,
      border: Border(bottom: BorderSide(color: C.gold, width: 2)),
    ),
    child: Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: C.gold,
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(Ic.ask, color: C.navy, size: 20),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Semantics(
            header: true,
            child: const Text(
              'Ask WayFinder',
              style: TextStyle(
                fontFamily: T.display,
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
        ),
        if (_turns.isNotEmpty)
          IconBtn(
            Ic.plus,
            label: 'New conversation',
            color: Colors.white,
            onTap: _reset,
          ),
        IconBtn(
          Ic.close,
          label: 'Close',
          color: Colors.white,
          onTap: () => Navigator.of(context).pop(),
        ),
      ],
    ),
  );

  Widget _languageBar(bool loading) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14),
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: C.line)),
    ),
    child: Row(
      children: [
        const Expanded(child: Text('Answer language', style: T.label)),
        Semantics(
          label: 'Answer language',
          child: DropdownButton<Lang>(
            value: _language,
            style: T.small.copyWith(color: C.navy, fontWeight: FontWeight.w700),
            underline: const SizedBox.shrink(),
            onChanged: loading
                ? null
                : (language) {
                    if (language != null) setState(() => _language = language);
                  },
            items: const [
              DropdownMenuItem(value: Lang.auto, child: Text('Automatic')),
              DropdownMenuItem(value: Lang.en, child: Text('English')),
              DropdownMenuItem(value: Lang.tl, child: Text('Filipino')),
              DropdownMenuItem(value: Lang.hil, child: Text('Hiligaynon')),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _emptyConversation() {
    final suggestions =
        _suggestions[_language == Lang.auto ? Lang.en : _language]!;
    const icons = [Ic.pin, Ic.map, Ic.bldg, Ic.list];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('What can I help you find?', style: T.h2),
        const SizedBox(height: 6),
        const Text(
          'Ask about public campus information. Keep personal details out of your question.',
          style: T.small,
        ),
        const SizedBox(height: 14),
        for (final (index, question) in suggestions.indexed)
          _card(
            icon: icons[index],
            title: question,
            onTap: () => _ask(question),
          ),
      ],
    );
  }

  Widget _composer(bool blocked) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: C.line)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: TextField(
            controller: _input,
            minLines: 1,
            maxLines: 3,
            maxLength: guideQuestionLimit,
            textInputAction: TextInputAction.send,
            onEditingComplete: () {},
            onSubmitted: _ask,
            style: T.body,
            decoration: fieldDeco(
              'Ask about campus…',
            ).copyWith(counterText: '', labelText: 'Campus question'),
          ),
        ),
        const SizedBox(width: 8),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _input,
          builder: (context, value, _) => IconButton.filled(
            tooltip: 'Send',
            onPressed: blocked || value.text.trim().isEmpty
                ? null
                : () => _ask(value.text),
            style: IconButton.styleFrom(
              minimumSize: const Size(48, 48),
              backgroundColor: C.gold,
              foregroundColor: C.navy,
              disabledBackgroundColor: C.sand,
              disabledForegroundColor: C.muted,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(13),
              ),
            ),
            icon: const Icon(Ic.arrow),
          ),
        ),
      ],
    ),
  );
  List<Widget> _messages(_Turn turn, bool loading, bool waiting) {
    final answer = turn.answer;
    final error = turn.error;
    final navigation = answer?.navigation;
    final clarification = answer?.clarification;
    final process = answer?.process;
    final processChoices = answer?.processChoices ?? const <ProcessChoice>[];
    final processSource = process == null ? null : answer?.citations
        .where((citation) => citation.type == 'process' && citation.id == process.id).firstOrNull;
    final showProcess = processSource != null && clarification == null &&
        navigation?.destination.kind != CampusRefKind.map && answer?.citations.firstOrNull == processSource;
    final links = navigation == null ? null : navigationLinks(navigation, widget.data, widget.selectedStart);
    final showCard = links != null && links.isNotEmpty;
    final destinationRef = navigation?.destination;
    final source = showCard && destinationRef?.kind == CampusRefKind.place
        ? answer?.citations.where((citation) => citation.type == 'place' && citation.id == destinationRef?.id).firstOrNull
        : null;
    final sources = answer?.citations.where((citation) => citation != source && citation != processSource &&
      !(citation.type == 'process' && processChoices.any((choice) => choice.id == citation.id))).toList() ?? const <Citation>[];
    return [
      const SizedBox(height: 12),
      Align(
        alignment: Alignment.centerRight,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          margin: const EdgeInsets.only(left: 30),
          decoration: const BoxDecoration(
            color: C.navy2,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(16),
              topRight: Radius.circular(16),
              bottomLeft: Radius.circular(16),
              bottomRight: Radius.circular(4),
            ),
          ),
          child: Semantics(
            label: 'You',
            child: Text(
              turn.label ?? turn.question,
              style: T.body.copyWith(color: Colors.white),
            ),
          ),
        ),
      ),
      const SizedBox(height: 12),
      if (answer == null && error == null)
        _reply([
          Semantics(
            liveRegion: true,
            child: Row(
              children: [
                ExcludeSemantics(
                  child: MediaQuery.disableAnimationsOf(context)
                      ? const Icon(Ic.ask, size: 18, color: C.navy)
                      : const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: C.navy2,
                          ),
                        ),
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Checking verified campus records…',
                    style: T.body,
                  ),
                ),
              ],
            ),
          ),
        ]),
      if (error != null)
        _reply([
          Semantics(
            liveRegion: true,
            child: Row(
              children: [
                const Icon(Ic.alert, color: C.warn, size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text(_failureMessage(error), style: T.body)),
              ],
            ),
          ),
          if (error.reason != 'private-question') ...[
            const SizedBox(height: 10),
            _retry(
              waiting ? 'Retry after the cooldown' : 'Retry',
              loading || waiting
                  ? null
                  : () => _ask(turn.question, retry: turn),
            ),
          ],
        ], warning: true),
      if (answer != null)
        _reply([
          if ((!showCard || !answer.grounded || answer.fallbackReason != null) && clarification == null && processSource == null && processChoices.isEmpty) ...[
            _answerState(answer),
            const SizedBox(height: 8),
          ],
          if (showProcess && process != null)
            _processCard(process, processSource, answer)
          else Semantics(
            liveRegion: true,
            child: Text(clarification == null && processChoices.isEmpty ? answer.answer : answer.answer.split('\n').first, style: T.body),
          ),
          const SizedBox(height: 12),
          if (processChoices.isNotEmpty)
            Wrap(spacing: 6, runSpacing: 4, children: [
              for (final (index, option) in processChoices.indexed)
                Btn(option.label, kind: BK.outline, small: true,
                  onTap: loading || waiting || turn != _turns.lastOrNull ? null
                      : () => _ask('${index + 1}', label: option.label)),
            ]),
          if (clarification != null)
            Wrap(spacing: 6, runSpacing: 4, children: [
              for (final (index, option) in clarification.options.indexed)
                Btn(displayCampusLabel(option.label), kind: BK.outline, small: true,
                  onTap: loading || waiting || turn != _turns.lastOrNull ? null
                      : () => _ask('${index + 1}', label: displayCampusLabel(option.label))),
            ]),
          if (showCard)
            _navigation(navigation!, links, answer.language ?? turn.language, verified: source != null),
          if (sources.isNotEmpty) ...[
            const Text('Verified sources', style: T.label),
            const SizedBox(height: 5),
            for (final citation in sources)
              _source(citation, answer.language ?? turn.language),
          ] else if (!answer.grounded && navigation == null && clarification == null)
            _retry('Browse the directory', () => widget.openPage('/directory')),
          if (answer.fallbackReason != null) ...[
            const SizedBox(height: 5),
            _retry(
              waiting ? 'Retry after the cooldown' : 'Retry AI answer',
              loading || waiting
                  ? null
                  : () => _ask(turn.question, retry: turn),
            ),
          ],
        ]),
      const SizedBox(height: 10),
    ];
  }

  Widget _reply(List<Widget> children, {bool warning = false}) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: C.paper,
      border: Border.all(color: warning ? C.goldLine : C.line),
      borderRadius: const BorderRadius.only(
        topLeft: Radius.circular(16),
        topRight: Radius.circular(16),
        bottomRight: Radius.circular(16),
        bottomLeft: Radius.circular(4),
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    ),
  );

  Widget _retry(String label, VoidCallback? onPressed) => OutlinedButton(
    onPressed: onPressed,
    style: OutlinedButton.styleFrom(
      minimumSize: const Size(44, 44),
      foregroundColor: C.navy,
      side: const BorderSide(color: C.line2),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    child: Text(label, textAlign: TextAlign.center),
  );

  Widget _answerState(GuideAnswer answer) {
    final (label, icon, ink, background) = !answer.grounded
        ? answer.navigation?.destination.kind == CampusRefKind.map
          ? ('Campus map location', Ic.pin, C.navy, C.sand)
          : ('Insufficient evidence', Ic.info, C.warn, C.warnSoft)
        : switch (answer.answerMode) {
            'ai' => ('AI-assisted answer', Ic.ask, C.navy, C.goldSoft),
            'records' => (
              answer.fallbackReason == null
                  ? 'Verified records only'
                  : 'AI unavailable · Verified records only',
              Ic.check,
              C.navy,
              C.sand,
            ),
            _ => ('Verified answer', Ic.check, C.navy, C.sand),
          };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: ink),
          const SizedBox(width: 6),
          Flexible(
            child: Text(label, style: T.label.copyWith(color: ink)),
          ),
        ],
      ),
    );
  }

  Widget _processCard(GuideProcess process, Citation citation, GuideAnswer answer) {
    final labels = _processLabels[answer.language] ?? _processLabels[Lang.en]!;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: C.blueSoft, borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(citation.label, style: T.h3),
        const SizedBox(height: 6),
        Semantics(liveRegion: true, child: Text(answer.answer, style: T.body)),
        const SizedBox(height: 10),
        Btn(labels.$1, small: true, onTap: () => widget.openPage('/directory/process/${enc(process.id)}?verified=1')),
        const SizedBox(height: 8),
        Text('${labels.$2} · ${process.source}', style: T.small),
      ]),
    );
  }

  Widget _navigation(GuideNavigation navigation, List<({NavigationAction action, String to})> links, Lang language, {required bool verified}) {
    final labels = navigationLabels[language] ?? navigationLabels[Lang.en]!;
    final (floor, from, current, notice, source) = switch (language) {
      Lang.tl => ('Palapag', 'Mula sa', 'Lokasyon mo', 'Kumpirmahin sa campus ang tinatayang daanan.', 'Beripikadong tala ng campus'),
      Lang.hil => ('Andana', 'Halin sa', 'Imo lokasyon', 'Kumpirmaha sa campus ang ginabulubanta nga alagyan.', 'Napamatud-an nga rekord sang campus'),
      _ => ('Floor', 'From', 'Your location', 'Check estimated access on campus.', 'Verified campus record'),
    };
    final details = [
      if (navigation.buildingLabel != null && navigation.buildingLabel != navigation.destinationLabel) displayCampusLabel(navigation.buildingLabel!),
      if (navigation.roomCode != null && navigation.roomCode!.replaceAll(' ', '') != navigation.destinationLabel.replaceAll(' ', '')) navigation.roomCode!,
      if (navigation.floor != null) '$floor ${navigation.floor}',
    ].join(' · ');
    final originLabel = switch (navigation.origin?.kind) {
      CampusRefKind.current => current,
      CampusRefKind.selected => widget.selectedStart?.label,
      _ => navigation.originLabel,
    };
    final primary = links.where((link) => link.action == NavigationAction.directions || link.action == NavigationAction.choose_start).firstOrNull ?? links.first;
    void open(({NavigationAction action, String to}) link) =>
        (link.action == NavigationAction.current_location ? widget.useLocation ?? widget.openPage : widget.openPage)(link.to);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(color: C.cream, border: Border.all(color: C.goldLine), borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(displayCampusLabel(navigation.destinationLabel), style: T.h3),
        if (details.isNotEmpty) Text(details, style: T.small),
        if (originLabel != null) Text('$from ${displayCampusLabel(originLabel)}', style: T.small),
        const SizedBox(height: 4),
        Btn(labels[primary.action]!, small: true, onTap: () => open(primary)),
        Wrap(spacing: 8, children: [
          for (final link in links)
            if (link != primary)
              TextButton(
                style: TextButton.styleFrom(foregroundColor: C.navy, minimumSize: const Size(44, 44), padding: const EdgeInsets.symmetric(horizontal: 4)),
                onPressed: () => open(link),
                child: Text(labels[link.action]!, style: T.small.copyWith(decoration: TextDecoration.underline)),
              ),
        ]),
        Text(notice, style: T.small),
        if (verified) Text(source, style: T.small),
      ]),
    );
  }

  Widget _source(Citation citation, Lang language) {
    final to = guideDestination(citation, widget.data);
    final (icon, kind) = switch (citation.type) {
      'faculty' => (Ic.user, 'Faculty profile'),
      'process' => (Ic.list, 'University process'),
      _ => (Ic.pin, 'Campus location'),
    };
    final floorLabel = switch (language) {
      Lang.tl => 'Palapag',
      Lang.hil => 'Andana',
      _ => 'Floor',
    };
    final details = [
      if (citation.location != null) citation.location!,
      if (citation.floor != null) '$floorLabel ${citation.floor}',
    ].join(' · ');
    return _card(
      icon: icon,
      title: displayCampusLabel(citation.label),
      kind: kind,
      details: details,
      onTap: to == null ? null : () => widget.openPage(to),
    );
  }

  Widget _card({
    required IconData icon,
    required String title,
    String? kind,
    String details = '',
    VoidCallback? onTap,
  }) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(11),
      side: const BorderSide(color: C.line),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Material(
        color: kind == null ? C.paper : C.cream,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: C.goldSoft,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, size: 17, color: C.navy),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (kind != null) Text(kind, style: T.label),
                      Text(title, style: T.h3),
                      if (details.isNotEmpty) Text(details, style: T.small),
                    ],
                  ),
                ),
                if (onTap != null) const Icon(Ic.chev, size: 19, color: C.navy),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
