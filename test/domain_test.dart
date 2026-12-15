import 'package:ayumi/domain/menu_progress.dart';
import 'package:ayumi/domain/pace.dart';
import 'package:ayumi/domain/pace_monitor.dart';
import 'package:ayumi/domain/training_menu.dart';
import 'package:ayumi/domain/workout_record.dart';
import 'package:ayumi/domain/workout_tracker.dart';
import 'package:flutter_test/flutter_test.dart';

/// 緯度 1 度あたりの距離（m）。北へ動かす点を作るのに使う。
const _metersPerDegLat = 111194.93;

/// [speedMps] で北へ [seconds] 秒動いた点の列。
List<TrackPoint> _walkNorth({
  required DateTime start,
  required double startLat,
  required double speedMps,
  required int seconds,
}) => [
  for (var i = 0; i <= seconds; i++)
    TrackPoint(
      latitude: startLat + speedMps * i / _metersPerDegLat,
      longitude: 139.7,
      time: start.add(Duration(seconds: i)),
      accuracy: 5,
    ),
];

void main() {
  group('pace', () {
    test('速度とペースを換算して表示する', () {
      expect(formatPace(paceFromSpeed(1000 / 240)), '4:00');
      expect(formatPace(null), '--:--');
      expect(formatPace(3600), '--:--');
      expect(formatDuration(const Duration(minutes: 62, seconds: 3)), '1:02:03');
      expect(formatKm(1234), '1.23');
    });
  });

  group('WorkoutTracker', () {
    WorkoutTracker tracker() => WorkoutTracker(
      classifier: const RunWalkClassifier(runThresholdSecPerKm: 570),
    );

    test('速いときはラン、遅いときはウォークに距離を振り分ける', () {
      final t = tracker();
      final start = DateTime(2026, 1, 1, 7);
      // 3.0 m/秒 ≒ 5:33/km（ラン）で 60 秒
      for (final p in _walkNorth(start: start, startLat: 35, speedMps: 3.0, seconds: 60)) {
        t.addPoint(p);
      }
      final lat2 = 35 + 3.0 * 60 / _metersPerDegLat;
      // 1.3 m/秒 ≒ 12:49/km（ウォーク）で 60 秒
      for (final p in _walkNorth(
        start: start.add(const Duration(seconds: 61)),
        startLat: lat2,
        speedMps: 1.3,
        seconds: 60,
      ).skip(1)) {
        t.addPoint(p);
      }
      expect(t.runDistance, closeTo(180, 15));
      expect(t.walkDistance, closeTo(78, 15));
      expect(t.totalDistance, closeTo(t.runDistance + t.walkDistance, 0.001));
      expect(t.currentState, MoveState.walk);
    });

    test('誤差の大きい点と飛んだ点は捨てる', () {
      final t = tracker();
      final start = DateTime(2026, 1, 1, 7);
      expect(t.addPoint(TrackPoint(latitude: 35, longitude: 139.7, time: start, accuracy: 5)), isTrue);
      expect(
        t.addPoint(TrackPoint(latitude: 35, longitude: 139.7, time: start.add(const Duration(seconds: 1)), accuracy: 80)),
        isFalse,
      );
      expect(
        t.addPoint(TrackPoint(latitude: 35.01, longitude: 139.7, time: start.add(const Duration(seconds: 2)), accuracy: 5)),
        isFalse,
      );
    });

    test('飛んだ先で点が続いたらそこから測り直し、飛んだ分の距離は足さない', () {
      final t = tracker();
      final start = DateTime(2026, 1, 1, 7);
      for (final p in _walkNorth(start: start, startLat: 35, speedMps: 3, seconds: 10)) {
        t.addPoint(p);
      }
      final before = t.totalDistance;
      // 約 500 m 北に飛び、そこから 1.3 m/秒で歩き続ける
      final jumped = _walkNorth(
        start: start.add(const Duration(seconds: 11)),
        startLat: 35 + 500 / _metersPerDegLat,
        speedMps: 1.3,
        seconds: 40,
      );
      final accepted = [for (final p in jumped) t.addPoint(p)];
      expect(accepted.take(2), everyElement(isFalse));
      expect(accepted.skip(2), everyElement(isTrue));
      expect(t.totalDistance - before, closeTo(1.3 * 37, 5));
      expect(t.currentState, MoveState.walk);
    });

    test('点が途切れたら速度を 0 とみなす', () {
      final t = tracker();
      final start = DateTime(2026, 1, 1, 7);
      for (final p in _walkNorth(start: start, startLat: 35, speedMps: 3, seconds: 10)) {
        t.addPoint(p);
      }
      expect(t.speedAt(start.add(const Duration(seconds: 11))), closeTo(3, 0.2));
      expect(t.speedAt(start.add(const Duration(seconds: 30))), 0);
    });
  });

  group('MenuProgress', () {
    test('時間の区間は超えた分を次へ持ち越す', () {
      final menu = TrainingMenu.timeInterval(id: 't', walkSec: 120, runSec: 60, repeats: 2, warmupSec: 0, cooldownSec: 0);
      final p = MenuProgress(menu);
      expect(p.update(elapsed: const Duration(seconds: 100), distance: 0), isNull);
      expect(p.current!.kind, SegmentKind.walk);
      expect(p.update(elapsed: const Duration(seconds: 125), distance: 0), MenuEvent.segmentChanged);
      expect(p.current!.kind, SegmentKind.run);
      expect(p.remaining, closeTo(55, 0.01));
      // 一度に残りすべてを終える
      expect(p.update(elapsed: const Duration(seconds: 400), distance: 0), MenuEvent.completed);
      expect(p.isCompleted, isTrue);
      expect(p.current, isNull);
    });

    test('距離の区間は距離で進む', () {
      final menu = TrainingMenu.distanceInterval(id: 'd', runMeters: 200, walkMeters: 100, repeats: 1, warmupSec: 0, cooldownSec: 0);
      final p = MenuProgress(menu);
      p.update(elapsed: const Duration(seconds: 60), distance: 150);
      expect(p.remaining, closeTo(50, 0.01));
      expect(p.update(elapsed: const Duration(seconds: 80), distance: 210), MenuEvent.segmentChanged);
      expect(p.current!.kind, SegmentKind.walk);
      expect(p.remaining, closeTo(90, 0.01));
    });

    test('フリーは終わらない', () {
      final p = MenuProgress(TrainingMenu.free());
      expect(p.update(elapsed: const Duration(hours: 3), distance: 30000), isNull);
      expect(p.remaining, isNull);
    });
  });

  group('PaceMonitor', () {
    final start = DateTime(2026, 1, 1, 7);
    const range = PaceRange(fastest: 420, slowest: 540);

    test('範囲外が続いたら通知し、すぐには繰り返さない', () {
      final m = PaceMonitor();
      PaceAlert? at(int sec, double pace) => m.evaluate(
        now: start.add(Duration(seconds: sec)),
        paceSecPerKm: pace,
        range: range,
        segmentStartedAt: start,
      );
      expect(at(10, 300), isNull, reason: '区間の開始直後は判定しない');
      expect(at(25, 300), isNull);
      expect(at(34, 300), isNull);
      expect(at(35, 300), PaceAlert.tooFast);
      expect(at(50, 300), isNull, reason: '同じ向きは 30 秒あける');
      expect(at(65, 300), PaceAlert.tooFast);
      expect(at(66, 480), isNull);
      expect(at(70, 600), isNull);
      expect(at(80, 600), PaceAlert.tooSlow);
    });

    test('範囲内に戻ったら数え直す', () {
      final m = PaceMonitor();
      PaceAlert? at(int sec, double pace) => m.evaluate(
        now: start.add(Duration(seconds: sec)),
        paceSecPerKm: pace,
        range: range,
        segmentStartedAt: start,
      );
      expect(at(25, 600), isNull);
      expect(at(30, 480), isNull);
      expect(at(36, 600), isNull);
      expect(at(46, 600), PaceAlert.tooSlow);
    });
  });

  group('集計', () {
    WorkoutRecord rec(DateTime start, double run, double walk) => WorkoutRecord(
      startedAt: start,
      endedAt: start.add(const Duration(minutes: 30)),
      menuName: 'test',
      totalDistance: run + walk,
      runDistance: run,
      walkDistance: walk,
      activeDuration: const Duration(minutes: 30),
      runDuration: const Duration(minutes: 10),
      walkDuration: const Duration(minutes: 20),
    );

    test('週は月曜始まり、月はその月の 1 日から', () {
      final now = DateTime(2026, 12, 16, 12); // 水曜
      final week = DateRange.weekOf(now);
      expect(week.start, DateTime(2026, 12, 14));
      expect(week.end, DateTime(2026, 12, 21));
      expect(week.days().length, 7);
      final month = DateRange.monthOf(now);
      expect(month.start, DateTime(2026, 12));
      expect(month.end, DateTime(2027, 1));

      final records = [
        rec(DateTime(2026, 12, 13, 23), 1000, 500), // 前の週
        rec(DateTime(2026, 12, 14, 6), 2000, 1000),
        rec(DateTime(2026, 12, 16, 6), 1500, 500),
        rec(DateTime(2026, 11, 30, 6), 3000, 0), // 前の月
      ];
      final w = totalsIn(records, week);
      expect(w.count, 2);
      expect(w.runDistance, 3500);
      expect(w.walkDistance, 1500);
      final m = totalsIn(records, month);
      expect(m.count, 3);
      expect(m.totalDistance, 6500);
    });
  });
}
