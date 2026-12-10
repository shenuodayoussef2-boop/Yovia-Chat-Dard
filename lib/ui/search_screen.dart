import 'package:flutter/material.dart';

import '../app.dart';
import '../core/app_state.dart';
import '../core/models.dart';
import '../core/yovia_ai.dart';
import 'conversation_screen.dart';
import 'theme.dart';
import 'widgets.dart';

/// Find any message that is already on the phone, and ask Yovia about them.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _controller = TextEditingController();
  late AppState _state;

  String _query = '';
  bool _busy = false;
  List<Message> _hits = const [];
  List<ChatItem> _chatHits = const [];
  int _seq = 0;

  bool _asking = false;
  String? _answer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _state = AppScope.read(context);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _run(String raw) async {
    final q = raw.trim();
    final seq = ++_seq;
    setState(() {
      _query = q;
      _busy = q.isNotEmpty;
      _answer = null;
      if (q.isEmpty) {
        _hits = const [];
        _chatHits = const [];
      }
    });
    if (q.isEmpty) return;
    final chatHits = _state.chats
        .where((c) => !c.archived && c.displayName.toLowerCase().contains(q.toLowerCase()))
        .take(5)
        .toList();
    final hits = await _state.store.searchMessages(q);
    if (!mounted || seq != _seq) return;
    setState(() {
      _busy = false;
      _chatHits = chatHits;
      _hits = hits;
    });
  }

  /// When the words are not in any message, the question can still be answered
  /// from what is on the phone.
  Future<void> _askYovia() async {
    if (_asking || _query.isEmpty) return;
    setState(() {
      _asking = true;
      _answer = null;
    });
    try {
      final recent = await _state.store.recentMessages(limit: 50);
      final snippets = <String>[];
      // Message text only: the chat names stay on the phone.
      for (final m in _hits.take(15)) {
        final body = m.body.trim();
        if (body.isNotEmpty && !snippets.contains(body)) snippets.add(body);
      }
      for (final m in recent) {
        if (snippets.length >= 45) break;
        final body = m.body.trim();
        if (body.isEmpty || snippets.contains(body)) continue;
        snippets.add(body);
      }
      final answer = await _state.ai.searchAnswer(_query, snippets);
      if (!mounted) return;
      setState(() => _answer = answer.trim().isEmpty ? 'مش لاقيها في رسايلك' : answer.trim());
    } on AiException catch (e) {
      if (mounted) setState(() => _answer = e.message);
    } finally {
      if (mounted) setState(() => _asking = false);
    }
  }

  void _openChat(String chatId) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => ConversationScreen(chatId: chatId)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: _controller,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onChanged: _run,
          style: const TextStyle(fontSize: 16),
          decoration: const InputDecoration(
            hintText: 'دور على رسالة أو اسم…',
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            filled: false,
            contentPadding: EdgeInsets.symmetric(vertical: 12),
          ),
        ),
        actions: [
          if (_query.isNotEmpty)
            IconButton(
              tooltip: 'مسح',
              onPressed: () {
                _controller.clear();
                _run('');
              },
              icon: const Icon(Icons.close_rounded),
            ),
        ],
      ),
      body: _query.isEmpty ? const _Hint() : _results(),
    );
  }

  Widget _results() {
    final nothingFound = !_busy && _chatHits.isEmpty && _hits.isEmpty;
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        _AskRow(busy: _asking, onAsk: _askYovia),
        if (_answer != null) _AnswerCard(text: _answer!),
        if (_busy)
          const Padding(
            padding: EdgeInsets.only(top: 40),
            child: Center(child: CircularProgressIndicator(color: YoviaColors.gold, strokeWidth: 2)),
          ),
        if (nothingFound && _answer == null)
          const Padding(
            padding: EdgeInsets.fromLTRB(32, 28, 32, 8),
            child: Text(
              'مفيش رسالة فيها الكلمة دي. جرّب «اسأل يوفيا» فوق.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13.5, color: YoviaColors.muted, height: 1.5),
            ),
          ),
        if (_chatHits.isNotEmpty) ...[
          const _SectionLabel('محادثات'),
          for (final chat in _chatHits)
            ListTile(
              onTap: () => _openChat(chat.id),
              leading: Avatar(label: chat.displayName, url: chat.avatarUrl, size: 40, isGroup: chat.isGroup),
              title: Text(chat.displayName, style: const TextStyle(fontSize: 15)),
              subtitle: Text(
                chat.lastBody ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12.5, color: YoviaColors.muted),
              ),
            ),
        ],
        if (_hits.isNotEmpty) const _SectionLabel('رسايل'),
        for (final message in _hits)
          _HitTile(
            message: message,
            chatName: _state.chatById(message.conversationId)?.displayName ?? 'محادثة',
            onTap: () => _openChat(message.conversationId),
          ),
      ],
    );
  }
}

class _AskRow extends StatelessWidget {
  const _AskRow({required this.busy, required this.onAsk});

  final bool busy;
  final Future<void> Function() onAsk;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: busy ? null : () => onAsk(),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: YoviaColors.surface2,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0x33C9A14A)),
          ),
          child: Row(
            children: [
              busy
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2, color: YoviaColors.gold),
                    )
                  : const Icon(Icons.auto_awesome_rounded, size: 15, color: YoviaColors.gold),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  busy ? 'يوفيا بيدور في رسايلك…' : 'اسأل يوفيا عن ده',
                  style: const TextStyle(fontSize: 13.5, color: YoviaColors.text),
                ),
              ),
              if (!busy) const Icon(Icons.chevron_left_rounded, size: 18, color: YoviaColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class _AnswerCard extends StatelessWidget {
  const _AnswerCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: const Color(0xFF17150F),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x33C9A14A)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'يوفيا',
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: YoviaColors.goldSoft),
          ),
          const SizedBox(height: 5),
          Text(text, style: const TextStyle(fontSize: 14, height: 1.55, color: YoviaColors.text)),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
      child: Text(
        text,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: YoviaColors.goldSoft),
      ),
    );
  }
}

class _HitTile extends StatelessWidget {
  const _HitTile({required this.message, required this.chatName, required this.onTap});

  final Message message;
  final String chatName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    chatName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: YoviaColors.text),
                  ),
                ),
                Text(
                  formatChatTime(message.createdAt),
                  style: const TextStyle(fontSize: 11.5, color: YoviaColors.muted),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              message.body,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13.5, height: 1.45, color: YoviaColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(32),
        child: Text(
          'اكتب كلمة من أي رسالة، أو اسم حد، وهتلاقيها هنا.\nأو اسأل يوفيا سؤال زي «فين العنوان اللي بعتوه؟» وهو يدور بدالك.\nالبحث بيشتغل على الرسايل المحفوظة على التليفون.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13.5, color: YoviaColors.muted, height: 1.6),
        ),
      ),
    );
  }
}
