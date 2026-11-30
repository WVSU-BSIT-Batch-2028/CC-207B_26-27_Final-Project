import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/config.dart';

enum Lang { en, tl, hil, auto }
typedef AskGuide = Future<GuideAnswer> Function(String question, Lang language, {Map<String, dynamic>? context});
const guideQuestionLimit = 500;

class Citation {
  const Citation(this.type, this.id, this.label, {this.location, this.floor});
  final String type, id, label; // type: place | process | faculty
  final String? location;
  final int? floor;
}

enum NavigationAction { details, choose_start, directions, current_location, floor_plan, change_start }
enum CampusRefKind { place, map, current, selected }

const _mapIds = {'main-gate', 'outline-entrancesecondgate', 'outline-entrancebackgate'};
final _campusId = RegExp(r'^[a-zA-Z0-9_-]{1,250}$');
bool _isCampusId(Object? value) => value is String && _campusId.hasMatch(value);
bool _isLabel(Object? value) => value is String && value.trim().isNotEmpty && value.length <= 250;
bool _isStepPosition(Object? value) => value is int && value > 0 && value <= 2147483647;

String displayCampusLabel(String label) => label == label.toUpperCase()
    ? label.replaceAllMapped(RegExp(r'\b[A-Z]{4,}\b'), (match) {
        final word = match[0]!;
        return const {'CICT', 'WVSU', 'PESCAR', 'ROTC', 'CHED', 'NSTP', 'SASO'}.contains(word)
            ? word : word[0] + word.substring(1).toLowerCase();
      })
    : label;

class CampusRef {
  const CampusRef(this.kind, this.id);
  final CampusRefKind kind;
  final String? id;
  Map<String, String> toJson() => {'kind': kind.name, if (id != null) 'id': id!};

  static CampusRef? read(Object? value, {bool allowLocal = false}) {
    if (value is! Map) return null;
    if (allowLocal && value.length == 1) {
      if (value['kind'] == 'current') return const CampusRef(CampusRefKind.current, null);
      if (value['kind'] == 'selected') return const CampusRef(CampusRefKind.selected, null);
    }
    final id = value['id'];
    if (value.length != 2 || !_isCampusId(id)) return null;
    return switch (value['kind']) {
      'place' => CampusRef(CampusRefKind.place, id as String),
      'map' when _mapIds.contains(id) => CampusRef(CampusRefKind.map, id as String),
      _ => null,
    };
  }
}

class GuideNavigation {
  const GuideNavigation({required this.destination, required this.destinationLabel, required this.actions,
    this.origin, this.originLabel, this.originBuildingId, this.buildingId, this.buildingLabel,
    this.indoorKind, this.roomCode, this.floor});
  final CampusRef destination;
  final CampusRef? origin;
  final String destinationLabel;
  final String? originLabel, originBuildingId, buildingId, buildingLabel, indoorKind, roomCode;
  final int? floor;
  final List<NavigationAction> actions;

