import 'package:flutter/material.dart';

import '../app.dart';
import '../core/app_state.dart';
import '../core/models.dart';
import 'conversation_screen.dart';
import 'theme.dart';
import 'widgets.dart';

/// Find any message that is already on the phone: text, from any chat, offline.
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

  void _openChat(String chatId) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => ConversationScreen(chatId: chatId)));
  }

  @override
  Widget build(BuildContext context) {
    final empty = _query.isEmpty;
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
      body: empty
          ? const _Hint()
          : _busy
              ? const Center(child: CircularProgressIndicator(color: YoviaColors.gold, strokeWidth: 2))
              : _chatHits.isEmpty && _hits.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(
                          'مفيش حاجة بالاسم ده في الرسايل المحفوظة على التليفون',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 14, color: YoviaColors.muted, height: 1.5),
                        ),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.only(bottom: 24),
                      children: [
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
                            query: _query,
                            onTap: () => _openChat(message.conversationId),
                          ),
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
  const _HitTile({required this.message, required this.chatName, required this.query, required this.onTap});

  final Message message;
  final String chatName;
  final String query;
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
          'اكتب كلمة من أي رسالة، أو اسم حد، وهتلاقيها هنا.\nالبحث بيشتغل على الرسايل المحفوظة على التليفون، من غير نت.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13.5, color: YoviaColors.muted, height: 1.6),
        ),
      ),
    );
  }
}
