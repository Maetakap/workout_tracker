import 'dart:convert';
import 'dart:typed_data';

import 'package:file_saver/file_saver.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// ファイルを端末に書き出すサービス（テストでフェイクに差し替えるための抽象）。
abstract interface class FileExportService {
  /// [content] をJSONファイル（`<name>.json`）として、ダウンロードフォルダに保存する。
  ///
  /// 保存できない場合は例外を投げる。
  Future<void> saveJson({required String name, required String content});
}

/// `file_saver` を使った実装。
///
/// Android 10以上は権限不要でDownloadフォルダに保存される（MediaStore経由）。
/// Android 9以下は実行時の保存権限が必要なため未対応。
class FileSaverExportService implements FileExportService {
  const FileSaverExportService();

  @override
  Future<void> saveJson({required String name, required String content}) async {
    await FileSaver.instance.saveToDownloads(
      name: name,
      bytes: Uint8List.fromList(utf8.encode(content)),
      fileExtension: 'json',
      mimeType: MimeType.custom,
      customMimeType: 'application/json',
    );
  }
}

final fileExportServiceProvider = Provider<FileExportService>(
  (ref) => const FileSaverExportService(),
);
