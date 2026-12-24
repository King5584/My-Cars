import '../../data/models/maintenance_record_model.dart';
import '../../features/maintenance/domain/models/periodic_maintenance_models.dart';

/// محرك حساب استحقاق وحالات الصيانة الدورية (المسافة / الوقت / أيهما أسبق)
/// مستقل عن محرك الزيت الحالي للحفاظ على سلوك الزيت 100% دون أي مخاطرة.
class PeriodicMaintenanceService {
  PeriodicMaintenanceService._();

  /// إضافة أشهر تقويمية بدقة مع معالجة نهاية الشهر والسنوات الكبيسة
  static DateTime addCalendarMonths(DateTime base, int months) {
    final totalMonths = (base.year * 12 + (base.month - 1)) + months;
    final targetYear = totalMonths ~/ 12;
    final targetMonth = (totalMonths % 12) + 1;
    final lastDayOfTargetMonth = DateTime(targetYear, targetMonth + 1, 0).day;
    final clampedDay = base.day > lastDayOfTargetMonth
        ? lastDayOfTargetMonth
        : base.day;
    return DateTime(
      targetYear,
      targetMonth,
      clampedDay,
      base.hour,
      base.minute,
      base.second,
    );
  }

  /// استخراج أحدث تنفيذ فعلي لنوع صيانة محدد من سجل الصيانة (العمل الرئيسي + الأعمال الإضافية)
  /// يضمن الترتيب الزمني الحقيقي بحيث لا يستبدل إدخال قديم متأخر أحدث تنفيذ فعلي.
  static PeriodicMaintenanceExecution? findLatestExecution({
    required String typeCode,
    required List<MaintenanceRecordModel> records,
  }) {
    PeriodicMaintenanceExecution? latest;

    for (final record in records) {
      bool matched = false;

      // 1. فحص العمل الرئيسي في الزيارة
      final primaryCode = PeriodicMaintenanceCatalog.resolveTypeCode(
        explicitTypeCode: record.periodicTypeCode,
        category: record.category,
        title: record.title,
      );
      if (primaryCode == typeCode) {
        matched = true;
      }

      // 2. فحص الأعمال الإضافية داخل نفس الفاتورة
      if (!matched && record.items.isNotEmpty) {
        for (final item in record.items) {
          final itemCode = PeriodicMaintenanceCatalog.resolveTypeCode(
            extraData: item.extraData,
            category: item.category,
            title: item.title,
          );
          if (itemCode == typeCode) {
            matched = true;
            break;
          }
        }
      }

      if (!matched) continue;

      final candidate = PeriodicMaintenanceExecution(
        recordId: record.id,
        date: record.serviceDate,
        odometerKm: record.odometerKm,
      );

      if (latest == null) {
        latest = candidate;
      } else {
        final isNewerDate = candidate.date.isAfter(latest.date);
        final isSameDayHigherOdo =
            candidate.date.year == latest.date.year &&
            candidate.date.month == latest.date.month &&
            candidate.date.day == latest.date.day &&
            candidate.odometerKm > latest.odometerKm;
        if (isNewerDate || isSameDayHigherOdo) {
          latest = candidate;
        }
      }
    }

    return latest;
  }

