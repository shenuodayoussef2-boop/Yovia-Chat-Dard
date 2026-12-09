import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../app.dart';
import '../core/app_state.dart';
import '../core/models.dart';
import 'theme.dart';
import 'widgets.dart';

class ConversationScreen extends StatefulWidget {
  const ConversationScreen({super.key, required this.chatId});

  final String chatId;

  @override
  State<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends State<ConversationScreen> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  late AppState _state;
  Message? _replyTo;
  bool _sending = false;
  int _lastCount = -1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _state = AppScope.read(context);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _state.openChat(widget.chatId);
    });
  }

  @override
  void dispose() {
    _state.closeChat(widget.chatId);
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToBottom({bool animate = true}) {
    if (!_scroll.hasClients) return;
    final target = _scroll.position.maxScrollExtent;
    if (animate) {
      _scroll.animateTo(target, duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
    } else {
      _scroll.jumpTo(target);
    }
  }

  Future<void> _send() async {
    final body = _text.text.trim();
    if (body.isEmpty || _sending) return;
    setState(() => _sending = true);
    final replyId = _replyTo?.id;
    _text.clear();
    setState(() => _replyTo = null);
    final error = await _state.send(widget.chatId, body, replyToId: replyId);
    if (!mounted) return;
    setState(() => _sending = false);
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
    }
    _scrollToBottom();
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery, imageQuality: 82);
    if (picked == null || !mounted) return;
    setState(() => _sending = true);
    final error = await _state.sendImage(widget.chatId, picked.path, caption: _text.text.trim());
    if (!mounted) return;
    setState(() => _sending = false);
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
    } else {
      _text.clear();
    }
    _scrollToBottom();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final chat = state.chatById(widget.chatId);
    final messages = state.messagesOf(widget.chatId);
    final me = state.me;

    if (messages.length != _lastCount) {
      final jump = _lastCount < 0 || messages.length > _lastCount;
      _lastCount = messages.length;
      if (jump) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom(animate: _lastCount > 0));
      }
    }

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            Avatar(
              label: chat?.displayName ?? '؟',
              url: chat?.avatarUrl,
              size: 38,
              isGroup: chat?.isGroup ?? false,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    chat?.displayName ?? 'محادثة',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                  Text(
                    _subtitle(state, chat),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, color: YoviaColors.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          PopupMenuButton<String>(
            color: YoviaColors.surface2,
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (value) {
              if (value == 'mute') {
                _state.setMuted(widget.chatId, !(chat?.muted ?? false));
              } else if (value == 'archive') {
                _state.setArchived(widget.chatId, true);
                Navigator.of(context).maybePop();
              } else if (value == 'search') {
                _showSearchHint(context);
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'mute',
                child: Text(chat?.muted == true ? 'إلغاء كتم المحادثة' : 'كتم المحادثة'),
              ),
              const PopupMenuItem(value: 'archive', child: Text('أرشفة المحادثة')),
              const PopupMenuItem(value: 'search', child: Text('بحث في الرسايل')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          ConnectionBanner(online: state.online),
          Expanded(
            child: messages.isEmpty
                ? const Center(
                    child: Text(
                      'ابدأ المحادثة بأول رسالة',
                      style: TextStyle(color: YoviaColors.muted, fontSize: 14),
                    ),
                  )
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                    itemCount: messages.length,
                    itemBuilder: (context, index) {
                      final message = messages[index];
                      final previous = index > 0 ? messages[index - 1] : null;
                      final showDay = previous == null ||
                          !_sameDay(previous.createdAt, message.createdAt);
                      return Column(
                        children: [
                          if (showDay) _DayHeader(time: message.createdAt),
                          _Bubble(
                            message: message,
                            mine: message.senderId == me?.id,
                            showSender: (chat?.isGroup ?? false) && message.senderId != me?.id,
                            onReply: () => setState(() => _replyTo = message),
                          ),
                        ],
                      );
                    },
                  ),
          ),
          _Composer(
            controller: _text,
            replyTo: _replyTo,
            sending: _sending,
            online: state.online,
            onCancelReply: () => setState(() => _replyTo = null),
            onSend: _send,
            onPickImage: _pickImage,
          ),
        ],
      ),
    );
  }

  String _subtitle(AppState state, ChatItem? chat) {
    if (chat == null) return 'يوفيا شات';
    if (chat.isGroup) return 'جروب على يوفيا';
    if (chat.isAssistant) return 'حساب يوفيا الرسمي';
    final peer = state.peers[widget.chatId];
    if (peer?.lastSeenAt != null) return 'آخر ظهور ${formatChatTime(peer!.lastSeenAt)}';
    return state.online ? 'متصل' : 'مفيش اتصال';
  }

  bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  void _showSearchHint(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('البحث جوه المحادثة جاي في التحديث اللي بعده')),
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.time});

  final DateTime time;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: YoviaColors.surface,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: YoviaColors.hair),
        ),
        child: Text(
          formatDayHeader(time),
          style: const TextStyle(fontSize: 11.5, color: YoviaColors.muted),
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.message,
    required this.mine,
    required this.showSender,
    required this.onReply,
  });

  final Message message;
  final bool mine;
  final bool showSender;
  final VoidCallback onReply;

  @override
  Widget build(BuildContext context) {
    final maxWidth = MediaQuery.of(context).size.width * 0.78;
    final radius = BorderRadius.only(
      topLeft: const Radius.circular(16),
      topRight: const Radius.circular(16),
      bottomLeft: Radius.circular(mine ? 16 : 5),
      bottomRight: Radius.circular(mine ? 5 : 16),
    );

    return Align(
      alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: GestureDetector(
        onLongPress: onReply,
        child: Container(
          constraints: BoxConstraints(maxWidth: maxWidth),
          margin: const EdgeInsets.symmetric(vertical: 2.5),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 7),
          decoration: BoxDecoration(
            color: mine ? YoviaColors.outgoing : YoviaColors.surface2,
            borderRadius: radius,
            border: Border.all(
              color: mine ? const Color(0x33C9A14A) : YoviaColors.hair,
              width: 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showSender)
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    message.senderName,
                    style: const TextStyle(fontSize: 12, color: YoviaColors.goldSoft, fontWeight: FontWeight.w600),
                  ),
                ),
              if (message.reply != null) _ReplyStrip(reply: message.reply!),
              if (message.imageUrl != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.network(
                      message.imageUrl!,
                      width: maxWidth * 0.8,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                    ),
                  ),
                ),
              if (message.deleted)
                const Text(
                  'رسالة اتحذفت',
                  style: TextStyle(fontSize: 14.5, fontStyle: FontStyle.italic, color: YoviaColors.muted),
                )
              else if (message.body.isNotEmpty)
                Text(
                  message.body,
                  style: const TextStyle(fontSize: 15.2, height: 1.45, color: YoviaColors.text),
                ),
              const SizedBox(height: 3),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    formatClock(message.createdAt),
                    style: const TextStyle(fontSize: 10.5, color: YoviaColors.muted),
                  ),
                  if (mine) ...[
                    const SizedBox(width: 4),
                    _Ticks(state: message.state, read: message.read, delivered: message.delivered),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReplyStrip extends StatelessWidget {
  const _ReplyStrip({required this.reply});

  final ReplyPreview reply;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0x14C9A14A),
        borderRadius: BorderRadius.circular(8),
        border: const Border(right: BorderSide(color: YoviaColors.gold, width: 2.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (reply.sender != null)
            Text(
              reply.sender!,
              style: const TextStyle(fontSize: 11.5, color: YoviaColors.goldSoft, fontWeight: FontWeight.w600),
            ),
          Text(
            reply.deleted ? 'رسالة اتحذفت' : (reply.body.isNotEmpty ? reply.body : '📷 صورة'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12.5, color: YoviaColors.muted),
          ),
        ],
      ),
    );
  }
}

