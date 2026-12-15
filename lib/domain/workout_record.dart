/// 保存したワークアウト 1 回分と、期間ごとの集計。
library;

class WorkoutRecord {
  const WorkoutRecord({
    this.id,
    required this.startedAt,
    required this.endedAt,
    required this.menuName,
    required this.totalDistance,
    required this.runDistance,
    required this.walkDistance,
    required this.activeDuration,
    required this.runDuration,
    required this.walkDuration,
    this.healthSynced = false,
  });

  final int? id;
  final DateTime startedAt;
  final DateTime endedAt;
  final String menuName;

  /// 距離はすべて m。
  final double totalDistance;
  final double runDistance;
  final double walkDistance;

  /// 一時停止を除いた時間。
  final Duration activeDuration;
  final Duration runDuration;
  final Duration walkDuration;

  /// ヘルスケア（iOS はヘルスケア、Android はヘルスコネクト）へ書き込めたか。
  final bool healthSynced;

  /// 平均ペース（秒/km）。距離が無いときは null。
  double? get averagePace =>
      totalDistance <= 0 ? null : activeDuration.inMilliseconds / 1000 / (totalDistance / 1000);

  /// ランの平均ペース（秒/km）。ランの距離が無いときは null。
  double? get runPace => runDistance <= 0 ? null : runDuration.inMilliseconds / 1000 / (runDistance / 1000);

  /// ウォークの平均ペース（秒/km）。ウォークの距離が無いときは null。
  double? get walkPace => walkDistance <= 0 ? null : walkDuration.inMilliseconds / 1000 / (walkDistance / 1000);

  WorkoutRecord copyWith({int? id, bool? healthSynced}) => WorkoutRecord(
    id: id ?? this.id,
    startedAt: startedAt,
    endedAt: endedAt,
    menuName: menuName,
    totalDistance: totalDistance,
    runDistance: runDistance,
    walkDistance: walkDistance,
    activeDuration: activeDuration,
    runDuration: runDuration,
    walkDuration: walkDuration,
    healthSynced: healthSynced ?? this.healthSynced,
  );
}

/// 期間の合計。
class PeriodTotals {
  const PeriodTotals({
    this.count = 0,
    this.totalDistance = 0,
    this.runDistance = 0,
    this.walkDistance = 0,
    this.activeDuration = Duration.zero,
  });

  final int count;
  final double totalDistance;
  final double runDistance;
  final double walkDistance;
  final Duration activeDuration;

  static PeriodTotals of(Iterable<WorkoutRecord> records) {
    var t = const PeriodTotals();
    for (final r in records) {
      t = PeriodTotals(
        count: t.count + 1,
        totalDistance: t.totalDistance + r.totalDistance,
        runDistance: t.runDistance + r.runDistance,
        walkDistance: t.walkDistance + r.walkDistance,
        activeDuration: t.activeDuration + r.activeDuration,
      );
    }
    return t;
  }
}

/// 集計の期間。[start] を含み [end] を含まない。
class DateRange {
  const DateRange(this.start, this.end);
  final DateTime start;
  final DateTime end;

  bool contains(DateTime t) => !t.isBefore(start) && t.isBefore(end);

  /// [now] を含む週（月曜始まり）。
  factory DateRange.weekOf(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final start = today.subtract(Duration(days: today.weekday - DateTime.monday));
    return DateRange(start, DateTime(start.year, start.month, start.day + 7));
  }

  /// [now] を含む月。
  factory DateRange.monthOf(DateTime now) =>
      DateRange(DateTime(now.year, now.month), DateTime(now.year, now.month + 1));

  /// 1 日ずつの期間に分ける。
  List<DateRange> days() {
    final result = <DateRange>[];
    var d = start;
    while (d.isBefore(end)) {
      final next = DateTime(d.year, d.month, d.day + 1);
      result.add(DateRange(d, next));
      d = next;
    }
    return result;
  }
}

/// 開始日時で [range] に入る記録の合計。
PeriodTotals totalsIn(Iterable<WorkoutRecord> records, DateRange range) =>
    PeriodTotals.of(records.where((r) => range.contains(r.startedAt)));
