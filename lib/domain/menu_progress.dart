/// メニューのどの区間にいるかを、経過時間と距離から進める。
library;

import 'training_menu.dart';

/// [MenuProgress.update] で起きたこと。
enum MenuEvent {
  /// 次の区間へ進んだ。
  segmentChanged,

  /// 最後の区間を終えた。以降は自由に続けられる。
  completed,
}

class MenuProgress {
  MenuProgress(this.menu);

  final TrainingMenu menu;

  int _index = 0;
  Duration _segmentStartElapsed = Duration.zero;
  double _segmentStartDistance = 0;
  Duration _elapsed = Duration.zero;
  double _distance = 0;
  bool _completed = false;

  /// 今の区間の番号（0 始まり）。メニューを終えたあとは [segmentCount] と同じ。
  int get index => _index;
  int get segmentCount => menu.segments.length;
  bool get isCompleted => _completed;

  /// 今の区間。メニューを終えたあとは null。
  MenuSegment? get current => _completed ? null : menu.segments[_index];

  /// 次の区間。無ければ null。
  MenuSegment? get next => !_completed && _index + 1 < segmentCount ? menu.segments[_index + 1] : null;

  /// 今の区間を始めたときの経過時間。
  Duration get segmentStartElapsed => _segmentStartElapsed;

  Duration get segmentElapsed => _elapsed - _segmentStartElapsed;
  double get segmentDistance => _distance - _segmentStartDistance;

  /// 今の区間の残り。時間の区間は秒、距離の区間は m。自由な区間やメニュー終了後は null。
  double? get remaining {
    final seg = current;
    if (seg == null) return null;
    switch (seg.goal) {
      case SegmentGoal.time:
        return (seg.goalValue - segmentElapsed.inMilliseconds / 1000).clamp(0, double.infinity);
      case SegmentGoal.distance:
        return (seg.goalValue - segmentDistance).clamp(0, double.infinity);
      case SegmentGoal.open:
        return null;
    }
  }

  /// 今の区間の進み具合（0〜1）。自由な区間やメニュー終了後は null。
  double? get segmentRatio {
    final seg = current;
    final rem = remaining;
    if (seg == null || rem == null || seg.goalValue <= 0) return null;
    return 1 - rem / seg.goalValue;
  }

  /// 一時停止を除いた経過時間 [elapsed] と、走った・歩いた距離の合計 [distance] で進める。
  ///
  /// 1 回の呼び出しで複数の区間を終えることがある（バックグラウンドから戻ったときなど）。
  /// そのときも起きたことは 1 つにまとめて返す。
  MenuEvent? update({required Duration elapsed, required double distance}) {
    _elapsed = elapsed;
    _distance = distance;
    if (_completed) return null;

    var changed = false;
    while (!_completed && _reachedGoal(menu.segments[_index])) {
      final seg = menu.segments[_index];
      // 区間の終わりちょうどを次の区間の始まりにする。超えた分を次の区間に持ち越すため。
      if (seg.goal == SegmentGoal.time) {
        _segmentStartElapsed += Duration(milliseconds: (seg.goalValue * 1000).round());
        _segmentStartDistance = distance;
      } else {
        _segmentStartDistance += seg.goalValue;
        _segmentStartElapsed = elapsed;
      }
      _index++;
      changed = true;
      if (_index >= segmentCount) _completed = true;
    }
    if (_completed && changed) return MenuEvent.completed;
    return changed ? MenuEvent.segmentChanged : null;
  }

  bool _reachedGoal(MenuSegment seg) {
    switch (seg.goal) {
      case SegmentGoal.time:
        return segmentElapsed.inMilliseconds >= seg.goalValue * 1000;
      case SegmentGoal.distance:
        return segmentDistance >= seg.goalValue;
      case SegmentGoal.open:
        return false;
    }
  }

  /// 今の区間を飛ばして次へ進む。
  MenuEvent? skip() {
    if (_completed) return null;
    _segmentStartElapsed = _elapsed;
    _segmentStartDistance = _distance;
    _index++;
    if (_index >= segmentCount) {
      _completed = true;
      return MenuEvent.completed;
    }
    return MenuEvent.segmentChanged;
  }
}
