import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/core/jst.dart';
import 'package:workout_tracker/data/database/app_database.dart';
import 'package:workout_tracker/data/providers.dart';
import 'package:workout_tracker/data/repositories/interface/exercise_master_repository.dart';
import 'package:workout_tracker/data/repositories/interface/workout_session_repository.dart';
import 'package:workout_tracker/data/repositories/interface/workout_set_repository.dart';
import 'package:workout_tracker/features/workout_list/workout_list_notifier.dart';
import 'package:workout_tracker/features/workout_list/workout_list_state.dart';

import '../../helpers/notifier_test_helpers.dart';

/// 期間の絞り込みまで再現するセッション用フェイクRepository
class FakeSessionRepo implements WorkoutSessionRepository {
  List<WorkoutSession> sessions = [];
  Object? error;

  /// 設定すると、次の1回の取得は完了するまで待つ
  Completer<void>? gate;

  final List<({DateTime? from, DateTime? to})> requests = [];

  @override
  Future<List<WorkoutSession>> findByDateRange({
    DateTime? from,
    DateTime? to,
  }) async {
    requests.add((from: from, to: to));
    final waiting = gate;
    gate = null;
    if (waiting != null) await waiting.future;
    if (error != null) throw error!;
    return [
      for (final s in sessions)
        if ((from == null || !s.date.isBefore(from)) &&
            (to == null || s.date.isBefore(to)))
          s,
    ];
  }

  @override
  Future<List<DateTime>> findAllDates() async => [
    for (final s in sessions) s.date,
  ];

  @override
  noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} は未使用');
}

/// セット用フェイクRepository
class FakeSetRepo implements WorkoutSetRepository {
  List<WorkoutSet> sets = [];
  final List<List<int>> idRequests = [];
  int findAllCalls = 0;

  @override
  Future<List<WorkoutSet>> findAll() async {
    findAllCalls++;
    return sets;
  }

  @override
  Future<List<WorkoutSet>> findBySessionIds(List<int> sessionIds) async {
    idRequests.add(sessionIds);
    return sets.where((s) => sessionIds.contains(s.sessionId)).toList();
  }

  @override
  noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} は未使用');
}

/// 種目用フェイクRepository
class FakeExerciseRepo implements ExerciseMasterRepository {
  List<ExerciseMaster> exercises = [];

  @override
  Future<List<ExerciseMaster>> findAll() async => exercises;

  @override
  noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} は未使用');
}

