import 'dart:convert';

import '../../core/jst.dart';
import '../../data/database/app_database.dart';
import '../export/export_data.dart';

/// 読み込めないファイルのときに投げる。[message] はそのまま画面に表示できる。
class ExportFormatException implements Exception {
  const ExportFormatException(this.message);

  final String message;

  @override
  String toString() => 'ExportFormatException: $message';
}

/// 読み込むファイルの文字数の上限（約10MB）。極端に大きいファイルを弾く。
const int maxImportFileChars = 10 * 1000 * 1000;

/// エクスポートJSON（version 1）を読み込み、内容を検証して [ExportData] にする。
///
/// 検証する内容: JSONの形式・バージョン・必須項目と型・値の範囲・IDの重複・
/// セットが参照するセッションの存在。
/// 種目マスタに無い種目IDを持つセットは、削除済み種目として許可する。
/// 問題があれば [ExportFormatException] を投げる。
ExportData parseExportJson(String source) {
  if (source.length > maxImportFileChars) {
    throw const ExportFormatException('ファイルが大きすぎます（10MBまで）');
  }
  // Windowsのエディタなどで付くBOMを取り除く
  final text = source.startsWith('\uFEFF') ? source.substring(1) : source;

  final Object? decoded;
  try {
    decoded = jsonDecode(text);
  } on FormatException {
    throw const ExportFormatException('JSONとして読み込めません');
  }
  if (decoded is! Map<String, dynamic>) {
    throw const ExportFormatException('このアプリのエクスポートファイルではありません');
  }

  final version = decoded['version'];
  if (version is! int) {
    throw const ExportFormatException('このアプリのエクスポートファイルではありません（versionがありません）');
  }
  if (version != exportFormatVersion) {
    throw ExportFormatException('対応していない形式です（version: $version）');
  }

  final exportedAt = _Record(decoded, 'ファイル').timestamp('exportedAt');

  final exercises = [
    for (final r in _records(decoded, 'exercises'))
      ExerciseMaster(
        exerciseId: r.integer('exerciseId'),
        name: r.string('name'),
        sortOrder: r.integer('sortOrder'),
        createdAt: r.timestamp('createdAt'),
      ),
  ];
  final sessions = [
    for (final r in _records(decoded, 'sessions'))
      WorkoutSession(
        sessionId: r.integer('sessionId'),
        date: r.date('date'),
        focusLevel: r.integer('focusLevel', min: 1, max: 5),
        memo: r.nullableString('memo'),
        createdAt: r.timestamp('createdAt'),
      ),
  ];
  final sets = [
    for (final r in _records(decoded, 'sets'))
      WorkoutSet(
        setId: r.integer('setId'),
        sessionId: r.integer('sessionId'),
        exerciseId: r.integer('exerciseId'),
        setOrder: r.integer('setOrder', min: 0),
        weightKg: r.number('weightKg', min: 0),
        reps: r.integer('reps', min: 0),
        rir: r.integer('rir', min: 0, max: 5),
        createdAt: r.timestamp('createdAt'),
      ),
  ];

  _ensureUnique(exercises.map((e) => e.exerciseId), '種目のID');
  _ensureUnique(sessions.map((s) => s.sessionId), '記録のID');
  _ensureUnique(sets.map((s) => s.setId), 'セットのID');

  final sessionIds = {for (final s in sessions) s.sessionId};
  for (final s in sets) {
    if (!sessionIds.contains(s.sessionId)) {
      throw ExportFormatException(
        'セット（setId: ${s.setId}）が、存在しない記録（sessionId: ${s.sessionId}）を参照しています',
      );
    }
  }

  return ExportData(
    exportedAt: exportedAt,
    exercises: exercises,
    sessions: sessions,
    sets: sets,
  );
}

List<_Record> _records(Map<String, dynamic> root, String key) {
  final value = root[key];
  if (value is! List) {
    throw ExportFormatException('$key がありません（または配列ではありません）');
  }
  return [
    for (var i = 0; i < value.length; i++)
      if (value[i] is Map<String, dynamic>)
        _Record(value[i] as Map<String, dynamic>, '$key[$i]')
      else
        throw ExportFormatException('$key[$i] がオブジェクトではありません'),
  ];
}

void _ensureUnique(Iterable<int> ids, String label) {
  final seen = <int>{};
  for (final id in ids) {
    if (!seen.add(id)) {
      throw ExportFormatException('$label が重複しています（$id）');
    }
  }
}

/// 1件分のデータを、型と範囲を確認しながら読み出す。
class _Record {
  _Record(this._map, this._where);

  final Map<String, dynamic> _map;
  final String _where;

  ExportFormatException _bad(String key, String expected) =>
      ExportFormatException('$_where の $key が不正です（$expected）');

  int integer(String key, {int? min, int? max}) {
    final v = _map[key];
    if (v is! int) throw _bad(key, '整数が必要です');
    if ((min != null && v < min) || (max != null && v > max)) {
      throw _bad(key, '範囲外の値です: $v');
    }
    return v;
  }

  double number(String key, {required double min}) {
    final v = _map[key];
    if (v is! num || !v.isFinite) throw _bad(key, '数値が必要です');
    if (v < min) throw _bad(key, '範囲外の値です: $v');
    return v.toDouble();
  }

  String string(String key) {
    final v = _map[key];
    if (v is! String) throw _bad(key, '文字列が必要です');
    return v;
  }

  String? nullableString(String key) {
    final v = _map[key];
    if (v == null) return null;
    if (v is! String) throw _bad(key, '文字列またはnullが必要です');
    return v;
  }

  /// 日時（JSTの壁時計に変換して返す）
  DateTime timestamp(String key) {
    try {
      return parseServerTimestamp(string(key));
    } on FormatException {
      throw _bad(key, '日時の形式が不正です');
    }
  }

  /// 日付（JSTの暦日・0時として返す）
  DateTime date(String key) {
    try {
      return parseServerDate(string(key));
    } on FormatException {
      throw _bad(key, '日付の形式が不正です');
    }
  }
}
