import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/jst.dart';
import '../../data/providers.dart';
import 'export_data.dart';
import 'file_export_service.dart';

enum ExportStatus {
  /// 保存できた
  saved,

  /// エクスポートするデータがない
  noData,

  /// 読み込みまたは保存に失敗した
  failed,

  /// すでにエクスポート中のため何もしなかった
  inProgress,
}

class ExportResult {
  const ExportResult(this.status, {this.fileName});

  final ExportStatus status;

  /// 保存したファイル名（拡張子付き）。[ExportStatus.saved] のときだけ入る。
  final String? fileName;
}

/// 全データをJSONにして、ダウンロードフォルダへ保存する。
///
/// state は実行中だけ loading になる（ボタンの二重押し防止に使う）。
class ExportNotifier extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  Future<ExportResult> exportAll() async {
    if (state.isLoading) return const ExportResult(ExportStatus.inProgress);
    state = const AsyncLoading();
    try {
      final exercises = await ref
          .read(exerciseMasterRepositoryProvider)
          .findAll();
      final sessions = await ref
          .read(workoutSessionRepositoryProvider)
          .findAll();
      final sets = await ref.read(workoutSetRepositoryProvider).findAll();

      if (exercises.isEmpty && sessions.isEmpty && sets.isEmpty) {
        state = const AsyncData(null);
        return const ExportResult(ExportStatus.noData);
      }

      final now = nowJst();
      final name = buildExportFileName(now);
      final json = buildExportJson(
        exercises: exercises,
        sessions: sessions,
        sets: sets,
        exportedAt: now,
      );
      await ref
          .read(fileExportServiceProvider)
          .saveJson(name: name, content: json);

      state = const AsyncData(null);
      return ExportResult(ExportStatus.saved, fileName: '$name.json');
    } catch (e, st) {
      debugPrint('Export failed: $e\n$st');
      state = AsyncError(e, st);
      return const ExportResult(ExportStatus.failed);
    }
  }
}

final exportProvider = AsyncNotifierProvider<ExportNotifier, void>(
  ExportNotifier.new,
);