  static GuideNavigation? read(Object? value) {
    if (value is! Map || value['version'] != 1 || !_isLabel(value['destinationLabel']) ||
        !value.keys.every(const {'version', 'destination', 'destinationLabel', 'origin', 'originLabel',
          'originBuildingId', 'buildingId', 'buildingLabel', 'indoorKind', 'roomCode', 'floor', 'actions'}.contains)) return null;
    final destination = CampusRef.read(value['destination']);
    final origin = CampusRef.read(value['origin'], allowLocal: true);
    final names = value['actions'];
    if (destination == null || (value.containsKey('origin') && origin == null) ||
        (origin?.id != null && !_isLabel(value['originLabel'])) ||
        (value.containsKey('originBuildingId') && (origin?.kind != CampusRefKind.place || !_isCampusId(value['originBuildingId']))) ||
        (value.containsKey('buildingId') && !_isCampusId(value['buildingId'])) ||
        (value.containsKey('indoorKind') && (destination.kind != CampusRefKind.place || value['buildingId'] == null ||
          !const {'room', 'office'}.contains(value['indoorKind']))) ||
        ['originLabel', 'buildingLabel', 'roomCode'].any((key) => value.containsKey(key) && !_isLabel(value[key])) ||
        (value.containsKey('floor') && value['floor'] is! int) || names is! List ||
        names.isEmpty || names.length > NavigationAction.values.length || names.toSet().length != names.length) return null;
    final actions = NavigationAction.values.where((action) => names.contains(action.name)).toList();
    if (actions.length != names.length ||
        (actions.contains(NavigationAction.directions) && (origin == null || origin.kind == CampusRefKind.current))) return null;
    return GuideNavigation(destination: destination, destinationLabel: value['destinationLabel'] as String,
      actions: names.map((name) => NavigationAction.values.byName(name as String)).toList(),
      origin: origin, originLabel: value['originLabel'] as String?, originBuildingId: value['originBuildingId'] as String?,
      buildingId: value['buildingId'] as String?, buildingLabel: value['buildingLabel'] as String?,
      indoorKind: value['indoorKind'] as String?, roomCode: value['roomCode'] as String?, floor: value['floor'] as int?);
  }
}

enum ClarificationTarget { origin, destination }

class GuideClarification {
  const GuideClarification(this.target, this.options, {this.destination, this.origin});
  final ClarificationTarget target;
  final List<({CampusRef ref, String label})> options;
  final CampusRef? destination, origin;

  Map<String, dynamic> toContext() => {
    'target': target.name,
    'candidates': [for (final option in options) option.ref.toJson()],
    if (destination != null) 'destination': destination!.toJson(),
    if (origin != null) 'origin': origin!.toJson(),
  };

  static GuideClarification? read(Object? value) {
    if (value is! Map || value['version'] != 1) return null;
    final target = switch (value['target']) {
      'origin' => ClarificationTarget.origin,
      'destination' => ClarificationTarget.destination,
      _ => null,
    };
    if (target == null || !value.keys.every({
      'version', 'target', 'options', if (target == ClarificationTarget.origin) 'destination' else 'origin',
    }.contains)) return null;
    final destination = CampusRef.read(value['destination']);
    final origin = CampusRef.read(value['origin'], allowLocal: true);
    if (target == ClarificationTarget.origin && destination == null || value.containsKey('origin') && origin == null) return null;
    final raw = value['options'];
    if (raw is! List || raw.length < 2 || raw.length > 3) return null;
    final options = <({CampusRef ref, String label})>[];
    for (final option in raw) {
      if (option is! Map || option.length != 2 || !_isLabel(option['label'])) return null;
      final ref = CampusRef.read(option['ref']);
      if (ref == null || options.any((entry) => entry.ref.kind == ref.kind && entry.ref.id == ref.id)) return null;
      options.add((ref: ref, label: option['label'] as String));
    }
    return GuideClarification(target, options, destination: destination, origin: origin);
  }
}

class GuideProcess {
  const GuideProcess(this.id, this.source, {this.step});
  final String id, source;
  final int? step;

  static GuideProcess? read(Object? value) {
    if (value is! Map || value['version'] != 1 || !_isCampusId(value['id']) ||
        !value.keys.every(const {'version', 'id', 'source', 'step'}.contains) ||
        (value.containsKey('step') && !_isStepPosition(value['step']))) {
      return null;
    }
    final source = value['source'];
    if (source is! String || source.trim().isEmpty || source.length > 1000) return null;
    return GuideProcess(value['id'] as String, source, step: value['step'] as int?);
  }
}

typedef ProcessChoice = ({String id, String label});

