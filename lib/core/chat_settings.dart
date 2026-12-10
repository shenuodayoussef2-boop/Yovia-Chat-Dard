import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Per-conversation Yovia AI settings, one place for all of them.
///
/// The first three features (summary, drafted reply, per-message translation)
/// are on demand and need nothing stored. The ones queued next do: a whole
/// conversation translated both ways, a daily digest across chats, and Yovia
/// answering while he is away. They live here as flags now, all off, so adding
/// them later is a UI switch on this object rather than a rewrite.
class ChatAiSettings {
  ChatAiSettings({
    this.autoTranslate = false,
    this.translateTo = 'ar',
    this.autoReply = false,
    this.autoReplyTone = 'as-is',
    this.inDigest = true,
  });

  /// Feature 4: translate every message in this conversation both ways.
  bool autoTranslate;

  /// Target language for the person on the other side, 'ar' means he reads Arabic.
  String translateTo;

  /// Feature 6: Yovia answers in his place while he is away.
  bool autoReply;

  /// 'as-is' keeps his own voice; 'formal' is the fallback the user asked for.
  String autoReplyTone;

  /// Feature 5: whether this conversation feeds the daily digest.
  bool inDigest;

  Map<String, dynamic> toJson() => {
        'auto_translate': autoTranslate,
        'translate_to': translateTo,
        'auto_reply': autoReply,
        'auto_reply_tone': autoReplyTone,
        'in_digest': inDigest,
      };

  factory ChatAiSettings.fromJson(Map<String, dynamic> j) => ChatAiSettings(
        autoTranslate: j['auto_translate'] == true,
        translateTo: (j['translate_to'] ?? 'ar').toString(),
        autoReply: j['auto_reply'] == true,
        autoReplyTone: (j['auto_reply_tone'] ?? 'as-is').toString(),
        inDigest: j['in_digest'] != false,
      );
}

class ChatAiSettingsStore {
  ChatAiSettingsStore(this._prefs);

  static const _key = 'yovia.ai.chat_settings';

  final SharedPreferences _prefs;
  final Map<String, ChatAiSettings> _cache = {};
  bool _loaded = false;

  Future<void> _load() async {
    if (_loaded) return;
    _loaded = true;
    final raw = _prefs.getString(_key);
    if (raw == null) return;
    try {
      final map = jsonDecode(raw);
      if (map is Map) {
        map.forEach((key, value) {
          if (value is Map) {
            _cache[key.toString()] = ChatAiSettings.fromJson(Map<String, dynamic>.from(value));
          }
        });
      }
    } catch (_) {}
  }

  Future<ChatAiSettings> of(String chatId) async {
    await _load();
    return _cache[chatId] ??= ChatAiSettings();
  }

  Future<void> save(String chatId, ChatAiSettings settings) async {
    await _load();
    _cache[chatId] = settings;
    await _prefs.setString(
      _key,
      jsonEncode(_cache.map((key, value) => MapEntry(key, value.toJson()))),
    );
  }
}
