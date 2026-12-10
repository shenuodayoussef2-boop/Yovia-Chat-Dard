/// Data shapes returned by the Yovia Chat PHP API.
library;

class User {
  final String id;
  final String? phone;
  final String displayName;
  final String? username;
  final String? avatarUrl;
  final bool isAssistant;
  final bool readReceipts;
  final bool lastSeenVisible;

  const User({
    required this.id,
    required this.displayName,
    this.phone,
    this.username,
    this.avatarUrl,
    this.isAssistant = false,
    this.readReceipts = true,
    this.lastSeenVisible = true,
  });

  factory User.fromJson(Map<String, dynamic> j) => User(
        id: (j['id'] ?? '').toString(),
        phone: j['phone']?.toString(),
        displayName: (j['display_name'] ?? j['username'] ?? '').toString(),
        username: j['username']?.toString(),
        avatarUrl: j['avatar_url']?.toString() ?? j['avatarUrl']?.toString(),
        isAssistant: j['is_assistant'] == true,
        readReceipts: j['read_receipts'] != false,
        lastSeenVisible: j['last_seen_visible'] != false,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'phone': phone,
        'display_name': displayName,
        'username': username,
        'avatar_url': avatarUrl,
        'is_assistant': isAssistant,
        'read_receipts': readReceipts,
        'last_seen_visible': lastSeenVisible,
      };

  String get initial {
    final t = displayName.trim();
    return t.isEmpty ? '؟' : t.substring(0, 1).toUpperCase();
  }
}

class ChatItem {
  final String id;
  final String kind; // direct | group
  final String title;
  final String displayName;
  final String? avatarUrl;
  final String? otherUserId;
  final String? lastBody;
  final String? lastImageUrl;
  final DateTime? lastAt;
  final String? lastSenderId;
  final int unread;
  final bool muted;
  final bool archived;
  final bool isAssistant;

  const ChatItem({
    required this.id,
    required this.kind,
    required this.title,
    required this.displayName,
    this.avatarUrl,
    this.otherUserId,
    this.lastBody,
    this.lastImageUrl,
    this.lastAt,
    this.lastSenderId,
    this.unread = 0,
    this.muted = false,
    this.archived = false,
    this.isAssistant = false,
  });

  bool get isGroup => kind == 'group';

  factory ChatItem.fromJson(Map<String, dynamic> j) => ChatItem(
        id: (j['id'] ?? '').toString(),
        kind: (j['kind'] ?? 'direct').toString(),
        title: (j['title'] ?? '').toString(),
        displayName: (j['display_name'] ?? j['title'] ?? '').toString(),
        avatarUrl: j['display_avatar_url']?.toString(),
        otherUserId: j['other_user_id']?.toString(),
        lastBody: j['last_body']?.toString(),
        lastImageUrl: j['last_image_url']?.toString(),
        lastAt: _date(j['last_at'] ?? j['updated_at']),
        lastSenderId: j['last_sender_id']?.toString(),
        unread: int.tryParse('${j['unread'] ?? 0}') ?? 0,
        muted: j['muted'] == true,
        archived: j['archived'] == true,
        isAssistant: j['is_assistant'] == true,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind,
        'title': title,
        'display_name': displayName,
        'display_avatar_url': avatarUrl,
        'other_user_id': otherUserId,
        'last_body': lastBody,
        'last_image_url': lastImageUrl,
        'last_at': lastAt?.toIso8601String(),
        'last_sender_id': lastSenderId,
        'unread': unread,
        'muted': muted,
        'archived': archived,
        'is_assistant': isAssistant,
      };

