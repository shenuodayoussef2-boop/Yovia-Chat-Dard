import 'package:flutter/material.dart';

import '../app.dart';
import '../core/api.dart';
import '../core/models.dart';
import 'theme.dart';
import 'widgets.dart';

/// The server endpoints for sharing old messages are not live yet. Keep the
/// control out of released builds until they are deployed and verified.
const bool kHistoryShareEnabled = false;

/// Members with roles, the "only admins post" setting, and the admin-only,
/// one-person-at-a-time "send old messages" action.
class GroupInfoScreen extends StatefulWidget {
  const GroupInfoScreen({super.key, required this.chatId});
  final String chatId;

  @override
  State<GroupInfoScreen> createState() => _GroupInfoScreenState();
}

class _GroupInfoScreenState extends State<GroupInfoScreen> {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => AppScope.read(context).loadGroupInfo(widget.chatId));
  }

  void _toast(String t) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(t)));

  Future<void> _toggle(bool value) async {
    final state = AppScope.read(context);
    setState(() => _busy = true);
    try {
      await state.api.setOnlyAdminsPost(widget.chatId, value);
      await state.loadGroupInfo(widget.chatId);
    } on ApiException catch (e) {
      _toast(e.status == 403 ? 'التعديل للمشرفين بس.' : e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _share(GroupMember m) async {
    final state = AppScope.read(context);
    HistoryPreview preview;
    try {
      preview = await state.api.historyPreview(widget.chatId, m.userId);
    } on ApiException catch (e) {
      _toast(e.status == 403 ? 'ده للمشرفين بس.' : e.message);
      return;
    }
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('تبعت الرسائل القديمة لـ ${m.displayName}؟'),
        content: Text('${preview.hiddenCount} رسالة قديمة هتبقى ظاهرة له هو بس. باقي الأعضاء مش هيتغير عندهم حاجة.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('إلغاء')),
          TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('ابعت')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await state.api.shareHistory(widget.chatId, m.userId);
      await state.loadGroupInfo(widget.chatId);
      if (mounted) _toast('اتبعتت الرسائل القديمة لـ ${m.displayName}.');
    } on ApiException catch (e) {
      _toast(e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final info = state.groupInfos[widget.chatId];
    return Scaffold(
      appBar: AppBar(title: const Text('معلومات الجروب')),
      body: info == null
          ? const Center(child: CircularProgressIndicator(color: YoviaColors.gold))
          : GroupInfoView(
              info: info,
              busy: _busy,
              myId: state.me?.id ?? '',
              onToggle: _toggle,
              onShare: _share,
            ),
    );
  }
}

class GroupInfoView extends StatelessWidget {
  const GroupInfoView({
    super.key,
    required this.info,
    required this.busy,
    required this.myId,
    required this.onToggle,
    required this.onShare,
  });
  final GroupInfo info;
  final bool busy;
  final String myId;
  final ValueChanged<bool> onToggle;
  final ValueChanged<GroupMember> onShare;

  @override
  Widget build(BuildContext context) {
    final admins = info.members.where((m) => m.isAdmin).toList();
    final rest = info.members.where((m) => !m.isAdmin).toList();
    Widget tile(GroupMember m) => ListTile(
          leading: Avatar(label: m.displayName, url: null, size: 40),
          title: Text(m.userId == myId ? '${m.displayName} (انت)' : m.displayName),
          subtitle: m.isAdmin ? const Text('مشرف', style: TextStyle(color: YoviaColors.goldSoft, fontSize: 12)) : null,
          trailing: kHistoryShareEnabled && info.isAdmin && m.historyHidden && m.userId != myId
              ? TextButton(onPressed: () => onShare(m), child: const Text('ابعت الرسائل القديمة'))
              : null,
        );
    return ListView(
      children: [
        SwitchListTile(
          value: info.onlyAdminsPost,
          onChanged: info.isAdmin && !busy ? onToggle : null,
          title: const Text('المشرفين بس يبعتوا'),
          subtitle: Text(info.isAdmin
              ? 'باقي الأعضاء بيقرأوا من غير ما يبعتوا.'
              : 'المشرفين بس هما اللي يغيروا ده.'),
        ),
        const Divider(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          child: Text('الأعضاء (${info.members.length})', style: const TextStyle(color: YoviaColors.muted, fontSize: 13)),
        ),
        for (final m in admins) tile(m),
        for (final m in rest) tile(m),
      ],
    );
  }
}
