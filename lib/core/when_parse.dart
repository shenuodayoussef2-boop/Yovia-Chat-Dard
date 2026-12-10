/// Finds a day and a time in a message, on the phone, with no model call.
/// It only proposes a reminder; nothing is scheduled until he taps the chip.
library;

class WhenGuess {
  const WhenGuess(this.at, this.label);

  final DateTime at;
  final String label;
}

const _weekdays = {
  'السبت': DateTime.saturday,
  'الاحد': DateTime.sunday,
  'الأحد': DateTime.sunday,
  'الاتنين': DateTime.monday,
  'الاثنين': DateTime.monday,
  'الاتنبن': DateTime.monday,
  'الثلاثاء': DateTime.tuesday,
  'الاربع': DateTime.wednesday,
  'الأربع': DateTime.wednesday,
  'الاربعاء': DateTime.wednesday,
  'الأربعاء': DateTime.wednesday,
  'الخميس': DateTime.thursday,
  'الجمعة': DateTime.friday,
};

String asciiDigits(String text) {
  const arabic = '٠١٢٣٤٥٦٧٨٩';
  final buffer = StringBuffer();
  for (final rune in text.runes) {
    final char = String.fromCharCode(rune);
    final i = arabic.indexOf(char);
    buffer.write(i >= 0 ? '$i' : char);
  }
  return buffer.toString();
}

/// Null when the message does not name a usable future moment.
WhenGuess? reminderFrom(String body, {DateTime? now}) {
  final base = now ?? DateTime.now();
  final text = asciiDigits(body).replaceAll('\u00a0', ' ');
  if (text.trim().isEmpty) return null;

  // The day.
  var dayOffset = 0;
  var hasDay = false;
  if (RegExp(r'بعد\s*بكرة').hasMatch(text)) {
    dayOffset = 2;
    hasDay = true;
  } else if (RegExp(r'بكرة|غدا|غدًا').hasMatch(text)) {
    dayOffset = 1;
    hasDay = true;
  } else if (RegExp(r'النهاردة|النهارده|اليوم').hasMatch(text)) {
    dayOffset = 0;
    hasDay = true;
  } else {
    for (final entry in _weekdays.entries) {
      if (text.contains(entry.key)) {
        final today = DateTime(base.year, base.month, base.day).weekday;
        var delta = (entry.value - today) % 7;
        if (delta == 0) delta = 7;
        dayOffset = delta;
        hasDay = true;
        break;
      }
    }
  }

  // The time.
  int? hour;
  int? minute;
  final clock = RegExp(r'(?:الساعة|الساعه)\s*(\d{1,2})(?:\s*[:.ـ]\s*(\d{1,2}))?').firstMatch(text) ??
      RegExp(r'\b(\d{1,2})\s*[:.]\s*(\d{2})\b').firstMatch(text);
  if (clock != null) {
    hour = int.tryParse(clock.group(1) ?? '');
    minute = int.tryParse(clock.group(2) ?? '0') ?? 0;
  }

  // Morning / evening words move the hour, and can stand in for a missing one.
  final evening = RegExp(r'مساء|مساءً|بالليل|الليل|العشاء|بعد\s*الظهر|العصر|المغرب').hasMatch(text);
  final morning = RegExp(r'الصبح|صباح|الفجر|بدري').hasMatch(text);
  final noon = RegExp(r'الظهر|الضهر').hasMatch(text);

  if (hour == null) {
    if (noon) {
      hour = 12;
    } else if (evening) {
      hour = 20;
    } else if (morning) {
      hour = 9;
    }
  }
  if (hour != null) {
    if (hour > 23) return null;
    if (evening && hour < 12) hour += 12;
    if ((morning || noon) && hour == 12 && morning) hour = 9;
  }

  if (!hasDay && hour == null) return null;

  final at = DateTime(base.year, base.month, base.day, hour ?? 10, minute ?? 0)
      .add(Duration(days: dayOffset));
  if (!at.isAfter(base.add(const Duration(minutes: 5)))) {
    // A time that already passed today means tomorrow.
    if (hasDay && dayOffset == 0) {
      final tomorrow = at.add(const Duration(days: 1));
      return WhenGuess(tomorrow, _label(tomorrow, base));
    }
    if (!hasDay && hour != null) {
      final tomorrow = at.add(const Duration(days: 1));
      return WhenGuess(tomorrow, _label(tomorrow, base));
    }
    return null;
  }
  if (at.difference(base).inDays > 30) return null;
  return WhenGuess(at, _label(at, base));
}

String _label(DateTime at, DateTime base) {
  final today = DateTime(base.year, base.month, base.day);
  final day = DateTime(at.year, at.month, at.day);
  final diff = day.difference(today).inDays;
  final clock = '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
  if (diff == 0) return 'الساعة $clock';
  if (diff == 1) return 'بكرة $clock';
  if (diff == 2) return 'بعد بكرة $clock';
  return '${at.day}/${at.month} الساعة $clock';
}
