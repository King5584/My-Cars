import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/dashboard/presentation/controllers/bottom_nav_controller.dart';

/// نموذج بيانات كل تبويب في شريط التنقل
class _NavTabItem {
  final String label;
  final IconData activeIcon;
  final IconData inactiveIcon;

  const _NavTabItem({
    required this.label,
    required this.activeIcon,
    required this.inactiveIcon,
  });
}

/// شريط التنقل السفلي الديناميكي المنحني (Curved Dynamic Animated Bottom Navigation Bar)
/// تتحرك فيه الدائرة المتوهجة العائمة مع الانحناء (Notch) بسلاسة كاملة نحو العنصر النشط
/// ترتيب العناصر من اليمين إلى اليسار (RTL):
/// 0: السيارات
/// 1: الصيانة
/// 2: الرئيسية (في المنتصف)
/// 3: التقارير
/// 4: المزيد
class AppBottomNavBar extends ConsumerStatefulWidget {
  final int currentIndex;
  final ValueChanged<int>? onTap;

  const AppBottomNavBar({
    super.key,
    required this.currentIndex,
    this.onTap,
  });

  @override
  ConsumerState<AppBottomNavBar> createState() => _AppBottomNavBarState();
}

class _AppBottomNavBarState extends ConsumerState<AppBottomNavBar>
    with SingleTickerProviderStateMixin {
  static const double _topOffset = 18.0;
  static const double _barContentHeight = 62.0;
  static const double _notchRadius = 46.0;
  static const double _notchDepth = 28.0;

  static const List<_NavTabItem> _tabs = [
    _NavTabItem(
      label: 'السيارات',
      activeIcon: Icons.directions_car_rounded,
      inactiveIcon: Icons.directions_car_outlined,
    ),
    _NavTabItem(
      label: 'الصيانة',
      activeIcon: Icons.build_rounded,
      inactiveIcon: Icons.build_outlined,
    ),
    _NavTabItem(
      label: 'الرئيسية',
      activeIcon: Icons.home_rounded,
      inactiveIcon: Icons.home_outlined,
    ),
    _NavTabItem(
      label: 'التقارير',
      activeIcon: Icons.insert_chart_rounded,
      inactiveIcon: Icons.insert_chart_outlined_rounded,
    ),
    _NavTabItem(
      label: 'المزيد',
      activeIcon: Icons.more_horiz_rounded,
      inactiveIcon: Icons.more_horiz_rounded,
    ),
  ];

  late AnimationController _animController;
  late Animation<double> _xAnimation;
  double? _lastX;
  double? _lastWidth;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _xAnimation = Tween<double>(begin: 0, end: 0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeInOutCubic),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final totalWidth = MediaQuery.of(context).size.width;
    if (_lastWidth != totalWidth) {
      _lastWidth = totalWidth;
      final targetX = _calcCenterX(widget.currentIndex, totalWidth);
      _lastX = targetX;
      _xAnimation = AlwaysStoppedAnimation<double>(targetX);
    }
  }

  @override
  void didUpdateWidget(covariant AppBottomNavBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentIndex != widget.currentIndex) {
      final totalWidth = MediaQuery.of(context).size.width;
      final startX = _lastX ?? _calcCenterX(oldWidget.currentIndex, totalWidth);
      final targetX = _calcCenterX(widget.currentIndex, totalWidth);
      _lastX = targetX;

      _xAnimation = Tween<double>(begin: startX, end: targetX).animate(
        CurvedAnimation(parent: _animController, curve: Curves.easeInOutCubic),
      );
      _animController.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  /// حساب الإحداثي الأفقي لمركز التبويب في اتجاه RTL
  double _calcCenterX(int index, double totalWidth) {
    final sectionWidth = totalWidth / 5.0;
    // في الـ RTL: العنصر 0 هو أقصى اليمين، و 4 هو أقصى اليسار
    return totalWidth - (index + 0.5) * sectionWidth;
  }

  void _handleTap(int index) {
    if (widget.onTap != null) {
      widget.onTap!(index);
    }
    ref.read(bottomNavIndexProvider.notifier).setIndex(index);
  }

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.of(context).padding.bottom;
    final totalHeight = _topOffset + _barContentHeight + bottomPadding;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: SizedBox(
        height: totalHeight,
        child: AnimatedBuilder(
          animation: _xAnimation,
          builder: (context, child) {
            final currentX = _xAnimation.value;

            return Stack(
              clipBehavior: Clip.none,
              children: [
                // 1. خلفية الشريط الكحلية الداكنة الفاخرة مع الانحناء المتحرك ديناميكياً
                Positioned.fill(
                  child: CustomPaint(
                    painter: CurvedBarPainter(
                      barColor: const Color(0xFF0F1A2E), // كحلي داكن فاخر
                      glowColor: const Color(0xFF00C6FF), // نيون سماوي متوهج
                      cx: currentX,
                      topOffset: _topOffset,
                      notchRadius: _notchRadius,
                      notchDepth: _notchDepth,
                    ),
                  ),
                ),

                // 2. صف العناصر والأيقونات (RTL)
                Positioned(
                  left: 0,
                  right: 0,
                  top: _topOffset,
                  bottom: bottomPadding,
                  child: Row(
                    children: List.generate(5, (index) {
                      final item = _tabs[index];
                      final isSelected = widget.currentIndex == index;

                      return Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _handleTap(index),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              // إذا كان هذا العنصر هو النشط، نترك مساحة للدائرة العائمة المتوهجة فوقه
                              if (!isSelected) ...[
                                Icon(
                                  item.inactiveIcon,
                                  size: 23,
                                  color: const Color(0xFF8B9BB4),
                                ),
                                const SizedBox(height: 4),
                              ] else ...[
                                const SizedBox(height: 27),
                              ],
                              Text(
                                item.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: isSelected
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                  color: isSelected
                                      ? Colors.white
                                      : const Color(0xFF8B9BB4),
                                ),
                              ),
                              const SizedBox(height: 6),
                            ],
                          ),
                        ),
                      );
                    }),
                  ),
                ),

                // 3. الدائرة العائمة المتوهجة المتحركة نحو العنصر النشط (تتحرك مع currentX)
                Positioned(
                  top: 2,
                  left: currentX - 29, // تمركز الدائرة تماماً عند currentX (عرض 58 / 2 = 29)
                  child: GestureDetector(
                    onTap: () => _handleTap(widget.currentIndex),
                    child: _buildFloatingButton(widget.currentIndex),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// بناء الدائرة العائمة المتوهجة بتدرجها اللوني الفاخر وأيقونة العنصر النشط
  Widget _buildFloatingButton(int activeIndex) {
    final item = _tabs[activeIndex.clamp(0, 4)];

    return Container(
      width: 58,
      height: 58,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        // تدرج لوني فاخر من البنفسجي إلى الأزرق السماوي المشع
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF9333EA), // بنفسجي ناصع (Purple)
            Color(0xFF7928CA), // بنفسجي عميق
            Color(0xFF2563EB), // أزرق ملكي
            Color(0xFF00D2FE), // سماوي متوهج (Cyan)
          ],
          stops: [0.0, 0.35, 0.70, 1.0],
        ),
        // توهج ناعم ومزدوج يحيط بالدائرة
        boxShadow: const [
          BoxShadow(
            color: Color(0x999333EA),
            blurRadius: 18,
            spreadRadius: 1,
            offset: Offset(-2, -2),
          ),
          BoxShadow(
            color: Color(0xB200D2FE),
            blurRadius: 22,
            spreadRadius: 1,
            offset: Offset(2, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => _handleTap(activeIndex),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                item.activeIcon,
                color: Colors.white,
                size: 24,
              ),
              const SizedBox(height: 1),
              Text(
                item.label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 9.5,
                  fontWeight: FontWeight.bold,
                  letterSpacing: -0.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// رسم منحنى الشريط السفلي مع خط علوي متوهج نيون يتحرك مع موضع العنصر المختار (cx)
class CurvedBarPainter extends CustomPainter {
  final Color barColor;
  final Color glowColor;
  final double cx;
  final double topOffset;
  final double notchRadius;
  final double notchDepth;

  CurvedBarPainter({
    required this.barColor,
    required this.glowColor,
    required this.cx,
    this.topOffset = 18.0,
    this.notchRadius = 46.0,
    this.notchDepth = 28.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final top = topOffset;
    final r = notchRadius;
    final d = notchDepth;

    // 1. مسار جسم الشريط
    final path = Path();
    path.moveTo(0, size.height);
    path.lineTo(0, top + 18);
    path.quadraticBezierTo(0, top, 18, top);

    if (cx - r > 18) {
      path.lineTo(cx - r, top);
    } else {
      path.lineTo(0, top);
    }

    // Smooth S-Curve Notch (انحناء انسيابي ناعم يتمركز عند cx)
    path.cubicTo(
      cx - r * 0.55, top,
      cx - r * 0.45, top + d,
      cx, top + d,
    );
    path.cubicTo(
      cx + r * 0.45, top + d,
      cx + r * 0.55, top,
      cx + r, top,
    );

    if (cx + r < size.width - 18) {
      path.lineTo(size.width - 18, top);
      path.quadraticBezierTo(size.width, top, size.width, top + 18);
    } else {
      path.lineTo(size.width, top);
    }

    path.lineTo(size.width, size.height);
    path.close();

    // 2. تعبئة مساحة الشريط باللون الكحلي الداكن
    final fillPaint = Paint()
      ..color = barColor
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, fillPaint);

    // 3. مسار الحافة العلوية المنحنية
    final borderPath = Path();
    borderPath.moveTo(0, top + 18);
    borderPath.quadraticBezierTo(0, top, 18, top);

    if (cx - r > 18) {
      borderPath.lineTo(cx - r, top);
    } else {
      borderPath.lineTo(0, top);
    }

    borderPath.cubicTo(
      cx - r * 0.55, top,
      cx - r * 0.45, top + d,
      cx, top + d,
    );
    borderPath.cubicTo(
      cx + r * 0.45, top + d,
      cx + r * 0.55, top,
      cx + r, top,
    );

    if (cx + r < size.width - 18) {
      borderPath.lineTo(size.width - 18, top);
      borderPath.quadraticBezierTo(size.width, top, size.width, top + 18);
    } else {
      borderPath.lineTo(size.width, top);
    }

    // 4. توهج علوي خفيف يفصل الشريط عن الصفحة
    final glowPaint = Paint()
      ..color = glowColor.withValues(alpha: 0.28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0);
    canvas.drawPath(borderPath, glowPaint);

    // 5. خط الحافة العلوية بتدرج نيون متوهج يركز الإشعاع حول الـ Notch
    final strokePaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [
          glowColor.withValues(alpha: 0.20),
          glowColor.withValues(alpha: 0.85),
          const Color(0xFF8B5CF6).withValues(alpha: 0.85),
          glowColor.withValues(alpha: 0.85),
          glowColor.withValues(alpha: 0.20),
        ],
        stops: const [0.0, 0.35, 0.5, 0.65, 1.0],
      ).createShader(Rect.fromCenter(
        center: Offset(cx, top + d / 2),
        width: 160,
        height: 60,
      ))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    canvas.drawPath(borderPath, strokePaint);
  }

  @override
  bool shouldRepaint(covariant CurvedBarPainter oldDelegate) =>
      oldDelegate.barColor != barColor ||
      oldDelegate.glowColor != glowColor ||
      oldDelegate.cx != cx ||
      oldDelegate.topOffset != topOffset ||
      oldDelegate.notchRadius != notchRadius ||
      oldDelegate.notchDepth != notchDepth;
}
