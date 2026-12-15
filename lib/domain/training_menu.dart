/// 走るためのメニュー（フリー・時間インターバル・距離インターバル・LSD）の定義。
library;

/// 区間で行う動き。
enum SegmentKind {
  run('ラン'),
  walk('ウォーク');

  const SegmentKind(this.label);
  final String label;
}

/// 区間の終わり方。
enum SegmentGoal {
  /// 決めた秒数で次の区間へ進む。
  time,

  /// 決めた距離で次の区間へ進む。
  distance,

  /// 終わりを決めない（フリー）。利用者が終了するまで続く。
  open,
}

/// 通知の基準にするペースの範囲（秒/km）。
///
/// [fastest] より速い、または [slowest] より遅いと範囲外。片方だけ決めてもよい。
class PaceRange {
  const PaceRange({this.fastest, this.slowest});

  final double? fastest;
  final double? slowest;

  bool get isEmpty => fastest == null && slowest == null;

  Map<String, Object?> toJson() => {'fastest': fastest, 'slowest': slowest};

  static PaceRange? fromJson(Object? json) {
    if (json is! Map) return null;
    return PaceRange(
      fastest: (json['fastest'] as num?)?.toDouble(),
      slowest: (json['slowest'] as num?)?.toDouble(),
    );
  }
}

/// メニューを構成する 1 区間。
class MenuSegment {
  const MenuSegment({
    required this.kind,
    required this.goal,
    this.goalValue = 0,
    this.paceRange,
    this.label,
  });

  final SegmentKind kind;
  final SegmentGoal goal;

  /// [goal] が time なら秒、distance なら m。open のときは使わない。
  final double goalValue;

  /// この区間で通知の基準にするペース。null なら設定画面の既定値を使う。
  final PaceRange? paceRange;

  /// 「ウォームアップ」など、区間に付ける名前。
  final String? label;

  String get title => label ?? kind.label;

  /// 「ラン 1分」「ウォーク 100m」のような区間の説明。
  String get goalText {
    switch (goal) {
      case SegmentGoal.time:
        final sec = goalValue.round();
        if (sec % 60 == 0) return '${sec ~/ 60}分';
        if (sec < 60) return '$sec秒';
        return '${sec ~/ 60}分${sec % 60}秒';
      case SegmentGoal.distance:
        return goalValue >= 1000 && goalValue % 100 == 0
            ? '${(goalValue / 1000).toStringAsFixed(1)}km'
            : '${goalValue.round()}m';
      case SegmentGoal.open:
        return '自由';
    }
  }
}

/// トレーニングメニュー。[segments] を先頭から順に進め、すべて終えたら自由に続けられる。
class TrainingMenu {
  const TrainingMenu({
    required this.id,
    required this.name,
    required this.description,
    required this.segments,
  });

  final String id;
  final String name;
  final String description;
  final List<MenuSegment> segments;

  /// 区間が「自由」1 つだけのメニュー。
  bool get isFree => segments.length == 1 && segments.first.goal == SegmentGoal.open;

  /// フリー。区間の切り替えも終わりも無い。
  factory TrainingMenu.free() => const TrainingMenu(
    id: 'free',
    name: 'フリー',
    description: '区間を決めずに自由に走る・歩く',
    segments: [MenuSegment(kind: SegmentKind.run, goal: SegmentGoal.open)],
  );

  /// 時間で切り替えるインターバル。ウォームアップ／クールダウンの歩きを前後に付ける。
  factory TrainingMenu.timeInterval({
    required String id,
    required int walkSec,
    required int runSec,
    required int repeats,
    int warmupSec = 300,
    int cooldownSec = 300,
    String? name,
    String? description,
  }) {
    final walk = MenuSegment(kind: SegmentKind.walk, goal: SegmentGoal.time, goalValue: walkSec.toDouble());
    final run = MenuSegment(kind: SegmentKind.run, goal: SegmentGoal.time, goalValue: runSec.toDouble());
    final title = name ?? 'ウォーク${walk.goalText}＋ラン${run.goalText} ×$repeats';
    return TrainingMenu(
      id: id,
      name: title,
      description: description ?? _withWarmupText(warmupSec, cooldownSec),
      segments: [
        ..._warmup(warmupSec),
        for (var i = 0; i < repeats; i++) ...[walk, run],
        ..._cooldown(cooldownSec),
      ],
    );
  }

