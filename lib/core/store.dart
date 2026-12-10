import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import 'models.dart';

/// Everything that must survive a cold start with no connection: the session,
/// the chat list, the last messages of every chat, and the messages that have
/// not reached the server yet.
class Store {
  Store._(this._prefs);

  final SharedPreferences _prefs;
  Database? _db;

  static const _kToken = 'yovia.token';
  static const _kBase = 'yovia.base';
  static const _kMe = 'yovia.me';

  static Future<Store> open() async {
    final prefs = await SharedPreferences.getInstance();
    final store = Store._(prefs);
    store._db = await openDatabase(
      p.join(await getDatabasesPath(), 'yovia_chat.db'),
      version: 1,
      onCreate: (db, version) async {
        await db.execute('create table chats (id text primary key, json text not null, sort_at integer not null)');
        await db.execute('create table messages (id text primary key, chat_id text not null, created_at integer not null, json text not null)');
        await db.execute('create index messages_chat on messages (chat_id, created_at)');
        await db.execute('create table outbox (local_id text primary key, chat_id text not null, body text, reply_to text, image_path text, created_at integer not null, tries integer not null default 0)');
      },
    );
    return store;
  }

  SharedPreferences get prefs => _prefs;

  // ---- small persisted flags -------------------------------------------

  bool get notifyEnabled => _prefs.getBool('yovia.notify') ?? true;

  /// Automatic Yovia features (suggestions, digest, sorting, away replies) are
  /// off until he has seen the notice and turned them on.
  bool get aiAuto => _prefs.getBool('yovia.ai.auto') ?? false;
  Future<void> setAiAuto(bool value) => _prefs.setBool('yovia.ai.auto', value);

  bool get aiNoticeSeen => _prefs.getBool('yovia.ai.notice') ?? false;

  /// His own messages, kept on the phone, used only to match his voice.
  String get styleSamples => _prefs.getString('yovia.style') ?? '';
  Future<void> setStyleSamples(String samples) => _prefs.setString('yovia.style', samples);
  Future<void> setAiNoticeSeen() => _prefs.setBool('yovia.ai.notice', true);
  Future<void> setNotifyEnabled(bool value) => _prefs.setBool('yovia.notify', value);

