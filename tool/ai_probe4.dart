// Checks that the style samples reach the draft prompt and change the voice.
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
    msg('Ahmed', 'ممكن تبعتلي الفاتورة قبل الاجتماع؟', minutesAgo: 10),
  ];
  const style = 'ماشي يا صاحبي، هبعتهالك حالا\nتمام، هظبطه وأرد عليك بالليل\nابعت وانا ارد عليك، متقلقش';
  try {
    final withStyle = await ai.draftReply(thread, myId: 'me', style: style);
    print('--- draft with style\n$withStyle');
  } on AiException catch (e) {
    print('draft FAILED: ${e.message}');
  }
  try {
    final plain = await ai.draftReply(thread, myId: 'me');
    print('--- draft without style\n$plain');
  } on AiException catch (e) {
    print('draft2 FAILED: ${e.message}');
  }
}
