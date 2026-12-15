/// 記録中のワークアウト 1 回分を動かす。
///
/// GPS の点を [WorkoutTracker] に渡し、1 秒ごとにメニューの区間とペースの外れを判定して知らせる。
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/app_settings.dart';
import '../domain/menu_progress.dart';
import '../domain/pace.dart';
import '../domain/pace_monitor.dart';
import '../domain/training_menu.dart';
import '../domain/workout_record.dart';
import '../domain/workout_tracker.dart';
import '../services/alert_service.dart';
import '../services/health_service.dart';
import '../services/location_service.dart';
import 'providers.dart';

enum SessionStatus { idle, running, paused, finished }

class WorkoutSessionState {
  const WorkoutSessionState({
    this.status = SessionStatus.idle,
    this.menu,
    this.elapsed = Duration.zero,
    this.totalDistance = 0,
    this.runDistance = 0,
    this.walkDistance = 0,
    this.currentPace,
    this.moveState = MoveState.stopped,
    this.segment,
    this.nextSegment,
    this.segmentIndex = 0,
    this.segmentCount = 0,
    this.segmentRemaining,
    this.segmentRatio,
    this.menuCompleted = false,
    this.paceRange,
    this.lastAlert,
    this.hasGpsFix = false,
    this.savedRecord,
    this.healthResult,
  });

  final SessionStatus status;
  final TrainingMenu? menu;

  /// 一時停止を除いた経過時間。
  final Duration elapsed;
  final double totalDistance;
  final double runDistance;
  final double walkDistance;

  /// 現在のペース（秒/km）。止まっているときは null。
  final double? currentPace;
  final MoveState moveState;

  final MenuSegment? segment;
  final MenuSegment? nextSegment;
  final int segmentIndex;
  final int segmentCount;

  /// 今の区間の残り。時間の区間は秒、距離の区間は m。
  final double? segmentRemaining;
  final double? segmentRatio;
  final bool menuCompleted;

  /// 今の区間で通知の基準にしているペースの範囲。通知しないときは null。
  final PaceRange? paceRange;

  /// 直近に知らせたペースの外れ。
  final PaceAlert? lastAlert;

  /// 直近 10 秒以内に GPS の位置を受け取ったか。
  final bool hasGpsFix;

  /// 終了して保存した記録。
  final WorkoutRecord? savedRecord;
  final HealthWriteResult? healthResult;

  bool get isActive => status == SessionStatus.running || status == SessionStatus.paused;
}

class WorkoutSessionController extends Notifier<WorkoutSessionState> {
  WorkoutTracker? _tracker;
  MenuProgress? _progress;
  final _monitor = PaceMonitor();
  final _stopwatch = Stopwatch();
  Timer? _ticker;
  StreamSubscription<TrackPoint>? _locationSub;
  late AppSettings _settings;
  DateTime? _startedAt;
  DateTime? _lastPointAt;

  /// ペースの判定を始める基準の時刻。区間の開始・再開のたびに更新する。
  DateTime _paceSettleFrom = DateTime.now();
  PaceAlert? _lastAlert;

  @override
  WorkoutSessionState build() {
    ref.onDispose(_stopSensors);
    return const WorkoutSessionState();
  }

