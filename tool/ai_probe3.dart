// Checks the daily digest, the chat sorting and the "ask Yovia" answer.
import 'package:yovia_chat/core/yovia_ai.dart';

Future<void> main() async {
  final ai = YoviaAi();

  try {
    final text = await ai.digest([
      'أحمد: المشروع محتاج تسليم الخميس، ابعتلي اللوجو',
      'Mama: هتيجي الجمعة ولا لأ؟',
      'Marco (work): Please share the invoice before the call',
      'محمود: مبروك يا صاحبي على الشقة الجديدة',
      'شركة النور: فاتورة الكهرباء الشهر ده ٢٤٠ جنيه',
    ]);
    print('--- digest\n$text\n');
  } on AiException catch (e) {
    print('digest FAILED: ${e.message}');
  }

  try {
    final groups = await ai.groupChats([
      'أحمد — المشروع محتاج تسليم الخميس',
      'Mama — هتيجي الجمعة؟',
      'Marco (work) — Please share the invoice',
      'محمود — مبروك على الشقة',
      'شركة النور — فاتورة الكهرباء',
      'Yovia — أهلاً بيك',
      'د. سارة — معاد الكشف بكرة',
    ]);
    print('--- groups: $groups');
  } on AiException catch (e) {
    print('groups FAILED: ${e.message}');
  }

  try {
    final answer = await ai.searchAnswer('فين العنوان اللي أحمد بعته؟', [
      'أحمد: العنوان ١٤ شارع الجلاء، الدور التالت، وسط البلد',
      'أحمد: هبعتلك اللوجو بكرة',
      'Mama: هتيجي الجمعة؟',
    ]);
    print('--- search\n$answer');
  } on AiException catch (e) {
    print('search FAILED: ${e.message}');
  }
}
