import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/core/jst.dart';
import 'package:workout_tracker/data/database/app_database.dart';
import 'package:workout_tracker/data/providers.dart';
import 'package:workout_tracker/data/repositories/interface/set_input.dart';
import 'package:workout_tracker/features/exercise_master/exercise_master_notifier.dart';
import 'package:workout_tracker/features/workout_input/workout_input_notifier.dart';
import 'package:workout_tracker/features/workout_list/workout_list_notifier.dart';
import 'package:workout_tracker/features/workout_list/workout_list_screen.dart';

import 'workout_list_notifier_test.dart';

/// 保存もできるセッション用フェイク
class _SavingSessionRepo extends FakeSessionRepo {
  @override
  Future<int> createSessionWithSets({
    required DateTime date,
    required int focusLevel,
    String? memo,
    required List<SetInput> sets,
  }) async => 99;
}

ExerciseMaster exercise(int id, String name) => ExerciseMaster(
  exerciseId: id,
  name: name,
  sortOrder: id,
  createdAt: DateTime(2026, 1, 1),
);

void main() {
  final today = todayJst();
  final oldMonth = DateTime(today.year, today.month - 6, 1);
  final oldYyyyMM = oldMonth.year * 100 + oldMonth.month;

  late _SavingSessionRepo sessionRepo;
  late FakeSetRepo setRepo;
  late FakeExerciseRepo exerciseRepo;

  setUp(() {
    sessionRepo = _SavingSessionRepo()
      ..sessions = [
        for (final (id, date) in [(1, today), (2, oldMonth)])
          WorkoutSession(
            sessionId: id,
            date: date,
            focusLevel: 3,
            memo: null,
            createdAt: DateTime(2026, 1, 1),
          ),
      ];
    setRepo = FakeSetRepo()
      ..sets = [
        for (final id in [1, 2])
          WorkoutSet(
            setId: id,
            sessionId: id,
            exerciseId: 10,
            setOrder: 0,
            weightKg: 60,
            reps: 10,
            rir: 2,
            createdAt: DateTime(2026, 1, 1),
          ),
      ];
    exerciseRepo = FakeExerciseRepo()
      ..exercises = [exercise(10, 'ベンチ'), exercise(20, 'スクワット')];
  });

  Future<ProviderContainer> open(WidgetTester tester) async {
    final container = ProviderContainer(
      overrides: [
        workoutSessionRepositoryProvider.overrideWithValue(sessionRepo),
        workoutSetRepositoryProvider.overrideWithValue(setRepo),
        exerciseMasterRepositoryProvider.overrideWithValue(exerciseRepo),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: WorkoutListScreen()),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  /// [index] 番目のドロップダウン（0: 期間、1: 種目）の表示中の値
  int? shownValue(WidgetTester tester, int index) => tester
      .state<FormFieldState<int?>>(
        find.byType(DropdownButtonFormField<int?>).at(index),
      )
      .value;

  testWidgets('一覧を作り直しても、月と種目の選択と表示が残る', (tester) async {
    final c = await open(tester);
    final notifier = c.read(workoutListProvider.notifier);
    notifier.setMonthFilter(oldYyyyMM);
    notifier.setExerciseFilter(10);
    await tester.pumpAndSettle();

    c.invalidate(workoutListProvider);
    await tester.pumpAndSettle();

    final state = c.read(workoutListProvider);
    expect(state.selectedMonth, oldYyyyMM);
    expect(state.selectedExerciseId, 10);
    expect(state.filteredSessions.map((s) => s.sessionId), [2]);
    expect(shownValue(tester, 0), oldYyyyMM);
    expect(shownValue(tester, 1), 10);
    expect(tester.takeException(), isNull);
  });

  testWidgets('一覧を作り直しても、全期間の選択が残る', (tester) async {
    final c = await open(tester);
    c.read(workoutListProvider.notifier).setShowAll();
    await tester.pumpAndSettle();

    c.invalidate(workoutListProvider);
    await tester.pumpAndSettle();

    expect(c.read(workoutListProvider).showAll, isTrue);
    expect(c.read(workoutListProvider).filteredSessions, hasLength(2));
  });

  testWidgets('絞り込み中の種目を削除すると、エラーなく絞り込みが解除される', (tester) async {
    final c = await open(tester);
    c.read(workoutListProvider.notifier).setExerciseFilter(10);
    await tester.pumpAndSettle();

    exerciseRepo.exercises = [exercise(20, 'スクワット')];
    c.invalidate(exerciseMasterProvider);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(c.read(workoutListProvider).selectedExerciseId, isNull);
    expect(c.read(workoutListSelectionProvider).exerciseId, isNull);
    expect(shownValue(tester, 1), isNull);
  });

  testWidgets('直近より前の日付で保存すると、その月が選ばれて表示される', (tester) async {
    final c = await open(tester);
    c.read(workoutListProvider.notifier).setExerciseFilter(20);
    await tester.pumpAndSettle();

    final input = c.read(workoutInputProvider.notifier);
    input.setDate(oldMonth);
    input.setExerciseId(0, 10);
    input.updateWeight(0, 0, 60);
    input.updateReps(0, 0, 10);
    input.updateRir(0, 0, 2);
    input.setFocusLevel(3);
    await input.saveSession();
    await tester.pumpAndSettle();

    final state = c.read(workoutListProvider);
    expect(state.selectedMonth, oldYyyyMM);
    expect(state.selectedExerciseId, isNull);
    expect(state.filteredSessions.map((s) => s.sessionId), [2]);
    expect(shownValue(tester, 0), oldYyyyMM);
    expect(tester.takeException(), isNull);
  });

  testWidgets('新しい記録を保存すると、選択は初期状態に戻る', (tester) async {
    final c = await open(tester);
    final notifier = c.read(workoutListProvider.notifier);
    notifier.setMonthFilter(oldYyyyMM);
    notifier.setExerciseFilter(10);
    await tester.pumpAndSettle();

    final input = c.read(workoutInputProvider.notifier);
    input.setExerciseId(0, 10);
    input.updateWeight(0, 0, 60);
    input.updateReps(0, 0, 10);
    input.updateRir(0, 0, 2);
    input.setFocusLevel(3);
    await input.saveSession();
    await tester.pumpAndSettle();

    final state = c.read(workoutListProvider);
    expect(state.selectedMonth, isNull);
    expect(state.showAll, isFalse);
    expect(state.selectedExerciseId, isNull);
  });
}
