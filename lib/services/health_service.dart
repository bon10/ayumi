/// ワークアウトをヘルスケアへ書き込む。iOS はヘルスケア（HealthKit）、Android はヘルスコネクト。
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:health/health.dart';

import '../domain/workout_detail.dart';
import '../domain/workout_record.dart';

enum HealthWriteResult { written, notAuthorized, unavailable, failed }

class HealthService {
  final Health _health = Health();
  bool _configured = false;

  /// ワークアウトと一緒に距離も書き込むので、両方の書き込み許可を求める。
  /// 距離の種類は iOS とヘルスコネクトで名前が違う。
  List<HealthDataType> get _types => [
    HealthDataType.WORKOUT,
    Platform.isAndroid ? HealthDataType.DISTANCE_DELTA : HealthDataType.DISTANCE_WALKING_RUNNING,
  ];

  Future<void> _configure() async {
    if (_configured) return;
    await _health.configure();
    _configured = true;
  }

  /// Android でヘルスコネクトが入っていないときは false。
  Future<bool> isAvailable() async {
    await _configure();
    return _health.isHealthConnectAvailable();
  }

  /// Android でヘルスコネクトを入れるためにストアを開く。
  Future<void> install() => _health.installHealthConnect();

  Future<bool> requestAuthorization() async {
    await _configure();
    if (!await isAvailable()) return false;
    try {
      return await _health.requestAuthorization(
        _types,
        permissions: _types.map((_) => HealthDataAccess.WRITE).toList(),
      );
    } catch (e) {
      debugPrint('HealthService.requestAuthorization: $e');
      return false;
    }
  }

  /// [start] から [end] までに記録された心拍を、古い順に返す。
  ///
  /// スマートウォッチなどが測ってヘルスケアに入れた心拍を、ワークアウトと同じ時間帯で読む。
  /// ヘルスケアが使えないとき、または読み取りが許可されなかったときは null。
  Future<List<HeartRateSample>?> readHeartRate(DateTime start, DateTime end) async {
    await _configure();
    if (!await isAvailable()) return null;
    try {
      final ok = await _health.requestAuthorization([HealthDataType.HEART_RATE], permissions: [HealthDataAccess.READ]);
      if (!ok) return null;
      final points = await _health.getHealthDataFromTypes(
        types: [HealthDataType.HEART_RATE],
        startTime: start,
        endTime: end,
      );
      final samples = [
        for (final p in points)
          if (p.value is NumericHealthValue)
            HeartRateSample(time: p.dateFrom, bpm: (p.value as NumericHealthValue).numericValue.toDouble()),
      ]..sort((a, b) => a.time.compareTo(b.time));
      return samples;
    } catch (e) {
      debugPrint('HealthService.readHeartRate: $e');
      return null;
    }
  }

  /// [r] を 1 件のワークアウトとして書き込む。ランの距離がウォーク以上ならランニング、それ以外はウォーキングにする。
  Future<HealthWriteResult> writeWorkout(WorkoutRecord r) async {
    await _configure();
    if (!await isAvailable()) return HealthWriteResult.unavailable;
    if (!await requestAuthorization()) return HealthWriteResult.notAuthorized;
    try {
      final ok = await _health.writeWorkoutData(
        activityType: r.runDistance >= r.walkDistance
            ? HealthWorkoutActivityType.RUNNING
            : HealthWorkoutActivityType.WALKING,
        start: r.startedAt,
        end: r.endedAt,
        totalDistance: r.totalDistance.round(),
        totalDistanceUnit: HealthDataUnit.METER,
        title: 'Ayumi: ${r.menuName}',
        // iOS は manual か automatic しか受け付けない。Android は GPS で計測したことを示す active にする。
        recordingMethod: Platform.isAndroid ? RecordingMethod.active : RecordingMethod.automatic,
      );
      return ok ? HealthWriteResult.written : HealthWriteResult.failed;
    } catch (e) {
      debugPrint('HealthService.writeWorkout: $e');
      return HealthWriteResult.failed;
    }
  }
}
