import 'dart:convert';

import '../../core/jst.dart';
import '../../data/database/app_database.dart';

/// エクスポートJSONのフォーマットバージョン。スキーマを変えたら上げる。
const int exportFormatVersion = 1;

/// 3テーブルの全データを、インポート用の1つのJSON文字列にまとめる。
///
/// - 日時はすべてJST（+09:00）のオフセット付き文字列で書き出す。
///   [WorkoutSession.date] は暦日をJSTの 00:00 として書き出す。
///   各 `createdAt` と [exportedAt] は、JSTの壁時計の値であること
///   （Android版は端末がJSTであることが前提）。
/// - 出力順は、種目が `sortOrder`、セッションが `sessionId`、セットが `setId` の昇順。
String buildExportJson({
  required List<ExerciseMaster> exercises,
  required List<WorkoutSession> sessions,
  required List<WorkoutSet> sets,
  required DateTime exportedAt,
}) {
  final sortedExercises = [...exercises]
    ..sort((a, b) {
      final bySort = a.sortOrder.compareTo(b.sortOrder);
      return bySort != 0 ? bySort : a.exerciseId.compareTo(b.exerciseId);
    });
  final sortedSessions = [...sessions]
    ..sort((a, b) => a.sessionId.compareTo(b.sessionId));
  final sortedSets = [...sets]..sort((a, b) => a.setId.compareTo(b.setId));

  final data = <String, dynamic>{
    'version': exportFormatVersion,
    'exportedAt': toJstIso(exportedAt),
    'exercises': [
      for (final e in sortedExercises)
        {
          'exerciseId': e.exerciseId,
          'name': e.name,
          'sortOrder': e.sortOrder,
          'createdAt': toJstIso(e.createdAt),
        },
    ],
    'sessions': [
      for (final s in sortedSessions)
        {
          'sessionId': s.sessionId,
          'date': toServerDate(s.date),
          'focusLevel': s.focusLevel,
          'memo': s.memo,
          'createdAt': toJstIso(s.createdAt),
        },
    ],
    'sets': [
      for (final s in sortedSets)
        {
          'setId': s.setId,
          'sessionId': s.sessionId,
          'exerciseId': s.exerciseId,
          'setOrder': s.setOrder,
          'weightKg': s.weightKg,
          'reps': s.reps,
          'rir': s.rir,
          'createdAt': toJstIso(s.createdAt),
        },
    ],
  };
  return const JsonEncoder.withIndent('  ').convert(data);
}

/// エクスポートファイル名（拡張子なし）。例: `workout_tracker_export_20261204_153012`
String buildExportFileName(DateTime jstNow) {
  String two(int v) => v.toString().padLeft(2, '0');
  final date =
      '${jstNow.year.toString().padLeft(4, '0')}${two(jstNow.month)}${two(jstNow.day)}';
  final time = '${two(jstNow.hour)}${two(jstNow.minute)}${two(jstNow.second)}';
  return 'workout_tracker_export_${date}_$time';
}
