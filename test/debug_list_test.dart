// 一時的な確認用（マージしない）
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/core/jst.dart';
import 'package:workout_tracker/data/database/app_database.dart';
import 'package:workout_tracker/data/providers.dart';
import 'package:workout_tracker/features/exercise_master/exercise_master_notifier.dart';
import 'package:workout_tracker/features/workout_list/workout_list_notifier.dart';
import 'package:workout_tracker/features/workout_list/workout_list_screen.dart';

import 'features/workout_list/workout_list_notifier_test.dart';

void report(String m) {
  // ignore: avoid_print
  print('::error title=diag::${m.replaceAll('\n', ' / ')}');
}

String short(Object? e) {
  final s = '$e';
  return s.length > 220 ? s.substring(0, 220) : s;
}

ExerciseMaster ex(int id, String name) => ExerciseMaster(
  exerciseId: id,
  name: name,
  sortOrder: id,
  createdAt: DateTime(2026, 1, 1),
);

void main() {
  final today = todayJst();
  late FakeSessionRepo sr;
  late FakeSetRepo st;
  late FakeExerciseRepo er;

  setUp(() {
    sr = FakeSessionRepo()
      ..sessions = [
        for (final (id, months) in [(1, 0), (2, 6)])
          WorkoutSession(
            sessionId: id,
            date: DateTime(today.year, today.month - months, 1),
            focusLevel: 3,
            memo: null,
            createdAt: DateTime(2026, 1, 1),
          ),
      ];
    st = FakeSetRepo()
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
    er = FakeExerciseRepo()..exercises = [ex(10, 'ベンチ'), ex(20, 'スクワット')];
  });

  Future<ProviderContainer> open(WidgetTester tester) async {
    final c = ProviderContainer(
      overrides: [
        workoutSessionRepositoryProvider.overrideWithValue(sr),
        workoutSetRepositoryProvider.overrideWithValue(st),
        exerciseMasterRepositoryProvider.overrideWithValue(er),
      ],
    );
    addTearDown(c.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: const MaterialApp(home: WorkoutListScreen()),
      ),
    );
    await tester.pumpAndSettle();
    return c;
  }

  Object? shown(WidgetTester tester, int i) => tester
      .state<FormFieldState<int?>>(
        find.byType(DropdownButtonFormField<int?>).at(i),
      )
      .value;

  testWidgets('A 種目で絞り込み中に一覧を作り直す', (tester) async {
    final c = await open(tester);
    c.read(workoutListProvider.notifier).setExerciseFilter(10);
    await tester.pumpAndSettle();
    final before = shown(tester, 1);
    c.invalidate(workoutListProvider);
    await tester.pump();
    final e1 = tester.takeException();
    await tester.pumpAndSettle();
    final e2 = tester.takeException();
    report(
      'A 前の表示=$before 後の表示=${shown(tester, 1)} '
      'state=${c.read(workoutListProvider).selectedExerciseId} '
      '例外=${short(e1)} / ${short(e2)}',
    );
  });

  testWidgets('B 選択中の種目を削除する', (tester) async {
    final errors = <String>[];
    final original = FlutterError.onError;
    final c = await open(tester);
    c.read(workoutListProvider.notifier).setExerciseFilter(10);
    await tester.pumpAndSettle();
    FlutterError.onError = (d) => errors.add(short(d.exception));
    er.exercises = [ex(20, 'スクワット')];
    c.invalidate(exerciseMasterProvider);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    FlutterError.onError = original;
    report(
      'B state=${c.read(workoutListProvider).selectedExerciseId} '
      '例外数=${errors.length} 最初=${errors.isEmpty ? '-' : errors.first}',
    );
  });

  testWidgets('C 古い月を表示中に一覧を作り直す', (tester) async {
    final c = await open(tester);
    final old = DateTime(today.year, today.month - 6, 1);
    c
        .read(workoutListProvider.notifier)
        .setMonthFilter(old.year * 100 + old.month);
    await tester.pumpAndSettle();
    final before = shown(tester, 0);
    c.invalidate(workoutListProvider);
    await tester.pumpAndSettle();
    final e = tester.takeException();
    report(
      'C 前の表示=$before 後の表示=${shown(tester, 0)} '
      'state=${c.read(workoutListProvider).selectedMonth} 例外=${short(e)}',
    );
  });
}
