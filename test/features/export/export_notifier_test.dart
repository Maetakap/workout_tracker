import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/data/database/app_database.dart';
import 'package:workout_tracker/data/providers.dart';
import 'package:workout_tracker/data/repositories/interface/exercise_master_repository.dart';
import 'package:workout_tracker/data/repositories/interface/workout_session_repository.dart';
import 'package:workout_tracker/data/repositories/interface/workout_set_repository.dart';
import 'package:workout_tracker/features/export/export_notifier.dart';
import 'package:workout_tracker/features/export/file_export_service.dart';

import '../../helpers/notifier_test_helpers.dart';

/// findAll()だけ実装するフェイクRepository（[error] が指定されたら投げる）
class _FakeExerciseRepo implements ExerciseMasterRepository {
  _FakeExerciseRepo(this._items, {this.error});
  final List<ExerciseMaster> _items;
  final Object? error;

  @override
  Future<List<ExerciseMaster>> findAll() async {
    if (error != null) throw error!;
    return _items;
  }

  @override
  noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('未使用メソッド: ${invocation.memberName}');
}

class _FakeSessionRepo implements WorkoutSessionRepository {
  _FakeSessionRepo(this._items);
  final List<WorkoutSession> _items;

  @override
  Future<List<WorkoutSession>> findAll() async => _items;

  @override
  noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('未使用メソッド: ${invocation.memberName}');
}

class _FakeSetRepo implements WorkoutSetRepository {
  _FakeSetRepo(this._items);
  final List<WorkoutSet> _items;

  @override
  Future<List<WorkoutSet>> findAll() async => _items;

  @override
  noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('未使用メソッド: ${invocation.memberName}');
}

/// 保存内容を記録するフェイク。[gate] を渡すと完了するまで保存を待つ。
class _FakeFileExportService implements FileExportService {
  _FakeFileExportService({this.error, this.gate});

  /// 非nullのとき、保存で投げる（テスト中に差し替えて再実行を確認できる）
  Object? error;
  final Completer<void>? gate;
  final List<({String name, String content})> saved = [];

  @override
  Future<void> saveJson({required String name, required String content}) async {
    if (gate != null) await gate!.future;
    if (error != null) throw error!;
    saved.add((name: name, content: content));
  }
}

ExerciseMaster _exercise() => ExerciseMaster(
  exerciseId: 1,
  name: 'ベンチプレス',
  sortOrder: 0,
  createdAt: DateTime(2026, 1, 1),
);

WorkoutSession _session() => WorkoutSession(
  sessionId: 1,
  date: DateTime(2026, 6, 1),
  focusLevel: 3,
  memo: null,
  createdAt: DateTime(2026, 6, 1),
);

WorkoutSet _set() => WorkoutSet(
  setId: 1,
  sessionId: 1,
  exerciseId: 1,
  setOrder: 0,
  weightKg: 60,
  reps: 10,
  rir: 2,
  createdAt: DateTime(2026, 6, 1),
);

void main() {
  ProviderContainerHolder make({
    List<ExerciseMaster>? exercises,
    List<WorkoutSession>? sessions,
    List<WorkoutSet>? sets,
    Object? readError,
    required _FakeFileExportService service,
  }) {
    final container = createContainer(
      overrides: [
        exerciseMasterRepositoryProvider.overrideWithValue(
          _FakeExerciseRepo(exercises ?? [_exercise()], error: readError),
        ),
        workoutSessionRepositoryProvider.overrideWithValue(
          _FakeSessionRepo(sessions ?? [_session()]),
        ),
        workoutSetRepositoryProvider.overrideWithValue(
          _FakeSetRepo(sets ?? [_set()]),
        ),
        fileExportServiceProvider.overrideWithValue(service),
      ],
    );
    return ProviderContainerHolder(container);
  }

  group('ExportNotifier.exportAll', () {
    test('成功：JSONが保存され、ファイル名が返る', () async {
      final service = _FakeFileExportService();
      final h = make(service: service);

      final result = await h.notifier.exportAll();

      expect(result.status, ExportStatus.saved);
      expect(result.fileName, endsWith('.json'));
      expect(service.saved, hasLength(1));
      expect(service.saved.single.name, startsWith('workout_tracker_export_'));
      expect('${service.saved.single.name}.json', result.fileName);

      final data =
          jsonDecode(service.saved.single.content) as Map<String, dynamic>;
      expect(data['version'], 1);
      expect(data['exercises'], hasLength(1));
      expect(data['sessions'], hasLength(1));
      expect(data['sets'], hasLength(1));
      expect(h.state.isLoading, isFalse);
      expect(h.state.hasError, isFalse);
    });

    test('データなし：保存せず noData を返す', () async {
      final service = _FakeFileExportService();
      final h = make(exercises: [], sessions: [], sets: [], service: service);

      final result = await h.notifier.exportAll();

      expect(result.status, ExportStatus.noData);
      expect(service.saved, isEmpty);
      expect(h.state.isLoading, isFalse);
    });

    test('種目だけあってセッションがなくても書き出す', () async {
      final service = _FakeFileExportService();
      final h = make(sessions: [], sets: [], service: service);

      final result = await h.notifier.exportAll();

      expect(result.status, ExportStatus.saved);
      expect(service.saved, hasLength(1));
    });

    test('データの読み込みに失敗：failed を返し、保存しない', () async {
      final service = _FakeFileExportService();
      final h = make(readError: Exception('db error'), service: service);

      final result = await h.notifier.exportAll();

      expect(result.status, ExportStatus.failed);
      expect(service.saved, isEmpty);
      expect(h.state.hasError, isTrue);
      expect(h.state.isLoading, isFalse);
    });

    test('ファイルの保存に失敗：failed を返す', () async {
      final service = _FakeFileExportService(error: Exception('disk full'));
      final h = make(service: service);

      final result = await h.notifier.exportAll();

      expect(result.status, ExportStatus.failed);
      expect(h.state.hasError, isTrue);
    });

    test('失敗のあとでも、同じNotifierで再実行すると成功できる', () async {
      final service = _FakeFileExportService(error: Exception('disk full'));
      final h = make(service: service);
      final failed = await h.notifier.exportAll();
      expect(failed.status, ExportStatus.failed);

      service.error = null;
      final result = await h.notifier.exportAll();

      expect(result.status, ExportStatus.saved);
      expect(service.saved, hasLength(1));
      expect(h.state.hasError, isFalse);
    });

    test('実行中の再実行は inProgress を返し、二重に保存しない', () async {
      final gate = Completer<void>();
      final service = _FakeFileExportService(gate: gate);
      final h = make(service: service);

      final first = h.notifier.exportAll();
      await settle();
      expect(h.state.isLoading, isTrue);

      final second = await h.notifier.exportAll();
      expect(second.status, ExportStatus.inProgress);

      gate.complete();
      final firstResult = await first;
      expect(firstResult.status, ExportStatus.saved);
      expect(service.saved, hasLength(1));
    });
  });
}

/// コンテナと、よく使う参照をまとめる（テストの記述を短くするため）
class ProviderContainerHolder {
  ProviderContainerHolder(this.container);
  final ProviderContainer container;

  ExportNotifier get notifier => container.read(exportProvider.notifier);
  AsyncValue<void> get state => container.read(exportProvider);
}
