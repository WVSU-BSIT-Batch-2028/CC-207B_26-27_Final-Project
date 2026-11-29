import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/config.dart';

enum Lang { en, tl, hil }
typedef AskGuide = Future<GuideAnswer> Function(String question, Lang language);
const guideQuestionLimit = 500;

class Citation {
  const Citation(this.type, this.id, this.label);
  final String type, id, label; // type: place | process | faculty
}

class GuideAnswer {
  const GuideAnswer(this.answer, this.citations, this.grounded);
  final String answer;
  final List<Citation> citations;
  final bool grounded;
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

  Future<GuideAnswer> ask(String q, Lang lang) async {
    if (!config.isLive) throw GuideUnavailable('not-configured');
    final base = config.supabaseUrl.replaceAll(RegExp(r'/+$'), '');
    final http.Response res;
    try {
      res = await _client.post(Uri.parse('$base/functions/v1/ai-guide'),
          headers: {'apikey': config.supabasePublishableKey, 'Content-Type': 'application/json'},
          body: jsonEncode({'q': q, 'lang': lang.name})).timeout(const Duration(seconds: 45));
    } on TimeoutException {
      throw GuideUnavailable('timeout');
    } catch (_) {
      throw GuideUnavailable('network');
    }
    if (res.statusCode == 429) {
      final seconds = int.tryParse(res.headers['retry-after'] ?? '') ?? 60;
      throw GuideUnavailable('rate-limited', retryAfter: seconds.clamp(1, 86400));
    }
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
    if (answer is! String || raw is! List || (requireEvidence && (j['evidenceVersion'] != 1 ||
        j['lang'] != lang.name || j['grounded'] is! bool || answer.trim().isEmpty))) {
      throw GuideUnavailable('bad-response');
    }
    final cites = <Citation>[
      for (final c in raw)
        if (c is Map && const {'place', 'process', 'faculty'}.contains(c['type']) &&
            c['id'] is String && (c['id'] as String).isNotEmpty &&
            c['label'] is String && (c['label'] as String).isNotEmpty)
          Citation(c['type'] as String, c['id'] as String, c['label'] as String),
    ];
    final grounded = j['grounded'] == true && cites.isNotEmpty;
    if (requireEvidence && (cites.length != raw.length || cites.length > 3 ||
        j['grounded'] != cites.isNotEmpty)) {
      throw GuideUnavailable('bad-response');
    }
    return GuideAnswer(answer, grounded ? cites : const [], grounded);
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
