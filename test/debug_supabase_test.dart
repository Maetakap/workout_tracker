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

void repeat(String name, int times, Future<void> Function() body) {
  for (var i = 0; i < times; i++) {
    test('$name #$i', body);
  }
}

void main() {
  // 失敗件数 = 失敗した段階の重みの合計（A=1, B=2, C=4, D=8, E=16, F=32）
  repeat('A 生成のみ', 1, () async {
    _make();
  });
  repeat('B 生成+dispose', 2, () async {
    final c = _make();
    await c.dispose();
  });
  repeat('C select', 4, () async {
    final c = _make();
    final rows = await c.from('t').select();
    expect(rows, [
      {'a': 1},
    ]);
  });
  repeat('D select+dispose', 8, () async {
    final c = _make();
    final rows = await c.from('t').select();
    expect(rows, [
      {'a': 1},
    ]);
    await c.dispose();
  });
  repeat('E insert.select.single', 16, () async {
    final c = _make();
    final row = await c.from('t').insert({'x': 1}).select('a').single();
    expect(row['a'], 1);
  });
  repeat('F rpc', 32, () async {
    final c = _make();
    final r = await c.rpc('f', params: {'p': 1});
    expect(r, 42);
  });
}
