import 'dart:async';

import 'package:flutter/material.dart';

import '../app.dart';
import '../core/models.dart';
import 'conversation_screen.dart';
import 'new_group_screen.dart';
import 'theme.dart';
import 'widgets.dart';

class NewChatScreen extends StatefulWidget {
  const NewChatScreen({super.key});

  @override
  State<NewChatScreen> createState() => _NewChatScreenState();
}

class _NewChatScreenState extends State<NewChatScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  List<User> _results = const [];
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _run('');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 320), () => _run(value));
  }

  Future<void> _run(String query) async {
    final state = AppScope.read(context);
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final users = await state.api.users(query.trim());
      if (mounted) setState(() => _results = users.where((u) => u.id != state.me?.id).toList());
    } catch (e) {
      if (mounted) setState(() => _error = 'مش قادرين ندوّر دلوقتي، جرب تاني');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(User user) async {
    final state = AppScope.read(context);
    final id = await state.openDirect(user.id);
    if (!mounted) return;
    if (id == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('مش قادرين نفتح المحادثة')));
      return;
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => ConversationScreen(chatId: id)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('محادثة جديدة')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: TextField(
              controller: _search,
              autofocus: true,
              onChanged: _onChanged,
              style: const TextStyle(fontSize: 15.5),
              decoration: InputDecoration(
                hintText: 'اسم، اسم مستخدم أو رقم',
                prefixIcon: const Icon(Icons.search_rounded, color: YoviaColors.muted),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18, color: YoviaColors.muted),
                        onPressed: () {
                          _search.clear();
                          _run('');
                        },
                      ),
              ),
            ),
          ),
          GroupChoices(
            onNormal: () => Navigator.of(context).pushReplacement(
              MaterialPageRoute(builder: (_) => const NewGroupScreen(announcements: false)),
            ),
            onAnnouncements: () => Navigator.of(context).pushReplacement(
              MaterialPageRoute(builder: (_) => const NewGroupScreen(announcements: true)),
            ),
          ),
          const Divider(height: 1, color: YoviaColors.hair),
          if (_loading) const LinearProgressIndicator(minHeight: 2, color: YoviaColors.gold),
          Expanded(
            child: _error != null
                ? Center(
                    child: Text(_error!, style: const TextStyle(color: YoviaColors.muted, fontSize: 14)),
                  )
                : ListView.separated(
                    itemCount: _results.length,
                    separatorBuilder: (_, __) => const Divider(
                      height: 1,
                      indent: 76,
                      endIndent: 16,
                      color: YoviaColors.hair,
                    ),
                    itemBuilder: (context, index) {
                      final user = _results[index];
                      return ListTile(
                        onTap: () => _open(user),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                        leading: Avatar(label: user.displayName, url: user.avatarUrl, size: 46),
                        title: Text(
                          user.displayName.isEmpty ? 'مستخدم يوفيا' : user.displayName,
                          style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          user.username == null ? 'يوفيا' : '@${user.username}',
                          style: const TextStyle(fontSize: 12.5, color: YoviaColors.muted),
                        ),
                        trailing: user.isAssistant
                            ? Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: const Color(0x22C9A14A),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Text(
                                  'رسمي',
                                  style: TextStyle(fontSize: 11, color: YoviaColors.goldSoft),
                                ),
                              )
                            : null,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}


/// The two ways to start a group, shown at the top of New chat.
class GroupChoices extends StatelessWidget {
  const GroupChoices({super.key, required this.onNormal, required this.onAnnouncements});
  final VoidCallback onNormal;
  final VoidCallback onAnnouncements;

  @override
  Widget build(BuildContext context) => Column(children: [
        ListTile(
          onTap: onNormal,
          leading: const CircleAvatar(
              backgroundColor: YoviaColors.surface2, child: Icon(Icons.group_add_rounded, color: YoviaColors.gold)),
          title: const Text('جروب جديد', style: TextStyle(fontWeight: FontWeight.w600)),
          subtitle: const Text('الكل يبعت', style: TextStyle(fontSize: 12.5, color: YoviaColors.muted)),
        ),
        ListTile(
          onTap: onAnnouncements,
          leading: const CircleAvatar(
              backgroundColor: YoviaColors.surface2, child: Icon(Icons.campaign_rounded, color: YoviaColors.gold)),
          title: const Text('جروب إعلانات', style: TextStyle(fontWeight: FontWeight.w600)),
          subtitle: const Text('المشرفين بس يبعتوا', style: TextStyle(fontSize: 12.5, color: YoviaColors.muted)),
        ),
      ]);
}
