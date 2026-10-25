import '../../core/constants/database_constants.dart';

/// نموذج بيانات قراءة عداد السيارة (15.3)
class OdometerReadingModel {
  final String id;
  final String vehicleId;
  final int readingKm;
  final DateTime readingDate;
  final DateTime recordedAt;
  final String? notes;
  final String? correctionOfId;

  const OdometerReadingModel({
    required this.id,
    required this.vehicleId,
    required this.readingKm,
    required this.readingDate,
    required this.recordedAt,
    this.notes,
    this.correctionOfId,
  });

  Map<String, dynamic> toMap() {
    return {
      DatabaseConstants.colOdometerId: id,
      DatabaseConstants.colOdometerVehicleId: vehicleId,
      DatabaseConstants.colOdometerReadingKm: readingKm,
      DatabaseConstants.colOdometerReadingDate: readingDate.toIso8601String().substring(0, 10), // YYYY-MM-DD
      DatabaseConstants.colOdometerRecordedAt: recordedAt.toIso8601String(),
      DatabaseConstants.colOdometerNotes: notes,
      DatabaseConstants.colOdometerCorrectionOfId: correctionOfId,
    };
  }

  factory OdometerReadingModel.fromMap(Map<String, dynamic> map) {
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

    return OdometerReadingModel(
      id: map[DatabaseConstants.colOdometerId]?.toString() ?? '',
      vehicleId: map[DatabaseConstants.colOdometerVehicleId]?.toString() ?? '',
      readingKm: parseInt(map[DatabaseConstants.colOdometerReadingKm]),
      readingDate: parseDate(map[DatabaseConstants.colOdometerReadingDate]),
      recordedAt: parseDate(map[DatabaseConstants.colOdometerRecordedAt]),
      notes: map[DatabaseConstants.colOdometerNotes]?.toString(),
      correctionOfId: map[DatabaseConstants.colOdometerCorrectionOfId]?.toString(),
    );
  }

  OdometerReadingModel copyWith({
    String? id,
    String? vehicleId,
    int? readingKm,
    DateTime? readingDate,
    DateTime? recordedAt,
    String? notes,
    String? correctionOfId,
  }) {
    return OdometerReadingModel(
      id: id ?? this.id,
      vehicleId: vehicleId ?? this.vehicleId,
      readingKm: readingKm ?? this.readingKm,
      readingDate: readingDate ?? this.readingDate,
      recordedAt: recordedAt ?? this.recordedAt,
      notes: notes ?? this.notes,
      correctionOfId: correctionOfId ?? this.correctionOfId,
    );
  }
}
