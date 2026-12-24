import 'dart:io';
import 'dart:developer' as developer;

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../../data/models/app_notification_model.dart';
import '../../data/models/document_model.dart';
import '../../data/repositories/notifications_repository.dart';
import '../../data/repositories/settings_repository.dart';
import '../../domain/services/oil_tracking_service.dart';
import '../../domain/services/periodic_maintenance_service.dart';
import '../../features/maintenance/domain/models/periodic_maintenance_models.dart';
import '../constants/car_care_tips.dart';
import '../constants/database_constants.dart';
import '../utils/date_formatter.dart';

typedef NotificationSender = Future<void> Function(
  int id,
  String title,
  String body,
  NotificationDetails details,
  String? payload,
);
typedef PermissionChecker = Future<bool> Function();
typedef PermissionRequester = Future<bool> Function();

/// موفر خدمة الإشعارات المحلية عبر Riverpod
final notificationServiceProvider = Provider<NotificationService>((ref) {
  final settingsRepo = ref.watch(settingsRepositoryProvider);
  final notificationsRepo = ref.watch(notificationsRepositoryProvider);
  return NotificationService(
    settingsRepository: settingsRepo,
    notificationsRepository: notificationsRepo,
  );
});

/// مخزن حالة تفعيل/إيقاف الإشعارات المحلية (المفتاح الرئيسي)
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
    } catch (error, stackTrace) {
      developer.log(
        'Could not read notification preference; using enabled default',
        name: 'MyCars.notifications',
        error: error,
        stackTrace: stackTrace,
      );
      return true;
    }
  }

  /// تغيير حالة التفعيل وحفظها في إعدادات التطبيق
  Future<bool> toggle(bool enabled) async {
    state = AsyncValue.data(enabled);
    try {
      final settingsRepo = ref.read(settingsRepositoryProvider);
      await settingsRepo.setSetting(
        DatabaseConstants.settingNotificationsEnabled,
        enabled.toString(),
      );
      if (!enabled) {
        await ref.read(notificationServiceProvider).cancelAllNotifications();
        return true;
      } else {
        final allowed = await ref.read(notificationServiceProvider).requestPermissions();
        return allowed;
      }
    } catch (error, stackTrace) {
      developer.log(
        'Could not update notification preference',
        name: 'MyCars.notifications',
        error: error,
        stackTrace: stackTrace,
      );
      return false;
    }
  }
}

/// موفر حالة مفتاح الإشعارات لشاشة الإعدادات
final notificationsEnabledProvider =
    AsyncNotifierProvider<NotificationsEnabledNotifier, bool>(
      NotificationsEnabledNotifier.new,
    );

/// محرك إدارة الإشعارات المحلية (Local Notifications Engine)
class NotificationService {
  final SettingsRepository? settingsRepository;
  final NotificationsRepository? notificationsRepository;
  final NotificationSender? notificationSender;
  final PermissionChecker? systemPermissionChecker;
  final PermissionRequester? systemPermissionRequester;
  static final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();
  static const MethodChannel _settingsChannel = MethodChannel(
    'my_cars/notifications',
  );

  static bool _isInitialized = false;
  static void Function(String? payload)? onNotificationTap;
  static String? _pendingNotificationPayload;

  static String? takePendingNotificationPayload() {
    final payload = _pendingNotificationPayload;
    _pendingNotificationPayload = null;
    return payload;
  }

  static void _handleNotificationTap(String? payload) {
    if (payload == null || payload.isEmpty) return;
    final handler = onNotificationTap;
    if (handler == null) {
      _pendingNotificationPayload = payload;
    } else {
      handler(payload);
    }
  }

  NotificationService({
    this.settingsRepository,
    this.notificationsRepository,
    this.notificationSender,
    this.systemPermissionChecker,
    this.systemPermissionRequester,
  });

  Future<void> _showNotification(
    int id,
    String title,
    String body,
    NotificationDetails details, {
    String? payload,
  }) {
    final sender = notificationSender;
    if (sender != null) return sender(id, title, body, details, payload);
    return _notificationsPlugin.show(
      id,
      title,
      body,
      details,
      payload: payload,
    );
  }

  /// قنوات إشعارات أندرويد
  static const String _documentsChannelId = 'my_cars_documents_channel';
  static const String _documentsChannelName = 'تنبيهات انتهاء الوثائق';
  static const String _documentsChannelDesc =
      'إشعارات تذكيرية قبل انتهاء رخص القيادة واستمارات السيارات والتأمين';

  static const String _oilChannelId = 'my_cars_oil_channel';
  static const String _oilChannelName = 'تنبيهات تغيير الزيت والصيانة';
  static const String _oilChannelDesc =
      'إشعارات تنبيهية عند اقتراب أو حلول موعد تغيير زيت المحرك';

  static const String _maintenanceChannelId = 'my_cars_maintenance_channel';
  static const String _maintenanceChannelName = 'تنبيهات الصيانة القادمة';
  static const String _maintenanceChannelDesc =
      'إشعارات تذكيرية بأعمال الصيانة الدورية القادمة للسيارة';

  static const String _tipsChannelId = 'my_cars_tips_channel';
  static const String _tipsChannelName = 'نصائح العناية بالسيارة';
  static const String _tipsChannelDesc =
      'نصائح أسبوعية متنوعة للمحافظة على السيارة';

  /// تهيئة إعدادات الإشعارات والتوقيت المحلي للتطبيق
  static Future<void> init() async {
    if (_isInitialized) return;

    try {
      tz.initializeTimeZones();
      // Match the operating system timezone; never assume a fixed region.
      try {
        final zone = await _settingsChannel.invokeMethod<String>(
          'getLocalTimeZone',
        );
        if (zone != null && zone.isNotEmpty) {
          tz.setLocalLocation(tz.getLocation(zone));
        }
      } catch (error, stackTrace) {
        developer.log(
          'Could not detect local timezone; keeping timezone database default',
          name: 'MyCars.notifications',
          error: error,
          stackTrace: stackTrace,
        );
      }

      const androidSettings = AndroidInitializationSettings(
        '@mipmap/launcher_icon',
      );
      const darwinSettings = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );

      const initSettings = InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
        macOS: darwinSettings,
      );

