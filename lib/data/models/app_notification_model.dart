import '../../core/constants/database_constants.dart';

/// أنواع الإشعارات داخل تطبيق My Cars
class AppNotificationType {
  AppNotificationType._();

  static const String oil = 'oil';
  static const String document = 'document';
  static const String maintenance = 'maintenance';
  static const String tip = 'tip';
  static const String general = 'general';
}

/// نموذج بيانات إشعار محفوظ داخل قاعدة البيانات المحلية
class AppNotificationModel {
  final String id;
  final String? dedupKey;
  final String type;
  final String title;
  final String body;
  final String? vehicleId;
  final String? entityId;
  final String? targetRoute;
  final bool isRead;
  final DateTime createdAt;
  final int? alertLevel;
  final String? oilCycleId;
  final int? notificationId;
  final DateTime? scheduledAt;
  final DateTime? sentAt;
  final String status;

  const AppNotificationModel({
    required this.id,
    this.dedupKey,
    required this.type,
    required this.title,
    required this.body,
    this.vehicleId,
    this.entityId,
    this.targetRoute,
    this.isRead = false,
    required this.createdAt,
    this.alertLevel,
    this.oilCycleId,
    this.notificationId,
    this.scheduledAt,
    this.sentAt,
    this.status = 'sent',
  });

  Map<String, dynamic> toMap() {
    return {
      DatabaseConstants.colNotifId: id,
      DatabaseConstants.colNotifDedupKey: dedupKey,
      DatabaseConstants.colNotifType: type,
      DatabaseConstants.colNotifTitle: title,
      DatabaseConstants.colNotifBody: body,
      DatabaseConstants.colNotifVehicleId: vehicleId,
      DatabaseConstants.colNotifEntityId: entityId,
      DatabaseConstants.colNotifRoute: targetRoute,
      DatabaseConstants.colNotifIsRead: isRead ? 1 : 0,
      DatabaseConstants.colNotifCreatedAt: createdAt.toIso8601String(),
      DatabaseConstants.colNotifAlertLevel: alertLevel,
      DatabaseConstants.colNotifOilCycleId: oilCycleId,
      DatabaseConstants.colNotifNotificationId: notificationId,
      DatabaseConstants.colNotifScheduledAt: scheduledAt?.toIso8601String(),
      DatabaseConstants.colNotifSentAt: sentAt?.toIso8601String(),
      DatabaseConstants.colNotifStatus: status,
    };
  }

  factory AppNotificationModel.fromMap(Map<String, dynamic> map) {
    final rawRead = map[DatabaseConstants.colNotifIsRead];
    final bool isRead = rawRead == 1 || rawRead == true || rawRead == '1';
    final rawDate = map[DatabaseConstants.colNotifCreatedAt]?.toString();

    return AppNotificationModel(
      id: map[DatabaseConstants.colNotifId]?.toString() ?? '',
      dedupKey: map[DatabaseConstants.colNotifDedupKey]?.toString(),
      type:
          map[DatabaseConstants.colNotifType]?.toString() ??
          AppNotificationType.general,
      title: map[DatabaseConstants.colNotifTitle]?.toString() ?? '',
      body: map[DatabaseConstants.colNotifBody]?.toString() ?? '',
      vehicleId: map[DatabaseConstants.colNotifVehicleId]?.toString(),
      entityId: map[DatabaseConstants.colNotifEntityId]?.toString(),
      targetRoute: map[DatabaseConstants.colNotifRoute]?.toString(),
      isRead: isRead,
      createdAt: rawDate != null
          ? (DateTime.tryParse(rawDate) ?? DateTime.now())
          : DateTime.now(),
      alertLevel: (map[DatabaseConstants.colNotifAlertLevel] as num?)?.toInt(),
      oilCycleId: map[DatabaseConstants.colNotifOilCycleId]?.toString(),
      notificationId: (map[DatabaseConstants.colNotifNotificationId] as num?)
          ?.toInt(),
      scheduledAt: DateTime.tryParse(
        map[DatabaseConstants.colNotifScheduledAt]?.toString() ?? '',
      ),
      sentAt: DateTime.tryParse(
        map[DatabaseConstants.colNotifSentAt]?.toString() ?? '',
      ),
      status:
          map[DatabaseConstants.colNotifStatus]?.toString() ??
          (map[DatabaseConstants.colNotifScheduledAt] == null
              ? 'sent'
              : 'scheduled'),
    );
  }

  AppNotificationModel copyWith({
    String? id,
    String? dedupKey,
    String? type,
    String? title,
    String? body,
    String? vehicleId,
    String? entityId,
    String? targetRoute,
    bool? isRead,
    DateTime? createdAt,
    int? alertLevel,
    String? oilCycleId,
    int? notificationId,
    DateTime? scheduledAt,
    DateTime? sentAt,
    String? status,
  }) {
    return AppNotificationModel(
      id: id ?? this.id,
      dedupKey: dedupKey ?? this.dedupKey,
      type: type ?? this.type,
      title: title ?? this.title,
      body: body ?? this.body,
      vehicleId: vehicleId ?? this.vehicleId,
      entityId: entityId ?? this.entityId,
      targetRoute: targetRoute ?? this.targetRoute,
      isRead: isRead ?? this.isRead,
      createdAt: createdAt ?? this.createdAt,
      alertLevel: alertLevel ?? this.alertLevel,
      oilCycleId: oilCycleId ?? this.oilCycleId,
      notificationId: notificationId ?? this.notificationId,
      scheduledAt: scheduledAt ?? this.scheduledAt,
      sentAt: sentAt ?? this.sentAt,
      status: status ?? this.status,
    );
  }
}
