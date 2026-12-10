import 'dart:async';

import 'package:flutter/material.dart';

import '../app.dart';
import '../core/models.dart';
import 'conversation_screen.dart';
import 'theme.dart';
import 'widgets.dart';

/// Create a group. [announcements] = only admins can post.
class NewGroupScreen extends StatefulWidget {
  const NewGroupScreen({super.key, required this.announcements});
  final bool announcements;

  @override
  State<NewGroupScreen> createState() => _NewGroupScreenState();
}

class _NewGroupScreenState extends State<NewGroupScreen> {
  final _title = TextEditingController();
  final _search = TextEditingController();
  Timer? _debounce;
  List<User> _results = const [];
  final Map<String, User> _picked = {};
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run(''));
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _title.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _run(String q) async {
    final state = AppScope.read(context);
    try {
      final users = await state.api.users(q.trim());
      if (mounted) setState(() => _results = users.where((u) => u.id != state.me?.id && !u.isAssistant).toList());
    } catch (_) {}
  }

  Future<void> _create() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'اكتب اسم للجروب.');
      return;
    }
    if (_picked.isEmpty) {
      setState(() => _error = 'اختار عضو واحد على الأقل.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final state = AppScope.read(context);
    final res = await state.createGroup(title, _picked.keys.toList(), onlyAdminsPost: widget.announcements);
    if (!mounted) return;
    setState(() => _busy = false);
    // createGroup returns the new chat id, or null on failure; an error text has spaces.
    if (res == null || res.contains(' ')) {
      setState(() => _error = res ?? 'مش قادرين نعمل الجروب، جرب تاني.');
      return;
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => ConversationScreen(chatId: res)),
    );
  }

  @override
  Widget build(BuildContext context) => NewGroupView(
        announcements: widget.announcements,
        title: _title,
        search: _search,
        results: _results,
        picked: _picked,
        busy: _busy,
        error: _error,
        onSearch: (v) {
          _debounce?.cancel();
          _debounce = Timer(const Duration(milliseconds: 320), () => _run(v));
        },
        onToggle: (u) => setState(() => _picked.containsKey(u.id) ? _picked.remove(u.id) : _picked[u.id] = u),
        onRemove: (u) => setState(() => _picked.remove(u.id)),
        onCreate: _create,
      );
}

class NewGroupView extends StatelessWidget {
  const NewGroupView({
    super.key,
    required this.announcements,
    required this.title,
    required this.search,
    required this.results,
    required this.picked,
    required this.busy,
    required this.error,
    required this.onSearch,
    required this.onToggle,
    required this.onRemove,
    required this.onCreate,
  });
  final bool announcements;
  final TextEditingController title;
  final TextEditingController search;
  final List<User> results;
  final Map<String, User> picked;
  final bool busy;
  final String? error;
  final ValueChanged<String> onSearch;
  final ValueChanged<User> onToggle;
  final ValueChanged<User> onRemove;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(announcements ? 'جروب إعلانات' : 'جروب جديد')),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Column(children: [
                if (announcements)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 10),
                    child: Text('المشرفين بس هما اللي يبعتوا هنا. باقي الأعضاء بيقرأوا.',
                        style: TextStyle(fontSize: 12.5, color: YoviaColors.goldSoft)),
                  ),
                TextField(controller: title, decoration: const InputDecoration(hintText: 'اسم الجروب')),
                const SizedBox(height: 10),
                TextField(
                  controller: search,
                  onChanged: onSearch,
                  decoration: const InputDecoration(
                    hintText: 'ضيف أعضاء: اسم أو اسم مستخدم',
                    prefixIcon: Icon(Icons.search_rounded, color: YoviaColors.muted),
                  ),
                ),
              ]),
            ),
            if (picked.isNotEmpty)
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    for (final u in picked.values)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                        child: InputChip(
                          label: Text(u.displayName),
                          onDeleted: () => onRemove(u),
                        ),
                      ),
                  ],
                ),
              ),
            Expanded(
              child: ListView(
                children: [
                  for (final u in results)
                    ListTile(
                      onTap: () => onToggle(u),
                      leading: Avatar(label: u.displayName, url: u.avatarUrl, size: 40),
                      title: Text(u.displayName.isEmpty ? 'مستخدم يوفيا' : u.displayName),
                      trailing: Icon(
                        picked.containsKey(u.id) ? Icons.check_circle_rounded : Icons.circle_outlined,
                        color: picked.containsKey(u.id) ? YoviaColors.gold : YoviaColors.muted,
                      ),
                    ),
                ],
              ),
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(error!, style: const TextStyle(color: YoviaColors.danger, fontSize: 13)),
              ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: busy ? null : onCreate,
                    child: Text(busy ? '...' : 'إنشاء الجروب'),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
}
