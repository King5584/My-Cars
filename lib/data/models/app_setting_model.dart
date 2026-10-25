import '../../core/constants/database_constants.dart';

/// نموذج بيانات الإعدادات العامة (15.5)
class AppSettingModel {
  final String key;
  final String value;
  final DateTime updatedAt;

  const AppSettingModel({
    required this.key,
    required this.value,
    required this.updatedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      DatabaseConstants.colSettingKey: key,
      DatabaseConstants.colSettingValue: value,
      DatabaseConstants.colSettingUpdatedAt: updatedAt.toIso8601String(),
    };
  }

  factory AppSettingModel.fromMap(Map<String, dynamic> map) {
    return AppSettingModel(
      key: map[DatabaseConstants.colSettingKey] as String,
      value: map[DatabaseConstants.colSettingValue] as String,
      updatedAt: DateTime.parse(map[DatabaseConstants.colSettingUpdatedAt] as String),
    );
  }
}
