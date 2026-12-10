import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../app.dart';
import '../core/app_state.dart';
import '../core/api.dart';
import '../core/chat_settings.dart';
import '../core/extract.dart';
import '../core/models.dart';
import '../core/notify.dart';
import '../core/safety.dart';
import '../core/when_parse.dart';
import '../core/yovia_ai.dart';
import 'group_info_screen.dart';
import 'group_notice.dart';
import 'invite_sheet.dart';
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

  ChatAiSettings? _settings;
  bool _autoBusy = false;
  int _lastAutoCount = -1;

  List<String> _suggestions = const [];
  bool _suggestBusy = false;
  bool _suggestTried = false;
  bool _riskDismissed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _state = AppScope.read(context);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await _state.openChat(widget.chatId);
      if (!mounted) return;
      final settings = await _state.settingsOf(widget.chatId);
      if (!mounted) return;
      setState(() {
        _settings = settings;
        for (final m in _state.messagesOf(widget.chatId)) {
          final cached = _state.cachedTranslation(m.id);
          if (cached != null) _translations[m.id] = cached;
        }
      });
      if (_state.chatById(widget.chatId)?.isGroup ?? false) unawaited(_state.loadGroupInfo(widget.chatId));
      unawaited(_loadSuggestions());
      if (settings.autoTranslate) unawaited(_autoTranslateIncoming());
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

  bool _looksArabic(String text) => RegExp(r'[\u0600-\u06FF]').hasMatch(text);

  Future<void> _send() async {
    final typed = _text.text.trim();
    if (typed.isEmpty || _sending) return;

    // With auto-translate on, he writes Arabic and the other side reads their
    // language. He sees the exact words before they go out.
    var body = typed;
    if (_settings?.autoTranslate == true && _looksArabic(typed)) {
      setState(() => _sending = true);
      String translated;
      try {
        translated = await _ai.translate(typed);
      } on AiException catch (e) {
        if (mounted) setState(() => _sending = false);
        _snack(e.message);
        return;
      }
      if (!mounted) return;
      setState(() => _sending = false);
      final ok = await _confirmOutgoing(typed, translated);
      if (ok != true) return;
      body = translated;
    }

    setState(() => _sending = true);
    final replyId = _replyTo?.id;
    _text.clear();
    setState(() {
      _replyTo = null;
      _draftShown = false;
      _suggestions = const [];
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
            ListTile(
              leading: const Icon(Icons.record_voice_over_outlined, color: YoviaColors.goldSoft),
              title: const Text('أسلوبك في الكلام', style: TextStyle(fontSize: 15.5)),
              subtitle: Text(
                _state.styleSampleList().isEmpty
                    ? 'علّم يوفيا يكتب زي ما انت بتكتب'
                    : 'متعلّم من ${_state.styleSampleList().length} رسايل كتبتها',
                style: const TextStyle(fontSize: 12, color: YoviaColors.muted),
              ),
              onTap: () => Navigator.of(context).pop('style'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (choice == 'summary') await _summarize();
    if (choice == 'draft') await _draftReply();
    if (choice == 'style') await _teachStyle();
  }

  /// Three of his own messages are enough. They are stored on the phone and
  /// only travel with a writing prompt once AI is on.
  Future<void> _teachStyle() async {
    final meId = _state.me?.id ?? '';
    final mine = _state
        .messagesOf(widget.chatId)
        .where((m) => m.senderId == meId && !m.deleted && m.body.trim().length >= 4)
        .map((m) => m.body.trim())
        .toList();
    final samples = _state.styleSampleList();
    final seed = samples.isNotEmpty
        ? samples.join('\n')
        : (mine.length > 3 ? mine.sublist(mine.length - 3) : mine).join('\n');

    final controller = TextEditingController(text: seed);
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: YoviaColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _SheetHandle(),
                const Text(
                  'أسلوبك في الكلام',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: YoviaColors.text),
                ),
                const SizedBox(height: 6),
                const Text(
                  'حط ٣ رسايل انت كتبتها بنفسك، ويوفيا هيكتب زيك. بتفضل على التليفون، ومش بتتبعت غير لما تطلب رد.',
                  style: TextStyle(fontSize: 12, color: YoviaColors.muted, height: 1.45),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: controller,
                  minLines: 3,
                  maxLines: 6,
                  style: const TextStyle(fontSize: 14.5),
                  decoration: const InputDecoration(hintText: 'رسالة في كل سطر…'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      child: const Text('مسح'),
                    ),
                    const Spacer(),
                    FilledButton(
                      onPressed: () => Navigator.of(context).pop(true),
                      style: FilledButton.styleFrom(minimumSize: const Size(120, 46)),
                      child: const Text('احفظ'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (saved == null || !mounted) return;
    await _state.saveStyleSamples(saved ? controller.text.split('\n').toList() : const []);
    if (!mounted) return;
    _snack(saved ? 'تمام، يوفيا بقى يكتب بأسلوبك' : 'مسحت الأمثلة');
  }

  Future<void> _summarize() async {
    if (_summaryBusy) return;
    if (!await _aiAllowed(automatic: false)) return;
    final messages = _state.messagesOf(widget.chatId);
    if (messages.where((m) => !m.deleted && m.body.trim().isNotEmpty).isEmpty) {
      _snack('مفيش رسايل كفاية عشان يتلخص');
      return;
    }
    setState(() => _summaryBusy = true);
    try {
      final text = await _ai.summarize(messages, myId: _state.me?.id ?? '');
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
    if (!await _aiAllowed(automatic: false)) return;
    final messages = _state.messagesOf(widget.chatId);
    if (messages.where((m) => !m.deleted && m.body.trim().isNotEmpty).isEmpty) {
      _snack('مفيش رسايل يرد عليها');
      return;
    }
    setState(() => _draftBusy = true);
    try {
      final text = await _ai.draftReply(messages, myId: _state.me?.id ?? '', style: _state.styleSamples);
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
    if (!_translations.containsKey(message.id) && !await _aiAllowed(automatic: false)) return;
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

  Future<bool?> _confirmOutgoing(String original, String translated) {
    return showModalBottomSheet<bool>(
      context: context,
      backgroundColor: YoviaColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _SheetHandle(),
              const Text(
                'هيتبعت بالإنجليزي',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: YoviaColors.goldSoft),
              ),
              const SizedBox(height: 8),
              Text(
                translated,
                style: const TextStyle(fontSize: 15, height: 1.5, color: YoviaColors.text),
              ),
              const SizedBox(height: 10),
              Text(
                'اللي كتبته: $original',
                style: const TextStyle(fontSize: 12, color: YoviaColors.muted, height: 1.4),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      child: const Text('أعدّل'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.of(context).pop(true),
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                      child: const Text('ابعت'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _autoTranslateIncoming() async {
    if (_autoBusy || !_state.aiAuto) return;
    final messages = _state.messagesOf(widget.chatId);
    final meId = _state.me?.id;
    final todo = <Message>[];
    for (final m in messages.reversed) {
      if (m.senderId == meId || m.deleted) continue;
      final body = m.body.trim();
      if (body.isEmpty) continue;
      if (_translations.containsKey(m.id) || _translating.contains(m.id)) continue;
      todo.add(m);
      if (todo.length == 10) break;
    }
    if (todo.isEmpty) return;
    _autoBusy = true;
    setState(() {
      for (final m in todo) {
        _translating.add(m.id);
      }
    });
    try {
      final out = await _ai.translateMany(todo.map((m) => m.body).toList());
      if (!mounted) return;
      setState(() {
        for (var i = 0; i < todo.length && i < out.length; i++) {
          final text = out[i].trim();
          if (text.isEmpty) continue;
          _translations[todo[i].id] = text;
        }
      });
      for (var i = 0; i < todo.length && i < out.length; i++) {
        final text = out[i].trim();
        if (text.isEmpty) continue;
        unawaited(_state.cacheTranslation(todo[i].id, text));
      }
    } on AiException {
      // Nothing to show; the chat stays readable as it is.
    } finally {
      _autoBusy = false;
      if (mounted) {
        setState(() {
          for (final m in todo) {
            _translating.remove(m.id);
          }
        });
      }
    }
  }

  Future<void> _toggleAwayReply() async {
    final settings = _settings ?? ChatAiSettings();
    if (!settings.autoReply && !await _aiAllowed(automatic: true)) return;
    settings.autoReply = !settings.autoReply;
    await _state.saveChatSettings(widget.chatId, settings);
    if (!mounted) return;
    setState(() => _settings = settings);
    _snack(settings.autoReply
        ? 'يوفيا هيرد هنا لما وضع الغياب يبقى شغال'
        : 'يوفيا مش هيرد هنا تاني');
  }

  Future<void> _toggleAutoTranslate() async {
    final settings = _settings ?? ChatAiSettings();
    if (!settings.autoTranslate && !await _aiAllowed(automatic: true)) return;
    settings.autoTranslate = !settings.autoTranslate;
    await _state.saveChatSettings(widget.chatId, settings);
    if (!mounted) return;
    setState(() => _settings = settings);
    if (settings.autoTranslate) {
      unawaited(_autoTranslateIncoming());
      _snack('الترجمة التلقائية شغالة في المحادثة دي');
    } else {
      setState(() => _translations.clear());
      _snack('الترجمة التلقائية اتقفلت');
    }
  }

  /// Nothing automatic leaves the phone until he has seen the notice and said
  /// yes; manual actions ask once and never again.
  Future<bool> _aiAllowed({required bool automatic}) async {
    if (!_state.aiNoticeSeen) {
      final ok = await _showAiNotice(automatic: automatic);
      await _state.markAiNoticeSeen();
      await _state.setAiAuto(ok && automatic ? true : _state.aiAuto);
      if (!ok) return false;
    }
    if (automatic && !_state.aiAuto) return false;
    return true;
  }

  Future<bool> _showAiNotice({required bool automatic}) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('مساعد يوفيا'),
        content: const Text(
          'عشان يوفيا يقترح ردود أو يلخص أو يترجم، بتبعت نص آخر رسايل المحادثة لسيرفر يوفيا (Yovia AI) '
          'ويرجع بالإجابة.\n\n'
          'اللي بيتبعت: نص الرسايل بس، من غير أسماء ولا أرقام تليفونات.\n\n'
          'تقدر تقفل الاقتراحات التلقائية في أي وقت من الإعدادات.',
          style: TextStyle(fontSize: 14, height: 1.6),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('مش دلوقتي')),
          TextButton(onPressed: () => Navigator.of(context).pop(true), child: Text(automatic ? 'فعّل' : 'تمام')),
        ],
      ),
    );
    return ok ?? false;
  }

  Future<void> _loadSuggestions() async {
    if (_suggestTried) return;
    _suggestTried = true;
    if (!await _aiAllowed(automatic: true)) return;
    final messages = _state.messagesOf(widget.chatId);
    if (messages.isEmpty) return;
    final last = messages.last;
    if (last.senderId == _state.me?.id || last.body.trim().isEmpty) return;
    if (DateTime.now().difference(last.createdAt) > const Duration(hours: 12)) return;
    setState(() => _suggestBusy = true);
    try {
      final out = await _ai.suggestReplies(messages, myId: _state.me?.id ?? '', style: _state.styleSamples);
      if (!mounted) return;
      setState(() => _suggestions = out);
    } on AiException {
      // Suggestions are a bonus; if Yovia is unreachable the chat just stays as it is.
    } finally {
      if (mounted) setState(() => _suggestBusy = false);
    }
  }

  Future<void> _setReminder(Message message) async {
    final now = DateTime.now();
    final custom = DateTime.fromMillisecondsSinceEpoch(0);
    final choice = await showModalBottomSheet<DateTime>(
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
                  Icon(Icons.alarm_rounded, size: 18, color: YoviaColors.gold),
                  SizedBox(width: 8),
                  Text('فكّرني بالرسالة دي',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: YoviaColors.text)),
                ],
              ),
            ),
            ListTile(
              leading: const Icon(Icons.schedule_rounded, color: YoviaColors.goldSoft),
              title: const Text('بعد ساعة', style: TextStyle(fontSize: 15.5)),
              onTap: () => Navigator.of(context).pop(now.add(const Duration(hours: 1))),
            ),
            ListTile(
              leading: const Icon(Icons.schedule_rounded, color: YoviaColors.goldSoft),
              title: const Text('بعد ٣ ساعات', style: TextStyle(fontSize: 15.5)),
              onTap: () => Navigator.of(context).pop(now.add(const Duration(hours: 3))),
            ),
            ListTile(
              leading: const Icon(Icons.wb_sunny_outlined, color: YoviaColors.goldSoft),
              title: const Text('بكرة الصبح ٩', style: TextStyle(fontSize: 15.5)),
              onTap: () => Navigator.of(context)
                  .pop(DateTime(now.year, now.month, now.day + 1, 9)),
            ),
            ListTile(
              leading: const Icon(Icons.event_outlined, color: YoviaColors.goldSoft),
              title: const Text('وقت تاني…', style: TextStyle(fontSize: 15.5)),
              onTap: () => Navigator.of(context).pop(custom),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;

    var when = choice;
    if (when.millisecondsSinceEpoch == 0) {
      final date = await showDatePicker(
        context: context,
        initialDate: DateTime.now().add(const Duration(hours: 1)),
        firstDate: DateTime.now(),
        lastDate: DateTime.now().add(const Duration(days: 365)),
      );
      if (date == null || !mounted) return;
      final time = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(DateTime.now().add(const Duration(hours: 1))),
      );
      if (time == null) return;
      when = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    }
    if (when.isBefore(DateTime.now())) {
      _snack('الوقت ده عدّى، اختار وقت جاي');
      return;
    }

    await Notify.askPermission();
    final body = message.body.trim().isEmpty ? '📷 صورة' : message.body.trim();
    final ok = await Notify.scheduleAt(
      when,
      title: 'تذكير من يوفيا · ${_peerName}',
      body: body.length > 140 ? '${body.substring(0, 140)}…' : body,
    );
    if (!mounted) return;
    final clock = formatClock(when);
    final today = DateTime(now.year, now.month, now.day);
    final days = DateTime(when.year, when.month, when.day).difference(today).inDays;
    final label = days == 0
        ? 'الساعة $clock'
        : days == 1
            ? 'بكرة $clock'
            : '${when.day}/${when.month} الساعة $clock';
    _snack(ok
        ? 'هفكرك $label'
        : 'مش قادر أحدد التذكير، اتأكد إن إشعارات يوفيا شغالة');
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
            ListTile(
              leading: const Icon(Icons.alarm_add_rounded, color: YoviaColors.goldSoft),
              title: const Text('فكّرني بالرسالة', style: TextStyle(fontSize: 15.5)),
              onTap: () => Navigator.of(context).pop('remind'),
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
      case 'remind':
        await _setReminder(message);
      case 'copy':
        await Clipboard.setData(ClipboardData(text: message.body));
        _snack('اتنسخت');
    }
  }

  // ---- group invite -----------------------------------------------------

  void _toast(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _showInvite() async {
    String link;
    try {
      link = (await _state.api.invite(widget.chatId)).url;
    } on ApiException catch (e) {
      if (!mounted) return;
      _toast(e.status == 403 ? 'رابط الدعوة متاح للمشرفين بس.' : e.message);
      return;
    }
    if (!mounted || link.isEmpty) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: YoviaColors.surface,
      builder: (ctx) => InviteSheet(
        link: link,
        onCopy: () async {
          await Clipboard.setData(ClipboardData(text: link));
          if (ctx.mounted) Navigator.of(ctx).pop();
          if (mounted) _toast('اتنسخ الرابط');
        },
        onReset: () async {
          Navigator.of(ctx).pop();
          try {
            await _state.api.invite(widget.chatId, reset: true);
            if (mounted) _toast('الرابط القديم اتلغى. افتح القايمة تاني تجيب الجديد.');
          } on ApiException catch (e) {
            if (mounted) _toast(e.status == 403 ? 'تغيير الرابط للمشرفين بس.' : e.message);
          }
        },
      ),
    );
  }

  Future<void> _confirmLeave() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('مغادرة الجروب؟'),
        content: const Text('هتخرج من الجروب وتختفي المحادثة من عندك.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('إلغاء')),
          TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('مغادرة')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final err = await _state.leaveGroup(widget.chatId);
    if (!mounted) return;
    if (err != null) {
      _toast(err);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  // ---- build -----------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final chat = state.chatById(widget.chatId);
    final messages = state.messagesOf(widget.chatId);
    final thread = state.threadOf(widget.chatId);
    final me = state.me;

    WhenGuess? guessOf() {
      final meId = me?.id;
      for (final m in messages.reversed) {
        if (m.senderId == meId) break;
        if (m.body.trim().isEmpty) continue;
        final guess = reminderFrom(m.body);
        if (guess != null) return guess;
      }
      return null;
    }

    final _guess = guessOf();
    final _quickBits = _lastBits(messages, me?.id);

    String? risk;
    if (!(chat?.isGroup ?? false) && !(chat?.isAssistant ?? false) && !_riskDismissed) {
      for (final m in messages.reversed) {
        if (m.senderId == me?.id) break;
        if (m.body.trim().isEmpty) continue;
        risk = Safety.riskOf(m.body);
        if (risk != null) break;
      }
    }

    if (_settings?.autoTranslate == true && messages.length != _lastAutoCount) {
      _lastAutoCount = messages.length;
      WidgetsBinding.instance.addPostFrameCallback((_) => _autoTranslateIncoming());
    }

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
              } else if (value == 'awayreply') {
                _toggleAwayReply();
              } else if (value == 'autotranslate') {
                _toggleAutoTranslate();
              } else if (value == 'info') {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => GroupInfoScreen(chatId: widget.chatId)),
                );
              } else if (value == 'invite') {
                _showInvite();
              } else if (value == 'leave') {
                _confirmLeave();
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
              PopupMenuItem(
                value: 'autotranslate',
                child: Row(
                  children: [
                    Icon(
                      _settings?.autoTranslate == true ? Icons.check_circle_rounded : Icons.translate_rounded,
                      size: 18,
                      color: YoviaColors.goldSoft,
                    ),
                    const SizedBox(width: 8),
                    Text(_settings?.autoTranslate == true ? 'إيقاف الترجمة التلقائية' : 'ترجمة تلقائية للمحادثة'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'awayreply',
                child: Row(
                  children: [
                    Icon(
                      _settings?.autoReply == true ? Icons.check_circle_rounded : Icons.bedtime_outlined,
                      size: 18,
                      color: YoviaColors.goldSoft,
                    ),
                    const SizedBox(width: 8),
                    const Text('رد يوفيا هنا وأنا مش موجود'),
                  ],
                ),
              ),
              if (chat?.isGroup ?? false)
                const PopupMenuItem(value: 'info', child: Text('معلومات الجروب')),
              if (chat?.isGroup ?? false)
                const PopupMenuItem(value: 'invite', child: Text('رابط دعوة الجروب')),
              const PopupMenuItem(value: 'archive', child: Text('أرشفة المحادثة')),
              if (chat?.isGroup ?? false)
                const PopupMenuItem(value: 'leave', child: Text('مغادرة الجروب')),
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
            child: thread.isEmpty
                ? const Center(
                    child: Text(
                      'ابدأ المحادثة بأول رسالة',
                      style: TextStyle(color: YoviaColors.muted, fontSize: 14),
                    ),
                  )
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                    itemCount: thread.length,
                    itemBuilder: (context, index) {
                      final message = thread[index];
                      final previous = index > 0 ? thread[index - 1] : null;
                      final showDay = previous == null ||
                          !_sameDay(previous.createdAt, message.createdAt);
                      return Column(
                        children: [
                          if (showDay) _DayHeader(time: message.createdAt),
                          if (message.isEvent)
                            GroupNotice(
                              text: groupNoticeText(
                                message.eventType == 'member_left'
                                    ? GroupNoticeKind.left
                                    : (message.eventVia == 'invite_link'
                                        ? GroupNoticeKind.joinedViaLink
                                        : GroupNoticeKind.joined),
                                message.actorName,
                              ),
                            )
                          else
                          _Bubble(
                            message: message,
                            mine: message.senderId == me?.id,
                            showSender: (chat?.isGroup ?? false) && message.senderId != me?.id,
                            translation: _translations[message.id],
                            translating: _translating.contains(message.id),
                            autoSent: state.autoSent.contains(message.id),
                            onLongPress: () => _openMessageMenu(message),
                          ),
                        ],
                      );
                    },
                  ),
          ),
          if (_quickBits.isNotEmpty || _guess != null)
            _QuickChips(
              guess: _guess,
              bits: _quickBits,
              onRemind: () {
                final guess = _guess;
                if (guess != null) _remindAt(guess.at, guess.label);
              },
              onBit: _useBit,
            ),
          if (risk != null)
            _RiskStrip(text: risk, onClose: () => setState(() => _riskDismissed = true)),
          if (_suggestions.isNotEmpty)
            _SuggestionRow(
              suggestions: _suggestions,
              onPick: (text) {
                _text.text = text;
                _text.selection = TextSelection.collapsed(offset: text.length);
                setState(() {
                  _draftShown = false;
                  _suggestions = const [];
                });
              },
            ),
          if (state.groupInfos[widget.chatId]?.closedForMe ?? false)
            const ClosedComposer()
          else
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

  List<MessageBit> _lastBits(List<Message> messages, String? meId) {
    for (final m in messages.reversed) {
      if (m.senderId == meId) break;
      if (m.body.trim().isEmpty) continue;
      return bitsOf(m.body);
    }
    return const [];
  }

  Future<void> _remindAt(DateTime at, String label) async {
    await Notify.askPermission();
    final ok = await Notify.scheduleAt(at, title: 'تذكير من يوفيا · $_peerName', body: label);
    if (!mounted) return;
    _snack(ok ? 'هفكرك $label' : 'مش قادر أحدد التذكير، اتأكد إن إشعارات يوفيا شغالة');
  }

  Future<void> _useBit(MessageBit bit) async {
    await Clipboard.setData(ClipboardData(text: bit.value));
    if (!mounted) return;
    _snack(switch (bit.kind) {
      BitKind.phone => 'الرقم اتنسخ، تقدر تعمل بيه مكالمة',
      BitKind.amount => 'المبلغ اتنسخ',
      BitKind.address => 'العنوان اتنسخ',
    });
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
    this.autoSent = false,
  });

  final Message message;
  final bool mine;
  final bool showSender;
  final VoidCallback onLongPress;
  final String? translation;
  final bool translating;
  final bool autoSent;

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
                  if (autoSent)
                    const Padding(
                      padding: EdgeInsets.only(right: 6),
                      child: Text(
                        'رد تلقائي من يوفيا',
                        style: TextStyle(fontSize: 9.5, color: YoviaColors.goldSoft),
                      ),
                    ),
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

class _SuggestionRow extends StatelessWidget {
  const _SuggestionRow({required this.suggestions, required this.onPick});

  final List<String> suggestions;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.auto_awesome_rounded, size: 12, color: YoviaColors.gold),
              const SizedBox(width: 5),
              Text(
                'ردود جاهزة من يوفيا',
                style: TextStyle(fontSize: 11, color: YoviaColors.goldSoft.withValues(alpha: 0.9)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final text in suggestions)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => onPick(text),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                        decoration: BoxDecoration(
                          color: YoviaColors.surface2,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0x33C9A14A)),
                        ),
                        child: Text(
                          text,
                          style: const TextStyle(fontSize: 13.5, color: YoviaColors.text),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RiskStrip extends StatelessWidget {
  const _RiskStrip({required this.text, required this.onClose});

  final String text;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        color: const Color(0x1AE5484D),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0x55E5484D)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1, left: 6),
            child: Icon(Icons.shield_outlined, size: 15, color: YoviaColors.danger),
          ),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 12.5, height: 1.5, color: YoviaColors.text),
            ),
          ),
          IconButton(
            onPressed: onClose,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close_rounded, size: 15, color: YoviaColors.muted),
          ),
        ],
      ),
    );
  }
}

