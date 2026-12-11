import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/data/database/app_database.dart';
import 'package:workout_tracker/data/providers.dart';
import 'package:workout_tracker/data/repositories/interface/data_import_repository.dart';
import 'package:workout_tracker/features/exercise_master/exercise_master_notifier.dart';
import 'package:workout_tracker/features/exercise_master/exercise_master_state.dart';
import 'package:workout_tracker/features/export/export_data.dart';
import 'package:workout_tracker/features/import/import_notifier.dart';
import 'package:workout_tracker/features/shared/one_rm_provider.dart';
import 'package:workout_tracker/features/workout_detail/workout_detail_provider.dart';
import 'package:workout_tracker/features/workout_list/workout_list_notifier.dart';
import 'package:workout_tracker/features/workout_list/workout_list_state.dart';

import '../../helpers/notifier_test_helpers.dart';

class _FakeImportRepository implements DataImportRepository {
  _FakeImportRepository({this.error, this.gate});

  Object? error;
  final Completer<void>? gate;
  final List<Map<String, dynamic>> payloads = [];

  @override
  Future<ImportCounts> replaceAll(Map<String, dynamic> payload) async {
    payloads.add(payload);
    if (gate != null) await gate!.future;
    if (error != null) throw error!;
    return const ImportCounts(exercises: 1, sessions: 2, sets: 3);
  }
}

/// 画面の表示用データを作り直したかを数えるフェイク
int listBuilds = 0;
int exerciseBuilds = 0;
int oneRmBuilds = 0;
int detailBuilds = 0;

class _CountingListNotifier extends WorkoutListNotifier {
  @override
  WorkoutListState build() {
    listBuilds++;
    return const WorkoutListState();
  }
}

class _CountingExerciseNotifier extends ExerciseMasterNotifier {
  @override
  ExerciseMasterState build() {
    exerciseBuilds++;
    return const ExerciseMasterState();
  }
}

ExportData sampleData() => ExportData(
  exportedAt: DateTime(2026, 11, 13, 15, 30, 45),
  exercises: [
    ExerciseMaster(
      exerciseId: 1,
      name: 'ベンチプレス',
      sortOrder: 0,
      createdAt: DateTime(2026, 1, 1, 9),
    ),
  ],
  sessions: [
    WorkoutSession(
      sessionId: 1,
      date: DateTime(2026, 11, 13),
      focusLevel: 4,
      memo: null,
      createdAt: DateTime(2026, 11, 13, 9),
    ),
  ],
  sets: [
    WorkoutSet(
      setId: 1,
      sessionId: 1,
      exerciseId: 1,
      setOrder: 0,
      weightKg: 60,
      reps: 10,
      rir: 2,
      createdAt: DateTime(2026, 11, 13, 9),
    ),
  ],
);

void main() {
  setUp(() {
    listBuilds = 0;
    exerciseBuilds = 0;
    oneRmBuilds = 0;
    detailBuilds = 0;
  });

  ProviderContainer make(_FakeImportRepository repo) {
    return createContainer(
      overrides: [
        dataImportRepositoryProvider.overrideWithValue(repo),
        workoutListProvider.overrideWith(_CountingListNotifier.new),
        exerciseMasterProvider.overrideWith(_CountingExerciseNotifier.new),
        exerciseOneRmProvider.overrideWith((ref) async {
          oneRmBuilds++;
          return <int, double?>{};
        }),
        workoutDetailProvider.overrideWith((ref, id) async {
          detailBuilds++;
          return null;
        }),
      ],
    );
  }

  /// 画面で使われている状態を、一度読み込んで作っておく
  Future<void> warmUp(ProviderContainer c) async {
    c.read(workoutListProvider);
    c.read(exerciseMasterProvider);
    await c.read(exerciseOneRmProvider.future);
    await c.read(workoutDetailProvider(1).future);
  }

  void expectAllRebuilt() {
    // 1回目（warmUp）＋ 取り込み後の読み直し
    expect(listBuilds, 2, reason: '一覧');
    expect(exerciseBuilds, 2, reason: '種目マスタ');
    expect(oneRmBuilds, 2, reason: '推定1RM');
    expect(detailBuilds, 2, reason: '詳細');
  }

  Future<void> readAgain(ProviderContainer c) async {
    c.read(workoutListProvider);
    c.read(exerciseMasterProvider);
    await c.read(exerciseOneRmProvider.future);
    await c.read(workoutDetailProvider(1).future);
  }

  group('ImportNotifier.importData', () {
    test('成功：エクスポート形式のMapをRepositoryに渡し、件数を返す', () async {
      final repo = _FakeImportRepository();
      final c = make(repo);
      final data = sampleData();

      final result = await c.read(importProvider.notifier).importData(data);

      expect(result.status, ImportStatus.imported);
      expect(result.counts?.sessions, 2);
      expect(repo.payloads, hasLength(1));
      expect(repo.payloads.single, data.toMap());
      expect(c.read(importProvider).isLoading, isFalse);
      expect(c.read(importProvider).hasError, isFalse);
    });

    test('成功：一覧・種目マスタ・推定1RM・詳細の表示用データが読み直される', () async {
      final c = make(_FakeImportRepository());
      await warmUp(c);

      await c.read(importProvider.notifier).importData(sampleData());
      await readAgain(c);

      expectAllRebuilt();
    });

    test('失敗：failed を返し、stateがエラーになる', () async {
      final repo = _FakeImportRepository(error: Exception('network'));
      final c = make(repo);

      final result = await c
          .read(importProvider.notifier)
          .importData(sampleData());

      expect(result.status, ImportStatus.failed);
      expect(result.counts, isNull);
      expect(c.read(importProvider).hasError, isTrue);
      expect(c.read(importProvider).isLoading, isFalse);
    });

    test('失敗でも、表示用データは実際の状態に合わせて読み直される', () async {
      final c = make(_FakeImportRepository(error: Exception('network')));
      await warmUp(c);

      await c.read(importProvider.notifier).importData(sampleData());
      await readAgain(c);

      expectAllRebuilt();
    });

    test('失敗のあとで、同じNotifierから再実行すると成功できる', () async {
      final repo = _FakeImportRepository(error: Exception('network'));
      final c = make(repo);
      final notifier = c.read(importProvider.notifier);
      await notifier.importData(sampleData());

      repo.error = null;
      final result = await notifier.importData(sampleData());

      expect(result.status, ImportStatus.imported);
      expect(c.read(importProvider).hasError, isFalse);
      expect(repo.payloads, hasLength(2));
    });

    test('実行中の再実行は inProgress を返し、二重に送らない', () async {
      final gate = Completer<void>();
      final repo = _FakeImportRepository(gate: gate);
      final c = make(repo);
      final notifier = c.read(importProvider.notifier);

      final first = notifier.importData(sampleData());
      await settle();
      expect(c.read(importProvider).isLoading, isTrue);

      final second = await notifier.importData(sampleData());
      expect(second.status, ImportStatus.inProgress);

      gate.complete();
      expect((await first).status, ImportStatus.imported);
      expect(repo.payloads, hasLength(1));
    });
  });
}
