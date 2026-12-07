import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:workout_tracker/data/repositories/supabase/supabase_workout_set_repository.dart';

import '../../../helpers/fake_postgrest.dart';

Map<String, dynamic> setRow({
  int id = 1,
  int sessionId = 1,
  int exerciseId = 1,
  int setOrder = 0,
  num weightKg = 60,
  int reps = 10,
  int rir = 2,
  String createdAt = '2026-11-13T06:00:00+00:00',
}) {
  return {
    'setId': id,
    'sessionId': sessionId,
    'exerciseId': exerciseId,
    'setOrder': setOrder,
    'weightKg': weightKg,
    'reps': reps,
    'rir': rir,
    'createdAt': createdAt,
  };
}

void main() {
  late FakePostgrest server;
  late SupabaseWorkoutSetRepository repo;

  void useServer(Responder responder) {
    server = FakePostgrest(responder);
    repo = SupabaseWorkoutSetRepository(server.client);
  }

  tearDown(() async {
    await server.dispose();
  });

  test('findBySessionId: セッションIDで絞り込み、setOrder昇順で問い合わせる', () async {
    useServer((req) => rowsResponse(req, [setRow(setOrder: 0)]));

    await repo.findBySessionId(7);

    expect(server.last.method, 'GET');
    expect(server.last.path, endsWith('/workout_sets'));
    expect(server.last.query('sessionId'), 'eq.7');
    expect(server.last.query('order'), startsWith('setOrder.asc'));
  });

  test('整数で返ってきた重量も double として読める', () async {
    useServer(
      (req) =>
          rowsResponse(req, [setRow(weightKg: 60), setRow(weightKg: 62.5)]),
    );

    final sets = await repo.findBySessionId(1);

    expect(sets.map((s) => s.weightKg), [60.0, 62.5]);
    expect(sets.first.weightKg, isA<double>());
  });

  test('全フィールドが読め、createdAtはJSTに変換される', () async {
    useServer(
      (req) => rowsResponse(req, [
        setRow(
          id: 3,
          sessionId: 2,
          exerciseId: 5,
          setOrder: 4,
          reps: 8,
          rir: 1,
        ),
      ]),
    );

    final set = (await repo.findAll()).single;

    expect(set.setId, 3);
    expect(set.sessionId, 2);
    expect(set.exerciseId, 5);
    expect(set.setOrder, 4);
    expect(set.reps, 8);
    expect(set.rir, 1);
    expect(set.createdAt, DateTime(2026, 11, 13, 15));
  });

  test('deleteBySessionId: セッションIDで絞り込んで削除する', () async {
    useServer((req) => noContent());

    await repo.deleteBySessionId(7);

    expect(server.last.method, 'DELETE');
    expect(server.last.path, endsWith('/workout_sets'));
    expect(server.last.query('sessionId'), 'eq.7');
  });

  test('サーバーのエラーは例外として伝える', () async {
    useServer((req) => errorResponse());

    await expectLater(repo.findAll(), throwsA(isA<PostgrestException>()));
  });
}
