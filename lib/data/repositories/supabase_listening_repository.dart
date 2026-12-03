import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:unebb/domain/models/listening_attempt.dart';
import 'package:unebb/domain/models/listening_enums.dart';
import 'package:unebb/domain/models/listening_profile.dart';
import 'package:unebb/domain/repositories/listening_repository.dart';

/// Reads listening levels and history through RLS; writes go through the
/// `record_listening_attempt` function (attempt row + profile in one
/// transaction). Items are written by the `generate-listening-item` Edge
/// Function.
class SupabaseListeningRepository implements ListeningRepository {
  const SupabaseListeningRepository(this._client);

  final SupabaseClient _client;

  String get _userId {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('User must be authenticated to access listening data');
    }
    return user.id;
  }

  @override
  Future<ListeningProfile?> getProfile(String language) async {
    final row = await _client
        .from('listening_profiles')
        .select('language, ability, display_band, attempt_count, '
            'last_attempt_at')
        .eq('user_id', _userId)
        .eq('language', language)
        .maybeSingle();
    return row == null ? null : ListeningProfile.fromJson(row);
  }

  @override
  Future<List<ListeningErrorType>> recentErrorTypes(
    String language, {
    int limit = 30,
  }) async {
    final rows = await _client
        .from('listening_attempts')
        .select('error_types')
        .eq('user_id', _userId)
        .eq('language', language)
        .order('answered_at', ascending: false)
        .limit(limit);
    return [
      for (final row in rows)
        ...ListeningErrorType.listFromJson(row['error_types']),
    ];
  }

  @override
  Future<String?> lastLanguage() async {
    final row = await _client
        .from('listening_profiles')
        .select('language')
        .eq('user_id', _userId)
        .order('last_attempt_at', ascending: false, nullsFirst: false)
        .limit(1)
        .maybeSingle();
    return row?['language'] as String?;
  }

  @override
  Future<List<String>> recentWordIds(String language, {int limit = 10}) async {
    final rows = await _client
        .from('listening_items')
        .select('vocabulary_id')
        .eq('user_id', _userId)
        .eq('language', language)
        .order('created_at', ascending: false)
        .limit(limit);
    return [
      for (final row in rows)
        if (row['vocabulary_id'] case final String id) id,
    ];
  }

  @override
  Future<void> recordAttempt(ListeningAttempt attempt) async {
    await _client.rpc('record_listening_attempt', params: {
      'p_item_id': attempt.itemId,
      'p_language': attempt.language,
      'p_user_answer': attempt.userAnswer,
      'p_answer_language': attempt.answerLanguage?.name,
      'p_skipped': attempt.skipped,
      'p_plays': attempt.plays,
      'p_slow_used': attempt.slowUsed,
      'p_unit_results': [
        for (final result in attempt.unitResults)
          {
            'id': result.id,
            'verdict': result.verdict.name,
            'note': result.note,
          },
      ],
      'p_score': attempt.score,
      'p_transcription_accuracy': attempt.transcriptionAccuracy,
      'p_error_types': ListeningErrorType.listToJson(attempt.errorTypes),
      'p_misheard': [
        for (final phrase in attempt.misheard)
          {'expected': phrase.expected, 'heard': phrase.heard},
      ],
      'p_feedback': attempt.feedback,
      'p_item_difficulty': attempt.itemDifficulty,
      'p_effective_difficulty': attempt.effectiveDifficulty,
      'p_ability_before': attempt.abilityBefore,
      'p_ability_after': attempt.abilityAfter,
      'p_display_band': attempt.displayBand,
      'p_answered_at': attempt.answeredAt.toUtc().toIso8601String(),
    });
  }

  /// Same lifetime as the URLs `generate-listening-item` returns.
  static const _audioUrlTtl = Duration(hours: 6);

  @override
  Future<String> signAudioUrl(String audioPath) => _client.storage
      .from('listening-audio')
      .createSignedUrl(audioPath, _audioUrlTtl.inSeconds);
}
