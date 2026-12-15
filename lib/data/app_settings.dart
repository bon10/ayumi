/// 利用者が設定画面で変える値。端末内（shared_preferences）に保存する。
library;

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/training_menu.dart';

class AppSettings {
  const AppSettings({
    this.runThresholdSecPerKm = 570,
    this.runPaceFastest = 390,
    this.runPaceSlowest = 540,
    this.paceAlertsEnabled = true,
    this.paceAlertsInFree = false,
    this.segmentAlertsEnabled = true,
    this.healthSyncEnabled = true,
  });

  /// これより速いペースをラン、遅いペースをウォークとして距離を分ける（秒/km）。既定 9:30/km。
  final double runThresholdSecPerKm;

  /// ラン区間で通知の基準にするペースの範囲（秒/km）。既定 6:30〜9:00/km。
  final double runPaceFastest;
  final double runPaceSlowest;

  /// ペースが範囲を外れたときにバイブと通知で知らせるか。
  final bool paceAlertsEnabled;

  /// フリーでもラン区間の範囲でペースを知らせるか。
  final bool paceAlertsInFree;

  /// インターバルの区間が切り替わったときにバイブと通知で知らせるか。
  final bool segmentAlertsEnabled;

  /// 終了したワークアウトをヘルスケアへ書き込むか。
  final bool healthSyncEnabled;

  PaceRange get defaultRunRange => PaceRange(fastest: runPaceFastest, slowest: runPaceSlowest);

  AppSettings copyWith({
    double? runThresholdSecPerKm,
    double? runPaceFastest,
    double? runPaceSlowest,
    bool? paceAlertsEnabled,
    bool? paceAlertsInFree,
    bool? segmentAlertsEnabled,
    bool? healthSyncEnabled,
  }) => AppSettings(
    runThresholdSecPerKm: runThresholdSecPerKm ?? this.runThresholdSecPerKm,
    runPaceFastest: runPaceFastest ?? this.runPaceFastest,
    runPaceSlowest: runPaceSlowest ?? this.runPaceSlowest,
    paceAlertsEnabled: paceAlertsEnabled ?? this.paceAlertsEnabled,
    paceAlertsInFree: paceAlertsInFree ?? this.paceAlertsInFree,
    segmentAlertsEnabled: segmentAlertsEnabled ?? this.segmentAlertsEnabled,
    healthSyncEnabled: healthSyncEnabled ?? this.healthSyncEnabled,
  );
}

class SettingsStore {
  static const _kThreshold = 'runThresholdSecPerKm';
  static const _kFastest = 'runPaceFastest';
  static const _kSlowest = 'runPaceSlowest';
  static const _kPaceAlerts = 'paceAlertsEnabled';
  static const _kPaceAlertsFree = 'paceAlertsInFree';
  static const _kSegmentAlerts = 'segmentAlertsEnabled';
  static const _kHealth = 'healthSyncEnabled';

  Future<AppSettings> load() async {
    final p = await SharedPreferences.getInstance();
    const d = AppSettings();
    return AppSettings(
      runThresholdSecPerKm: p.getDouble(_kThreshold) ?? d.runThresholdSecPerKm,
      runPaceFastest: p.getDouble(_kFastest) ?? d.runPaceFastest,
      runPaceSlowest: p.getDouble(_kSlowest) ?? d.runPaceSlowest,
      paceAlertsEnabled: p.getBool(_kPaceAlerts) ?? d.paceAlertsEnabled,
      paceAlertsInFree: p.getBool(_kPaceAlertsFree) ?? d.paceAlertsInFree,
      segmentAlertsEnabled: p.getBool(_kSegmentAlerts) ?? d.segmentAlertsEnabled,
      healthSyncEnabled: p.getBool(_kHealth) ?? d.healthSyncEnabled,
    );
  }

  Future<void> save(AppSettings s) async {
    final p = await SharedPreferences.getInstance();
    await p.setDouble(_kThreshold, s.runThresholdSecPerKm);
    await p.setDouble(_kFastest, s.runPaceFastest);
    await p.setDouble(_kSlowest, s.runPaceSlowest);
    await p.setBool(_kPaceAlerts, s.paceAlertsEnabled);
    await p.setBool(_kPaceAlertsFree, s.paceAlertsInFree);
    await p.setBool(_kSegmentAlerts, s.segmentAlertsEnabled);
    await p.setBool(_kHealth, s.healthSyncEnabled);
  }
}
