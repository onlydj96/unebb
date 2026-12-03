import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:unebb/core/exceptions/app_exceptions.dart';
import 'package:unebb/domain/models/listening_enums.dart';
import 'package:unebb/domain/models/listening_evaluation.dart';
import 'package:unebb/domain/models/listening_item.dart';
import 'package:unebb/domain/models/listening_spec.dart';

/// Calls the listening Edge Functions (docs/LISTENING.md, "API contract").
class ListeningAiService {
  const ListeningAiService(this._client);

  final SupabaseClient _client;

  static const _generateFunction = 'generate-listening-item';
  static const _evaluateFunction = 'evaluate-listening';

  // Generation is an LLM call plus speech synthesis (~10 s). The server's
  // worst case (slow first reply, one retry, speech, upload) is just under a
  // minute, so the app waits a little longer than that.
  static const _generateTimeout = Duration(seconds: 75);
  static const _evaluateTimeout = Duration(seconds: 30);

  /// Generates an item. With [vocabularyId] (v2) the sentence is built
  /// around that deck word; when the generator could not use it, this
  /// throws [ListeningWordNotUsedException] (HTTP 422).
  Future<ListeningItem> generateItem({
    required String language,
    required String nativeLanguage,
    required String topic,
    required double difficulty,
    required ListeningSpec spec,
    ListeningErrorType? focus,
    String? vocabularyId,
  }) async {
    final Map<String, dynamic> data;
    try {
      data = await _invoke(
        _generateFunction,
        {
          'language': language,
          'native_language': nativeLanguage,
          'topic': topic,
          'difficulty': difficulty,
          'spec': spec.toJson(),
          if (focus != null) 'focus': focus.wire,
          if (vocabularyId != null) 'vocabulary_id': vocabularyId,
        },
        _generateTimeout,
      );
    } on FunctionException catch (e) {
      if (e.status == 422) throw const ListeningWordNotUsedException();
      rethrow;
    }
    return ListeningItem.fromJson(data);
  }

  Future<ListeningEvaluation> evaluate({
    required String itemId,
    required String userAnswer,
  }) async {
    final data = await _invoke(
      _evaluateFunction,
      {'item_id': itemId, 'user_answer': userAnswer},
      _evaluateTimeout,
    );
    return ListeningEvaluation.fromJson(data);
  }

  Future<Map<String, dynamic>> _invoke(
    String function,
    Map<String, dynamic> body,
    Duration timeout,
  ) async {
    final response =
        await _client.functions.invoke(function, body: body).timeout(
              timeout,
              onTimeout: () => throw TimeoutException(
                '$function timed out after ${timeout.inSeconds}s',
                timeout,
              ),
            );
    if (response.status != 200) {
      throw Exception('$function failed (${response.status}): '
          '${response.data}');
    }
    return Map<String, dynamic>.from(response.data as Map);
  }
}
