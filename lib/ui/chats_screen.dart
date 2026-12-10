import 'package:flutter/material.dart';

import '../app.dart';
import '../core/app_state.dart';
import '../core/models.dart';
import 'conversation_screen.dart';
import 'new_chat_screen.dart';
import 'join_screen.dart';
import 'search_screen.dart';
import 'settings_screen.dart';
import 'theme.dart';
import 'widgets.dart';

class ChatsScreen extends StatelessWidget {
  const ChatsScreen({super.key});

  static const _sections = ['عيلة', 'شغل', 'أصدقاء', 'تاني'];

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final chats = state.chats.where((c) => !c.archived).toList();
    final unreadTotal = chats.fold<int>(0, (sum, c) => sum + c.unread);
    final awayUntil = state.awayUntil;
    final away = awayUntil != null && awayUntil.isAfter(DateTime.now());
    final digest = state.digest;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _Header(unreadTotal: unreadTotal),
            if (away) _AwayStrip(until: awayUntil, onStop: () => state.setAwayUntil(null)),
            ConnectionBanner(online: state.online),
            if (!state.aiNoticeSeen)
              _AiConsentCard(
                onEnable: () async {
                  await state.markAiNoticeSeen();
                  await state.setAiAuto(true);
                },
                onDismiss: () => state.markAiNoticeSeen(),
              ),
            if (digest != null && !state.digestHidden)
              _DigestCard(text: digest, onClose: state.hideDigest),
            Expanded(
              child: chats.isEmpty
                  ? _EmptyChats(refreshing: state.refreshing)
                  : RefreshIndicator(
                      color: YoviaColors.gold,
                      backgroundColor: YoviaColors.surface2,
                      onRefresh: () async {
                        await state.refreshChats();
                        await state.refreshDigest();
                      },
                      child: ListView(
                        padding: const EdgeInsets.only(bottom: 96),
                        children: _buildRows(chats, state),
                      ),
                    ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const NewChatScreen()),
        ),
        backgroundColor: YoviaColors.gold,
        foregroundColor: const Color(0xFF1A1508),
        icon: const Icon(Icons.chat_bubble_outline_rounded, size: 20),
        label: const Text(
          'محادثة جديدة',
          style: TextStyle(fontFamily: kFontFamily, fontWeight: FontWeight.w600, fontSize: 14),
        ),
      ),
    );
  }

  /// Plain rows: a small section label where the chats were sorted, the normal
  /// list otherwise. Nothing moves until Yovia is sure about the sorting.
  List<Widget> _buildRows(List<ChatItem> chats, AppState state) {
    final groups = state.chatGroups;
    final rows = <Widget>[];

    // Whoever is waiting on an answer floats to the top, worked out on the phone.
    final waiting = chats.where(state.waitingOnMe).take(4).toList();
    if (waiting.isNotEmpty) {
      rows.add(const _SectionHeader('مستني ردك'));
      for (var i = 0; i < waiting.length; i++) {
        if (i > 0) rows.add(const _RowDivider());
        rows.add(_ChatTile(chat: waiting[i]));
      }
    }
    final waitingIds = waiting.map((c) => c.id).toSet();
    final rest = chats.where((c) => !waitingIds.contains(c.id)).toList();

    if (groups.isEmpty) {
      for (var i = 0; i < rest.length; i++) {
        if (i > 0) rows.add(const _RowDivider());
        rows.add(_ChatTile(chat: rest[i]));
      }
      return rows;
    }

    final used = <String>{};
    for (final section in _sections) {
      final members = rest.where((c) => (groups[c.id] ?? 'تاني') == section).toList();
      if (members.isEmpty) continue;
      rows.add(_SectionHeader(section));
      for (var i = 0; i < members.length; i++) {
        if (i > 0) rows.add(const _RowDivider());
        rows.add(_ChatTile(chat: members[i]));
        used.add(members[i].id);
      }
    }
    final left = rest.where((c) => !used.contains(c.id)).toList();
    if (left.isNotEmpty) {
      rows.add(const _SectionHeader('تاني'));
      for (var i = 0; i < left.length; i++) {
        if (i > 0) rows.add(const _RowDivider());
        rows.add(_ChatTile(chat: left[i]));
      }
    }
    return rows;
  }
}

class _RowDivider extends StatelessWidget {
  const _RowDivider();

  @override
  Widget build(BuildContext context) {
    return const Divider(height: 1, indent: 84, endIndent: 16, color: YoviaColors.hair);
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      child: Text(
        label,
        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: YoviaColors.slate),
      ),
    );
  }
}

class _DigestCard extends StatelessWidget {
  const _DigestCard({required this.text, required this.onClose});

  final String text;
  final Future<void> Function() onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 2),
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      decoration: BoxDecoration(
        color: const Color(0xFF17150F),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x33C9A14A)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2, left: 8),
            child: Icon(Icons.auto_awesome_rounded, size: 15, color: YoviaColors.gold),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'ملخص يومك من يوفيا',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: YoviaColors.goldSoft),
                ),
                const SizedBox(height: 5),
                Text(text, style: const TextStyle(fontSize: 13.5, height: 1.55, color: YoviaColors.text)),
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

class _AwayStrip extends StatelessWidget {
  const _AwayStrip({required this.until, required this.onStop});

