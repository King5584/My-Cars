import 'package:intl/intl.dart';

/// أدوات مساعدة لتنسيق التواريخ بالأرقام الإنجليزية
class AppDateFormatter {
  AppDateFormatter._();

  // تم تغيير 'ar' إلى 'en' لعرض الأرقام الإنجليزية
  static final DateFormat _englishDate = DateFormat('yyyy/MM/dd', 'en');
  static final DateFormat _standardDate = DateFormat('yyyy/MM/dd');

  /// تنسيق التاريخ للعرض: 2025/04/10 (بالأرقام الإنجليزية)
  static String format(DateTime date) {
    try {
      return _englishDate.format(date);
    } catch (_) {
      return _standardDate.format(date);
    }
  }

  /// تحويل النص بتنسيق YYYY-MM-DD إلى DateTime
  static DateTime? parseDate(String? dateStr) {
    if (dateStr == null || dateStr.trim().isEmpty) return null;
    return DateTime.tryParse(dateStr);
  }
}
