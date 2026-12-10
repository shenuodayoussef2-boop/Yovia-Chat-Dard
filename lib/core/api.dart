import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'models.dart';

/// A failure coming from the API or the network.
class ApiException implements Exception {
  ApiException(this.status, this.code, this.message);

  final int? status;
  final String code;
  final String message;

  bool get isAuth => status == 401;
  bool get isNetwork => status == null;

  @override
  String toString() => message;
}

/// Thin client for the Yovia Chat PHP API that the web app already uses.
class YoviaApi {
  YoviaApi({String? base, this.token}) : base = (base ?? defaultBase).replaceAll(RegExp(r'/+$'), '');

  static const String defaultBase = 'https://yoviachat.vercel.app';

  final String base;
  String? token;

  final http.Client _client = http.Client();

  Map<String, String> get _headers => {
        'Accept': 'application/json',
        'Accept-Language': 'ar',
        if (token != null && token!.isNotEmpty) 'Authorization': 'Bearer $token',
      };

  Uri _uri(String path, [Map<String, dynamic>? query]) {
    final uri = Uri.parse('$base$path');
    if (query == null || query.isEmpty) return uri;
    return uri.replace(queryParameters: query.map((k, v) => MapEntry(k, '$v')));
  }

  Future<Map<String, dynamic>> _json(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? query,
  }) async {
    final req = http.Request(method, _uri(path, query))..headers.addAll(_headers);
    if (body != null) {
      req.headers['Content-Type'] = 'application/json; charset=utf-8';
      req.body = jsonEncode(body);
    }
    final http.Response res;
    try {
      final streamed = await _client.send(req).timeout(const Duration(seconds: 25));
      res = await http.Response.fromStream(streamed);
    } on TimeoutException {
      throw ApiException(null, 'offline', 'السيرفر مش بيرد، جرب تاني');
    } on SocketException {
      throw ApiException(null, 'offline', 'مفيش اتصال بالإنترنت');
    } on http.ClientException {
      throw ApiException(null, 'offline', 'مفيش اتصال بالإنترنت');
    }

    dynamic data;
    final text = res.body;
    if (text.isNotEmpty) {
      try {
        data = jsonDecode(text);
      } catch (_) {
        data = null;
      }
    }
    if (res.statusCode >= 400) {
      String code = 'error';
      String message = 'حصلت مشكلة، جرب تاني';
      if (data is Map) {
        final err = data['error'];
        if (err is Map) {
          code = (err['code'] ?? code).toString();
          message = (err['message'] ?? message).toString();
        }
      }
      throw ApiException(res.statusCode, code, message);
    }
    return data is Map<String, dynamic> ? data : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> _multipart(
    String path, {
    required String field,
    required String filePath,
    String? filename,
    Map<String, String> extra = const {},
  }) async {
    final req = http.MultipartRequest('POST', _uri(path))..headers.addAll(_headers);
    req.fields.addAll(extra);
    req.files.add(await http.MultipartFile.fromPath(field, filePath, filename: filename));
    final http.Response res;
    try {
      final streamed = await _client.send(req).timeout(const Duration(seconds: 60));
      res = await http.Response.fromStream(streamed);
    } on SocketException {
      throw ApiException(null, 'offline', 'مفيش اتصال بالإنترنت');
    } on http.ClientException {
      throw ApiException(null, 'offline', 'مفيش اتصال بالإنترنت');
    }
    dynamic data;
    if (res.body.isNotEmpty) {
      try {
        data = jsonDecode(res.body);
      } catch (_) {}
    }
    if (res.statusCode >= 400) {
      String code = 'error';
      String message = 'مش قادرين نرفع الملف';
      if (data is Map && data['error'] is Map) {
        code = (data['error']['code'] ?? code).toString();
        message = (data['error']['message'] ?? message).toString();
      }
      throw ApiException(res.statusCode, code, message);
    }
    return data is Map<String, dynamic> ? data : <String, dynamic>{};
  }

  // ---- auth -------------------------------------------------------------

  Future<({String token, User user, List<String> recoveryCodes})> login({
    required String identifier,
    required String password,
  }) async {
    final res = await _json('POST', '/api/auth/login', body: {
      'identifier': identifier,
      'password': password,
    });
    return (
      token: (res['token'] ?? '').toString(),
      user: User.fromJson(Map<String, dynamic>.from(res['user'] as Map? ?? {})),
      recoveryCodes: const <String>[],
    );
  }

  Future<({String token, User user, List<String> recoveryCodes})> register({
    required String phone,
    required String password,
    required String displayName,
    String? username,
  }) async {
    final res = await _json('POST', '/api/auth/register', body: {
      'phone': phone,
      'password': password,
      'display_name': displayName,
      if (username != null && username.isNotEmpty) 'username': username,
    });
    final codes = (res['recovery_codes'] as List?)?.map((e) => e.toString()).toList() ?? const <String>[];
    return (
      token: (res['token'] ?? '').toString(),
      user: User.fromJson(Map<String, dynamic>.from(res['user'] as Map? ?? {})),
      recoveryCodes: codes,
    );
  }

  Future<User> me() async {
    final res = await _json('GET', '/api/me');
    return User.fromJson(Map<String, dynamic>.from(res['user'] as Map? ?? {}));
  }

  Future<User> updateMe(Map<String, dynamic> body) async {
    final res = await _json('PATCH', '/api/me', body: body);
    return User.fromJson(Map<String, dynamic>.from(res['user'] as Map? ?? {}));
  }

  // ---- chats ------------------------------------------------------------

  Future<List<ChatItem>> chats() async {
    final res = await _json('GET', '/api/chats');
    final list = (res['chats'] as List?) ?? const [];
    return list.map((e) => ChatItem.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }

  Future<List<Message>> messages(String chatId, {String? before, int limit = 50}) async {
    final res = await _json('GET', '/api/chats/$chatId/messages', query: {
      'limit': limit,
      if (before != null) 'before': before,
    });
    final list = (res['messages'] as List?) ?? const [];
    return list.map((e) => Message.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }

  /// One read that returns the thread and the peer state that rides with it.
  Future<({List<Message> messages, Peer peer})> thread(String chatId, {String? before, int limit = 50}) async {
    final res = await _json('GET', '/api/chats/$chatId/messages', query: {
      'limit': limit,
      if (before != null) 'before': before,
    });
    final list = (res['messages'] as List?) ?? const [];
    return (
      messages: list.map((e) => Message.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
      peer: Peer.fromJson(Map<String, dynamic>.from(res['peer'] as Map? ?? {})),
    );
  }

  Future<Message?> sendText(String chatId, String body, {String? replyToId}) async {
    final res = await _json('POST', '/api/chats/$chatId/messages', body: {
      'body': body,
      if (replyToId != null) 'reply_to_id': replyToId,
    });
    if (res['message'] is Map) {
      return Message.fromJson(Map<String, dynamic>.from(res['message'] as Map));
    }
    return null;
  }

  Future<Message?> sendImage(String chatId, String path, {String? caption, String? replyToId}) async {
    final res = await _multipart(
      '/api/chats/$chatId/images',
      field: 'file',
      filePath: path,
      extra: {
        if (caption != null && caption.isNotEmpty) 'body': caption,
        if (replyToId != null) 'reply_to_id': replyToId,
      },
    );
    if (res['message'] is Map) {
      return Message.fromJson(Map<String, dynamic>.from(res['message'] as Map));
    }
    return null;
  }

  Future<void> markRead(String chatId) => _json('POST', '/api/chats/$chatId/read');

  Future<String> openDirect(String userId) async {
    final res = await _json('POST', '/api/chats/direct', body: {'user_id': userId});
    return (res['conversation_id'] ?? '').toString();
  }

  Future<String> createGroup(String title, List<String> memberIds, {bool onlyAdminsPost = false}) async {
    final res = await _json('POST', '/api/chats/group', body: {
      'title': title,
      'member_ids': memberIds,
      if (onlyAdminsPost) 'only_admins_post': true,
    });
    return (res['conversation_id'] ?? '').toString();
  }

  Future<({String code, String url})> invite(String chatId, {bool reset = false}) async {
    final res = reset
        ? await _json('POST', '/api/chats/$chatId/invite/reset')
        : await _json('GET', '/api/chats/$chatId/invite');
    return (code: (res['code'] ?? '').toString(), url: (res['url'] ?? '').toString());
  }

  Future<InvitePreview> invitePreview(String code) async {
    final res = await _json('GET', '/api/invites/$code');
    return InvitePreview(
      conversationId: res['conversation_id']?.toString(),
      title: (res['title'] ?? '').toString(),
      memberCount: int.tryParse('${res['member_count'] ?? 0}') ?? 0,
      alreadyMember: res['already_member'] == true,
    );
  }

  Future<String> joinInvite(String code) async {
    final res = await _json('POST', '/api/invites/$code/join');
    return (res['conversation_id'] ?? '').toString();
  }

  Future<GroupInfo> groupInfo(String chatId) async =>
      GroupInfo.fromJson(await _json('GET', '/api/chats/$chatId'));

  Future<bool> setOnlyAdminsPost(String chatId, bool value) async {
    final res = await _json('POST', '/api/chats/$chatId/settings', body: {'only_admins_post': value});
    return res['only_admins_post'] == true;
  }

  Future<HistoryPreview> historyPreview(String chatId, String userId) async {
    final res = await _json('GET', '/api/chats/$chatId/history/share', query: {'user_id': userId});
    return HistoryPreview(
      displayName: (res['display_name'] ?? '').toString(),
      hiddenCount: int.tryParse('${res['hidden_message_count'] ?? 0}') ?? 0,
    );
  }

  /// Only ever called after the admin confirmed this exact person on screen.
  Future<void> shareHistory(String chatId, String userId) =>
      _json('POST', '/api/chats/$chatId/history/share', body: {'user_id': userId, 'confirm': true});

  Future<void> leaveGroup(String chatId) => _json('POST', '/api/chats/$chatId/leave');

  Future<List<User>> users(String query) async {
    final res = await _json('GET', '/api/users', query: {'q': query});
    final list = (res['users'] as List?) ?? const [];
    return list.map((e) => User.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }

  Future<void> mute(String chatId, bool muted) =>
      _json('POST', '/api/chats/$chatId/mute', body: {'muted': muted});

  Future<void> archive(String chatId, bool archived) =>
      _json('POST', '/api/chats/$chatId/archive', body: {'archived': archived});

  Future<void> deleteMessage(String chatId, String messageId) =>
      _json('DELETE', '/api/chats/$chatId/messages/$messageId');

  Future<bool> health() async {
    try {
      final res = await _json('GET', '/api/health');
      return res['ok'] == true;
    } catch (_) {
      return false;
    }
  }
}


class InvitePreview {
  const InvitePreview({
    required this.conversationId,
    required this.title,
    required this.memberCount,
    required this.alreadyMember,
  });
  final String? conversationId;
  final String title;
  final int memberCount;
  final bool alreadyMember;
}

/// Pulls the invite code out of a pasted link (".../#/join/<code>", with or
/// without the host) or a bare code. Returns null when it does not look like one.
String? inviteCodeFrom(String input) {
  final t = input.trim();
  if (t.isEmpty) return null;
  final m = RegExp(r'/join/([A-Za-z0-9_\-]{16,64})').firstMatch(t);
  if (m != null) return m.group(1);
  if (RegExp(r'^[0-9a-f]{24}$').hasMatch(t)) return t;
  return null;
}
