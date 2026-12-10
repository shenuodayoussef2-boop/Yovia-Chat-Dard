// Exercises the Yovia AI client against the live backend with the same prompts
// the app sends, so the three features are checked end to end before shipping.
//
//   dart run tool/ai_probe.dart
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
    msg('Ahmed', 'يا يوسف، المشروع بتاع المطعم محتاج تسليم يوم الخميس', minutesAgo: 40),
    msg('يوسف', 'تمام، بس الـ logo لسه مش جاهز والعميل بيغير رأيه كل يوم', minutesAgo: 38, mine: true),
    msg('Ahmed', 'طيب ابعتله النسخة اللي عجبتنا وحدد ميعاد اجتماع بكرة الصبح', minutesAgo: 35),
    msg('يوسف', 'ماشي، هبعتله النهاردة بالليل وأكلمه بكرة ١١', minutesAgo: 33, mine: true),
    msg('Ahmed', 'Can you also share the invoice before the meeting? The client asked twice.', minutesAgo: 20),
  ];

  Future<void> run(String label, Future<String> Function() call) async {
    final started = DateTime.now();
    try {
      final out = await call();
      final ms = DateTime.now().difference(started).inMilliseconds;
      print('--- $label (${ms}ms)\n$out\n');
    } on AiException catch (e) {
      print('--- $label FAILED: ${e.message}\n');
    }
  }

  await run('summary', () => ai.summarize(thread, me: 'يوسف', peer: 'Ahmed'));
  await run('draft', () => ai.draftReply(thread, me: 'يوسف', peer: 'Ahmed'));
  await run('suggestions', () async {
    final list = await ai.suggestReplies(thread, me: 'يوسف', peer: 'Ahmed');
    return list.map((e) => '- $e').join('\n');
  });
  await run('translate ar->en', () => ai.translate('هبعتلك الفاتورة قبل الاجتماع بكرة'));
  await run('translate en->ar', () => ai.translate('Can you also share the invoice before the meeting?'));
}