  ChatItem copyWith({
    String? displayName,
    String? lastBody,
    String? lastImageUrl,
    DateTime? lastAt,
    String? lastSenderId,
    int? unread,
    bool? muted,
    bool? archived,
    String? avatarUrl,
  }) =>
      ChatItem(
        id: id,
        kind: kind,
        title: title,
        displayName: displayName ?? this.displayName,
        avatarUrl: avatarUrl ?? this.avatarUrl,
        otherUserId: otherUserId,
        lastBody: lastBody ?? this.lastBody,
        lastImageUrl: lastImageUrl ?? this.lastImageUrl,
        lastAt: lastAt ?? this.lastAt,
        lastSenderId: lastSenderId ?? this.lastSenderId,
        unread: unread ?? this.unread,
        muted: muted ?? this.muted,
        archived: archived ?? this.archived,
        isAssistant: isAssistant,
      );
}

class ReplyPreview {
  final String id;
  final String? sender;
  final String body;
  final bool image;
  final bool deleted;

  const ReplyPreview({
    required this.id,
    required this.sender,
    required this.body,
    required this.image,
    required this.deleted,
  });

  factory ReplyPreview.fromJson(Map<String, dynamic> j) => ReplyPreview(
        id: (j['id'] ?? '').toString(),
        sender: j['sender']?.toString(),
        body: (j['body'] ?? '').toString(),
        image: j['image'] == true,
        deleted: j['deleted'] == true,
      );

  Map<String, dynamic> toJson() =>
      {'id': id, 'sender': sender, 'body': body, 'image': image, 'deleted': deleted};
}

/// Delivery state of a message I sent.
enum SendState { sent, sending, failed }

class Message {
  final String id;
  final String conversationId;
  final String senderId;
  final String senderName;
  final bool isAssistant;
  final String body;
  final String? imageUrl;
  final String? fileUrl;
  final String? fileName;
  final bool sticker;
  final bool deleted;
  final DateTime createdAt;
  final ReplyPreview? reply;
  final bool delivered;
  final bool read;
  final SendState state;
  /// Group notice rows (member_joined / member_left). Empty for ordinary messages.
  final String eventType;
  final String? eventVia;
  final String actorName;

  const Message({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.senderName,
    required this.createdAt,
    this.body = '',
    this.imageUrl,
    this.fileUrl,
    this.fileName,
    this.isAssistant = false,
    this.sticker = false,
    this.deleted = false,
    this.reply,
    this.delivered = false,
    this.read = false,
    this.state = SendState.sent,
    this.eventType = '',
    this.eventVia,
    this.actorName = '',
  });

  bool get isEvent => eventType.isNotEmpty;

  factory Message.fromJson(Map<String, dynamic> j) {
    final ev = j['event'] is Map ? Map<String, dynamic>.from(j['event'] as Map) : null;
    final isEv = j['kind'] == 'event' && ev != null;
    return Message._from(j, isEv ? ev : null);
  }

  factory Message._from(Map<String, dynamic> j, Map<String, dynamic>? ev) => Message(
        eventType: (ev?['type'] ?? '').toString(),
        eventVia: ev?['via']?.toString(),
        actorName: (ev?['actor_name'] ?? '').toString(),
        id: (j['id'] ?? '').toString(),
        conversationId: (j['conversation_id'] ?? '').toString(),
        senderId: (j['sender_id'] ?? '').toString(),
        senderName: (j['sender_name'] ?? '').toString(),
        isAssistant: j['is_assistant'] == true,
        body: (j['body'] ?? '').toString(),
        imageUrl: j['image_url']?.toString(),
        fileUrl: j['file_url']?.toString(),
        fileName: j['file_name']?.toString(),
        sticker: j['sticker'] == true,
        deleted: j['deleted'] == true,
        createdAt: _date(j['created_at']) ?? DateTime.now(),
        reply: j['reply'] is Map
            ? ReplyPreview.fromJson(Map<String, dynamic>.from(j['reply'] as Map))
            : null,
        delivered: j['delivered'] == true,
        read: j['read'] == true,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'conversation_id': conversationId,
        'sender_id': senderId,
        'sender_name': senderName,
        'is_assistant': isAssistant,
        'body': body,
        'image_url': imageUrl,
        'file_url': fileUrl,
        'file_name': fileName,
        'sticker': sticker,
        'deleted': deleted,
        'created_at': createdAt.toIso8601String(),
        'reply': reply?.toJson(),
        'delivered': delivered,
        'read': read,
        if (isEvent) 'kind': 'event',
        if (isEvent)
          'event': {'type': eventType, 'via': eventVia, 'actor_name': actorName},
      };

