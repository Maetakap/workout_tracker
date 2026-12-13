import '../export/export_data.dart';

/// 取り込み前の確認ダイアログに出す、ファイル内容の要約。
String buildImportSummary(ExportData data, {String? fileName}) {
  final dates = [for (final s in data.sessions) s.date]..sort();
  final lines = <String>[
    if (fileName != null) 'ファイル: $fileName',
    '書き出し日時: ${_dateTime(data.exportedAt)}',
    '種目 ${data.exercises.length}件 / 記録 ${data.sessions.length}件 / セット ${data.sets.length}件',
    if (dates.isNotEmpty) '期間: ${_ymd(dates.first)} 〜 ${_ymd(dates.last)}',
  ];
  return lines.join('\n');
}

/// 確認ダイアログの本文（要約と、置き換わることの警告）
String buildImportConfirmMessage(ExportData data, {String? fileName}) {
  return '${buildImportSummary(data, fileName: fileName)}\n\n'
      '現在の記録はすべて削除され、このファイルの内容に置き換わります。'
      '元に戻せません。';
}

String _two(int v) => v.toString().padLeft(2, '0');

String _ymd(DateTime d) => '${d.year}/${_two(d.month)}/${_two(d.day)}';

String _dateTime(DateTime d) => '${_ymd(d)} ${_two(d.hour)}:${_two(d.minute)}';
