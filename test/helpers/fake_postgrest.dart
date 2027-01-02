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
    final response = _responder(recorded);
    // MockClient は、ハンドラーが返した Response の request をそのまま引き継ぐ。
    // postgrest は response.request! を参照するため、ここで必ず付ける。
    return http.Response.bytes(
      response.bodyBytes,
      response.statusCode,
      request: request,
      headers: response.headers,
      reasonPhrase: response.reasonPhrase,
    );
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
///
/// 一覧のリクエストは、実物と同じく `offset` / `limit` で切り出す。
/// [maxRows] を指定すると、サーバー側の返却件数の上限を再現する。
http.Response rowsResponse(
  RecordedRequest request,
  List<Map<String, dynamic>> rows, {
  int? maxRows,
}) {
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
  final offset = int.parse(request.query('offset') ?? '0');
  var limit = int.parse(request.query('limit') ?? '${rows.length}');
  if (maxRows != null && maxRows < limit) limit = maxRows;
  return jsonResponse(rows.skip(offset).take(limit).toList());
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
