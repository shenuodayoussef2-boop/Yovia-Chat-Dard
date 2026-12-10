import 'package:flutter_test/flutter_test.dart';
import 'package:yovia_chat/core/api.dart';
import 'package:yovia_chat/core/models.dart';
import 'package:yovia_chat/ui/group_notice.dart';

void main() {
  test('join via link names the joiner, never an inviter', () {
    final t = groupNoticeText(GroupNoticeKind.joinedViaLink, 'سارة');
    expect(t, 'سارة انضم عن طريق رابط الدعوة');
    expect(t.contains('ضاف'), false);
  });
  test('leave and empty name', () {
    expect(groupNoticeText(GroupNoticeKind.left, 'علي'), 'علي غادر المجموعة');
    expect(groupNoticeText(GroupNoticeKind.left, ' '), 'عضو غادر المجموعة');
  });
  test('invite code parsing', () {
    const c = '0123456789abcdef01234567';
    expect(inviteCodeFrom('https://yoviachat.vercel.app/#/join/$c'), c);
    expect(inviteCodeFrom('  yoviachat.vercel.app/#/join/$c '), c);
    expect(inviteCodeFrom(c), c);
    expect(inviteCodeFrom('hello'), null);
  });
  test('event rows parse and round trip, no inviter field', () {
    final m = Message.fromJson({
      'id': 'e1', 'conversation_id': 'c', 'sender_id': 'u2', 'created_at': '2026-12-10T10:00:00Z',
      'kind': 'event', 'body': '',
      'event': {'type': 'member_joined', 'via': 'invite_link', 'actor_id': 'u2', 'actor_name': 'سارة', 'at': 1},
    });
    expect(m.isEvent, true);
    expect(m.eventVia, 'invite_link');
    expect(m.actorName, 'سارة');
    final r = Message.fromJson(m.toJson());
    expect(r.isEvent && r.eventType == 'member_joined', true);
    expect(Message.fromJson({'id': 'm', 'kind': 'message', 'body': 'hi', 'created_at': '2026-12-10T10:00:00Z'}).isEvent, false);
  });
}