  /// 距離で切り替えるインターバル。ウォームアップ／クールダウンの歩きを前後に付ける。
  factory TrainingMenu.distanceInterval({
    required String id,
    required int runMeters,
    required int walkMeters,
    required int repeats,
    int warmupSec = 300,
    int cooldownSec = 300,
    String? name,
    String? description,
  }) {
    final run = MenuSegment(kind: SegmentKind.run, goal: SegmentGoal.distance, goalValue: runMeters.toDouble());
    final walk = MenuSegment(kind: SegmentKind.walk, goal: SegmentGoal.distance, goalValue: walkMeters.toDouble());
    final title = name ?? 'ラン${run.goalText}＋ウォーク${walk.goalText} ×$repeats';
    return TrainingMenu(
      id: id,
      name: title,
      description: description ?? _withWarmupText(warmupSec, cooldownSec),
      segments: [
        ..._warmup(warmupSec),
        for (var i = 0; i < repeats; i++) ...[run, walk],
        ..._cooldown(cooldownSec),
      ],
    );
  }

  /// LSD（ゆっくり長く走る）。決めたペース範囲を外れると通知する。
  factory TrainingMenu.lsd({
    required String id,
    required int minutes,
    required PaceRange paceRange,
    int warmupSec = 300,
  }) {
    return TrainingMenu(
      id: id,
      name: 'LSD $minutes分',
      description: 'ゆっくり一定のペースで長く走る。ペースを外れると通知',
      segments: [
        ..._warmup(warmupSec),
        MenuSegment(
          kind: SegmentKind.run,
          goal: SegmentGoal.time,
          goalValue: minutes * 60.0,
          paceRange: paceRange,
          label: 'LSD',
        ),
      ],
    );
  }

  static List<MenuSegment> _warmup(int sec) => sec <= 0
      ? const []
      : [MenuSegment(kind: SegmentKind.walk, goal: SegmentGoal.time, goalValue: sec.toDouble(), label: 'ウォームアップ')];

  static List<MenuSegment> _cooldown(int sec) => sec <= 0
      ? const []
      : [MenuSegment(kind: SegmentKind.walk, goal: SegmentGoal.time, goalValue: sec.toDouble(), label: 'クールダウン')];

  static String _withWarmupText(int warmupSec, int cooldownSec) {
    final parts = <String>[
      if (warmupSec > 0) 'ウォームアップ${warmupSec ~/ 60}分',
      if (cooldownSec > 0) 'クールダウン${cooldownSec ~/ 60}分',
    ];
    return parts.isEmpty ? '' : '${parts.join('・')}付き';
  }
}

/// 最初から用意しているメニュー。膝への負担が小さい順に並べる。
List<TrainingMenu> presetMenus() => [
  TrainingMenu.free(),
  TrainingMenu.timeInterval(id: 'w2r1x8', walkSec: 120, runSec: 60, repeats: 8),
  TrainingMenu.timeInterval(id: 'w1r1x10', walkSec: 60, runSec: 60, repeats: 10),
  TrainingMenu.timeInterval(id: 'w1r2x8', walkSec: 60, runSec: 120, repeats: 8),
  TrainingMenu.distanceInterval(id: 'r200w100x8', runMeters: 200, walkMeters: 100, repeats: 8),
  TrainingMenu.distanceInterval(id: 'r400w200x6', runMeters: 400, walkMeters: 200, repeats: 6),
  TrainingMenu.lsd(id: 'lsd30', minutes: 30, paceRange: const PaceRange(fastest: 450, slowest: 570)),
  TrainingMenu.lsd(id: 'lsd60', minutes: 60, paceRange: const PaceRange(fastest: 450, slowest: 570)),
];
