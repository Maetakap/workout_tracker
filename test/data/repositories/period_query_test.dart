import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/data/database/app_database.dart';
import 'package:workout_tracker/data/repositories/drift/drift_workout_session_repository.dart';
import 'package:workout_tracker/data/repositories/drift/drift_workout_set_repository.dart';
import 'package:workout_tracker/data/repositories/interface/set_input.dart';

import '../../helpers/test_database.dart';

void main() {
  late AppDatabase db;
  late DriftWorkoutSessionRepository sessionRepo;
  late DriftWorkoutSetRepository setRepo;
  final ids = <int>[];

  setUp(() async {
    db = createTestDatabase();
    sessionRepo = DriftWorkoutSessionRepository(db);
    setRepo = DriftWorkoutSetRepository(db);
    ids.clear();
    for (final date in [
      DateTime(2026, 9, 30),
      DateTime(2026, 10, 1),
      DateTime(2026, 10, 31),
      DateTime(2026, 11, 1),
    ]) {
      ids.add(
        await sessionRepo.createSessionWithSets(
          date: date,
          focusLevel: 3,
          sets: const [
            SetInput(
              exerciseId: 1,
              setOrder: 0,
              weightKg: 60,
              reps: 10,
              rir: 2,
            ),
          ],
        ),
      );
    }
  });

  tearDown(() async {
    await db.close();
  });

  test('findByDateRange: 開始は含み、終了は含まない（新しい順）', () async {
    final sessions = await sessionRepo.findByDateRange(
      from: DateTime(2026, 10, 1),
      to: DateTime(2026, 11, 1),
    );

    expect(sessions.map((s) => s.date), [
      DateTime(2026, 10, 31),
      DateTime(2026, 10, 1),
    ]);
  });

  test('findByDateRange: 指定がなければ全件', () async {
    expect(await sessionRepo.findByDateRange(), hasLength(4));
  });

  test('findAllDates: 全セッションの日付', () async {
    expect(await sessionRepo.findAllDates(), hasLength(4));
  });

  test('findBySessionIds: 指定したセッションのセットだけ', () async {
    final sets = await setRepo.findBySessionIds([ids[1], ids[2]]);

    expect(sets.map((s) => s.sessionId), [ids[1], ids[2]]);
  });

  test('findBySessionIds: 空なら空', () async {
    expect(await setRepo.findBySessionIds([]), isEmpty);
  });
}
