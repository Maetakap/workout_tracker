import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:workout_tracker/data/database/app_database.dart';
import 'package:workout_tracker/data/providers.dart';
import 'package:workout_tracker/data/repositories/interface/data_import_repository.dart';
import 'package:workout_tracker/features/export/export_data.dart';
import 'package:workout_tracker/features/export/export_notifier.dart';
import 'package:workout_tracker/features/import/file_picker_service.dart';
import 'package:workout_tracker/features/shared/platform_provider.dart';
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

      expect(find.text('直近3ヶ月'), findsOneWidget);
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
      await tester.tap(find.text('直近3ヶ月'));
      await tester.pumpAndSettle();

      // 全期間と2026年06月の選択肢が表示される
      expect(find.text('全期間'), findsWidgets);
      expect(find.text('2026年06月'), findsWidgets);
    });

    testWidgets('22. 取得に失敗したら、エラーと再読み込みが出る', (tester) async {
      await pumpListScreen(
        tester,
        state: const WorkoutListState(hasError: true),
      );

      expect(find.text('読み込みに失敗しました'), findsOneWidget);
      expect(find.text('再読み込み'), findsOneWidget);
    });

    testWidgets('23. 期間内に記録がないときは、その旨を表示する', (tester) async {
      await pumpListScreen(
        tester,
        state: WorkoutListState(sessionDates: [DateTime(2026, 1, 1)]),
      );

      expect(find.text('この期間の記録はありません'), findsOneWidget);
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

    group('インポートボタン（Web）', () {
      String validFile() => buildExportJson(
        exercises: [makeExercise(id: 1, name: 'ベンチプレス')],
        sessions: [
          makeSession(id: 1, date: DateTime(2026, 11, 12)),
          makeSession(id: 2, date: DateTime(2026, 11, 13)),
        ],
        sets: [
          makeSet(setId: 1, sessionId: 1, exerciseId: 1),
          makeSet(setId: 2, sessionId: 2, exerciseId: 1),
          makeSet(setId: 3, sessionId: 2, exerciseId: 1),
        ],
        exportedAt: DateTime(2026, 11, 13, 15, 30),
      );

      Future<void> pumpImport(
        WidgetTester tester, {
        required _FakeFilePicker picker,
        required _FakeImportRepository repo,
        bool isWeb = true,
      }) {
        return pumpListScreen(
          tester,
          state: const WorkoutListState(),
          extraOverrides: [
            isWebPlatformProvider.overrideWithValue(isWeb),
            filePickerServiceProvider.overrideWithValue(picker),
            dataImportRepositoryProvider.overrideWithValue(repo),
          ],
        );
      }

      Future<void> tapImport(WidgetTester tester) async {
        await tester.tap(find.byTooltip('データをインポート'));
        await tester.pumpAndSettle();
      }

      testWidgets('12. Webではインポートボタンだけが出る', (tester) async {
        await pumpImport(
          tester,
          picker: _FakeFilePicker(null),
          repo: _FakeImportRepository(),
        );

        expect(find.byTooltip('データをインポート'), findsOneWidget);
        expect(find.byTooltip('データをエクスポート'), findsNothing);
      });

      testWidgets('13. Web以外ではインポートボタンは出ない', (tester) async {
        await pumpImport(
          tester,
          picker: _FakeFilePicker(null),
          repo: _FakeImportRepository(),
          isWeb: false,
        );

        expect(find.byTooltip('データをインポート'), findsNothing);
        expect(find.byTooltip('データをエクスポート'), findsOneWidget);
      });

      testWidgets('14. 選んだファイルの要約を確認し、置き換えると取り込まれる', (tester) async {
        final repo = _FakeImportRepository();
        await pumpImport(
          tester,
          picker: _FakeFilePicker(
            PickedFile(name: 'backup.json', content: validFile()),
          ),
          repo: repo,
        );

        await tapImport(tester);

        expect(find.text('データを置き換えますか？'), findsOneWidget);
        expect(find.textContaining('backup.json'), findsOneWidget);
        expect(find.textContaining('記録 2件 / セット 3件'), findsOneWidget);
        expect(find.textContaining('元に戻せません'), findsOneWidget);
        expect(repo.calls, 0, reason: '確認前は取り込まない');

        await tester.tap(find.text('置き換える'));
        await tester.pumpAndSettle();

        expect(repo.calls, 1);
        expect((repo.lastPayload!['sessions'] as List), hasLength(2));
        expect(find.textContaining('インポートしました'), findsOneWidget);
        expect(find.textContaining('記録 7件'), findsOneWidget);
      });

      testWidgets('15. 確認でキャンセルすると、取り込まれない', (tester) async {
        final repo = _FakeImportRepository();
        await pumpImport(
          tester,
          picker: _FakeFilePicker(
            PickedFile(name: 'backup.json', content: validFile()),
          ),
          repo: repo,
        );

        await tapImport(tester);
        await tester.tap(find.text('キャンセル'));
        await tester.pumpAndSettle();

        expect(repo.calls, 0);
        expect(find.textContaining('インポートしました'), findsNothing);
      });

      testWidgets('16. ファイル選択をキャンセルしたら、何も起きない', (tester) async {
        final repo = _FakeImportRepository();
        await pumpImport(tester, picker: _FakeFilePicker(null), repo: repo);

        await tapImport(tester);

        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(SnackBar), findsNothing);
        expect(repo.calls, 0);
      });

      testWidgets('17. JSONでないファイルは、確認に進まずエラーを表示する', (tester) async {
        final repo = _FakeImportRepository();
        await pumpImport(
          tester,
          picker: _FakeFilePicker(
            const PickedFile(name: 'a.json', content: '壊れている'),
          ),
          repo: repo,
        );

        await tapImport(tester);

        expect(find.byType(AlertDialog), findsNothing);
        expect(find.textContaining('読み込めないファイルです'), findsOneWidget);
        expect(find.textContaining('JSONとして読み込めません'), findsOneWidget);
        expect(repo.calls, 0);
      });

      testWidgets('18. 未対応のバージョンのファイルは、取り込まれない', (tester) async {
        final repo = _FakeImportRepository();
        await pumpImport(
          tester,
          picker: _FakeFilePicker(
            const PickedFile(
              name: 'v2.json',
              content:
                  '{"version": 2, "exercises": [], "sessions": [], "sets": []}',
            ),
          ),
          repo: repo,
        );

        await tapImport(tester);

        expect(find.textContaining('version: 2'), findsOneWidget);
        expect(repo.calls, 0);
      });

      testWidgets('19. ファイルを開けない場合は、その旨を表示する', (tester) async {
        final repo = _FakeImportRepository();
        await pumpImport(tester, picker: _FakeFilePicker.failing(), repo: repo);

        await tapImport(tester);

        expect(find.text('ファイルを開けませんでした'), findsOneWidget);
        expect(repo.calls, 0);
      });

      testWidgets('20. 取り込みに失敗したら、失敗メッセージを表示する', (tester) async {
        final repo = _FakeImportRepository(error: Exception('network'));
        await pumpImport(
          tester,
          picker: _FakeFilePicker(
            PickedFile(name: 'backup.json', content: validFile()),
          ),
          repo: repo,
        );

        await tapImport(tester);
        await tester.tap(find.text('置き換える'));
        await tester.pumpAndSettle();

        expect(repo.calls, 1);
        expect(find.textContaining('インポートに失敗しました'), findsOneWidget);
        expect(find.textContaining('インポートしました'), findsNothing);
      });

      testWidgets('21. 取り込み中はボタンが無効になり、インジケーターが出る', (tester) async {
        final gate = Completer<void>();
        final repo = _FakeImportRepository(gate: gate);
        await pumpImport(
          tester,
          picker: _FakeFilePicker(
            PickedFile(name: 'backup.json', content: validFile()),
          ),
          repo: repo,
        );

        await tapImport(tester);
        await tester.tap(find.text('置き換える'));
        await tester.pump();
        await tester.pump();

        final button = tester.widget<IconButton>(find.byType(IconButton));
        expect(button.onPressed, isNull);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        gate.complete();
        await tester.pumpAndSettle();

        expect(find.textContaining('インポートしました'), findsOneWidget);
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

/// 選ばれたファイルを返すフェイク（null ならキャンセル）
class _FakeFilePicker implements FilePickerService {
  _FakeFilePicker(this._file) : _fails = false;

  _FakeFilePicker.failing() : _file = null, _fails = true;

  final PickedFile? _file;
  final bool _fails;

  @override
  Future<PickedFile?> pickJsonFile() async {
    if (_fails) throw Exception('cannot open');
    return _file;
  }
}

class _FakeImportRepository implements DataImportRepository {
  _FakeImportRepository({this.error, this.gate});

  final Object? error;
  final Completer<void>? gate;
  int calls = 0;
  Map<String, dynamic>? lastPayload;

  @override
  Future<ImportCounts> replaceAll(Map<String, dynamic> payload) async {
    calls++;
    lastPayload = payload;
    if (gate != null) await gate!.future;
    if (error != null) throw error!;
    return const ImportCounts(exercises: 3, sessions: 7, sets: 20);
  }
}
