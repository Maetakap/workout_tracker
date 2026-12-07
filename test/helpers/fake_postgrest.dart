import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// フェイクサーバーが受け取ったリクエストの記録
class RecordedRequest {
  RecordedRequest(this.method, this.url, this.headers, this.rawBody);

  final String method;
  final Uri url;
  final Map<String, String> headers;
  final String rawBody;

  String get path => url.path;

  /// クエリパラメータ（例: `sessionId` → `eq.7`）
  String? query(String name) => url.queryParameters[name];

  /// リクエスト本文をJSONとして読む
  dynamic get json => jsonDecode(rawBody);
}

typedef Responder = http.Response Function(RecordedRequest request);

/// PostgREST（Supabase）の代わりに応答するフェイク。
///
/// 実物の [SupabaseClient] に差し替え用のHTTPクライアントを渡すため、
/// リポジトリが組み立てるリクエスト（パス・クエリ・本文）を、そのまま検証できる。
class FakePostgrest {
  FakePostgrest(this._responder) {
    client = SupabaseClient(
      'https://example.supabase.co',
      'test-anon-key',
      httpClient: MockClient(_handle),
      // 保存先（asyncStorage）を渡さずにセッション保存を有効にすると、
      // SupabaseClient の生成時に例外になる（アプリでは Supabase.initialize が渡す）
      authOptions: const AuthClientOptions(
        persistSession: false,
        autoRefreshToken: false,
      ),
    );
  }

  final Responder _responder;
  final List<RecordedRequest> requests = [];
  late final SupabaseClient client;

  RecordedRequest get last => requests.last;

  Future<http.Response> _handle(http.Request request) async {
    final recorded = RecordedRequest(
      request.method,
      request.url,
      request.headers,
      request.body,
    );
    requests.add(recorded);
    return _responder(recorded);
  }

  Future<void> dispose() => client.dispose();
}

const _jsonHeaders = {'content-type': 'application/json; charset=utf-8'};

http.Response jsonResponse(Object? body, [int status = 200]) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    status,
    headers: _jsonHeaders,
  );
}

http.Response noContent() => http.Response('', 204);

/// 行のリストを返す。`single()` / `maybeSingle()` のリクエスト
/// （Accept: application/vnd.pgrst.object+json）には、実物と同じく
/// 1行ならオブジェクト、0行・複数行なら 406 (PGRST116) で応答する。
http.Response rowsResponse(
  RecordedRequest request,
  List<Map<String, dynamic>> rows,
) {
  final accept = request.headers['accept'] ?? '';
  if (accept.contains('vnd.pgrst.object+json')) {
    if (rows.length == 1) return jsonResponse(rows.single);
    return jsonResponse({
      'code': 'PGRST116',
      'details': 'The result contains ${rows.length} rows',
      'hint': null,
      'message': 'JSON object requested, multiple (or no) rows returned',
    }, 406);
  }
  return jsonResponse(rows);
}

http.Response errorResponse({
  int status = 403,
  String code = '42501',
  String message = 'permission denied',
}) {
  return jsonResponse({
    'code': code,
    'message': message,
    'details': null,
    'hint': null,
  }, status);
}
