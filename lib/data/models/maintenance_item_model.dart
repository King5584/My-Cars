import '../../core/constants/database_constants.dart';

/// نموذج بيانات عمل صيانة فرعي تابع لزيارة صيانة رئيسية (maintenance_items)
class MaintenanceItemModel {
  final String id;
  final String maintenanceRecordId;
  final String category;
  final String title;
  final String? description;
  final int partsCostMinor; // بالوحدات الصغرى (هللة/فلس)
  final int laborCostMinor;
  final int totalCostMinor;
  final String? extraData; // JSON اختياري للبيانات المتخصصة مستقبلاً
  final int sortOrder;
  final DateTime createdAt;
  final DateTime updatedAt;

  const MaintenanceItemModel({
    required this.id,
    required this.maintenanceRecordId,
    required this.category,
    required this.title,
    this.description,
    this.partsCostMinor = 0,
    this.laborCostMinor = 0,
    required this.totalCostMinor,
    this.extraData,
    this.sortOrder = 0,
    required this.createdAt,
    required this.updatedAt,
  });

  double get partsCost => partsCostMinor / 100.0;
  double get laborCost => laborCostMinor / 100.0;
  double get totalCost => totalCostMinor / 100.0;

  Map<String, dynamic> toMap() {
    return {
      DatabaseConstants.colMaintItemId: id,
      DatabaseConstants.colMaintItemRecordId: maintenanceRecordId,
      DatabaseConstants.colMaintItemCategory: category,
      DatabaseConstants.colMaintItemTitle: title,
      DatabaseConstants.colMaintItemDescription: description,
      DatabaseConstants.colMaintItemPartsCostMinor: partsCostMinor,
      DatabaseConstants.colMaintItemLaborCostMinor: laborCostMinor,
      DatabaseConstants.colMaintItemTotalCostMinor: totalCostMinor,
      DatabaseConstants.colMaintItemExtraData: extraData,
      DatabaseConstants.colMaintItemSortOrder: sortOrder,
      DatabaseConstants.colMaintItemCreatedAt: createdAt.toIso8601String(),
      DatabaseConstants.colMaintItemUpdatedAt: updatedAt.toIso8601String(),
    };
  }

  factory MaintenanceItemModel.fromMap(Map<String, dynamic> map) {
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

    final parts = parseInt(map[DatabaseConstants.colMaintItemPartsCostMinor]);
    final labor = parseInt(map[DatabaseConstants.colMaintItemLaborCostMinor]);
    final rawTotal = map[DatabaseConstants.colMaintItemTotalCostMinor];
    final total = rawTotal != null ? parseInt(rawTotal) : (parts + labor);

    return MaintenanceItemModel(
      id: map[DatabaseConstants.colMaintItemId]?.toString() ?? '',
      maintenanceRecordId:
          map[DatabaseConstants.colMaintItemRecordId]?.toString() ?? '',
      category:
          map[DatabaseConstants.colMaintItemCategory]?.toString() ?? 'صيانة أخرى',
      title: map[DatabaseConstants.colMaintItemTitle]?.toString() ?? 'عمل صيانة',
      description: map[DatabaseConstants.colMaintItemDescription]?.toString(),
      partsCostMinor: parts,
      laborCostMinor: labor,
      totalCostMinor: total,
      extraData: map[DatabaseConstants.colMaintItemExtraData]?.toString(),
      sortOrder: parseInt(map[DatabaseConstants.colMaintItemSortOrder]),
      createdAt: parseDate(map[DatabaseConstants.colMaintItemCreatedAt]),
      updatedAt: parseDate(map[DatabaseConstants.colMaintItemUpdatedAt]),
    );
  }

  MaintenanceItemModel copyWith({
    String? id,
    String? maintenanceRecordId,
    String? category,
    String? title,
    String? description,
    bool clearDescription = false,
    int? partsCostMinor,
    int? laborCostMinor,
    int? totalCostMinor,
    String? extraData,
    int? sortOrder,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return MaintenanceItemModel(
      id: id ?? this.id,
      maintenanceRecordId: maintenanceRecordId ?? this.maintenanceRecordId,
      category: category ?? this.category,
      title: title ?? this.title,
      description: clearDescription ? null : (description ?? this.description),
      partsCostMinor: partsCostMinor ?? this.partsCostMinor,
      laborCostMinor: laborCostMinor ?? this.laborCostMinor,
      totalCostMinor: totalCostMinor ?? this.totalCostMinor,
      extraData: extraData ?? this.extraData,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