  /// تقييم دورة صيانة دورية بناءً على الإعدادات وأحدث تنفيذ وقراءة العداد الحالية والتاريخ
  static PeriodicMaintenanceEvaluation evaluate({
    required VehicleMaintenanceConfigModel config,
    required int? currentOdometerKm,
    required PeriodicMaintenanceExecution? lastExecution,
    DateTime? now,
  }) {
    final currentDate = now ?? DateTime.now();

    // عند عدم وجود تنفيذ سابق: لا نخترع تاريخاً وهمياً ولا نعتبر الصيانة متأخرة
    if (lastExecution == null ||
        config.dueType == MaintenanceDueType.nonPeriodic ||
        !config.hasConfiguredInterval) {
      return PeriodicMaintenanceEvaluation(
        config: config,
        lastExecution: lastExecution,
        currentOdometerKm: currentOdometerKm,
        visualProgress: 0.0,
        rawProgressPercent: 0.0,
        status: PeriodicMaintenanceStatus.noHistory,
      );
    }

    double? mileageRawPct;
    int? nextDueKm;
    int? remainingKm;
    int overdueKm = 0;

    final usesMileage =
        (config.dueType == MaintenanceDueType.mileage ||
            config.dueType == MaintenanceDueType.whicheverFirst) &&
        config.intervalKm != null &&
        config.intervalKm! > 0;

    if (usesMileage) {
      final interval = config.intervalKm!;
      nextDueKm = lastExecution.odometerKm + interval;
      if (currentOdometerKm != null) {
        final driven = currentOdometerKm - lastExecution.odometerKm;
        if (driven <= 0) {
          mileageRawPct = 0.0;
          remainingKm = interval;
          overdueKm = 0;
        } else {
          mileageRawPct = (driven / interval) * 100.0;
          final diff = nextDueKm - currentOdometerKm;
          if (diff >= 0) {
            remainingKm = diff;
            overdueKm = 0;
          } else {
            remainingKm = 0;
            overdueKm = diff.abs();
          }
        }
      } else {
        mileageRawPct = 0.0;
        remainingKm = interval;
      }
    }

    double? timeRawPct;
    DateTime? nextDueDate;
    int? remainingDays;
    int overdueDays = 0;

    final usesTime =
        (config.dueType == MaintenanceDueType.time ||
            config.dueType == MaintenanceDueType.whicheverFirst) &&
        ((config.intervalMonths != null && config.intervalMonths! > 0) ||
            (config.intervalDays != null && config.intervalDays! > 0));

    if (usesTime) {
      if (config.intervalMonths != null && config.intervalMonths! > 0) {
        nextDueDate = addCalendarMonths(
          lastExecution.date,
          config.intervalMonths!,
        );
      } else {
        nextDueDate = lastExecution.date.add(
          Duration(days: config.intervalDays!),
        );
      }

      final baseDay = DateTime(
        lastExecution.date.year,
        lastExecution.date.month,
        lastExecution.date.day,
      );
      final dueDay = DateTime(
        nextDueDate.year,
        nextDueDate.month,
        nextDueDate.day,
      );
      final today = DateTime(
        currentDate.year,
        currentDate.month,
        currentDate.day,
      );

      final totalDays = dueDay.difference(baseDay).inDays;
      final elapsedDays = today.difference(baseDay).inDays;

      if (totalDays <= 0 || elapsedDays <= 0) {
        timeRawPct = 0.0;
        remainingDays = totalDays > 0 ? totalDays : 0;
        overdueDays = 0;
      } else {
        timeRawPct = (elapsedDays / totalDays) * 100.0;
        final diffDays = dueDay.difference(today).inDays;
        if (diffDays >= 0) {
          remainingDays = diffDays;
          overdueDays = 0;
        } else {
          remainingDays = 0;
          overdueDays = diffDays.abs();
        }
      }
    }

    // تحديد النسبة الحاكمة وسبب الاستحقاق
    double effectivePct = 0.0;
    String? dueReason;

    if (mileageRawPct != null && timeRawPct != null) {
      if (mileageRawPct >= timeRawPct) {
        effectivePct = mileageRawPct;
        dueReason = (mileageRawPct == timeRawPct) ? 'المسافة والوقت' : 'المسافة';
      } else {
        effectivePct = timeRawPct;
        dueReason = 'الوقت';
      }
    } else if (mileageRawPct != null) {
      effectivePct = mileageRawPct;
      dueReason = 'المسافة';
    } else if (timeRawPct != null) {
      effectivePct = timeRawPct;
      dueReason = 'الوقت';
    }

    final status = _statusForPercent(
      effectivePct,
      hasOverdue: overdueKm > 0 || overdueDays > 0,
    );

    return PeriodicMaintenanceEvaluation(
      config: config,
      lastExecution: lastExecution,
      currentOdometerKm: currentOdometerKm,
      nextDueKm: nextDueKm,
      nextDueDate: nextDueDate,
      remainingKm: remainingKm,
      overdueKm: overdueKm,
      remainingDays: remainingDays,
      overdueDays: overdueDays,
      visualProgress: (effectivePct / 100.0).clamp(0.0, 1.0),
      rawProgressPercent: effectivePct < 0 ? 0.0 : effectivePct,
      status: status,
      dueReason: dueReason,
    );
  }

  static PeriodicMaintenanceStatus _statusForPercent(
    double pct, {
    required bool hasOverdue,
  }) {
    if (hasOverdue || pct > 100.0) return PeriodicMaintenanceStatus.overdue;
    if (pct >= 100.0) return PeriodicMaintenanceStatus.due;
    if (pct >= 90.0) return PeriodicMaintenanceStatus.urgent;
    if (pct >= 80.0) return PeriodicMaintenanceStatus.warning;
    if (pct >= 50.0) return PeriodicMaintenanceStatus.upcoming;
    return PeriodicMaintenanceStatus.good;
  }

  /// تحديد أعلى مرحلة تنبيه ممشى تم تجاوزها (80 / 90 / 100) لمنع إرسال مراحل متعددة دفعة واحدة
  static int? highestCrossedAlertStage(PeriodicMaintenanceEvaluation eval) {
    if (!eval.hasHistory) return null;
    if (eval.status == PeriodicMaintenanceStatus.overdue ||
        eval.status == PeriodicMaintenanceStatus.due) {
      return 100;
    }
    if (eval.status == PeriodicMaintenanceStatus.urgent) return 90;
    if (eval.status == PeriodicMaintenanceStatus.warning) return 80;
    return null;
  }
}
