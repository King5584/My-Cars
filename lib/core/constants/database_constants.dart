/// ثوابت قاعدة بيانات My Cars (أسماء الجداول والأعمدة والملف)
/// متطابقة بدقة مع القسم 15 من الوثيقة الهندسية ENG-CAR-001
class DatabaseConstants {
  DatabaseConstants._();

  static const String databaseName = 'my_cars.db';
  static const String legacyDatabaseName = 'car_care.db';
  static const int databaseVersion = 5;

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
  static const String colMaintenanceNextOilIntervalKm = 'next_oil_interval_km';
  static const String colMaintenanceInvoiceImagePath = 'invoice_image_path';
  static const String colMaintenanceNotes = 'notes';
  static const String colMaintenanceCreatedAt = 'created_at';
  static const String colMaintenanceUpdatedAt = 'updated_at';

  // 15.5 جدول الإعدادات
  static const String tableAppSettings = 'app_settings';
  static const String colSettingKey = 'key';
  static const String colSettingValue = 'value';
  static const String colSettingUpdatedAt = 'updated_at';

  // مفاتيح الإعدادات (Keys)
  static const String settingActiveVehicleId = 'active_vehicle_id';
  static const String settingAppCurrency = 'default_currency';
  static const String settingNotificationsEnabled = 'notifications_enabled';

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
}
