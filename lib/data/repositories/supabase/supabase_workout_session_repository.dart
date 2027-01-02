import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/jst.dart';
import '../../database/app_database.dart';
import '../interface/set_input.dart';
import '../interface/workout_session_repository.dart';
import 'fetch_all_rows.dart';

class SupabaseWorkoutSessionRepository implements WorkoutSessionRepository {
  final SupabaseClient _client;

  SupabaseWorkoutSessionRepository(this._client);

  WorkoutSession _fromMap(Map<String, dynamic> m) {
    return WorkoutSession(
      sessionId: m['sessionId'] as int,
      date: parseServerDate(m['date'] as String),
      focusLevel: m['focusLevel'] as int,
      memo: m['memo'] as String?,
      createdAt: parseServerTimestamp(m['createdAt'] as String),
    );
  }

  @override
  Future<List<WorkoutSession>> findAll() async {
    final rows = await fetchAllRows(
      (from, to) => _client
          .from('workout_sessions')
          .select()
          .order('date', ascending: false)
          .order('sessionId', ascending: false)
          .range(from, to),
    );
    return rows.map(_fromMap).toList();
  }

  @override
  Future<List<WorkoutSession>> findByDateRange({
    DateTime? from,
    DateTime? to,
  }) async {
    final rows = await fetchAllRows((start, end) {
      var query = _client.from('workout_sessions').select();
      if (from != null) query = query.gte('date', toServerDate(from));
      if (to != null) query = query.lt('date', toServerDate(to));
      return query
          .order('date', ascending: false)
          .order('sessionId', ascending: false)
          .range(start, end);
    });
    return rows.map(_fromMap).toList();
  }

  @override
  Future<List<DateTime>> findAllDates() async {
    final rows = await fetchAllRows(
      (start, end) => _client
          .from('workout_sessions')
          .select('date')
          .order('date', ascending: false)
          .order('sessionId', ascending: false)
          .range(start, end),
    );
    return [for (final r in rows) parseServerDate(r['date'] as String)];
  }

  @override
  Future<WorkoutSession?> findById(int sessionId) async {
    final row = await _client
        .from('workout_sessions')
        .select()
        .eq('sessionId', sessionId)
        .maybeSingle();
    return row == null ? null : _fromMap(row);
  }

  @override
  Future<int> insert({
    required DateTime date,
    required int focusLevel,
    String? memo,
  }) async {
    final row = await _client
        .from('workout_sessions')
        .insert({
          'date': toServerDate(date),
          'focusLevel': focusLevel,
          'memo': memo,
          'createdAt': serverTimestampNow(),
        })
        .select('sessionId')
        .single();
    return row['sessionId'] as int;
  }

  @override
  Future<void> update({
    required int sessionId,
    required DateTime date,
    required int focusLevel,
    String? memo,
  }) async {
    await _client
        .from('workout_sessions')
        .update({
          'date': toServerDate(date),
          'focusLevel': focusLevel,
          'memo': memo,
        })
        .eq('sessionId', sessionId);
  }

  @override
  Future<void> delete(int sessionId) async {
    await _client.from('workout_sessions').delete().eq('sessionId', sessionId);
  }

  @override
  Future<int> createSessionWithSets({
    required DateTime date,
    required int focusLevel,
    String? memo,
    required List<SetInput> sets,
  }) async {
    final sessionId = await _client.rpc(
      'create_session_with_sets',
      params: {
        'p_date': toServerDate(date),
        'p_focus_level': focusLevel,
        'p_memo': memo,
        'p_sets': sets.map((s) => s.toJson()).toList(),
      },
    );
    return sessionId as int;
  }

  @override
  Future<void> updateSessionWithSets({
    required int sessionId,
    required DateTime date,
    required int focusLevel,
    String? memo,
    required List<SetInput> sets,
  }) async {
    await _client.rpc(
      'update_session_with_sets',
      params: {
        'p_session_id': sessionId,
        'p_date': toServerDate(date),
        'p_focus_level': focusLevel,
        'p_memo': memo,
        'p_sets': sets.map((s) => s.toJson()).toList(),
      },
    );
  }
}