      await _notificationsPlugin.initialize(
        initSettings,
        onDidReceiveNotificationResponse: (NotificationResponse response) {
          _handleNotificationTap(response.payload);
        },
      );

      final launchDetails = await _notificationsPlugin
          .getNotificationAppLaunchDetails();
      if (launchDetails?.didNotificationLaunchApp ?? false) {
        _handleNotificationTap(launchDetails?.notificationResponse?.payload);
      }

      // إنشاء القنوات في نظام أندرويد
      if (Platform.isAndroid) {
        final androidImpl = _notificationsPlugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        if (androidImpl != null) {
          await androidImpl.createNotificationChannel(
            const AndroidNotificationChannel(
              _documentsChannelId,
              _documentsChannelName,
              description: _documentsChannelDesc,
              importance: Importance.high,
              playSound: true,
              enableVibration: true,
            ),
          );

          await androidImpl.createNotificationChannel(
            const AndroidNotificationChannel(
              _oilChannelId,
              _oilChannelName,
              description: _oilChannelDesc,
              importance: Importance.high,
              playSound: true,
              enableVibration: true,
            ),
          );

          await androidImpl.createNotificationChannel(
            const AndroidNotificationChannel(
              _maintenanceChannelId,
              _maintenanceChannelName,
              description: _maintenanceChannelDesc,
              importance: Importance.high,
              playSound: true,
              enableVibration: true,
            ),
          );

          await androidImpl.createNotificationChannel(
            const AndroidNotificationChannel(
              _tipsChannelId,
              _tipsChannelName,
              description: _tipsChannelDesc,
              importance: Importance.defaultImportance,
              playSound: true,
            ),
          );
        }
      }

