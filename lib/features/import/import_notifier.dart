import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../data/repositories/interface/data_import_repository.dart';
import '../exercise_master/exercise_master_notifier.dart';
import '../export/export_data.dart';
import '../shared/one_rm_provider.dart';
import '../workout_detail/workout_detail_provider.dart';
import '../workout_list/workout_list_notifier.dart';

enum ImportStatus {
  /// 取り込めた
  imported,

  /// 失敗した
  failed,

  /// すでに取り込み中のため何もしなかった
  inProgress,
}

class ImportResult {
  const ImportResult(this.status, {this.counts});

  final ImportStatus status;

  /// 取り込んだ件数。[ImportStatus.imported] のときだけ入る。
  final ImportCounts? counts;
}

/// 読み込んだデータで、現在のデータを全置換する。
///
/// state は実行中だけ loading になる（ボタンの二重押し防止に使う）。
class ImportNotifier extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  Future<ImportResult> importData(ExportData data) async {
    if (state.isLoading) return const ImportResult(ImportStatus.inProgress);
    state = const AsyncLoading();
    try {
      final counts = await ref
          .read(dataImportRepositoryProvider)
          .replaceAll(data.toMap());
      state = const AsyncData(null);
      return ImportResult(ImportStatus.imported, counts: counts);
    } catch (e, st) {
      debugPrint('Import failed: $e\n$st');
      state = AsyncError(e, st);
      return const ImportResult(ImportStatus.failed);
    } finally {
      // 成功・失敗のどちらでも、画面の表示を実際のデータに合わせて読み直す
      // （通信エラーのときは、サーバー側で取り込み済みかどうか分からないため）
      _refreshCaches();
    }
  }

  void _refreshCaches() {
    ref.invalidate(workoutListProvider);
    ref.invalidate(exerciseOneRmProvider);
    ref.invalidate(exerciseMasterProvider);
    ref.invalidate(workoutDetailProvider);
  }
}

final importProvider = AsyncNotifierProvider<ImportNotifier, void>(
  ImportNotifier.new,
);
