import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/utils/image_path_helper.dart';
import '../../../../data/models/user_profile_model.dart';
import '../../../../data/repositories/settings_repository.dart';

/// موفر حالة الملف التعريفي للمستخدم مع عمليات القراءة والحفظ عبر AsyncNotifier
final userProfileNotifierProvider =
    AsyncNotifierProvider<UserProfileNotifier, UserProfileModel?>(
  UserProfileNotifier.new,
);

class UserProfileNotifier extends AsyncNotifier<UserProfileModel?> {
  @override
  Future<UserProfileModel?> build() async {
    final repository = ref.watch(settingsRepositoryProvider);
    return repository.getUserProfile();
  }

  /// حفظ اسم المستخدم الجديد في جدول user_profile
  Future<bool> saveUserName(String displayName, {String? profileImagePath}) async {
    state = const AsyncValue.loading();
    try {
      final repository = ref.read(settingsRepositoryProvider);
      String? savedImagePath = profileImagePath;
      if (profileImagePath != null && profileImagePath.trim().isNotEmpty) {
        savedImagePath = await ImagePathHelper.saveImage(
          profileImagePath,
          categoryFolderName: ImagePathHelper.folderProfiles,
          prefix: 'profile',
        ) ?? profileImagePath;
      }
      await repository.saveUserProfile(displayName, profileImagePath: savedImagePath);
      final user = await repository.getUserProfile();
      state = AsyncValue.data(user);
      return true;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      return false;
    }
  }

  /// تحديث الملف الشخصي بالاسم والصورة
  Future<bool> updateProfile({
    required String displayName,
    String? profileImagePath,
    bool clearImage = false,
  }) async {
    state = const AsyncValue.loading();
    try {
      final repository = ref.read(settingsRepositoryProvider);
      final currentUser = await repository.getUserProfile();

      String? savedImagePath = profileImagePath;
      if (clearImage) {
        if (currentUser?.profileImagePath != null) {
          await ImagePathHelper.deleteImageIfExists(currentUser!.profileImagePath);
        }
        savedImagePath = null;
      } else if (profileImagePath != null && profileImagePath.trim().isNotEmpty) {
        if (profileImagePath != currentUser?.profileImagePath) {
          savedImagePath = await ImagePathHelper.saveImage(
            profileImagePath,
            categoryFolderName: ImagePathHelper.folderProfiles,
            prefix: 'profile',
          ) ?? profileImagePath;
          if (currentUser?.profileImagePath != null && currentUser!.profileImagePath != savedImagePath) {
            await ImagePathHelper.deleteImageIfExists(currentUser.profileImagePath);
          }
        }
      }

      await repository.updateProfile(
        displayName: displayName,
        profileImagePath: savedImagePath,
        clearImage: clearImage,
      );
      final user = await repository.getUserProfile();
      state = AsyncValue.data(user);
      return true;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      return false;
    }
  }
}
