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
    final awayUntil = state.awayUntil;
    final away = awayUntil != null && awayUntil.isAfter(DateTime.now());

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
          const _SectionTitle('لما تكون مش موجود'),
          SwitchListTile(
            value: away,
            onChanged: (value) => _setAway(context, value),
            activeThumbColor: YoviaColors.gold,
            secondary: const Icon(Icons.bedtime_outlined, color: YoviaColors.goldSoft),
            title: const Text('يوفيا ترد بدالك', style: TextStyle(fontSize: 15)),
            subtitle: Text(
              away
                  ? 'شغال لحد ${formatClock(awayUntil)}. بيرد على الرسايل الفردية بس، بلطف ومن غير أي وعود.'
                  : 'لما تكون مش موجود، يوفيا بيرد على الرسايل الفردية بلطف ويقول إنك هترد أول ما ترجع.',
              style: const TextStyle(fontSize: 12, color: YoviaColors.muted, height: 1.4),
            ),
          ),
          if (away)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Wrap(
                spacing: 8,
                children: [
                  _DurationChip(
                    label: 'ساعة',
                    onTap: () => state.setAwayUntil(DateTime.now().add(const Duration(hours: 1))),
                  ),
                  _DurationChip(
                    label: '٣ ساعات',
                    onTap: () => state.setAwayUntil(DateTime.now().add(const Duration(hours: 3))),
                  ),
                  _DurationChip(
                    label: 'لآخر اليوم',
                    onTap: () {
                      final now = DateTime.now();
                      state.setAwayUntil(DateTime(now.year, now.month, now.day, 23, 59));
                    },
                  ),
                ],
              ),
            ),
          const _SectionTitle('مساعد يوفيا'),
          SwitchListTile(
            value: state.aiAuto,
            onChanged: (value) async {
              if (value) await state.markAiNoticeSeen();
              await state.setAiAuto(value);
            },
            activeThumbColor: YoviaColors.gold,
            secondary: const Icon(Icons.auto_awesome_rounded, color: YoviaColors.goldSoft),
            title: const Text('الاقتراحات والملخص التلقائي', style: TextStyle(fontSize: 15)),
            subtitle: const Text(
              'ردود جاهزة أول ما تفتح محادثة، ملخص يومك، وترتيب المحادثات. مقفول لحد ما تفتحه.',
              style: TextStyle(fontSize: 12, color: YoviaColors.muted, height: 1.4),
            ),
          ),
          const ListTile(
            leading: Icon(Icons.info_outline_rounded, color: YoviaColors.slate),
            title: Text('اللي بيتبعت ليوفيا', style: TextStyle(fontSize: 14)),
            subtitle: Text(
              'نص الرسايل بس، من غير أسماء ولا أرقام تليفونات، وبس لما تطلب حاجة أو تفتح التلقائي. '
              'البحث والتذكيرات وتنبيه الأمان شغالين على التليفون من غير نت.',
              style: TextStyle(fontSize: 12, color: YoviaColors.muted, height: 1.45),
            ),
          ),
          const _SectionTitle('الرسايل'),
          SwitchListTile(
            value: state.notifyEnabled,
            onChanged: (value) => state.setNotifyEnabled(value),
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
            value: me?.readReceipts ?? true,
            onChanged: (value) => _toggleReceipts(context, value),
            activeThumbColor: YoviaColors.gold,
            title: const Text('إيصالات القراءة', style: TextStyle(fontSize: 15)),
            subtitle: const Text(
              'الناس تشوف علامتين لما تقرا رسالتهم',
              style: TextStyle(fontSize: 12, color: YoviaColors.muted),
            ),
          ),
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
              'نسخة الأندرويد · 0.6.0 · نفس حساب يوفيا',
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

  Future<void> _setAway(BuildContext context, bool value) async {
    final state = AppScope.read(context);
    if (!value) {
      await state.setAwayUntil(null);
      return;
    }
    await state.setAwayUntil(DateTime.now().add(const Duration(hours: 3)));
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

class _DurationChip extends StatelessWidget {
  const _DurationChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: YoviaColors.surface2,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0x33C9A14A)),
        ),
        child: Text(label, style: const TextStyle(fontSize: 12.5, color: YoviaColors.text)),
      ),
    );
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
