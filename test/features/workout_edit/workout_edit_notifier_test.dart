import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/data/database/app_database.dart';
import 'package:workout_tracker/data/providers.dart';
import 'package:workout_tracker/data/repositories/drift/drift_exercise_master_repository.dart';
import 'package:workout_tracker/data/repositories/drift/drift_workout_session_repository.dart';
import 'package:workout_tracker/data/repositories/drift/drift_workout_set_repository.dart';
import 'package:workout_tracker/data/repositories/interface/set_input.dart';
import 'package:workout_tracker/features/workout_edit/workout_edit_notifier.dart';

import '../../helpers/notifier_test_helpers.dart';
import '../../helpers/test_database.dart';

/// セッション更新だけ失敗するRepository（保存失敗時の挙動を確認する用）
class _FailingSessionRepository extends DriftWorkoutSessionRepository {
  _FailingSessionRepository(super.db);

  @override
  Future<void> updateSessionWithSets({
    required int sessionId,
    required DateTime date,
    required int focusLevel,
    String? memo,
    required List<SetInput> sets,
  }) async {
    throw Exception('boom');
  }
}

SetInput setInput(
  int exerciseId,
  int setOrder,
  double weightKg,
  int reps,
  int rir,
) {
  return SetInput(
    exerciseId: exerciseId,
    setOrder: setOrder,
    weightKg: weightKg,
    reps: reps,
    rir: rir,
  );
}