List<ProcessChoice> _readProcessChoices(Object? raw, Object? refs, List<Citation> citations) {
  if (raw is! List || refs is! List || raw.length != refs.length || raw.length < 2 || raw.length > 3) return const [];
  final choices = <ProcessChoice>[];
  for (final (index, item) in raw.indexed) {
    final ref = refs[index];
    if (item is! Map || item.length != 2 || !_isCampusId(item['id']) || !_isLabel(item['label']) ||
        ref is! Map || ref['type'] != 'process' || ref['id'] != item['id'] ||
        choices.any((choice) => choice.id == item['id']) ||
        !citations.any((cite) => cite.type == 'process' && cite.id == item['id'] && cite.label == item['label'])) {
      return const [];
    }
    choices.add((id: item['id'] as String, label: item['label'] as String));
  }
  return choices;
}

class GuideAnswer {
  const GuideAnswer(this.answer, this.citations, this.grounded, {
    this.language, this.answerMode, this.fallbackReason, this.retryAfter = 0, this.context, this.navigation, this.clarification,
    this.process, this.processChoices = const [],
  });
  final String answer;
  final List<Citation> citations;
  final bool grounded;
  final Lang? language;
  final String? answerMode, fallbackReason;
  final int retryAfter;
  final Map<String, dynamic>? context;
  final GuideNavigation? navigation;
  final GuideClarification? clarification;
  final GuideProcess? process;
  final List<ProcessChoice> processChoices;
}

class GuideUnavailable implements Exception {
  GuideUnavailable(this.reason, {this.retryAfter = 0});
  final String reason;
  final int retryAfter;
}

/// Calls the server-side ai-guide Edge Function. The provider key stays in Supabase function secrets.
class GuideClient {
  GuideClient(this.config, {http.Client? client, this.requireEvidence = false}) : _client = client ?? http.Client();
  final AppConfig config;
  final bool requireEvidence;
  final http.Client _client;

