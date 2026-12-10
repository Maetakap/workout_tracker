import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/data/database/app_database.dart';
import 'package:workout_tracker/features/export/export_data.dart';

ExerciseMaster makeExercise({
  required int id,
  String name = 'ベンチプレス',
  int sortOrder = 0,
}) {
  return ExerciseMaster(
    exerciseId: id,
    name: name,
    sortOrder: sortOrder,
    createdAt: DateTime(2026, 1, 1, 9, 0, 0),
  );
}

WorkoutSession makeSession({required int id, DateTime? date, String? memo}) {
  return WorkoutSession(
    sessionId: id,
    date: date ?? DateTime(2026, 11, 13),
    focusLevel: 4,
    memo: memo,
    createdAt: DateTime(2026, 11, 13, 9, 5, 3),
  );
}

WorkoutSet makeSet({required int id, double weightKg = 60.0}) {
  return WorkoutSet(
    setId: id,
    sessionId: 1,
    exerciseId: 1,
    setOrder: id,
    weightKg: weightKg,
    reps: 10,
    rir: 2,
    createdAt: DateTime(2026, 11, 13, 9, 5, 3),
  );
}

Map<String, dynamic> build({
  List<ExerciseMaster> exercises = const [],
  List<WorkoutSession> sessions = const [],
  List<WorkoutSet> sets = const [],
}) {
  final json = buildExportJson(
    exercises: exercises,
    sessions: sessions,
    sets: sets,
    exportedAt: DateTime(2026, 11, 13, 15, 30, 45),
  );
  return jsonDecode(json) as Map<String, dynamic>;
}

void main() {
  group('buildExportJson', () {
    test('バージョンと書き出し日時（JST）が入る', () {
      final data = build();
      expect(data['version'], exportFormatVersion);
      expect(data['exportedAt'], '2026-11-13T15:30:45+09:00');
    });

    test('データが空でも3つの配列が空で出力される', () {
      final data = build();
      expect(data['exercises'], isEmpty);
      expect(data['sessions'], isEmpty);
      expect(data['sets'], isEmpty);
    });

    test('種目の全フィールドが出力される', () {
      final data = build(
        exercises: [makeExercise(id: 7, name: 'スクワット', sortOrder: 3)],
      );
      final e = (data['exercises'] as List).single as Map<String, dynamic>;
      expect(e, {
        'exerciseId': 7,
        'name': 'スクワット',
        'sortOrder': 3,
        'createdAt': '2026-01-01T09:00:00+09:00',
      });
    });

    test('セッションの日付はJSTの00:00、createdAtはJSTの時刻で出力される', () {
      final data = build(sessions: [makeSession(id: 1, memo: 'メモ')]);
      final s = (data['sessions'] as List).single as Map<String, dynamic>;
      expect(s, {
        'sessionId': 1,
        'date': '2026-11-13T00:00:00+09:00',
        'focusLevel': 4,
        'memo': 'メモ',
        'createdAt': '2026-11-13T09:05:03+09:00',
      });
    });

    test('memoがnullでもキーは残りnullで出力される', () {
      final data = build(sessions: [makeSession(id: 1)]);
      final s = (data['sessions'] as List).single as Map<String, dynamic>;
      expect(s.containsKey('memo'), isTrue);
      expect(s['memo'], isNull);
    });

    test('セットの全フィールドが出力され、小数の重量が保たれる', () {
      final data = build(sets: [makeSet(id: 5, weightKg: 62.5)]);
      final s = (data['sets'] as List).single as Map<String, dynamic>;
      expect(s, {
        'setId': 5,
        'sessionId': 1,
        'exerciseId': 1,
        'setOrder': 5,
        'weightKg': 62.5,
        'reps': 10,
        'rir': 2,
        'createdAt': '2026-11-13T09:05:03+09:00',
      });
    });

    test('順序が入力順に依存しない（種目はsortOrder、他はID昇順）', () {
      final data = build(
        exercises: [
          makeExercise(id: 3, sortOrder: 1),
          makeExercise(id: 2, sortOrder: 0),
          makeExercise(id: 1, sortOrder: 1),
        ],
        sessions: [makeSession(id: 2), makeSession(id: 1)],
        sets: [makeSet(id: 3), makeSet(id: 1), makeSet(id: 2)],
      );
      List<int> ids(String key, String field) => [
        for (final m in data[key] as List)
          (m as Map<String, dynamic>)[field] as int,
      ];
      expect(ids('exercises', 'exerciseId'), [2, 1, 3]);
      expect(ids('sessions', 'sessionId'), [1, 2]);
      expect(ids('sets', 'setId'), [1, 2, 3]);
    });

    test('入力のリストを書き換えない', () {
      final sessions = [makeSession(id: 2), makeSession(id: 1)];
      build(sessions: sessions);
      expect(sessions.map((s) => s.sessionId), [2, 1]);
    });
  });

  group('buildExportMap / ExportData.toMap', () {
    test('buildExportJson をデコードした結果と同じ内容になる', () {
      final exercises = [
        makeExercise(id: 2, sortOrder: 1),
        makeExercise(id: 1),
      ];
      final sessions = [makeSession(id: 1, memo: 'メモ')];
      final sets = [makeSet(id: 1, weightKg: 62.5)];
      final exportedAt = DateTime(2026, 11, 13, 15, 30, 45);

      final map = buildExportMap(
        exercises: exercises,
        sessions: sessions,
        sets: sets,
        exportedAt: exportedAt,
      );
      final json = buildExportJson(
        exercises: exercises,
        sessions: sessions,
        sets: sets,
        exportedAt: exportedAt,
      );

      expect(jsonDecode(json), map);
    });

    test('ExportData.toMap は buildExportMap と同じ', () {
      final data = ExportData(
        exportedAt: DateTime(2026, 11, 13, 15, 30, 45),
        exercises: [makeExercise(id: 1)],
        sessions: [makeSession(id: 1)],
        sets: [makeSet(id: 1)],
      );

      expect(
        data.toMap(),
        buildExportMap(
          exercises: data.exercises,
          sessions: data.sessions,
          sets: data.sets,
          exportedAt: data.exportedAt,
        ),
      );
    });
  });

  group('buildExportFileName', () {
    test('日時がゼロ埋めされる', () {
      expect(
        buildExportFileName(DateTime(2026, 1, 5, 3, 4, 5)),
        'workout_tracker_export_20260105_030405',
      );
    });

    test('2桁の月日・時刻もそのまま出力される', () {
      expect(
        buildExportFileName(DateTime(2026, 11, 13, 15, 30, 45)),
        'workout_tracker_export_20261113_153045',
      );
    });
  });
}
