/// 画面から使うサービスと状態。
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/app_settings.dart';
import '../data/workout_repository.dart';
import '../domain/workout_record.dart';
import '../services/alert_service.dart';
import '../services/health_service.dart';
import '../services/location_service.dart';

final settingsStoreProvider = Provider((ref) => SettingsStore());
final workoutRepositoryProvider = Provider((ref) => WorkoutRepository());
final locationServiceProvider = Provider((ref) => LocationService());
final alertServiceProvider = Provider((ref) => AlertService());
final healthServiceProvider = Provider((ref) => HealthService());

class SettingsNotifier extends AsyncNotifier<AppSettings> {
  @override
  Future<AppSettings> build() => ref.read(settingsStoreProvider).load();

  Future<void> save(AppSettings s) async {
    state = AsyncData(s);
    await ref.read(settingsStoreProvider).save(s);
  }
}

final settingsProvider = AsyncNotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);

/// 保存したワークアウト（新しい順）。
class WorkoutsNotifier extends AsyncNotifier<List<WorkoutRecord>> {
  @override
  Future<List<WorkoutRecord>> build() => ref.read(workoutRepositoryProvider).all();

  Future<void> reload() async {
    state = AsyncData(await ref.read(workoutRepositoryProvider).all());
  }

  Future<void> delete(int id) async {
    await ref.read(workoutRepositoryProvider).delete(id);
    await reload();
  }
}

final workoutsProvider = AsyncNotifierProvider<WorkoutsNotifier, List<WorkoutRecord>>(WorkoutsNotifier.new);
