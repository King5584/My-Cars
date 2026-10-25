import 'dart:io';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../../data/models/document_model.dart';
import '../../data/repositories/settings_repository.dart';
import '../../domain/services/oil_tracking_service.dart';
import '../constants/database_constants.dart';

/// موفر خدمة الإشعارات المحلية عبر Riverpod
final notificationServiceProvider = Provider<NotificationService>((ref) {
  final settingsRepo = ref.watch(settingsRepositoryProvider);
  return NotificationService(settingsRepo);
});

/// مخزن حالة تفعيل/إيقاف الإشعارات المحلية
class NotificationsEnabledNotifier extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    try {
      final settingsRepo = ref.watch(settingsRepositoryProvider);
      final val = await settingsRepo.getSetting(
        DatabaseConstants.settingNotificationsEnabled,
      );
      if (val == null || val.isEmpty) return true; // الافتراضي مفعل
      return val.toLowerCase() == 'true' || val == '1';
    } catch (_) {
      return true;
    }
  }

  /// تغيير حالة التفعيل وحفظها في إعدادات التطبيق
  Future<void> toggle(bool enabled) async {
    state = AsyncValue.data(enabled);
    try {
      final settingsRepo = ref.read(settingsRepositoryProvider);
      await settingsRepo.setSetting(
        DatabaseConstants.settingNotificationsEnabled,
        enabled.toString(),
      );
      if (!enabled) {
        await ref.read(notificationServiceProvider).cancelAllNotifications();
      }
    } catch (_) {}
  }
}

/// موفر حالة مفتاح الإشعارات لشاشة الإعدادات
final notificationsEnabledProvider =
    AsyncNotifierProvider<NotificationsEnabledNotifier, bool>(
  NotificationsEnabledNotifier.new,
);

/// محرك إدارة الإشعارات المحلية (Local Notifications Engine)
class NotificationService {
  final SettingsRepository? _settingsRepository;
  static final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();

  static bool _isInitialized = false;

  NotificationService([this._settingsRepository]);

  /// قنوات إشعارات أندرويد
  static const String _documentsChannelId = 'my_cars_documents_channel';
  static const String _documentsChannelName = 'تنبيهات انتهاء الوثائق';
  static const String _documentsChannelDesc =
      'إشعارات تذكيرية قبل انتهاء رخص القيادة واستمارات السيارات والتأمين';

  static const String _oilChannelId = 'my_cars_oil_channel';
  static const String _oilChannelName = 'تنبيهات تغيير الزيت والصيانة';
  static const String _oilChannelDesc =
      'إشعارات تنبيهية عند اقتراب أو حلول موعد تغيير زيت المحرك';

  /// تهيئة إعدادات الإشعارات والتوقيت المحلي للتطبيق
  static Future<void> init() async {
    if (_isInitialized) return;

    try {
      tz.initializeTimeZones();

      const androidSettings = AndroidInitializationSettings('@mipmap/launcher_icon');
      const darwinSettings = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );

      const initSettings = InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
        macOS: darwinSettings,
      );

      await _notificationsPlugin.initialize(initSettings);

      // إنشاء القنوات في نظام أندرويد
      if (Platform.isAndroid) {
        final androidImpl = _notificationsPlugin
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>();
        if (androidImpl != null) {
          await androidImpl.createNotificationChannel(
            const AndroidNotificationChannel(
              _documentsChannelId,
              _documentsChannelName,
              description: _documentsChannelDesc,
              importance: Importance.high,
            ),
          );

          await androidImpl.createNotificationChannel(
            const AndroidNotificationChannel(
              _oilChannelId,
              _oilChannelName,
              description: _oilChannelDesc,
              importance: Importance.high,
            ),
          );
        }
      }

