import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/data/repositories/supabase/supabase_workout_session_repository.dart';
import 'package:workout_tracker/data/repositories/supabase/supabase_workout_set_repository.dart';

import '../../../helpers/fake_postgrest.dart';

void main() {
  late FakePostgrest server;

  void serve(List<Map<String, dynamic>> rows) {
    server = FakePostgrest((req) => rowsResponse(req, rows));
  }

  tearDown(() async {
    await server.dispose();
  });

  group('セッションの期間指定', () {
    test('期間をJSTの0時で絞り込み、新しい順に問い合わせる', () async {
      serve([]);

      await SupabaseWorkoutSessionRepository(
        server.client,
      ).findByDateRange(from: DateTime(2026, 10, 1), to: DateTime(2026, 11, 1));

      expect(server.last.url.queryParametersAll['date'], [
        'gte.2026-10-01T00:00:00+09:00',
        'lt.2026-11-01T00:00:00+09:00',
      ]);
      expect(server.last.query('order'), startsWith('date.desc'));
    });

    test('開始だけの指定', () async {
      serve([]);

      await SupabaseWorkoutSessionRepository(server.client)
          .findByDateRange(from: DateTime(2026, 10, 1));

      expect(server.last.url.queryParametersAll['date'], [
        'gte.2026-10-01T00:00:00+09:00',
      ]);
    });

    test('指定がなければ日付で絞り込まない', () async {
      serve([]);

      await SupabaseWorkoutSessionRepository(server.client).findByDateRange();

      expect(server.last.query('date'), isNull);
    });

    test('findAllDates は日付の列だけを取得し、JSTの暦日にする', () async {
      serve([
        {'date': '2026-11-12T15:00:00+00:00'},
        {'date': '2026-10-01T00:00:00+00:00'},
      ]);

      final dates = await SupabaseWorkoutSessionRepository(server.client)
          .findAllDates();

      expect(dates, [DateTime(2026, 11, 13), DateTime(2026, 10, 1)]);
      expect(server.requests.first.query('select'), 'date');
    });
  });

  group('セッションIDを指定したセットの取得', () {
    test('IDで絞り込み、setId順に問い合わせる', () async {
      serve([]);

      await SupabaseWorkoutSetRepository(server.client)
          .findBySessionIds([1, 2, 3]);

      expect(server.last.query('sessionId'), 'in.(1,2,3)');
      expect(server.last.query('order'), startsWith('setId.asc'));
    });

    test('IDがなければ問い合わせない', () async {
      serve([]);

      final sets = await SupabaseWorkoutSetRepository(server.client)
          .findBySessionIds([]);

      expect(sets, isEmpty);
      expect(server.requests, isEmpty);
    });

    test('IDが多いときは200件ずつに分ける', () async {
      serve([]);

      await SupabaseWorkoutSetRepository(server.client)
          .findBySessionIds(List.generate(450, (i) => i + 1));

      expect(server.requests, hasLength(3));
      expect(server.requests.first.query('sessionId'), startsWith('in.(1,2,'));
      expect(server.requests.last.query('sessionId'), startsWith('in.(401,'));
    });
  });
}