  /// 記録を始める。始められないときは理由を返す。
  Future<String?> start(TrainingMenu menu) async {
    if (state.isActive) return 'すでに記録中です';
    final location = ref.read(locationServiceProvider);
    switch (await location.ensurePermission()) {
      case LocationReadiness.ready:
        break;
      case LocationReadiness.serviceDisabled:
        return '端末の位置情報サービスをオンにしてください';
      case LocationReadiness.denied:
        return '位置情報の利用を許可してください';
      case LocationReadiness.deniedForever:
        await location.openSettings();
        return '設定アプリで位置情報の利用を許可してください';
    }
    // 通知の許可ダイアログへの応答を待つと、OS が応答を返さないときに記録を始められなくなる。
    // 通知が許可されなくてもバイブでは知らせられるため、許可の結果を待たずに記録を始める。
    unawaited(ref.read(alertServiceProvider).requestPermission().catchError((_) {}));
    _settings = await ref.read(settingsProvider.future);

    _tracker = WorkoutTracker(
      classifier: RunWalkClassifier(runThresholdSecPerKm: _settings.runThresholdSecPerKm),
    );
    _progress = MenuProgress(menu);
    _monitor.reset();
    _lastAlert = null;
    _lastPointAt = null;
    final now = DateTime.now();
    _startedAt = now;
    _paceSettleFrom = now;
    _stopwatch
      ..reset()
      ..start();
    _locationSub = location.watch().listen(_onPoint, onError: (_) {});
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    state = WorkoutSessionState(status: SessionStatus.running, menu: menu);
    _publish(SessionStatus.running);
    return null;
  }

  void pause() {
    if (state.status != SessionStatus.running) return;
    _stopwatch.stop();
    _tracker?.breakSegment();
    _monitor.reset();
    _publish(SessionStatus.paused);
  }

  void resume() {
    if (state.status != SessionStatus.paused) return;
    _stopwatch.start();
    _paceSettleFrom = DateTime.now();
    _publish(SessionStatus.running);
  }

  /// 今の区間を飛ばして次へ進む。
  void skipSegment() {
    final progress = _progress;
    if (progress == null || !state.isActive) return;
    _handleMenuEvent(progress.skip());
    _publish(state.status);
  }

  /// 終了して保存し、設定に応じてヘルスケアへ書き込む。
  Future<void> finish() async {
    final tracker = _tracker;
    final startedAt = _startedAt;
    if (!state.isActive || tracker == null || startedAt == null) return;
    _stopSensors();
    final menu = state.menu!;
    var record = WorkoutRecord(
      startedAt: startedAt,
      endedAt: DateTime.now(),
      menuName: menu.name,
      totalDistance: tracker.totalDistance,
      runDistance: tracker.runDistance,
      walkDistance: tracker.walkDistance,
      activeDuration: _stopwatch.elapsed,
      runDuration: tracker.runDuration,
      walkDuration: tracker.walkDuration,
    );
    final repo = ref.read(workoutRepositoryProvider);
    record = await repo.insert(record, tracker.route);

    HealthWriteResult? healthResult;
    if (_settings.healthSyncEnabled) {
      healthResult = await ref.read(healthServiceProvider).writeWorkout(record);
      if (healthResult == HealthWriteResult.written) {
        await repo.markHealthSynced(record.id!);
        record = record.copyWith(healthSynced: true);
      }
    }
    await ref.read(workoutsProvider.notifier).reload();
    _publish(SessionStatus.finished, savedRecord: record, healthResult: healthResult);
  }

  /// 保存せずにやめる。
  void discard() {
    _stopSensors();
    state = const WorkoutSessionState();
  }

  /// 終了後の画面を閉じて、次の記録を始められる状態に戻す。
  void clear() {
    if (state.isActive) return;
    state = const WorkoutSessionState();
  }

  void _onPoint(TrackPoint p) {
    _lastPointAt = DateTime.now();
    if (state.status != SessionStatus.running) return;
    _tracker?.addPoint(p);
  }

  void _tick() {
    final tracker = _tracker;
    final progress = _progress;
    if (tracker == null || progress == null) return;
    if (state.status == SessionStatus.running) {
      final now = DateTime.now();
      _handleMenuEvent(progress.update(elapsed: _stopwatch.elapsed, distance: tracker.totalDistance));

      final speed = tracker.speedAt(now);
      final alert = _monitor.evaluate(
        now: now,
        paceSecPerKm: speed == null ? null : paceFromSpeed(speed),
        range: _paceRangeFor(progress),
        segmentStartedAt: _paceSettleFrom,
      );
      if (alert != null) {
        _lastAlert = alert;
        final range = _paceRangeFor(progress)!;
        ref.read(alertServiceProvider).notify(
          alert == PaceAlert.tooFast ? AlertKind.tooFast : AlertKind.tooSlow,
          title: alert.message,
          body: '現在 ${formatPace(paceFromSpeed(speed!))}/km（目標 ${formatPace(range.fastest)}〜${formatPace(range.slowest)}/km）',
        );
      }
    }
    _publish(state.status);
  }

