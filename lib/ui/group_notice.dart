import 'package:flutter/material.dart';
import 'theme.dart';

/// Kinds of group notices shown inside a conversation.
enum GroupNoticeKind { joinedViaLink, joined, left }

/// Arabic text for a notice. Never names an inviter: a link join only says
/// who joined and that they used the invite link.
String groupNoticeText(GroupNoticeKind kind, String name) {
  final n = name.trim().isEmpty ? 'عضو' : name.trim();
  switch (kind) {
    case GroupNoticeKind.joinedViaLink:
      return '$n انضم عن طريق رابط الدعوة';
    case GroupNoticeKind.joined:
      return '$n انضم للجروب';
    case GroupNoticeKind.left:
      return '$n غادر المجموعة';
  }
}

/// Centered, quiet line in the thread (not a bubble).
class GroupNotice extends StatelessWidget {
  const GroupNotice({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 24),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: YoviaColors.surface2,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(text,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: YoviaColors.muted)),
        ),
      );
}
