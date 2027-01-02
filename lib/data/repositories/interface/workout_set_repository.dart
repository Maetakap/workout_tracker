import '../../database/app_database.dart';

abstract interface class WorkoutSetRepository {
  Future<List<WorkoutSet>> findBySessionId(int sessionId);
  Future<void> deleteBySessionId(int sessionId);
  Future<List<WorkoutSet>> findAll();

  /// 指定したセッションのセットを返す（同じセッション内は setId 順）
  Future<List<WorkoutSet>> findBySessionIds(List<int> sessionIds);
}
