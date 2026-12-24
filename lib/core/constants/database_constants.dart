/// ثوابت قاعدة بيانات My Cars (أسماء الجداول والأعمدة والملف)
/// متطابقة بدقة مع القسم 15 من الوثيقة الهندسية ENG-CAR-001
class DatabaseConstants {
  DatabaseConstants._();

  static const String databaseName = 'my_cars.db';
  static const String legacyDatabaseName = 'car_care.db';
  static const int databaseVersion = 11;

  // 15.1 جدول الملف التعريفي المحلي للمستخدم
  static const String tableUserProfile = 'user_profile';
  static const String colUserId = 'id';
  static const String colUserDisplayName = 'display_name';
  static const String colUserProfileImagePath = 'profile_image_path';
  static const String colUserCreatedAt = 'created_at';
  static const String colUserUpdatedAt = 'updated_at';

  // 15.2 جدول السيارات
  static const String tableVehicles = 'vehicles';
  static const String colVehicleId = 'id';
  static const String colVehicleNickname = 'nickname';
  static const String colVehicleManufacturer = 'manufacturer';
  static const String colVehicleModel = 'model';
  static const String colVehicleYear = 'year';
  static const String colVehiclePlateNumber = 'plate_number';
  static const String colVehicleOilIntervalKm = 'oil_interval_km';
  static const String colVehicleOilType = 'oil_type';
  static const String colVehicleImagePath = 'image_path';
  static const String colVehicleNotes = 'notes';
  static const String colVehicleCreatedAt = 'created_at';
  static const String colVehicleUpdatedAt = 'updated_at';

  // 15.3 جدول قراءات العداد
  static const String tableOdometerReadings = 'odometer_readings';
  static const String colOdometerId = 'id';
  static const String colOdometerVehicleId = 'vehicle_id';
  static const String colOdometerReadingKm = 'reading_km';
  static const String colOdometerReadingDate = 'reading_date';
  static const String colOdometerRecordedAt = 'recorded_at';
  static const String colOdometerNotes = 'notes';
  static const String colOdometerCorrectionOfId = 'correction_of_id';

  // 15.4 جدول سجلات الصيانة
  static const String tableMaintenanceRecords = 'maintenance_records';
  static const String colMaintenanceId = 'id';
  static const String colMaintenanceVehicleId = 'vehicle_id';
  static const String colMaintenanceCategory = 'category';
  static const String colMaintenanceTitle = 'title';
  static const String colMaintenanceDescription = 'description';
  static const String colMaintenanceServiceDate = 'service_date';
  static const String colMaintenanceOdometerKm = 'odometer_km';
  static const String colMaintenancePartsCostMinor = 'parts_cost_minor';
  static const String colMaintenanceLaborCostMinor = 'labor_cost_minor';
  static const String colMaintenanceTotalCostMinor = 'total_cost_minor';
  static const String colMaintenanceCurrencyCode = 'currency_code';
  static const String colMaintenanceWorkshopName = 'workshop_name';
  static const String colMaintenanceOilType = 'oil_type';
  static const String colMaintenanceOilBrand = 'oil_brand';
  static const String colMaintenanceNextOilIntervalKm = 'next_oil_interval_km';
  static const String colMaintenanceInvoiceImagePath = 'invoice_image_path';
  static const String colMaintenancePeriodicTypeCode = 'periodic_type_code';
  static const String colMaintenanceNotes = 'notes';
  static const String colMaintenanceCreatedAt = 'created_at';
  static const String colMaintenanceUpdatedAt = 'updated_at';

  // 15.4.1 جدول أعمال الصيانة الفرعية التابعة للزيارة (One-to-Many)
  static const String tableMaintenanceItems = 'maintenance_items';
  static const String colMaintItemId = 'id';
  static const String colMaintItemRecordId = 'maintenance_record_id';
  static const String colMaintItemCategory = 'category';
  static const String colMaintItemTitle = 'title';
  static const String colMaintItemDescription = 'description';
  static const String colMaintItemPartsCostMinor = 'parts_cost_minor';
  static const String colMaintItemLaborCostMinor = 'labor_cost_minor';
  static const String colMaintItemTotalCostMinor = 'total_cost_minor';
  static const String colMaintItemExtraData = 'extra_data';
  static const String colMaintItemSortOrder = 'sort_order';
  static const String colMaintItemCreatedAt = 'created_at';
  static const String colMaintItemUpdatedAt = 'updated_at';