class _Ticks extends StatelessWidget {
  const _Ticks({required this.state, required this.read, required this.delivered});

  final SendState state;
  final bool read;
  final bool delivered;

  @override
  Widget build(BuildContext context) {
    if (state == SendState.sending) {
      return const Icon(Icons.schedule_rounded, size: 13, color: YoviaColors.muted);
    }
    if (state == SendState.failed) {
      return const Icon(Icons.error_outline_rounded, size: 14, color: YoviaColors.danger);
    }
    if (read) {
      return const Icon(Icons.done_all_rounded, size: 15, color: YoviaColors.gold);
    }
    return Icon(
      delivered ? Icons.done_all_rounded : Icons.done_rounded,
      size: 15,
      color: YoviaColors.muted,
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.replyTo,
    required this.sending,
    required this.online,
    required this.onCancelReply,
    required this.onSend,
    required this.onPickImage,
  });

  final TextEditingController controller;
  final Message? replyTo;
  final bool sending;
  final bool online;
  final VoidCallback onCancelReply;
  final Future<void> Function() onSend;
  final Future<void> Function() onPickImage;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: YoviaColors.surface,
        border: Border(top: BorderSide(color: YoviaColors.hair)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (replyTo != null)
              Container(
                padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
                color: YoviaColors.surface2,
                child: Row(
                  children: [
                    const Icon(Icons.reply_rounded, size: 16, color: YoviaColors.gold),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        replyTo!.body.isNotEmpty ? replyTo!.body : '📷 صورة',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5, color: YoviaColors.muted),
                      ),
                    ),
                    IconButton(
                      onPressed: onCancelReply,
                      icon: const Icon(Icons.close_rounded, size: 18, color: YoviaColors.muted),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 10, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  IconButton(
                    onPressed: onPickImage,
                    icon: const Icon(Icons.add_photo_alternate_outlined, color: YoviaColors.goldSoft),
                    tooltip: 'صورة',
                  ),
                  Expanded(
                    child: TextField(
                      controller: controller,
                      minLines: 1,
                      maxLines: 5,
                      textInputAction: TextInputAction.newline,
                      keyboardType: TextInputType.multiline,
                      style: const TextStyle(fontSize: 15.5),
                      decoration: const InputDecoration(
                        hintText: 'اكتب رسالة…',
                        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: sending ? null : () => onSend(),
                    child: Container(
                      width: 46,
                      height: 46,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: YoviaColors.gold,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: YoviaColors.gold.withValues(alpha: 0.22),
                            blurRadius: 14,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: sending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF1A1508)),
                            )
                          : const Icon(Icons.send_rounded, size: 20, color: Color(0xFF1A1508)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
