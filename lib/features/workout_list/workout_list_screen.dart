import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/providers.dart';
import '../export/export_data.dart';
import '../export/export_notifier.dart';
import '../import/file_picker_service.dart';
import '../import/import_notifier.dart';
import '../import/import_parser.dart';
import '../import/import_summary.dart';
import '../shared/confirm_dialog.dart';
import '../shared/one_rm_provider.dart';
import '../shared/platform_provider.dart';
import '../shared/swipeable_list_item.dart';
import '../shared/workout_math.dart';
import 'list_period.dart';
import 'workout_list_notifier.dart';

class WorkoutListScreen extends ConsumerWidget {
  const WorkoutListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(workoutListProvider);
    final notifier = ref.read(workoutListProvider.notifier);
    final sessions = state.filteredSessions;
    final isWeb = ref.watch(isWebPlatformProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('記録一覧'),
        // Web はインポート、それ以外はエクスポート
        actions: [if (isWeb) const _ImportButton() else const _ExportButton()],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                // 月フィルター
                Expanded(
                  child: _MonthFilterDropdown(
                    availableMonths: state.availableMonths,
                    selectedMonth: state.selectedMonth,
                    showAll: state.showAll,
                    onChanged: notifier.setMonthFilter,
                    onShowAll: notifier.setShowAll,
                  ),
                ),
                const SizedBox(width: 8),
                // 種目フィルター
                Expanded(
                  child: _ExerciseFilterDropdown(
                    exercises: state.exercises,
                    selectedExerciseId: state.selectedExerciseId,
                    onChanged: notifier.setExerciseFilter,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: state.isLoading
                ? const Center(child: CircularProgressIndicator())
                : state.hasError
                ? _LoadError(onRetry: notifier.reload)
                : sessions.isEmpty
                ? Center(
                    child: Text(
                      state.availableMonths.isEmpty
                          ? '記録がありません'
                          : 'この期間の記録はありません',
                    ),
                  )
                : ListView.separated(
                    itemCount: sessions.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final session = sessions[index];
                      final exerciseSummaries = state
                          .exerciseSummariesForSession(session.sessionId);
                      return SwipeableListItem(
                        key: ValueKey(session.sessionId),
                        onDeleteConfirm: () => showConfirmDialog(
                          context,
                          title: 'セッションを削除',
                          content: 'このセッションを削除しますか？',
                        ),
                        onEdit: () => context.push(
                          '/list/detail/${session.sessionId}/edit',
                        ),
                        onDeleted: () async {
                          await ref
                              .read(workoutSessionRepositoryProvider)
                              .delete(session.sessionId);
                          await ref
                              .read(workoutSetRepositoryProvider)
                              .deleteBySessionId(session.sessionId);
                          ref.invalidate(workoutListProvider);
                          ref.invalidate(exerciseOneRmProvider);
                        },
                        child: ListTile(
                          title: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(_formatDate(session.date)),
                              _StarDisplay(focusLevel: session.focusLevel),
                            ],
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: exerciseSummaries.map((entry) {
                                final (name, volume) = entry;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          name,
                                          textAlign: TextAlign.right,
                                          overflow: TextOverflow.ellipsis,
                                          maxLines: 1,
                                        ),
                                      ),
                                      const Text('：'), // コロンは省略せず固定表示
                                      const SizedBox(width: 8),
                                      SizedBox(
                                        width: 100,
                                        child: Text(
                                          formatVolume(volume),
                                          textAlign: TextAlign.right,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                          softWrap: true,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                          onTap: () =>
                              context.push('/list/detail/${session.sessionId}'),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
    return '${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}';
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('読み込みに失敗しました'),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: onRetry, child: const Text('再読み込み')),
        ],
      ),
    );
  }
}

class _MonthFilterDropdown extends StatelessWidget {
  /// 「全期間」を表す選択肢の値（yyyyMM と重ならない値）
  static const _allPeriods = 0;

  final List<int> availableMonths;
  final int? selectedMonth;
  final bool showAll;
  final ValueChanged<int?> onChanged;
  final VoidCallback onShowAll;

  const _MonthFilterDropdown({
    required this.availableMonths,
    required this.selectedMonth,
    required this.showAll,
    required this.onChanged,
    required this.onShowAll,
  });

  @override
  Widget build(BuildContext context) {
    final value = showAll ? _allPeriods : selectedMonth;
    return DropdownButtonFormField<int?>(
      // 一覧が作り直されたときに、表示も追従させる
      key: ValueKey(value),
      initialValue: value,
      isExpanded: true,
      isDense: true,
      decoration: const InputDecoration(
        border: OutlineInputBorder(),
        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
      items: [
        const DropdownMenuItem(value: null, child: Text('直近$recentMonthsヶ月')),
        const DropdownMenuItem(value: _allPeriods, child: Text('全期間')),
        ...availableMonths.map(
          (m) => DropdownMenuItem(
            value: m,
            child: Text('${m ~/ 100}年${(m % 100).toString().padLeft(2, '0')}月'),
          ),
        ),
      ],
      onChanged: (v) => v == _allPeriods ? onShowAll() : onChanged(v),
    );
  }
}

class _ExerciseFilterDropdown extends StatelessWidget {
  final List exercises;
  final int? selectedExerciseId;
  final ValueChanged<int?> onChanged;

  const _ExerciseFilterDropdown({
    required this.exercises,
    required this.selectedExerciseId,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    // 読み込み中などで一覧に無い種目は未選択で表示する（無い値を渡すとエラーになる）
    final value = exercises.any((e) => e.exerciseId == selectedExerciseId)
        ? selectedExerciseId
        : null;
    return DropdownButtonFormField<int?>(
      initialValue: value,
      isExpanded: true,
      isDense: true,
      decoration: const InputDecoration(
        border: OutlineInputBorder(),
        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
      items: [
        const DropdownMenuItem(value: null, child: Text('すべての種目')),
        ...exercises.map(
          (e) => DropdownMenuItem(
            value: e.exerciseId,
            child: Text(e.name, overflow: TextOverflow.ellipsis),
          ),
        ),
      ],
      onChanged: onChanged,
    );
  }
}

class _StarDisplay extends StatelessWidget {
  final int focusLevel;

  const _StarDisplay({required this.focusLevel});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (i) {
        return Icon(
          i < focusLevel ? Icons.star : Icons.star_border,
          size: 14,
          color: Colors.amber,
        );
      }),
    );
  }
}

class _ExportButton extends ConsumerWidget {
  const _ExportButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isExporting = ref.watch(exportProvider).isLoading;
    return IconButton(
      tooltip: 'データをエクスポート',
      onPressed: isExporting ? null : () => _export(context, ref),
      icon: isExporting
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.file_download_outlined),
    );
  }

