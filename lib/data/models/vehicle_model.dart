import '../../core/constants/database_constants.dart';

/// نموذج بيانات السيارة (15.2)
class VehicleModel {
  final String id;
  final String nickname;
  final String? manufacturer;
  final String? model;
  final int? year;
  final String? plateNumber;
  final int oilIntervalKm;
  final String? oilType;
  final String? imagePath;
  final String? notes;
  final DateTime createdAt;
  final DateTime updatedAt;

  const VehicleModel({
    required this.id,
    required this.nickname,
    this.manufacturer,
    this.model,
    this.year,
    this.plateNumber,
    required this.oilIntervalKm,
    this.oilType,
    this.imagePath,
    this.notes,
    required this.createdAt,
    required this.updatedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      DatabaseConstants.colVehicleId: id,
      DatabaseConstants.colVehicleNickname: nickname,
      DatabaseConstants.colVehicleManufacturer: manufacturer,
      DatabaseConstants.colVehicleModel: model,
      DatabaseConstants.colVehicleYear: year,
      DatabaseConstants.colVehiclePlateNumber: plateNumber,
      DatabaseConstants.colVehicleOilIntervalKm: oilIntervalKm,
      DatabaseConstants.colVehicleOilType: oilType,
      DatabaseConstants.colVehicleImagePath: imagePath,
      DatabaseConstants.colVehicleNotes: notes,
      DatabaseConstants.colVehicleCreatedAt: createdAt.toIso8601String(),
      DatabaseConstants.colVehicleUpdatedAt: updatedAt.toIso8601String(),
    };
  }

  factory VehicleModel.fromMap(Map<String, dynamic> map) {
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

    return VehicleModel(
      id: map[DatabaseConstants.colVehicleId]?.toString() ?? '',
      nickname: map[DatabaseConstants.colVehicleNickname]?.toString() ?? 'سيارة',
      manufacturer: map[DatabaseConstants.colVehicleManufacturer]?.toString(),
      model: map[DatabaseConstants.colVehicleModel]?.toString(),
      year: map[DatabaseConstants.colVehicleYear] != null
          ? parseInt(map[DatabaseConstants.colVehicleYear])
          : null,
      plateNumber: map[DatabaseConstants.colVehiclePlateNumber]?.toString(),
      oilIntervalKm: parseInt(map[DatabaseConstants.colVehicleOilIntervalKm], fallback: 5000),
      oilType: map[DatabaseConstants.colVehicleOilType]?.toString(),
      imagePath: map[DatabaseConstants.colVehicleImagePath]?.toString(),
      notes: map[DatabaseConstants.colVehicleNotes]?.toString(),
      createdAt: parseDate(map[DatabaseConstants.colVehicleCreatedAt]),
      updatedAt: parseDate(map[DatabaseConstants.colVehicleUpdatedAt]),
    );
  }

  VehicleModel copyWith({
    String? id,
    String? nickname,
    String? manufacturer,
    String? model,
    int? year,
    String? plateNumber,
    int? oilIntervalKm,
    String? oilType,
    String? imagePath,
    bool clearImagePath = false,
    String? notes,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return VehicleModel(
      id: id ?? this.id,
      nickname: nickname ?? this.nickname,
      manufacturer: manufacturer ?? this.manufacturer,
      model: model ?? this.model,
      year: year ?? this.year,
      plateNumber: plateNumber ?? this.plateNumber,
      oilIntervalKm: oilIntervalKm ?? this.oilIntervalKm,
      oilType: oilType ?? this.oilType,
      imagePath: clearImagePath ? null : (imagePath ?? this.imagePath),
      notes: notes ?? this.notes,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

