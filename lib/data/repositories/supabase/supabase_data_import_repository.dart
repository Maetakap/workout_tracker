import 'package:supabase_flutter/supabase_flutter.dart';

import '../interface/data_import_repository.dart';

/// Supabase の RPC（`import_all_data`・supabase/sql/import_all_data.sql）で全置換する。
class SupabaseDataImportRepository implements DataImportRepository {
  SupabaseDataImportRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<ImportCounts> replaceAll(Map<String, dynamic> payload) async {
    final result = await _client.rpc(
      'import_all_data',
      params: {'p_data': payload},
    );
    final counts = result as Map<String, dynamic>;
    return ImportCounts(
      exercises: counts['exercises'] as int,
      sessions: counts['sessions'] as int,
      sets: counts['sets'] as int,
    );
  }
}
