import 'dart:async';

import 'package:flutter/foundation.dart';

import 'api.dart';
import 'chat_settings.dart';
import 'models.dart';
import 'notify.dart';
import 'safety.dart';
import 'store.dart';
import 'yovia_ai.dart';

/// The single source of truth the screens listen to: session, chat list,
/// per-chat messages, connection state and the offline outbox.
class AppState extends ChangeNotifier {
  AppState(this.store);

  final Store store;
  late YoviaApi api;

  /// One place that talks to the model, for every feature in the app.
  final YoviaAi ai = YoviaAi();
  late final ChatAiSettingsStore aiSettings;

  final Map<String, ChatAiSettings> _chatSettings = {};
  final Map<String, DateTime> _lastAutoReply = {};
  final Set<String> autoSent = {};
  bool notifyEnabled = true;
  bool aiAuto = false;
  bool aiNoticeSeen = false;
  DateTime? awayUntil;

  String? digest;
  bool digestHidden = false;
  String styleSamples = '';
  Map<String, String> chatGroups = {};

  User? me;
  String? token;
  List<ChatItem> chats = [];
  final Map<String, List<Message>> _messages = {};
  final Map<String, GroupInfo> groupInfos = {};
  final Map<String, Peer> peers = {};

  bool ready = false;
  bool online = true;
  bool refreshing = false;
  String? lastError;
  String? openChatId;

  Timer? _timer;
  bool _busy = false;
  int _tick = 0;
  bool _notifyReady = false;

  bool get loggedIn => token != null && me != null;

  /// Real messages only: group notices never feed previews, search, the
  /// waiting list, AI prompts or auto replies.
  List<Message> messagesOf(String chatId) =>
      (_messages[chatId] ?? const <Message>[]).where((m) => !m.isEvent).toList();

  /// Everything shown in the thread, notices included.
  List<Message> threadOf(String chatId) => (_messages[chatId] ?? const <Message>[])
      .where((m) => !m.isEvent || m.eventType == 'member_joined' || m.eventType == 'member_left')
      .toList();

  ChatItem? chatById(String id) {
    for (final c in chats) {
      if (c.id == id) return c;
    }
    return null;
  }

  // ---- boot -------------------------------------------------------------

  Future<void> boot() async {
    api = YoviaApi(base: store.base.isEmpty ? null : store.base);
    aiSettings = ChatAiSettingsStore(store.prefs);
    notifyEnabled = store.notifyEnabled;
    aiAuto = store.aiAuto;
    aiNoticeSeen = store.aiNoticeSeen;
    styleSamples = store.styleSamples;
    awayUntil = store.awayUntil;
    autoSent
      ..clear()
      ..addAll(store.autoSentIds);
    digest = store.digestDay == _todayKey ? store.digestText : null;
    digestHidden = store.digestHidden;
    chatGroups = store.groups;
    token = store.token;
    me = store.me;
    _messages.clear();
    chats = await store.loadChats();
    _notifyReady = await Notify.init();

    if (token != null && me != null) {
      api.token = token;
      // Paint from cache immediately, then confirm the session in the background.
      for (final chat in chats) {
        _messages[chat.id] = await store.loadMessages(chat.id);
      }
      await _restoreOutbox();
      ready = true;
      notifyListeners();
      unawaited(_verifySession());
    } else {
      ready = true;
      notifyListeners();
    }
  }

  Future<void> _verifySession() async {
    try {
      final fresh = await api.me();
      me = fresh;
      await store.saveMe(fresh);
      _setOnline(true);
      await refreshChats(quiet: true);
      await _flushOutbox();
      _startPolling();
      unawaited(refreshDigest());
      unawaited(refreshGroups());
      notifyListeners();
    } on ApiException catch (e) {
      if (e.isAuth) {
        await logout(quiet: true);
      } else {
        _setOnline(false);
      }
    }
  }

  // ---- auth -------------------------------------------------------------

