import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/database_constants.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../data/models/app_notification_model.dart';
import '../../../../data/repositories/documents_repository.dart';
import '../../../../data/repositories/maintenance_repository.dart';
import '../../../../data/repositories/notifications_repository.dart';
import '../../../../data/repositories/odometer_repository.dart';
import '../../../../data/repositories/periodic_maintenance_repository.dart';
import '../../../../data/repositories/settings_repository.dart';
import '../../../../data/repositories/vehicle_repository.dart';
import '../../../../domain/services/periodic_maintenance_service.dart';

/// قائمة جميع الإشعارات داخل التطبيق (مرتبة من الأحدث للأقدم)
final appNotificationsProvider = FutureProvider<List<AppNotificationModel>>((
  ref,
) async {
  await _reconcileAllNotifications(ref);
  final repo = ref.watch(notificationsRepositoryProvider);
  return repo.getAllNotifications();
});

/// عدد الإشعارات غير المقروءة (مرتبط مباشرة بنقطة الجرس الحمراء)
final unreadNotificationsCountProvider = FutureProvider<int>((ref) async {
  await ref.watch(appNotificationsProvider.future);
  final repo = ref.watch(notificationsRepositoryProvider);
  return repo.getUnreadCount();
});

Future<void> _reconcileAllNotifications(Ref ref) async {
  try {
    final service = ref.read(notificationServiceProvider);
    final vehicleRepo = ref.read(vehicleRepositoryProvider);
    final odometerRepo = ref.read(odometerRepositoryProvider);
    final docsRepo = ref.read(documentsRepositoryProvider);
    final maintRepo = ref.read(maintenanceRepositoryProvider);
    final periodicRepo = ref.read(periodicMaintenanceRepositoryProvider);

    final vehicles = await vehicleRepo.getAllVehicles();
    final vehicleNamesById = {for (final v in vehicles) v.id: v.nickname};

    // 1. إعادة تقييم تذكيرات الزيت (الشهرية حتى 24 شهراً + مراحل الممشى) لكل سيارة
    for (final vehicle in vehicles) {
      final cycle = await odometerRepo.getLastOilChangeInfo(vehicle.id);
      if (cycle == null) continue;
      final latest = await odometerRepo.getLatestReading(vehicle.id);
      final currentKm = latest?.readingKm ?? cycle.odometerKm;
      if (currentKm < cycle.odometerKm) continue;
      await service.scheduleOilTimeReminders(
        vehicleId: vehicle.id,
        vehicleName: vehicle.nickname,
        cycleId: cycle.cycleId,
        changedAt: cycle.date,
        changedAtKm: cycle.odometerKm,
        currentKm: currentKm,
        intervalKm: vehicle.oilIntervalKm,
      );
      await service.evaluateOilTimeLimit(
        vehicleId: vehicle.id,
        vehicleName: vehicle.nickname,
        cycleId: cycle.cycleId,
        changedAt: cycle.date,
        currentKm: currentKm,
        changedAtKm: cycle.odometerKm,
        intervalKm: vehicle.oilIntervalKm,
      );
      await service.evaluateOilMileageMilestones(
        vehicleId: vehicle.id,
        vehicleName: vehicle.nickname,
        cycleId: cycle.cycleId,
        currentKm: currentKm,
        changedAtKm: cycle.odometerKm,
        intervalKm: vehicle.oilIntervalKm,
      );
    }

    // 2. إعادة تقييم تنبيهات انتهاء الوثائق (90، 60، 30، 10 أيام)
    final documents = await docsRepo.getAllDocuments();
    for (final doc in documents) {
      final vName =
          doc.vehicleId != null ? vehicleNamesById[doc.vehicleId] : null;
      await service.scheduleDocumentExpiryNotifications(
        document: doc,
        vehicleName: vName,
      );
    }

    // 3. جدولة النصائح الأسبوعية للعناية بالسيارة (نصيحة واحدة أسبوعياً على مستوى التطبيق)
    await service.scheduleWeeklyCarCareTips();

    // 4. تقييم تنبيهات الصيانات الدورية لكل سيارة (مع احترام منع التكرار وTombstones)
    for (final vehicle in vehicles) {
      final configs = await periodicRepo.getConfigsForVehicle(vehicle.id);
      final enabledConfigs = configs.where((c) => c.isEnabled).toList();
      if (enabledConfigs.isEmpty) continue;
      final records = await maintRepo.getMaintenanceRecords(vehicle.id);
      final latestOdo = await odometerRepo.getLatestReading(vehicle.id);
      final evaluations = enabledConfigs
          .map(
            (cfg) => PeriodicMaintenanceService.evaluate(
              config: cfg,
              currentOdometerKm: latestOdo?.readingKm,
              lastExecution: PeriodicMaintenanceService.findLatestExecution(
                typeCode: cfg.typeCode,
                records: records,
              ),
            ),
          )
          .toList();
      await service.evaluatePeriodicMaintenanceNotifications(
        vehicleId: vehicle.id,
        vehicleName: vehicle.nickname,
        evaluations: evaluations,
      );
    }
  } catch (error, stackTrace) {
    developer.log(
      'Could not reconcile notifications',
      name: 'MyCars.notifications',
      error: error,
      stackTrace: stackTrace,
    );
  }
}

