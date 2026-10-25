import '../../core/constants/database_constants.dart';

/// نموذج بيانات الملف التعريفي المحلي للمستخدم (15.1)
class UserProfileModel {
  final String id;
  final String displayName;
  final String? profileImagePath;
  final DateTime createdAt;
  final DateTime updatedAt;

  const UserProfileModel({
    required this.id,
    required this.displayName,
    this.profileImagePath,
    required this.createdAt,
    required this.updatedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      DatabaseConstants.colUserId: id,
      DatabaseConstants.colUserDisplayName: displayName,
      DatabaseConstants.colUserProfileImagePath: profileImagePath,
      DatabaseConstants.colUserCreatedAt: createdAt.toIso8601String(),
      DatabaseConstants.colUserUpdatedAt: updatedAt.toIso8601String(),
    };
  }

  factory UserProfileModel.fromMap(Map<String, dynamic> map) {
    return UserProfileModel(
      id: map[DatabaseConstants.colUserId] as String,
      displayName: map[DatabaseConstants.colUserDisplayName] as String,
      profileImagePath: map[DatabaseConstants.colUserProfileImagePath] as String?,
      createdAt: DateTime.parse(map[DatabaseConstants.colUserCreatedAt] as String),
      updatedAt: DateTime.parse(map[DatabaseConstants.colUserUpdatedAt] as String),
    );
  }

  UserProfileModel copyWith({
    String? id,
    String? displayName,
    String? profileImagePath,
    bool clearProfileImage = false,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return UserProfileModel(
      id: id ?? this.id,
      displayName: displayName ?? this.displayName,
      profileImagePath: clearProfileImage ? null : (profileImagePath ?? this.profileImagePath),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
