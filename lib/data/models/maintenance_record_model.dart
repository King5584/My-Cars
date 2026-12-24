import '../../core/constants/database_constants.dart';
import 'maintenance_image_model.dart';
import 'maintenance_item_model.dart';

/// نموذج بيانات سجل الصيانة (15.4) — يمثل زيارة الصيانة الواحدة مع أعمالها الفرعية
class MaintenanceRecordModel {
  final String id;
  final String vehicleId;
  final String category;
  final String title;
  final String? description;
  final DateTime serviceDate;
  final int odometerKm;
  final int partsCostMinor; // تكلفة قطع الغيار للعملية الرئيسية / الفاتورة بالوحدة الصغرى
  final int laborCostMinor; // أجرة الفني للعملية الرئيسية / الفاتورة بالوحدة الصغرى
  final int totalCostMinor; // إجمالي الفاتورة (العملية الرئيسية فقط دون تكرار الأعمال الإضافية)
  final String currencyCode;
  final String? workshopName;
  final String? oilType;
  final String? oilBrand;
  final int? nextOilIntervalKm;
  final String? notes;
  final String? invoiceImagePath; // أول صورة فاتورة للتوافق العكسي مع الإصدارات السابقة
  final String? periodicTypeCode; // معرف نوع الصيانة الدورية المستقر (v11)
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<MaintenanceItemModel> items;
  final List<MaintenanceImageModel> images;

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
    this.oilBrand,
    this.nextOilIntervalKm,
    this.notes,
    this.invoiceImagePath,
    this.periodicTypeCode,
    required this.createdAt,
    required this.updatedAt,
    this.items = const [],
    this.images = const [],
  });

  /// الحصول على التكلفة الإجمالية كقيمة عشرية رئيسية (مثل الريال)
  double get totalCost => totalCostMinor / 100.0;
  double get partsCost => partsCostMinor / 100.0;
  double get laborCost => laborCostMinor / 100.0;

  /// هل تحتوي الزيارة على أعمال صيانة إضافية؟
  bool get hasAdditionalItems => items.isNotEmpty;

  /// عدد الأعمال الإضافية (لا يشمل العملية الرئيسية)
  int get additionalItemsCount => items.length;

  /// إجمالي عدد الأعمال في الزيارة (العملية الرئيسية + الأعمال الإضافية)
  int get totalWorkItemsCount => 1 + items.length;

  /// مجموع تكاليف الأعمال الإضافية فقط (بالوحدات الصغرى)
  int get additionalPartsCostMinor =>
      items.fold<int>(0, (sum, item) => sum + item.partsCostMinor);
  int get additionalLaborCostMinor =>
      items.fold<int>(0, (sum, item) => sum + item.laborCostMinor);
  int get additionalTotalCostMinor =>
      items.fold<int>(0, (sum, item) => sum + item.totalCostMinor);

  /// تكلفة العملية الرئيسية (وهي نفسها إجمالي الفاتورة بدون جمع الأعمال الإضافية)
  int get primaryPartsCostMinor => partsCostMinor;
  int get primaryLaborCostMinor => laborCostMinor;
  int get primaryTotalCostMinor => totalCostMinor;

  /// جميع مسارات صور الفاتورة المرفقة بالزيارة (مع التوافق العكسي للصورة المفردة القديمة)
  List<String> get allInvoiceImagePaths {
    if (images.isNotEmpty) {
      return images
          .map((e) => e.imagePath.trim())
          .where((p) => p.isNotEmpty)
          .toList();
    }
    if (invoiceImagePath != null && invoiceImagePath!.trim().isNotEmpty) {
      return [invoiceImagePath!.trim()];
    }
    return const [];
  }

  /// هل توجد صورة فاتورة واحدة على الأقل مرفقة بالزيارة؟
  bool get hasInvoiceImages => allInvoiceImagePaths.isNotEmpty;

  bool get isOilChange =>
      category == 'oil_change' ||
      category == 'تغيير زيت المحرك' ||
      title.contains('تغيير زيت');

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
      DatabaseConstants.colMaintenanceOilBrand: oilBrand,
      DatabaseConstants.colMaintenanceNextOilIntervalKm: nextOilIntervalKm,
      DatabaseConstants.colMaintenanceInvoiceImagePath: invoiceImagePath,
      DatabaseConstants.colMaintenancePeriodicTypeCode: periodicTypeCode,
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
      oilBrand: map[DatabaseConstants.colMaintenanceOilBrand]?.toString(),
      nextOilIntervalKm: map[DatabaseConstants.colMaintenanceNextOilIntervalKm] != null
          ? parseInt(map[DatabaseConstants.colMaintenanceNextOilIntervalKm])
          : null,
      invoiceImagePath: map[DatabaseConstants.colMaintenanceInvoiceImagePath]?.toString(),
      periodicTypeCode: map[DatabaseConstants.colMaintenancePeriodicTypeCode]?.toString(),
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
    String? oilBrand,
    int? nextOilIntervalKm,
    String? invoiceImagePath,
    bool clearInvoiceImagePath = false,
    String? periodicTypeCode,
    String? notes,
    DateTime? createdAt,
    DateTime? updatedAt,
    List<MaintenanceItemModel>? items,
    List<MaintenanceImageModel>? images,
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
      oilBrand: oilBrand ?? this.oilBrand,
      nextOilIntervalKm: nextOilIntervalKm ?? this.nextOilIntervalKm,
      invoiceImagePath: clearInvoiceImagePath ? null : (invoiceImagePath ?? this.invoiceImagePath),
      periodicTypeCode: periodicTypeCode ?? this.periodicTypeCode,
      notes: notes ?? this.notes,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      items: items ?? this.items,
      images: images ?? this.images,
    );
  }
}
