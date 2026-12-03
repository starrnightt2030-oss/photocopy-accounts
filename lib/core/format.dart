import 'package:intl/intl.dart';

const _months = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];
const _days = ['الاتنين', 'التلات', 'الأربع', 'الخميس', 'الجمعة', 'السبت', 'الحد'];

String monthName(int m) => _months[m - 1];

/// "3 ديسمبر"
String shortDate(DateTime d) => '${d.day} ${_months[d.month - 1]}';

/// "3 ديسمبر 2026"
String longDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

/// "الخميس، 3 ديسمبر"
String dayDate(DateTime d) => '${_days[d.weekday - 1]}، ${shortDate(d)}';

String timeOf(DateTime d) => DateFormat('h:mm', 'en_US').format(d) + (d.hour < 12 ? ' ص' : ' م');

/// "النهارده" / "امبارح" / "3 ديسمبر"
String relativeDay(DateTime d, [DateTime? now]) {
  final n = now ?? DateTime.now();
  final today = DateTime(n.year, n.month, n.day);
  final day = DateTime(d.year, d.month, d.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'النهارده';
  if (diff == 1) return 'امبارح';
  return shortDate(d);
}

String greeting([DateTime? now]) {
  final h = (now ?? DateTime.now()).hour;
  return h < 12 ? 'صباح الخير' : 'مساء الخير';
}

String plural(int n, String one, String many) => '$n ${n == 1 ? one : many}';
