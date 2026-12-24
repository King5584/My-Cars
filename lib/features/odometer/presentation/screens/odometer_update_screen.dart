import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/constants/manufacturer_constants.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../../../data/models/odometer_reading_model.dart';
import '../../../../data/models/vehicle_model.dart';
import '../../../../shared/widgets/app_top_feedback.dart';
import '../../../vehicles/presentation/controllers/vehicle_controller.dart';
import '../controllers/odometer_controller.dart';

/// شاشة مراقبة العداد وتحديثه (SCR-06)
/// مطابقة للشاشة السادسة في المعرض الهندسي مع ترويسة كحلية متداخلة
class OdometerUpdateScreen extends ConsumerStatefulWidget {
  final VehicleModel? vehicle;

  const OdometerUpdateScreen({super.key, this.vehicle});

  @override
  ConsumerState<OdometerUpdateScreen> createState() =>
      _OdometerUpdateScreenState();
}

class _OdometerUpdateScreenState extends ConsumerState<OdometerUpdateScreen> {
  final _inputController = TextEditingController();
  String? _selectedVehicleId;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    if (widget.vehicle != null) {
      _selectedVehicleId = widget.vehicle!.id;
    }
  }

  @override
  void dispose() {
    _inputController.dispose();
    super.dispose();
  }

  /// نموذج تصحيح قراءة عداد محددة
  void _showCorrectionFormModal(
    BuildContext context,
    String vehicleId,
    OdometerReadingModel originalReading,
  ) {
    final newOdoController = TextEditingController();
    bool allowOutOfOrder = false;
    String? inlineError;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (modalCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final formattedOld = originalReading.readingKm
                .toString()
                .replaceAllMapped(
                  RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
                  (m) => '${m[1]},',
                );

            return Directionality(
              textDirection: TextDirection.rtl,
              child: Padding(
                padding: EdgeInsets.only(
                  left: 20,
                  right: 20,
                  top: 24,
                  bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'تصحيح قراءة سابقة',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => Navigator.pop(modalCtx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.borderLight),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'القراءة المسجلة: $formattedOld كم',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'تاريخ القراءة الأصلية: ${AppDateFormatter.format(originalReading.readingDate)}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: newOdoController,
                      autofocus: false,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'القراءة الصحيحة (كم) *',
                        hintText: 'مثال: 343600',
                        prefixIcon: Icon(
                          Icons.speed_rounded,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: allowOutOfOrder,
                      onChanged: (val) {
                        setModalState(() {
                          allowOutOfOrder = val ?? false;
                          inlineError = null;
                        });
                      },
                      title: const Text(
                        'تجاوز التحقق من التسلسل الزمني',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                      ),
                      subtitle: const Text(
                        'فعّله فقط في حال استبدال العداد أو إعادة ضبطه',
                        style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                      ),
                    ),
                    if (inlineError != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        inlineError!,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.statusDanger,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () async {
                        final raw = newOdoController.text.trim();
                        final newKm = int.tryParse(raw);
                        if (newKm == null || newKm < 0) {
                          setModalState(() {
                            inlineError = 'يرجى إدخال قراءة صحيحة غير سالبة.';
                          });
                          return;
                        }

                        final res = await ref
                            .read(odometerNotifierProvider)
                            .correctReading(
                              originalReadingId: originalReading.id,
                              vehicleId: vehicleId,
                              newReadingKm: newKm,
                              reason: null,
                              allowOutOfOrder: allowOutOfOrder,
                            );

                        if (!res.success) {
                          setModalState(() {
                            inlineError = res.errorMessage ?? 'تعذر حفظ التصحيح.';
                          });
                          return;
                        }

                        if (!modalCtx.mounted || !context.mounted) return;
                        Navigator.pop(modalCtx);
                        AppTopFeedback.showSuccess(
                          context,
                          'تم تصحيح القراءة وتحديث البيانات المرتبطة بنجاح',
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        minimumSize: const Size.fromHeight(50),
                      ),
                      child: const Text(
                        'حفظ التصحيح',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  /// نافذة منبثقة أو ورقة سفلية لإدخال القراءة الجديدة
  void _showAddReadingModal(
    BuildContext context,
    int currentOdo,
    String vehicleId,
  ) {
    _inputController.clear();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (modalCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Directionality(
              textDirection: TextDirection.rtl,
              child: Padding(
                padding: EdgeInsets.only(
                  left: 20,
                  right: 20,
                  top: 24,
                  bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'تسجيل قراءة عداد جديدة',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => Navigator.pop(modalCtx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'آخر قراءة مسجلة: $currentOdo كم',
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 16),

                    // حقل إدخال القراءة
                    TextField(
                      controller: _inputController,
                      autofocus: false,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                      decoration: InputDecoration(
                        labelText: 'القراءة الجديدة (كم) *',
                        hintText: 'مثال: ${currentOdo + 350}',
                        prefixIcon: const Icon(
                          Icons.speed_rounded,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // زر حفظ القراءة
                    ElevatedButton(
                      onPressed: () async {
                        final text = _inputController.text.trim();
                        if (text.isEmpty) {
                          AppTopFeedback.showWarning(
                            context,
                            'يرجى إدخال قراءة العداد',
                          );
                          return;
                        }

                        final newOdo = int.tryParse(text);
                        if (newOdo == null || newOdo < 0) {
                          AppTopFeedback.showWarning(
                            context,
                            'يرجى إدخال رقم صحيح غير سالب',
                          );
                          return;
                        }

                        // التحقق: القراءة الجديدة يجب أن تكون أكبر من أو تساوي القراءة الحالية
                        if (newOdo < currentOdo) {
                          AppTopFeedback.showError(
                            context,
                            'القراءة الجديدة أقل من الحالية، استخدم زر "تصحيح القراءة السابقة" لتعديل آخر قراءة.',
                          );
                          return;
                        }

                        Navigator.pop(modalCtx);
                        setState(() => _isLoading = true);

                        final success = await ref
                            .read(odometerNotifierProvider)
                            .addReading(
                              vehicleId: vehicleId,
                              readingKm: newOdo,
                              readingDate: DateTime.now(),
                            );

                        if (!mounted) return;
                        setState(() => _isLoading = false);

                        if (success) {
                          AppTopFeedback.showSuccess(
                            this.context,
                            'تم تحديث قراءة العداد بنجاح',
                          );
                        } else {
                          AppTopFeedback.showError(
                            this.context,
                            'تعذر تحديث قراءة العداد',
                          );
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        minimumSize: const Size.fromHeight(52),
                      ),
                      child: const Text(
                        'حفظ القراءة',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeVehicle = ref.watch(activeVehicleProvider);
    final vehiclesAsync = ref.watch(vehiclesNotifierProvider);
    final vehicles = vehiclesAsync.maybeWhen(
      data: (list) => list,
      orElse: () => <VehicleModel>[],
    );

    VehicleModel? currentVehicle;
    if (_selectedVehicleId != null) {
      final matches = vehicles.where((v) => v.id == _selectedVehicleId);
      if (matches.isNotEmpty) {
        currentVehicle = matches.first;
      }
    }
    currentVehicle ??=
        widget.vehicle ?? activeVehicle ?? (vehicles.isNotEmpty ? vehicles.first : null);

    if (currentVehicle != null && _selectedVehicleId != currentVehicle.id) {
      _selectedVehicleId = currentVehicle.id;
    }

    if (currentVehicle == null) {
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(title: const Text('العداد')),
          body: const Center(child: Text('يرجى اختيار أو إضافة سيارة أولاً')),
        ),
      );
    }

    final latestReadingAsync = ref.watch(
      latestOdometerReadingProvider(currentVehicle.id),
    );
    final historyAsync = ref.watch(
      vehicleOdometerReadingsProvider(currentVehicle.id),
    );

    final currentOdometer = latestReadingAsync.maybeWhen(
      data: (r) => r?.readingKm ?? 48750,
      orElse: () => 48750,
    );

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.scaffoldBackground,
        body: Column(
          children: [
            // 1. الترويسة العلوية الكحلية مع زر اختيار السيارة التفاعلي المطابق للوثائق
            _buildTopHeader(context, currentVehicle, vehicles),

            // 2. باقي محتوى الشاشة
            Expanded(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 16,
                ),
                child: Column(
                  children: [
                    // بطاقة القراءة الحالية الكبيرة مع زر التحديث
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 24,
                      ),
                      decoration: BoxDecoration(
        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.border),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.shadow,
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          // رقم العداد الكبير البارز
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(
                                currentOdometer.toString().replaceAllMapped(
                                  RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
                                  (m) => '${m[1]},',
                                ),
                                style: const TextStyle(
                                  fontSize: 36,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Text(
                                'كم',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'القراءة الحالية للعداد',
                            style: TextStyle(
                              fontSize: 13,
                              color: AppColors.textSecondary,
                            ),
                          ),

                          const SizedBox(height: 20),

                          // زر تحديث القراءة
                          SizedBox(
                            width: double.infinity,
                            height: 50,
                            child: ElevatedButton.icon(
                              onPressed: _isLoading
                                  ? null
                                  : () => _showAddReadingModal(
                                      context,
                                      currentOdometer,
                                      currentVehicle!.id,
                                    ),
                              icon: const Icon(
                                Icons.sync_rounded,
                                color: Colors.white,
                                size: 22,
                              ),
                              label: const Text(
                                'تحديث القراءة',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          // زر تصحيح آخر قراءة سابقة فقط (للحفاظ على سلامة السجل التاريخي)
                          SizedBox(
                            width: double.infinity,
                            height: 46,
                            child: OutlinedButton.icon(
                              onPressed: _isLoading
                                  ? null
                                  : () {
                                      final readings = historyAsync.value ?? [];
                                      if (readings.isEmpty) {
                                        AppTopFeedback.showInfo(
                                          context,
                                          'لا توجد قراءة سابقة لتصحيحها',
                                        );
                                        return;
                                      }
                                      _showCorrectionFormModal(
                                        context,
                                        currentVehicle!.id,
                                        readings.first,
                                      );
                                    },
                              icon: const Icon(
                                Icons.edit_note_rounded,
                                color: AppColors.primary,
                                size: 22,
                              ),
                              label: const Text(
                                'تصحيح القراءة السابقة',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primary,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                side: const BorderSide(color: AppColors.primary),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 20),

                    // سجل قراءات العداد السابقة
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.border),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.shadow,
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'سجل قراءات العداد',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Divider(
                            height: 1,
                            color: AppColors.borderLight,
                          ),
                          const SizedBox(height: 8),

                          historyAsync.when(
                            loading: () => const Center(
                              child: Padding(
                                padding: EdgeInsets.all(20.0),
                                child: CircularProgressIndicator(),
                              ),
                            ),
                            error: (err, stack) =>
                                const Center(child: Text('تعذر تحميل السجل')),
                            data: (readings) {
                              if (readings.isEmpty) {
                                return const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 24),
                                  child: Center(
                                    child: Text(
                                      'لا توجد قراءات مسجلة بعد',
                                      style: TextStyle(
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ),
                                );
                              }

                              return ListView.separated(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: readings.length,
                                separatorBuilder: (sepCtx, sepIdx) =>
                                    const Divider(
                                      height: 16,
                                      color: AppColors.borderLight,
                                    ),
                                itemBuilder: (context, index) {
                                  final item = readings[index];
                                  final formattedOdo = item.readingKm
                                      .toString()
                                      .replaceAllMapped(
                                        RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
                                        (m) => '${m[1]},',
                                      );

                                  return Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.all(6),
                                            decoration: BoxDecoration(
                                              color: AppColors.primaryLight,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: const Icon(
                                              Icons.speed_rounded,
                                              size: 16,
                                              color: AppColors.primary,
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Text(
                                            '$formattedOdo كم',
                                            style: const TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ],
                                      ),
                                      Text(
                                        AppDateFormatter.format(
                                          item.readingDate,
                                        ),
                                        style: const TextStyle(
                                          fontSize: 13,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              );
                            },
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ===========================================================================
  // 1. الترويسة العلوية الكحلية مع زر اختيار السيارة المطابق لمحفظة الوثائق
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
        color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.15),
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
                    'العداد',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                      letterSpacing: -0.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 30),

          // زر/قائمة اختيار السيارة المنسدلة
          Padding(
            padding: const EdgeInsets.only(bottom: 14, left: 24, right: 24),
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

  /// نافذة سفلية تفاعلية لاختيار السيارة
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
                    'اختر السيارة لعرض وتحديث العداد',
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
                          ref.read(activeVehicleIdProvider.notifier).set(v.id);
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
}
