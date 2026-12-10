import 'package:yovia_chat/core/extract.dart';
import 'package:yovia_chat/core/when_parse.dart';

void main() {
  final now = DateTime(2026, 12, 10, 13, 0); // Thursday 1 PM
  for (final text in [
    'نتقابل بكرة الساعة ٥ مساءً',
    'الاجتماع الخميس الساعة ١١ الصبح',
    'هبعتلك الفاتورة الأسبوع الجاي',
    'كلمني النهاردة بالليل',
    'الدكتور قال معادك يوم الأحد ٩:٣٠',
    'ابعتلي اللوجو',
  ]) {
    final guess = reminderFrom(text, now: now);
    print('$text  ->  ${guess == null ? 'مفيش' : '${guess.label} (${guess.at})'}');
  }
  print('--- bits');
  for (final text in [
    'كلمني على 01012345678 بكرة',
    'العنوان: ١٤ شارع الجلاء، الدور التالت',
    'الحساب ٢٤٠ جنيه والتحويل على 0100 123 4567',
    'تمام يا صاحبي',
  ]) {
    print('$text -> ${bitsOf(text).map((b) => '${b.kind.name}:${b.value}').join(' | ')}');
  }
}