  Message copyWith({
    String? id,
    String? body,
    String? imageUrl,
    bool? delivered,
    bool? read,
    SendState? state,
    DateTime? createdAt,
  }) =>
      Message(
        id: id ?? this.id,
        conversationId: conversationId,
        senderId: senderId,
        senderName: senderName,
        isAssistant: isAssistant,
        body: body ?? this.body,
        imageUrl: imageUrl ?? this.imageUrl,
        fileUrl: fileUrl,
        fileName: fileName,
        sticker: sticker,
        deleted: deleted,
        createdAt: createdAt ?? this.createdAt,
        reply: reply,
        delivered: delivered ?? this.delivered,
        read: read ?? this.read,
        state: state ?? this.state,
        eventType: eventType,
        eventVia: eventVia,
        actorName: actorName,
      );

  bool get isPending => state != SendState.sent;
}

class Peer {
  final DateTime? deliveredAt;
  final DateTime? readAt;
  final DateTime? lastSeenAt;
  final bool readReceipts;
  final int others;

  const Peer({
    this.deliveredAt,
    this.readAt,
    this.lastSeenAt,
    this.readReceipts = true,
    this.others = 1,
  });

  factory Peer.fromJson(Map<String, dynamic> j) => Peer(
        deliveredAt: _date(j['delivered_at']),
        readAt: _date(j['read_at']),
        lastSeenAt: _date(j['last_seen_at']),
        readReceipts: j['read_receipts'] != false,
        others: int.tryParse('${j['others'] ?? 1}') ?? 1,
      );
}

DateTime? _date(dynamic v) {
  if (v == null) return null;
  if (v is num) return DateTime.fromMillisecondsSinceEpoch((v * 1000).round(), isUtc: true).toLocal();
  final s = v.toString();
  if (s.isEmpty) return null;
  return DateTime.tryParse(s)?.toLocal();
}


class GroupMember {
  const GroupMember({
    required this.userId,
    required this.displayName,
    required this.isAdmin,
    this.historyHidden = false,
  });
  final String userId;
  final String displayName;
  final bool isAdmin;
  final bool historyHidden;

  factory GroupMember.fromJson(Map<String, dynamic> j) => GroupMember(
        userId: (j['user_id'] ?? j['id'] ?? '').toString(),
        displayName: (j['display_name'] ?? j['username'] ?? '').toString(),
        isAdmin: j['is_admin'] == true || j['role'] == 'admin',
        historyHidden: j['history_hidden'] == true,
      );
}

/// Group settings and members as the server reports them for the caller.
class GroupInfo {
  const GroupInfo({required this.onlyAdminsPost, required this.isAdmin, required this.members});
  final bool onlyAdminsPost;
  final bool isAdmin;
  final List<GroupMember> members;

  /// Posting is closed for this person.
  bool get closedForMe => onlyAdminsPost && !isAdmin;

  factory GroupInfo.fromJson(Map<String, dynamic> j) {
    final conv = j['conversation'] is Map ? Map<String, dynamic>.from(j['conversation'] as Map) : j;
    final list = (j['members'] as List?) ?? (conv['members'] as List?) ?? const [];
    return GroupInfo(
      onlyAdminsPost: conv['only_admins_post'] == true || j['only_admins_post'] == true,
      isAdmin: j['is_admin'] == true || conv['is_admin'] == true,
      members: list.map((e) => GroupMember.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
    );
  }
}

class HistoryPreview {
  const HistoryPreview({required this.displayName, required this.hiddenCount});
  final String displayName;
  final int hiddenCount;
}
