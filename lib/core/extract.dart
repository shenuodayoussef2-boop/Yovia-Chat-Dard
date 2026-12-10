/// Pulls the useful bits out of a message on the phone: a phone number, an
/// amount of money, an address. No model call, no network.
library;

enum BitKind { phone, amount, address }

class MessageBit {
  const MessageBit(this.kind, this.value, this.label);

  final BitKind kind;
  final String value;
  final String label;
}

String _ascii(String text) {
  const arabic = '٠١٢٣٤٥٦٧٨٩';
  final buffer = StringBuffer();
  for (final rune in text.runes) {
    final char = String.fromCharCode(rune);
    final i = arabic.indexOf(char);
    buffer.write(i >= 0 ? '$i' : char);
  }
  return buffer.toString();
}

/// Up to three chips per message: the first phone number, the first amount and
/// a line that reads like an address.
List<MessageBit> bitsOf(String body) {
  final text = _ascii(body).replaceAll('\u00a0', ' ');
  final out = <MessageBit>[];
  if (text.trim().isEmpty) return out;

  final phone = RegExp(r'(\+?\d[\d\s\-]{7,16}\d)').firstMatch(text);
  if (phone != null) {
    final digits = phone.group(1)!.replaceAll(RegExp(r'[^\d+]'), '');
    if (digits.replaceAll('+', '').length >= 8) {
      out.add(MessageBit(BitKind.phone, digits, digits));
    }
  }

  final amount = RegExp(r'(\d[\d,.]{0,9})\s*(جنيه|ج\.م|جنية|EGP|ريال|دولار|درهم|يورو)', caseSensitive: false)
      .firstMatch(text);
  if (amount != null) {
    out.add(MessageBit(BitKind.amount, '${amount.group(1)} ${amount.group(2)}', 'مبلغ ${amount.group(1)} ${amount.group(2)}'));
  }

  final address = RegExp(r'((?:شارع|ش\.|عمارة|عقار|الدور|شقة|كمبوند|مدينة|حي)\s[^،.,\n]{2,40})').firstMatch(text);
  if (address != null) {
    final value = address.group(1)!.trim();
    if (value.length >= 5) out.add(MessageBit(BitKind.address, value, 'العنوان'));
  }

  return out.take(3).toList();
}