      _isInitialized = true;
    } catch (_) {
      // التعامل الآمن لتفادي الأعطال في بيئات الاختبار
    }
  }

  /// التحقق من تفعيل الإشعارات في إعدادات التطبيق
  Future<bool> isEnabled() async {
    try {
      if (_settingsRepository == null) return true;
      final val = await _settingsRepository.getSetting(
        DatabaseConstants.settingNotificationsEnabled,
      );
      if (val == null || val.isEmpty) return true;
      return val.toLowerCase() == 'true' || val == '1';
    } catch (_) {
      return true;
    }
  }

  /// جدولة إشعارات تذكير انتهاء الوثيقة (قبل 30 يوماً، قبل 7 أيام، ويوم الانتهاء)
  Future<void> scheduleDocumentExpiryNotifications({
    required DocumentModel document,
  }) async {
    try {
      if (!await isEnabled()) return;

      final now = DateTime.now();

      // الأيام المحددة للتذكير: 30 يوماً، 7 أيام، ويوم الانتهاء (0 يوم)
      final reminderOffsets = [30, 7, 0];

      for (final offset in reminderOffsets) {
        final scheduledDate = DateTime(
          document.expiryDate.year,
          document.expiryDate.month,
          document.expiryDate.day - offset,
          9, // الساعة 9 صباحاً
          0,
        );

        if (scheduledDate.isAfter(now)) {
          final tzDate = tz.TZDateTime.from(scheduledDate, tz.local);
          final notifId = _generateDocumentNotifId(document.id, offset);

          String title;
          String body;
          if (offset == 30) {
            title = 'تنبيه: اقتراب انتهاء ${document.title}';
            body = 'تنتهي الوثيقة الخاصة بـ (${document.driverName}) بعد 30 يوماً.';
          } else if (offset == 7) {
            title = 'تنبيه هام: ${document.title} تنتهي خلال أسبوع';
            body = 'يتبقى 7 أيام فقط على انتهاء الوثيقة (${document.driverName}).';
          } else {
            title = 'تحذير: انتهاء ${document.title} اليوم!';
            body = 'انتهت صلاحية الوثيقة اليوم (${document.driverName}). يرجى التجديد.';
          }

          const androidDetails = AndroidNotificationDetails(
            _documentsChannelId,
            _documentsChannelName,
            channelDescription: _documentsChannelDesc,
            importance: Importance.high,
            priority: Priority.high,
          );

          const notifDetails = NotificationDetails(
            android: androidDetails,
            iOS: DarwinNotificationDetails(),
          );

          await _notificationsPlugin.zonedSchedule(
            notifId,
            title,
            body,
            tzDate,
            notifDetails,
            androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
          );
        }
      }
    } catch (_) {}
  }

  /// إلغاء كافة الإشعارات المجدولة لوثيقة محددة
  Future<void> cancelDocumentNotifications(String documentId) async {
    try {
      for (final offset in [30, 7, 0]) {
        final notifId = _generateDocumentNotifId(documentId, offset);
        await _notificationsPlugin.cancel(notifId);
      }
    } catch (_) {}
  }

  /// عرض إشعار تنبيهي فوري لزيت المحرك عند اقتراب أو حلول موعد التغيير
  Future<void> showOilChangeNotification({
    required String vehicleName,
    required OilStatus status,
    required int remainingKm,
  }) async {
    try {
      if (!await isEnabled()) return;
      if (status != OilStatus.nearDue &&
          status != OilStatus.due &&
          status != OilStatus.overdue) {
        return;
      }

      String title;
      String body;

      if (status == OilStatus.due || status == OilStatus.overdue) {
        title = 'تنبيه صيانة: حان موعد تغيير زيت $vehicleName!';
        body = 'وصلت قراءة العداد إلى حد الاستحقاق الكامل. يرجى تغيير الزيت فوراً للحفاظ على المحرك.';
      } else {
        title = 'تذكير صيانة: اقتراب موعد تغيير الزيت ($vehicleName)';
        body = 'تبقى $remainingKm كم فقط على موعد الصيانة القادم لزيت المحرك.';
      }

      const androidDetails = AndroidNotificationDetails(
        _oilChannelId,
        _oilChannelName,
        channelDescription: _oilChannelDesc,
        importance: Importance.high,
        priority: Priority.high,
      );

      const notifDetails = NotificationDetails(
        android: androidDetails,
        iOS: DarwinNotificationDetails(),
      );

      final notifId = (vehicleName.hashCode ^ 8888).abs() % 2147483647;
      await _notificationsPlugin.show(
        notifId,
        title,
        body,
        notifDetails,
      );
    } catch (_) {}
  }

  /// إلغاء كافة الإشعارات في التطبيق
  Future<void> cancelAllNotifications() async {
    try {
      await _notificationsPlugin.cancelAll();
    } catch (_) {}
  }

  /// توليد معرف رقمي فريد وموثوق لكل إشعار مجدول
  int _generateDocumentNotifId(String documentId, int offsetDays) {
    return (documentId.hashCode ^ (offsetDays * 1000)).abs() % 2147483647;
  }
}
