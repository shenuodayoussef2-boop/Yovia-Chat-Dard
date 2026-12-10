import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../app.dart';
import '../core/app_state.dart';
import '../core/models.dart';
import '../core/yovia_ai.dart';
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
  final _ai = YoviaAi();
  late AppState _state;

  Message? _replyTo;
  bool _sending = false;
  int _lastCount = -1;

  String? _summary;
  bool _summaryBusy = false;
  bool _draftBusy = false;
  bool _draftShown = false;
  final Map<String, String> _translations = {};
  final Set<String> _translating = {};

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

  // ---- sending ---------------------------------------------------------

  Future<void> _send() async {
    final body = _text.text.trim();
    if (body.isEmpty || _sending) return;
    setState(() => _sending = true);
    final replyId = _replyTo?.id;
    _text.clear();
    setState(() {
      _replyTo = null;
      _draftShown = false;
    });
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

  // ---- Yovia AI --------------------------------------------------------

  String get _peerName => _state.chatById(widget.chatId)?.displayName ?? 'المحادثة';
  String get _myName => _state.me?.displayName ?? 'أنا';

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openAiMenu() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: YoviaColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const _SheetHandle(),
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: Row(
                children: [
                  Icon(Icons.auto_awesome_rounded, size: 18, color: YoviaColors.gold),
                  SizedBox(width: 8),
                  Text(
                    'يوفيا AI',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: YoviaColors.text),
                  ),
                ],
              ),
            ),
            ListTile(
              leading: const Icon(Icons.summarize_outlined, color: YoviaColors.goldSoft),
              title: const Text('لخّص المحادثة', style: TextStyle(fontSize: 15.5)),
              subtitle: const Text('سطرين يفهموك إيه اللي حصل',
                  style: TextStyle(fontSize: 12, color: YoviaColors.muted)),
              onTap: () => Navigator.of(context).pop('summary'),
            ),
            ListTile(
              leading: const Icon(Icons.edit_note_rounded, color: YoviaColors.goldSoft),
              title: const Text('اقترح رد', style: TextStyle(fontSize: 15.5)),
              subtitle: const Text('رد جاهز بصوتك تعدّله قبل الإرسال',
                  style: TextStyle(fontSize: 12, color: YoviaColors.muted)),
              onTap: () => Navigator.of(context).pop('draft'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (choice == 'summary') await _summarize();
    if (choice == 'draft') await _draftReply();
  }

  Future<void> _summarize() async {
    if (_summaryBusy) return;
    final messages = _state.messagesOf(widget.chatId);
    if (messages.where((m) => !m.deleted && m.body.trim().isNotEmpty).isEmpty) {
      _snack('مفيش رسايل كفاية عشان يتلخص');
      return;
    }
    setState(() => _summaryBusy = true);
    try {
      final text = await _ai.summarize(messages, me: _myName, peer: _peerName);
      if (!mounted) return;
      setState(() => _summary = text);
    } on AiException catch (e) {
      _snack(e.message);
    } finally {
      if (mounted) setState(() => _summaryBusy = false);
    }
  }

  Future<void> _draftReply() async {
    if (_draftBusy) return;
    final messages = _state.messagesOf(widget.chatId);
    if (messages.where((m) => !m.deleted && m.body.trim().isNotEmpty).isEmpty) {
      _snack('مفيش رسايل يرد عليها');
      return;
    }
    setState(() => _draftBusy = true);
    try {
      final text = await _ai.draftReply(messages, me: _myName, peer: _peerName);
      if (!mounted) return;
      _text.text = text;
      _text.selection = TextSelection.collapsed(offset: _text.text.length);
      setState(() {
        _draftShown = true;
        _replyTo = null;
      });
    } on AiException catch (e) {
      _snack(e.message);
    } finally {
      if (mounted) setState(() => _draftBusy = false);
    }
  }

  Future<void> _translate(Message message) async {
    if (_translating.contains(message.id)) return;
    if (_translations.containsKey(message.id)) {
      setState(() => _translations.remove(message.id));
      return;
    }
    setState(() => _translating.add(message.id));
    try {
      final text = await _ai.translate(message.body);
      if (!mounted) return;
      setState(() => _translations[message.id] = text);
    } on AiException catch (e) {
      _snack(e.message);
    } finally {
      if (mounted) setState(() => _translating.remove(message.id));
    }
  }

  Future<void> _openMessageMenu(Message message) async {
    final hasTranslation = _translations.containsKey(message.id);
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: YoviaColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const _SheetHandle(),
            if (message.body.trim().isNotEmpty && !message.deleted)
              ListTile(
                leading: const Icon(Icons.translate_rounded, color: YoviaColors.goldSoft),
                title: Text(hasTranslation ? 'إخفاء الترجمة' : 'ترجمة الرسالة',
                    style: const TextStyle(fontSize: 15.5)),
                onTap: () => Navigator.of(context).pop('translate'),
              ),
            ListTile(
              leading: const Icon(Icons.reply_rounded, color: YoviaColors.goldSoft),
              title: const Text('رد', style: TextStyle(fontSize: 15.5)),
              onTap: () => Navigator.of(context).pop('reply'),
            ),
            if (message.body.trim().isNotEmpty)
              ListTile(
                leading: const Icon(Icons.copy_rounded, color: YoviaColors.goldSoft),
                title: const Text('نسخ', style: TextStyle(fontSize: 15.5)),
                onTap: () => Navigator.of(context).pop('copy'),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    switch (action) {
      case 'translate':
        await _translate(message);
      case 'reply':
        setState(() => _replyTo = message);
      case 'copy':
        await Clipboard.setData(ClipboardData(text: message.body));
        _snack('اتنسخت');
    }
  }

  // ---- build -----------------------------------------------------------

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
          IconButton(
            tooltip: 'يوفيا AI',
            onPressed: (_summaryBusy || _draftBusy) ? null : _openAiMenu,
            icon: (_summaryBusy || _draftBusy)
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: YoviaColors.gold),
                  )
                : const Icon(Icons.auto_awesome_rounded, color: YoviaColors.gold),
          ),
          PopupMenuButton<String>(
            color: YoviaColors.surface2,
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (value) {
              if (value == 'mute') {
                _state.setMuted(widget.chatId, !(chat?.muted ?? false));
              } else if (value == 'archive') {
                _state.setArchived(widget.chatId, true);
                Navigator.of(context).maybePop();
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'mute',
                child: Text(chat?.muted == true ? 'إلغاء كتم المحادثة' : 'كتم المحادثة'),
              ),
              const PopupMenuItem(value: 'archive', child: Text('أرشفة المحادثة')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          ConnectionBanner(online: state.online),
          if (_summary != null || _summaryBusy)
            _SummaryCard(
              busy: _summaryBusy,
              text: _summary,
              onClose: () => setState(() => _summary = null),
            ),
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
                            translation: _translations[message.id],
                            translating: _translating.contains(message.id),
                            onLongPress: () => _openMessageMenu(message),
                          ),
                        ],
                      );
                    },
                  ),
          ),
          _Composer(
            controller: _text,
            replyTo: _replyTo,
            draftShown: _draftShown,
            sending: _sending,
            onCancelReply: () => setState(() => _replyTo = null),
            onClearDraft: () {
              _text.clear();
              setState(() => _draftShown = false);
            },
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
}

