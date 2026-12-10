import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yovia_chat/core/models.dart';
import 'package:yovia_chat/core/store.dart';

Message msg(String id, String chat) =>
    Message(id: id, conversationId: chat, senderId: 'u1', senderName: 'x', body: 'hi $id', createdAt: DateTime(2026, 12, 10));

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  Future<Store> open() async {
    final dir = Directory.systemTemp.createTempSync('yovia_db');
    await databaseFactory.setDatabasesPath(dir.path);
    SharedPreferences.setMockInitialValues({});
    return Store.open();
  }

  test('logout wipes chats, messages and outbox', () async {
    final store = await open();
    await store.saveMessages('g1', [msg('m1', 'g1'), msg('m2', 'g1')]);
    await store.saveMessages('g2', [msg('m3', 'g2')]);
    expect((await store.loadMessages('g1')).length, 2);
    await store.clearSession();
    expect(await store.loadMessages('g1'), isEmpty);
    expect(await store.loadMessages('g2'), isEmpty);
    expect(await store.loadChats(), isEmpty);
  });

  test('leaving one group clears only that group', () async {
    final store = await open();
    await store.saveMessages('g1', [msg('m1', 'g1')]);
    await store.saveMessages('g2', [msg('m3', 'g2')]);
    await store.clearChatCache('g1');
    expect(await store.loadMessages('g1'), isEmpty);
    expect((await store.loadMessages('g2')).length, 1);
  });

  test('replaceMessages drops rows the server no longer returns', () async {
    final store = await open();
    await store.saveMessages('g1', [msg('old', 'g1'), msg('keep', 'g1')]);
    await store.replaceMessages('g1', [msg('keep', 'g1')]);
    final left = await store.loadMessages('g1');
    expect(left.map((m) => m.id).toList(), ['keep']);
  });
}
