/// 取り込み後の件数
class ImportCounts {
  const ImportCounts({
    required this.exercises,
    required this.sessions,
    required this.sets,
  });

  final int exercises;
  final int sessions;
  final int sets;
}

/// エクスポートしたデータで、自分のデータを全置換するRepository。
abstract interface class DataImportRepository {
  /// [payload]（エクスポートJSONと同じ形式のMap）で、現在のデータをすべて置き換える。
  ///
  /// 全体が1トランザクションで、失敗した場合は既存のデータが変更されない。
  Future<ImportCounts> replaceAll(Map<String, dynamic> payload);
}
