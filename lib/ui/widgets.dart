import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../core/models.dart';
import 'theme.dart';

/// The Yovia mark, the same one the web app shows in its header.
class YoviaMark extends StatelessWidget {
  const YoviaMark({super.key, this.size = 32, this.radius = 9});

  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SvgPicture.asset(
        'assets/img/logo.svg',
        width: size,
        height: size,
        fit: BoxFit.cover,
      ),
    );
  }
}

class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.label, this.url, this.size = 52, this.isGroup = false});

  final String label;
  final String? url;
  final double size;
  final bool isGroup;

  @override
  Widget build(BuildContext context) {
    final initial = label.trim().isEmpty ? '؟' : label.trim().substring(0, 1).toUpperCase();
    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [YoviaColors.slate, Color(0xFF3A4756)],
        ),
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      child: Text(
        initial,
        style: TextStyle(
          fontFamily: kFontFamily,
          fontSize: size * 0.4,
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
      ),
    );

    if (url == null || url!.isEmpty) {
      return isGroup
          ? Stack(
              children: [
                fallback,
                Positioned(
                  bottom: 2,
                  left: 2,
                  child: Container(
                    padding: EdgeInsets.all(size * 0.04),
                    decoration: const BoxDecoration(color: YoviaColors.bg, shape: BoxShape.circle),
                    child: Icon(Icons.groups_rounded, size: size * 0.24, color: YoviaColors.goldSoft),
                  ),
                ),
              ],
            )
          : fallback;
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.32),
      child: Image.network(
        url!,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => fallback,
        loadingBuilder: (_, child, progress) => progress == null ? child : fallback,
      ),
    );
  }
}

/// A thin strip that only appears when the connection is gone, so the person
/// knows why nothing is moving.
class ConnectionBanner extends StatelessWidget {
  const ConnectionBanner({super.key, required this.online});

  final bool online;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      height: online ? 0 : 34,
      color: const Color(0xFF2A2313),
      child: online
          ? null
          : const Center(
              child: Text(
                'مفيش اتصال - هتشتغل أول ما النت يرجع',
                style: TextStyle(fontFamily: kFontFamily, fontSize: 12.5, color: YoviaColors.goldSoft),
              ),
            ),
    );
  }
}

String formatClock(DateTime time) {
  final h = time.hour.toString().padLeft(2, '0');
  final m = time.minute.toString().padLeft(2, '0');
  return '$h:$m';
}

const _weekdays = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];

String formatChatTime(DateTime? time) {
  if (time == null) return '';
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(time.year, time.month, time.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return formatClock(time);
  if (diff == 1) return 'أمس';
  if (diff < 7) return _weekdays[time.weekday - 1];
  return '${time.day.toString().padLeft(2, '0')}/${time.month.toString().padLeft(2, '0')}/${time.year}';
}

String formatDayHeader(DateTime time) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(time.year, time.month, time.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'النهاردة';
  if (diff == 1) return 'أمس';
  if (diff < 7) return _weekdays[time.weekday - 1];
  return '${time.day}/${time.month}/${time.year}';
}

String previewOf(Message? message) {
  if (message == null) return '';
  if (message.deleted) return 'رسالة اتحذفت';
  if (message.body.isNotEmpty) return message.body;
  if (message.imageUrl != null) return '📷 صورة';
  if (message.fileUrl != null) return '📎 ملف';
  return '';
}
