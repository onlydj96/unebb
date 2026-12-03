import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Calls the `classify-word-levels` Edge Function, the only judge of word
/// levels: assigns a CEFR band to words that have none (docs/LISTENING.md,
/// "Word level").
class WordLevelService {
  const WordLevelService(this._client);

  final SupabaseClient _client;

  static const _function = 'classify-word-levels';
  static const _timeout = Duration(seconds: 45);

  /// Words per call: what the function lets the model see at once (a longer
  /// list tends to be graded on a curve). The function takes up to 50.
  static const int maxWords = 20;

  /// Assigns levels to [vocabularyIds] (at most [maxWords]) and returns the
  /// ones written, by vocabulary id (1–6 = A1–C2).
  Future<Map<String, int>> classify(List<String> vocabularyIds) async {
    final response = await _client.functions.invoke(
      _function,
      body: {'vocabulary_ids': vocabularyIds},
    ).timeout(
      _timeout,
      onTimeout: () => throw TimeoutException(
        '$_function timed out after ${_timeout.inSeconds}s',
        _timeout,
      ),
    );
    if (response.status != 200) {
      throw Exception('$_function failed (${response.status}): '
          '${response.data}');
    }
    final data = response.data;
    final entries = data is Map ? data['levels'] : null;
    return {
      if (entries is List)
        for (final entry in entries)
          if (entry is Map &&
              entry['vocabulary_id'] is String &&
              entry['cefr_band'] is int &&
              (entry['cefr_band'] as int) >= 1 &&
              (entry['cefr_band'] as int) <= 6)
            entry['vocabulary_id'] as String: entry['cefr_band'] as int,
    };
  }
}
