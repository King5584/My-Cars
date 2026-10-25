import 'package:intl/intl.dart';

/// أدوات مساعدة لتنسيق العملة والمبالغ المالية
class CurrencyFormatter {
  CurrencyFormatter._();

  static final NumberFormat _formatter = NumberFormat('#,##0.##');

  /// تنسيق المبلغ من وحدة الهللة/الوحدة الصغرى إلى النص المعروض: "450 ر.س"
  static String formatMinor(int minorAmount, {String currencySymbol = 'ر.س'}) {
    final amount = minorAmount / 100.0;
    return '${_formatter.format(amount)} $currencySymbol';
  }

  /// تنسيق الأرقام العامة (مثل قراءة العداد: 48,750 كم)
  static String formatNumber(int number, {String unit = 'كم'}) {
    return '${_formatter.format(number)} $unit';
  }
}
