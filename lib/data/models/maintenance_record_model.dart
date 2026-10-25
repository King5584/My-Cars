import '../../core/constants/database_constants.dart';

/// نموذج بيانات سجل الصيانة (15.4)
class MaintenanceRecordModel {
  final String id;
  final String vehicleId;
  final String category;
  final String title;
  final String? description;
  final DateTime serviceDate;
  final int odometerKm;
  final int partsCostMinor; // بالهللة/الوحدة الصغرى لتجنب أخطاء الفواصل العشرية
  final int laborCostMinor;
  final int totalCostMinor;
  final String currencyCode;
  final String? workshopName;
  final String? oilType;
  final int? nextOilIntervalKm;
  final String? notes;
  final String? invoiceImagePath;
  final DateTime createdAt;
  final DateTime updatedAt;

  const MaintenanceRecordModel({
    required this.id,
    required this.vehicleId,
    required this.category,
    required this.title,
    this.description,
    required this.serviceDate,
    required this.odometerKm,
    this.partsCostMinor = 0,
    this.laborCostMinor = 0,
    required this.totalCostMinor,
    this.currencyCode = 'SAR',
    this.workshopName,
    this.oilType,
    this.nextOilIntervalKm,
    this.notes,
    this.invoiceImagePath,
    required this.createdAt,
    required this.updatedAt,
  });

  /// الحصول على التكلفة الإجمالية كقيمة عشرية رئيسية (مثل الريال)
  double get totalCost => totalCostMinor / 100.0;
  double get partsCost => partsCostMinor / 100.0;
  double get laborCost => laborCostMinor / 100.0;

  Map<String, dynamic> toMap() {
    return {
      DatabaseConstants.colMaintenanceId: id,
      DatabaseConstants.colMaintenanceVehicleId: vehicleId,
      DatabaseConstants.colMaintenanceCategory: category,
      DatabaseConstants.colMaintenanceTitle: title,
      DatabaseConstants.colMaintenanceDescription: description,
      DatabaseConstants.colMaintenanceServiceDate: serviceDate.toIso8601String().substring(0, 10),
      DatabaseConstants.colMaintenanceOdometerKm: odometerKm,
      DatabaseConstants.colMaintenancePartsCostMinor: partsCostMinor,
      DatabaseConstants.colMaintenanceLaborCostMinor: laborCostMinor,
      DatabaseConstants.colMaintenanceTotalCostMinor: totalCostMinor,
      DatabaseConstants.colMaintenanceCurrencyCode: currencyCode,
      DatabaseConstants.colMaintenanceWorkshopName: workshopName,
      DatabaseConstants.colMaintenanceOilType: oilType,
      DatabaseConstants.colMaintenanceNextOilIntervalKm: nextOilIntervalKm,
      DatabaseConstants.colMaintenanceInvoiceImagePath: invoiceImagePath,
      DatabaseConstants.colMaintenanceNotes: notes,
      DatabaseConstants.colMaintenanceCreatedAt: createdAt.toIso8601String(),
      DatabaseConstants.colMaintenanceUpdatedAt: updatedAt.toIso8601String(),
    };
  }

  factory MaintenanceRecordModel.fromMap(Map<String, dynamic> map) {
    DateTime parseDate(dynamic v) {
      if (v == null) return DateTime.now();
      if (v is DateTime) return v;
      return DateTime.tryParse(v.toString()) ?? DateTime.now();
    }

    int parseInt(dynamic v, {int fallback = 0}) {
      if (v == null) return fallback;
      if (v is int) return v;
      if (v is num) return v.toInt();
      return int.tryParse(v.toString()) ?? fallback;
    }

    return MaintenanceRecordModel(
      id: map[DatabaseConstants.colMaintenanceId]?.toString() ?? '',
      vehicleId: map[DatabaseConstants.colMaintenanceVehicleId]?.toString() ?? '',
      category: map[DatabaseConstants.colMaintenanceCategory]?.toString() ?? 'صيانة دورية',
      title: map[DatabaseConstants.colMaintenanceTitle]?.toString() ?? 'صيانة',
      description: map[DatabaseConstants.colMaintenanceDescription]?.toString(),
      serviceDate: parseDate(map[DatabaseConstants.colMaintenanceServiceDate]),
      odometerKm: parseInt(map[DatabaseConstants.colMaintenanceOdometerKm]),
      partsCostMinor: parseInt(map[DatabaseConstants.colMaintenancePartsCostMinor]),
      laborCostMinor: parseInt(map[DatabaseConstants.colMaintenanceLaborCostMinor]),
      totalCostMinor: parseInt(map[DatabaseConstants.colMaintenanceTotalCostMinor]),
      currencyCode: map[DatabaseConstants.colMaintenanceCurrencyCode]?.toString() ?? 'SAR',
      workshopName: map[DatabaseConstants.colMaintenanceWorkshopName]?.toString(),
      oilType: map[DatabaseConstants.colMaintenanceOilType]?.toString(),
      nextOilIntervalKm: map[DatabaseConstants.colMaintenanceNextOilIntervalKm] != null
          ? parseInt(map[DatabaseConstants.colMaintenanceNextOilIntervalKm])
          : null,
      invoiceImagePath: map[DatabaseConstants.colMaintenanceInvoiceImagePath]?.toString(),
      notes: map[DatabaseConstants.colMaintenanceNotes]?.toString(),
      createdAt: parseDate(map[DatabaseConstants.colMaintenanceCreatedAt]),
      updatedAt: parseDate(map[DatabaseConstants.colMaintenanceUpdatedAt]),
    );
  }

  MaintenanceRecordModel copyWith({
    String? id,
    String? vehicleId,
    String? category,
    String? title,
    String? description,
    DateTime? serviceDate,
    int? odometerKm,
    int? partsCostMinor,
    int? laborCostMinor,
    int? totalCostMinor,
    String? currencyCode,
    String? workshopName,
    String? oilType,
    int? nextOilIntervalKm,
    String? invoiceImagePath,
    bool clearInvoiceImagePath = false,
    String? notes,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return MaintenanceRecordModel(
      id: id ?? this.id,
      vehicleId: vehicleId ?? this.vehicleId,
      category: category ?? this.category,
      title: title ?? this.title,
      description: description ?? this.description,
      serviceDate: serviceDate ?? this.serviceDate,
      odometerKm: odometerKm ?? this.odometerKm,
      partsCostMinor: partsCostMinor ?? this.partsCostMinor,
      laborCostMinor: laborCostMinor ?? this.laborCostMinor,
      totalCostMinor: totalCostMinor ?? this.totalCostMinor,
      currencyCode: currencyCode ?? this.currencyCode,
      workshopName: workshopName ?? this.workshopName,
      oilType: oilType ?? this.oilType,
      nextOilIntervalKm: nextOilIntervalKm ?? this.nextOilIntervalKm,
      invoiceImagePath: clearInvoiceImagePath ? null : (invoiceImagePath ?? this.invoiceImagePath),
      notes: notes ?? this.notes,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
