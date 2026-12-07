// 一時的な診断用（原因切り分け後に削除する）
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};

http.Response _respond(http.Request req) {
  if (req.url.path.contains('/rpc/')) {
    return http.Response.bytes(utf8.encode('42'), 200, headers: _json);
  }
  final accept = req.headers['accept'] ?? '';
  final body = accept.contains('vnd.pgrst.object+json')
      ? {'a': 1}
      : [
          {'a': 1},
        ];
  return http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    200,
    headers: _json,
  );
}

SupabaseClient _make() => SupabaseClient(
  'https://example.supabase.co',
  'test-anon-key',
  httpClient: MockClient((req) async => _respond(req)),
);

/// 例外の内容をGitHub Actionsの注釈（::error::）として出力する
Future<void> dbg(String label, Future<void> Function() body) async {
  try {
    await body();
  } catch (e, st) {
    var msg =
        '$label ${e.runtimeType}: $e | '
        '${st.toString().split("\n").take(8).join(" // ")}';
    msg = msg
        .replaceAll('%', '%25')
        .replaceAll('\r', '')
        .replaceAll('\n', ' // ');
    if (msg.length > 2400) msg = msg.substring(0, 2400);
    // ignore: avoid_print
    print('::error title=dbg::$msg');
    rethrow;
  }
}

void main() {
  test('G MockClient単体', () async {
    await dbg('G', () async {
      final c = MockClient((req) async => _respond(req));
      final r = await c.get(Uri.parse('https://example.supabase.co/rest/v1/t'));
      expect(r.statusCode, 200);
    });
  });
  test('A 生成のみ', () async {
    await dbg('A', () async {
      _make();
    });
  });
  test('C select', () async {
    await dbg('C', () async {
      final c = _make();
      final rows = await c.from('t').select();
      expect(rows, [
        {'a': 1},
      ]);
    });
  });
  test('E insert.select.single', () async {
    await dbg('E', () async {
      final c = _make();
      final row = await c.from('t').insert({'x': 1}).select('a').single();
      expect(row['a'], 1);
    });
  });
  test('F rpc', () async {
    await dbg('F', () async {
      final c = _make();
      final r = await c.rpc('f', params: {'p': 1});
      expect(r, 42);
    });
  });
}