  void _handleMenuEvent(MenuEvent? event) {
    final progress = _progress!;
    switch (event) {
      case null:
        return;
      case MenuEvent.segmentChanged:
        _paceSettleFrom = DateTime.now();
        _monitor.reset();
        _lastAlert = null;
        if (_settings.segmentAlertsEnabled) {
          final seg = progress.current!;
          final next = progress.next;
          ref.read(alertServiceProvider).notify(
            AlertKind.segmentChanged,
            title: '${seg.title} ${seg.goalText}',
            body: next == null ? 'これが最後の区間です' : '次は ${next.title} ${next.goalText}',
          );
        }
      case MenuEvent.completed:
        _monitor.reset();
        _lastAlert = null;
        if (_settings.segmentAlertsEnabled) {
          ref.read(alertServiceProvider).notify(
            AlertKind.completed,
            title: 'メニュー完了',
            body: 'おつかれさまでした。このまま記録を続けることもできます',
          );
        }
    }
  }

  /// 今の区間で通知の基準にするペースの範囲。
  ///
  /// 区間にペースが決めてあればそれを使う。決めていないラン区間は設定の既定値を使い、
  /// ウォーク区間とメニュー終了後は通知しない。フリーは設定でオンにしたときだけ通知する。
  PaceRange? _paceRangeFor(MenuProgress progress) {
    if (!_settings.paceAlertsEnabled) return null;
    final seg = progress.current;
    if (seg == null) return null;
    if (seg.paceRange != null) return seg.paceRange;
    if (seg.kind != SegmentKind.run) return null;
    if (seg.goal == SegmentGoal.open && !_settings.paceAlertsInFree) return null;
    return _settings.defaultRunRange;
  }

  void _publish(SessionStatus status, {WorkoutRecord? savedRecord, HealthWriteResult? healthResult}) {
    final tracker = _tracker;
    final progress = _progress;
    if (tracker == null || progress == null) return;
    final now = DateTime.now();
    final speed = status == SessionStatus.running ? tracker.speedAt(now) : null;
    final lastPoint = _lastPointAt;
    state = WorkoutSessionState(
      status: status,
      menu: state.menu,
      elapsed: _stopwatch.elapsed,
      totalDistance: tracker.totalDistance,
      runDistance: tracker.runDistance,
      walkDistance: tracker.walkDistance,
      currentPace: speed == null || speed < tracker.classifier.stoppedBelowMps ? null : paceFromSpeed(speed),
      moveState: status == SessionStatus.running ? tracker.classifier.classify(speed) : MoveState.stopped,
      segment: progress.current,
      nextSegment: progress.next,
      segmentIndex: progress.index,
      segmentCount: progress.segmentCount,
      segmentRemaining: progress.remaining,
      segmentRatio: progress.segmentRatio,
      menuCompleted: progress.isCompleted,
      paceRange: _settings.paceAlertsEnabled ? _paceRangeFor(progress) : null,
      lastAlert: _lastAlert,
      hasGpsFix: lastPoint != null && now.difference(lastPoint) < const Duration(seconds: 10),
      savedRecord: savedRecord,
      healthResult: healthResult,
    );
  }

  void _stopSensors() {
    _ticker?.cancel();
    _ticker = null;
    _locationSub?.cancel();
    _locationSub = null;
    _stopwatch.stop();
  }
}

final workoutSessionProvider =
    NotifierProvider<WorkoutSessionController, WorkoutSessionState>(WorkoutSessionController.new);