void main() {
  late AppDatabase db;
  late DriftWorkoutSessionRepository sessionRepo;
  late DriftWorkoutSetRepository setRepo;
  late int benchId;
  late int squatId;
  late int sessionId;

  setUp(() async {
    db = createTestDatabase();
    sessionRepo = DriftWorkoutSessionRepository(db);
    setRepo = DriftWorkoutSetRepository(db);
    final exerciseRepo = DriftExerciseMasterRepository(db);
    benchId = await exerciseRepo.insert('ベンチプレス', 0);
    squatId = await exerciseRepo.insert('スクワット', 1);
    // ベンチ2セット → スクワット1セット（メモなし）
    sessionId = await sessionRepo.createSessionWithSets(
      date: DateTime(2026, 6, 1),
      focusLevel: 3,
      sets: [
        setInput(benchId, 0, 60, 10, 2),
        setInput(benchId, 1, 62.5, 8, 1),
        setInput(squatId, 2, 80, 5, 3),
      ],
    );
  });

  tearDown(() async {
    await db.close();
  });

  /// autoDisposeを保持したまま、読み込み完了を待ってNotifierを返す
  Future<WorkoutEditNotifier> load(ProviderContainer container, int id) async {
    container.listen(workoutEditProvider(id), (_, _) {});
    await container.read(workoutEditProvider(id).future);
    return container.read(workoutEditProvider(id).notifier);
  }

  ProviderContainer makeContainer({List<Override> extra = const []}) {
    return createContainer(
      overrides: [appDatabaseProvider.overrideWithValue(db), ...extra],
    );
  }

  group('build（既存データの読み込み）', () {
    test('存在しないセッションは、空のStateになる', () async {
      final container = makeContainer();
      await load(container, 999);

      final state = container.read(workoutEditProvider(999)).requireValue;
      expect(state.session, isNull);
      expect(state.exerciseCards, isEmpty);
    });

    test('セッションの項目が入る（メモなしは空文字）', () async {
      final container = makeContainer();
      await load(container, sessionId);

      final state = container.read(workoutEditProvider(sessionId)).requireValue;
      expect(state.session?.sessionId, sessionId);
      expect(state.focusLevel, 3);
      expect(state.memo, '');
      expect(state.date, DateTime(2026, 6, 1));
      expect(state.isSaving, isFalse);
    });

    test('セットが種目ごとのカードとして復元される', () async {
      final container = makeContainer();
      await load(container, sessionId);

      final cards = container
          .read(workoutEditProvider(sessionId))
          .requireValue
          .exerciseCards;
      expect(cards.map((c) => c.exerciseId), [benchId, squatId]);
      expect(cards.first.sets.map((s) => s.weightKg), [60.0, 62.5]);
      expect(cards.first.sets.map((s) => s.reps), [10, 8]);
      expect(cards.first.sets.map((s) => s.rir), [2, 1]);
      expect(cards.last.sets.map((s) => s.weightKg), [80.0]);
    });

    test('読み込み直後は、保存できる状態になっている', () async {
      final container = makeContainer();
      await load(container, sessionId);

      expect(
        container.read(workoutEditProvider(sessionId)).requireValue.canSave(),
        isTrue,
      );
    });
  });

  group('フォーム操作', () {
    test('setDate: 時刻が00:00に正規化される', () async {
      final container = makeContainer();
      final notifier = await load(container, sessionId);

      notifier.setDate(DateTime(2026, 7, 3, 15, 30));

      expect(
        container.read(workoutEditProvider(sessionId)).requireValue.date,
        DateTime(2026, 7, 3),
      );
    });

    test('removeExerciseCard: 1枚だけのときは削除されない', () async {
      final container = makeContainer();
      final notifier = await load(container, sessionId);

      notifier.removeExerciseCard(1);
      notifier.removeExerciseCard(0);

      final cards = container
          .read(workoutEditProvider(sessionId))
          .requireValue
          .exerciseCards;
      expect(cards, hasLength(1));
      expect(cards.single.exerciseId, benchId);
    });

    test('removeSet: 1件だけのときは削除されない', () async {
      final container = makeContainer();
      final notifier = await load(container, sessionId);

      notifier.removeSet(1, 0);

      final cards = container
          .read(workoutEditProvider(sessionId))
          .requireValue
          .exerciseCards;
      expect(cards.last.sets, hasLength(1));
    });

    test('addSet: 前のセットの重量だけがコピーされる', () async {
      final container = makeContainer();
      final notifier = await load(container, sessionId);

      notifier.addSet(0);

      final sets = container
          .read(workoutEditProvider(sessionId))
          .requireValue
          .exerciseCards
          .first
          .sets;
      expect(sets, hasLength(3));
      expect(sets.last.weightKg, 62.5);
      expect(sets.last.reps, isNull);
      expect(sets.last.rir, isNull);
    });
  });

  group('save', () {
    test('成功するとDBが更新され、セットは setOrder が通し番号で振り直される', () async {
      final container = makeContainer();
      final notifier = await load(container, sessionId);

      notifier.setFocusLevel(5);
      notifier.setMemo('更新後');
      notifier.setDate(DateTime(2026, 7, 3));
      notifier.updateWeight(0, 0, 70);
      notifier.addSet(1);
      notifier.updateReps(1, 1, 15);
      notifier.updateRir(1, 1, 2);

      final ok = await notifier.save();

      expect(ok, isTrue);
      final session = await sessionRepo.findById(sessionId);
      expect(session!.date, DateTime(2026, 7, 3));
      expect(session.focusLevel, 5);
      expect(session.memo, '更新後');

      final sets = await setRepo.findBySessionId(sessionId);
      expect(sets.map((s) => s.setOrder), [0, 1, 2, 3]);
      expect(sets.map((s) => s.exerciseId), [
        benchId,
        benchId,
        squatId,
        squatId,
      ]);
      expect(sets.map((s) => s.weightKg), [70.0, 62.5, 80.0, 80.0]);
      expect(sets.map((s) => s.reps), [10, 8, 5, 15]);
      expect(
        container.read(workoutEditProvider(sessionId)).requireValue.isSaving,
        isFalse,
      );
    });

    test('メモを空にして保存すると、nullで保存される', () async {
      await sessionRepo.update(
        sessionId: sessionId,
        date: DateTime(2026, 6, 1),
        focusLevel: 3,
        memo: '元のメモ',
      );
      final container = makeContainer();
      final notifier = await load(container, sessionId);
      expect(
        container.read(workoutEditProvider(sessionId)).requireValue.memo,
        '元のメモ',
      );

      notifier.setMemo('');
      await notifier.save();

      expect((await sessionRepo.findById(sessionId))!.memo, isNull);
    });

    test('保存できない状態（未入力のカードがある）なら、何も保存せず false', () async {
      final container = makeContainer();
      final notifier = await load(container, sessionId);

      notifier.addExerciseCard();
      notifier.setFocusLevel(5);
      final ok = await notifier.save();

      expect(ok, isFalse);
      expect((await sessionRepo.findById(sessionId))!.focusLevel, 3);
      expect(await setRepo.findBySessionId(sessionId), hasLength(3));
    });

    test('Repositoryが失敗したら false を返し、isSaving が戻り、DBは変わらない', () async {
      final container = makeContainer(
        extra: [
          workoutSessionRepositoryProvider.overrideWithValue(
            _FailingSessionRepository(db),
          ),
        ],
      );
      final notifier = await load(container, sessionId);

      notifier.setFocusLevel(5);
      final ok = await notifier.save();

      expect(ok, isFalse);
      expect(
        container.read(workoutEditProvider(sessionId)).requireValue.isSaving,
        isFalse,
      );
      expect((await sessionRepo.findById(sessionId))!.focusLevel, 3);
      expect(await setRepo.findBySessionId(sessionId), hasLength(3));
    });
  });
}