  Future<void> login({required String identifier, required String password}) async {
    final res = await api.login(identifier: identifier, password: password);
    await _adopt(res.token, res.user);
  }

  Future<List<String>> register({
    required String phone,
    required String password,
    required String displayName,
    String? username,
  }) async {
    final res = await api.register(
      phone: phone,
      password: password,
      displayName: displayName,
      username: username,
    );
    await _adopt(res.token, res.user);
    return res.recoveryCodes;
  }

  Future<void> _adopt(String newToken, User user) async {
    if (store.me != null && store.me!.id != user.id) {
      // A different account: nothing of the previous one stays on screen or on disk.
      _messages.clear();
      chats = [];
      groupInfos.clear();
      await store.clearCaches();
    }
    token = newToken;
    me = user;
    api.token = newToken;
    await store.saveSession(token: newToken, user: user, base: api.base);
    _setOnline(true);
    await refreshChats(quiet: true);
    _startPolling();
    notifyListeners();
  }

  Future<void> logout({bool quiet = false}) async {
    _timer?.cancel();
    _timer = null;
    token = null;
    me = null;
    chats = [];
    _messages.clear();
    groupInfos.clear();
    peers.clear();
    openChatId = null;
    await store.clearSession();
    if (!quiet) notifyListeners();
    notifyListeners();
  }

  // ---- chats ------------------------------------------------------------

  Future<void> refreshChats({bool quiet = false}) async {
    if (token == null) return;
    if (!quiet) {
      refreshing = true;
      notifyListeners();
    }
    try {
      final fresh = await api.chats();
      final openId = openChatId;
      chats = fresh.map((c) {
        // Keep the open chat marked read locally until the server catches up.
        if (openId != null && c.id == openId) return c.copyWith(unread: 0);
        return c;
      }).toList();
      await store.saveChats(fresh);
      _setOnline(true);
      lastError = null;
    } on ApiException catch (e) {
      if (e.isAuth) {
        await logout(quiet: true);
      } else if (e.isNetwork) {
        _setOnline(false);
      } else {
        lastError = e.message;
      }
    } finally {
      refreshing = false;
      notifyListeners();
    }
  }

  // ---- messages ---------------------------------------------------------

  Future<void> openChat(String chatId) async {
    openChatId = chatId;
    if (_messages[chatId] == null) {
      _messages[chatId] = await store.loadMessages(chatId);
      notifyListeners();
    }
    await refreshMessages(chatId);
  }

  void closeChat(String chatId) {
    if (openChatId == chatId) openChatId = null;
  }

  Future<void> refreshMessages(String chatId, {bool quiet = false}) async {
    if (token == null) return;
    final before = List<Message>.of(_messages[chatId] ?? const []);
    final known = {for (final m in before) m.id};
    try {
      final thread = await api.thread(chatId);
      final fresh = thread.messages;
      peers[chatId] = thread.peer;
      // Local, not-yet-sent messages stay at the bottom of the thread.
      final pending = before.where((m) => m.isPending).toList();
      final merged = <Message>[...fresh.where((m) => !m.isPending), ...pending];
      _messages[chatId] = merged;
      await store.replaceMessages(chatId, fresh);
      _setOnline(true);

      final incoming = merged.where((m) => !known.contains(m.id) && m.senderId != me?.id && !m.isEvent).toList();
      if (incoming.isNotEmpty && openChatId != chatId && _notifyReady && notifyEnabled) {
        final chat = chatById(chatId);
        final last = incoming.last;
        Notify.show(
          chat?.displayName ?? 'يوفيا شات',
          last.body.isNotEmpty ? last.body : (last.imageUrl != null ? 'صورة' : 'رسالة جديدة'),
          payload: chatId,
        );
      }
      if (incoming.isNotEmpty) {
        unawaited(_maybeAutoReply(chatId, incoming));
      }
      if (openChatId == chatId) {
        unawaited(markRead(chatId));
      }
      notifyListeners();
    } on ApiException catch (e) {
      if (e.isAuth) {
        await logout(quiet: true);
      } else if (e.isNetwork) {
        _setOnline(false);
        if (!quiet) lastError = e.message;
      } else if (!quiet) {
        lastError = e.message;
      }
      if (!quiet) notifyListeners();
    }
  }

