import 'package:flutter_riverpod/flutter_riverpod.dart';

/// موفر حالة شريط التنقل السفلي (BottomNavigationBar)
/// يراقب التبويب والمسار النشط حالياً لضمان تحديث الأيقونة المفعلة بدقة واحترافية
final bottomNavIndexProvider = NotifierProvider<BottomNavNotifier, int>(() {
  return BottomNavNotifier();
});

class BottomNavNotifier extends Notifier<int> {
  @override
  int build() => 2; // الرئيسية هي التبويب الأوسط والنشط افتراضياً

  /// تعيين التبويب النشط
  void setIndex(int index) {
    state = index;
  }

  /// إعادة تعيين التبويب النشط إلى الشاشة الرئيسية في المنتصف (2)
  void resetToHome() {
    state = 2;
  }
}