  // 15.4.2 جدول صور الفواتير المرفقة بزيارة الصيانة (One-to-Many)
  static const String tableMaintenanceImages = 'maintenance_images';
  static const String colMaintImageId = 'id';
  static const String colMaintImageRecordId = 'maintenance_record_id';
  static const String colMaintImagePath = 'image_path';
  static const String colMaintImageSortOrder = 'sort_order';
  static const String colMaintImageCreatedAt = 'created_at';

  // 15.5 جدول الإعدادات
  static const String tableAppSettings = 'app_settings';
  static const String colSettingKey = 'key';
  static const String colSettingValue = 'value';
  static const String colSettingUpdatedAt = 'updated_at';

  // مفاتيح الإعدادات (Keys)
  static const String settingActiveVehicleId = 'active_vehicle_id';
  static const String settingAppCurrency = 'default_currency';
  static const String settingNotificationsEnabled = 'notifications_enabled';
  static const String settingNotificationsPermissionPrompted =
      'notifications_permission_prompted';
  static const String settingOilNotificationsEnabled =
      'oil_notifications_enabled';
  static const String settingDocumentNotificationsEnabled =
      'document_notifications_enabled';
  static const String settingMaintenanceNotificationsEnabled =
      'maintenance_notifications_enabled';
  static const String settingDocumentReminderDays = 'document_reminder_days';
  static const String settingOilTimeLimitMonths = 'oil_time_limit_months';

  // 15.7 جدول سجل الإشعارات داخل التطبيق (App Notifications Center)
  static const String tableAppNotifications = 'app_notifications';
  static const String colNotifId = 'id';
  static const String colNotifDedupKey = 'dedup_key';
  static const String colNotifType = 'type';
  static const String colNotifTitle = 'title';
  static const String colNotifBody = 'body';
  static const String colNotifVehicleId = 'vehicle_id';
  static const String colNotifEntityId = 'entity_id';
  static const String colNotifRoute = 'target_route';
  static const String colNotifIsRead = 'is_read';
  static const String colNotifCreatedAt = 'created_at';
  static const String colNotifAlertLevel = 'alert_level';
  static const String colNotifOilCycleId = 'oil_cycle_id';
  static const String colNotifNotificationId = 'notification_id';
  static const String colNotifScheduledAt = 'scheduled_at';
  static const String colNotifSentAt = 'sent_at';
  static const String colNotifStatus = 'status';

  // 15.6 جدول الوثائق (Documents)
  static const String tableDocuments = 'documents';
  static const String colDocumentId = 'id';
  static const String colDocumentVehicleId = 'vehicle_id';
  static const String colDocumentType = 'document_type';
  static const String colDocumentCustomTitle = 'custom_title';
  static const String colDocumentDriverName = 'driver_name';
  static const String colDocumentIssueDate = 'issue_date';
  static const String colDocumentExpiryDate = 'expiry_date';
  static const String colDocumentImagePath = 'image_path';
  static const String colDocumentIssuer = 'issuer';
  static const String colDocumentMetadata = 'metadata';
  static const String colDocumentCreatedAt = 'created_at';
  static const String colDocumentUpdatedAt = 'updated_at';

  // 15.8 جدول إعدادات الصيانة الدورية المستقلة لكل سيارة (v11)
  static const String tableVehicleMaintenanceConfigs =
      'vehicle_maintenance_configs';
  static const String colVmcId = 'id';
  static const String colVmcVehicleId = 'vehicle_id';
  static const String colVmcTypeCode = 'type_code';
  static const String colVmcNameAr = 'name_ar';
  static const String colVmcDescriptionAr = 'description_ar';
  static const String colVmcIconKey = 'icon_key';
  static const String colVmcDueType = 'due_type';
  static const String colVmcIntervalKm = 'interval_km';
  static const String colVmcIntervalMonths = 'interval_months';
  static const String colVmcIntervalDays = 'interval_days';
  static const String colVmcIsEnabled = 'is_enabled';
  static const String colVmcIsCustom = 'is_custom';
  static const String colVmcLinkedCategory = 'linked_category';
  static const String colVmcUpdatedAt = 'updated_at';
}
