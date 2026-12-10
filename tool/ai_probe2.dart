// Checks the two calls the auto-translate and away-mode features use.
import 'package:yovia_chat/core/models.dart';
import 'package:yovia_chat/core/yovia_ai.dart';

Message msg(String who, String body, {int minutesAgo = 0, bool mine = false}) => Message(
      id: 'm$minutesAgo$who',
      conversationId: 'c1',
      senderId: mine ? 'me' : who,
      senderName: mine ? 'يوسف' : who,
      body: body,
      createdAt: DateTime.now().subtract(Duration(minutes: minutesAgo)),
    );

Future<void> main() async {
  final ai = YoviaAi();
  final thread = [
    msg('Marco', 'Hi Youssef, can we move the call to Friday?', minutesAgo: 12),
    msg('يوسف', 'تمام، الجمعة أحسن', minutesAgo: 10, mine: true),
    msg('Marco', 'Great. Also send me the invoice when you can.', minutesAgo: 6),
  ];
  try {
    final out = await ai.translateMany([
      'Hi Youssef, can we move the call to Friday?',
      'ماشي، هبعتلك الفاتورة بكرة الصبح',
      'Great. Also send me the invoice when you can.',
    ]);
    print('--- translateMany (${out.length})');
    for (var i = 0; i < out.length; i++) {
      print('${i + 1}) ${out[i]}');
    }
  } on AiException catch (e) {
    print('translateMany FAILED: ${e.message}');
  }
  try {
    final reply = await ai.awayReply(thread, me: 'يوسف', peer: 'Marco');
    print('--- awayReply\n$reply');
  } on AiException catch (e) {
    print('awayReply FAILED: ${e.message}');
  }
}
