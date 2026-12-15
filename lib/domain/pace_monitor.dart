/// 現在のペースが範囲を外れ続けたときに、通知するかどうかを決める。
library;

import 'training_menu.dart';

enum PaceAlert {
  tooFast('ペースが速すぎます'),
  tooSlow('ペースが遅すぎます');

  const PaceAlert(this.message);
  final String message;
}

class PaceMonitor {
  PaceMonitor({
    this.grace = const Duration(seconds: 10),
    this.cooldown = const Duration(seconds: 30),
    this.settleAfterSegmentStart = const Duration(seconds: 20),
  });

  /// 範囲外がこの時間続いたら通知する。信号待ちや GPS の揺れで一瞬外れただけで通知しないため。
  final Duration grace;

  /// 同じ向きの通知を、前の通知からこの時間は繰り返さない。
  final Duration cooldown;

  /// 区間が始まってからこの時間は判定しない。歩きから走りに切り替えて速度が上がるまでの間に通知しないため。
  final Duration settleAfterSegmentStart;

  PaceAlert? _outSide;
  DateTime? _outSince;
  PaceAlert? _lastAlert;
  DateTime? _lastAlertAt;

  void reset() {
    _outSide = null;
    _outSince = null;
    _lastAlert = null;
    _lastAlertAt = null;
  }

  /// [now] 時点のペース [paceSecPerKm] を [range] と比べ、通知すべきなら向きを返す。
  ///
  /// 止まっている（[paceSecPerKm] が null）ときは判定しない。
  PaceAlert? evaluate({
    required DateTime now,
    required double? paceSecPerKm,
    required PaceRange? range,
    required DateTime segmentStartedAt,
  }) {
    if (range == null || range.isEmpty || paceSecPerKm == null) {
      _clearOut();
      return null;
    }
    if (now.difference(segmentStartedAt) < settleAfterSegmentStart) {
      _clearOut();
      return null;
    }

    final side = _sideOf(paceSecPerKm, range);
    if (side == null) {
      _clearOut();
      return null;
    }
    if (_outSide != side) {
      _outSide = side;
      _outSince = now;
    }
    if (now.difference(_outSince!) < grace) return null;

    final last = _lastAlertAt;
    if (_lastAlert == side && last != null && now.difference(last) < cooldown) return null;
    _lastAlert = side;
    _lastAlertAt = now;
    return side;
  }

  void _clearOut() {
    _outSide = null;
    _outSince = null;
  }

  static PaceAlert? _sideOf(double pace, PaceRange range) {
    final fastest = range.fastest;
    final slowest = range.slowest;
    if (fastest != null && pace < fastest) return PaceAlert.tooFast;
    if (slowest != null && pace > slowest) return PaceAlert.tooSlow;
    return null;
  }
}