  final DateTime until;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final clock = formatClock(until);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      color: const Color(0x14C9A14A),
      child: Row(
        children: [
          const Icon(Icons.bedtime_outlined, size: 15, color: YoviaColors.gold),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'يوفيا بيرد بدالك لحد $clock',
              style: const TextStyle(fontSize: 12.5, color: YoviaColors.goldSoft),
            ),
          ),
          TextButton(onPressed: onStop, child: const Text('إيقاف')),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.unreadTotal});

  final int unreadTotal;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final me = state.me;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: YoviaColors.hair)),
      ),
      child: Row(
        children: [
          const YoviaMark(size: 36, radius: 10),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'يوفيا',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: YoviaColors.text),
              ),
              Text(
                unreadTotal > 0 ? '$unreadTotal رسالة جديدة' : 'شات',
                style: const TextStyle(fontSize: 11.5, color: YoviaColors.muted),
              ),
            ],
          ),
          const Spacer(),
          IconButton(
            tooltip: 'بحث',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SearchScreen()),
            ),
            icon: const Icon(Icons.search_rounded, color: YoviaColors.text),
          ),
          IconButton(
            tooltip: 'الانضمام برابط',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const JoinScreen()),
            ),
            icon: const Icon(Icons.link_rounded, color: YoviaColors.text),
          ),
          const SizedBox(width: 2),
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
            child: Avatar(label: me?.displayName ?? '؟', url: me?.avatarUrl, size: 36),
          ),
        ],
      ),
    );
  }
}

class _ChatTile extends StatelessWidget {
  const _ChatTile({required this.chat});

  final ChatItem chat;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final messages = state.messagesOf(chat.id);
    final pending = messages.where((m) => m.isPending).length;
    final last = messages.isNotEmpty ? messages.last : null;

    final preview = pending > 0
        ? 'بيتبعت…'
        : (last != null ? previewOf(last) : (chat.lastBody ?? (chat.lastImageUrl != null ? '📷 صورة' : '')));

    return InkWell(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => ConversationScreen(chatId: chat.id)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Avatar(label: chat.displayName, url: chat.avatarUrl, size: 52, isGroup: chat.isGroup),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          chat.displayName.isEmpty ? 'محادثة' : chat.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: YoviaColors.text,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        formatChatTime(chat.lastAt),
                        style: TextStyle(
                          fontSize: 11.5,
                          color: chat.unread > 0 ? YoviaColors.goldSoft : YoviaColors.muted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      if (pending > 0)
                        const Padding(
                          padding: EdgeInsets.only(left: 5),
                          child: Icon(Icons.schedule_rounded, size: 13, color: YoviaColors.muted),
                        ),
                      Expanded(
                        child: Text(
                          preview,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            color: chat.unread > 0 ? YoviaColors.text : YoviaColors.muted,
                          ),
                        ),
                      ),
                      if (chat.muted)
                        const Padding(
                          padding: EdgeInsets.only(right: 6),
                          child: Icon(Icons.notifications_off_outlined, size: 15, color: YoviaColors.muted),
                        ),
                      if (chat.unread > 0)
                        Container(
                          constraints: const BoxConstraints(minWidth: 21),
                          height: 21,
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: chat.muted ? YoviaColors.slate : YoviaColors.gold,
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Text(
                            chat.unread > 99 ? '99+' : '${chat.unread}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: chat.muted ? Colors.white : const Color(0xFF1A1508),
                            ),
                          ),
                        ),
                    ],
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

class _EmptyChats extends StatelessWidget {
  const _EmptyChats({required this.refreshing});

  final bool refreshing;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: YoviaColors.surface,
                shape: BoxShape.circle,
                border: Border.all(color: YoviaColors.hair),
              ),
              child: const Icon(Icons.forum_outlined, size: 40, color: YoviaColors.goldSoft),
            ),
            const SizedBox(height: 20),
            const Text(
              'لسه مفيش محادثات',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: YoviaColors.text),
            ),
            const SizedBox(height: 8),
            const Text(
              'دور على حد باسمه أو رقمه وابدأ أول محادثة.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13.5, color: YoviaColors.muted, height: 1.5),
            ),
            const SizedBox(height: 20),
            if (refreshing)
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2, color: YoviaColors.gold),
              ),
          ],
        ),
      ),
    );
  }
}

class _AiConsentCard extends StatelessWidget {
  const _AiConsentCard({required this.onEnable, required this.onDismiss});

  final Future<void> Function() onEnable;
  final Future<void> Function() onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 2),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      decoration: BoxDecoration(
        color: YoviaColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: YoviaColors.hair),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'خلي يوفيا يلخص يومك ويرتب محادثاتك؟',
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: YoviaColors.text),
          ),
          const SizedBox(height: 5),
          const Text(
            'بيتبعت نص آخر رسالة من كل محادثة لسيرفر يوفيا، وأسماء المحادثات للترتيب. مفيش أرقام ولا محتوى تاني. '
            'تقدر تقفلها في أي وقت من الإعدادات.',
            style: TextStyle(fontSize: 12, color: YoviaColors.muted, height: 1.5),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              TextButton(onPressed: onDismiss, child: const Text('مش دلوقتي')),
              const Spacer(),
              TextButton(onPressed: onEnable, child: const Text('فعّل')),
            ],
          ),
        ],
      ),
    );
  }
}
