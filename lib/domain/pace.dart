/// ペース（1km あたりの秒数）と速度・距離・時間の換算と表示。
library;

/// 速度 [speedMps]（m/秒）をペース（秒/km）に換算する。止まっているときは null。
double? paceFromSpeed(double speedMps) {
  if (speedMps <= 0) return null;
  return 1000 / speedMps;
}

/// ペース [secPerKm]（秒/km）を速度（m/秒）に換算する。
double speedFromPace(double secPerKm) => 1000 / secPerKm;

/// ペースを「4:00」の形で表す。値が無いとき、または 1km に 60 分以上かかる遅さのときは「--:--」。
String formatPace(double? secPerKm) {
  if (secPerKm == null || secPerKm.isNaN || secPerKm >= 3600) return '--:--';
  final total = secPerKm.round();
  final m = total ~/ 60;
  final s = total % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}

/// 距離（m）を km 単位で小数 2 桁にする。
String formatKm(double meters) => (meters / 1000).toStringAsFixed(2);

/// 時間を「1:02:03」または「2:03」の形で表す。
String formatDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes % 60;
  final s = d.inSeconds % 60;
  final ss = s.toString().padLeft(2, '0');
  if (h > 0) return '$h:${m.toString().padLeft(2, '0')}:$ss';
  return '$m:$ss';
}