void main() {
  late FakeSessionRepo sessionRepo;
  late FakeSetRepo setRepo;
  late FakeExerciseRepo exerciseRepo;

  final today = todayJst();

  /// [n] ヶ月前の1日
  DateTime monthsAgo(int n) => DateTime(today.year, today.month - n, 1);

  int yyyyMM(DateTime d) => d.year * 100 + d.month;

  WorkoutSession session(int id, DateTime date) {
    return WorkoutSession(
      sessionId: id,
      date: date,
      focusLevel: 3,
      memo: null,
      createdAt: DateTime(2026, 1, 1),
    );
  }

  WorkoutSet set(int setId, int sessionId, int exerciseId) {
    return WorkoutSet(
      setId: setId,
      sessionId: sessionId,
      exerciseId: exerciseId,
      setOrder: 0,
      weightKg: 60.0,
      reps: 10,
      rir: 2,
      createdAt: DateTime(2026, 1, 1),
    );
  }

  setUp(() {
    sessionRepo = FakeSessionRepo();
    setRepo = FakeSetRepo();
    exerciseRepo = FakeExerciseRepo();
  });

  /// フェイクRepositoryを使うcontainerを生成し、初回の取得を待つ
  Future<ProviderContainer> start() async {
    final container = createContainer(
      overrides: [
        workoutSessionRepositoryProvider.overrideWithValue(sessionRepo),
        workoutSetRepositoryProvider.overrideWithValue(setRepo),
        exerciseMasterRepositoryProvider.overrideWithValue(exerciseRepo),
      ],
    );
    container.read(workoutListProvider);
    await settle();
    return container;
  }

  WorkoutListState stateOf(ProviderContainer c) => c.read(workoutListProvider);

  List<int> shownIds(ProviderContainer c) => [
    for (final s in stateOf(c).filteredSessions) s.sessionId,
  ];

  group('期間を指定した取得', () {
    setUp(() {
      sessionRepo.sessions = [
        session(1, monthsAgo(0)),
        session(2, monthsAgo(2)),
        session(3, monthsAgo(5)),
      ];
    });

    test('初期表示は直近3ヶ月だけを取得する', () async {
      final c = await start();

      expect(shownIds(c), [1, 2]);
      expect(sessionRepo.requests.last.from, monthsAgo(2));
      expect(sessionRepo.requests.last.to, isNull);
      expect(stateOf(c).isLoading, isFalse);
    });

    test('セットは表示するセッションの分だけを取得する', () async {
      await start();

      expect(setRepo.idRequests.last, [1, 2]);
      expect(setRepo.findAllCalls, 0);
    });

    test('月を指定すると、その月を取得する', () async {
      final c = await start();

      c.read(workoutListProvider.notifier).setMonthFilter(yyyyMM(monthsAgo(5)));
      await settle();

      expect(shownIds(c), [3]);
      expect(sessionRepo.requests.last.from, monthsAgo(5));
      expect(sessionRepo.requests.last.to, monthsAgo(4));
      expect(setRepo.idRequests.last, [3]);
    });

    test('全期間を指定すると、制限なしで全件取得する', () async {
      final c = await start();

      c.read(workoutListProvider.notifier).setShowAll();
      await settle();

      expect(shownIds(c), [1, 2, 3]);
      expect(sessionRepo.requests.last.from, isNull);
      expect(sessionRepo.requests.last.to, isNull);
      expect(setRepo.findAllCalls, 1);
      expect(stateOf(c).showAll, isTrue);
    });

    test('月の指定を解除すると、直近3ヶ月に戻る', () async {
      final c = await start();
      final notifier = c.read(workoutListProvider.notifier);
      notifier.setShowAll();
      await settle();

      notifier.setMonthFilter(null);
      await settle();

      expect(shownIds(c), [1, 2]);
      expect(stateOf(c).showAll, isFalse);
      expect(stateOf(c).selectedMonth, isNull);
    });

    test('月の選択肢は、表示していない月も含み、新しい順で重複しない', () async {
      sessionRepo.sessions.add(session(4, monthsAgo(5)));
      final c = await start();

      expect(stateOf(c).availableMonths, [
        yyyyMM(monthsAgo(0)),
        yyyyMM(monthsAgo(2)),
        yyyyMM(monthsAgo(5)),
      ]);
    });
  });

  group('種目フィルター', () {
    setUp(() {
      exerciseRepo.exercises = [
        for (final id in [10, 20])
          ExerciseMaster(
            exerciseId: id,
            name: '種目$id',
            sortOrder: id,
            createdAt: DateTime(2026, 1, 1),
          ),
      ];
      sessionRepo.sessions = [
        session(1, monthsAgo(0)),
        session(2, monthsAgo(1)),
        session(3, monthsAgo(5)),
      ];
      setRepo.sets = [set(1, 1, 10), set(2, 2, 20), set(3, 3, 10)];
    });

    test('表示中の期間の中で絞り込む', () async {
      final c = await start();

      c.read(workoutListProvider.notifier).setExerciseFilter(10);

      expect(shownIds(c), [1]);
    });

    test('全期間にすると、古い記録も絞り込みの対象になる', () async {
      final c = await start();
      final notifier = c.read(workoutListProvider.notifier);
      notifier.setExerciseFilter(10);

      notifier.setShowAll();
      await settle();

      expect(shownIds(c), [1, 3]);
    });

    test('月と種目はAND条件', () async {
      final c = await start();
      final notifier = c.read(workoutListProvider.notifier);
      notifier.setExerciseFilter(20);

      notifier.setMonthFilter(yyyyMM(monthsAgo(1)));
      await settle();
      expect(shownIds(c), [2]);

      notifier.setMonthFilter(yyyyMM(monthsAgo(5)));
      await settle();
      expect(shownIds(c), isEmpty);
    });
  });

  group('失敗と競合', () {
    setUp(() {
      sessionRepo.sessions = [
        session(1, monthsAgo(0)),
        session(2, monthsAgo(5)),
      ];
    });

    test('取得に失敗したら hasError になり、読み込み中は解除される', () async {
      sessionRepo.error = Exception('network');

      final c = await start();

      expect(stateOf(c).hasError, isTrue);
      expect(stateOf(c).isLoading, isFalse);
    });

    test('再読み込みで復帰できる', () async {
      sessionRepo.error = Exception('network');
      final c = await start();

      sessionRepo.error = null;
      await c.read(workoutListProvider.notifier).reload();

      expect(stateOf(c).hasError, isFalse);
      expect(shownIds(c), [1]);
    });

    test('後から届いた古い期間の結果は使わない', () async {
      final gate = Completer<void>();
      sessionRepo.gate = gate;
      final c = await start(); // 初回（直近3ヶ月）は待ち状態

      c.read(workoutListProvider.notifier).setShowAll();
      await settle();
      expect(shownIds(c), [1, 2]);

      gate.complete();
      await settle();

      expect(shownIds(c), [1, 2]);
      expect(stateOf(c).showAll, isTrue);
    });
  });
}
