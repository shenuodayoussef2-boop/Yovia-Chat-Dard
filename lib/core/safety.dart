/// Local, offline check for messages that push him toward money, codes or
/// personal details. Runs on the phone with no model call, so it works with no
/// connection and costs nothing.
library;

class Safety {
  Safety._();

  static final List<RegExp> _codes = [
    RegExp(r'(?<![\w])(otp|pin|cvv)(?![\w])', caseSensitive: false),
    RegExp(r'كود|كلمة\s*السر|الرقم\s*السري|رمز\s*التحقق|رمز\s*التأكيد|كود\s*التحقق|كود\s*التفعيل'),
    RegExp(r'(verification|security|login)\s*code', caseSensitive: false),
    RegExp(r'password|passcode', caseSensitive: false),
  ];

  static final List<RegExp> _money = [
    RegExp(r'فودافون\s*كاش|انستا\s*باي|إنستا\s*باي|انستاباي|محفظة|فودافون|اتصالات\s*كاش|اورنج\s*كاش'),
    RegExp(r'تحويل|حوّ?ل\s*لي|حوّ?ل\s*على|ارسال\s*مبلغ|ابعت\s*مبلغ|عربون|دفعة\s*مقدمة|مقدم'),
    RegExp(r'حساب\s*بنك|رقم\s*الحساب|ايبان|iban|سويفت|swift', caseSensitive: false),
    RegExp(r'فيزا|فيزا|ماستر\s*كارد|كارت|بطاقة\s*الائتمان|بطاقة\s*الدفع'),
    RegExp(r'paypal|باي\s*بال|western\s*union|ويسترن\s*يونيون|bitcoin|بيتكوين|usdt|crypto', caseSensitive: false),
    RegExp(r'(?<![\w])(wallet|transfer|deposit)(?![\w])', caseSensitive: false),
  ];

  static final List<RegExp> _personal = [
    RegExp(r'الرقم\s*القومي|بطاقة\s*الرقم\s*القومي|صورة\s*البطاقة|صور\s*البطاقة'),
    RegExp(r'جواز\s*السفر|passport', caseSensitive: false),
    RegExp(r'(?<![\w])ssn(?![\w])', caseSensitive: false),
    RegExp(r'عنوان\s*البيت|عنوانك|رقم\s*الشقة'),
  ];

  /// A calm one-liner when the message looks like a lure, otherwise null.
  /// Deliberately conservative: it warns, it never blocks or hides anything.
  static String? riskOf(String body) {
    final text = body.trim();
    if (text.length < 4) return null;
    if (_codes.any((r) => r.hasMatch(text))) {
      return 'الرسالة دي فيها كلام عن كود أو رقم سري. مفيش بنك ولا شركة بتطلب كود في رسالة، متبعتهوش لحد.';
    }
    final money = _money.where((r) => r.hasMatch(text)).length;
    final personal = _personal.where((r) => r.hasMatch(text)).length;
    if (money > 0 && personal > 0) {
      return 'الرسالة دي بتطلب فلوس وبيانات شخصية مع بعض. اتأكد مين اللي بيكلمك قبل ما تبعت أي حاجة.';
    }
    if (money > 0) {
      return 'الرسالة دي فيها طلب تحويل أو فلوس. لو مش متأكد مين اللي بيكلمك، متبعتش أي حاجة قبل ما تتأكد.';
    }
    if (personal > 0) {
      return 'حد بيطلب بياناتك الشخصية. متبعتش صور بطايق أو أرقام قبل ما تتأكد مين اللي بيكلمك.';
    }
    return null;
  }
}
