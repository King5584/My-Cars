import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/services/external_backup_storage_service.dart';
import '../../../../data/models/backup_manifest_model.dart';
import '../../../../data/repositories/backup_repository.dart';
import '../../../../shared/widgets/app_blue_app_bar.dart';
import '../../../../shared/widgets/app_top_feedback.dart';
import '../../../documents/presentation/controllers/documents_controller.dart';
import '../../../maintenance/presentation/controllers/maintenance_controller.dart';
import '../../../maintenance/presentation/controllers/periodic_maintenance_controller.dart';
import '../../../notifications/presentation/controllers/notifications_controller.dart';
import '../../../odometer/presentation/controllers/odometer_controller.dart';
import '../../../onboarding/presentation/controllers/user_controller.dart';
import '../../../reports/presentation/controllers/reports_controller.dart';
import '../../../settings/presentation/controllers/currency_controller.dart';
import '../../../vehicles/presentation/controllers/vehicle_controller.dart';

/// شاشة النسخ الاحتياطي واستعادة البيانات (SCR-12)
class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key});

  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  bool _isBusy = false;
  BackupProgressStage _stage = BackupProgressStage.idle;

  String _stageLabel(BackupProgressStage stage) {
    return switch (stage) {
      BackupProgressStage.idle => '',
      BackupProgressStage.preparingDatabase => 'جارٍ تجهيز قاعدة البيانات...',
      BackupProgressStage.collectingMedia => 'جارٍ تجميع الصور والوسائط...',
      BackupProgressStage.validatingArchive => 'جارٍ التحقق من سلامة النسخة...',
      BackupProgressStage.savingExternal => 'جارٍ حفظ النسخة في الهاتف...',
      BackupProgressStage.creatingSafetyBackup =>
        'جارٍ إنشاء نقطة استرجاع وقائية...',
      BackupProgressStage.applyingRestore => 'جارٍ تطبيق الاستعادة الآمنة...',
      BackupProgressStage.completed => 'اكتملت العملية بنجاح',
    };
  }

  void _onProgress(BackupProgressStage stage) {
    if (!mounted) return;
    setState(() => _stage = stage);
  }

  Future<void> _handleManualLocalBackup() async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _stage = BackupProgressStage.preparingDatabase;
    });

    try {
      final file = await ref
          .read(backupRepositoryProvider)
          .createBackup(isManual: true, onProgress: _onProgress);
      if (!mounted) return;
      ref.invalidate(backupStatusProvider);

      if (file != null) {
        AppTopFeedback.showSuccess(
          context,
          'تم إنشاء النسخة الاحتياطية الداخلية بنجاح',
        );
      } else {
        AppTopFeedback.showError(context, 'تعذر إنشاء النسخة الاحتياطية');
      }
    } catch (_) {
      if (!mounted) return;
      AppTopFeedback.showError(context, 'تعذر إنشاء النسخة الاحتياطية');
    } finally {
      if (mounted) {
        setState(() {
          _isBusy = false;
          _stage = BackupProgressStage.idle;
        });
      }
    }
  }

  Future<void> _handleOneTimeExternalBackup() async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _stage = BackupProgressStage.preparingDatabase;
    });

    try {
      final result = await ref
          .read(backupRepositoryProvider)
          .createOneTimeExternalBackup(onProgress: _onProgress);
      if (!mounted) return;

      if (result.isCancelled) {
        AppTopFeedback.showInfo(context, 'تم إلغاء عملية الحفظ');
        return;
      }

      if (result.success) {
        AppTopFeedback.showSuccess(
          context,
          'تم حفظ النسخة الاحتياطية في المكان المختار بنجاح',
        );
      } else if (result.insufficientStorage) {
        AppTopFeedback.showError(
          context,
          result.errorMessage ?? 'المساحة التخزينية غير كافية لحفظ النسخة',
        );
      } else {
        AppTopFeedback.showError(
          context,
          result.errorMessage ?? 'تعذر حفظ النسخة الاحتياطية',
        );
      }
    } catch (_) {
      if (!mounted) return;
      AppTopFeedback.showError(context, 'تعذر حفظ النسخة الاحتياطية');
    } finally {
      if (mounted) {
        setState(() {
          _isBusy = false;
          _stage = BackupProgressStage.idle;
        });
      }
    }
  }

  Future<void> _handleExternalBackup() async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _stage = BackupProgressStage.preparingDatabase;
    });

    try {
      final result = await ref
          .read(backupRepositoryProvider)
          .createExternalBackup(onProgress: _onProgress);
      if (!mounted) return;
      ref.invalidate(backupStatusProvider);

      if (result.isCancelled) {
        AppTopFeedback.showInfo(context, 'تم إلغاء عملية الحفظ');
        return;
      }

      if (result.success) {
        AppTopFeedback.showSuccess(
          context,
          'تم حفظ النسخة الاحتياطية في الهاتف بنجاح',
        );
      } else if (result.permissionLost) {
        AppTopFeedback.showWarning(
          context,
          result.errorMessage ?? 'لم يعد التطبيق يملك إذن الوصول إلى المجلد، يرجى إعادة اختيار المجلد',
        );
      } else if (result.directoryUnavailable) {
        AppTopFeedback.showWarning(
          context,
          result.errorMessage ??
              'المجلد المختار غير متاح حالياً، يرجى إعادة اختيار المجلد',
        );
      } else if (result.insufficientStorage) {
        AppTopFeedback.showError(
          context,
          result.errorMessage ?? 'المساحة التخزينية غير كافية لحفظ النسخة',
        );
      } else {
        AppTopFeedback.showError(
          context,
          result.errorMessage ?? 'تعذر حفظ النسخة الاحتياطية',
        );
      }
    } catch (_) {
      if (!mounted) return;
      AppTopFeedback.showError(context, 'تعذر حفظ النسخة الاحتياطية');
    } finally {
      if (mounted) {
        setState(() {
          _isBusy = false;
          _stage = BackupProgressStage.idle;
        });
      }
    }
  }

  Future<void> _handleExport() async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _stage = BackupProgressStage.preparingDatabase;
    });

    try {
      final success = await ref
          .read(backupRepositoryProvider)
          .exportDatabase(onProgress: _onProgress);
      if (!mounted) return;
      ref.invalidate(backupStatusProvider);

      if (success) {
        AppTopFeedback.showSuccess(
          context,
          'تم تصدير ملف النسخة الاحتياطية الشاملة (.zip) بنجاح',
        );
      }
    } catch (_) {
      if (!mounted) return;
      AppTopFeedback.showError(context, 'تعذر تصدير النسخة الاحتياطية');
    } finally {
      if (mounted) {
        setState(() {
          _isBusy = false;
          _stage = BackupProgressStage.idle;
        });
      }
    }
  }

  Future<void> _handleRestoreInternalPicker() async {
    if (_isBusy) return;
    final backups = await ref
        .read(backupRepositoryProvider)
        .listInternalBackups();
    if (!mounted) return;

    if (backups.isEmpty) {
      AppTopFeedback.showInfo(
        context,
        'لا توجد نسخ احتياطية داخلية محفوظة حالياً',
      );
      return;
    }

    final selected = await showModalBottomSheet<InternalBackupFileInfo>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.history_rounded, color: AppColors.primary),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'اختر نسخة داخلية للاستعادة',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: backups.length,
                  separatorBuilder: (_, _) =>
                      const Divider(height: 1, color: AppColors.borderLight),
                  itemBuilder: (_, index) {
                    final item = backups[index];
                    final typeLabel = switch (item.backupType) {
                      'manual' => 'يدوية',
                      'safety' => 'وقائية',
                      _ => 'تلقائية',
                    };
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.primaryLight,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.folder_zip_rounded,
                          color: AppColors.primary,
                          size: 20,
                        ),
                      ),
                      title: Text(
                        item.fileName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      subtitle: Text(
                        '$typeLabel · ${_formatLocalDateTime(item.lastModified)} · ${_formatBytes(item.sizeBytes)}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      trailing: const Icon(
                        Icons.chevron_left_rounded,
                        color: AppColors.textSecondary,
                      ),
                      onTap: () => Navigator.pop(sheetCtx, item),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (selected == null || !mounted) return;
    await _inspectAndConfirmRestore(
      File(selected.filePath),
      displayName: selected.fileName,
      isTemporaryCopy: false,
    );
  }

  Future<void> _handleImportFromPhone() async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _stage = BackupProgressStage.validatingArchive;
    });

    try {
      final repo = ref.read(backupRepositoryProvider);
      final picked = await repo.pickBackupFileForImport();
      if (!mounted) return;

      if (picked.isCancelled) {
        setState(() {
          _isBusy = false;
          _stage = BackupProgressStage.idle;
        });
        AppTopFeedback.showInfo(context, 'تم إلغاء اختيار ملف الاستعادة');
        return;
      }

      if (!picked.success || picked.tempFilePath == null) {
        setState(() {
          _isBusy = false;
          _stage = BackupProgressStage.idle;
        });
        AppTopFeedback.showError(
          context,
          picked.errorMessage ?? 'تعذر قراءة الملف المختار',
        );
        return;
      }

      final isTemp = ref
          .read(externalBackupStorageGatewayProvider)
          .isSupportedPlatform;

      setState(() {
        _isBusy = false;
        _stage = BackupProgressStage.idle;
      });

      await _inspectAndConfirmRestore(
        File(picked.tempFilePath!),
        displayName: picked.displayName,
        isTemporaryCopy: isTemp,
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _isBusy = false;
          _stage = BackupProgressStage.idle;
        });
        AppTopFeedback.showError(context, 'تعذر فتح ملف النسخة الاحتياطية');
      }
    }
  }

  Future<void> _inspectAndConfirmRestore(
    File file, {
    String? displayName,
    required bool isTemporaryCopy,
  }) async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _stage = BackupProgressStage.validatingArchive;
    });

    final repo = ref.read(backupRepositoryProvider);
    BackupPreviewInfo? preview;
    try {
      preview = await repo.inspectBackupFile(
        file,
        displayName: displayName,
        isTemporaryCopy: isTemporaryCopy,
      );
    } finally {
      if (mounted) {
        setState(() {
          _isBusy = false;
          _stage = BackupProgressStage.idle;
        });
      }
    }

    if (!mounted) return;

    if (!preview.isCompatible) {
      await repo.cleanupPreviewTempFile(preview);
      if (!mounted) return;
      AppTopFeedback.showError(
        context,
        preview.errorMessage ?? 'النسخة الاحتياطية غير صالحة أو تالفة',
      );
      return;
    }

    final confirmed = await _showRestoreConfirmationDialog(preview);
    if (confirmed != true) {
      await repo.cleanupPreviewTempFile(preview);
      return;
    }

    if (!mounted) return;
    setState(() {
      _isBusy = true;
      _stage = BackupProgressStage.creatingSafetyBackup;
    });

    try {
      final result = await repo.restoreFromPreview(
        preview,
        onProgress: _onProgress,
      );
      if (!mounted) return;

      if (result.success) {
        _refreshAllProviders();

        final message = result.containsMedia
            ? 'تمت استعادة البيانات و${result.restoredMediaCount} من الصور بنجاح'
            : 'تمت استعادة البيانات بنجاح';
        AppTopFeedback.showSuccess(context, message);

        Navigator.pushNamedAndRemoveUntil(
          context,
          AppRouter.dashboard,
          (route) => false,
        );
      } else {
        AppTopFeedback.showError(
          context,
          result.errorMessage ?? 'تعذر استعادة البيانات من الملف المختار',
        );
      }
    } catch (_) {
      if (!mounted) return;
      AppTopFeedback.showError(
        context,
        'حدث خطأ أثناء استعادة النسخة الاحتياطية',
      );
    } finally {
      if (mounted) {
        setState(() {
          _isBusy = false;
          _stage = BackupProgressStage.idle;
        });
      }
    }
  }

  Future<bool?> _showRestoreConfirmationDialog(BackupPreviewInfo preview) {
    return showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(
              Icons.warning_amber_rounded,
              color: AppColors.statusWarning,
              size: 28,
            ),
            SizedBox(width: 8),
            Expanded(child: Text('تأكيد الاستعادة')),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'ستؤدي الاستعادة إلى استبدال جميع البيانات الحالية بالنسخة المختارة (وليس دمجها). سيتم إنشاء نسخة وقائية داخلية تلقائياً قبل البدء.',
                style: TextStyle(height: 1.5, fontSize: 13),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.scaffoldBackground,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.borderLight),
                ),
                child: Column(
                  children: [
                    _buildStatusRow('اسم الملف:', preview.displayName),
                    const SizedBox(height: 6),
                    _buildStatusRow(
                      'تاريخ الإنشاء:',
                      preview.createdAt != null
                          ? _formatLocalDateTime(preview.createdAt!)
                          : 'غير متوفر',
                    ),
                    if (preview.appVersion != null) ...[
                      const SizedBox(height: 6),
                      _buildStatusRow('إصدار التطبيق:', preview.appVersion!),
                    ],
                    const SizedBox(height: 6),
                    _buildStatusRow(
                      'إصدار قاعدة البيانات:',
                      'v${preview.databaseVersion}',
                    ),
                    const SizedBox(height: 6),
                    _buildStatusRow(
                      'حجم النسخة:',
                      _formatBytes(preview.sizeBytes),
                    ),
                    if (preview.vehicleCount != null) ...[
                      const SizedBox(height: 6),
                      _buildStatusRow(
                        'عدد السيارات:',
                        '${preview.vehicleCount}',
                      ),
                    ],
                    if (preview.isZip) ...[
                      const SizedBox(height: 6),
                      _buildStatusRow(
                        'الصور المرفقة:',
                        '${preview.mediaCount}',
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            child: const Text('تأكيد الاستعادة'),
          ),
        ],
      ),
    );
  }

  void _refreshAllProviders() {
    ref.invalidate(userProfileNotifierProvider);
    ref.invalidate(vehiclesNotifierProvider);
    ref.invalidate(activeVehicleProvider);
    ref.invalidate(activeVehicleIdProvider);
    ref.invalidate(activeVehicleMaintenanceRecordsProvider);
    ref.invalidate(activeVehicleLatestMaintenanceProvider);
    ref.invalidate(activeVehicleTotalCostProvider);
    ref.invalidate(activeVehicleOilTrackingProvider);
    ref.invalidate(activeVehiclePeriodicMaintenanceProvider);
    ref.invalidate(reportsDataProvider);
    ref.invalidate(documentsProvider);
    ref.invalidate(savedDriverNamesProvider);
    ref.invalidate(appCurrencyProvider);
    ref.invalidate(appNotificationsProvider);
    ref.invalidate(unreadNotificationsCountProvider);
    ref.invalidate(notificationPreferencesProvider);
    ref.invalidate(backupStatusProvider);
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 ك.ب';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} ك.ب';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} م.ب';
  }

  String _formatLocalDateTime(DateTime dt) {
    final local = dt.toLocal();
    final hour12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final period = local.hour >= 12 ? 'م' : 'ص';
    final mm = local.minute.toString().padLeft(2, '0');
    final hh = hour12.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    return '${local.year}/$month/$day · $hh:$mm $period';
  }

  @override
  Widget build(BuildContext context) {
    final isPushedRoute = ModalRoute.of(context)?.isFirst == false;
    final statusAsync = ref.watch(backupStatusProvider);

    return PopScope(
      canPop: !isPushedRoute && !_isBusy,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop || _isBusy) return;
        Navigator.pushNamedAndRemoveUntil(
          context,
          AppRouter.dashboard,
          (route) => false,
        );
      },
      child: Scaffold(
        backgroundColor: AppColors.scaffoldBackground,
        appBar: const AppBlueAppBar(title: 'النسخ الاحتياطي والاستعادة'),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_isBusy && _stage != BackupProgressStage.idle) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: AppColors.primary.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      children: [
                        const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _stageLabel(_stage),
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                // ════════════════════════════════════════════════════════════
                // القسم 1: النسخ الاحتياطي الخارجي (ذاكرة الهاتف)
                // ════════════════════════════════════════════════════════════
                _buildSectionHeader('النسخ الاحتياطي الخارجي (ذاكرة الهاتف)'),
                const SizedBox(height: 8),
                statusAsync.when(
                  data: (snapshot) =>
                      _buildExternalBackupCard(snapshot.externalDirectory),
                  loading: () => const Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: CircularProgressIndicator(
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  error: (_, _) =>
                      _buildExternalBackupCard(const ExternalDirectoryInfo()),
                ),

                const SizedBox(height: 20),

                // ════════════════════════════════════════════════════════════
                // القسم 2: النسخ الاحتياطي الداخلي
                // ════════════════════════════════════════════════════════════
                _buildSectionHeader('النسخ الاحتياطي الداخلي'),
                const SizedBox(height: 8),
                statusAsync.when(
                  data: (snapshot) => _buildProtectionStatusCard(snapshot),
                  loading: () => const SizedBox.shrink(),
                  error: (_, _) =>
                      _buildProtectionStatusCard(const BackupStatusSnapshot()),
                ),

                const SizedBox(height: 12),

                statusAsync.when(
                  data: (snapshot) => _buildAutoBackupCard(snapshot),
                  loading: () => const SizedBox.shrink(),
                  error: (_, _) =>
                      _buildAutoBackupCard(const BackupStatusSnapshot()),
                ),

                const SizedBox(height: 20),

                // ════════════════════════════════════════════════════════════
                // القسم 3: النقل والاستيراد
                // ════════════════════════════════════════════════════════════
                _buildSectionHeader('النقل والاستيراد'),
                const SizedBox(height: 8),
                _buildActionCard(
                  icon: Icons.upload_file_rounded,
                  iconColor: AppColors.primary,
                  iconBg: AppColors.primaryLight,
                  title: 'تصدير ومشاركة النسخة الشاملة (.zip)',
                  subtitle: 'تصدير نسخة كاملة تشمل قاعدة البيانات وكافة صور السيارات والفواتير والوثائق لمشاركتها أو نقلها لهاتف آخر.',
                  buttonText: 'تصدير ومشاركة النسخة',
                  buttonColor: AppColors.primary,
                  isLoading: _isBusy,
                  onTap: _isBusy ? null : _handleExport,
                ),

                const SizedBox(height: 12),

                _buildActionCard(
                  icon: Icons.settings_backup_restore_rounded,
                  iconColor: const Color(0xFF059669),
                  iconBg: const Color(0xFFD1FAE5),
                  title: 'استعادة نسخة احتياطية (.zip / .db)',
                  subtitle: 'استيراد نسخة من ذاكرة الهاتف مع عرض تفاصيلها والتحقق من سلامتها وإنشاء نسخة وقائية قبل استبدال البيانات.',
                  buttonText: 'استيراد نسخة من الهاتف',
                  buttonColor: const Color(0xFF059669),
                  isLoading: _isBusy,
                  onTap: _isBusy ? null : _handleImportFromPhone,
                ),

                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w800,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }

  Widget _buildExternalBackupCard(ExternalDirectoryInfo ext) {
    final isUnsupported =
        ext.status == ExternalDirectoryStatus.unsupportedPlatform;
    final badgeText = isUnsupported
        ? 'غير مدعوم على هذا النظام'
        : 'مجلد التطبيق المعتمد (ثابت)';
    final badgeColor = isUnsupported
        ? AppColors.textSecondary
        : AppColors.statusGood;
    final badgeIcon = isUnsupported
        ? Icons.info_outline_rounded
        : Icons.folder_copy_rounded;

    final folderName = ext.displayName?.isNotEmpty == true
        ? ext.displayName!
        : ExternalBackupStorageGateway.defaultPublicDocumentsFolderName;
    final lastSaveText = ext.lastBackupAt != null
        ? _formatLocalDateTime(ext.lastBackupAt!)
        : 'لم يُحفظ بعد';
    final lastSizeText =
        ext.lastBackupSizeBytes != null && ext.lastBackupSizeBytes! > 0
        ? _formatBytes(ext.lastBackupSizeBytes!)
        : '—';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadow,
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(badgeIcon, color: badgeColor, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'الحفظ في مجلد يظهر في مدير الملفات',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      badgeText,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: badgeColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: AppColors.borderLight),
          const SizedBox(height: 12),
          _buildStatusRow('المجلد المعتمد:', folderName),
          const SizedBox(height: 6),
          _buildStatusRow('آخر حفظ خارجي:', lastSaveText),
          const SizedBox(height: 6),
          _buildStatusRow('حجم آخر نسخة:', lastSizeText),

          const SizedBox(height: 10),
          const Text(
            'ملاحظة: تُحفظ النسخ في مجلد Documents/MyCars_Backups الثابت ولا تحمي من فقدان الهاتف، ويمكنك حفظ نسخة إضافية لمرة واحدة في أي مكان آخر تختاره.',
            style: TextStyle(
              fontSize: 11.5,
              color: AppColors.textSecondary,
              height: 1.45,
            ),
          ),

          if (!isUnsupported) ...[
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton.icon(
                onPressed: _isBusy ? null : _handleExternalBackup,
                icon: const Icon(Icons.save_alt_rounded, size: 20),
                label: const Text(
                  'حفظ نسخة في الهاتف',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 42,
              child: OutlinedButton.icon(
                onPressed: _isBusy ? null : _handleOneTimeExternalBackup,
                icon: const Icon(Icons.drive_file_move_outlined, size: 18),
                label: const Text(
                  'حفظ نسخة في مكان آخر (لمرة واحدة)',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: const BorderSide(color: AppColors.primary),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildProtectionStatusCard(BackupStatusSnapshot snapshot) {
    final (
      String statusText,
      Color statusColor,
      IconData statusIcon,
    ) = switch (snapshot.status) {
      'up_to_date' => (
        'محدثة',
        AppColors.statusGood,
        Icons.verified_user_rounded,
      ),
      'pending_changes' => (
        'توجد تغييرات جديدة',
        AppColors.statusWarning,
        Icons.sync_problem_rounded,
      ),
      'failed' => (
        'فشلت آخر عملية',
        AppColors.statusDanger,
        Icons.error_outline_rounded,
      ),
      _ => (
        'لم تُنشأ نسخة بعد',
        AppColors.textSecondary,
        Icons.shield_outlined,
      ),
    };

    final lastSuccessText = snapshot.lastSuccessfulBackupAt != null
        ? _formatLocalDateTime(snapshot.lastSuccessfulBackupAt!)
        : 'لا توجد نسخة مسجلة بعد';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadow,
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(statusIcon, color: statusColor, size: 26),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'حماية بياناتك',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'حالة النسخ الداخلي: $statusText',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: statusColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: AppColors.borderLight),
          const SizedBox(height: 12),
          _buildStatusRow('آخر نسخة داخلية ناجحة:', lastSuccessText),
          const SizedBox(height: 6),
          _buildStatusRow(
            'النسخ اليدوية الداخلية:',
            '${snapshot.manualBackupsCount}',
          ),
          const SizedBox(height: 6),
          _buildStatusRow(
            'النسخ التلقائية:',
            '${snapshot.autoBackupsCount} (بحد أقصى ${BackupRepository.maxDailyAutoBackups})',
          ),
          const SizedBox(height: 6),
          _buildStatusRow(
            'النسخ الوقائية:',
            '${snapshot.safetyBackupsCount} (بحد أقصى ${BackupRepository.maxSafetyBackups})',
          ),
          const SizedBox(height: 6),
          _buildStatusRow(
            'المساحة الداخلية المستخدمة:',
            _formatBytes(snapshot.totalStorageBytes),
          ),
          if (snapshot.status == 'failed' &&
              snapshot.lastError != null &&
              snapshot.lastError!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.statusDanger.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'آخر خطأ: ${snapshot.lastError}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.statusDanger,
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: ElevatedButton(
                    onPressed: _isBusy ? null : _handleManualLocalBackup,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0284C7),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'إنشاء نسخة داخلية',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: OutlinedButton(
                    onPressed: _isBusy ? null : _handleRestoreInternalPicker,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF0284C7),
                      side: const BorderSide(color: Color(0xFF0284C7)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'استعادة نسخة داخلية',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatusRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12.5,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.left,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAutoBackupCard(BackupStatusSnapshot snapshot) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.autorenew_rounded, color: AppColors.primary),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'النسخ الاحتياطي التلقائي',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.statusGood.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'مفعّل تلقائياً',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.statusGood,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'يعمل تلقائياً داخل التخزين الخاص بالتطبيق عند وجود تغييرات جديدة، ويُحذف عند إلغاء تثبيت التطبيق. استخدم النسخ الاحتياطي الخارجي أعلاه لحفظ نسخة ظاهرة في مدير الملفات.',
            style: TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionCard({
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String title,
    required String subtitle,
    required String buttonText,
    required Color buttonColor,
    required bool isLoading,
    VoidCallback? onTap,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadow,
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: iconColor, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            subtitle,
            style: const TextStyle(
              fontSize: 12.5,
              color: AppColors.textSecondary,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton(
              onPressed: onTap,
              style: ElevatedButton.styleFrom(
                backgroundColor: buttonColor,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                buttonText,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