  DateTime? get awayUntil {
    final ms = _prefs.getInt('yovia.away.until');
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<void> setAwayUntil(DateTime? until) async {
    if (until == null) {
      await _prefs.remove('yovia.away.until');
    } else {
      await _prefs.setInt('yovia.away.until', until.millisecondsSinceEpoch);
    }
  }

  /// Translations already paid for, so reopening a chat costs nothing.
  String? translationOf(String messageId) {
    final raw = _prefs.getString('yovia.translations');
    if (raw == null) return null;
    try {
      final map = jsonDecode(raw);
      if (map is Map) return map[messageId]?.toString();
    } catch (_) {}
    return null;
  }

  Future<void> saveTranslation(String messageId, String text) async {
    final raw = _prefs.getString('yovia.translations');
    Map<String, dynamic> map = {};
    try {
      final decoded = raw == null ? null : jsonDecode(raw);
      if (decoded is Map) map = Map<String, dynamic>.from(decoded);
    } catch (_) {}
    map[messageId] = text;
    if (map.length > 400) {
      final keys = map.keys.take(map.length - 400).toList();
      for (final k in keys) {
        map.remove(k);
      }
    }
    await _prefs.setString('yovia.translations', jsonEncode(map));
  }

  Set<String> get autoSentIds {
    final raw = _prefs.getString('yovia.autosent');
    if (raw == null) return <String>{};
    try {
      final list = jsonDecode(raw);
      if (list is List) return list.map((e) => e.toString()).toSet();
    } catch (_) {}
    return <String>{};
  }

  Future<void> addAutoSentId(String id) async {
    final ids = autoSentIds..add(id);
    final trimmed = ids.length > 300 ? ids.toList().sublist(ids.length - 300) : ids.toList();
    await _prefs.setString('yovia.autosent', jsonEncode(trimmed));
  }

  // ---- session ----------------------------------------------------------

  String? get token => _prefs.getString(_kToken);
  String get base => _prefs.getString(_kBase) ?? '';
  User? get me {
    final raw = _prefs.getString(_kMe);
    if (raw == null) return null;
    try {
      return User.fromJson(Map<String, dynamic>.from(jsonDecode(raw) as Map));
    } catch (_) {
      return null;
    }
  }

  Future<void> saveSession({required String token, required User user, String? base}) async {
    await _prefs.setString(_kToken, token);
    await _prefs.setString(_kMe, jsonEncode(user.toJson()));
    if (base != null) await _prefs.setString(_kBase, base);
  }

  Future<void> saveMe(User user) => _prefs.setString(_kMe, jsonEncode(user.toJson()));

  Future<void> clearSession() async {
    await _prefs.remove(_kToken);
    await _prefs.remove(_kMe);
    await clearCaches();
  }

  /// Chats and messages belong to one account's view of its groups. They are
  /// wiped on logout and when a different account signs in, so history can
  /// never carry over from one account or membership to another.
  Future<void> clearCaches() async {
    final db = _db;
    if (db == null) return;
    await db.delete('messages');
    await db.delete('chats');
    await db.delete('outbox');
  }

  Future<void> clearChatCache(String chatId) async {
    final db = _db;
    if (db == null) return;
    await db.delete('messages', where: 'chat_id = ?', whereArgs: [chatId]);
    await db.delete('chats', where: 'id = ?', whereArgs: [chatId]);
  }

  // ---- chat cache -------------------------------------------------------

  Future<void> saveChats(List<ChatItem> chats) async {
    final db = _db;
    if (db == null) return;
    final batch = db.batch();
    for (final chat in chats) {
      batch.insert(
        'chats',
        {
          'id': chat.id,
          'json': jsonEncode(chat.toJson()),
          'sort_at': (chat.lastAt ?? DateTime.now()).millisecondsSinceEpoch,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<List<ChatItem>> loadChats() async {
    final db = _db;
    if (db == null) return const [];
    final rows = await db.query('chats', orderBy: 'sort_at desc', limit: 200);
    return rows
        .map((r) {
          try {
            return ChatItem.fromJson(Map<String, dynamic>.from(jsonDecode(r['json'] as String) as Map));
          } catch (_) {
            return null;
          }
        })
        .whereType<ChatItem>()
        .toList();
  }

  Future<void> saveMessages(String chatId, List<Message> messages) async {
    final db = _db;
    if (db == null) return;
    final batch = db.batch();
    for (final m in messages) {
      if (m.isPending) continue;
      batch.insert(
        'messages',
        {
          'id': m.id,
          'chat_id': chatId,
          'created_at': m.createdAt.millisecondsSinceEpoch,
          'json': jsonEncode(m.toJson()),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<List<Message>> loadMessages(String chatId, {int limit = 200}) async {
    final db = _db;
    if (db == null) return const [];
    final rows = await db.query('messages',
        where: 'chat_id = ?', whereArgs: [chatId], orderBy: 'created_at desc', limit: limit);
    final list = rows
        .map((r) {
          try {
            return Message.fromJson(Map<String, dynamic>.from(jsonDecode(r['json'] as String) as Map));
          } catch (_) {
            return null;
          }
        })
        .whereType<Message>()
        .toList();
    return list.reversed.toList();
  }

  Future<void> replaceMessages(String chatId, List<Message> messages) async {
    final db = _db;
    if (db == null) return;
    await db.delete('messages', where: 'chat_id = ?', whereArgs: [chatId]);
    await saveMessages(chatId, messages);
  }

  /// The last few messages across every chat, for the "ask Yovia" search.
  Future<List<Message>> recentMessages({int limit = 60}) async {
    final db = _db;
    if (db == null) return const [];
    final rows = await db.query('messages', orderBy: 'created_at desc', limit: limit);
    return rows
        .map((r) {
          try {
            return Message.fromJson(Map<String, dynamic>.from(jsonDecode(r['json'] as String) as Map));
          } catch (_) {
            return null;
          }
        })
        .whereType<Message>()
        .toList();
  }

  String get digestDay => _prefs.getString('yovia.digest.day') ?? '';
  String? get digestText => _prefs.getString('yovia.digest.text');
  bool get digestHidden => _prefs.getBool('yovia.digest.hidden') ?? false;

  Future<void> saveDigest(String day, String text) async {
    await _prefs.setString('yovia.digest.day', day);
    await _prefs.setString('yovia.digest.text', text);
    await _prefs.setBool('yovia.digest.hidden', false);
  }

  Future<void> hideDigest() => _prefs.setBool('yovia.digest.hidden', true);

  String get groupsSignature => _prefs.getString('yovia.groups.sig') ?? '';
  Map<String, String> get groups {
    final raw = _prefs.getString('yovia.groups');
    if (raw == null) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return decoded.map((k, v) => MapEntry(k.toString(), v.toString()));
      }
    } catch (_) {}
    return {};
  }

  Future<void> saveGroups(String signature, Map<String, String> groups) async {
    await _prefs.setString('yovia.groups.sig', signature);
    await _prefs.setString('yovia.groups', jsonEncode(groups));
  }

  /// Search the messages already on the phone: instant, offline, no model call.
  Future<List<Message>> searchMessages(String query, {int limit = 60}) async {
    final db = _db;
    final q = query.trim();
    if (db == null || q.isEmpty) return const [];
    final rows = await db.query(
      'messages',
      where: 'json LIKE ?',
      whereArgs: ['%${q.replaceAll('%', '')}%'],
      orderBy: 'created_at desc',
      limit: limit,
    );
    return rows
        .map((r) {
          try {
            return Message.fromJson(Map<String, dynamic>.from(jsonDecode(r['json'] as String) as Map));
          } catch (_) {
            return null;
          }
        })
        .whereType<Message>()
        .toList();
  }

  // ---- outbox -----------------------------------------------------------

  Future<OutboxItem> enqueue(String chatId, String body, {String? replyToId, String? imagePath}) async {
    final db = _db;
    final item = OutboxItem(
      localId: 'local-${DateTime.now().microsecondsSinceEpoch}',
      chatId: chatId,
      body: body,
      replyToId: replyToId,
      imagePath: imagePath,
      createdAt: DateTime.now(),
    );
    if (db != null) {
      await db.insert('outbox', {
        'local_id': item.localId,
        'chat_id': chatId,
        'body': body,
        'reply_to': replyToId,
        'image_path': imagePath,
        'created_at': item.createdAt.millisecondsSinceEpoch,
        'tries': 0,
      });
    }
    return item;
  }

  Future<List<OutboxItem>> outbox() async {
    final db = _db;
    if (db == null) return const [];
    final rows = await db.query('outbox', orderBy: 'created_at asc', limit: 100);
    return rows
        .map((r) => OutboxItem(
              localId: r['local_id'] as String,
              chatId: r['chat_id'] as String,
              body: (r['body'] ?? '') as String,
              replyToId: r['reply_to'] as String?,
              imagePath: r['image_path'] as String?,
              createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at'] as int),
            ))
        .toList();
  }

  Future<void> dequeue(String localId) async {
    final db = _db;
    if (db == null) return;
    await db.delete('outbox', where: 'local_id = ?', whereArgs: [localId]);
  }

  Future<void> bumpTries(String localId) async {
    final db = _db;
    if (db == null) return;
    await db.rawUpdate('update outbox set tries = tries + 1 where local_id = ?', [localId]);
  }
}

class OutboxItem {
  OutboxItem({
    required this.localId,
    required this.chatId,
    required this.body,
    required this.createdAt,
    this.replyToId,
    this.imagePath,
  });

  final String localId;
  final String chatId;
  final String body;
  final String? replyToId;
  final String? imagePath;
  final DateTime createdAt;
}