/// إجراءات مركز الإشعارات
final notificationsActionsProvider = Provider<NotificationsActions>(
  (ref) => NotificationsActions(ref),
);

class NotificationsActions {
  final Ref _ref;

  NotificationsActions(this._ref);

  Future<void> markAsRead(String id) async {
    await _ref.read(notificationsRepositoryProvider).markAsRead(id);
    _invalidate();
  }

  Future<void> markAllAsRead() async {
    await _ref.read(notificationsRepositoryProvider).markAllAsRead();
    _invalidate();
  }

  /// حذف إشعار واحد نهائياً من العرض مع إلغاء إشعار Android وحفظ Tombstone لمنع عودته
  Future<void> delete(String id) async {
    final repository = _ref.read(notificationsRepositoryProvider);
    final notification = await repository.getById(id);
    if (notification?.notificationId != null) {
      await _ref
          .read(notificationServiceProvider)
          .cancelNotification(notification!.notificationId!);
    }
    await repository.deleteNotification(id);
    _invalidate();
  }

  /// حذف جميع الإشعارات مع إلغاء إشعارات Android وحفظ Tombstones لمنع عودتها
  Future<void> clearAll() async {
    final ids = await _ref
        .read(notificationsRepositoryProvider)
        .allNotificationIds();
    final service = _ref.read(notificationServiceProvider);
    for (final id in ids) {
      await service.cancelNotification(id);
    }
    await _ref.read(notificationsRepositoryProvider).clearAll();
    _invalidate();
  }

  void _invalidate() {
    _ref.invalidate(appNotificationsProvider);
    _ref.invalidate(unreadNotificationsCountProvider);
  }
}

/// إعدادات التنبيهات والإشعارات المفصلة
class NotificationPreferences {
  final bool masterEnabled;
  final bool oilEnabled;
  final bool documentEnabled;
  final bool maintenanceEnabled;
  final int documentReminderDays;

  const NotificationPreferences({
    this.masterEnabled = true,
    this.oilEnabled = true,
    this.documentEnabled = true,
    this.maintenanceEnabled = true,
    this.documentReminderDays = 30,
  });

  NotificationPreferences copyWith({
    bool? masterEnabled,
    bool? oilEnabled,
    bool? documentEnabled,
    bool? maintenanceEnabled,
    int? documentReminderDays,
  }) {
    return NotificationPreferences(
      masterEnabled: masterEnabled ?? this.masterEnabled,
      oilEnabled: oilEnabled ?? this.oilEnabled,
      documentEnabled: documentEnabled ?? this.documentEnabled,
      maintenanceEnabled: maintenanceEnabled ?? this.maintenanceEnabled,
      documentReminderDays: documentReminderDays ?? this.documentReminderDays,
    );
  }
}