  Future<void> markRead(String chatId) async {
    final index = chats.indexWhere((c) => c.id == chatId);
    if (index >= 0 && chats[index].unread > 0) {
      chats = List.of(chats)..[index] = chats[index].copyWith(unread: 0);
      notifyListeners();
    }
    try {
      await api.markRead(chatId);
    } on ApiException {
      // Reading again on the next poll is enough.
    }
  }

  Future<String?> send(String chatId, String text, {String? replyToId}) async {
    final body = text.trim();
    if (body.isEmpty || me == null) return null;

    final local = Message(
      id: 'local-${DateTime.now().microsecondsSinceEpoch}',
      conversationId: chatId,
      senderId: me!.id,
      senderName: me!.displayName,
      body: body,
      createdAt: DateTime.now(),
      reply: _replyPreviewOf(chatId, replyToId),
      state: SendState.sending,
    );
    _appendLocal(chatId, local);

    try {
      final saved = await api.sendText(chatId, body, replyToId: replyToId);
      if (saved != null) {
        _replaceLocal(chatId, local.id, saved);
      }
      _setOnline(true);
      unawaited(refreshChats(quiet: true));
      return null;
    } on ApiException catch (e) {
      if (e.isNetwork) {
        _setOnline(false);
        await store.enqueue(chatId, body, replyToId: replyToId);
        return null; // it will go out when the connection returns
      }
      if (e.code == 'admins_only_post' || (e.status == 403 && (chatById(chatId)?.isGroup ?? false))) {
        // Closed for sending: drop the local copy, leave nothing stuck in the thread.
        _messages[chatId] = (_messages[chatId] ?? const <Message>[]).where((m) => m.id != local.id).toList();
        notifyListeners();
        unawaited(loadGroupInfo(chatId));
        return 'الجروب ده المشرفين بس هما اللي يبعتوا فيه.';
      }
      _markFailed(chatId, local.id);
      return e.message;
    }
  }

  Future<String?> sendImage(String chatId, String path, {String? caption}) async {
    if (me == null) return null;
    final local = Message(
      id: 'local-${DateTime.now().microsecondsSinceEpoch}',
      conversationId: chatId,
      senderId: me!.id,
      senderName: me!.displayName,
      body: caption ?? '',
      createdAt: DateTime.now(),
      state: SendState.sending,
    );
    _appendLocal(chatId, local);
    try {
      final saved = await api.sendImage(chatId, path, caption: caption);
      if (saved != null) _replaceLocal(chatId, local.id, saved);
      unawaited(refreshChats(quiet: true));
      return null;
    } on ApiException catch (e) {
      _markFailed(chatId, local.id);
      return e.message;
    }
  }

  ReplyPreview? _replyPreviewOf(String chatId, String? replyToId) {
    if (replyToId == null) return null;
    for (final m in _messages[chatId] ?? const <Message>[]) {
      if (m.id == replyToId) {
        return ReplyPreview(
          id: m.id,
          sender: m.senderId == me?.id ? me?.displayName : m.senderName,
          body: m.body,
          image: m.imageUrl != null,
          deleted: m.deleted,
        );
      }
    }
    return null;
  }

  void _appendLocal(String chatId, Message message) {
    final list = List<Message>.of(_messages[chatId] ?? const []);
    list.add(message);
    _messages[chatId] = list;
    final index = chats.indexWhere((c) => c.id == chatId);
    if (index >= 0) {
      chats = List.of(chats)
        ..[index] = chats[index].copyWith(lastBody: message.body, lastAt: message.createdAt, lastSenderId: me?.id);
      _sortChats();
    }
    notifyListeners();
  }

