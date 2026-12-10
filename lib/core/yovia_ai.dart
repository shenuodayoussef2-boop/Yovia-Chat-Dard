import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

/// Yovia AI, called through the deployed Yovia AI backend.
///
/// The model runs server-side on his own Vercel deployment, so no key ever
/// reaches the phone. That endpoint allows anonymous calls with a small daily
/// allowance per network, which is what this app uses.
class YoviaAi {
  YoviaAi({this.endpoint = defaultEndpoint});

  static const String defaultEndpoint = 'https://yovia-ai-one-cyan.vercel.app/api/agent';

  final String endpoint;
  final http.Client _client = http.Client();

  Future<String> _ask(String prompt) async {
    final body = jsonEncode({
      'messages': [
        {'role': 'user', 'content': prompt},
      ],
    });
    final http.Response res;
    try {
      res = await _client
          .post(
            Uri.parse(endpoint),
            headers: {'Content-Type': 'application/json; charset=utf-8'},
            body: utf8.encode(body),
          )
          .timeout(const Duration(seconds: 30));
    } on TimeoutException {
      throw const AiException('يوفيا مش بيرد دلوقتي، جرب تاني');
    } on Exception {
      throw const AiException('مفيش اتصال، جرب لما النت يرجع');
    }

    Map<String, dynamic> data = const {};
    if (res.body.isNotEmpty) {
      try {
        final decoded = jsonDecode(res.body);
        if (decoded is Map<String, dynamic>) data = decoded;
      } catch (_) {}
    }
    if (res.statusCode == 429) {
      throw const AiException('خلص رصيد يوفيا المجاني النهاردة، يرجع بكرة');
    }
    if (res.statusCode >= 400) {
      final msg = data['error'];
      throw AiException(msg is String && msg.isNotEmpty ? msg : 'يوفيا مش قادر يساعد دلوقتي');
    }
    final reply = (data['reply'] ?? '').toString().trim();
    if (reply.isEmpty) {
      throw const AiException('يوفيا مردش، جرب تاني');
    }
    return _clean(reply);
  }

  /// Models like to wrap answers in quotes; the UI shows plain text.
  String _clean(String text) {
    var out = text.trim();
    if (out.length > 1 && (out.startsWith('"') && out.endsWith('"') || out.startsWith('«') && out.endsWith('»'))) {
      out = out.substring(1, out.length - 1).trim();
    }
    return out;
  }

  /// Two lines, no preamble: what the conversation is about and what was agreed.
  Future<String> summarize(List<Message> messages, {required String me, required String peer}) async {
    final transcript = _transcript(messages, me: me, peer: peer, limit: 40);
    return _ask(
      'لخّص المحادثة دي في سطرين بالظبط، بالمصري وبإيجاز، من غير مقدمات ولا ترقيم ولا كلام زيادة. '
      'قول مين عايز إيه وأي حاجة متفق عليها.\n\n'
      'المحادثة:\n$transcript',
    );
  }

  /// One short reply in his own voice, ready to edit before sending.
  Future<String> draftReply(List<Message> messages, {required String me, required String peer}) async {
    final transcript = _transcript(messages, me: me, peer: peer, limit: 20);
    return _ask(
      'إنت بتكتب بدل "$me" في محادثة على يوفيا شات. اقرا آخر الرسايل واكتب رد واحد قصير بالمصري، '
      'بنفس أسلوبه في الرسايل اللي كتبها هو. رجّع نص الرد بس، من غير أي شرح ولا علامات تنصيص ولا اسم.\n\n'
      'المحادثة:\n$transcript',
    );
  }

  /// Two or three short replies he could send right now, in his own voice.
  Future<List<String>> suggestReplies(List<Message> messages, {required String me, required String peer}) async {
    final transcript = _transcript(messages, me: me, peer: peer, limit: 12);
    final reply = await _ask(
      'اقترح ٣ ردود قصيرة جدًا بالمصري يقدر "$me" يبعتها دلوقتي في المحادثة دي، '
      'كل رد مختلف عن التاني في المعنى (واحد موافق، واحد بيسأل، واحد بيحدد حاجة). '
      'كل رد في سطر لوحده، أقل من ١٠ كلمات، من غير ترقيم ولا شرح ولا علامات تنصيص.\n\n'
      'المحادثة:\n$transcript',
    );
    final out = <String>[];
    for (final raw in reply.split('\n')) {
      var line = raw.trim();
      line = line.replaceFirst(RegExp(r'^[-*•\d.،)\s]+'), '').trim();
      if (line.length > 1 && (line.startsWith('"') && line.endsWith('"'))) {
        line = line.substring(1, line.length - 1).trim();
      }
      if (line.isEmpty || line.length > 90) continue;
      if (out.any((e) => e == line)) continue;
      out.add(line);
      if (out.length == 3) break;
    }
    return out;
  }

  /// Arabic in, English out; anything else in, Egyptian Arabic out.
  Future<String> translate(String text) async {
    return _ask(
      'ترجم الرسالة دي: لو عربي رجّع الترجمة الإنجليزية، ولو إنجليزي أو أي لغة تانية رجّع الترجمة بالمصري. '
      'رجّع الترجمة بس، من غير شرح ولا علامات تنصيص.\n\n'
      'الرسالة:\n${text.length > 1200 ? text.substring(0, 1200) : text}',
    );
  }

  String _transcript(List<Message> messages, {required String me, required String peer, int limit = 30}) {
    final recent = messages.length > limit ? messages.sublist(messages.length - limit) : messages;
    final lines = <String>[];
    for (final m in recent) {
      if (m.deleted) continue;
      final body = m.body.trim();
      if (body.isEmpty) continue;
      final who = m.senderName.isNotEmpty ? m.senderName : peer;
      lines.add('$who: ${body.length > 400 ? body.substring(0, 400) : body}');
    }
    return lines.isEmpty ? '(مفيش رسايل نصية)' : lines.join('\n');
  }
}

class AiException implements Exception {
  const AiException(this.message);

  final String message;

  @override
  String toString() => message;
}
