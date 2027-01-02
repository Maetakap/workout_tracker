/// 一覧の初期表示で取得する月数（今月を含む）
const int recentMonths = 3;

/// 取得する日付の範囲（[from] 以上・[to] 未満）。null は制限なし。
typedef DateRange = ({DateTime? from, DateTime? to});

/// 期間の選択から、取得する日付の範囲を決める。
///
/// - [showAll] が true なら全期間
/// - [month]（yyyyMM）があれば、その月
/// - どちらもなければ、[today] の月を含む直近 [recentMonths] ヶ月
DateRange periodRange({
  required DateTime today,
  int? month,
  bool showAll = false,
}) {
  if (showAll) return (from: null, to: null);
  if (month != null) {
    final y = month ~/ 100;
    final m = month % 100;
    return (from: DateTime(y, m), to: DateTime(y, m + 1));
  }
  return (
    from: DateTime(today.year, today.month - (recentMonths - 1)),
    to: null,
  );
}

/// 日付が [date] の記録を表示するために選ぶ月（yyyyMM）。
/// 直近分に含まれる場合は null（指定なし）。
int? monthToShow({required DateTime date, required DateTime today}) {
  final recentFrom = periodRange(today: today).from!;
  return date.isBefore(recentFrom) ? date.year * 100 + date.month : null;
}
