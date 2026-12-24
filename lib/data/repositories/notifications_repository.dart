import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/constants/database_constants.dart';
import '../database/app_database.dart';
import '../database/database_provider.dart';
import '../models/app_notification_model.dart';

final notificationsRepositoryProvider = Provider<NotificationsRepository>((
  ref,
) {
  return NotificationsRepository(ref.watch(appDatabaseProvider));
});

/// مستودع إدارة سجل الإشعارات المحلية داخل التطبيق
class NotificationsRepository {
  final AppDatabase _appDatabase;

  NotificationsRepository(this._appDatabase);

  /// جلب جميع الإشعارات مرتبة من الأحدث إلى الأقدم
  Future<List<AppNotificationModel>> getAllNotifications() async {
    final db = await _appDatabase.database;
    final rows = await db.query(
      DatabaseConstants.tableAppNotifications,
      where:
          '(${DatabaseConstants.colNotifStatus} = ? OR '
          '(${DatabaseConstants.colNotifStatus} = ? AND '
          '${DatabaseConstants.colNotifScheduledAt} <= ?))',
      whereArgs: ['sent', 'scheduled', DateTime.now().toIso8601String()],
      orderBy:
          'COALESCE(${DatabaseConstants.colNotifScheduledAt}, ${DatabaseConstants.colNotifCreatedAt}) DESC',
    );
    return rows.map(AppNotificationModel.fromMap).toList();
  }

  /// عدد الإشعارات غير المقروءة
  Future<int> getUnreadCount() async {
    final db = await _appDatabase.database;
    final result = await db.rawQuery(
      'SELECT COUNT(*) as cnt FROM ${DatabaseConstants.tableAppNotifications} '
      'WHERE ${DatabaseConstants.colNotifIsRead} = 0 AND '
      '(${DatabaseConstants.colNotifStatus} = ? OR '
      '(${DatabaseConstants.colNotifStatus} = ? AND '
      '${DatabaseConstants.colNotifScheduledAt} <= ?))',
      ['sent', 'scheduled', DateTime.now().toIso8601String()],
    );
    if (result.isNotEmpty && result.first['cnt'] != null) {
      return (result.first['cnt'] as num).toInt();
    }
    return 0;
  }