  Future<GuideAnswer> ask(String q, Lang lang, {Map<String, dynamic>? context}) async {
    if (!config.isLive) throw GuideUnavailable('not-configured');
    final base = config.supabaseUrl.replaceAll(RegExp(r'/+$'), '');
    final http.Response res;
    try {
      res = await _client.post(Uri.parse('$base/functions/v1/ai-guide'),
          headers: {'apikey': config.supabasePublishableKey, 'Content-Type': 'application/json'},
          body: jsonEncode({'q': q, if (lang != Lang.auto) 'lang': lang.name,
            if (context != null) 'context': context})).timeout(const Duration(seconds: 45));
    } on TimeoutException {
      throw GuideUnavailable('timeout');
    } catch (_) {
      throw GuideUnavailable('network');
    }
    final retryAfter = (int.tryParse(res.headers['retry-after'] ?? '') ?? 60).clamp(1, 86400);
    if (res.statusCode == 429) throw GuideUnavailable('rate-limited', retryAfter: retryAfter);
    if (res.statusCode == 408 || res.statusCode == 504) throw GuideUnavailable('timeout');
    Object? decoded;
    try { decoded = jsonDecode(utf8.decode(res.bodyBytes)); } on FormatException { /* Handle invalid JSON below. */ }
    if (res.statusCode != 200) {
      if (res.statusCode == 400 && decoded is Map && decoded['error'] == 'private_question') {
        throw GuideUnavailable('private-question');
      }
      throw GuideUnavailable('HTTP ${res.statusCode}');
    }
    if (decoded is! Map<String, dynamic>) throw GuideUnavailable('bad-response');
    final j = decoded;
    final answer = j['answer'];
    final raw = j['citations'];
    final answerLanguage = switch (j['lang']) {
      'en' => Lang.en, 'tl' => Lang.tl, 'hil' => Lang.hil, _ => null,
    };
    if (answer is! String || raw is! List || (requireEvidence && (j['evidenceVersion'] != 1 ||
        answerLanguage == null || (lang != Lang.auto && answerLanguage != lang) ||
        j['grounded'] is! bool || answer.trim().isEmpty))) {
      throw GuideUnavailable('bad-response');
    }
    final cites = <Citation>[
      for (final c in raw)
        if (c is Map && const {'place', 'process', 'faculty'}.contains(c['type']) &&
            c['id'] is String && (c['id'] as String).isNotEmpty &&
            c['label'] is String && (c['label'] as String).isNotEmpty)
          Citation(c['type'] as String, c['id'] as String, c['label'] as String,
            location: c['location'] is String && (c['location'] as String).trim().isNotEmpty &&
                (c['location'] as String).length <= 250 ? (c['location'] as String).trim() : null,
            floor: c['floor'] is int ? c['floor'] as int : null,
          ),
    ];
    final grounded = j['grounded'] == true && cites.isNotEmpty;
    if (requireEvidence && (cites.length != raw.length || cites.length > 3 ||
        j['grounded'] != cites.isNotEmpty)) {
      throw GuideUnavailable('bad-response');
    }
    final mode = j['answerMode'];
    final reason = j['fallbackReason'];
    final fallback = mode == 'records' &&
        const {'provider_timeout', 'provider_unavailable', 'invalid_output', 'rate_limited'}.contains(reason);
    final candidate = GuideNavigation.read(j['navigation']);
    final navigation = candidate != null && (candidate.destination.kind == CampusRefKind.map ||
        grounded && cites.any((cite) => cite.type == 'place' && cite.id == candidate.destination.id)) ? candidate : null;
    final responseContext = j['context'];
    final clarification = GuideClarification.read(j['clarification']);
    final nextContext = responseContext is Map<String, dynamic> ? {
      ...responseContext,
      if (navigation != null) 'navigation': {
        'destination': navigation.destination.toJson(),
        if (navigation.origin case final CampusRef origin)
          'origin': origin.toJson(),
      },
      if (clarification != null) 'clarification': clarification.toContext(),
    } : responseContext;
    final refs = nextContext is Map<String, dynamic> ? nextContext['refs'] : null;
    final navContext = nextContext is Map ? nextContext['navigation'] : null;
    final navRef = navContext is Map ? CampusRef.read(navContext['destination']) : null;
    final validNavContext = navContext is Map && navRef != null &&
        navContext.keys.every(const {'destination', 'origin'}.contains) &&
        (!navContext.containsKey('origin') || CampusRef.read(navContext['origin'], allowLocal: true) != null) &&
        nextContext['intent'] == 'location' && nextContext['choices'] == false &&
        (navRef.kind == CampusRefKind.map || refs is List && refs.any((ref) => ref is Map && ref['type'] == 'place' && ref['id'] == navRef.id));
    bool cited(CampusRef ref) => ref.kind == CampusRefKind.map || refs is List &&
        refs.any((item) => item is Map && item['type'] == 'place' && item['id'] == ref.id);
    final mapClarification = clarification?.destination?.kind == CampusRefKind.map;
    final validClarification = clarification != null && responseContext is Map &&
        responseContext['intent'] == 'location' && responseContext['choices'] == (clarification.target == ClarificationTarget.destination) &&
        (clarification.target == ClarificationTarget.origin ? cited(clarification.destination!) : clarification.options.every((item) => cited(item.ref)));
    final validContext = (grounded || navigation?.destination.kind == CampusRefKind.map || mapClarification) && nextContext is Map<String, dynamic> &&
        nextContext.keys.every(const {'intent', 'choices', 'refs', 'lang', 'navigation', 'clarification'}.contains) &&
        (!nextContext.containsKey('lang') || const {'en', 'tl', 'hil'}.contains(nextContext['lang'])) &&
        const {'lookup', 'location', 'identity', 'requirements', 'procedure'}.contains(nextContext['intent']) &&
        (!nextContext.containsKey('navigation') || validNavContext) &&
        (!nextContext.containsKey('clarification') || validClarification) &&
        nextContext['choices'] is bool && refs is List && (refs.isNotEmpty || validNavContext && navRef.kind == CampusRefKind.map || validClarification && mapClarification) && refs.length <= 3 &&
        refs.every((ref) => ref is Map && ref.length == 2 &&
            cites.any((cite) => cite.id == ref['id'] && cite.type == ref['type']));
    final candidateProcess = GuideProcess.read(j['process']);
    final process = grounded && validContext && !nextContext['choices'] &&
        refs.any((ref) => ref['type'] == 'process' && ref['id'] == candidateProcess?.id) ? candidateProcess : null;
    final processChoices = grounded && validContext && nextContext['choices'] == true ?
        _readProcessChoices(j['processChoices'], refs, cites) : const <ProcessChoice>[];
    return GuideAnswer(answer, grounded ? cites : const [], grounded,
      language: answerLanguage ?? (lang == Lang.auto ? Lang.en : lang),
      answerMode: mode == 'records' || mode == 'ai' ? mode as String : null,
      fallbackReason: fallback ? reason as String : null,
      retryAfter: fallback && reason == 'rate_limited' ? retryAfter : 0,
      context: validContext ? {...nextContext, if (answerLanguage != null) 'lang': answerLanguage.name,
        if (process?.step case final int step) 'processStep': step} : null,
      navigation: navigation,
      clarification: validContext && validClarification ? clarification : null,
      process: process,
      processChoices: processChoices,
    );
  }
}

