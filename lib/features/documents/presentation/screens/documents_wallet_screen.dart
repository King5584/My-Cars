import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../shared/widgets/app_drawer.dart';
import '../../../../core/constants/manufacturer_constants.dart';
import '../../../../core/utils/image_path_helper.dart';
import '../../../../data/models/vehicle_model.dart';
import '../../../vehicles/presentation/controllers/vehicle_controller.dart';
import '../../../../data/models/document_model.dart';
import '../controllers/documents_controller.dart';

/// شاشة محفظة الوثائق الذكية (Documents Wallet Screen)
/// تعرض وثائق السائق وأوراق السيارة المحددة مع نظام اقتراح السائقين التلقائي
class DocumentsWalletScreen extends ConsumerStatefulWidget {
  const DocumentsWalletScreen({super.key});

  @override
  ConsumerState<DocumentsWalletScreen> createState() =>
      _DocumentsWalletScreenState();
}

class _DocumentsWalletScreenState extends ConsumerState<DocumentsWalletScreen> {
  final ImagePicker _picker = ImagePicker();
  String? _selectedVehicleId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initVehicleDocs();
    });
  }

  void _initVehicleDocs() {
    final activeVehicle = ref.read(activeVehicleProvider);
    if (activeVehicle != null) {
      setState(() {
        _selectedVehicleId = activeVehicle.id;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final vehiclesAsync = ref.watch(vehiclesNotifierProvider);
    final activeVehicle = ref.watch(activeVehicleProvider);
    final documentsAsync = ref.watch(documentsProvider);

    final vehicles = vehiclesAsync.maybeWhen(
      data: (list) => list,
      orElse: () => <VehicleModel>[],
    );

    // اختيار السيارة المعروضة
    VehicleModel? currentVehicle;
    if (_selectedVehicleId != null) {
      final matches = vehicles.where((v) => v.id == _selectedVehicleId);
      if (matches.isNotEmpty) {
        currentVehicle = matches.first;
      }
    }
    currentVehicle ??=
        activeVehicle ?? (vehicles.isNotEmpty ? vehicles.first : null);

    // التأكد من توفر وثائق السيارة الحالية
    if (currentVehicle != null && _selectedVehicleId != currentVehicle.id) {
      _selectedVehicleId = currentVehicle.id;
    }

    final allDocs = documentsAsync.maybeWhen(
      data: (list) => list,
      orElse: () => <DocumentModel>[],
    );

    // تصفية الوثائق: وثائق السائق (بدون سيارة محددة أو نوعها رخصة قيادة)
    final driverDocs = allDocs
        .where(
          (d) =>
              d.documentType == DocumentType.driverLicense ||
              d.vehicleId == null,
        )
        .toList();

    // وثائق السيارة المحددة
    final vehicleDocs = currentVehicle != null
        ? allDocs
              .where(
                (d) =>
                    d.vehicleId == currentVehicle!.id &&
                    d.documentType != DocumentType.driverLicense,
              )
              .toList()
        : <DocumentModel>[];

    final bool isCompletelyEmpty = driverDocs.isEmpty && vehicleDocs.isEmpty;

    final isPushedRoute = ModalRoute.of(context)?.isFirst == false;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: PopScope(
        canPop: !isPushedRoute,
        onPopInvokedWithResult: (didPop, result) {
          if (didPop) return;
          Navigator.pushNamedAndRemoveUntil(
            context,
            AppRouter.dashboard,
            (route) => false,
          );
        },
        child: Scaffold(
        backgroundColor: const Color(0xFFF4F6F9),
        drawer: const AppDrawer(),
        floatingActionButton: FloatingActionButton.extended(
          heroTag: null,
          onPressed: () =>
              _showAddOrEditDocumentBottomSheet(vehicleId: currentVehicle?.id),
          backgroundColor: const Color(0xFF0D254C),
          icon: const Icon(Icons.add_rounded, color: Colors.white),
          label: const Text(
            'إضافة وثيقة',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
        ),
        body: Column(
          children: [
            // 1. الترويسة العلوية الكحلية مع اختيار السيارة
            _buildTopHeader(context, currentVehicle, vehicles),

            // 2. محتوى الوثائق
            Expanded(
              child: isCompletelyEmpty
                  ? SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      child: _buildEmptyState(currentVehicle),
                    )
                  : SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 16,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // قسم وثائق السائق (يظهر فقط إذا كان يحتوي على وثائق فعلية)
                          if (driverDocs.isNotEmpty) ...[
                            _buildSectionHeader('وثائق السائق'),
                            const SizedBox(height: 10),
                            ...driverDocs.map(
                              (doc) => _buildDriverLicenseCard(doc),
                            ),
                            const SizedBox(height: 20),
                          ],

                          // قسم أوراق السيارة (يظهر فقط إذا كان يحتوي على وثائق فعلية)
                          if (vehicleDocs.isNotEmpty) ...[
                            _buildSectionHeader(
                              'أوراق السيارة (${currentVehicle?.nickname ?? 'المركبة'})',
                            ),
                            const SizedBox(height: 10),
                            ...vehicleDocs.map(
                              (doc) => _buildVehicleDocCard(doc),
                            ),
                            const SizedBox(height: 20),
                          ],

                          const SizedBox(height: 80), // مساحة للأزرار العائمة
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    ),
    );
  }

  // ===========================================================================
  // 1. الترويسة العلوية (Top Header)
  // ===========================================================================
  Widget _buildTopHeader(
    BuildContext context,
    VehicleModel? currentVehicle,
    List<VehicleModel> vehicles,
  ) {
    final topPadding = MediaQuery.of(context).padding.top;
    final manufacturerLogo = currentVehicle != null
        ? ManufacturerConstants.getLogoForManufacturer(
            currentVehicle.manufacturer,
          )
        : null;

    final String carDisplayName = currentVehicle != null
        ? (currentVehicle.nickname.isNotEmpty
              ? currentVehicle.nickname
              : (currentVehicle.model ?? 'السيارة'))
        : 'اختر سيارة';

    final int? carYear = currentVehicle?.year;

    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF092042), Color(0xFF0E2E5B), Color(0xFF133E78)],
        ),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(28),
          bottomRight: Radius.circular(28),
        ),
        boxShadow: [
          BoxShadow(
            color: Color(0x33092042),
            blurRadius: 14,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          SizedBox(height: topPadding + 8),

          // شريط العنوان مع زر الرجوع
          // شريط العنوان مع زر الرجوع
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Stack(
              alignment: Alignment.center,
              children: [
                // زر الرجوع في الجانب الأيمن
                Align(
                  alignment: Alignment.centerRight,
                  child: InkWell(
                    onTap: () => Navigator.of(context).pop(),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.arrow_forward_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                  ),
                ),

                // العنوان في المنتصف
                const Align(
                  alignment: Alignment.center,
                  child: Text(
                    'محفظة الوثائق',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                      letterSpacing: -0.3,
                    ),
                  ),
                ),

                // زر القائمة الجانبية في الجانب الأيسر
                Align(
                  alignment: Alignment.centerLeft,
                  child: Builder(
                    builder: (btnCtx) => InkWell(
                      onTap: () => Scaffold.of(btnCtx).openDrawer(),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.menu_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 30),

          // زر/قائمة اختيار السيارة المنسدلة
          Padding(
            padding: const EdgeInsets.only(bottom: 10, left: 24, right: 24),
            child: Center(
              child: InkWell(
                onTap: () => _showVehicleSelectorSheet(
                  context,
                  vehicles,
                  currentVehicle,
                ),
                borderRadius: BorderRadius.circular(24),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: const Color.fromARGB(255, 225, 225, 225),
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.12),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // سهم النقر المنسدل
                      const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: Color(0xFF475569),
                        size: 20,
                      ),
                      const SizedBox(width: 8),

                      // اسم السيارة
                      Text(
                        carDisplayName,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1E293B),
                        ),
                      ),

                      // موديل السنة
                      if (carYear != null) ...[
                        const SizedBox(width: 6),
                        Text(
                          '$carYear',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF475569),
                          ),
                        ),
                      ],
                      const SizedBox(width: 10),

                      // شعار الشركة المصنعة
                      if (manufacturerLogo != null)
                        SizedBox(
                          width: 30,
                          height: 20,
                          child: Image.asset(
                            manufacturerLogo,
                            fit: BoxFit.contain,
                            errorBuilder: (context, error, stackTrace) =>
                                const Icon(
                                  Icons.directions_car_rounded,
                                  size: 18,
                                  color: AppColors.primary,
                                ),
                          ),
                        )
                      else
                        const Icon(
                          Icons.directions_car_rounded,
                          size: 18,
                          color: AppColors.primary,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 2. بطاقة رخصة القيادة (Driver's License Card)
  // ===========================================================================
  Widget _buildDriverLicenseCard(DocumentModel doc) {
    final formattedDate = DateFormat('yyyy/MM/dd').format(doc.expiryDate);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // الجانب الأيمن (RTL): التفاصيل والبيانات
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // العنوان مع أيقونة الهوية وشارة الحالة
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Icon(
                        Icons.badge_outlined,
                        size: 18,
                        color: Color(0xFF475569),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      doc.title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const Spacer(),
                    // شارة الحالة
                    _buildStatusBadge(
                      text: doc.statusText,
                      textColor: doc.statusColor,
                      bgColor: doc.statusBackgroundColor,
                    ),
                  ],
                ),

                const SizedBox(height: 8),

                // اسم السائق
                Row(
                  children: [
                    const Icon(
                      Icons.person_outline_rounded,
                      size: 15,
                      color: Color(0xFF64748B),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      doc.driverName,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF334155),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 4),

                // تاريخ الانتهاء
                Text(
                  'تاريخ الانتهاء: $formattedDate',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF64748B),
                  ),
                ),

                const SizedBox(height: 4),

                // الأيام المتبقية
                Text(
                  doc.remainingDaysText,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: doc.statusColor,
                  ),
                ),

                const SizedBox(height: 10),

                // أزرار العمليات (عرض، تعديل، وحذف)
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _buildActionButton(
                      label: 'تعديل',
                      icon: Icons.edit_outlined,
                      onTap: () => _showAddOrEditDocumentBottomSheet(doc: doc),
                    ),
                    _buildActionButton(
                      label: 'عرض',
                      icon: Icons.visibility_outlined,
                      onTap: () => _showDocumentPreviewSheet(doc),
                    ),
                    _buildActionButton(
                      label: 'حذف',
                      icon: Icons.delete_outline_rounded,
                      textColor: AppColors.statusDanger,
                      iconColor: AppColors.statusDanger,
                      backgroundColor: const Color(0xFFFEF2F2),
                      borderColor: const Color(0xFFFEE2E2),
                      onTap: () => _confirmDeleteDocument(context, doc),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(width: 14),

          // الجانب الأيسر (RTL): الصورة المصغرة مع أزرار التحكم
          _buildThumbnail(
            doc: doc,
            onCameraTap: () => _pickDocumentImage(doc),
            onEditTap: () => _showAddOrEditDocumentBottomSheet(doc: doc),
            onTap: () => _showDocumentPreviewSheet(doc),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 3. بطاقات أوراق السيارة (Vehicle Documents Cards)
  // ===========================================================================
  Widget _buildVehicleDocCard(DocumentModel doc) {
    final formattedDate = DateFormat('yyyy/MM/dd').format(doc.expiryDate);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // الجانب الأيمن (RTL): المعلومات
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // العنوان وشارة الحالة
                Row(
                  children: [
                    Text(
                      doc.title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const Spacer(),
                    _buildStatusBadge(
                      text: doc.statusText,
                      textColor: doc.statusColor,
                      bgColor: doc.statusBackgroundColor,
                      showWarningIcon: doc.isExpired || doc.isExpiringSoon,
                    ),
                  ],
                ),

                const SizedBox(height: 6),

                // اسم السائق
                Row(
                  children: [
                    const Icon(
                      Icons.person_outline_rounded,
                      size: 14,
                      color: Color(0xFF64748B),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      doc.driverName,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF334155),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 4),

                // اسم الشركة / الجهة إن وجد (مثل شركة التأمين)
                if (doc.issuer != null && doc.issuer!.isNotEmpty) ...[
                  Row(
                    children: [
                      const Icon(
                        Icons.business_rounded,
                        size: 14,
                        color: Color(0xFF64748B),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        doc.issuer!,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF475569),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                ],

                // تاريخ الانتهاء
                Text(
                  'تاريخ الانتهاء: $formattedDate',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF64748B),
                  ),
                ),

                const SizedBox(height: 4),

                // الأيام المتبقية
                Text(
                  doc.remainingDaysText,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: doc.statusColor,
                  ),
                ),

                const SizedBox(height: 10),

                // أزرار العمليات (عرض، تعديل، وحذف)
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _buildActionButton(
                      label: 'تعديل',
                      icon: Icons.edit_outlined,
                      onTap: () => _showAddOrEditDocumentBottomSheet(doc: doc),
                    ),
                    _buildActionButton(
                      label: 'عرض',
                      icon: doc.documentType == DocumentType.insurance
                          ? Icons.open_in_new_rounded
                          : Icons.visibility_outlined,
                      onTap: () => _showDocumentPreviewSheet(doc),
                    ),
                    _buildActionButton(
                      label: 'حذف',
                      icon: Icons.delete_outline_rounded,
                      textColor: AppColors.statusDanger,
                      iconColor: AppColors.statusDanger,
                      backgroundColor: const Color(0xFFFEF2F2),
                      borderColor: const Color(0xFFFEE2E2),
                      onTap: () => _confirmDeleteDocument(context, doc),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(width: 14),

          // الجانب الأيسر (RTL): الصورة المصغرة
          _buildThumbnail(
            doc: doc,
            onCameraTap: () => _pickDocumentImage(doc),
            onEditTap: () => _showAddOrEditDocumentBottomSheet(doc: doc),
            onTap: () => _showDocumentPreviewSheet(doc),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // ودجت الصورة المصغرة (Thumbnail Widget مع معالجة غياب الصورة)
  // ===========================================================================
  Widget _buildThumbnail({
    required DocumentModel doc,
    VoidCallback? onCameraTap,
    VoidCallback? onEditTap,
    VoidCallback? onTap,
  }) {
    final String? resolvedPath = ImagePathHelper.resolveSync(doc.imagePath);
    final bool hasImage =
        resolvedPath != null &&
        File(resolvedPath).existsSync();

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 100,
        height: 78,
        decoration: BoxDecoration(
          color: const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFCBD5E1), width: 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // محتوى الخلفية: الصورة الحقيقية أو أيقونة افتراضية أنيقة
            if (hasImage)
              Image.file(
                File(resolvedPath),
                width: 100,
                height: 78,
                fit: BoxFit.cover,
              )
            else if (doc.documentType == DocumentType.inspection)
              // حالة الفحص الدوري الافتراضية
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: const [
                  Icon(
                    Icons.camera_alt_outlined,
                    color: Color(0xFF94A3B8),
                    size: 24,
                  ),
                  SizedBox(height: 4),
                  Text(
                    'يرجى التحديث',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ],
              )
            else
              // تصميم أنيق مع الأيقونة المناسبة لنوع الوثيقة عند غياب الصورة
              _buildDefaultDocumentPlaceholder(doc.documentType),

            // زر الكاميرا المصغر بالزاوية السفلية لإرفاق أو تغيير الصورة
            Positioned(
              bottom: 4,
              left: 4,
              child: InkWell(
                onTap: onCameraTap,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F2B48).withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Icon(
                    Icons.camera_alt_rounded,
                    color: Colors.white,
                    size: 13,
                  ),
                ),
              ),
            ),

            // زر القلم في الزاوية العلوية
            Positioned(
              top: 4,
              left: 4,
              child: InkWell(
                onTap: onEditTap,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F2B48).withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Icon(
                    Icons.edit_rounded,
                    color: Colors.white,
                    size: 12,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// ودجت أيقونة افتراضية معبرة حسب نوع الوثيقة
  Widget _buildDefaultDocumentPlaceholder(DocumentType type) {
    IconData icon;
    Color accentColor;

    switch (type) {
      case DocumentType.driverLicense:
        icon = Icons.assignment_ind_rounded;
        accentColor = const Color(0xFF1E88E5);
        break;
      case DocumentType.registration:
        icon = Icons.description_rounded;
        accentColor = const Color(0xFF0D47A1);
        break;
      case DocumentType.insurance:
        icon = Icons.verified_user_rounded;
        accentColor = const Color(0xFF10B981);
        break;
      case DocumentType.inspection:
        icon = Icons.fact_check_rounded;
        accentColor = const Color(0xFFF59E0B);
        break;
      case DocumentType.custom:
        icon = Icons.folder_shared_rounded;
        accentColor = const Color(0xFF64748B);
        break;
    }

    return Container(
      color: const Color(0xFFF8FAFC),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: accentColor, size: 24),
            ),
            const SizedBox(height: 3),
            Text(
              type.displayName,
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.bold,
                color: accentColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ===========================================================================
  // ودجتس المساعدة (Helper Widgets)
  // ===========================================================================
  Widget _buildSectionHeader(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.bold,
        color: Color(0xFF0F172A),
      ),
    );
  }

  Widget _buildStatusBadge({
    required String text,
    required Color textColor,
    required Color bgColor,
    bool showWarningIcon = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showWarningIcon) ...[
            Icon(Icons.warning_amber_rounded, size: 13, color: textColor),
            const SizedBox(width: 3),
          ],
          Text(
            text,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButton({
    required String label,
    required IconData icon,
    required VoidCallback onTap,
    Color? textColor,
    Color? iconColor,
    Color? backgroundColor,
    Color? borderColor,
  }) {
    final effectiveTextColor = textColor ?? const Color(0xFF334155);
    final effectiveIconColor = iconColor ?? const Color(0xFF334155);
    final effectiveBgColor = backgroundColor ?? const Color(0xFFF1F5F9);
    final effectiveBorderColor = borderColor ?? const Color(0xFFE2E8F0);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: effectiveBgColor,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: effectiveBorderColor),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: effectiveIconColor),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: effectiveTextColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(VehicleModel? vehicle) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFE2E8F0)),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0F172A).withValues(alpha: 0.04),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: const Icon(
                  Icons.folder_open_rounded,
                  size: 44,
                  color: Color(0xFF94A3B8),
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'لا توجد وثائق مسجلة حتى الآن',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1E293B),
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'انقر على زر (+) بالأسفل لإضافة رخصة قيادة أو أوراق السيارة',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: Color(0xFF64748B),
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: () =>
                    _showAddOrEditDocumentBottomSheet(vehicleId: vehicle?.id),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('إضافة وثيقة جديدة'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0D254C),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // 4. العمليات التفاعلية (Sheets & Dialogs)
  // ===========================================================================

  /// تأكيد وحذف الوثيقة باحترافية وأمان مع إشعار نجاح
  void _confirmDeleteDocument(BuildContext context, DocumentModel doc) {
    showDialog(
      context: context,
      builder: (dialogCtx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: const BoxDecoration(
                  color: Color(0xFFFEE2E2),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.delete_forever_rounded,
                  color: AppColors.statusDanger,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              const Text(
                'تأكيد حذف الوثيقة',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                  color: Color(0xFF0F172A),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'هل أنت متأكد من رغبتك في حذف وثيقة "${doc.title}" نهائياً؟',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF334155),
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'سيتم مسح بيانات الوثيقة وصورتها المرفقة من النظام ولا يمكن التراجع عن هذا الإجراء.',
                style: TextStyle(
                  fontSize: 12,
                  color: Color(0xFF64748B),
                  height: 1.4,
                ),
              ),
            ],
          ),
          actionsPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 12,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text(
                'إلغاء',
                style: TextStyle(
                  color: Color(0xFF64748B),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            ElevatedButton.icon(
              onPressed: () async {
                Navigator.pop(dialogCtx);
                await ref
                    .read(documentsProvider.notifier)
                    .deleteDocument(doc.id);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Row(
                        children: [
                          const Icon(
                            Icons.check_circle_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'تم حذف وثيقة "${doc.title}" بنجاح',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      backgroundColor: const Color(0xFF0F172A),
                      behavior: SnackBarBehavior.floating,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  );
                }
              },
              icon: const Icon(
                Icons.delete_outline_rounded,
                color: Colors.white,
                size: 18,
              ),
              label: const Text(
                'تأكيد الحذف',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.statusDanger,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// نافذة اختيار السيارة
  void _showVehicleSelectorSheet(
    BuildContext context,
    List<VehicleModel> vehicles,
    VehicleModel? currentVehicle,
  ) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'اختر السيارة لعرض وثائقها',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (vehicles.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('لا توجد سيارات مسجلة'),
                    )
                  else
                    ...vehicles.map((v) {
                      final isSelected = v.id == currentVehicle?.id;
                      final logo = ManufacturerConstants.getLogoForManufacturer(
                        v.manufacturer,
                      );
                      return ListTile(
                        leading: logo != null
                            ? SizedBox(
                                width: 32,
                                height: 26,
                                child: Image.asset(logo, fit: BoxFit.contain),
                              )
                            : const Icon(
                                Icons.directions_car_rounded,
                                color: AppColors.primary,
                              ),
                        title: Text(
                          [
                            v.nickname.isNotEmpty
                                ? v.nickname
                                : (v.model ?? 'المركبة'),
                            if (v.year != null) '${v.year}',
                          ].join('  '),
                          style: TextStyle(
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.w500,
                            color: isSelected
                                ? AppColors.primary
                                : const Color(0xFF1E293B),
                          ),
                        ),
                        subtitle: (v.manufacturer != null || v.model != null)
                            ? Text(
                                [
                                  if (v.manufacturer != null) v.manufacturer,
                                  if (v.model != null && v.model != v.nickname)
                                    v.model,
                                ].join(' - '),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF64748B),
                                ),
                              )
                            : null,
                        trailing: isSelected
                            ? const Icon(
                                Icons.check_circle_rounded,
                                color: AppColors.primary,
                              )
                            : null,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        tileColor: isSelected
                            ? AppColors.primaryLight.withValues(alpha: 0.5)
                            : null,
                        onTap: () {
                          setState(() {
                            _selectedVehicleId = v.id;
                          });
                          Navigator.pop(ctx);
                        },
                      );
                    }),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// نافذة معاينة الوثيقة (عرض)
  void _showDocumentPreviewSheet(DocumentModel doc) {
    final formattedExpiry = DateFormat('yyyy/MM/dd').format(doc.expiryDate);
    final formattedIssue = doc.issueDate != null
        ? DateFormat('yyyy/MM/dd').format(doc.issueDate!)
        : null;

    final String? resolvedPath = ImagePathHelper.resolveSync(doc.imagePath);
    final bool hasImage =
        resolvedPath != null &&
        File(resolvedPath).existsSync();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // شريط العنوان
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      doc.title,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    _buildStatusBadge(
                      text: doc.statusText,
                      textColor: doc.statusColor,
                      bgColor: doc.statusBackgroundColor,
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // صورة الوثيقة الكبيرة أو الأيقونة الافتراضية
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    height: 200,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      border: Border.all(color: const Color(0xFFCBD5E1)),
                    ),
                    child: hasImage
                        ? Image.file(File(resolvedPath), fit: BoxFit.contain)
                        : Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                _buildDefaultDocumentPlaceholder(
                                  doc.documentType,
                                ),
                                const SizedBox(height: 8),
                                const Text(
                                  'لم يتم إرفاق صورة أصلية (اختياري)',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                ElevatedButton.icon(
                                  onPressed: () {
                                    Navigator.pop(ctx);
                                    _pickDocumentImage(doc);
                                  },
                                  icon: const Icon(
                                    Icons.camera_alt_rounded,
                                    size: 16,
                                  ),
                                  label: const Text('إرفاق صورة الآن'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF0D254C),
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                  ),
                ),

                const SizedBox(height: 16),

                // تفاصيل الوثيقة
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'اسم السائق:',
                            style: TextStyle(color: Color(0xFF64748B)),
                          ),
                          Text(
                            doc.driverName,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                        ],
                      ),
                      if (doc.issuer != null && doc.issuer!.isNotEmpty) ...[
                        const Divider(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'الجهة المصدرة / الشركة:',
                              style: TextStyle(color: Color(0xFF64748B)),
                            ),
                            Text(
                              doc.issuer!,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (formattedIssue != null) ...[
                        const Divider(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'تاريخ الإصدار:',
                              style: TextStyle(color: Color(0xFF64748B)),
                            ),
                            Text(
                              formattedIssue,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ],
                      const Divider(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'تاريخ الانتهاء:',
                            style: TextStyle(color: Color(0xFF64748B)),
                          ),
                          Text(
                            formattedExpiry,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      const Divider(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'المدة المتبقية:',
                            style: TextStyle(color: Color(0xFF64748B)),
                          ),
                          Text(
                            doc.remainingDaysText,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: doc.statusColor,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                // أزرار سريعة
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _pickDocumentImage(doc);
                        },
                        icon: const Icon(Icons.camera_alt_outlined),
                        label: const Text('تحديث الصورة'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _showAddOrEditDocumentBottomSheet(doc: doc);
                        },
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('تعديل البيانات'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _confirmDeleteDocument(context, doc);
                  },
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: AppColors.statusDanger,
                    size: 18,
                  ),
                  label: const Text(
                    'حذف هذه الوثيقة',
                    style: TextStyle(
                      color: AppColors.statusDanger,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFFFCA5A5)),
                    backgroundColor: const Color(0xFFFEF2F2),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        );
      },
    );
  }

  // ===========================================================================
  // 5. نافذة إضافة وتعديل الوثيقة الذكية (BottomSheet)
  // ===========================================================================
  void _showAddOrEditDocumentBottomSheet({
    DocumentModel? doc,
    String? vehicleId,
  }) {
    final isEditing = doc != null;
    DocumentType selectedType = doc?.documentType ?? DocumentType.driverLicense;
    final customTitleCtrl = TextEditingController(text: doc?.customTitle ?? '');
    final driverNameCtrl = TextEditingController(text: doc?.driverName ?? '');
    final issuerCtrl = TextEditingController(text: doc?.issuer ?? '');

    DateTime? issueDate = doc?.issueDate;
    DateTime expiryDate =
        doc?.expiryDate ?? DateTime.now().add(const Duration(days: 365));
    String? pickedImagePath = doc?.imagePath;

    final formKey = GlobalKey<FormState>();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            // جلب أسماء السائقين المسجلة مسبقاً للاقتراح الذكي
            final savedNamesAsync = ref.watch(savedDriverNamesProvider);
            final savedNames = savedNamesAsync.maybeWhen(
              data: (names) => names,
              orElse: () => <String>[],
            );

            final formattedExpiry = DateFormat('yyyy/MM/dd').format(expiryDate);
            final formattedIssue = issueDate != null
                ? DateFormat('yyyy/MM/dd').format(issueDate!)
                : 'غير محدد (اختياري)';

            return Directionality(
              textDirection: TextDirection.rtl,
              child: Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
                  top: 20,
                  left: 20,
                  right: 20,
                ),
                child: Form(
                  key: formKey,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // عنوان النافذة
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              isEditing
                                  ? 'تعديل ${doc.title}'
                                  : 'إضافة وثيقة جديدة',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                            if (isEditing)
                              IconButton(
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  color: AppColors.statusDanger,
                                ),
                                tooltip: 'حذف الوثيقة',
                                onPressed: () {
                                  Navigator.pop(ctx);
                                  _confirmDeleteDocument(context, doc);
                                },
                              ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // 1. نوع الوثيقة (قائمة منسدلة ديناميكية)
                        DropdownButtonFormField<DocumentType>(
                          initialValue: selectedType,
                          decoration: InputDecoration(
                            labelText: 'نوع الوثيقة *',
                            prefixIcon: const Icon(Icons.category_outlined),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: DocumentType.driverLicense,
                              child: Text('رخصة قيادة'),
                            ),
                            DropdownMenuItem(
                              value: DocumentType.registration,
                              child: Text('استمارة السيارة'),
                            ),
                            DropdownMenuItem(
                              value: DocumentType.insurance,
                              child: Text('تأمين المركبة'),
                            ),
                            DropdownMenuItem(
                              value: DocumentType.inspection,
                              child: Text('الفحص الدوري'),
                            ),
                            DropdownMenuItem(
                              value: DocumentType.custom,
                              child: Text('أخرى'),
                            ),
                          ],
                          onChanged: (val) {
                            if (val != null) {
                              setModalState(() {
                                selectedType = val;
                              });
                            }
                          },
                        ),
                        const SizedBox(height: 12),

                        // شرط ديناميكي: إذا اختار "أخرى" يظهر حقل اسم الوثيقة المطلوب
                        if (selectedType == DocumentType.custom) ...[
                          TextFormField(
                            controller: customTitleCtrl,
                            decoration: InputDecoration(
                              labelText:
                                  'اسم الوثيقة (مثل: تفويض قيادة، كرت تشغيل) *',
                              prefixIcon: const Icon(Icons.edit_note_rounded),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            validator: (val) {
                              if (selectedType == DocumentType.custom &&
                                  (val == null || val.trim().isEmpty)) {
                                return 'يرجى إدخال اسم الوثيقة المخصصة';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 12),
                        ],

                        // 2. نظام الاقتراح الذكي لاسم السائق
                        TextFormField(
                          controller: driverNameCtrl,
                          decoration: InputDecoration(
                            labelText: 'اسم السائق كما في الرخصة *',
                            prefixIcon: const Icon(
                              Icons.person_outline_rounded,
                            ),
                            suffixIcon: driverNameCtrl.text.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear, size: 18),
                                    onPressed: () {
                                      setModalState(() {
                                        driverNameCtrl.clear();
                                      });
                                    },
                                  )
                                : null,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          validator: (val) {
                            if (val == null || val.trim().isEmpty) {
                              return 'اسم السائق إلزامي ولا يمكن تركه فارغاً';
                            }
                            return null;
                          },
                          onChanged: (_) => setModalState(() {}),
                        ),

                        // شريط الاقتراحات السريعة لأسماء السائقين السابقة
                        if (savedNames.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'سائقون سابقون (انقر للاختيار السريع):',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: Row(
                                    children: savedNames.map((name) {
                                      final isSelected =
                                          driverNameCtrl.text.trim() == name;
                                      return Padding(
                                        padding: const EdgeInsets.only(left: 6),
                                        child: ActionChip(
                                          avatar: Icon(
                                            Icons.person_rounded,
                                            size: 14,
                                            color: isSelected
                                                ? Colors.white
                                                : AppColors.primary,
                                          ),
                                          label: Text(
                                            name,
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: isSelected
                                                  ? Colors.white
                                                  : const Color(0xFF1E293B),
                                              fontWeight: isSelected
                                                  ? FontWeight.bold
                                                  : FontWeight.normal,
                                            ),
                                          ),
                                          backgroundColor: isSelected
                                              ? AppColors.primary
                                              : const Color(0xFFF1F5F9),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              16,
                                            ),
                                            side: BorderSide(
                                              color: isSelected
                                                  ? AppColors.primary
                                                  : const Color(0xFFCBD5E1),
                                            ),
                                          ),
                                          onPressed: () {
                                            setModalState(() {
                                              driverNameCtrl.text = name;
                                            });
                                          },
                                        ),
                                      );
                                    }).toList(),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),

                        // 3. الجهة المصدرة / شركة التأمين (اختياري)
                        TextFormField(
                          controller: issuerCtrl,
                          decoration: InputDecoration(
                            labelText: selectedType == DocumentType.insurance
                                ? 'شركة التأمين (اختياري)'
                                : 'الجهة المصدرة (اختياري)',
                            prefixIcon: const Icon(Icons.business_outlined),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),

                        // 4. تاريخ الإصدار (حقل اختياري تماماً)
                        InkWell(
                          onTap: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: issueDate ?? DateTime.now(),
                              firstDate: DateTime(2000),
                              lastDate: DateTime.now(),
                            );
                            if (picked != null) {
                              setModalState(() {
                                issueDate = picked;
                              });
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: const Color(0xFFCBD5E1),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.calendar_month_outlined,
                                      size: 18,
                                      color: Color(0xFF64748B),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      'تاريخ الإصدار (اختياري): $formattedIssue',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: Color(0xFF475569),
                                      ),
                                    ),
                                  ],
                                ),
                                if (issueDate != null)
                                  InkWell(
                                    onTap: () {
                                      setModalState(() {
                                        issueDate = null;
                                      });
                                    },
                                    child: const Icon(
                                      Icons.close_rounded,
                                      size: 18,
                                      color: Color(0xFF94A3B8),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),

                        // 5. تاريخ الانتهاء (حقل إلزامي)
                        InkWell(
                          onTap: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: expiryDate,
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2045),
                            );
                            if (picked != null) {
                              setModalState(() {
                                expiryDate = picked;
                              });
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 13,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppColors.primary.withValues(alpha: 0.6),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.event_available_rounded,
                                      size: 18,
                                      color: AppColors.primary,
                                    ),
                                    const SizedBox(width: 8),
                                    const Text(
                                      'تاريخ الانتهاء *:',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF0F172A),
                                      ),
                                    ),
                                  ],
                                ),
                                Row(
                                  children: [
                                    Text(
                                      formattedExpiry,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    const Icon(
                                      Icons.calendar_today_rounded,
                                      size: 16,
                                      color: AppColors.primary,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),

                        // 6. صورة الوثيقة (اختيارية تماماً)
                        OutlinedButton.icon(
                          onPressed: () async {
                            final xfile = await _picker.pickImage(
                              source: ImageSource.gallery,
                              imageQuality: 85,
                            );
                            if (xfile != null) {
                              setModalState(() {
                                pickedImagePath = xfile.path;
                              });
                            }
                          },
                          icon: Icon(
                            pickedImagePath != null
                                ? Icons.check_circle_rounded
                                : Icons.add_a_photo_outlined,
                            color: pickedImagePath != null
                                ? AppColors.statusGood
                                : AppColors.primary,
                          ),
                          label: Text(
                            pickedImagePath != null
                                ? 'تم اختيار صورة للوثيقة (انقر للتغيير)'
                                : 'إرفاق صورة الوثيقة (اختياري)',
                          ),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),

                        if (pickedImagePath != null) ...[
                          const SizedBox(height: 6),
                          Center(
                            child: TextButton.icon(
                              onPressed: () {
                                setModalState(() {
                                  pickedImagePath = null;
                                });
                              },
                              icon: const Icon(
                                Icons.delete_outline,
                                size: 16,
                                color: AppColors.statusDanger,
                              ),
                              label: const Text(
                                'إزالة الصورة المرفقة',
                                style: TextStyle(
                                  color: AppColors.statusDanger,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ),
                        ],

                        const SizedBox(height: 20),

                        // 7. زر حفظ أو إضافة الوثيقة
                        ElevatedButton(
                          onPressed: () async {
                            if (!formKey.currentState!.validate()) {
                              return;
                            }

                            final now = DateTime.now();
                            if (isEditing) {
                              final updated = doc.copyWith(
                                documentType: selectedType,
                                customTitle: selectedType == DocumentType.custom
                                    ? customTitleCtrl.text.trim()
                                    : null,
                                driverName: driverNameCtrl.text.trim(),
                                issueDate: issueDate,
                                clearIssueDate: issueDate == null,
                                expiryDate: expiryDate,
                                imagePath: pickedImagePath,
                                clearImagePath: pickedImagePath == null,
                                issuer: issuerCtrl.text.trim().isNotEmpty
                                    ? issuerCtrl.text.trim()
                                    : null,
                                updatedAt: now,
                              );
                              await ref
                                  .read(documentsProvider.notifier)
                                  .updateDocument(updated);
                            } else {
                              final newDoc = DocumentModel(
                                id: 'doc_${now.millisecondsSinceEpoch}',
                                vehicleId:
                                    selectedType == DocumentType.driverLicense
                                    ? null
                                    : (vehicleId ?? _selectedVehicleId),
                                documentType: selectedType,
                                customTitle: selectedType == DocumentType.custom
                                    ? customTitleCtrl.text.trim()
                                    : null,
                                driverName: driverNameCtrl.text.trim(),
                                issueDate: issueDate,
                                expiryDate: expiryDate,
                                imagePath: pickedImagePath,
                                issuer: issuerCtrl.text.trim().isNotEmpty
                                    ? issuerCtrl.text.trim()
                                    : null,
                                createdAt: now,
                                updatedAt: now,
                              );
                              await ref
                                  .read(documentsProvider.notifier)
                                  .addDocument(newDoc);
                            }

                            if (!ctx.mounted) return;
                            Navigator.pop(ctx);
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  isEditing
                                      ? 'تم تحديث الوثيقة بنجاح'
                                      : 'تمت إضافة الوثيقة إلى المحفظة بنجاح',
                                ),
                              ),
                            );
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0D254C),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Text(
                            isEditing ? 'حفظ التعديلات' : 'إضافة الوثيقة',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  /// التقاط صورة للوثيقة بالكاميرا أو المعرض
  Future<void> _pickDocumentImage(DocumentModel doc) async {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'تحديث صورة ${doc.title}',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ListTile(
                    leading: const Icon(
                      Icons.camera_alt_rounded,
                      color: AppColors.primary,
                    ),
                    title: const Text('التقاط عبر الكاميرا'),
                    onTap: () async {
                      Navigator.pop(ctx);
                      final xfile = await _picker.pickImage(
                        source: ImageSource.camera,
                        imageQuality: 85,
                      );
                      if (xfile != null) {
                        final updated = doc.copyWith(imagePath: xfile.path);
                        await ref
                            .read(documentsProvider.notifier)
                            .updateDocument(updated);
                      }
                    },
                  ),
                  ListTile(
                    leading: const Icon(
                      Icons.photo_library_rounded,
                      color: AppColors.primary,
                    ),
                    title: const Text('اختيار من المعرض'),
                    onTap: () async {
                      Navigator.pop(ctx);
                      final xfile = await _picker.pickImage(
                        source: ImageSource.gallery,
                        imageQuality: 85,
                      );
                      if (xfile != null) {
                        final updated = doc.copyWith(imagePath: xfile.path);
                        await ref
                            .read(documentsProvider.notifier)
                            .updateDocument(updated);
                      }
                    },
                  ),
                  if (doc.imagePath != null && doc.imagePath!.isNotEmpty)
                    ListTile(
                      leading: const Icon(
                        Icons.delete_outline,
                        color: AppColors.statusDanger,
                      ),
                      title: const Text('حذف الصورة الحالية'),
                      onTap: () async {
                        Navigator.pop(ctx);
                        final updated = doc.copyWith(clearImagePath: true);
                        await ref
                            .read(documentsProvider.notifier)
                            .updateDocument(updated);
                      },
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
