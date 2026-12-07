import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:workout_tracker/data/database/app_database.dart';
import 'package:workout_tracker/data/repositories/supabase/supabase_exercise_master_repository.dart';

import '../../../helpers/fake_postgrest.dart';

Map<String, dynamic> exerciseRow({
  int id = 1,
  String name = 'ベンチプレス',
  int sortOrder = 0,
  String createdAt = '2026-01-01T00:00:00+00:00',
}) {
  return {
    'exerciseId': id,
    'name': name,
    'sortOrder': sortOrder,
    'createdAt': createdAt,
  };
}

ExerciseMaster exercise(int id) => ExerciseMaster(
  exerciseId: id,
  name: '種目$id',
  sortOrder: 99,
  createdAt: DateTime(2026, 1, 1),
);

void main() {
  late FakePostgrest server;
  late SupabaseExerciseMasterRepository repo;

  void useServer(Responder responder) {
    server = FakePostgrest(responder);
    repo = SupabaseExerciseMasterRepository(server.client);
  }

  tearDown(() async {
    await server.dispose();
  });

  test('findAll: sortOrder昇順で問い合わせ、createdAtをJSTに変換して返す', () async {
    useServer(
      (req) => rowsResponse(req, [
        exerciseRow(id: 1, name: 'ベンチプレス', sortOrder: 0),
        exerciseRow(id: 2, name: 'スクワット', sortOrder: 1),
      ]),
    );

    final list = await repo.findAll();

    expect(server.last.method, 'GET');
    expect(server.last.path, endsWith('/exercise_masters'));
    expect(server.last.query('order'), startsWith('sortOrder.asc'));
    expect(list.map((e) => e.name), ['ベンチプレス', 'スクワット']);
    expect(list.first.createdAt, DateTime(2026, 1, 1, 9));
  });

  test('insert: user_idは送らず、createdAtはUTCで送り、採番IDを返す', () async {
    useServer(
      (req) => rowsResponse(req, [
        {'exerciseId': 8},
      ]),
    );

    final id = await repo.insert('デッドリフト', 3);

    expect(id, 8);
    expect(server.last.method, 'POST');
    final body = server.last.json as Map<String, dynamic>;
    expect(body['name'], 'デッドリフト');
    expect(body['sortOrder'], 3);
    expect(body.containsKey('user_id'), isFalse);
    final createdAt = body['createdAt'] as String;
    expect(createdAt, endsWith('Z'));
    expect(DateTime.parse(createdAt).isUtc, isTrue);
  });

  test('updateName: IDで絞り込み、名前だけを送る', () async {
    useServer((req) => noContent());

    await repo.updateName(4, '新しい名前');

    expect(server.last.method, 'PATCH');
    expect(server.last.query('exerciseId'), 'eq.4');
    expect(server.last.json, {'name': '新しい名前'});
  });

  test('delete: IDで絞り込んで削除する', () async {
    useServer((req) => noContent());

    await repo.delete(4);

    expect(server.last.method, 'DELETE');
    expect(server.last.query('exerciseId'), 'eq.4');
  });

  test('updateSortOrders: 1件ずつ、並び順の添字をsortOrderとして更新する', () async {
    useServer((req) => noContent());

    await repo.updateSortOrders([exercise(10), exercise(20), exercise(30)]);

    expect(server.requests, hasLength(3));
    expect(server.requests.map((r) => r.method), everyElement('PATCH'));
    expect(server.requests.map((r) => r.query('exerciseId')), [
      'eq.10',
      'eq.20',
      'eq.30',
    ]);
    expect(server.requests.map((r) => (r.json as Map)['sortOrder']), [0, 1, 2]);
  });

  test('サーバーのエラーは例外として伝える', () async {
    useServer((req) => errorResponse());

    await expectLater(repo.findAll(), throwsA(isA<PostgrestException>()));
  });
}
