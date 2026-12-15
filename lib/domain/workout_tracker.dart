/// GPS の位置から距離・現在の速度を求め、速度でラン／ウォークに振り分けて距離と時間を積み上げる。
library;

import 'dart:math' as math;

/// 計測した 1 点。
class TrackPoint {
  const TrackPoint({
    required this.latitude,
    required this.longitude,
    required this.time,
    this.accuracy = 0,
    this.altitude,
    this.altitudeAccuracy,
  });

  final double latitude;
  final double longitude;
  final DateTime time;

  /// 位置の誤差（m）。
  final double accuracy;

  /// 高度（m）。端末が高度を返さなかったときは null。
  final double? altitude;

  /// 高度の誤差（m）。端末が返さなかったときは null。
  final double? altitudeAccuracy;
}

/// 記録に残す経路の 1 点。
class RoutePoint {
  const RoutePoint({required this.point, required this.state, this.segment = 0});

  final TrackPoint point;

  /// この点を受け取った時点の動き。動きを残していなかった版で保存した記録では null。
  final MoveState? state;

  /// 一時停止などで測り直すたびに 1 つ増える番号。番号が変わる点の間は、つながっていない。
  final int segment;
}

/// その瞬間の動き。
enum MoveState {
  run('ラン'),
  walk('ウォーク'),
  stopped('停止');

  const MoveState(this.label);
  final String label;
}

/// 速度からラン／ウォーク／停止を決める。
class RunWalkClassifier {
  const RunWalkClassifier({
    required this.runThresholdSecPerKm,
    this.stoppedBelowMps = 0.5,
  });

  /// これより速いペース（秒/km が小さい）ならラン。
  final double runThresholdSecPerKm;

  /// これより遅い速度（m/秒）は止まっているとみなす。GPS の揺れで距離が増えるのを防ぐため。
  final double stoppedBelowMps;

  MoveState classify(double? speedMps) {
    if (speedMps == null || speedMps < stoppedBelowMps) return MoveState.stopped;
    final pace = 1000 / speedMps;
    return pace <= runThresholdSecPerKm ? MoveState.run : MoveState.walk;
  }
}

/// 2 点間の距離（m）。地球を半径 6,371km の球とみなす（haversine 式）。
double distanceBetween(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371000.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(lat2 - lat1);
  final dLng = rad(lng2 - lng1);
  final a = math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(lat1)) * math.cos(rad(lat2)) * math.pow(math.sin(dLng / 2), 2);
  return 2 * r * math.asin(math.sqrt(a));
}

/// 1 回のワークアウトの距離と時間を積み上げる。
///
/// 現在の速度は直近 [speedWindow] の移動距離から求める。1 点ずつの速度は GPS の揺れで暴れるため。
class WorkoutTracker {
  WorkoutTracker({
    required this.classifier,
    this.speedWindow = const Duration(seconds: 10),
    this.maxAccuracyMeters = 30,
    this.maxSpeedMps = 12,
    this.relocateAfterPoints = 3,
  });

  RunWalkClassifier classifier;
  final Duration speedWindow;

  /// 誤差がこれより大きい点は捨てる。
  final double maxAccuracyMeters;

  /// 前の点からこれより速く動いたことになる点は、GPS の飛びとみなして捨てる（12 m/秒 ≒ 1:23/km）。
  final double maxSpeedMps;

  /// [maxSpeedMps] を超えて捨てた点が、互いには無理なくつながったままこの数だけ続いたら、
  /// 飛んだ先を本当の位置とみなし、そこから測り直す（飛んだ分の距離は足さない）。
  /// 最後に使えた点とだけ比べ続けると、位置が本当に移っていたときに以後の点を捨て続けて記録が止まり、
  /// 時間が経って速度の基準を下回った時点で、飛んだ分の距離がまとめて足されてしまうため。
  final int relocateAfterPoints;

