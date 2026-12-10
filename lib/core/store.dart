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
