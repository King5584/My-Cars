import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/router.dart';

enum AppFeedbackType { success, error, info, warning }

/// نظام رسائل تأكيد مؤقتة موحد يظهر أعلى الشاشة بحركة ناعمة دون تغطية شريط الحالة أو منع التفاعل
class AppTopFeedback {
  AppTopFeedback._();

  static OverlayEntry? _currentEntry;
  static Timer? _dismissTimer;

  static void showSuccess(BuildContext context, String message) {
    show(context, message: message, type: AppFeedbackType.success);
  }

  static void showError(BuildContext context, String message) {
    show(
      context,
      message: message,
      type: AppFeedbackType.error,
      duration: const Duration(seconds: 4),
    );
  }

  static void showInfo(BuildContext context, String message) {
    show(context, message: message, type: AppFeedbackType.info);
  }

  static void showWarning(BuildContext context, String message) {
    show(
      context,
      message: message,
      type: AppFeedbackType.warning,
      duration: const Duration(seconds: 4),
    );
  }

  // واجهات مختصرة متوافقة مع التسمية الموحدة
  static void success(BuildContext context, String message) =>
      showSuccess(context, message);

  static void error(BuildContext context, String message) =>
      showError(context, message);

  static void info(BuildContext context, String message) =>
      showInfo(context, message);

  static void warning(BuildContext context, String message) =>
      showWarning(context, message);

  static void dismiss() {
    _dismissTimer?.cancel();
    _dismissTimer = null;
    try {
      _currentEntry?.remove();
    } catch (_) {}
    _currentEntry = null;
  }

  static void show(
    BuildContext context, {
    required String message,
    required AppFeedbackType type,
    Duration? duration,
  }) {
    // استخدام طبقة الـ Overlay الجذرية (أو الخاصة بـ AppRouter) لضمان بقاء الرسالة حتى بعد Navigator.pop
    final overlay =
        Overlay.maybeOf(context, rootOverlay: true) ??
        AppRouter.navigatorKey.currentState?.overlay;
    if (overlay == null || !overlay.mounted) return;

    final effectiveDuration =
        duration ??
        (type == AppFeedbackType.error || type == AppFeedbackType.warning
            ? const Duration(seconds: 4)
            : const Duration(seconds: 3));

    // منع تكدس الرسائل فوق بعضها باستبدال أي رسالة نشطة فوراً
    dismiss();

    final entry = OverlayEntry(
      builder: (ctx) => _TopFeedbackBanner(
        message: message,
        type: type,
        onDismiss: dismiss,
        onWidgetDisposed: () {
          _dismissTimer?.cancel();
          _dismissTimer = null;
          _currentEntry = null;
        },
      ),
    );

    _currentEntry = entry;
    overlay.insert(entry);

    _dismissTimer = Timer(effectiveDuration, dismiss);
  }
}

class _TopFeedbackBanner extends StatefulWidget {
  final String message;
  final AppFeedbackType type;
  final VoidCallback onDismiss;
  final VoidCallback onWidgetDisposed;

  const _TopFeedbackBanner({
    required this.message,
    required this.type,
    required this.onDismiss,
    required this.onWidgetDisposed,
  });

  @override
  State<_TopFeedbackBanner> createState() => _TopFeedbackBannerState();
}

class _TopFeedbackBannerState extends State<_TopFeedbackBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<Offset> _slideAnimation;
  late final Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, -0.35),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
    _fadeAnimation = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _controller.forward();
  }

  @override
  void dispose() {
    widget.onWidgetDisposed();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.maybeOf(context);
    final topInset = media?.padding.top ?? 0;
    final disableAnimations = media?.disableAnimations ?? false;

    final (
      Color bgColor,
      Color borderColor,
      Color contentColor,
      IconData icon,
    ) = switch (widget.type) {
      AppFeedbackType.success => (
        const Color(0xFF15803D),
        const Color(0xFF22C55E),
        Colors.white,
        Icons.check_circle_rounded,
      ),
      AppFeedbackType.error => (
        const Color(0xFFDC2626),
        const Color(0xFFF87171),
        Colors.white,
        Icons.error_rounded,
      ),
      AppFeedbackType.info => (
        const Color(0xFF1D4ED8),
        const Color(0xFF60A5FA),
        Colors.white,
        Icons.info_rounded,
      ),
      AppFeedbackType.warning => (
        const Color(0xFFD97706),
        const Color(0xFFFBBF24),
        Colors.white,
        Icons.warning_amber_rounded,
      ),
    };

    final card = Material(
      color: Colors.transparent,
      child: Semantics(
        liveRegion: true,
        container: true,
        label: widget.message,
        child: GestureDetector(
          onTap: widget.onDismiss,
          onVerticalDragEnd: (_) => widget.onDismiss(),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: borderColor.withValues(alpha: 0.45),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.16),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                Icon(icon, color: contentColor, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    widget.message,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                      color: contentColor,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                InkWell(
                  onTap: widget.onDismiss,
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(
                      Icons.close_rounded,
                      color: contentColor.withValues(alpha: 0.85),
                      size: 18,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return Positioned(
      top: topInset + 8,
      left: 16,
      right: 16,
      child: SafeArea(
        top: false,
        bottom: false,
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: disableAnimations
              ? card
              : SlideTransition(
                  position: _slideAnimation,
                  child: FadeTransition(opacity: _fadeAnimation, child: card),
                ),
        ),
      ),
    );
  }
}