  /// إدراج إشعار جديد مع منع التكرار عبر dedup_key
  /// يُرجع true إذا تم الإدراج فعلياً، و false إذا كان موجوداً مسبقاً
  Future<bool> insertNotification(AppNotificationModel notification) async {
    final db = await _appDatabase.database;
    final insertedId = await db.insert(
      DatabaseConstants.tableAppNotifications,
      notification.toMap(),
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    return insertedId != 0;
  }

  Future<AppNotificationModel?> getByDedupKey(String key) async {
    final db = await _appDatabase.database;
    final rows = await db.query(
      DatabaseConstants.tableAppNotifications,
      where: '${DatabaseConstants.colNotifDedupKey} = ?',
      whereArgs: [key],
      limit: 1,
    );
    return rows.isEmpty ? null : AppNotificationModel.fromMap(rows.first);
  }

  Future<AppNotificationModel?> getById(String id) async {
    final db = await _appDatabase.database;
    final rows = await db.query(
      DatabaseConstants.tableAppNotifications,
      where: '${DatabaseConstants.colNotifId} = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : AppNotificationModel.fromMap(rows.first);
  }

  Future<List<int>> allNotificationIds() async {
    final db = await _appDatabase.database;
    final rows = await db.query(
      DatabaseConstants.tableAppNotifications,
      columns: [DatabaseConstants.colNotifNotificationId],
    );
    return rows
        .map((row) => row[DatabaseConstants.colNotifNotificationId])
        .whereType<num>()
        .map((value) => value.toInt())
        .toList();
  }

  Future<void> replaceScheduledNotification(
    AppNotificationModel notification,
  ) async {
    final db = await _appDatabase.database;
    final key = notification.dedupKey;
    if (key != null && key.isNotEmpty) {
      final existing = await getByDedupKey(key);
      // لا نعيد إنشاء أو استبدال إشعار سبق حذفه أو إرساله أو كتمه
      if (existing != null &&
          (existing.status == 'deleted' ||
              existing.status == 'sent' ||
              existing.status == 'suppressed')) {
        return;
      }
    }
    await db.insert(
      DatabaseConstants.tableAppNotifications,
      notification.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<int>> scheduledOilNotificationIds(String vehicleId) async {
    final db = await _appDatabase.database;
    final rows = await db.query(
      DatabaseConstants.tableAppNotifications,
      columns: [DatabaseConstants.colNotifNotificationId],
      where:
          '${DatabaseConstants.colNotifVehicleId} = ? AND '
          '${DatabaseConstants.colNotifType} = ? AND '
          '${DatabaseConstants.colNotifStatus} = ? AND '
          '${DatabaseConstants.colNotifScheduledAt} > ?',
      whereArgs: [
        vehicleId,
        AppNotificationType.oil,
        'scheduled',
        DateTime.now().toIso8601String(),
      ],
    );
    return rows
        .map((row) => row[DatabaseConstants.colNotifNotificationId])
        .whereType<num>()
        .map((value) => value.toInt())
        .toList();
  }

  Future<List<int>> allOilNotificationIds(String vehicleId) async {
    final db = await _appDatabase.database;
    final rows = await db.query(
      DatabaseConstants.tableAppNotifications,
      columns: [DatabaseConstants.colNotifNotificationId],
      where:
          '${DatabaseConstants.colNotifVehicleId} = ? AND '
          '${DatabaseConstants.colNotifType} = ?',
      whereArgs: [vehicleId, AppNotificationType.oil],
    );
    return rows
        .map((row) => row[DatabaseConstants.colNotifNotificationId])
        .whereType<num>()
        .map((value) => value.toInt())
        .toList();
  }

  Future<List<int>> oilNotificationIdsForOtherCycles(
    String vehicleId,
    String cycleId,
  ) async {
    final db = await _appDatabase.database;
    final rows = await db.query(
      DatabaseConstants.tableAppNotifications,
      columns: [DatabaseConstants.colNotifNotificationId],
      where:
          '${DatabaseConstants.colNotifVehicleId} = ? AND '
          '${DatabaseConstants.colNotifType} = ? AND '
          'COALESCE(${DatabaseConstants.colNotifOilCycleId}, ?) != ?',
      whereArgs: [vehicleId, AppNotificationType.oil, '', cycleId],
    );
    return rows
        .map((row) => row[DatabaseConstants.colNotifNotificationId])
        .whereType<num>()
        .map((value) => value.toInt())
        .toList();
  }

  Future<void> deleteScheduledOilNotifications(String vehicleId) async {
    final db = await _appDatabase.database;
    await db.update(
      DatabaseConstants.tableAppNotifications,
      {
        DatabaseConstants.colNotifStatus: 'cancelled',
        DatabaseConstants.colNotifIsRead: 1,
      },
      where:
          '${DatabaseConstants.colNotifVehicleId} = ? AND '
          '${DatabaseConstants.colNotifType} = ? AND '
          '${DatabaseConstants.colNotifStatus} = ?',
      whereArgs: [vehicleId, AppNotificationType.oil, 'scheduled'],
    );
  }

  Future<void> cancelScheduledOilNotificationsExceptCycle(
    String vehicleId,
    String cycleId,
  ) async {
    final db = await _appDatabase.database;
    await db.update(
      DatabaseConstants.tableAppNotifications,
      {
        DatabaseConstants.colNotifStatus: 'cancelled',
        DatabaseConstants.colNotifIsRead: 1,
      },
      where:
          '${DatabaseConstants.colNotifVehicleId} = ? AND '
          '${DatabaseConstants.colNotifType} = ? AND '
          '${DatabaseConstants.colNotifStatus} = ? AND '
          'COALESCE(${DatabaseConstants.colNotifOilCycleId}, ?) != ?',
      whereArgs: [vehicleId, AppNotificationType.oil, 'scheduled', '', cycleId],
    );
  }

  Future<void> cancelScheduledOilNotificationIds(List<int> ids) async {
    if (ids.isEmpty) return;
    final db = await _appDatabase.database;
    final placeholders = List.filled(ids.length, '?').join(', ');
    await db.update(
      DatabaseConstants.tableAppNotifications,
      {
        DatabaseConstants.colNotifStatus: 'cancelled',
        DatabaseConstants.colNotifIsRead: 1,
      },
      where:
          '${DatabaseConstants.colNotifStatus} = ? AND '
          '${DatabaseConstants.colNotifNotificationId} IN ($placeholders)',
      whereArgs: ['scheduled', ...ids],
    );
  }

  Future<List<AppNotificationModel>> dueUnsentOilReminders(
    String vehicleId,
    DateTime now,
  ) async {
    final db = await _appDatabase.database;
    final rows = await db.query(
      DatabaseConstants.tableAppNotifications,
      where:
          '${DatabaseConstants.colNotifVehicleId} = ? AND '
          '${DatabaseConstants.colNotifType} = ? AND '
          '${DatabaseConstants.colNotifStatus} = ? AND '
          '${DatabaseConstants.colNotifScheduledAt} <= ? AND '
          '${DatabaseConstants.colNotifSentAt} IS NULL',
      whereArgs: [
        vehicleId,
        AppNotificationType.oil,
        'scheduled',
        now.toIso8601String(),
      ],
    );
    return rows.map(AppNotificationModel.fromMap).toList();
  }

  Future<void> markSent(
    String id,
    DateTime sentAt, {
    bool isRead = false,
  }) async {
    final db = await _appDatabase.database;
    await db.update(
      DatabaseConstants.tableAppNotifications,
      {
        DatabaseConstants.colNotifSentAt: sentAt.toIso8601String(),
        DatabaseConstants.colNotifStatus: 'sent',
        if (isRead) DatabaseConstants.colNotifIsRead: 1,
      },
      where: '${DatabaseConstants.colNotifId} = ?',
      whereArgs: [id],
    );
  }

  Future<void> markSuppressed(String id, DateTime handledAt) async {
    final db = await _appDatabase.database;
    await db.update(
      DatabaseConstants.tableAppNotifications,
      {
        DatabaseConstants.colNotifStatus: 'suppressed',
        DatabaseConstants.colNotifSentAt: handledAt.toIso8601String(),
        DatabaseConstants.colNotifIsRead: 1,
      },
      where: '${DatabaseConstants.colNotifId} = ?',
      whereArgs: [id],
    );
  }

  Future<void> markDispatching(String id) async {
    final db = await _appDatabase.database;
    await db.update(
      DatabaseConstants.tableAppNotifications,
      {DatabaseConstants.colNotifStatus: 'dispatching'},
      where: '${DatabaseConstants.colNotifId} = ?',
      whereArgs: [id],
    );
  }

  /// تحديد إشعار واحد كمقروء
  Future<void> markAsRead(String id) async {
    final db = await _appDatabase.database;
    await db.update(
      DatabaseConstants.tableAppNotifications,
      {DatabaseConstants.colNotifIsRead: 1},
      where: '${DatabaseConstants.colNotifId} = ?',
      whereArgs: [id],
    );
  }

  Future<void> markDeliveredAndRead(String id) async {
    final db = await _appDatabase.database;
    await db.update(
      DatabaseConstants.tableAppNotifications,
      {
        DatabaseConstants.colNotifIsRead: 1,
        DatabaseConstants.colNotifSentAt: DateTime.now().toIso8601String(),
        DatabaseConstants.colNotifStatus: 'sent',
      },
      where: '${DatabaseConstants.colNotifId} = ?',
      whereArgs: [id],
    );
  }

  /// تحديد جميع الإشعارات كمقروءة
  Future<void> markAllAsRead() async {
    final db = await _appDatabase.database;
    await db.update(
      DatabaseConstants.tableAppNotifications,
      {DatabaseConstants.colNotifIsRead: 1},
      where:
          '${DatabaseConstants.colNotifIsRead} = 0 AND '
          '(${DatabaseConstants.colNotifStatus} = ? OR '
          '(${DatabaseConstants.colNotifStatus} = ? AND '
          '${DatabaseConstants.colNotifScheduledAt} <= ?))',
      whereArgs: ['sent', 'scheduled', DateTime.now().toIso8601String()],
    );
  }

  /// حذف إشعار واحد بشكل دائم من واجهة المستخدم مع إبقاء سجل Tombstone لمنع عودته
  Future<void> deleteNotification(String id) async {
    final db = await _appDatabase.database;
    await db.update(
      DatabaseConstants.tableAppNotifications,
      {
        DatabaseConstants.colNotifStatus: 'deleted',
        DatabaseConstants.colNotifIsRead: 1,
      },
      where: '${DatabaseConstants.colNotifId} = ?',
      whereArgs: [id],
    );
  }

  /// حذف سجل فشل إرساله فقط (عند فشل الإرسال قبل التسليم)
  Future<void> removeFailedDispatch(String id) async {
    final db = await _appDatabase.database;
    await db.delete(
      DatabaseConstants.tableAppNotifications,
      where:
          '${DatabaseConstants.colNotifId} = ? AND ${DatabaseConstants.colNotifStatus} = ?',
      whereArgs: [id, 'dispatching'],
    );
  }

  /// حذف جميع الإشعارات المرتبطة بكيان معين (مثل وثيقة تم حذفها أو تمديدها)
  Future<void> deleteByEntityId(String entityId) async {
    final db = await _appDatabase.database;
    await db.delete(
      DatabaseConstants.tableAppNotifications,
      where: '${DatabaseConstants.colNotifEntityId} = ?',
      whereArgs: [entityId],
    );
  }

  Future<void> deleteByDedupKey(String key) async {
    final db = await _appDatabase.database;
    await db.delete(
      DatabaseConstants.tableAppNotifications,
      where: '${DatabaseConstants.colNotifDedupKey} = ?',
      whereArgs: [key],
    );
  }

  /// حذف إشعارات الزيت المرتبطة بسيارة معينة عند تغيير الزيت أو إعادة الجدولة
  Future<void> deleteOilNotificationsForVehicle(String vehicleId) async {
    final db = await _appDatabase.database;
    await db.delete(
      DatabaseConstants.tableAppNotifications,
      where:
          '${DatabaseConstants.colNotifVehicleId} = ? AND ${DatabaseConstants.colNotifType} = ?',
      whereArgs: [vehicleId, AppNotificationType.oil],
    );
  }

  /// حذف جميع الإشعارات الظاهرة من واجهة المستخدم مع إبقاء سجلات Tombstone لمنع عودتها
  Future<void> clearAll() async {
    final db = await _appDatabase.database;
    await db.update(
      DatabaseConstants.tableAppNotifications,
      {
        DatabaseConstants.colNotifStatus: 'deleted',
        DatabaseConstants.colNotifIsRead: 1,
      },
      where: "${DatabaseConstants.colNotifStatus} IN ('sent', 'scheduled', 'dispatching')",
    );
  }
}
