import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Web版かどうか（画面の出し分け用。テストで差し替えられるようにProviderにしている）
final isWebPlatformProvider = Provider<bool>((ref) => kIsWeb);
