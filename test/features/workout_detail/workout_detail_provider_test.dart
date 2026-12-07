import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/data/database/app_database.dart';
import 'package:workout_tracker/data/providers.dart';
import 'package:workout_tracker/data/repositories/drift/drift_exercise_master_repository.dart';
import 'package:workout_tracker/data/repositories/drift/drift_workout_session_repository.dart';
import 'package:workout_tracker/data/repositories/interface/set_input.dart';
import 'package:workout_tracker/features/exercise_master/exercise_master_notifier.dart';
import 'package:workout_tracker/features/workout_detail/workout_detail_provider.dart';

import '../../helpers/notifier_test_helpers.dart';
import '../../helpers/test_database.dart';

SetInput setInput(int exerciseId, int setOrder, double weightKg, int reps) {
  return SetInput(
    exerciseId: exerciseId,
    setOrder: setOrder,
    weightKg: weightKg,
    reps: reps,
    rir: 2,
  );
}

void main() {
  late AppDatabase db;
  late ProviderContainer container;
  late DriftExerciseMasterRepository exerciseRepo;
  late DriftWorkoutSessionRepository sessionRepo;
  late int benchId;
  late int squatId;

  setUp(() async {
    db = createTestDatabase();
    exerciseRepo = DriftExerciseMasterRepository(db);
    sessionRepo = DriftWorkoutSessionRepository(db);
    benchId = await exerciseRepo.insert('ベンチプレス', 0);
    squatId = await exerciseRepo.insert('スクワット', 1);
    container = createContainer(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
    );
  });

  tearDown(() async {
    await db.close();
  });

  /// 種目マスタの読み込みを待ってから、詳細データを取得する
  Future<WorkoutDetailData?> load(int sessionId) async {
    container.read(exerciseMasterProvider);
    await settle();
    return container.read(workoutDetailProvider(sessionId).future);
  }

  test('存在しないセッションは null', () async {
    expect(await load(999), isNull);
  });

  test('セッションの情報が入る', () async {
    final id = await sessionRepo.createSessionWithSets(
      date: DateTime(2026, 6, 1),
      focusLevel: 4,
      memo: 'メモ',
      sets: [setInput(benchId, 0, 60, 10)],
    );

    final data = await load(id);

    expect(data!.session.sessionId, id);
    expect(data.session.focusLevel, 4);
    expect(data.session.memo, 'メモ');
  });

  test('セットが種目ごとにまとまり、種目名が付く', () async {
    final id = await sessionRepo.createSessionWithSets(
      date: DateTime(2026, 6, 1),
      focusLevel: 3,
      sets: [
        setInput(benchId, 0, 60, 10),
        setInput(benchId, 1, 62.5, 8),
        setInput(squatId, 2, 80, 5),
      ],
    );

    final data = await load(id);

    expect(data!.groups.map((g) => g.exerciseName), ['ベンチプレス', 'スクワット']);
    expect(data.groups.map((g) => g.sets.length), [2, 1]);
  });

  test('グループの順序は最初に登場した順（種目IDの大小に依存しない）', () async {
    final id = await sessionRepo.createSessionWithSets(
      date: DateTime(2026, 6, 1),
      focusLevel: 3,
      sets: [
        setInput(squatId, 0, 80, 5),
        setInput(benchId, 1, 60, 10),
        setInput(squatId, 2, 85, 3),
      ],
    );

    final data = await load(id);

    expect(data!.groups.map((g) => g.exerciseName), ['スクワット', 'ベンチプレス']);
    expect(data.groups.first.sets.map((s) => s.setOrder), [0, 2]);
  });

  test('削除済みの種目は「(削除済み種目)」と表示される', () async {
    final id = await sessionRepo.createSessionWithSets(
      date: DateTime(2026, 6, 1),
      focusLevel: 3,
      sets: [setInput(benchId, 0, 60, 10), setInput(squatId, 1, 80, 5)],
    );
    await exerciseRepo.delete(squatId);

    final data = await load(id);

    expect(data!.groups.map((g) => g.exerciseName), ['ベンチプレス', '(削除済み種目)']);
  });

  test('ExerciseSetGroup.totalVolume は 重量×回数 の合計', () async {
    final id = await sessionRepo.createSessionWithSets(
      date: DateTime(2026, 6, 1),
      focusLevel: 3,
      sets: [setInput(benchId, 0, 60, 10), setInput(benchId, 1, 62.5, 8)],
    );

    final data = await load(id);

    expect(data!.groups.single.totalVolume(), 60 * 10 + 62.5 * 8);
  });

  test('セットが0件のセッションでも、グループが空で返る', () async {
    final id = await sessionRepo.createSessionWithSets(
      date: DateTime(2026, 6, 1),
      focusLevel: 3,
      sets: [],
    );

    final data = await load(id);

    expect(data!.groups, isEmpty);
  });
}
