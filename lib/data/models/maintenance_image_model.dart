import '../../core/constants/database_constants.dart';

/// نموذج بيانات صورة فاتورة مرفقة بزيارة صيانة (maintenance_images)
class MaintenanceImageModel {
  final String id;
  final String maintenanceRecordId;
  final String imagePath;
  final int sortOrder;
  final DateTime createdAt;

  const MaintenanceImageModel({
    required this.id,
    required this.maintenanceRecordId,
    required this.imagePath,
    this.sortOrder = 0,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      DatabaseConstants.colMaintImageId: id,
      DatabaseConstants.colMaintImageRecordId: maintenanceRecordId,
      DatabaseConstants.colMaintImagePath: imagePath,
      DatabaseConstants.colMaintImageSortOrder: sortOrder,
      DatabaseConstants.colMaintImageCreatedAt: createdAt.toIso8601String(),
    };
  }

  factory MaintenanceImageModel.fromMap(Map<String, dynamic> map) {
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

    return MaintenanceImageModel(
      id: map[DatabaseConstants.colMaintImageId]?.toString() ?? '',
      maintenanceRecordId:
          map[DatabaseConstants.colMaintImageRecordId]?.toString() ?? '',
      imagePath: map[DatabaseConstants.colMaintImagePath]?.toString() ?? '',
      sortOrder: parseInt(map[DatabaseConstants.colMaintImageSortOrder]),
      createdAt: parseDate(map[DatabaseConstants.colMaintImageCreatedAt]),
    );
  }

  MaintenanceImageModel copyWith({
    String? id,
    String? maintenanceRecordId,
    String? imagePath,
    int? sortOrder,
    DateTime? createdAt,
  }) {
    return MaintenanceImageModel(
      id: id ?? this.id,
      maintenanceRecordId: maintenanceRecordId ?? this.maintenanceRecordId,
      imagePath: imagePath ?? this.imagePath,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
