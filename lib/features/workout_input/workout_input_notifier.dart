import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../shared/one_rm_provider.dart';
import '../shared/set_input_builder.dart';
import '../shared/workout_form_notifier.dart';
import '../workout_list/workout_list_notifier.dart';
import 'workout_input_state.dart';

class WorkoutInputNotifier extends Notifier<WorkoutInputState>
    implements WorkoutFormNotifier {
  @override
  WorkoutInputState build() => WorkoutInputState();

  @override
  void addExerciseCard() {
    state = state.copyWith(
      exerciseCards: [...state.exerciseCards, ExerciseCardState()],
    );
  }

  @override
  void removeExerciseCard(int cardIndex) {
    if (state.exerciseCards.length <= 1) return;
    final list = [...state.exerciseCards]..removeAt(cardIndex);
    state = state.copyWith(exerciseCards: list);
  }

  @override
  void setExerciseId(int cardIndex, int exerciseId) {
    final list = [...state.exerciseCards];
    list[cardIndex] = list[cardIndex].copyWith(exerciseId: exerciseId);
    state = state.copyWith(exerciseCards: list);
  }

  @override
  void addSet(int cardIndex) {
    final list = [...state.exerciseCards];
    final card = list[cardIndex];
    final lastSet = card.sets.last;
    // kgのみコピー、REP・RIRは空
    final newSet = SetRowState(weightKg: lastSet.weightKg);
    list[cardIndex] = card.copyWith(sets: [...card.sets, newSet]);
    state = state.copyWith(exerciseCards: list);
  }

  @override
  void removeSet(int cardIndex, int setIndex) {
    final card = state.exerciseCards[cardIndex];
    if (card.sets.length <= 1) return;
    final list = [...state.exerciseCards];
    final sets = [...card.sets]..removeAt(setIndex);
    list[cardIndex] = card.copyWith(sets: sets);
    state = state.copyWith(exerciseCards: list);
  }

  @override
  void updateWeight(int cardIndex, int setIndex, double? value) {
    _updateSet(cardIndex, setIndex, (s) => s.copyWith(weightKg: value));
  }

  @override
  void updateReps(int cardIndex, int setIndex, int? value) {
    _updateSet(cardIndex, setIndex, (s) => s.copyWith(reps: value));
  }

  @override
  void updateRir(int cardIndex, int setIndex, int? value) {
    _updateSet(cardIndex, setIndex, (s) => s.copyWith(rir: value));
  }

  void _updateSet(
    int cardIndex,
    int setIndex,
    SetRowState Function(SetRowState) update,
  ) {
    final cards = [...state.exerciseCards];
    final sets = [...cards[cardIndex].sets];
    sets[setIndex] = update(sets[setIndex]);
    cards[cardIndex] = cards[cardIndex].copyWith(sets: sets);
    state = state.copyWith(exerciseCards: cards);
  }

  void setFocusLevel(int level) {
    state = state.copyWith(focusLevel: level);
  }

  void setMemo(String memo) {
    state = state.copyWith(memo: memo);
  }

  void setDate(DateTime date) {
    final normalized = DateTime(date.year, date.month, date.day);
    state = state.copyWith(date: normalized);
  }

  Future<void> saveSession() async {
    if (!state.canSave()) return;
    state = state.copyWith(isSaving: true);

    try {
      final sessionRepo = ref.read(workoutSessionRepositoryProvider);

      await sessionRepo.createSessionWithSets(
        date: state.date,
        focusLevel: state.focusLevel!,
        memo: state.memo.isEmpty ? null : state.memo,
        sets: buildSetInputs(state.exerciseCards),
      );

      // 保存した記録が一覧で見えるように、期間と種目の選択は初期状態に戻す
      ref.invalidate(workoutListSelectionProvider);
      ref.invalidate(workoutListProvider);
      ref.invalidate(exerciseOneRmProvider);
      state = WorkoutInputState();
    } catch (e, st) {
      debugPrint('saveSession error: $e');
      debugPrint('$st');
      state = state.copyWith(isSaving: false);
      rethrow;
    }
  }
}

final workoutInputProvider =
    NotifierProvider<WorkoutInputNotifier, WorkoutInputState>(
      WorkoutInputNotifier.new,
    );
