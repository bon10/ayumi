/// ワークアウトの記録と経路を端末内の SQLite に保存する。
library;

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../domain/workout_record.dart';
import '../domain/workout_tracker.dart';

class WorkoutRepository {
  Database? _db;

  Future<Database> _open() async {
    final existing = _db;
    if (existing != null) return existing;
    final path = p.join(await getDatabasesPath(), 'ayumi.db');
    final db = await openDatabase(
      path,
      version: 2,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onUpgrade: (db, from, _) async {
        // 版 2：詳細画面で高低差とラン／ウォークの推移を出すため、経路の点に高度・動き・区切りを足した。
        // 版 1 で保存した点はこれらが null のまま残る。
        if (from < 2) {
          await db.execute('ALTER TABLE route_points ADD COLUMN altitude REAL');
          await db.execute('ALTER TABLE route_points ADD COLUMN altitude_accuracy REAL');
          await db.execute('ALTER TABLE route_points ADD COLUMN move_state TEXT');
          await db.execute('ALTER TABLE route_points ADD COLUMN segment INTEGER');
        }
      },
      onCreate: (db, _) async {
        await db.execute('''
          CREATE TABLE workouts (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            started_at INTEGER NOT NULL,
            ended_at INTEGER NOT NULL,
            menu_name TEXT NOT NULL,
            total_distance REAL NOT NULL,
            run_distance REAL NOT NULL,
            walk_distance REAL NOT NULL,
            active_ms INTEGER NOT NULL,
            run_ms INTEGER NOT NULL,
            walk_ms INTEGER NOT NULL,
            health_synced INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await db.execute('CREATE INDEX workouts_started_at ON workouts(started_at)');
        // 経路。詳細画面のペース・高度の推移に使う。
        await db.execute('''
          CREATE TABLE route_points (
            workout_id INTEGER NOT NULL REFERENCES workouts(id) ON DELETE CASCADE,
            seq INTEGER NOT NULL,
            latitude REAL NOT NULL,
            longitude REAL NOT NULL,
            time INTEGER NOT NULL,
            altitude REAL,
            altitude_accuracy REAL,
            move_state TEXT,
            segment INTEGER,
            PRIMARY KEY (workout_id, seq)
          )
        ''');
      },
    );
    _db = db;
    return db;
  }

  Future<WorkoutRecord> insert(WorkoutRecord r, List<RoutePoint> route) async {
    final db = await _open();
    late int id;
    await db.transaction((txn) async {
      id = await txn.insert('workouts', _toRow(r));
      final batch = txn.batch();
      for (var i = 0; i < route.length; i++) {
        final rp = route[i];
        final pt = rp.point;
        batch.insert('route_points', {
          'workout_id': id,
          'seq': i,
          'latitude': pt.latitude,
          'longitude': pt.longitude,
          'time': pt.time.millisecondsSinceEpoch,
          'altitude': pt.altitude,
          'altitude_accuracy': pt.altitudeAccuracy,
          'move_state': rp.state?.name,
          'segment': rp.segment,
        });
      }
      await batch.commit(noResult: true);
    });
    return r.copyWith(id: id);
  }

  Future<List<WorkoutRecord>> all() async {
    final db = await _open();
    final rows = await db.query('workouts', orderBy: 'started_at DESC');
    return rows.map(_fromRow).toList();
  }

  /// [workoutId] の経路を記録した順に返す。
  Future<List<RoutePoint>> routeOf(int workoutId) async {
    final db = await _open();
    final rows = await db.query('route_points', where: 'workout_id = ?', whereArgs: [workoutId], orderBy: 'seq');
    return [
      for (final row in rows)
        RoutePoint(
          point: TrackPoint(
            latitude: (row['latitude'] as num).toDouble(),
            longitude: (row['longitude'] as num).toDouble(),
            time: DateTime.fromMillisecondsSinceEpoch(row['time'] as int),
            altitude: (row['altitude'] as num?)?.toDouble(),
            altitudeAccuracy: (row['altitude_accuracy'] as num?)?.toDouble(),
          ),
          state: MoveState.values.asNameMap()[row['move_state']],
          segment: row['segment'] as int? ?? 0,
        ),
    ];
  }

  Future<void> markHealthSynced(int id) async {
    final db = await _open();
    await db.update('workouts', {'health_synced': 1}, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> delete(int id) async {
    final db = await _open();
    await db.delete('workouts', where: 'id = ?', whereArgs: [id]);
  }

  static Map<String, Object?> _toRow(WorkoutRecord r) => {
    'started_at': r.startedAt.millisecondsSinceEpoch,
    'ended_at': r.endedAt.millisecondsSinceEpoch,
    'menu_name': r.menuName,
    'total_distance': r.totalDistance,
    'run_distance': r.runDistance,
    'walk_distance': r.walkDistance,
    'active_ms': r.activeDuration.inMilliseconds,
    'run_ms': r.runDuration.inMilliseconds,
    'walk_ms': r.walkDuration.inMilliseconds,
    'health_synced': r.healthSynced ? 1 : 0,
  };

  static WorkoutRecord _fromRow(Map<String, Object?> row) => WorkoutRecord(
    id: row['id'] as int,
    startedAt: DateTime.fromMillisecondsSinceEpoch(row['started_at'] as int),
    endedAt: DateTime.fromMillisecondsSinceEpoch(row['ended_at'] as int),
    menuName: row['menu_name'] as String,
    totalDistance: (row['total_distance'] as num).toDouble(),
    runDistance: (row['run_distance'] as num).toDouble(),
    walkDistance: (row['walk_distance'] as num).toDouble(),
    activeDuration: Duration(milliseconds: row['active_ms'] as int),
    runDuration: Duration(milliseconds: row['run_ms'] as int),
    walkDuration: Duration(milliseconds: row['walk_ms'] as int),
    healthSynced: (row['health_synced'] as int) == 1,
  );
}
