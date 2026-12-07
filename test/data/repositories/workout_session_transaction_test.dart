import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/data/database/app_database.dart';
import 'package:workout_tracker/data/repositories/drift/drift_exercise_master_repository.dart';
import 'package:workout_tracker/data/repositories/drift/drift_workout_session_repository.dart';
import 'package:workout_tracker/data/repositories/drift/drift_workout_set_repository.dart';
import 'package:workout_tracker/data/repositories/interface/set_input.dart';

import '../../helpers/test_database.dart';

SetInput setInput(
  int exerciseId,
  int setOrder, {
  double weightKg = 60,
  int reps = 10,
  int rir = 2,
}) {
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

  setUp(() async {
    db = createTestDatabase();
    sessionRepo = DriftWorkoutSessionRepository(db);
    setRepo = DriftWorkoutSetRepository(db);
    final exerciseRepo = DriftExerciseMasterRepository(db);
    benchId = await exerciseRepo.insert('ベンチプレス', 0);
    squatId = await exerciseRepo.insert('スクワット', 1);
  });

  tearDown(() async {
    await db.close();
  });

  group('createSessionWithSets', () {
    test('セッションとセットが保存され、採番されたIDが返る', () async {
      final id = await sessionRepo.createSessionWithSets(
        date: DateTime(2026, 6, 1),
        focusLevel: 4,
        memo: 'メモ',
        sets: [setInput(benchId, 0), setInput(squatId, 1)],
      );

      final session = await sessionRepo.findById(id);
      expect(session, isNotNull);
      expect(session!.date, DateTime(2026, 6, 1));
      expect(session.focusLevel, 4);
      expect(session.memo, 'メモ');
      expect(await setRepo.findBySessionId(id), hasLength(2));
    });

    test('セットの値と並び順がそのまま保たれる', () async {
      final id = await sessionRepo.createSessionWithSets(
        date: DateTime(2026, 6, 1),
        focusLevel: 3,
        sets: [
          setInput(benchId, 0, weightKg: 60, reps: 10, rir: 2),
          setInput(benchId, 1, weightKg: 62.5, reps: 8, rir: 1),
          setInput(squatId, 2, weightKg: 80, reps: 5, rir: 0),
        ],
      );

      final sets = await setRepo.findBySessionId(id);

      expect(sets.map((s) => s.setOrder), [0, 1, 2]);
      expect(sets.map((s) => s.exerciseId), [benchId, benchId, squatId]);
      expect(sets.map((s) => s.weightKg), [60.0, 62.5, 80.0]);
      expect(sets.map((s) => s.reps), [10, 8, 5]);
      expect(sets.map((s) => s.rir), [2, 1, 0]);
    });

    test('途中のセットの保存に失敗したら、セッションも残らない（ロールバック）', () async {
      // NaN はSQLiteでNULLになり、NOT NULL制約で失敗する
      await expectLater(
        sessionRepo.createSessionWithSets(
          date: DateTime(2026, 6, 1),
          focusLevel: 4,
          sets: [
            setInput(benchId, 0),
            setInput(benchId, 1, weightKg: double.nan),
          ],
        ),
        throwsA(anything),
      );

      expect(await sessionRepo.findAll(), isEmpty);
      expect(await setRepo.findAll(), isEmpty);
    });
  });

  group('updateSessionWithSets', () {
    late int sessionId;

    setUp(() async {
      sessionId = await sessionRepo.createSessionWithSets(
        date: DateTime(2026, 6, 1),
        focusLevel: 3,
        memo: '更新前',
        sets: [setInput(benchId, 0), setInput(benchId, 1)],
      );
    });

    test('セッションの項目が更新され、セットが全置換される', () async {
      await sessionRepo.updateSessionWithSets(
        sessionId: sessionId,
        date: DateTime(2026, 7, 3),
        focusLevel: 5,
        memo: '更新後',
        sets: [
          setInput(squatId, 0, weightKg: 100, reps: 5, rir: 1),
          setInput(squatId, 1, weightKg: 100, reps: 4, rir: 0),
          setInput(benchId, 2, weightKg: 70, reps: 6, rir: 2),
        ],
      );

      final session = await sessionRepo.findById(sessionId);
      expect(session!.date, DateTime(2026, 7, 3));
      expect(session.focusLevel, 5);
      expect(session.memo, '更新後');

      final sets = await setRepo.findBySessionId(sessionId);
      expect(sets.map((s) => s.setOrder), [0, 1, 2]);
      expect(sets.map((s) => s.exerciseId), [squatId, squatId, benchId]);
      expect(sets.map((s) => s.weightKg), [100.0, 100.0, 70.0]);
    });

    test('memoをnullにできる', () async {
      await sessionRepo.updateSessionWithSets(
        sessionId: sessionId,
        date: DateTime(2026, 6, 1),
        focusLevel: 3,
        memo: null,
        sets: [setInput(benchId, 0)],
      );

      expect((await sessionRepo.findById(sessionId))!.memo, isNull);
    });

    test('他のセッションのセットには影響しない', () async {
      final otherId = await sessionRepo.createSessionWithSets(
        date: DateTime(2026, 6, 2),
        focusLevel: 2,
        sets: [setInput(squatId, 0, weightKg: 90), setInput(squatId, 1)],
      );

      await sessionRepo.updateSessionWithSets(
        sessionId: sessionId,
        date: DateTime(2026, 6, 1),
        focusLevel: 3,
        sets: [setInput(benchId, 0)],
      );

      final otherSets = await setRepo.findBySessionId(otherId);
      expect(otherSets, hasLength(2));
      expect(otherSets.first.weightKg, 90.0);
      expect((await sessionRepo.findById(otherId))!.focusLevel, 2);
    });

    test('途中のセットの保存に失敗したら、元のデータがそのまま残る（ロールバック）', () async {
      await expectLater(
        sessionRepo.updateSessionWithSets(
          sessionId: sessionId,
          date: DateTime(2026, 7, 3),
          focusLevel: 5,
          memo: '更新後',
          sets: [
            setInput(squatId, 0),
            setInput(squatId, 1, weightKg: double.nan),
          ],
        ),
        throwsA(anything),
      );

      final session = await sessionRepo.findById(sessionId);
      expect(session!.date, DateTime(2026, 6, 1));
      expect(session.focusLevel, 3);
      expect(session.memo, '更新前');

      final sets = await setRepo.findBySessionId(sessionId);
      expect(sets, hasLength(2));
      expect(sets.map((s) => s.exerciseId), [benchId, benchId]);
    });
  });
}
