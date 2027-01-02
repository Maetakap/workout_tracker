/// 1回のリクエストで取りに行く行数
const int supabasePageSize = 1000;

/// Supabase（PostgREST）の1回あたりの返却件数の上限を超えても、全件を取得する。
///
/// [fetchPage] は [from]〜[to]（両端を含む）の行を返す。ページをまたいで
/// 重複や欠落が出ないよう、呼び出し側で一意になる並び順を指定すること。
///
/// サーバーの上限が [supabasePageSize] より小さくても欠けないように、
/// 空のページが返るまで取得を続ける。途中で失敗した場合は例外を投げる
/// （途中までの結果は返さない）。
Future<List<Map<String, dynamic>>> fetchAllRows(
  Future<List<Map<String, dynamic>>> Function(int from, int to) fetchPage,
) async {
  final rows = <Map<String, dynamic>>[];
  while (true) {
    final page = await fetchPage(
      rows.length,
      rows.length + supabasePageSize - 1,
    );
    if (page.isEmpty) return rows;
    rows.addAll(page);
  }
}
