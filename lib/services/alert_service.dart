/// 走っている間の知らせ（バイブと通知）。
///
/// 画面を見ずに区別できるよう、知らせの種類ごとにバイブの振動パターンを変える。
/// アプリが裏にあるときや画面が消えているときは通知でも知らせる。
library;

import 'dart:typed_data';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:vibration/vibration.dart';

enum AlertKind {
  /// 速すぎる：短く 2 回。
  tooFast([0, 150, 120, 150]),

  /// 遅すぎる：長く 1 回。
  tooSlow([0, 700]),

  /// 区間が切り替わった：短く 3 回。
  segmentChanged([0, 120, 100, 120, 100, 120]),

  /// メニューを終えた：長く 2 回。
  completed([0, 500, 200, 500]);

  const AlertKind(this.pattern);

  /// 待ち時間と振動時間（ミリ秒）を交互に並べたもの。
  final List<int> pattern;
}

class AlertService {
  final _notifications = FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  static const _idBase = 100;

  static const _channelId = 'workout_alerts';

  Future<void> init() async {
    if (_initialized) return;
    await _notifications.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          // 許可は記録を始めるときに [requestPermission] で求める。起動直後にいきなり聞かないため。
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    _initialized = true;
  }

  Future<void> requestPermission() async {
    await init();
    await _notifications
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
    await _notifications
        .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
        ?.requestPermissions(alert: true, sound: true);
  }

  Future<void> notify(AlertKind kind, {required String title, String? body}) async {
    await init();
    if (await Vibration.hasVibrator()) {
      await Vibration.vibrate(pattern: kind.pattern);
    }
    // 同じ種類の知らせは上書きして、通知が溜まらないようにする。
    final id = _idBase + kind.index;
    await _notifications.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          '走行中の知らせ',
          channelDescription: 'ペースの外れや区間の切り替えを知らせます',
          importance: Importance.high,
          priority: Priority.high,
          enableVibration: true,
          vibrationPattern: Int64List.fromList(kind.pattern),
          timeoutAfter: 15000,
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBanner: true,
          presentSound: true,
          interruptionLevel: InterruptionLevel.active,
        ),
      ),
    );
  }
}