class NotificationPreferencesNotifier
    extends AsyncNotifier<NotificationPreferences> {
  bool _parseBool(String? v, {bool fallback = true}) {
    if (v == null || v.isEmpty) return fallback;
    return v.toLowerCase() == 'true' || v == '1';
  }

  @override
  Future<NotificationPreferences> build() async {
    try {
      final repo = ref.watch(settingsRepositoryProvider);
      final master = await repo.getSetting(
        DatabaseConstants.settingNotificationsEnabled,
      );
      final oil = await repo.getSetting(
        DatabaseConstants.settingOilNotificationsEnabled,
      );
      final doc = await repo.getSetting(
        DatabaseConstants.settingDocumentNotificationsEnabled,
      );
      final maint = await repo.getSetting(
        DatabaseConstants.settingMaintenanceNotificationsEnabled,
      );
      final daysStr = await repo.getSetting(
        DatabaseConstants.settingDocumentReminderDays,
      );

      return NotificationPreferences(
        masterEnabled: _parseBool(master),
        oilEnabled: _parseBool(oil),
        documentEnabled: _parseBool(doc),
        maintenanceEnabled: _parseBool(maint),
        documentReminderDays: int.tryParse(daysStr ?? '') ?? 30,
      );
    } catch (_) {
      return const NotificationPreferences();
    }
  }

  Future<void> setOilEnabled(bool value) async {
    final current = state.value ?? const NotificationPreferences();
    state = AsyncValue.data(current.copyWith(oilEnabled: value));
    await ref
        .read(settingsRepositoryProvider)
        .setSetting(
          DatabaseConstants.settingOilNotificationsEnabled,
          value.toString(),
        );
    if (value) {
      await _refreshAllReminders();
    } else {
      final service = ref.read(notificationServiceProvider);
      for (final vehicle in await ref
          .read(vehicleRepositoryProvider)
          .getAllVehicles()) {
        await service.cancelOilNotificationsForVehicle(vehicle.id);
      }
    }
  }

  Future<void> setDocumentEnabled(bool value) async {
    final current = state.value ?? const NotificationPreferences();
    state = AsyncValue.data(current.copyWith(documentEnabled: value));
    await ref
        .read(settingsRepositoryProvider)
        .setSetting(
          DatabaseConstants.settingDocumentNotificationsEnabled,
          value.toString(),
        );
  }

  Future<void> setMaintenanceEnabled(bool value) async {
    final current = state.value ?? const NotificationPreferences();
    state = AsyncValue.data(current.copyWith(maintenanceEnabled: value));
    await ref
        .read(settingsRepositoryProvider)
        .setSetting(
          DatabaseConstants.settingMaintenanceNotificationsEnabled,
          value.toString(),
        );
  }

  Future<void> setDocumentReminderDays(int days) async {
    final current = state.value ?? const NotificationPreferences();
    state = AsyncValue.data(current.copyWith(documentReminderDays: days));
    await ref
        .read(settingsRepositoryProvider)
        .setSetting(
          DatabaseConstants.settingDocumentReminderDays,
          days.toString(),
        );
  }

  Future<void> _refreshAllReminders() async {
    ref.invalidate(appNotificationsProvider);
    await ref.read(appNotificationsProvider.future);
    ref.invalidate(unreadNotificationsCountProvider);
  }

  Future<bool> setMasterEnabled(bool enabled) async {
    final result = await ref
        .read(notificationsEnabledProvider.notifier)
        .toggle(enabled);
    if (enabled && result) {
      await _refreshAllReminders();
    }
    return result;
  }

  Future<void> refreshEnabledOilReminders() => _refreshAllReminders();
}

final notificationPreferencesProvider =
    AsyncNotifierProvider<
      NotificationPreferencesNotifier,
      NotificationPreferences
    >(NotificationPreferencesNotifier.new);
