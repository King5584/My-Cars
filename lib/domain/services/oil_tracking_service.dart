import '../../data/models/maintenance_record_model.dart';

/// حالة زيت المحرك وفق القسم 8.5 من الوثيقة الهندسية
enum OilStatus {
  good, // جيد (المسافة المتبقية وفيرة)
  nearDue, // اقترب موعد التغيير (وصل الاستهلاك للحد التحذيري)
  due, // حان موعد التغيير (وصلت القراءة للهدف)
  overdue, // متجاوز الموعد (قطعت مسافة زائدة عن المحدد)
  insufficientData, // لا توجد بيانات كافية
}

/// نتيجة حساب حالة وممشى الزيت
class OilTrackingResult {
  final int? currentOdometerKm;
  final int? lastOilChangeOdometerKm;
  final DateTime? lastOilChangeDate;
  final int? oilIntervalKm;
  final int consumedDistanceKm;
  final int targetNextOdometerKm;
  final int remainingDistanceKm;
  final int overdueDistanceKm;
  final double consumptionPercentage;
  final OilStatus status;
  final String statusLabel;

  /// البُعد الزمني الاختياري (Time-Based Tracking)
  final int? daysElapsed;
  final DateTime? estimatedNextDate;
  final int? daysRemainingTime;

  const OilTrackingResult({
    required this.currentOdometerKm,
    required this.lastOilChangeOdometerKm,
    this.lastOilChangeDate,
    required this.oilIntervalKm,
    required this.consumedDistanceKm,
    required this.targetNextOdometerKm,
    required this.remainingDistanceKm,
    required this.overdueDistanceKm,
    required this.consumptionPercentage,
    required this.status,
    required this.statusLabel,
    this.daysElapsed,
    this.estimatedNextDate,
    this.daysRemainingTime,
  });

  /// عدد الأيام التي مضت منذ آخر تغيير زيت (للتوافق العكسي)
  int? get daysSinceLastChange => daysElapsed;

  /// نسبة التقدم لشرائط التقدم الأفقية (0.0 إلى 1.0)
  double get progressRatio {
    if (oilIntervalKm == null || oilIntervalKm! <= 0) return 0.0;
    return (consumptionPercentage / 100.0).clamp(0.0, 1.0);
  }

  factory OilTrackingResult.insufficient() {
    return const OilTrackingResult(
      currentOdometerKm: null,
      lastOilChangeOdometerKm: null,
      lastOilChangeDate: null,
      oilIntervalKm: null,
      consumedDistanceKm: 0,
      targetNextOdometerKm: 0,
      remainingDistanceKm: 0,
      overdueDistanceKm: 0,
      consumptionPercentage: 0.0,
      status: OilStatus.insufficientData,
      statusLabel: 'لا توجد بيانات كافية',
      daysElapsed: null,
      estimatedNextDate: null,
      daysRemainingTime: null,
    );
  }
}

/// خدمة حسابات ومتابعة زيت المحرك طبقاً لمعادلات القسم 8.3
class OilTrackingService {
  OilTrackingService._();

  static const List<int> mileageAlertLevels = [25, 50, 80, 90, 100];

  /// Highest milestone reached, or null while below the first alert.
  static int? highestReachedMileageAlert(double percentage) {
    int? highest;
    for (final level in mileageAlertLevels) {
      if (percentage >= level) highest = level;
    }
    return highest;
  }

  /// Calendar month anniversary with end-of-month clamping (Jan 31 -> Feb 28/29).
  static DateTime monthAnniversary(DateTime date, int months) {
    final monthIndex = date.month - 1 + months;
    final year = date.year + monthIndex ~/ 12;
    final month = monthIndex % 12 + 1;
    final lastDay = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, date.day.clamp(1, lastDay).toInt());
  }

  /// Select the latest oil-change record by service date.
  static MaintenanceRecordModel? findLatestOilChange(
    List<MaintenanceRecordModel> records,
  ) {
    final oilRecords = records.where((r) {
      return r.category == 'oil_change' ||
          r.category == 'تغيير زيت المحرك' ||
          r.title.contains('تغيير زيت');
    }).toList();

    if (oilRecords.isEmpty) return null;

    oilRecords.sort((a, b) {
      final dateComparison = b.serviceDate.compareTo(a.serviceDate);
      if (dateComparison != 0) return dateComparison;
      return b.odometerKm.compareTo(a.odometerKm);
    });

    return oilRecords.first;
  }

  /// حساب حالة ممشى الزيت والبُعد الزمني
  static OilTrackingResult calculate({
    required int? currentOdometer,
    required int? lastOilChangeOdometer,
    DateTime? lastOilChangeDate,
    required int? intervalKm,
    DateTime? currentDate,
  }) {
    if (currentOdometer == null ||
        lastOilChangeOdometer == null ||
        intervalKm == null ||
        intervalKm <= 0) {
      return OilTrackingResult.insufficient();
    }

    // التحقق من التناقض: قراءة العداد الحالية لا يمكن أن تكون أقل من قراءة تغيير الزيت
    if (currentOdometer < lastOilChangeOdometer) {
      return OilTrackingResult.insufficient();
    }

    final int consumed = currentOdometer - lastOilChangeOdometer;
    final int target = lastOilChangeOdometer + intervalKm;
    final int diff = target - currentOdometer;

    final double percentage = ((consumed / intervalKm) * 100).clamp(0.0, 100.0);

    OilStatus status;
    String statusLabel;
    int remaining = 0;
    int overdue = 0;

    if (diff > 0) {
      remaining = diff;
      if (percentage >= 80.0) {
        status = OilStatus.nearDue;
        statusLabel = 'اقترب موعد التغيير';
      } else {
        status = OilStatus.good;
        statusLabel = 'جيد';
      }
    } else if (diff == 0) {
      status = OilStatus.due;
      statusLabel = 'حان موعد التغيير';
    } else {
      overdue = -diff;
      status = OilStatus.overdue;
      statusLabel = 'متجاوز الموعد';
    }

    // حساب البعد الزمني (Time-Based Tracking)
    final now = currentDate ?? DateTime.now();
    final int? daysElapsed = lastOilChangeDate != null
        ? now.difference(lastOilChangeDate).inDays
        : null;
    final DateTime? estimatedNext = lastOilChangeDate?.add(
      const Duration(days: 180),
    );
    final int? daysRemainingTime = estimatedNext?.difference(now).inDays;

    return OilTrackingResult(
      currentOdometerKm: currentOdometer,
      lastOilChangeOdometerKm: lastOilChangeOdometer,
      lastOilChangeDate: lastOilChangeDate,
      oilIntervalKm: intervalKm,
      consumedDistanceKm: consumed,
      targetNextOdometerKm: target,
      remainingDistanceKm: remaining,
      overdueDistanceKm: overdue,
      consumptionPercentage: percentage,
      status: status,
      statusLabel: statusLabel,
      daysElapsed: daysElapsed,
      estimatedNextDate: estimatedNext,
      daysRemainingTime: daysRemainingTime,
    );
  }
}
