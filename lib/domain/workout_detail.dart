/// 履歴の詳細画面で出す、経路からの推移（速度・高度・ラン／ウォーク）と高低差、心拍のまとめ。
library;

import 'workout_tracker.dart';

/// 経路の 1 点を、記録の開始からの経過で表したもの。
class TimelineSample {
  const TimelineSample({
    required this.offset,
    required this.speedMps,
    required this.altitude,
    required this.state,
    required this.segment,
  });

  /// 記録の開始からの経過。
  final Duration offset;

  /// 直近の移動から求めた速度（m/秒）。求められないときは null。
  final double? speedMps;

  /// 高低差の計算に使える高度（m）。誤差が大きい点と、高度が無い点は null。
  final double? altitude;

  final MoveState? state;

  /// この番号が変わる点の間は線をつながない。
  final int segment;
}

/// [route] を、[start] からの経過ごとの速度・高度・動きに直す。
///
/// 速度は記録中の表示と同じく直近 [window] の移動距離から求める。1 点ずつの速度は GPS の揺れで暴れるため。
/// 動きを残していない古い記録の点は、[classifier] があれば速度から決め直す。
/// 点の間が [gapBreak] より空いたところと、[maxSpeedMps] より速く動いたことになるところは、
/// 一時停止・GPS の途切れ・飛んだ先での測り直しとみなして線を切る。
/// 動きを残していなかった版の記録には、こうした区切りが残っていないため。
List<TimelineSample> buildTimeline(
  List<RoutePoint> route, {
  required DateTime start,
  RunWalkClassifier? classifier,
  Duration window = const Duration(seconds: 10),
  Duration gapBreak = const Duration(seconds: 15),
  double maxSpeedMps = 12,
  double maxAltitudeAccuracy = 15,
}) {
  final samples = <TimelineSample>[];
  final win = <({DateTime time, double distance})>[];
  var raw = 0.0;
  var segment = 0;
  RoutePoint? prev;
  for (final rp in route) {
    final p = rp.point;
    final d = prev == null ? 0.0 : distanceBetween(prev.point.latitude, prev.point.longitude, p.latitude, p.longitude);
    final dt = prev == null ? Duration.zero : p.time.difference(prev.point.time);
    final broken =
        prev == null ||
        rp.segment != prev.segment ||
        dt > gapBreak ||
        dt <= Duration.zero ||
        d / (dt.inMilliseconds / 1000) > maxSpeedMps;
    if (broken) {
      if (prev != null) segment++;
      win.clear();
    } else {
      raw += d;
    }
    win.add((time: p.time, distance: raw));
    final cutoff = p.time.subtract(window);
    // 窓の始まりより古い点は、窓の始まりをまたぐ 1 点だけ残す（記録中の速度と同じ求め方）。
    while (win.length > 2 && !win[1].time.isAfter(cutoff)) {
      win.removeAt(0);
    }
    final spanSec = p.time.difference(win.first.time).inMilliseconds / 1000;
    final speed = spanSec < 2 ? null : (raw - win.first.distance) / spanSec;
    final alt = p.altitude;
    final altAcc = p.altitudeAccuracy;
    samples.add(
      TimelineSample(
        offset: p.time.difference(start),
        speedMps: speed,
        altitude: alt != null && altAcc != null && altAcc <= maxAltitudeAccuracy ? alt : null,
        state: rp.state ?? classifier?.classify(speed),
        segment: segment,
      ),
    );
    prev = rp;
  }
  return samples;
}

/// 上った分と下った分の合計（m）。
class ElevationChange {
  const ElevationChange({required this.gain, required this.loss, required this.lowest, required this.highest});

  final double gain;
  final double loss;
  final double lowest;
  final double highest;
}

/// [samples] の高度から、上った分と下った分の合計を求める。高度のある点が無いときは null。
///
/// 前に数えた高さから [threshold] 以上変わったときだけ数える。GPS の高度は平らな道でも数 m 揺れ、
/// 点ごとの差をそのまま足すと、上り下りが実際より大きくなるため。
ElevationChange? elevationChange(Iterable<TimelineSample> samples, {double threshold = 3}) {
  double? ref;
  var gain = 0.0;
  var loss = 0.0;
  var lowest = double.infinity;
  var highest = double.negativeInfinity;
  for (final s in samples) {
    final alt = s.altitude;
    if (alt == null) continue;
    if (alt < lowest) lowest = alt;
    if (alt > highest) highest = alt;
    if (ref == null) {
      ref = alt;
      continue;
    }
    final diff = alt - ref;
    if (diff >= threshold) {
      gain += diff;
      ref = alt;
    } else if (diff <= -threshold) {
      loss -= diff;
      ref = alt;
    }
  }
  if (ref == null) return null;
  return ElevationChange(gain: gain, loss: loss, lowest: lowest, highest: highest);
}

/// ラン／ウォークが続いた区間。
class StateSpan {
  const StateSpan({required this.state, required this.from, required this.to});

  final MoveState state;
  final Duration from;
  final Duration to;
}

/// [samples] から、同じ動きが続いた区間を並べる。停止と、動きの分からない点は区間に含めない。
List<StateSpan> stateSpans(List<TimelineSample> samples) {
  final spans = <StateSpan>[];
  for (var i = 0; i < samples.length - 1; i++) {
    final s = samples[i];
    final next = samples[i + 1];
    final state = s.state;
    if (state == null || state == MoveState.stopped || next.segment != s.segment) continue;
    final last = spans.isEmpty ? null : spans.last;
    if (last != null && last.state == state && last.to == s.offset) {
      spans[spans.length - 1] = StateSpan(state: state, from: last.from, to: next.offset);
    } else {
      spans.add(StateSpan(state: state, from: s.offset, to: next.offset));
    }
  }
  return spans;
}

/// ヘルスケアから読んだ心拍 1 回分。
class HeartRateSample {
  const HeartRateSample({required this.time, required this.bpm});

  final DateTime time;
  final double bpm;
}

/// 心拍の平均と最大。平均は測った回の単純な平均で、時間の長さでは重みを付けない。
class HeartRateSummary {
  const HeartRateSummary({required this.average, required this.max, required this.count});

  final double average;
  final double max;
  final int count;

  static HeartRateSummary? of(List<HeartRateSample> samples) {
    if (samples.isEmpty) return null;
    var sum = 0.0;
    var max = 0.0;
    for (final s in samples) {
      sum += s.bpm;
      if (s.bpm > max) max = s.bpm;
    }
    return HeartRateSummary(average: sum / samples.length, max: max, count: samples.length);
  }
}
