import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:workout_tracker/data/database/app_database.dart';
import 'package:workout_tracker/features/export/export_notifier.dart';
import 'package:workout_tracker/features/workout_list/workout_list_notifier.dart';
import 'package:workout_tracker/features/workout_list/workout_list_screen.dart';
import 'package:workout_tracker/features/workout_list/workout_list_state.dart';

void main() {
  WorkoutSession makeSession({required int id, required DateTime date}) {
    return WorkoutSession(
      sessionId: id,
      date: date,
      focusLevel: 3,
      memo: null,
      createdAt: DateTime(2026, 1, 1),
    );
  }

  WorkoutSet makeSet({
    required int setId,
    required int sessionId,
    required int exerciseId,
  }) {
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

  ExerciseMaster makeExercise({required int id, required String name}) {
    return ExerciseMaster(
      exerciseId: id,
      name: name,
      sortOrder: 0,
      createdAt: DateTime(2026, 1, 1),
    );
  }

  /// 指定状態でWorkoutListScreenをpumpする
  Future<void> pumpListScreen(
    WidgetTester tester, {
    required WorkoutListState state,
    List<Override> extraOverrides = const [],
  }) async {
    final router = GoRouter(
      initialLocation: '/list',
      routes: [
        GoRoute(path: '/list', builder: (_, _) => const WorkoutListScreen()),
        GoRoute(path: '/list/detail/:id', builder: (_, _) => const Scaffold()),
        GoRoute(
          path: '/list/detail/:id/edit',
          builder: (_, _) => const Scaffold(),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          workoutListProvider.overrideWith(
            () => _FakeWorkoutListNotifier(state),
          ),
          ...extraOverrides,
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump();
  }

  group('WorkoutListScreen', () {
    testWidgets('1. セッション一覧が表示される', (tester) async {
      final state = WorkoutListState(
        sessions: [
          makeSession(id: 1, date: DateTime(2026, 6, 1)),
          makeSession(id: 2, date: DateTime(2026, 6, 2)),
        ],
        sets: [
          makeSet(setId: 1, sessionId: 1, exerciseId: 10),
          makeSet(setId: 2, sessionId: 2, exerciseId: 10),
        ],
        exercises: [makeExercise(id: 10, name: 'ベンチプレス')],
      );

      await pumpListScreen(tester, state: state);

      expect(find.textContaining('2026/06/01'), findsOneWidget);
      expect(find.textContaining('2026/06/02'), findsOneWidget);
    });

    testWidgets('2. 0件時に空状態UIが表示される', (tester) async {
      await pumpListScreen(tester, state: const WorkoutListState());

      expect(find.text('記録がありません'), findsOneWidget);
    });

    testWidgets('3. セッションのサブタイトルに種目名が表示される', (tester) async {
      final state = WorkoutListState(
        sessions: [makeSession(id: 1, date: DateTime(2026, 6, 1))],
        sets: [makeSet(setId: 1, sessionId: 1, exerciseId: 10)],
        exercises: [makeExercise(id: 10, name: 'ベンチプレス')],
      );

      await pumpListScreen(tester, state: state);

      expect(find.textContaining('ベンチプレス'), findsOneWidget);
    });

    testWidgets('4. 月フィルター・種目フィルターのドロップダウンが表示される', (tester) async {
      final state = WorkoutListState(
        sessions: [makeSession(id: 1, date: DateTime(2026, 6, 1))],
        sets: [makeSet(setId: 1, sessionId: 1, exerciseId: 10)],
        exercises: [makeExercise(id: 10, name: 'ベンチプレス')],
      );

      await pumpListScreen(tester, state: state);

      expect(find.text('全期間'), findsOneWidget);
      expect(find.text('すべての種目'), findsOneWidget);
    });

    testWidgets('5. ローディング中はインジケーターが表示される', (tester) async {
      await pumpListScreen(
        tester,
        state: const WorkoutListState(isLoading: true),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('6. 月フィルターを開くと選択肢が表示される', (tester) async {
      final state = WorkoutListState(
        sessions: [makeSession(id: 1, date: DateTime(2026, 6, 1))],
        sets: [makeSet(setId: 1, sessionId: 1, exerciseId: 10)],
        exercises: [makeExercise(id: 10, name: 'ベンチプレス')],
      );

      await pumpListScreen(tester, state: state);

      // 月フィルターのドロップダウンをタップ
      await tester.tap(find.text('全期間'));
      await tester.pumpAndSettle();

      // 2026年06月の選択肢が表示される
      expect(find.text('2026年06月'), findsWidgets);
    });

    group('エクスポートボタン', () {
      Future<_FakeExportNotifier> pumpWithExport(
        WidgetTester tester,
        ExportResult result,
      ) async {
        final fake = _FakeExportNotifier(result);
        await pumpListScreen(
          tester,
          state: const WorkoutListState(),
          extraOverrides: [exportProvider.overrideWith(() => fake)],
        );
        return fake;
      }

      testWidgets('7. AppBarにエクスポートボタンが表示される', (tester) async {
        await pumpWithExport(tester, const ExportResult(ExportStatus.noData));

        expect(find.byTooltip('データをエクスポート'), findsOneWidget);
        expect(find.byIcon(Icons.file_download_outlined), findsOneWidget);
      });

      testWidgets('8. 保存できたらファイル名つきのメッセージが出る', (tester) async {
        final fake = await pumpWithExport(
          tester,
          const ExportResult(ExportStatus.saved, fileName: 'sample.json'),
        );

        await tester.tap(find.byTooltip('データをエクスポート'));
        await tester.pump();
        await tester.pump();

        expect(fake.calls, 1);
        expect(find.textContaining('ダウンロードフォルダに保存しました'), findsOneWidget);
        expect(find.textContaining('sample.json'), findsOneWidget);
      });

      testWidgets('9. データがないときはその旨のメッセージが出る', (tester) async {
        await pumpWithExport(tester, const ExportResult(ExportStatus.noData));

        await tester.tap(find.byTooltip('データをエクスポート'));
        await tester.pump();
        await tester.pump();

        expect(find.text('エクスポートするデータがありません'), findsOneWidget);
      });

      testWidgets('10. 失敗したときはエラーメッセージが出る', (tester) async {
        await pumpWithExport(tester, const ExportResult(ExportStatus.failed));

        await tester.tap(find.byTooltip('データをエクスポート'));
        await tester.pump();
        await tester.pump();

        expect(find.text('エクスポートに失敗しました'), findsOneWidget);
      });

      testWidgets('11. 実行中はボタンが無効になりインジケーターが出る', (tester) async {
        final completer = Completer<ExportResult>();
        final fake = _FakeExportNotifier.pending(completer);
        await pumpListScreen(
          tester,
          state: const WorkoutListState(),
          extraOverrides: [exportProvider.overrideWith(() => fake)],
        );

        await tester.tap(find.byTooltip('データをエクスポート'));
        await tester.pump();

        final button = tester.widget<IconButton>(find.byType(IconButton));
        expect(button.onPressed, isNull);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        completer.complete(const ExportResult(ExportStatus.noData));
        await tester.pump();
        await tester.pump();
      });
    });
  });
}

/// 指定の結果を返すExportNotifier（テスト用）。
///
/// [pending] で作ると、完了するまで state を loading にして待つ。
class _FakeExportNotifier extends ExportNotifier {
  _FakeExportNotifier(ExportResult result) : _result = result, _pending = null;

  _FakeExportNotifier.pending(Completer<ExportResult> completer)
    : _result = null,
      _pending = completer;

  final ExportResult? _result;
  final Completer<ExportResult>? _pending;
  int calls = 0;

  @override
  Future<ExportResult> exportAll() async {
    calls++;
    final pending = _pending;
    if (pending == null) return _result!;
    state = const AsyncLoading();
    final result = await pending.future;
    state = const AsyncData(null);
    return result;
  }
}

/// 指定状態を返すWorkoutListNotifier（テスト用）
class _FakeWorkoutListNotifier extends WorkoutListNotifier {
  _FakeWorkoutListNotifier(this._initialState);

  final WorkoutListState _initialState;

  @override
  WorkoutListState build() => _initialState;
}
