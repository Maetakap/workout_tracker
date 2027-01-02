import '../../database/app_database.dart';
import 'set_input.dart';

abstract interface class WorkoutSessionRepository {
  Future<List<WorkoutSession>> findAll();

  /// 日付が [from] 以上・[to] 未満のセッションを新しい順で返す（null は制限なし）
  Future<List<WorkoutSession>> findByDateRange({DateTime? from, DateTime? to});

  /// 全セッションの日付（期間の選択肢を作る用）
  Future<List<DateTime>> findAllDates();

  Future<WorkoutSession?> findById(int sessionId);

  Future<int> insert({
    required DateTime date,
    required int focusLevel,
    String? memo,
  });
  Future<void> update({
    required int sessionId,
    required DateTime date,
    required int focusLevel,
    String? memo,
  });
  Future<void> delete(int sessionId);

  // 複合操作（セッション＋セットを1トランザクションで保存）
  /// 新規セッションをセット群ごと保存し、採番されたsessionIdを返す
  Future<int> createSessionWithSets({
    required DateTime date,
    required int focusLevel,
    String? memo,
    required List<SetInput> sets,
  });

  /// 既存セッションをセット群ごと更新（全置換）
  Future<void> updateSessionWithSets({
    required int sessionId,
    required DateTime date,
    required int focusLevel,
    String? memo,
    required List<SetInput> sets,
  });
}