  Future<void> _export(BuildContext context, WidgetRef ref) async {
    final result = await ref.read(exportProvider.notifier).exportAll();
    if (!context.mounted) return;
    final message = switch (result.status) {
      ExportStatus.saved => 'ダウンロードフォルダに保存しました\n${result.fileName}',
      ExportStatus.noData => 'エクスポートするデータがありません',
      ExportStatus.failed => 'エクスポートに失敗しました',
      ExportStatus.inProgress => null,
    };
    if (message == null) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _ImportButton extends ConsumerWidget {
  const _ImportButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isImporting = ref.watch(importProvider).isLoading;
    return IconButton(
      tooltip: 'データをインポート',
      onPressed: isImporting ? null : () => _import(context, ref),
      icon: isImporting
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.upload_file_outlined),
    );
  }

  /// ファイル選択 → 読み込みと検証 → 確認ダイアログ → 取り込み
  Future<void> _import(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    void show(String message) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }

    final PickedFile? picked;
    try {
      picked = await ref.read(filePickerServiceProvider).pickJsonFile();
    } catch (e, st) {
      debugPrint('File pick failed: $e\n$st');
      show('ファイルを開けませんでした');
      return;
    }
    if (picked == null) return;

    final ExportData data;
    try {
      data = parseExportJson(picked.content);
    } on ExportFormatException catch (e) {
      show('読み込めないファイルです: ${e.message}');
      return;
    }

    if (!context.mounted) return;
    final confirmed = await showConfirmDialog(
      context,
      title: 'データを置き換えますか？',
      content: buildImportConfirmMessage(data, fileName: picked.name),
      confirmLabel: '置き換える',
    );
    if (!confirmed || !context.mounted) return;

    final result = await ref.read(importProvider.notifier).importData(data);
    final message = switch (result.status) {
      ImportStatus.imported =>
        'インポートしました\n'
            '種目 ${result.counts?.exercises}件 / 記録 ${result.counts?.sessions}件 / '
            'セット ${result.counts?.sets}件',
      ImportStatus.failed => 'インポートに失敗しました。通信状況を確認して、もう一度お試しください',
      ImportStatus.inProgress => null,
    };
    if (message != null) show(message);
  }
}
