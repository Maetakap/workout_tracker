import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/features/workout_list/list_period.dart';

void main() {
  group('periodRange', () {
    test('指定がなければ、今月を含む直近3ヶ月', () {
      final range = periodRange(today: DateTime(2026, 12, 28));

      expect(range.from, DateTime(2026, 10, 1));
      expect(range.to, isNull);
    });

    test('年をまたぐ直近3ヶ月', () {
      final range = periodRange(today: DateTime(2027, 1, 5));

      expect(range.from, DateTime(2026, 11, 1));
    });

    test('月を指定すると、その月の1日から翌月の1日まで', () {
      final range = periodRange(today: DateTime(2026, 12, 28), month: 202606);

      expect(range.from, DateTime(2026, 6, 1));
      expect(range.to, DateTime(2026, 7, 1));
    });

    test('12月の指定は、翌年の1月1日まで', () {
      final range = periodRange(today: DateTime(2026, 12, 28), month: 202612);

      expect(range.to, DateTime(2027, 1, 1));
    });

    test('全期間は制限なし（月の指定より優先）', () {
      final range = periodRange(
        today: DateTime(2026, 12, 28),
        month: 202606,
        showAll: true,
      );

      expect(range.from, isNull);
      expect(range.to, isNull);
    });
  });
}
