import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/jst.dart';
import '../../data/providers.dart';
import '../exercise_master/exercise_master_notifier.dart';
import 'list_period.dart';
import 'workout_list_state.dart';

/// 一覧の期間と種目の選択。編集や削除で一覧を作り直しても残す
typedef ListSelection = ({int? month, bool showAll, int? exerciseId});

final workoutListSelectionProvider = StateProvider<ListSelection>(
  (ref) => (month: null, showAll: false, exerciseId: null),
);

class WorkoutListNotifier extends Notifier<WorkoutListState> {
  /// 最新の取得の番号。古い取得の結果を捨てるために使う
  int _generation = 0;

  @override
  WorkoutListState build() {
    ref.onDispose(() => _generation++);
    // 種目マスターが変更されたら再取得（種目名の変更を反映）
    ref.listen(exerciseMasterProvider, (_, _) => _fetch());
    Future.microtask(() => _fetch());
    final selection = ref.read(workoutListSelectionProvider);
    return WorkoutListState(
      isLoading: true,
      selectedMonth: selection.month,
      showAll: selection.showAll,
      selectedExerciseId: selection.exerciseId,
    );
  }

  /// 現在の選択を、一覧を作り直しても残るように控える
  void _remember() {
    ref.read(workoutListSelectionProvider.notifier).state = (
      month: state.selectedMonth,
      showAll: state.showAll,
      exerciseId: state.selectedExerciseId,
    );
  }

  /// 選択中の期間のデータを取得する
  Future<void> _fetch() async {
    final generation = ++_generation;
    final range = periodRange(
      today: todayJst(),
      month: state.selectedMonth,
      showAll: state.showAll,
    );
    final showAll = state.showAll;
    state = state.copyWith(isLoading: true, hasError: false);
    try {
      final sessionRepo = ref.read(workoutSessionRepositoryProvider);
      final setRepo = ref.read(workoutSetRepositoryProvider);

      final sessions = await sessionRepo.findByDateRange(
        from: range.from,
        to: range.to,
      );
      // 全期間はまとめて取得し、期間指定は表示するセッションの分だけ取得する
      final sets = showAll
          ? await setRepo.findAll()
          : await setRepo.findBySessionIds([
              for (final s in sessions) s.sessionId,
            ]);
      final exercises = await ref
          .read(exerciseMasterRepositoryProvider)
          .findAll();
      final dates = await sessionRepo.findAllDates();

      // 待っている間に期間が切り替わった場合は、古い結果を使わない
      if (generation != _generation) return;
      // 絞り込み中の種目が削除されていたら、絞り込みを解除する
      final selected = state.selectedExerciseId;
      final removed =
          selected != null && !exercises.any((e) => e.exerciseId == selected);
      state = state.copyWith(
        sessions: sessions,
        sets: sets,
        exercises: exercises,
        sessionDates: dates,
        isLoading: false,
        clearExercise: removed,
      );
      if (removed) _remember();
    } catch (e, st) {
      debugPrint('List fetch failed: $e\n$st');
      if (generation != _generation) return;
      state = state.copyWith(isLoading: false, hasError: true);
    }
  }

  /// 取得に失敗したときの再読み込み
  Future<void> reload() => _fetch();

  /// 月（yyyyMM）を指定する。null なら直近分を表示する
  void setMonthFilter(int? yyyyMM) {
    state = yyyyMM == null
        ? state.copyWith(clearMonth: true, showAll: false)
        : state.copyWith(selectedMonth: yyyyMM, showAll: false);
    _remember();
    _fetch();
  }

  /// 全期間を表示する
  void setShowAll() {
    state = state.copyWith(clearMonth: true, showAll: true);
    _remember();
    _fetch();
  }

  void setExerciseFilter(int? exerciseId) {
    state = exerciseId == null
        ? state.copyWith(clearExercise: true)
        : state.copyWith(selectedExerciseId: exerciseId);
    _remember();
  }
}

final workoutListProvider =
    NotifierProvider<WorkoutListNotifier, WorkoutListState>(
      WorkoutListNotifier.new,
    );
