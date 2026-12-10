import 'package:flutter/material.dart';

import '../app.dart';
import '../core/notify.dart';
import 'theme.dart';
import 'widgets.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final me = state.me;

    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: ListView(
        children: [
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Avatar(label: me?.displayName ?? '؟', url: me?.avatarUrl, size: 62),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        me?.displayName ?? 'مستخدم يوفيا',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        me?.username == null ? '' : '@${me!.username}',
                        style: const TextStyle(fontSize: 13, color: YoviaColors.goldSoft),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        me?.phone ?? '',
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(fontSize: 12.5, color: YoviaColors.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          const _SectionTitle('الرسايل'),
          SwitchListTile(
            value: true,
            onChanged: (value) => _toggleReceipts(context, value),
            activeThumbColor: YoviaColors.gold,
            title: const Text('إشعارات الرسايل', style: TextStyle(fontSize: 15)),
            subtitle: const Text(
              'إشعار محلي لما الرسالة توصل والتطبيق مفتوح',
              style: TextStyle(fontSize: 12, color: YoviaColors.muted),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.notifications_active_outlined, color: YoviaColors.goldSoft),
            title: const Text('اسمح بالإشعارات', style: TextStyle(fontSize: 15)),
            subtitle: const Text(
              'افتح إذن الإشعارات من إعدادات الأندرويد',
              style: TextStyle(fontSize: 12, color: YoviaColors.muted),
            ),
            onTap: () async {
              await Notify.askPermission();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('لو مفيش إشعارات، فعّلها من إعدادات التطبيق')),
                );
              }
            },
          ),
          const _SectionTitle('الخصوصية'),
          SwitchListTile(
            value: me?.lastSeenVisible ?? true,
            onChanged: (value) => _toggleLastSeen(context, value),
            activeThumbColor: YoviaColors.gold,
            title: const Text('آخر ظهور', style: TextStyle(fontSize: 15)),
            subtitle: const Text(
              'الناس تشوف آخر مرة فتحت فيها التطبيق',
              style: TextStyle(fontSize: 12, color: YoviaColors.muted),
            ),
          ),
          const _SectionTitle('عن التطبيق'),
          const ListTile(
            leading: Icon(Icons.info_outline_rounded, color: YoviaColors.goldSoft),
            title: Text('يوفيا شات', style: TextStyle(fontSize: 15)),
            subtitle: Text(
              'نسخة الأندرويد · 0.2.0 · نفس حساب يوفيا',
              style: TextStyle(fontSize: 12, color: YoviaColors.muted),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.cloud_outlined, color: YoviaColors.goldSoft),
            title: const Text('السيرفر', style: TextStyle(fontSize: 15)),
            subtitle: Text(
              state.api.base,
              textDirection: TextDirection.ltr,
              style: const TextStyle(fontSize: 12, color: YoviaColors.muted),
            ),
            trailing: Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                color: state.online ? const Color(0xFF3FB950) : YoviaColors.danger,
                shape: BoxShape.circle,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: OutlinedButton.icon(
              onPressed: () => _confirmLogout(context),
              icon: const Icon(Icons.logout_rounded, size: 18, color: YoviaColors.danger),
              label: const Text(
                'تسجيل الخروج',
                style: TextStyle(fontFamily: kFontFamily, color: YoviaColors.danger),
              ),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                side: const BorderSide(color: Color(0x55E5484D)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),
          const SizedBox(height: 30),
        ],
      ),
    );
  }

  Future<void> _toggleReceipts(BuildContext context, bool value) async {
    final state = AppScope.read(context);
    final error = await state.saveProfile(readReceipts: value);
    if (error != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
    }
  }

  Future<void> _toggleLastSeen(BuildContext context, bool value) async {
    final state = AppScope.read(context);
    final error = await state.saveProfile(lastSeenVisible: value);
    if (error != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
    }
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final state = AppScope.read(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تسجيل الخروج'),
        content: const Text('هترجع تسجل دخول تاني في المرة الجاية. الرسايل المحفوظة على الجهاز هتفضل.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('رجوع')),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('خروج', style: TextStyle(color: YoviaColors.danger)),
          ),
        ],
      ),
    );
    if (ok == true) {
      await state.logout();
      if (context.mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
      child: Text(
        text,
        style: const TextStyle(fontSize: 12, color: YoviaColors.slate, fontWeight: FontWeight.w600),
      ),
    );
  }
}
