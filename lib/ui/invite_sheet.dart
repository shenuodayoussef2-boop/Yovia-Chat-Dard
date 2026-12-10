import 'package:flutter/material.dart';
import 'theme.dart';

class InviteSheet extends StatelessWidget {
  const InviteSheet({super.key, required this.link, required this.onCopy, required this.onReset});
  final String link;
  final VoidCallback onCopy;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('رابط دعوة الجروب', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            const Text('أي حد معاه الرابط يقدر ينضم. ابعته للناس اللي انت عايزهم بس.',
                style: TextStyle(fontSize: 12.5, color: YoviaColors.muted)),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: YoviaColors.surface2, borderRadius: BorderRadius.circular(12)),
              child: SelectableText(link, textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 12.5)),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onCopy,
              icon: const Icon(Icons.copy_rounded, size: 18),
              label: const Text('نسخ الرابط'),
            ),
            TextButton(
              onPressed: onReset,
              child: const Text('إلغاء الرابط وعمل رابط جديد', style: TextStyle(color: YoviaColors.danger)),
            ),
          ],
        ),
      );
}
