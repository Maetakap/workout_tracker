import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/features/shared/set_input_builder.dart';
import 'package:workout_tracker/features/workout_input/workout_input_state.dart';

SetRowState row(double weightKg, int reps, int rir) =>
    SetRowState(weightKg: weightKg, reps: reps, rir: rir);

void main() {
  group('buildSetInputs', () {
    test('カードをまたいで setOrder が 0 からの通し番号になる', () {
      final inputs = buildSetInputs([
        ExerciseCardState(
          exerciseId: 1,
          sets: [row(60, 10, 2), row(62.5, 8, 1)],
        ),
        ExerciseCardState(exerciseId: 2, sets: [row(80, 5, 0)]),
      ]);

      expect(inputs.map((s) => s.setOrder), [0, 1, 2]);
    });

    test('種目ID・重量・回数・RIRがそのまま対応する', () {
      final inputs = buildSetInputs([
        ExerciseCardState(
          exerciseId: 1,
          sets: [row(60, 10, 2), row(62.5, 8, 1)],
        ),
        ExerciseCardState(exerciseId: 2, sets: [row(80, 5, 0)]),
      ]);

      expect(inputs.map((s) => s.exerciseId), [1, 1, 2]);
      expect(inputs.map((s) => s.weightKg), [60.0, 62.5, 80.0]);
      expect(inputs.map((s) => s.reps), [10, 8, 5]);
      expect(inputs.map((s) => s.rir), [2, 1, 0]);
    });

    test('カードの順・セットの順が保たれる（種目IDの大小に依存しない）', () {
      final inputs = buildSetInputs([
        ExerciseCardState(exerciseId: 9, sets: [row(10, 1, 1)]),
        ExerciseCardState(exerciseId: 3, sets: [row(20, 2, 2)]),
      ]);

      expect(inputs.map((s) => s.exerciseId), [9, 3]);
    });

    test('カードが空なら空のリスト', () {
      expect(buildSetInputs([]), isEmpty);
    });

    test('セットが0件のカードがあっても番号が飛ばない', () {
      final inputs = buildSetInputs([
        ExerciseCardState(exerciseId: 1, sets: [row(60, 10, 2)]),
        ExerciseCardState(exerciseId: 2, sets: []),
        ExerciseCardState(exerciseId: 3, sets: [row(40, 12, 3)]),
      ]);

      expect(inputs.map((s) => s.setOrder), [0, 1]);
      expect(inputs.map((s) => s.exerciseId), [1, 3]);
    });

    test('SetInput.toJson はRPCに渡すキー名と値になる', () {
      final json = buildSetInputs([
        ExerciseCardState(exerciseId: 1, sets: [row(62.5, 8, 1)]),
      ]).single.toJson();

      expect(json, {
        'exerciseId': 1,
        'setOrder': 0,
        'weightKg': 62.5,
        'reps': 8,
        'rir': 1,
      });
    });
  });
}
