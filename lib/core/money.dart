import 'package:intl/intl.dart';

/// All money in the app is stored as whole piasters (قروش) in an `int`,
/// so 0.35 ج = 35 and 1,250 ج = 125000. Integer math keeps every total exact.
class Money {
  Money._();

  static final NumberFormat _whole = NumberFormat('#,##0', 'en_US');
  static final NumberFormat _frac = NumberFormat('#,##0.##', 'en_US');

  /// 125050 -> "1,250.5"
  static String format(int piasters) {
    final negative = piasters < 0;
    final abs = piasters.abs();
    final text = abs % 100 == 0 ? _whole.format(abs ~/ 100) : _frac.format(abs / 100);
    return negative ? '-$text' : text;
  }

  /// Price per sheet, always with two decimals: 35 -> "0.35"
  static String price(int piasters) => (piasters / 100).toStringAsFixed(2);

  /// "1,250.5", "1250", "0.35", "٠٫٣٥" -> piasters. Returns null when not a number.
  static int? parse(String input) {
    var s = input.trim();
    if (s.isEmpty) return null;
    const arabicDigits = '٠١٢٣٤٥٦٧٨٩';
    for (var i = 0; i < arabicDigits.length; i++) {
      s = s.replaceAll(arabicDigits[i], '$i');
    }
    s = s.replaceAll('٫', '.').replaceAll('،', '').replaceAll(',', '');
    final value = double.tryParse(s);
    if (value == null || value.isNaN || value.isInfinite) return null;
    return (value * 100).round();
  }
}

/// Parses a whole positive count (sheets, copies). Accepts Arabic digits.
int? parseCount(String input) {
  var s = input.trim();
  const arabicDigits = '٠١٢٣٤٥٦٧٨٩';
  for (var i = 0; i < arabicDigits.length; i++) {
    s = s.replaceAll(arabicDigits[i], '$i');
  }
  return int.tryParse(s);
}
