import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:workout_tracker/data/repositories/supabase/supabase_data_import_repository.dart';

import '../../../helpers/fake_postgrest.dart';

const _payload = <String, dynamic>{
  'version': 1,
  'exportedAt': '2026-11-13T15:30:45+09:00',
  'exercises': [
    {
      'exerciseId': 1,
      'name': 'ベンチプレス',
      'sortOrder': 0,
      'createdAt': '2026-01-01T09:00:00+09:00',
    },
  ],
  'sessions': [],
  'sets': [],
};

void main() {
  late FakePostgrest server;
  late SupabaseDataImportRepository repo;

  void useServer(Responder responder) {
    server = FakePostgrest(responder);
    repo = SupabaseDataImportRepository(server.client);
  }

  tearDown(() async {
    await server.dispose();
  });

  test('replaceAll: import_all_data を呼び、payloadをそのまま p_data で渡す', () async {
    useServer(
      (req) => jsonResponse({'exercises': 1, 'sessions': 0, 'sets': 0}),
    );

    await repo.replaceAll(_payload);

    expect(server.requests, hasLength(1));
    expect(server.last.method, 'POST');
    expect(server.last.path, endsWith('/rpc/import_all_data'));
    expect(server.last.json, {'p_data': _payload});
  });

  test('replaceAll: 返ってきた件数を ImportCounts にして返す', () async {
    useServer(
      (req) => jsonResponse({'exercises': 2, 'sessions': 30, 'sets': 400}),
    );

    final counts = await repo.replaceAll(_payload);

    expect(counts.exercises, 2);
    expect(counts.sessions, 30);
    expect(counts.sets, 400);
  });

  test('replaceAll: サーバーのエラーは握りつぶさず例外として伝える', () async {
    useServer((req) => errorResponse());

    await expectLater(
      repo.replaceAll(_payload),
      throwsA(isA<PostgrestException>()),
    );
  });

  test('replaceAll: 形式エラー（22023）も例外として伝える', () async {
    useServer(
      (req) => errorResponse(
        status: 400,
        code: '22023',
        message: 'unsupported export format (version must be 1)',
      ),
    );

    await expectLater(
      repo.replaceAll(_payload),
      throwsA(isA<PostgrestException>().having((e) => e.code, 'code', '22023')),
    );
  });
}
