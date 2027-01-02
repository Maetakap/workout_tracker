import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/jst.dart';
import '../../database/app_database.dart';
import '../interface/workout_set_repository.dart';
import 'fetch_all_rows.dart';

class SupabaseWorkoutSetRepository implements WorkoutSetRepository {
  final SupabaseClient _client;

  SupabaseWorkoutSetRepository(this._client);

  WorkoutSet _fromMap(Map<String, dynamic> m) {
    return WorkoutSet(
      setId: m['setId'] as int,
      sessionId: m['sessionId'] as int,
      exerciseId: m['exerciseId'] as int,
      setOrder: m['setOrder'] as int,
      weightKg: (m['weightKg'] as num).toDouble(),
      reps: m['reps'] as int,
      rir: m['rir'] as int,
      createdAt: parseServerTimestamp(m['createdAt'] as String),
    );
  }

  @override
  Future<List<WorkoutSet>> findBySessionId(int sessionId) async {
    final rows = await _client
        .from('workout_sets')
        .select()
        .eq('sessionId', sessionId)
        .order('setOrder', ascending: true);
    return rows.map(_fromMap).toList();
  }

  @override
  Future<void> deleteBySessionId(int sessionId) async {
    await _client.from('workout_sets').delete().eq('sessionId', sessionId);
  }

  /// URLが長くなりすぎないように、IDをこの件数ずつに分けて問い合わせる
  static const _idChunkSize = 200;

  @override
  Future<List<WorkoutSet>> findBySessionIds(List<int> sessionIds) async {
    final rows = <Map<String, dynamic>>[];
    for (var i = 0; i < sessionIds.length; i += _idChunkSize) {
      final chunk = sessionIds.sublist(
        i,
        min(i + _idChunkSize, sessionIds.length),
      );
      rows.addAll(
        await fetchAllRows(
          (from, to) => _client
              .from('workout_sets')
              .select()
              .inFilter('sessionId', chunk)
              .order('setId', ascending: true)
              .range(from, to),
        ),
      );
    }
    return rows.map(_fromMap).toList();
  }

  @override
  Future<List<WorkoutSet>> findAll() async {
    final rows = await fetchAllRows(
      (from, to) => _client
          .from('workout_sets')
          .select()
          .order('setId', ascending: true)
          .range(from, to),
    );
    return rows.map(_fromMap).toList();
  }
}
