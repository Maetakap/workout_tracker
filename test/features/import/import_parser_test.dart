import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/data/database/app_database.dart';
import 'package:workout_tracker/features/export/export_data.dart';
import 'package:workout_tracker/features/import/import_parser.dart';

/// 正常なファイルの内容。jsonDecode で作るので、値や配列の型が `dynamic` になり、
/// テストごとに任意の値（null や別の型）へ書き換えられる。
Map<String, dynamic> validMap() => jsonDecode(r'''
{
  "version": 1,
  "exportedAt": "2026-11-13T15:30:45+09:00",
  "exercises": [
    {"exerciseId": 1, "name": "ベンチプレス", "sortOrder": 0, "createdAt": "2026-01-01T09:00:00+09:00"}
  ],
  "sessions": [
    {"sessionId": 1, "date": "2026-11-12T00:00:00+09:00", "focusLevel": 4, "memo": "メモ", "createdAt": "2026-11-12T09:05:03+09:00"},
    {"sessionId": 2, "date": "2026-11-13T00:00:00+09:00", "focusLevel": 3, "memo": null, "createdAt": "2026-11-13T09:05:03+09:00"}
  ],
  "sets": [
    {"setId": 1, "sessionId": 1, "exerciseId": 1, "setOrder": 0, "weightKg": 60, "reps": 10, "rir": 2, "createdAt": "2026-11-12T09:05:03+09:00"},
    {"setId": 2, "sessionId": 2, "exerciseId": 1, "setOrder": 0, "weightKg": 62.5, "reps": 8, "rir": 1, "createdAt": "2026-11-13T09:05:03+09:00"}
  ]
}
''') as Map<String, dynamic>;

Map<String, dynamic> record(Map<String, dynamic> map, String key, int i) =>
    (map[key] as List)[i] as Map<String, dynamic>;

ExportData parse(Map<String, dynamic> map) => parseExportJson(jsonEncode(map));

/// 読み込みエラーで、メッセージに [text] が含まれること
Matcher formatError(String text) => throwsA(
  isA<ExportFormatException>().having(
    (e) => e.message,
    'message',
    contains(text),
  ),
);