const _stop = {'the', 'a', 'an', 'is', 'are', 'where', 'what', 'how', 'do', 'does', 'i', 'my', 'to', 'of', 'in', 'on', 'for', 'and', 'or', 'can', 'find', 'get', 'go',
  'saan', 'ang', 'ng', 'sa', 'mga', 'ko', 'ako', 'paano', 'asa', 'diin', 'ano', 'sang', 'paagi', 'ka', 'kag', 'please', 'po'};

/// Same keyword rule as the server (drops EN/TL/HIL question words).
List<String> keywords(String q) =>
    q.toLowerCase().replaceAll(RegExp(r'[^a-z0-9\s]'), ' ').split(RegExp(r'\s+')).where((w) => w.length >= 2 && !_stop.contains(w)).toList();

const guideStrings = {
  // Tagalog and Hiligaynon drafts need review by a native-speaker teammate before release.
  Lang.en: (
    greeting: 'Hi! Where do you need to go or what do you need to process?',
    placeholder: 'Ask about a place, room or process',
    suggestions: ['Where is the Registrar?', 'How do I process my clearance?', 'Where can I request my transcript?', 'Where is CB 203?'],
    noInfo: 'I don’t have verified information on that yet. Try the Directory or Processes.',
    fallback: 'AI answers are unavailable. Here are matching directory and process results:',
    none: 'No matching place, teacher or process was found.',
  ),
  Lang.tl: (
    greeting: 'Kumusta! Saan ka pupunta o ano ang kailangan mong asikasuhin?',
    placeholder: 'Magtanong tungkol sa lugar, silid o proseso',
    suggestions: ['Saan ang Registrar?', 'Paano mag-process ng clearance?', 'Saan puwedeng humingi ng transcript?', 'Saan ang CB 203?'],
    noInfo: 'Wala pa akong beripikadong impormasyon tungkol diyan. Subukan ang Directory o Processes.',
    fallback: 'Hindi available ang AI. Narito ang mga tugmang resulta sa directory at proseso:',
    none: 'Walang nakitang tugmang lugar, guro o proseso.',
  ),
  Lang.hil: (
    greeting: 'Maayong adlaw! Diin ka makadto ukon ano ang kinahanglan mo i-proseso?',
    placeholder: 'Pamangkot parte sa lugar, kwarto ukon proseso',
    suggestions: ['Diin ang Registrar?', 'Paano ko ma-proseso ang clearance?', 'Diin ako makapangayo sang transcript?', 'Diin ang CB 203?'],
    noInfo: 'Wala pa ako sang beripikado nga impormasyon parte sina. Tilawi ang Directory ukon Processes.',
    fallback: 'Indi available ang AI. Ari ang nagakaangay nga resulta sa directory kag proseso:',
    none: 'Wala sang nakita nga nagakaangay nga lugar, maestro ukon proseso.',
  ),
};
