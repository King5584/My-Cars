import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// مكون الترويسة العلوية المنحنية القابل لإعادة الاستخدام (Custom Curved Header)
/// متطابق مع التصميم الكحلي الداكن ذي الحواف السفلية المنحنية وبدون أي زر رجوع.
class CustomCurvedHeader extends StatelessWidget {
  /// عنوان الصفحة بالمنتصف
  final String title;

  /// عنصر إضافي اختياري في الجهة اليسرى (مثل زر الإضافة (+) في صفحة سياراتي)
  final Widget? leadingWidget;

  /// عنصر إضافي اختياري آخر في الجهة اليمنى (يحل محل زر القائمة إن وُجد)
  final Widget? actionWidget;

  /// إظهار زر القائمة الجانبية (افتراضياً true)
  final bool showMenuButton;

  /// دالة مخصصة عند الضغط على زر القائمة
  final VoidCallback? onMenuPressed;

  /// عنصر سفلي اختياري داخل الترويسة (مثل TabBar في صفحة الصيانة)
  final Widget? bottomWidget;

  /// ارتفاع مخصص للترويسة (اختياري)
  final double? height;

  const CustomCurvedHeader({
    super.key,
    required this.title,
    this.leadingWidget,
    this.actionWidget,
    this.showMenuButton = true,
    this.onMenuPressed,
    this.bottomWidget,
    this.height,
  });

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.of(context).padding.top;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF092042),
              Color(0xFF0E2E5B),
              Color(0xFF133E78),
            ],
          ),
          borderRadius: BorderRadius.vertical(
            bottom: Radius.circular(30),
          ),
          boxShadow: [
            BoxShadow(
              color: Color(0x33092042),
              blurRadius: 16,
              offset: Offset(0, 6),
            ),
          ],
        ),
        padding: EdgeInsets.only(
          top: topPadding + 14,
          bottom: bottomWidget != null ? 14 : 22,
          left: 16,
          right: 16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // شريط العنوان مع العناصر والقائمة الجانبية وبدون أي زر رجوع
            SizedBox(
              height: 44,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // 1. العنوان في المنتصف تماماً
                  Align(
                    alignment: Alignment.center,
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ),

                  // 2. زر القائمة الجانبية (Hamburger Icon) في الجهة اليمنى (RTL)
                  Align(
                    alignment: Alignment.centerRight,
                    child: actionWidget ??
                        (showMenuButton
                            ? Builder(
                                builder: (headerContext) => InkWell(
                                  onTap: () {
                                    if (onMenuPressed != null) {
                                      onMenuPressed!();
                                    } else {
                                      Scaffold.of(headerContext).openDrawer();
                                    }
                                  },
                                  borderRadius: BorderRadius.circular(12),
                                  child: Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: Colors.white
                                          .withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: const Icon(
                                      Icons.menu_rounded,
                                      color: Colors.white,
                                      size: 22,
                                    ),
                                  ),
                                ),
                              )
                            : const SizedBox.shrink()),
                  ),

                  // 3. زر اختياري في الجهة اليسرى (مثل زر + في صفحة سياراتي)
                  if (leadingWidget != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: leadingWidget!,
                    ),
                ],
              ),
            ),

            // 4. ودجت سفلي اختياري (مثل التبويبات TabBar)
            if (bottomWidget != null) ...[
              const SizedBox(height: 10),
              bottomWidget!,
            ],
          ],
        ),
      ),
    );
  }
}
