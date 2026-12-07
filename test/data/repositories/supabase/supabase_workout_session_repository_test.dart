import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:workout_tracker/data/repositories/interface/set_input.dart';
import 'package:workout_tracker/data/repositories/supabase/supabase_workout_session_repository.dart';

import '../../../helpers/fake_postgrest.dart';

Map<String, dynamic> sessionRow({
  int id = 1,
  String date = '2026-11-13T00:00:00+00:00',
  int focusLevel = 4,
  String? memo,
  String createdAt = '2026-11-13T06:00:00+00:00',
}) {
  return {
    'sessionId': id,
    'date': date,
    'focusLevel': focusLevel,
    'memo': memo,
    'createdAt': createdAt,
  };
}

const _sets = [
  SetInput(exerciseId: 1, setOrder: 0, weightKg: 60, reps: 10, rir: 2),
  SetInput(exerciseId: 2, setOrder: 1, weightKg: 62.5, reps: 8, rir: 1),
];

const _expectedSetsJson = [
  {'exerciseId': 1, 'setOrder': 0, 'weightKg': 60.0, 'reps': 10, 'rir': 2},
  {'exerciseId': 2, 'setOrder': 1, 'weightKg': 62.5, 'reps': 8, 'rir': 1},
];

void main() {
  late FakePostgrest server;
  late SupabaseWorkoutSessionRepository repo;

  void useServer(Responder responder) {
    server = FakePostgrest(responder);
    repo = SupabaseWorkoutSessionRepository(server.client);
  }

  tearDown(() async {
    await server.dispose();
  });

  group('読み取り（JSTへの変換）', () {
    test('findAll: 旧形式(UTC 0時)と新形式(JST 0時)の日付が、同じ暦日として読める', () async {
      useServer(
        (req) => rowsResponse(req, [
          sessionRow(id: 2, date: '2026-11-12T15:00:00+00:00', memo: 'メモ'),
          sessionRow(id: 1, date: '2026-11-13T00:00:00+00:00'),
        ]),
      );

      final sessions = await repo.findAll();

      expect(sessions.map((s) => s.date), [
        DateTime(2026, 11, 13),
        DateTime(2026, 11, 13),
      ]);
      expect(sessions.first.memo, 'メモ');
      expect(sessions.last.memo, isNull);
    });

    test('findAll: createdAtはJSTの時刻に変換される', () async {
      useServer((req) => rowsResponse(req, [sessionRow()]));

      final sessions = await repo.findAll();

      expect(sessions.single.createdAt, DateTime(2026, 11, 13, 15));
    });

    test('findAll: 日付の降順で問い合わせる', () async {
      useServer((req) => rowsResponse(req, []));

      await repo.findAll();

      expect(server.last.method, 'GET');
      expect(server.last.path, endsWith('/workout_sessions'));
      expect(server.last.query('order'), startsWith('date.desc'));
    });

    test('findById: 該当行を返し、IDで絞り込む', () async {
      useServer((req) => rowsResponse(req, [sessionRow(id: 7)]));

      final session = await repo.findById(7);

      expect(session?.sessionId, 7);
      expect(server.last.query('sessionId'), 'eq.7');
    });

    test('findById: 存在しないIDは null', () async {
      useServer((req) => rowsResponse(req, []));

      expect(await repo.findById(999), isNull);
    });
  });

  group('書き込み（JSTでの送信）', () {
    test('insert: dateはJSTの0時、createdAtはUTCで送り、採番IDを返す', () async {
      useServer(
        (req) => rowsResponse(req, [
          {'sessionId': 5},
        ]),
      );

      final id = await repo.insert(
        date: DateTime(2026, 11, 13),
        focusLevel: 4,
        memo: 'メモ',
      );

      expect(id, 5);
      expect(server.last.method, 'POST');
      expect(server.last.path, endsWith('/workout_sessions'));
      final body = server.last.json as Map<String, dynamic>;
      expect(body['date'], '2026-11-13T00:00:00+09:00');
      expect(body['focusLevel'], 4);
      expect(body['memo'], 'メモ');
      final createdAt = body['createdAt'] as String;
      expect(createdAt, endsWith('Z'));
      expect(DateTime.parse(createdAt).isUtc, isTrue);
      expect(body.containsKey('user_id'), isFalse);
    });

    test('insert: 時刻つきのDateTimeを渡しても、暦日の0時で送る', () async {
      useServer(
        (req) => rowsResponse(req, [
          {'sessionId': 1},
        ]),
      );

      await repo.insert(date: DateTime(2026, 11, 13, 18, 30), focusLevel: 3);

      final body = server.last.json as Map<String, dynamic>;
      expect(body['date'], '2026-11-13T00:00:00+09:00');
      expect(body['memo'], isNull);
    });

    test('update: IDで絞り込み、dateをJSTの0時で送る（createdAtは送らない）', () async {
      useServer((req) => noContent());

      await repo.update(
        sessionId: 7,
        date: DateTime(2026, 1, 5),
        focusLevel: 2,
        memo: null,
      );

      expect(server.last.method, 'PATCH');
      expect(server.last.query('sessionId'), 'eq.7');
      final body = server.last.json as Map<String, dynamic>;
      expect(body, {
        'date': '2026-01-05T00:00:00+09:00',
        'focusLevel': 2,
        'memo': null,
      });
    });

    test('delete: IDで絞り込んで削除する', () async {
      useServer((req) => noContent());

      await repo.delete(7);

      expect(server.last.method, 'DELETE');
      expect(server.last.path, endsWith('/workout_sessions'));
      expect(server.last.query('sessionId'), 'eq.7');
    });
  });

  group('RPC（セッションとセットを1トランザクションで保存）', () {
    test('createSessionWithSets: 引数を組み立てて呼び、採番IDを返す', () async {
      useServer((req) => jsonResponse(42));

      final id = await repo.createSessionWithSets(
        date: DateTime(2026, 11, 13),
        focusLevel: 4,
        memo: 'メモ',
        sets: _sets,
      );

      expect(id, 42);
      expect(server.last.method, 'POST');
      expect(server.last.path, endsWith('/rpc/create_session_with_sets'));
      expect(server.last.json, {
        'p_date': '2026-11-13T00:00:00+09:00',
        'p_focus_level': 4,
        'p_memo': 'メモ',
        'p_sets': _expectedSetsJson,
      });
    });

    test('createSessionWithSets: メモなしはnullで送る', () async {
      useServer((req) => jsonResponse(1));

      await repo.createSessionWithSets(
        date: DateTime(2026, 11, 13),
        focusLevel: 4,
        sets: _sets,
      );

      final body = server.last.json as Map<String, dynamic>;
      expect(body.containsKey('p_memo'), isTrue);
      expect(body['p_memo'], isNull);
    });

    test('updateSessionWithSets: セッションIDも渡して呼ぶ', () async {
      useServer((req) => noContent());

      await repo.updateSessionWithSets(
        sessionId: 7,
        date: DateTime(2026, 11, 13),
        focusLevel: 5,
        memo: null,
        sets: _sets,
      );

      expect(server.last.method, 'POST');
      expect(server.last.path, endsWith('/rpc/update_session_with_sets'));
      expect(server.last.json, {
        'p_session_id': 7,
        'p_date': '2026-11-13T00:00:00+09:00',
        'p_focus_level': 5,
        'p_memo': null,
        'p_sets': _expectedSetsJson,
      });
    });
  });

  group('エラー', () {
    test('サーバーのエラーは握りつぶさず例外として伝える（RPC）', () async {
      useServer((req) => errorResponse());

      await expectLater(
        repo.createSessionWithSets(
          date: DateTime(2026, 11, 13),
          focusLevel: 4,
          sets: _sets,
        ),
        throwsA(isA<PostgrestException>()),
      );
    });

    test('サーバーのエラーは握りつぶさず例外として伝える（取得）', () async {
      useServer((req) => errorResponse(status: 500, code: 'XX000'));

      await expectLater(repo.findAll(), throwsA(isA<PostgrestException>()));
    });

    test('日付の形式が不正なら FormatException', () async {
      useServer((req) => rowsResponse(req, [sessionRow(date: 'invalid')]));

      await expectLater(repo.findAll(), throwsFormatException);
    });
  });

  test('日本語のメモが文字化けせずに送られる', () async {
    useServer(
      (req) => rowsResponse(req, [
        {'sessionId': 1},
      ]),
    );

    await repo.insert(
      date: DateTime(2026, 11, 13),
      focusLevel: 4,
      memo: '肘を腰に差す',
    );

    expect(server.last.rawBody, contains('肘を腰に差す'));
  });
}