  double totalDistance = 0;
  double runDistance = 0;
  double walkDistance = 0;
  Duration runDuration = Duration.zero;
  Duration walkDuration = Duration.zero;

  /// 直近 [speedWindow] の平均速度（m/秒）。点が足りないときは null。
  double? currentSpeed;
  MoveState currentState = MoveState.stopped;

  final List<RoutePoint> route = [];

  TrackPoint? _last;
  TrackPoint? _lastRejected;
  int _rejectedStreak = 0;
  int _segment = 0;
  final List<({DateTime time, double distance})> _window = [];
  double _rawDistance = 0;

  /// 一時停止のあとなど、前の点とつなげずに次の点から測り直す。
  void breakSegment() {
    if (_last != null) _segment++;
    _last = null;
    _lastRejected = null;
    _rejectedStreak = 0;
    _window.clear();
    currentSpeed = null;
    currentState = MoveState.stopped;
  }

  /// [now] 時点の速度（m/秒）。
  ///
  /// 最後の点から [staleAfter] 以上新しい点が来ていなければ 0 を返す。
  /// 立ち止まると端末が位置を送ってこなくなり、[currentSpeed] が止まる前の値のまま残るため。
  double? speedAt(DateTime now, {Duration staleAfter = const Duration(seconds: 6)}) {
    final last = _last;
    if (last == null) return null;
    if (now.difference(last.time) > staleAfter) return 0;
    return currentSpeed;
  }

  /// 点を受け取り、使えた点なら true を返す。
  bool addPoint(TrackPoint p) {
    if (p.accuracy > maxAccuracyMeters) return false;
    final last = _last;
    if (last == null) {
      _accept(p, 0);
      _addToRoute(p);
      return true;
    }
    final dt = p.time.difference(last.time);
    if (dt <= Duration.zero) return false;
    final d = distanceBetween(last.latitude, last.longitude, p.latitude, p.longitude);
    final dtSec = dt.inMilliseconds / 1000;
    if (d / dtSec > maxSpeedMps) return _rejectJump(p);
    _lastRejected = null;
    _rejectedStreak = 0;

    _accept(p, d);
    currentState = classifier.classify(currentSpeed);
    _addToRoute(p);
    switch (currentState) {
      case MoveState.run:
        runDistance += d;
        runDuration += dt;
        totalDistance += d;
      case MoveState.walk:
        walkDistance += d;
        walkDuration += dt;
        totalDistance += d;
      case MoveState.stopped:
        break;
    }
    return true;
  }

  bool _rejectJump(TrackPoint p) {
    final prev = _lastRejected;
    final followsPrev = prev != null &&
        p.time.isAfter(prev.time) &&
        distanceBetween(prev.latitude, prev.longitude, p.latitude, p.longitude) /
                (p.time.difference(prev.time).inMilliseconds / 1000) <=
            maxSpeedMps;
    _rejectedStreak = followsPrev ? _rejectedStreak + 1 : 1;
    _lastRejected = p;
    if (_rejectedStreak < relocateAfterPoints) return false;
    breakSegment();
    _accept(p, 0);
    _addToRoute(p);
    return true;
  }

  void _addToRoute(TrackPoint p) => route.add(RoutePoint(point: p, state: currentState, segment: _segment));

  void _accept(TrackPoint p, double d) {
    _last = p;
    _rawDistance += d;
    _window.add((time: p.time, distance: _rawDistance));
    final cutoff = p.time.subtract(speedWindow);
    // 窓の始まりより古い点は、窓の始まりをまたぐ 1 点だけ残す。
    while (_window.length > 2 && !_window[1].time.isAfter(cutoff)) {
      _window.removeAt(0);
    }
    final first = _window.first;
    final spanSec = p.time.difference(first.time).inMilliseconds / 1000;
    currentSpeed = spanSec < 2 ? null : (_rawDistance - first.distance) / spanSec;
  }
}
