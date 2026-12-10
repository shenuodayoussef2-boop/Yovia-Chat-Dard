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
  /// Sends the last 40 message bodies of this one chat. No names, no numbers.
  Future<String> summarize(List<Message> messages, {required String myId}) async {
    final transcript = _transcript(messages, myId: myId, limit: 40);
    return _ask(
      'لخّص المحادثة دي في سطرين بالظبط، بالمصري وبإيجاز، من غير مقدمات ولا ترقيم ولا كلام زيادة. '
      'قول مين عايز إيه وأي حاجة متفق عليها.\n\n'
      'المحادثة:\n$transcript',
    );
  }

  /// One short reply in his own voice, ready to edit before sending.
  /// Sends the last 20 message bodies of this one chat. No names, no numbers.
  Future<String> draftReply(List<Message> messages, {required String myId, String style = ''}) async {
    final transcript = _transcript(messages, myId: myId, limit: 20);
    return _ask(
      'إنت بتكتب بدل صاحب الحساب في محادثة على يوفيا شات. اقرا آخر الرسايل واكتب رد واحد قصير بالمصري، '
      'بنفس أسلوبه في الرسايل اللي كتبها هو. رجّع نص الرد بس، من غير أي شرح ولا علامات تنصيص ولا اسم.\n\n'
      'المحادثة:\n$transcript${_styleBlock(style)}',
    );
  }

  /// The samples he chose to teach Yovia his voice. They only travel with a
  /// writing prompt, and only once AI is on.
  String _styleBlock(String style) {
    final samples = style.trim();
    if (samples.isEmpty) return '';
    return '\n\nدي رسايل كتبها هو بنفسه، قلّد أسلوبها ولهجتها:\n$samples';
  }

  /// Two or three short replies he could send right now, in his own voice.
  Future<List<String>> suggestReplies(List<Message> messages, {required String myId, String style = ''}) async {
    final transcript = _transcript(messages, myId: myId, limit: 12);
    final reply = await _ask(
      'اقترح ٣ ردود قصيرة جدًا بالمصري يقدر صاحب الحساب يبعتها دلوقتي في المحادثة دي، '
      'كل رد مختلف عن التاني في المعنى (واحد موافق، واحد بيسأل، واحد بيحدد حاجة). '
      'كل رد في سطر لوحده، أقل من ١٠ كلمات، من غير ترقيم ولا شرح ولا علامات تنصيص.\n\n'
      'المحادثة:\n$transcript${_styleBlock(style)}',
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

  /// Translate several messages in one call, so a whole conversation costs one
  /// request instead of one per message.
  Future<List<String>> translateMany(List<String> texts) async {
    if (texts.isEmpty) return const [];
    final buffer = StringBuffer(
      'ترجم كل رسالة من الرسايل دي. العربي يترجم إنجليزي، وأي لغة تانية تترجم مصري. '
      'رجّع الترجمة في سطر مرقّم بنفس رقم الرسالة بالظبط، من غير أي كلام تاني.\n\n',
    );
    for (var i = 0; i < texts.length; i++) {
      final body = texts[i].length > 600 ? texts[i].substring(0, 600) : texts[i];
      buffer.writeln('${i + 1}. $body');
    }
    final reply = await _ask(buffer.toString());
    final out = List<String>.filled(texts.length, '');
    for (final line in reply.split('\n')) {
      final match = RegExp(r'^\s*(\d{1,2})\s*[.)-]\s*(.+)$').firstMatch(line);
      if (match == null) continue;
      final index = int.tryParse(match.group(1)!) ?? 0;
      if (index < 1 || index > texts.length) continue;
      final text = match.group(2)!.trim();
      if (text.isEmpty) continue;
      out[index - 1] = text;
    }
    return out;
  }

  /// A short reply for while he is away: his voice, nothing promised.
  /// Sends only the last incoming message of that chat, no names.
  Future<String> awayReply(List<Message> messages, {required String myId}) async {
    final last = messages.reversed.firstWhere(
      (m) => !m.deleted && m.body.trim().isNotEmpty,
      orElse: () => Message(
        id: '',
        conversationId: '',
        senderId: '',
        senderName: '',
        createdAt: DateTime.now(),
      ),
    );
    final incoming = last.body.trim().length > 300 ? last.body.trim().substring(0, 300) : last.body.trim();
    return _ask(
      'اكتب رسالة واحدة قصيرة جدًا من صاحب الحساب للطرف التاني، بالمصري، بصيغة المتكلم (أنا)، '
      'يقوله فيها إنه مش موجود دلوقتي وهيرد عليه أول ما يرجع، ولو الرسالة فيها سؤال قول إنه هيرد عليه بالتفصيل. '
      'سطر واحد، دافي ومختصر، من غير أي وعد بميعاد ومن غير أي معلومة. '
      'رجّع نص الرسالة بس من غير اسم المرسل ولا علامات تنصيص.\n\n'
      'آخر رسالة وصلته:\n${incoming.isEmpty ? '(مفيش نص)' : incoming}',
    );
  }

  /// A few lines over everything that happened in his chats today.
  /// Sends the last message body of each chat, numbered, and nothing else. The
  /// chat names never leave the phone: they are put back locally afterwards.
  Future<String> digest(List<String> bodies) async {
    final buffer = StringBuffer(
      'دي آخر رسالة من كل محادثة، مرقّمة. اكتب ملخص يوم قصير بالمصري، ٣ أو ٤ سطور بالكتير: '
      'أهم اللي حصل، ومين مستني رد. وانت بتتكلم عن محادثة اذكر رقمها زي "محادثة ٢"، متذكرش أسماء. '
      'من غير مقدمات ولا مبالغات. لو مفيش حاجة محتاجة رد قول كده في سطر.\n\n',
    );
    for (var i = 0; i < bodies.length; i++) {
      final body = bodies[i].length > 220 ? bodies[i].substring(0, 220) : bodies[i];
      buffer.writeln('محادثة ${i + 1}: $body');
    }
    return _ask(buffer.toString());
  }

  /// Sorts the chat list into a few plain sections. Returns index -> section.
  Future<Map<int, String>> groupChats(List<String> titles) async {
    final buffer = StringBuffer(
      'صنّف كل محادثة من دول في واحدة من أربع خانات بس: عيلة، شغل، أصدقاء، تاني. '
      'اعتمد على الاسم. رجّع سطر واحد لكل محادثة بالأرقام الإنجليزية وبالشكل ده بالظبط: '
      '"1=شغل". من غير أي كلام تاني ولا شرح ولا ترقيم عربي.\n\n',
    );
    for (var i = 0; i < titles.length; i++) {
      final title = titles[i].length > 90 ? titles[i].substring(0, 90) : titles[i];
      buffer.writeln('${i + 1}. $title');
    }
    final reply = await _ask(buffer.toString());
    final out = <int, String>{};
    for (final raw in reply.split('\n')) {
      final line = _asciiDigits(raw);
      final match = RegExp(r'(\d{1,3})\s*[=:.\-–)]\s*(\S+)').firstMatch(line);
      if (match == null) continue;
      final index = int.tryParse(match.group(1)!) ?? 0;
      if (index < 1 || index > titles.length) continue;
      final label = _section(match.group(2)!);
      if (label == null) continue;
      out[index - 1] = label;
    }
    return out;
  }

  static String _asciiDigits(String text) {
    const arabic = '٠١٢٣٤٥٦٧٨٩';
    final buffer = StringBuffer();
    for (final rune in text.runes) {
      final char = String.fromCharCode(rune);
      final i = arabic.indexOf(char);
      buffer.write(i >= 0 ? '$i' : char);
    }
    return buffer.toString();
  }

  static String? _section(String word) {
    final w = word.replaceAll(RegExp(r'[.،,؛;]'), '');
    if (w.contains('عيل') || w.contains('أهل') || w.contains('اهل')) return 'عيلة';
    if (w.contains('شغل') || w.contains('عمل') || w.contains('جوب') || w.contains('work')) return 'شغل';
    if (w.contains('صد') || w.contains('صحاب') || w.contains('friend')) return 'أصدقاء';
    if (w.contains('تاني') || w.contains('أخرى') || w.contains('اخرى') || w.contains('غير')) return 'تاني';
    return null;
  }

  /// Answers a question from message bodies already on the phone. No names.
  Future<String> searchAnswer(String query, List<String> snippets) async {
    if (snippets.isEmpty) return '';
    final buffer = StringBuffer(
      'جاوب على السؤال ده من الرسايل اللي تحت بس. بالمصري، في سطر أو سطرين، '
      'وقول مين قال إيه. لو المعلومة مش موجودة في الرسايل قول "مش لاقيها في رسايلك".\n\n'
      'السؤال: $query\n\nالرسايل:\n',
    );
    for (final s in snippets) {
      buffer.writeln('- ${s.length > 220 ? s.substring(0, 220) : s}');
    }
    return _ask(buffer.toString());
  }

  /// Arabic in, English out; anything else in, Egyptian Arabic out.
  Future<String> translate(String text) async {
    return _ask(
      'ترجم الرسالة دي: لو عربي رجّع الترجمة الإنجليزية، ولو إنجليزي أو أي لغة تانية رجّع الترجمة بالمصري. '
      'رجّع الترجمة بس، من غير شرح ولا علامات تنصيص.\n\n'
      'الرسالة:\n${text.length > 1200 ? text.substring(0, 1200) : text}',
    );
  }

  /// What leaves the device for the chat features: message text only, with the
  /// sender reduced to "أنا" or "الطرف التاني". No names, phones or ids.
  String _transcript(List<Message> messages, {required String myId, int limit = 30}) {
    final recent = messages.length > limit ? messages.sublist(messages.length - limit) : messages;
    final lines = <String>[];
    for (final m in recent) {
      if (m.deleted) continue;
      final body = m.body.trim();
      if (body.isEmpty) continue;
      final who = m.senderId == myId ? 'أنا' : 'الطرف التاني';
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
