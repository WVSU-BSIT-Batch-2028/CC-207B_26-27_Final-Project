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

class GuideAnswer {
  const GuideAnswer(this.answer, this.citations, this.grounded, {
    this.language, this.answerMode, this.fallbackReason, this.retryAfter = 0, this.context,
  });
  final String answer;
  final List<Citation> citations;
  final bool grounded;
  final Lang? language;
  final String? answerMode, fallbackReason;
  final int retryAfter;
  final Map<String, dynamic>? context;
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
    final nextContext = j['context'];
    final refs = nextContext is Map<String, dynamic> ? nextContext['refs'] : null;
    final validContext = grounded && nextContext is Map<String, dynamic> &&
        nextContext.keys.every(const {'intent', 'choices', 'refs', 'lang'}.contains) &&
        (!nextContext.containsKey('lang') || const {'en', 'tl', 'hil'}.contains(nextContext['lang'])) &&
        const {'lookup', 'location', 'identity', 'requirements', 'procedure'}.contains(nextContext['intent']) &&
        nextContext['choices'] is bool && refs is List && refs.isNotEmpty && refs.length <= 3 &&
        refs.every((ref) => ref is Map && ref.length == 2 &&
            cites.any((cite) => cite.id == ref['id'] && cite.type == ref['type']));
    return GuideAnswer(answer, grounded ? cites : const [], grounded,
      language: answerLanguage ?? (lang == Lang.auto ? Lang.en : lang),
      answerMode: mode == 'records' || mode == 'ai' ? mode as String : null,
      fallbackReason: fallback ? reason as String : null,
      retryAfter: fallback && reason == 'rate_limited' ? retryAfter : 0,
      context: validContext ? {...nextContext, if (answerLanguage != null) 'lang': answerLanguage.name} : null,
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