void main() {
  group('正常なファイル', () {
    test('件数と各項目が読み込める', () {
      final data = parse(validMap());

      expect(data.exercises, hasLength(1));
      expect(data.sessions, hasLength(2));
      expect(data.sets, hasLength(2));
      expect(data.exportedAt, DateTime(2026, 11, 13, 15, 30, 45));

      final e = data.exercises.single;
      expect(e.exerciseId, 1);
      expect(e.name, 'ベンチプレス');
      expect(e.createdAt, DateTime(2026, 1, 1, 9));

      final s = data.sessions.first;
      expect(s.sessionId, 1);
      expect(s.date, DateTime(2026, 11, 12));
      expect(s.focusLevel, 4);
      expect(s.memo, 'メモ');
      expect(data.sessions.last.memo, isNull);
    });

    test('整数で書かれた重量も double になる', () {
      final data = parse(validMap());

      expect(data.sets.first.weightKg, 60.0);
      expect(data.sets.first.weightKg, isA<double>());
      expect(data.sets.last.weightKg, 62.5);
    });

    test('UTCの0時で書かれた旧形式の日付も、同じ暦日として読める', () {
      final map = validMap();
      record(map, 'sessions', 0)['date'] = '2026-11-12T00:00:00+00:00';

      expect(parse(map).sessions.first.date, DateTime(2026, 11, 12));
    });

    test('先頭のBOMがあっても読み込める', () {
      final data = parseExportJson('\uFEFF${jsonEncode(validMap())}');

      expect(data.sessions, hasLength(2));
    });

    test('改行・インデント付き（エクスポートの出力形式）でも読み込める', () {
      final pretty = const JsonEncoder.withIndent('  ').convert(validMap());

      expect(parseExportJson(pretty).sets, hasLength(2));
    });

    test('空のデータ（3つとも空配列）も読み込める', () {
      final map = validMap()
        ..['exercises'] = []
        ..['sessions'] = []
        ..['sets'] = [];

      final data = parse(map);

      expect(data.exercises, isEmpty);
      expect(data.sessions, isEmpty);
      expect(data.sets, isEmpty);
    });

    test('種目マスタに無い種目IDのセットは、削除済み種目として許可する', () {
      final map = validMap();
      record(map, 'sets', 0)['exerciseId'] = 999;

      expect(parse(map).sets.first.exerciseId, 999);
    });
  });

  group('書き出しとの往復（エクスポート形式が変わったら失敗する）', () {
    ExerciseMaster exercise(int id, int order) => ExerciseMaster(
      exerciseId: id,
      name: '種目$id',
      sortOrder: order,
      createdAt: DateTime(2026, 1, id, 9, 30, 15),
    );
    WorkoutSession session(int id, {String? memo}) => WorkoutSession(
      sessionId: id,
      date: DateTime(2026, 11, id),
      focusLevel: 1 + id % 5,
      memo: memo,
      createdAt: DateTime(2026, 11, id, 20, 5, 9),
    );
    WorkoutSet set(int id, int sessionId, int exerciseId) => WorkoutSet(
      setId: id,
      sessionId: sessionId,
      exerciseId: exerciseId,
      setOrder: id,
      weightKg: 50 + id * 2.5,
      reps: 5 + id,
      rir: id % 6,
      createdAt: DateTime(2026, 11, sessionId, 20, 5, 9),
    );

    ExportData roundTrip(ExportData data) => parseExportJson(
      buildExportJson(
        exercises: data.exercises,
        sessions: data.sessions,
        sets: data.sets,
        exportedAt: data.exportedAt,
      ),
    );

    test('書き出したJSONを読み込むと、同じ内容に戻る', () {
      final original = ExportData(
        exportedAt: DateTime(2026, 11, 13, 15, 30, 45),
        exercises: [exercise(1, 0), exercise(2, 1)],
        sessions: [
          session(1, memo: 'メモ'),
          session(2),
        ],
        sets: [set(1, 1, 1), set(2, 1, 2), set(3, 2, 1)],
      );

      final restored = roundTrip(original);

      expect(restored.exportedAt, original.exportedAt);
      expect(restored.exercises, original.exercises);
      expect(restored.sessions, original.sessions);
      expect(restored.sets, original.sets);
    });

    test('削除済み種目のセット・メモの改行や記号・日本語も保たれる', () {
      final original = ExportData(
        exportedAt: DateTime(2026, 11, 13, 15, 30, 45),
        exercises: [exercise(1, 0)],
        sessions: [session(1, memo: '1行目\n2行目 "引用" \\ 肘を腰に差す😀')],
        sets: [set(1, 1, 99)],
      );

      final restored = roundTrip(original);

      expect(restored.sessions.single.memo, original.sessions.single.memo);
      expect(restored.sets.single.exerciseId, 99);
    });

    test('空のデータも往復できる', () {
      final original = ExportData(
        exportedAt: DateTime(2026, 11, 13, 15, 30, 45),
        exercises: const [],
        sessions: const [],
        sets: const [],
      );

      final restored = roundTrip(original);

      expect(restored.sessions, isEmpty);
    });
  });

  group('ファイル全体の不正', () {
    test('JSONでない', () {
      expect(
        () => parseExportJson('これはJSONではない'),
        formatError('JSONとして読み込めません'),
      );
    });

    test('空のファイル', () {
      expect(() => parseExportJson(''), formatError('JSONとして読み込めません'));
    });

    test('トップレベルがオブジェクトでない', () {
      expect(() => parseExportJson('[]'), formatError('エクスポートファイルではありません'));
    });

    test('versionがない', () {
      final map = validMap()..remove('version');

      expect(() => parse(map), formatError('version'));
    });

    test('versionが文字列', () {
      final map = validMap()..['version'] = '1';

      expect(() => parse(map), formatError('version'));
    });

    test('未対応のversion', () {
      final map = validMap()..['version'] = 2;

      expect(() => parse(map), formatError('version: 2'));
    });

    test('大きすぎるファイルは中身を読む前に弾く', () {
      final huge = 'x' * (maxImportFileChars + 1);

      expect(() => parseExportJson(huge), formatError('大きすぎます'));
    });

    for (final key in ['exercises', 'sessions', 'sets']) {
      test('$key がない', () {
        final map = validMap()..remove(key);

        expect(() => parse(map), formatError(key));
      });

      test('$key が配列でない', () {
        final map = validMap()..[key] = {};

        expect(() => parse(map), formatError(key));
      });
    }

    test('配列の要素がオブジェクトでない（位置が分かる）', () {
      final map = validMap();
      (map['sessions'] as List)[1] = 5;

      expect(() => parse(map), formatError('sessions[1]'));
    });

    test('exportedAtがない・不正', () {
      expect(
        () => parse(validMap()..remove('exportedAt')),
        formatError('exportedAt'),
      );
      expect(
        () => parse(validMap()..['exportedAt'] = '昨日'),
        formatError('exportedAt'),
      );
    });
  });

  group('項目の不正（どの項目か分かるメッセージ）', () {
    void expectInvalid(
      String key,
      int index,
      String field,
      Object? value, {
      String? text,
    }) {
      final map = validMap();
      record(map, key, index)[field] = value;
      expect(() => parse(map), formatError(text ?? '$key[$index] の $field'));
    }

    void expectMissing(String key, int index, String field) {
      final map = validMap();
      record(map, key, index).remove(field);
      expect(() => parse(map), formatError('$key[$index] の $field'));
    }

    test('必須項目がない', () {
      expectMissing('exercises', 0, 'name');
      expectMissing('exercises', 0, 'exerciseId');
      expectMissing('sessions', 0, 'date');
      expectMissing('sessions', 0, 'focusLevel');
      expectMissing('sets', 0, 'weightKg');
      expectMissing('sets', 1, 'reps');
      expectMissing('sets', 1, 'rir');
      expectMissing('sets', 0, 'createdAt');
    });

    test('memoがなくても（nullとして）読み込める', () {
      final map = validMap();
      record(map, 'sessions', 0).remove('memo');

      expect(parse(map).sessions.first.memo, isNull);
    });

    test('型が違う', () {
      expectInvalid('exercises', 0, 'name', 123);
      expectInvalid('exercises', 0, 'exerciseId', '1');
      expectInvalid('exercises', 0, 'sortOrder', 1.5);
      expectInvalid('sessions', 0, 'memo', 123);
      expectInvalid('sessions', 0, 'focusLevel', '4');
      expectInvalid('sets', 0, 'weightKg', '60');
      expectInvalid('sets', 0, 'reps', 10.5);
      expectInvalid('sets', 0, 'rir', null);
    });

    test('日付・日時の形式が不正', () {
      expectInvalid('sessions', 0, 'date', '2026年11月12日');
      expectInvalid('sessions', 0, 'createdAt', 'invalid');
      expectInvalid('exercises', 0, 'createdAt', 20260101);
      expectInvalid('sets', 0, 'createdAt', '');
    });

    test('値の範囲外：没頭度は1〜5', () {
      expectInvalid('sessions', 0, 'focusLevel', 0);
      expectInvalid('sessions', 0, 'focusLevel', 6);
    });

    test('値の範囲外：RIRは0〜5', () {
      expectInvalid('sets', 0, 'rir', -1);
      expectInvalid('sets', 0, 'rir', 6);
    });

    test('値の範囲外：回数・重量・セット順は負でない', () {
      expectInvalid('sets', 0, 'reps', -1);
      expectInvalid('sets', 0, 'weightKg', -0.5);
      expectInvalid('sets', 0, 'setOrder', -1);
    });

    test('範囲の端の値は許可する', () {
      final map = validMap();
      record(map, 'sessions', 0)['focusLevel'] = 1;
      record(map, 'sessions', 1)['focusLevel'] = 5;
      record(map, 'sets', 0)
        ..['rir'] = 0
        ..['reps'] = 0
        ..['weightKg'] = 0;
      record(map, 'sets', 1)['rir'] = 5;

      expect(parse(map).sets, hasLength(2));
    });
  });

  group('IDの整合性', () {
    test('種目IDの重複', () {
      final map = validMap();
      (map['exercises'] as List).add(
        Map<String, dynamic>.of(record(map, 'exercises', 0)),
      );

      expect(() => parse(map), formatError('種目のID が重複'));
    });

    test('記録IDの重複', () {
      final map = validMap();
      record(map, 'sessions', 1)['sessionId'] = 1;

      expect(() => parse(map), formatError('記録のID が重複'));
    });

    test('セットIDの重複', () {
      final map = validMap();
      record(map, 'sets', 1)['setId'] = 1;

      expect(() => parse(map), formatError('セットのID が重複'));
    });

    test('存在しない記録を参照するセット', () {
      final map = validMap();
      record(map, 'sets', 0)['sessionId'] = 999;

      expect(() => parse(map), formatError('sessionId: 999'));
    });
  });
}