  void _replaceLocal(String chatId, String localId, Message saved) {
    final list = List<Message>.of(_messages[chatId] ?? const []);
    final index = list.indexWhere((m) => m.id == localId);
    if (index >= 0) {
      list[index] = saved;
    } else {
      list.add(saved);
    }
    _messages[chatId] = list;
    notifyListeners();
  }

  void _markFailed(String chatId, String localId) {
    final list = List<Message>.of(_messages[chatId] ?? const []);
    final index = list.indexWhere((m) => m.id == localId);
    if (index >= 0) {
      list[index] = list[index].copyWith(state: SendState.failed);
      _messages[chatId] = list;
    }
    notifyListeners();
  }

  // ---- Yovia AI state ---------------------------------------------------

  static String get _todayKey {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  /// One model call a day: what happened across his chats, waiting at the top
  /// of the list until he closes it.
  Future<void> refreshDigest({bool force = false}) async {
    if (token == null || !aiAuto) return;
    if (!force && digest != null && store.digestDay == _todayKey) return;
    final today = DateTime.now();
    final active = chats
        .where((c) => !c.archived && c.lastAt != null && c.lastAt!.difference(today).inHours.abs() < 20)
        .take(12)
        .toList();
    if (active.isEmpty) return;
    // Chat names stay on the phone: only the last message text goes out, tagged
    // with its position, and the names are put back below.
    final bodies = active
        .map((c) => (c.lastBody ?? '').trim().isEmpty ? 'صورة أو مرفق' : c.lastBody!.trim())
        .toList();
    try {
      final text = await ai.digest(bodies);
      if (text.trim().isEmpty) return;
      var local = text.trim();
      for (var i = 0; i < active.length; i++) {
        local = local.replaceAll(RegExp('محادثة\\s*${i + 1}(?!\\d)'), active[i].displayName);
      }
      digest = local;
      digestHidden = false;
      await store.saveDigest(_todayKey, digest!);
      notifyListeners();
    } on AiException {
      // A digest is optional; never show an error for it.
    }
  }

  Future<void> hideDigest() async {
    digestHidden = true;
    await store.hideDigest();
    notifyListeners();
  }

  /// Sorts the chat list into plain sections once a day, or when the list of
  /// chats really changes. Anything unexpected leaves the list untouched.
  Future<void> refreshGroups() async {
    if (token == null || !aiAuto) return;
    final visible = chats.where((c) => !c.archived).toList();
    if (visible.length < 6) {
      if (chatGroups.isNotEmpty) {
        chatGroups = {};
        notifyListeners();
      }
      return;
    }
    final signature = '${_todayKey}:${visible.map((c) => c.id).join(',')}';
    if (store.groupsSignature == signature && chatGroups.isNotEmpty) return;
    // Only the chat titles go out for sorting; message text stays on the phone.
    final titles = visible.map((c) => c.displayName).toList();
    try {
      final labels = await ai.groupChats(titles);
      if (labels.isEmpty) return;
      final map = <String, String>{};
      labels.forEach((index, label) {
        if (index >= 0 && index < visible.length) map[visible[index].id] = label;
      });
      if (map.isEmpty) return;
      chatGroups = map;
      await store.saveGroups(signature, map);
      notifyListeners();
    } on AiException {
      // No sections is a fine outcome.
    }
  }

  Future<ChatAiSettings> settingsOf(String chatId) async {
    final cached = _chatSettings[chatId];
    if (cached != null) return cached;
    final loaded = await aiSettings.of(chatId);
    _chatSettings[chatId] = loaded;
    return loaded;
  }

  Future<void> saveChatSettings(String chatId, ChatAiSettings settings) async {
    _chatSettings[chatId] = settings;
    await aiSettings.save(chatId, settings);
    notifyListeners();
  }

  String? cachedTranslation(String messageId) => store.translationOf(messageId);

  Future<void> cacheTranslation(String messageId, String text) => store.saveTranslation(messageId, text);

  /// Three of his own messages are enough; they stay on the phone until a
  /// writing prompt needs them.
  List<String> styleSampleList() => styleSamples
      .split('\n')
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();

  Future<void> saveStyleSamples(List<String> samples) async {
    styleSamples = samples.map((e) => e.trim()).where((e) => e.isNotEmpty).take(5).join('\n');
    await store.setStyleSamples(styleSamples);
    notifyListeners();
  }

  /// A chat where the last word is theirs, and it has been sitting for a while.
  bool waitingOnMe(ChatItem chat) {
    final list = messagesOf(chat.id);
    final last = list.isNotEmpty ? list.last : null;
    final fromMe = last != null ? last.senderId == me?.id : chat.lastSenderId == me?.id;
    if (fromMe) return false;
    final at = last?.createdAt ?? chat.lastAt;
    if (at == null) return false;
    return DateTime.now().difference(at) > const Duration(minutes: 20);
  }

  Future<void> markAiNoticeSeen() async {
    if (aiNoticeSeen) return;
    aiNoticeSeen = true;
    await store.setAiNoticeSeen();
    notifyListeners();
  }

  Future<void> setAiAuto(bool value) async {
    aiAuto = value;
    await store.setAiAuto(value);
    notifyListeners();
    if (value) {
      unawaited(refreshDigest());
      unawaited(refreshGroups());
    }
  }

  Future<void> setNotifyEnabled(bool value) async {
    notifyEnabled = value;
    await store.setNotifyEnabled(value);
    notifyListeners();
  }

  Future<void> setAwayUntil(DateTime? until) async {
    awayUntil = until;
    await store.setAwayUntil(until);
    notifyListeners();
  }

  /// While away mode is on, answer incoming 1:1 messages in his voice. Never
  /// touches groups, the official account, or a message that looks like a lure.
  Future<void> _maybeAutoReply(String chatId, List<Message> incoming) async {
    final until = awayUntil;
    if (until == null || !until.isAfter(DateTime.now())) return;
    if (!aiAuto) return;
    final settings = await settingsOf(chatId);
    if (!settings.autoReply) return;
    final chat = chatById(chatId);
    if (chat == null || chat.isGroup || chat.isAssistant) return;
    final last = _lastAutoReply[chatId];
    if (last != null && DateTime.now().difference(last) < const Duration(minutes: 20)) return;
    final fresh = incoming.last;
    final body = fresh.body.trim();
    if (body.isEmpty) return;
    if (Safety.riskOf(body) != null) return;
    _lastAutoReply[chatId] = DateTime.now();
    try {
      final reply = await ai.awayReply(messagesOf(chatId), myId: me?.id ?? '');
      if (reply.trim().isEmpty) return;
      final saved = await api.sendText(chatId, reply.trim());
      if (saved == null) return;
      _messages[chatId] = [...(_messages[chatId] ?? const <Message>[]), saved];
      autoSent.add(saved.id);
      await store.addAutoSentId(saved.id);
      await store.saveMessages(chatId, [saved]);
      unawaited(refreshChats(quiet: true));
      notifyListeners();
    } on ApiException {
      // It will not retry by itself; he still sees the message.
    } on AiException {
      // Same: no reply is better than a wrong one.
    }
  }

  // ---- outbox -----------------------------------------------------------

  Future<void> _restoreOutbox() async {
    final items = await store.outbox();
    for (final item in items) {
      final list = List<Message>.of(_messages[item.chatId] ?? const []);
      if (list.any((m) => m.id == item.localId)) continue;
      list.add(Message(
        id: item.localId,
        conversationId: item.chatId,
        senderId: me?.id ?? '',
        senderName: me?.displayName ?? '',
        body: item.body,
        createdAt: item.createdAt,
        state: SendState.sending,
      ));
      _messages[item.chatId] = list;
    }
  }

  Future<void> _flushOutbox() async {
    final items = await store.outbox();
    if (items.isEmpty) return;
    for (final item in items) {
      try {
        final saved = item.imagePath != null
            ? await api.sendImage(item.chatId, item.imagePath!, caption: item.body)
            : await api.sendText(item.chatId, item.body, replyToId: item.replyToId);
        if (saved != null) _replaceLocal(item.chatId, item.localId, saved);
        await store.dequeue(item.localId);
        _setOnline(true);
      } on ApiException catch (e) {
        if (e.isNetwork) {
          _setOnline(false);
          await store.bumpTries(item.localId);
          return;
        }
        // The server refused it: stop retrying and show it as failed.
        _markFailed(item.chatId, item.localId);
        await store.dequeue(item.localId);
      }
    }
    unawaited(refreshChats(quiet: true));
  }

  // ---- misc actions -----------------------------------------------------

  Future<String?> openDirect(String userId) async {
    try {
      final id = await api.openDirect(userId);
      await refreshChats(quiet: true);
      return id.isEmpty ? null : id;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  Future<String?> createGroup(String title, List<String> memberIds, {bool onlyAdminsPost = false}) async {
    try {
      final id = await api.createGroup(title, memberIds, onlyAdminsPost: onlyAdminsPost);
      await refreshChats(quiet: true);
      return id.isEmpty ? null : id;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  Future<GroupInfo?> loadGroupInfo(String chatId) async {
    try {
      final info = await api.groupInfo(chatId);
      groupInfos[chatId] = info;
      notifyListeners();
      return info;
    } on ApiException {
      return groupInfos[chatId];
    }
  }

  /// Returns null on success, else an Arabic message.
  Future<String?> leaveGroup(String chatId) async {
    try {
      await api.leaveGroup(chatId);
      chats = chats.where((c) => c.id != chatId).toList();
      _messages.remove(chatId);
      groupInfos.remove(chatId);
      await store.clearChatCache(chatId);
      notifyListeners();
      unawaited(refreshChats(quiet: true));
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  Future<void> setMuted(String chatId, bool muted) async {
    final index = chats.indexWhere((c) => c.id == chatId);
    if (index >= 0) {
      chats = List.of(chats)..[index] = chats[index].copyWith(muted: muted);
      notifyListeners();
    }
    try {
      await api.mute(chatId, muted);
    } on ApiException {
      unawaited(refreshChats(quiet: true));
    }
  }

  Future<void> setArchived(String chatId, bool archived) async {
    chats = chats.where((c) => c.id != chatId).toList();
    notifyListeners();
    try {
      await api.archive(chatId, archived);
    } on ApiException {
      unawaited(refreshChats(quiet: true));
    }
  }

  Future<String?> saveProfile({String? displayName, bool? readReceipts, bool? lastSeenVisible}) async {
    try {
      final updated = await api.updateMe({
        if (displayName != null) 'display_name': displayName,
        if (readReceipts != null) 'read_receipts': readReceipts,
        if (lastSeenVisible != null) 'last_seen_visible': lastSeenVisible,
      });
      me = updated;
      await store.saveMe(updated);
      notifyListeners();
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  // ---- polling ----------------------------------------------------------

  void _startPolling() {
    _timer?.cancel();
    _tick = 0;
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => _poll());
  }

  Future<void> _poll() async {
    if (_busy || token == null) return;
    _busy = true;
    try {
      _tick++;
      final open = openChatId;
      if (open != null) await refreshMessages(open, quiet: true);
      if (open == null || _tick % 2 == 0) {
        await refreshChats(quiet: true);
        // New messages in other chats ride on the chat list refresh.
        if (open == null) {
          for (final chat in chats.where((c) => c.unread > 0).take(3)) {
            await refreshMessages(chat.id, quiet: true);
          }
        }
      }
      await _flushOutbox();
    } finally {
      _busy = false;
    }
  }

  void pausePolling() {
    _timer?.cancel();
    _timer = null;
  }

  void resumePolling() {
    if (token == null) return;
    _startPolling();
    unawaited(_poll());
  }

  void _setOnline(bool value) {
    if (online == value) return;
    online = value;
    notifyListeners();
  }

  void _sortChats() {
    chats.sort((a, b) {
      final at = a.lastAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bt = b.lastAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      return bt.compareTo(at);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