      _isInitialized = true;
    } catch (error, stackTrace) {
      developer.log(
        'Notification initialization failed',
        name: 'MyCars.notifications',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// التحقق من حالة صلاحية الإشعارات الفعلية على مستوى النظام
  Future<bool> areSystemNotificationsEnabled() async {
    final checker = systemPermissionChecker;
    if (checker != null) return checker();
    try {
      if (Platform.isAndroid) {
        final androidImpl = _notificationsPlugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        return await androidImpl?.areNotificationsEnabled() ?? true;
      }
      return true;
    } catch (error, stackTrace) {
      developer.log(
        'Failed to check system notification permission',
        name: 'MyCars.notifications',
        error: error,
        stackTrace: stackTrace,
      );
      return true;
    }
  }

  /// طلب صلاحيات الإشعارات على Android 13+ و iOS
  Future<bool> requestPermissions() async {
    final requester = systemPermissionRequester;
    if (requester != null) return requester();
    try {
      if (Platform.isAndroid) {
        final androidImpl = _notificationsPlugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        final granted = await androidImpl?.requestNotificationsPermission();
        return granted ?? true;
      }
      if (Platform.isIOS) {
        final iosImpl = _notificationsPlugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >();
        final granted = await iosImpl?.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        return granted ?? false;
      }
      return true;
    } catch (error, stackTrace) {
      developer.log(
        'Notification permission request failed',
        name: 'MyCars.notifications',
        error: error,
        stackTrace: stackTrace,
      );
      return false;
    }
  }

  Future<void> openNotificationSettings() async {
    if (Platform.isAndroid) {
      await _settingsChannel.invokeMethod<void>('openNotificationSettings');
    }
  }

  Future<bool> _ensureAndroidNotificationPermission() async {
    if (!Platform.isAndroid) return true;
    try {
      final android = _notificationsPlugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      final enabled = await android?.areNotificationsEnabled();
      if (enabled == true) return true;

      final settings = settingsRepository;
      if (settings == null) return false;
      final alreadyPrompted = await settings.getSetting(
        DatabaseConstants.settingNotificationsPermissionPrompted,
      );
      if (alreadyPrompted == 'true') return false;

      // Ask once when a real alert is due; leave future attempts to system settings.
      await settings.setSetting(
        DatabaseConstants.settingNotificationsPermissionPrompted,
        'true',
      );
      return await android?.requestNotificationsPermission() ?? false;
    } catch (error, stackTrace) {
      developer.log(
        'Could not verify or request Android notification permission',
        name: 'MyCars.notifications',
        error: error,
        stackTrace: stackTrace,
      );
      return false;
    }
  }

  /// التحقق من تفعيل مفتاح إعداد معين
  Future<bool> _isSettingEnabled(String key) async {
    try {
      if (settingsRepository == null) return true;
      final val = await settingsRepository!.getSetting(key);
      if (val == null || val.isEmpty) return true;
      return val.toLowerCase() == 'true' || val == '1';
    } catch (error, stackTrace) {
      developer.log(
        'Could not read notification preference',
        name: 'MyCars.notifications',
        error: error,
        stackTrace: stackTrace,
      );
      return true;
    }
  }

  /// التحقق من تفعيل الإشعارات في إعدادات التطبيق
  Future<bool> isEnabled() =>
      _isSettingEnabled(DatabaseConstants.settingNotificationsEnabled);

  /// التحقق من تفعيل إشعارات نوع محدد
  Future<bool> isOilEnabled() async {
    return isEnabled();
  }

  Future<bool> isDocumentEnabled() async {
    return isEnabled();
  }

  Future<bool> isMaintenanceEnabled() async {
    return isEnabled();
  }

  /// جدولة إشعارات تذكير انتهاء الوثيقة عند المراحل: 90، 60، 30، 10 أيام
  Future<void> scheduleDocumentExpiryNotifications({
    required DocumentModel document,
    String? vehicleName,
  }) async {
    try {
      if (!await isDocumentEnabled()) return;

      final now = DateTime.now();
      final expiryDay = DateTime(
        document.expiryDate.year,
        document.expiryDate.month,
        document.expiryDate.day,
      );
      final today = DateTime(now.year, now.month, now.day);
      final daysUntilExpiry = expiryDay.difference(today).inDays;

      // لا نجدول تنبيهات لموعد انتهى مسبقاً
      if (daysUntilExpiry < 0) return;

      final expiryStr = AppDateFormatter.format(document.expiryDate);
      final vehicleLabel = (vehicleName != null && vehicleName.trim().isNotEmpty)
          ? ' ($vehicleName)'
          : '';

      const reminderOffsets = [90, 60, 30, 10];
      int? activeStage;
      for (final offset in reminderOffsets) {
        if (daysUntilExpiry <= offset) {
          activeStage = offset;
        }
      }

      if (activeStage != null && notificationsRepository != null) {
        final dedupKey = 'doc_${document.id}_stage_$activeStage';
        final existing = await notificationsRepository!.getByDedupKey(dedupKey);
        final isTombstone = existing != null &&
            (existing.status == 'deleted' ||
                existing.status == 'sent' ||
                existing.status == 'suppressed');
        if (!isTombstone) {
          final (title, body) = _docStageTexts(
            stage: activeStage,
            docTitle: document.title,
            vehicleLabel: vehicleLabel,
            expiryStr: expiryStr,
            daysUntilExpiry: daysUntilExpiry,
          );
          final notifId = _generateDocumentNotifId(document.id, activeStage);
          await notificationsRepository!.insertNotification(
            AppNotificationModel(
              id: 'notif_doc_${document.id}_$activeStage',
              dedupKey: dedupKey,
              type: AppNotificationType.document,
              title: title,
              body: body,
              vehicleId: document.vehicleId,
              entityId: document.id,
              targetRoute: '/documents-wallet',
              createdAt: now,
              alertLevel: activeStage,
              notificationId: notifId,
              status: 'sent',
            ),
          );
        }
      }

      for (final offset in reminderOffsets) {
        final scheduledDate = DateTime(
          document.expiryDate.year,
          document.expiryDate.month,
          document.expiryDate.day - offset,
          9,
          0,
        );

        if (scheduledDate.isAfter(now)) {
          final dedupKey = 'doc_${document.id}_stage_$offset';
          final existing =
              await notificationsRepository?.getByDedupKey(dedupKey);
          if (existing != null &&
              (existing.status == 'deleted' ||
                  existing.status == 'sent' ||
                  existing.status == 'suppressed')) {
            continue;
          }

          final tzDate = tz.TZDateTime.from(scheduledDate, tz.local);
          final notifId = _generateDocumentNotifId(document.id, offset);
          final (title, body) = _docStageTexts(
            stage: offset,
            docTitle: document.title,
            vehicleLabel: vehicleLabel,
            expiryStr: expiryStr,
            daysUntilExpiry: offset,
          );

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
            payload: '/documents-wallet|${document.vehicleId ?? ''}|notif_doc_${document.id}_$offset',
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
          );

          await notificationsRepository?.replaceScheduledNotification(
            AppNotificationModel(
              id: 'notif_doc_${document.id}_$offset',
              dedupKey: dedupKey,
              type: AppNotificationType.document,
              title: title,
              body: body,
              vehicleId: document.vehicleId,
              entityId: document.id,
              targetRoute: '/documents-wallet',
              createdAt: now,
              alertLevel: offset,
              notificationId: notifId,
              scheduledAt: scheduledDate,
              status: 'scheduled',
            ),
          );
        }
      }
    } catch (error, stackTrace) {
      developer.log(
        'Could not schedule document expiration notifications for ${document.id}',
        name: 'MyCars.notifications',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  (String, String) _docStageTexts({
    required int stage,
    required String docTitle,
    required String vehicleLabel,
    required String expiryStr,
    required int daysUntilExpiry,
  }) {
    return switch (stage) {
      90 => (
        'تنبيه مبكر بقرب انتهاء $docTitle$vehicleLabel',
        'تنتهي صلاحية $docTitle$vehicleLabel بتاريخ $expiryStr (متبقي $daysUntilExpiry يوماً).',
      ),
      60 => (
        'تذكير بضرورة التخطيط لتجديد $docTitle$vehicleLabel',
        'متبقي $daysUntilExpiry يوماً على انتهاء $docTitle$vehicleLabel بتاريخ $expiryStr.',
      ),
      30 => (
        'تحذير بقرب موعد انتهاء $docTitle$vehicleLabel',
        'اقترب موعد انتهاء $docTitle$vehicleLabel بتاريخ $expiryStr (متبقي $daysUntilExpiry يوماً).',
      ),
      _ => (
        'تنبيه عاجل بضرورة تجديد $docTitle$vehicleLabel',
        'تنتهي صلاحية $docTitle$vehicleLabel بتاريخ $expiryStr (متبقي $daysUntilExpiry يوماً فقط). يرجى التجديد فوراً.',
      ),
    };
  }

  /// إلغاء كافة الإشعارات المجدولة لوثيقة محددة
  Future<void> cancelDocumentNotifications(String documentId) async {
    try {
      await notificationsRepository?.deleteByEntityId(documentId);
      for (final offset in [90, 60, 30, 10, 7, 1, 0]) {
        final notifId = _generateDocumentNotifId(documentId, offset);
        try {
          await _notificationsPlugin.cancel(notifId);
        } catch (_) {}
      }
    } catch (error, stackTrace) {
      developer.log(
        'Could not cancel document notifications for $documentId',
        name: 'MyCars.notifications',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// عرض وحفظ إشعار تنبيهي لزيت المحرك مع منع التكرار لنفس الحالة ودورة الزيت
  Future<bool> showOilChangeNotification({
    String? vehicleId,
    required String vehicleName,
    required OilStatus status,
    required int remainingKm,
    int? lastOilChangeOdometerKm,
  }) async {
    String? cycleKey;
    try {
      if (!await isOilEnabled()) return false;
      if (status != OilStatus.nearDue &&
          status != OilStatus.due &&
          status != OilStatus.overdue) {
        return false;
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

      cycleKey =
          'oil_${vehicleId ?? vehicleName}_${lastOilChangeOdometerKm ?? 0}_${status.name}';
      final notificationId = _stableId(cycleKey);

      // منع التكرار: إذا كان نفس الإشعار محفوظاً مسبقاً في قاعدة البيانات لا نعيد إرساله
      if (notificationsRepository != null) {
        final inserted = await notificationsRepository!.insertNotification(
          AppNotificationModel(
            id: cycleKey,
            dedupKey: cycleKey,
            type: AppNotificationType.oil,
            title: title,
            body: body,
            vehicleId: vehicleId,
            entityId: vehicleId,
            targetRoute: '/oil-tracking',
            createdAt: DateTime.now(),
            status: 'dispatching',
            notificationId: notificationId,
          ),
        );
        if (!inserted) return false;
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

      await _showNotification(
        notificationId,
        title,
        body,
        notifDetails,
        payload: _oilPayload(vehicleId),
      );
      await notificationsRepository?.markSent(cycleKey, DateTime.now());
      return true;
    } catch (error, stackTrace) {
      if (cycleKey != null) {
        await notificationsRepository?.deleteByDedupKey(cycleKey);
      }
      developer.log(
        'Failed to show oil notification',
        name: 'MyCars.notifications',
        error: error,
        stackTrace: stackTrace,
      );
      return false;
    }
  }

  /// حفظ وعرض إشعار صيانة قادمة مع منع التكرار
  Future<bool> notifyUpcomingMaintenance({
    required String vehicleId,
    required String vehicleName,
    required String maintenanceTitle,
    required int remainingKm,
    required String entityId,
  }) async {
    String? dedupKey;
    try {
      if (!await isMaintenanceEnabled()) return false;
      dedupKey = 'maint_due_${vehicleId}_$entityId';
      final title = 'تذكير صيانة قادمة: $maintenanceTitle';
      final body = remainingKm <= 0
          ? 'حان موعد $maintenanceTitle للسيارة ($vehicleName).'
          : 'يتبقى $remainingKm كم على موعد $maintenanceTitle للسيارة ($vehicleName).';

      if (notificationsRepository != null) {
        final inserted = await notificationsRepository!.insertNotification(
          AppNotificationModel(
            id: dedupKey,
            dedupKey: dedupKey,
            type: AppNotificationType.maintenance,
            title: title,
            body: body,
            vehicleId: vehicleId,
            entityId: entityId,
            targetRoute: '/maintenance',
            createdAt: DateTime.now(),
            status: 'dispatching',
            notificationId: _stableId(dedupKey),
          ),
        );
        if (!inserted) return false;
      }

      const androidDetails = AndroidNotificationDetails(
        _maintenanceChannelId,
        _maintenanceChannelName,
        channelDescription: _maintenanceChannelDesc,
        importance: Importance.high,
        priority: Priority.high,
      );

      const notifDetails = NotificationDetails(
        android: androidDetails,
        iOS: DarwinNotificationDetails(),
      );

      final notifId = _stableId(dedupKey);
      await _showNotification(
        notifId,
        title,
        body,
        notifDetails,
        payload: '/maintenance',
      );
      await notificationsRepository?.markSent(dedupKey, DateTime.now());
      return true;
    } catch (error, stackTrace) {
      if (dedupKey != null) {
        await notificationsRepository?.deleteByDedupKey(dedupKey);
      }
      developer.log(
        'Failed to show maintenance notification',
        name: 'MyCars.notifications',
        error: error,
        stackTrace: stackTrace,
      );
      return false;
    }
  }

  /// إلغاء إشعارات دورة الزيت لسيارة محددة عند تغيير الزيت أو تصحيح العداد
  Future<void> cancelOilNotificationsForVehicle(String vehicleId) async {
    try {
      final ids =
          await notificationsRepository?.allOilNotificationIds(vehicleId) ??
          const <int>[];
      for (final id in ids) {
        await _notificationsPlugin.cancel(id);
      }
      await notificationsRepository?.deleteScheduledOilNotifications(
        vehicleId,
      );
    } catch (error, stackTrace) {
      developer.log(
        'Failed to cancel scheduled oil notifications for vehicle $vehicleId',
        name: 'MyCars.notifications',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  static (String, String) monthlyOilReminderText(int month) {
    return switch (month) {
      1 => ('تذكير الزيت', 'مر شهر على تغيير الزيت، تابع حالته.'),
      2 => ('متابعة الزيت', 'مر شهران على تغيير الزيت.'),
      3 => ('تذكير الصيانة', 'مرّت ثلاثة أشهر على تغيير الزيت.'),
      4 => ('التخطيط للتغيير', 'يوصى بالتخطيط لتغيير الزيت.'),
      5 => ('اقترب موعد التغيير', 'اقترب موعد تغيير الزيت، تابع حالته.'),
      6 => (
        'تنبيه تغيير الزيت',
        'حفاظاً على سلامة المحرك، يوصى بتغيير الزيت وفق توصية الشركة المصنعة حتى لو لم تكتمل المسافة.',
      ),
      7 => (
        'متابعة متأخرة',
        'تجاوزت المدة المحددة للتذكير، راجع موعد تغيير الزيت.',
      ),
      8 => ('تحذير الزيت', 'مرّت ثمانية أشهر على تغيير الزيت.'),
      9 => ('تأخر تغيير الزيت', 'يوصى بمراجعة الزيت وتغييره.'),
      10 => ('تحذير شديد', 'تأخر تغيير الزيت، لا تؤجل الصيانة.'),
      11 => ('تنبيه عاجل', 'مرّت 11 شهراً على تغيير الزيت.'),
      12 => (
        'تنبيه سنوي',
        'مر عام كامل على تغيير الزيت، راجع ضرورة تغييره فوراً.',
      ),
      24 => (
        'تنبيه نهائي',
        'مر عامان على تغيير الزيت، يجب مراجعة حالة الزيت وتغييره وفق توصية المصنع.',
      ),
      _ => (
        'تذكير شهري',
        'مر $month شهراً على تغيير الزيت، لا تهمل صيانة المحرك.',
      ),
    };
  }

  /// Schedule the next two years of monthly reminders for the current cycle.
  /// Reconciliation when the app is next opened extends this rolling window.
  Future<void> scheduleOilTimeReminders({
    required String vehicleId,
    required String vehicleName,
    required String cycleId,
    required DateTime changedAt,
    required int changedAtKm,
    required int currentKm,
    required int intervalKm,
  }) async {
    if (!await isOilEnabled() || intervalKm <= 0) return;
    try {
      const schedulingHorizonMonths = 24;
      final now = DateTime.now();
      final oldIds =
          await notificationsRepository?.scheduledOilNotificationIds(
            vehicleId,
          ) ??
          const <int>[];
      final newScheduledIds = <int>{};
      for (var month = 1; month <= schedulingHorizonMonths; month++) {
        final id = _oilTimeNotifId(cycleId, month);
        final anniversary = OilTrackingService.monthAnniversary(changedAt, month);
        final date = DateTime(
          anniversary.year,
          anniversary.month,
          anniversary.day,
          9,
        );
        if (!date.isAfter(now)) continue;

        final eventId = 'oil_time_${cycleId}_$month';
        final existing = await notificationsRepository?.getByDedupKey(eventId);
        // منع إعادة جدولة أو إظهار شهر سبق حذفه أو إرساله
        if (existing != null &&
            (existing.status == 'deleted' ||
                existing.status == 'sent' ||
                existing.status == 'suppressed')) {
          continue;
        }

        newScheduledIds.add(id);
        final (baseTitle, baseBody) = monthlyOilReminderText(month);
        final title = '$baseTitle ($vehicleName)';
        final isWarningMonth = month >= 6;
        final color = month >= 12
            ? const Color(0xFFB91C1C)
            : (isWarningMonth
                ? const Color(0xFFDC2626)
                : (month == 5
                    ? const Color(0xFFF97316)
                    : const Color(0xFF16A34A)));

        await _notificationsPlugin.zonedSchedule(
          id,
          title,
          baseBody,
          tz.TZDateTime.from(date, tz.local),
          NotificationDetails(
            android: AndroidNotificationDetails(
              _oilChannelId,
              _oilChannelName,
              channelDescription: _oilChannelDesc,
              importance: Importance.high,
              priority: Priority.high,
              color: color,
              playSound: true,
              enableVibration: true,
            ),
            iOS: const DarwinNotificationDetails(),
          ),
          payload: _oilPayload(vehicleId, eventId),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
        await notificationsRepository?.replaceScheduledNotification(
          AppNotificationModel(
            id: eventId,
            dedupKey: eventId,
            type: AppNotificationType.oil,
            title: title,
            body: baseBody,
            vehicleId: vehicleId,
            entityId: vehicleId,
            targetRoute: '/oil-tracking',
            createdAt: now,
            alertLevel: month * 100,
            oilCycleId: cycleId,
            notificationId: id,
            scheduledAt: date,
            status: 'scheduled',
          ),
        );
      }
      final staleIds = oldIds
          .where((id) => !newScheduledIds.contains(id))
          .toList();
      for (final oldId in staleIds) {
        await _notificationsPlugin.cancel(oldId);
      }
      await notificationsRepository?.cancelScheduledOilNotificationIds(staleIds);
      final priorCycleIds =
          await notificationsRepository?.oilNotificationIdsForOtherCycles(
            vehicleId,
            cycleId,
          ) ??
          const <int>[];
      for (final oldId in priorCycleIds) {
        await _notificationsPlugin.cancel(oldId);
      }
      await notificationsRepository?.cancelScheduledOilNotificationsExceptCycle(
        vehicleId,
        cycleId,
      );
      await _deliverDueOilReminders(vehicleId);
    } catch (error, stackTrace) {
      developer.log(
        'Could not schedule oil reminders for vehicle $vehicleId and cycle $cycleId',
        name: 'MyCars.notifications',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<void> _deliverDueOilReminders(String vehicleId) async {
    try {
    if (notificationsRepository == null) return;
    final due = await notificationsRepository!.dueUnsentOilReminders(
      vehicleId,
      DateTime.now(),
    );
    if (due.isEmpty) return;
    if (Platform.isAndroid) {
      final android = _notificationsPlugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (await android?.areNotificationsEnabled() == false) return;
    }
    final active = await _notificationsPlugin.getActiveNotifications();
    final activeIds = active.map((notification) => notification.id).toSet();
    for (final event in due) {
      final id = event.notificationId;
      if (id == null) continue;
      if (!activeIds.contains(id)) {
        await _showNotification(
          id,
          event.title,
          event.body,
          const NotificationDetails(
            android: AndroidNotificationDetails(
              _oilChannelId,
              _oilChannelName,
              channelDescription: _oilChannelDesc,
              importance: Importance.high,
              priority: Priority.high,
            ),
            iOS: DarwinNotificationDetails(),
          ),
          payload: _oilPayload(vehicleId, event.id),
        );
      }
      await notificationsRepository!.markSent(event.id, DateTime.now());
    }
    } catch (error, stackTrace) {
      developer.log(
        'Could not deliver due oil reminders for vehicle $vehicleId',
        name: 'MyCars.notifications',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<bool> evaluateOilTimeLimit({
    required String vehicleId,
    required String vehicleName,
    required String cycleId,
    required DateTime changedAt,
    required int currentKm,
    required int changedAtKm,
    required int intervalKm,
  }) async {
    final monthsElapsed = _completedMonths(changedAt, DateTime.now());
    if (monthsElapsed < 1 || intervalKm <= 0) {
      return false;
    }
    final month = monthsElapsed.clamp(1, 24);
    final key = 'oil_time_${cycleId}_$month';
    final existing = await notificationsRepository?.getByDedupKey(key);
    if (existing?.status == 'sent' ||
        existing?.status == 'deleted' ||
        existing?.status == 'suppressed' ||
        existing?.status == 'cancelled') {
      return false;
    }
    if (existing?.status == 'scheduled') return false;
    if (existing != null) {
      if (await _isNotificationActive(existing.notificationId)) {
        await notificationsRepository?.markSent(key, DateTime.now());
        return false;
      }
      await notificationsRepository?.removeFailedDispatch(key);
    }
    if (!await isOilEnabled()) return false;
    if (!await _ensureAndroidNotificationPermission()) return false;
    final (baseTitle, baseBody) = monthlyOilReminderText(month);
    final title = '$baseTitle ($vehicleName)';
    final notificationId = _oilTimeNotifId(cycleId, month);
    final inserted =
        await notificationsRepository?.insertNotification(
          AppNotificationModel(
            id: key,
            dedupKey: key,
            type: AppNotificationType.oil,
            title: title,
            body: baseBody,
            vehicleId: vehicleId,
            entityId: vehicleId,
            targetRoute: '/oil-tracking',
            createdAt: DateTime.now(),
            alertLevel: month * 100,
            oilCycleId: cycleId,
            notificationId: notificationId,
            status: 'dispatching',
          ),
        ) ??
        true;
    if (!inserted) return false;
    try {
      await _showNotification(
        notificationId,
        title,
        baseBody,
        NotificationDetails(
          android: AndroidNotificationDetails(
            _oilChannelId,
            _oilChannelName,
            channelDescription: _oilChannelDesc,
            importance: month >= 6 ? Importance.max : Importance.high,
            priority: month >= 6 ? Priority.max : Priority.high,
            color: month >= 6
                ? const Color(0xFFDC2626)
                : const Color(0xFF16A34A),
          ),
          iOS: const DarwinNotificationDetails(),
        ),
        payload: _oilPayload(vehicleId, key),
      );
      await notificationsRepository?.markSent(key, DateTime.now());
      return true;
    } catch (error, stackTrace) {
      await notificationsRepository?.removeFailedDispatch(key);
      developer.log(
        'Failed to show oil time-limit notification',
        name: 'MyCars.notifications',
        error: error,
        stackTrace: stackTrace,
      );
      return false;
    }
  }

  /// Evaluate all mileage milestones once per oil-change cycle. If several
  /// thresholds were crossed between readings, emit only the highest one.
  Future<bool> evaluateOilMileageMilestones({
    required String vehicleId,
    required String vehicleName,
    required String cycleId,
    required int currentKm,
    required int changedAtKm,
    required int intervalKm,
  }) async {
    if (!await isOilEnabled() || intervalKm <= 0 || currentKm < changedAtKm) {
      return false;
    }
    final percentage = ((currentKm - changedAtKm) * 100 / intervalKm)
        .clamp(0, 100)
        .floor();
    const levels = OilTrackingService.mileageAlertLevels;
    final reached = levels.where((level) => percentage >= level).toList();
    if (reached.isEmpty) return false;
    final level = reached.last;
    final key = 'oil_mileage_${cycleId}_$level';
    final notifId = _oilMileageNotifId(cycleId, level);
    if (!await _ensureAndroidNotificationPermission()) return false;
    if (notificationsRepository != null) {
      final existing = await notificationsRepository!.getByDedupKey(key);
      if (existing?.status == 'sent' ||
          existing?.status == 'suppressed' ||
          existing?.status == 'deleted' ||
          existing?.status == 'cancelled') {
        return false;
      }
      if (existing != null) {
        if (await _isNotificationActive(existing.notificationId)) {
          await notificationsRepository!.markSent(key, DateTime.now());
          return false;
        }
        await notificationsRepository!.removeFailedDispatch(key);
      }
      final inserted = await notificationsRepository!.insertNotification(
        AppNotificationModel(
          id: key,
          dedupKey: key,
          type: AppNotificationType.oil,
          title: _oilMilestoneTitle(level, vehicleName),
          body: _oilMilestoneBody(
            level,
            vehicleName,
            drivenKm: currentKm - changedAtKm,
            remainingKm: (intervalKm - (currentKm - changedAtKm)).clamp(
              0,
              intervalKm,
            ),
            percentage: percentage,
          ),
          vehicleId: vehicleId,
          entityId: vehicleId,
          targetRoute: '/oil-tracking',
          createdAt: DateTime.now(),
          alertLevel: level,
          oilCycleId: cycleId,
          notificationId: notifId,
          status: 'dispatching',
        ),
      );
      if (!inserted) return false;
    }
    try {
      await _showNotification(
        notifId,
        _oilMilestoneTitle(level, vehicleName),
        _oilMilestoneBody(
          level,
          vehicleName,
          drivenKm: currentKm - changedAtKm,
          remainingKm: (intervalKm - (currentKm - changedAtKm)).clamp(
            0,
            intervalKm,
          ),
          percentage: percentage,
        ),
        NotificationDetails(
          android: AndroidNotificationDetails(
            _oilChannelId,
            _oilChannelName,
            channelDescription: _oilChannelDesc,
            importance: Importance.high,
            priority: Priority.high,
            color: _oilColor(level),
          ),
          iOS: DarwinNotificationDetails(),
        ),
        payload: _oilPayload(vehicleId, key),
      );
      await notificationsRepository?.markSent(key, DateTime.now());
    } catch (error, stackTrace) {
      await notificationsRepository?.removeFailedDispatch(key);
      developer.log(
        'Failed to show oil mileage notification',
        name: 'MyCars.notifications',
        error: error,
        stackTrace: stackTrace,
      );
      return false;
    }
    if (notificationsRepository != null) {
      for (final skipped in reached.where((candidate) => candidate < level)) {
        final skippedKey = 'oil_mileage_${cycleId}_$skipped';
        await notificationsRepository!.insertNotification(
          AppNotificationModel(
            id: skippedKey,
            dedupKey: skippedKey,
            type: AppNotificationType.oil,
            title: _oilMilestoneTitle(skipped, vehicleName),
            body: _oilMilestoneBody(
              skipped,
              vehicleName,
              drivenKm: currentKm - changedAtKm,
              remainingKm: (intervalKm - (currentKm - changedAtKm)).clamp(
                0,
                intervalKm,
              ),
              percentage: percentage,
            ),
            vehicleId: vehicleId,
            entityId: vehicleId,
            targetRoute: '/oil-tracking',
            createdAt: DateTime.now(),
            isRead: true,
            alertLevel: skipped,
            oilCycleId: cycleId,
            status: 'suppressed',
          ),
        );
      }
    }
    return true;
  }

  String _oilMilestoneTitle(int level, String vehicleName) => switch (level) {
    25 => 'متابعة زيت $vehicleName',
    50 => 'استهلاك زيت $vehicleName وصل 50%',
    80 => 'اقترب موعد تغيير زيت $vehicleName',
    90 => 'تحذير شديد: زيت $vehicleName',
    _ => 'يجب تغيير زيت $vehicleName الآن',
  };

  Color _oilColor(int level) => switch (level) {
    25 => const Color(0xFF16A34A),
    50 => const Color(0xFF15803D),
    80 => const Color(0xFFF97316),
    90 => const Color(0xFFC2410C),
    _ => const Color(0xFFDC2626),
  };

  String _oilMilestoneBody(
    int level,
    String vehicleName, {
    required int drivenKm,
    required int remainingKm,
    required int percentage,
  }) {
    final advice = switch (level) {
      25 => 'تابع حالة الزيت.',
      50 => 'راقب مستوى الزيت وحالته.',
      80 => 'يوصى بتغيير الزيت في أقرب وقت ممكن.',
      90 => 'يوصى بشدة بتغيير الزيت لتجنب الأضرار.',
      _ => 'يجب تغيير الزيت الآن وفق توصية الشركة المصنعة.',
    };
    return '$vehicleName: استهلاك الزيت $percentage%، المقطوع $drivenKm كم، '
        'المتبقي $remainingKm كم. $advice';
  }

  int _oilTimeNotifId(String key, int month) => _stableId('time_$key$month');
  String _oilPayload(String? vehicleId, [String? eventId]) {
    if (vehicleId == null) return '/oil-tracking';
    return eventId == null
        ? '/oil-tracking|$vehicleId'
        : '/oil-tracking|$vehicleId|$eventId';
  }

  int _oilMileageNotifId(String key, int level) =>
      _stableId('mileage_${key}_$level');

  Future<bool> _isNotificationActive(int? notificationId) async {
    if (!Platform.isAndroid || notificationId == null) return false;
    try {
      final android = _notificationsPlugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      final active = await android?.getActiveNotifications();
      return active?.any((notification) => notification.id == notificationId) ??
          false;
    } catch (error, stackTrace) {
      developer.log(
        'Could not inspect active Android notifications',
        name: 'MyCars.notifications',
        error: error,
        stackTrace: stackTrace,
      );
      return false;
    }
  }

  int _stableId(String value) {
    var hash = 0x811c9dc5;
    for (final unit in value.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0x7fffffff;
    }
    return hash;
  }

  int _completedMonths(DateTime from, DateTime to) {
    var months = (to.year - from.year) * 12 + to.month - from.month;
    if (to.day < from.day) months--;
    return months < 0 ? 0 : months;
  }

  /// إلغاء كافة الإشعارات في التطبيق
  Future<void> cancelAllNotifications() async {
    try {
      await _notificationsPlugin.cancelAll();
    } catch (error, stackTrace) {
      developer.log(
        'Could not cancel all local notifications',
        name: 'MyCars.notifications',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<void> cancelNotification(int notificationId) async {
    try {
      await _notificationsPlugin.cancel(notificationId);
    } catch (error, stackTrace) {
      developer.log(
        'Could not cancel notification $notificationId',
        name: 'MyCars.notifications',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// جدولة النصائح الأسبوعية للعناية بالسيارة (نصيحة واحدة أسبوعياً على مستوى التطبيق من أصل 52 نصيحة)
  Future<void> scheduleWeeklyCarCareTips({DateTime? nowOverride}) async {
    try {
      if (!await isEnabled()) return;
      final now = nowOverride ?? DateTime.now();

      // حساب رقم الأسبوع المطلق لتوزيع الـ 52 نصيحة دون تكرار قبل استنفاد المجموعة
      final epoch = DateTime(2026, 1, 5); // يوم إثنين مرجعي
      final currentWeekIndex =
          now.difference(epoch).inDays < 0 ? 0 : (now.difference(epoch).inDays ~/ 7);

      // 1. التحقق من نصيحة الأسبوع الحالي وإظهارها في المركز إذا لم تُرسل أو تُحذف بعد
      final currentKey = 'weekly_tip_w$currentWeekIndex';
      final existingCurrent =
          await notificationsRepository?.getByDedupKey(currentKey);
      if (existingCurrent == null) {
        final tip = CarCareTips.tipForWeek(currentWeekIndex);
        final notifId = _stableId(currentKey);
        final inserted =
            await notificationsRepository?.insertNotification(
              AppNotificationModel(
                id: currentKey,
                dedupKey: currentKey,
                type: AppNotificationType.tip,
                title: tip.title,
                body: tip.body,
                targetRoute: '/dashboard',
                createdAt: now,
                alertLevel: tip.tipNumber,
                notificationId: notifId,
                status: 'dispatching',
              ),
            ) ??
            true;
        if (inserted) {
          try {
            await _showNotification(
              notifId,
              tip.title,
              tip.body,
              const NotificationDetails(
                android: AndroidNotificationDetails(
                  _tipsChannelId,
                  _tipsChannelName,
                  channelDescription: _tipsChannelDesc,
                  importance: Importance.defaultImportance,
                  priority: Priority.defaultPriority,
                ),
                iOS: DarwinNotificationDetails(),
              ),
              payload: '/dashboard||$currentKey',
            );
            await notificationsRepository?.markSent(currentKey, now);
          } catch (_) {
            await notificationsRepository?.removeFailedDispatch(currentKey);
          }
        }
      }

      // 2. جدولة 12 أسبوعاً قادماً مسبقاً في Android دون الاعتماد على فتح التطبيق
      for (var offset = 1; offset <= 12; offset++) {
        final targetWeek = currentWeekIndex + offset;
        final scheduledDate = epoch.add(Duration(days: targetWeek * 7, hours: 10));
        if (!scheduledDate.isAfter(now)) continue;

        final key = 'weekly_tip_w$targetWeek';
        final existing = await notificationsRepository?.getByDedupKey(key);
        if (existing != null &&
            (existing.status == 'deleted' ||
                existing.status == 'sent' ||
                existing.status == 'suppressed')) {
          continue;
        }

        final tip = CarCareTips.tipForWeek(targetWeek);
        final notifId = _stableId(key);

        await _notificationsPlugin.zonedSchedule(
          notifId,
          tip.title,
          tip.body,
          tz.TZDateTime.from(scheduledDate, tz.local),
          const NotificationDetails(
            android: AndroidNotificationDetails(
              _tipsChannelId,
              _tipsChannelName,
              channelDescription: _tipsChannelDesc,
              importance: Importance.defaultImportance,
              priority: Priority.defaultPriority,
            ),
            iOS: DarwinNotificationDetails(),
          ),
          payload: '/dashboard||$key',
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );

        await notificationsRepository?.replaceScheduledNotification(
          AppNotificationModel(
            id: key,
            dedupKey: key,
            type: AppNotificationType.tip,
            title: tip.title,
            body: tip.body,
            targetRoute: '/dashboard',
            createdAt: now,
            alertLevel: tip.tipNumber,
            notificationId: notifId,
            scheduledAt: scheduledDate,
            status: 'scheduled',
          ),
        );
      }
    } catch (error, stackTrace) {
      developer.log(
        'Could not schedule weekly car care tips',
        name: 'MyCars.notifications',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// تقييم وإرسال تنبيهات الصيانة الدورية (المسافة والوقت) للسيارة مع منع التكرار واحترام Tombstones
  /// يرسل أعلى مرحلة مستحقة فقط (80 / 90 / 100) عند القفزات الكبيرة، ولا يؤثر على تنبيهات الزيت أو الوثائق
  Future<bool> evaluatePeriodicMaintenanceNotifications({
    required String vehicleId,
    required String vehicleName,
    required List<PeriodicMaintenanceEvaluation> evaluations,
  }) async {
    if (!await isMaintenanceEnabled()) return false;
    final repo = notificationsRepository;
    if (repo == null) return false;

    bool sentAny = false;
    final now = DateTime.now();

    for (final eval in evaluations) {
      final stage = PeriodicMaintenanceService.highestCrossedAlertStage(eval);
      if (stage == null) continue;

      final dedupKey =
          'periodic_${vehicleId}_${eval.config.typeCode}_${eval.cycleKey}_$stage';
      final existing = await repo.getByDedupKey(dedupKey);
      if (existing != null &&
          (existing.status == 'sent' ||
              existing.status == 'deleted' ||
              existing.status == 'suppressed')) {
        continue;
      }

      // منع إرسال المراحل الأدنى إذا كانت مرحلة أعلى قد أُرسلت أو حُذفت لنفس الدورة
      final higherStages = [100, 90, 80].where((s) => s > stage);
      bool blockedByHigher = false;
      for (final hs in higherStages) {
        final hKey =
            'periodic_${vehicleId}_${eval.config.typeCode}_${eval.cycleKey}_$hs';
        final hExisting = await repo.getByDedupKey(hKey);
        if (hExisting != null &&
            (hExisting.status == 'sent' || hExisting.status == 'deleted')) {
          blockedByHigher = true;
          break;
        }
      }
      if (blockedByHigher) continue;

      final title = switch (stage) {
        100 => eval.status == PeriodicMaintenanceStatus.overdue
            ? 'تجاوز موعد: ${eval.config.nameAr}'
            : 'حان موعد: ${eval.config.nameAr}',
        90 => 'تنبيه عاجل: ${eval.config.nameAr}',
        _ => 'اقترب موعد: ${eval.config.nameAr}',
      };

      final detailParts = <String>['سيارة $vehicleName'];
      if (eval.overdueKm > 0) {
        detailParts.add('متجاوزة بمقدار ${eval.overdueKm} كم');
      } else if (eval.remainingKm != null) {
        detailParts.add('المتبقي ${eval.remainingKm} كم');
      }
      if (eval.overdueDays > 0) {
        detailParts.add('متجاوزة بمقدار ${eval.overdueDays} يوماً');
      } else if (eval.remainingDays != null) {
        detailParts.add('المتبقي ${eval.remainingDays} يوماً');
      }
      final body = detailParts.join(' • ');

      final notifId = dedupKey.hashCode.abs() % 2000000000;
      final payload = '/maintenance|$vehicleId|$dedupKey';

      final inserted = await repo.insertNotification(
        AppNotificationModel(
          id: 'notif_${now.microsecondsSinceEpoch}_$notifId',
          dedupKey: dedupKey,
          type: AppNotificationType.maintenance,
          title: title,
          body: body,
          vehicleId: vehicleId,
          entityId: eval.config.typeCode,
          targetRoute: '/maintenance',
          isRead: false,
          createdAt: now,
          alertLevel: stage,
          oilCycleId: eval.cycleKey,
          notificationId: notifId,
          sentAt: now,
          status: 'sent',
        ),
      );
      if (!inserted) continue;

      try {
        if (await _ensureAndroidNotificationPermission()) {
          await _showNotification(
            notifId,
            title,
            body,
            const NotificationDetails(
              android: AndroidNotificationDetails(
                _maintenanceChannelId,
                _maintenanceChannelName,
                channelDescription: _maintenanceChannelDesc,
                importance: Importance.high,
                priority: Priority.high,
              ),
              iOS: DarwinNotificationDetails(),
            ),
            payload: payload,
          );
        }
        sentAny = true;
      } catch (e) {
        await repo.removeFailedDispatch(dedupKey);
      }
    }

    return sentAny;
  }

  /// توليد معرف رقمي فريد وموثوق لكل إشعار مجدول
  int _generateDocumentNotifId(String documentId, int offsetDays) {
    var hash = 0x811c9dc5;
    for (final unit in documentId.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0x7fffffff;
    }
    return (hash ^ (offsetDays * 1000)) & 0x7fffffff;
  }
}
