import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:workout_tracker/data/repositories/supabase/supabase_exercise_master_repository.dart';
import 'package:workout_tracker/data/repositories/supabase/supabase_workout_session_repository.dart';
import 'package:workout_tracker/data/repositories/supabase/supabase_workout_set_repository.dart';
import '../../../helpers/fake_postgrest.dart';

const _createdAt = '2026-01-01T00:00:00+00:00';

List<Map<String, dynamic>> setRows(int count) => [
  for (var i = 1; i <= count; i++)
    {
      'setId': i,
      'sessionId': i,
      'exerciseId': 1,
      'setOrder': 0,
      'weightKg': 60,
      'reps': 10,
      'rir': 2,
      'createdAt': _createdAt,
    },
];

List<Map<String, dynamic>> sessionRows(int count) => [
  for (var i = 1; i <= count; i++)
    {
      'sessionId': i,
      'date': _createdAt,
      'focusLevel': 3,
      'memo': null,
      'createdAt': _createdAt,
    },
];

List<Map<String, dynamic>> exerciseRows(int count) => [
  for (var i = 1; i <= count; i++)
    {'exerciseId': i, 'name': '種目$i', 'sortOrder': i, 'createdAt': _createdAt},
];

void main() {
  late FakePostgrest server;

  /// サーバー側の上限（既定1000行）つきで、[rows] を返すサーバーを立てる
  void serve(List<Map<String, dynamic>> rows, {int maxRows = 1000}) {
    server = FakePostgrest(
      (req) => rowsResponse(req, rows, maxRows: maxRows),
    );
  }

  tearDown(() async {
    await server.dispose();
  });

  group('件数の上限を超える findAll', () {
    test('セット: 2500件をすべて、重複なく取得する', () async {
      serve(setRows(2500));

      final sets = await SupabaseWorkoutSetRepository(server.client).findAll();

      expect(sets.map((s) => s.setId), List.generate(2500, (i) => i + 1));
      expect(server.requests.map((r) => r.query('offset')), [
        '0',
        '1000',
        '2000',
        '2500',
      ]);
    });

    test('セット: サーバーの上限がページより小さくても欠けない', () async {
      serve(setRows(1200), maxRows: 500);

      final sets = await SupabaseWorkoutSetRepository(server.client).findAll();

      expect(sets, hasLength(1200));
    });

    test('セット: ちょうど1000件', () async {
      serve(setRows(1000));

      final sets = await SupabaseWorkoutSetRepository(server.client).findAll();

      expect(sets, hasLength(1000));
      expect(server.requests, hasLength(2));
    });

    test('セット: 0件なら1回の問い合わせで終わる', () async {
      serve([]);

      final sets = await SupabaseWorkoutSetRepository(server.client).findAll();

      expect(sets, isEmpty);
      expect(server.requests, hasLength(1));
    });

    test('セッション: 1500件をすべて取得する', () async {
      serve(sessionRows(1500));

      final sessions = await SupabaseWorkoutSessionRepository(
        server.client,
      ).findAll();

      expect(sessions, hasLength(1500));
    });

    test('種目: 1500件をすべて取得する', () async {
      serve(exerciseRows(1500));

      final exercises = await SupabaseExerciseMasterRepository(
        server.client,
      ).findAll();

      expect(exercises, hasLength(1500));
    });
  });

  group('ページをまたいでも崩れない並び順を指定する', () {
    test('セットは setId 順', () async {
      serve([]);

      await SupabaseWorkoutSetRepository(server.client).findAll();

      expect(server.last.query('order'), startsWith('setId.asc'));
    });

    test('セッションは日付の降順で、同じ日は sessionId で決める', () async {
      serve([]);

      await SupabaseWorkoutSessionRepository(server.client).findAll();

      final order = server.last.query('order')!.split(',');
      expect(order.first, startsWith('date.desc'));
      expect(order.last, startsWith('sessionId.desc'));
    });

    test('種目は sortOrder 順で、同じ値は exerciseId で決める', () async {
      serve([]);

      await SupabaseExerciseMasterRepository(server.client).findAll();

      final order = server.last.query('order')!.split(',');
      expect(order.first, startsWith('sortOrder.asc'));
      expect(order.last, startsWith('exerciseId.asc'));
    });
  });

  test('2ページ目で失敗したら、途中までの結果は返さず例外にする', () async {
    final rows = setRows(1500);
    server = FakePostgrest(
      (req) => req.query('offset') == '0'
          ? rowsResponse(req, rows, maxRows: 1000)
          : errorResponse(status: 500, code: 'XX000'),
    );

    await expectLater(
      SupabaseWorkoutSetRepository(server.client).findAll(),
      throwsA(isA<PostgrestException>()),
    );
  });
}