class _SheetHandle extends StatelessWidget {
  const _SheetHandle();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 38,
      height: 4,
      margin: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(color: YoviaColors.hair, borderRadius: BorderRadius.circular(2)),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.busy, required this.text, required this.onClose});

  final bool busy;
  final String? text;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: const Color(0xFF17150F),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x33C9A14A)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2, left: 10),
            child: Icon(Icons.auto_awesome_rounded, size: 16, color: YoviaColors.gold),
          ),
          Expanded(
            child: busy
                ? const Text(
                    'يوفيا بيقرا المحادثة…',
                    style: TextStyle(fontSize: 13.5, color: YoviaColors.muted),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'ملخص يوفيا',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: YoviaColors.goldSoft,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        text ?? '',
                        style: const TextStyle(fontSize: 14, height: 1.55, color: YoviaColors.text),
                      ),
                    ],
                  ),
          ),
          IconButton(
            onPressed: onClose,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close_rounded, size: 16, color: YoviaColors.muted),
          ),
        ],
      ),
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
    required this.onLongPress,
    this.translation,
    this.translating = false,
  });

  final Message message;
  final bool mine;
  final bool showSender;
  final VoidCallback onLongPress;
  final String? translation;
  final bool translating;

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
        onLongPress: onLongPress,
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
              if (translation != null)
                Container(
                  margin: const EdgeInsets.only(top: 7),
                  padding: const EdgeInsets.only(top: 6),
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: YoviaColors.hair)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(left: 6, top: 1),
                        child: Icon(Icons.translate_rounded, size: 12, color: YoviaColors.goldSoft),
                      ),
                      Flexible(
                        child: Text(
                          translation!,
                          style: const TextStyle(
                            fontSize: 13.5,
                            height: 1.5,
                            color: YoviaColors.goldSoft,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else if (translating)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(
                    'بيترجم…',
                    style: TextStyle(fontSize: 12, color: YoviaColors.muted),
                  ),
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
    required this.draftShown,
    required this.sending,
    required this.onCancelReply,
    required this.onClearDraft,
    required this.onSend,
    required this.onPickImage,
  });

  final TextEditingController controller;
  final Message? replyTo;
  final bool draftShown;
  final bool sending;
  final VoidCallback onCancelReply;
  final VoidCallback onClearDraft;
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
            if (draftShown)
              Container(
                padding: const EdgeInsets.fromLTRB(14, 8, 8, 0),
                child: Row(
                  children: [
                    const Icon(Icons.auto_awesome_rounded, size: 13, color: YoviaColors.gold),
                    const SizedBox(width: 6),
                    const Expanded(
                      child: Text(
                        'مسودة من يوفيا، عدّلها قبل الإرسال',
                        style: TextStyle(fontSize: 11.5, color: YoviaColors.goldSoft),
                      ),
                    ),
                    IconButton(
                      onPressed: onClearDraft,
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.close_rounded, size: 16, color: YoviaColors.muted),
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
