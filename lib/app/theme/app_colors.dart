import 'package:flutter/material.dart';

/// نظام الألوان الموحد لتطبيق My Cars
/// متطابق مع هوية التطبيق وتصميم لوحة التحكم والشاشات في التصميم الهندسي.
class AppColors {
  AppColors._();

  // اللون الأساسي ودرجاته (الأزرق الملكي الزاهي المستوحى من الشاشة الافتتاحية واللوحة)
  static const Color primary = Color(0xFF1E88E5);
  static const Color primaryDark = Color(0xFF1565C0);
  static const Color primaryLight = Color(0xFFE3F2FD);
  static const Color primaryGradientStart = Color(0xFF1E88E5);
  static const Color primaryGradientEnd = Color(0xFF1565C0);

  // الألوان الثانوية والتركيز
  static const Color accent = Color(0xFF29B6F6);
  static const Color secondary = Color(0xFF0D47A1);

  // ألوان الخلفيات
  static const Color background = Color(0xFFF8FAFC); // خلفية رمادية فاتحة نقية
  static const Color surface = Colors.white; // خلفية البطاقات والعناصر البيضاء
  static const Color surfaceVariant = Color(0xFFF1F5F9); // خلفية فرعية خفيفة
  static const Color scaffoldBackground = Color(0xFFF8FAFC);

  // ألوان النصوص
  static const Color textPrimary = Color(0xFF0F172A); // نص داكن رئيسي فائق الوضوح
  static const Color textSecondary = Color(0xFF64748B); // نص رمادي وسيط للعناوين الفرعية
  static const Color textMuted = Color(0xFF94A3B8); // نص خافت للملاحظات والمعلومات الهامشية
  static const Color textWhite = Colors.white;

  // ألوان الحالات (كما ورد بالقسم 13.1 من الوثيقة الهندسية)
  static const Color statusGood = Color(0xFF10B981); // أخضر للحالة الجيدة ومستوى الزيت الممتاز
  static const Color statusGoodLight = Color(0xFFECFDF5);
  static const Color statusWarning = Color(0xFFF59E0B); // برتقالي للتنبيهات واقتراب موعد الصيانة
  static const Color statusWarningLight = Color(0xFFFFFBEB);
  static const Color statusDanger = Color(0xFFEF4444); // أحمر للتجاوزات والمشكلات العاجلة
  static const Color statusDangerLight = Color(0xFFFEF2F2);
  static const Color statusInfo = Color(0xFF3B82F6); // أزرق للمعلومات العامة

  // الحدود والفواصل
  static const Color border = Color(0xFFE2E8F0);
  static const Color borderLight = Color(0xFFF1F5F9);
  static const Color divider = Color(0xFFE2E8F0);

  // الظلال
  static Color shadow = const Color(0xFF0F172A).withValues(alpha: 0.06);
  static Color shadowDark = const Color(0xFF0F172A).withValues(alpha: 0.12);
}
