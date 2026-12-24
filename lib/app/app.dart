import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/repositories/backup_repository.dart';
import '../data/repositories/vehicle_repository.dart';
import '../data/repositories/notifications_repository.dart';
import '../core/services/notification_service.dart';
import '../features/notifications/presentation/controllers/notifications_controller.dart';
import 'router.dart';
import 'theme/app_theme.dart';

/// التطبيق الرئيسي My Cars مع ضبط الاتجاه العربي RTL ومراقبة دورة حياة التطبيق للنسخ التلقائي
class MyCarsApp extends ConsumerStatefulWidget {
  const MyCarsApp({super.key});

  @override
  ConsumerState<MyCarsApp> createState() => _MyCarsAppState();
}

class _MyCarsAppState extends ConsumerState<MyCarsApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    NotificationService.onNotificationTap = (payload) {
      if (payload == null || payload.isEmpty) return;
      final navigator = AppRouter.navigatorKey.currentState;
      if (navigator == null) {
        // Keep the route until MaterialApp has installed its Navigator.
        _queuedNotificationRoute = payload;
      } else {
        _navigateFromNotification(payload);
      }
    };
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _openQueuedNotification();
      _refreshOilNotifications();
      _checkAndPerformAutoBackup();
    });
  }

  String? _queuedNotificationRoute;

  void _openQueuedNotification() {
    final launchRoute = NotificationService.takePendingNotificationPayload();
    final route = launchRoute ?? _queuedNotificationRoute;
    _queuedNotificationRoute = null;
    if (route != null) _navigateFromNotification(route);
  }

  Future<void> _navigateFromNotification(String payload) async {
    final parts = payload.split('|');
    final route = parts.first;
    if (parts.length > 2 && parts[2].isNotEmpty) {
      await ref
          .read(notificationsRepositoryProvider)
          .markDeliveredAndRead(parts[2]);
      ref.invalidate(appNotificationsProvider);
      ref.invalidate(unreadNotificationsCountProvider);
    }
    Object? argument;
    if (parts.length > 1 && parts[1].isNotEmpty) {
      argument = await ref
          .read(vehicleRepositoryProvider)
          .getVehicleById(parts[1]);
    }
    AppRouter.navigatorKey.currentState?.pushNamed(route, arguments: argument);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    NotificationService.onNotificationTap = null;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // مراقبة حالات مغادرة أو تجميد التطبيق لتنفيذ النسخ الاحتياطي التلقائي
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _checkAndPerformAutoBackup();
    }
    if (state == AppLifecycleState.resumed) {
      _refreshOilNotifications(invalidate: true);
      _checkAndPerformAutoBackup();
    }
  }

  Future<void> _refreshOilNotifications({bool invalidate = false}) async {
    if (!Platform.isAndroid) return;
    try {
      if (invalidate) {
        ref.invalidate(appNotificationsProvider);
        ref.invalidate(unreadNotificationsCountProvider);
      }
      await ref.read(appNotificationsProvider.future);
    } catch (error, stackTrace) {
      debugPrint('Oil notification reconciliation failed: $error\n$stackTrace');
    }
  }

  /// التحقق من الحاجة لنسخة تلقائية (تغيّر البيانات + مرور 24 ساعة أو يوم جديد) وتنفيذها بصمت وأمان
  Future<void> _checkAndPerformAutoBackup() async {
    try {
      await ref.read(backupRepositoryProvider).runAutoBackupIfNeeded();
      ref.invalidate(backupStatusProvider);
    } catch (_) {
      // تنفيذ صامت لحماية سلاسة التطبيق دون إزعاج المستخدم
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: AppRouter.navigatorKey,
      title: 'My Cars - إدارة وصيانة السيارات',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,

      // التوجيه الإجباري للواجهة باللغة العربية (RTL)
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],

      // مسار البداية وموجه التنقل
      initialRoute: AppRouter.initial,
      onGenerateRoute: AppRouter.onGenerateRoute,
    );
  }
}

/// توافقية عكسية مع الاسم البرمجي السابق
typedef CarCareApp = MyCarsApp;