class _QuickChips extends StatelessWidget {
  const _QuickChips({required this.guess, required this.bits, required this.onRemind, required this.onBit});

  final WhenGuess? guess;
  final List<MessageBit> bits;
  final VoidCallback onRemind;
  final ValueChanged<MessageBit> onBit;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            if (guess != null)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: _Chip(
                  icon: Icons.alarm_add_rounded,
                  label: 'فكّرني ${guess!.label}',
                  onTap: onRemind,
                  accent: true,
                ),
              ),
            for (final bit in bits)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: _Chip(
                  icon: switch (bit.kind) {
                    BitKind.phone => Icons.phone_outlined,
                    BitKind.amount => Icons.payments_outlined,
                    BitKind.address => Icons.place_outlined,
                  },
                  label: bit.label,
                  onTap: () => onBit(bit),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.label, required this.onTap, this.accent = false});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(13),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: accent ? const Color(0x1FC9A14A) : YoviaColors.surface2,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: accent ? const Color(0x55C9A14A) : YoviaColors.hair),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: accent ? YoviaColors.gold : YoviaColors.goldSoft),
            const SizedBox(width: 6),
            Text(label, style: const TextStyle(fontSize: 12.5, color: YoviaColors.text)),
          ],
        ),
      ),
    );
  }
}


/// Shown instead of the input bar when only admins can post and I am not one.
class ClosedComposer extends StatelessWidget {
  const ClosedComposer({super.key});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          color: YoviaColors.surface,
          border: Border(top: BorderSide(color: YoviaColors.hair)),
        ),
        child: const SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 16, horizontal: 16),
            child: Text(
              'المشرفين بس هما اللي يبعتوا هنا',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13.5, color: YoviaColors.muted),
            ),
          ),
        ),
      );
}
