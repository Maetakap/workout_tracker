import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 選択されたファイル
class PickedFile {
  const PickedFile({required this.name, required this.content});

  final String name;

  /// ファイルの中身（UTF-8のテキスト）
  final String content;
}

/// JSONファイルを選んで読み込むサービス（テストでフェイクに差し替えるための抽象）。
abstract interface class FilePickerService {
  /// ファイルを選ばせて読み込む。キャンセルされたら null。
  /// 開けない・読めない場合は例外を投げる。
  Future<PickedFile?> pickJsonFile();
}

/// `file_selector` を使った実装（Web対応）。
class FileSelectorPickerService implements FilePickerService {
  const FileSelectorPickerService();

  @override
  Future<PickedFile?> pickJsonFile() async {
    const group = XTypeGroup(
      label: 'JSON',
      extensions: ['json'],
      mimeTypes: ['application/json'],
    );
    final file = await openFile(acceptedTypeGroups: [group]);
    if (file == null) return null;
    return PickedFile(name: file.name, content: await file.readAsString());
  }
}

final filePickerServiceProvider = Provider<FilePickerService>(
  (ref) => const FileSelectorPickerService(),
);
