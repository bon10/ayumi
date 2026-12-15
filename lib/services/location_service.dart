/// 端末の GPS から位置を受け取る。画面を消している間も受け取り続ける設定にする。
library;

import 'dart:io';

import 'package:geolocator/geolocator.dart';

import '../domain/workout_tracker.dart';

enum LocationReadiness { ready, serviceDisabled, denied, deniedForever }

class LocationService {
  /// 位置の利用許可を確かめ、まだなら求める。
  Future<LocationReadiness> ensurePermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) return LocationReadiness.serviceDisabled;
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    switch (perm) {
      case LocationPermission.denied:
        return LocationReadiness.denied;
      case LocationPermission.deniedForever:
        return LocationReadiness.deniedForever;
      case LocationPermission.whileInUse:
      case LocationPermission.always:
      case LocationPermission.unableToDetermine:
        return LocationReadiness.ready;
    }
  }

  Future<bool> openSettings() => Geolocator.openAppSettings();

  /// 位置の流れ。購読をやめると GPS も止まる。
  Stream<TrackPoint> watch() {
    final LocationSettings settings;
    if (Platform.isAndroid) {
      settings = AndroidSettings(
        accuracy: LocationAccuracy.best,
        distanceFilter: 0,
        intervalDuration: const Duration(seconds: 1),
        // Android は前面サービスにしないと、画面を消すと位置が届かなくなる。
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'Ayumi で記録中',
          notificationText: '走った・歩いた距離を記録しています',
          notificationChannelName: '記録中',
          enableWakeLock: true,
          setOngoing: true,
        ),
      );
    } else if (Platform.isIOS) {
      settings = AppleSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        activityType: ActivityType.fitness,
        distanceFilter: 0,
        // 立ち止まったときに iOS が位置の更新を止めると、再開しないまま記録が途切れるため止めさせない。
        pauseLocationUpdatesAutomatically: false,
        showBackgroundLocationIndicator: true,
        allowBackgroundLocationUpdates: true,
      );
    } else {
      settings = const LocationSettings(accuracy: LocationAccuracy.best);
    }
    return Geolocator.getPositionStream(locationSettings: settings).map(
      (pos) => TrackPoint(
        latitude: pos.latitude,
        longitude: pos.longitude,
        time: pos.timestamp,
        accuracy: pos.accuracy,
        // geolocator は高度もその誤差も、得られないときは 0 を返す。標高 0 m の点と区別できないため、
        // 誤差が 0 以下の点は高度が無いものとして扱う（iOS も誤差が 0 以下の高度は無効としている）。
        altitude: pos.altitudeAccuracy > 0 ? pos.altitude : null,
        altitudeAccuracy: pos.altitudeAccuracy > 0 ? pos.altitudeAccuracy : null,
      ),
    );
  }
}
