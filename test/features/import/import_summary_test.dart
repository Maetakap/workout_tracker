import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/data/database/app_database.dart';
import 'package:workout_tracker/features/export/export_data.dart';
import 'package:workout_tracker/features/import/import_summary.dart';

WorkoutSession session(int id, DateTime date) => WorkoutSession(
  sessionId: id,
  date: date,
  focusLevel: 3,
  memo: null,
  createdAt: DateTime(2026, 1, 1),
);

ExportData data({List<WorkoutSession> sessions = const []}) => ExportData(
  exportedAt: DateTime(2026, 11, 3, 9, 5),
  exercises: [
    ExerciseMaster(
      exerciseId: 1,
      name: 'A',
      sortOrder: 0,
      createdAt: DateTime(2026, 1, 1),
    ),
  ],
  sessions: sessions,
  sets: [
    for (var i = 1; i <= 3; i++)
      WorkoutSet(
        setId: i,
        sessionId: 1,
        exerciseId: 1,
        setOrder: i,
        weightKg: 60,
        reps: 10,
        rir: 2,
        createdAt: DateTime(2026, 1, 1),
      ),
  ],
);

void main() {
  group('buildImportSummary', () {
    test('ファイル名・書き出し日時・件数・期間が出る', () {
      final text = buildImportSummary(
        data(
          sessions: [
            session(2, DateTime(2026, 11, 13)),
            session(1, DateTime(2026, 2, 5)),
          ],
        ),
        fileName: 'sample.json',
      );

      expect(
        text,
        'ファイル: sample.json\n'
        '書き出し日時: 2026/11/03 09:05\n'
        '種目 1件 / 記録 2件 / セット 3件\n'
        '期間: 2026/02/05 〜 2026/11/13',
      );
    });

    test('ファイル名なしなら、その行は出ない', () {
      final text = buildImportSummary(
        data(sessions: [session(1, DateTime(2026, 2, 5))]),
      );

      expect(text, isNot(contains('ファイル:')));
    });

    test('記録が0件なら、期間の行は出ない', () {
      final text = buildImportSummary(data());

      expect(text, contains('記録 0件'));
      expect(text, isNot(contains('期間')));
    });

    test('記録が1件なら、期間は同じ日付になる', () {
      final text = buildImportSummary(
        data(sessions: [session(1, DateTime(2026, 2, 5))]),
      );

      expect(text, contains('期間: 2026/02/05 〜 2026/02/05'));
    });
  });

  test('確認メッセージは、要約に加えて置き換わることを警告する', () {
    final text = buildImportConfirmMessage(
      data(sessions: [session(1, DateTime(2026, 2, 5))]),
      fileName: 'sample.json',
    );

    expect(
      text,
      startsWith(
        buildImportSummary(
          data(sessions: [session(1, DateTime(2026, 2, 5))]),
          fileName: 'sample.json',
        ),
      ),
    );
    expect(text, contains('すべて削除され'));
    expect(text, contains('元に戻せません'));
  });
}
