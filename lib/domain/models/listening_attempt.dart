import 'package:freezed_annotation/freezed_annotation.dart';

import 'package:unebb/domain/models/listening_enums.dart';
import 'package:unebb/domain/models/listening_evaluation.dart';

part 'listening_attempt.freezed.dart';

/// One graded answer, as recorded by `record_listening_attempt`
/// (a `listening_attempts` row plus the new profile state).
@freezed
abstract class ListeningAttempt with _$ListeningAttempt {
  const factory ListeningAttempt({
    required String itemId,
    required String language,

    /// Empty when skipped ("I don't know").
    required String userAnswer,

    /// Null when skipped — there was no answer to judge.
    AnswerLanguage? answerLanguage,
    required bool skipped,

    /// Times the audio was played, the automatic first play included.
    required int plays,
    required bool slowUsed,
    required List<UnitResult> unitResults,
    required double score,
    double? transcriptionAccuracy,
    @Default([]) List<ListeningErrorType> errorTypes,
    @Default([]) List<MisheardPhrase> misheard,
    @Default('') String feedback,
    required double itemDifficulty,
    required double effectiveDifficulty,
    required double abilityBefore,
    required double abilityAfter,
    required int displayBand,
    required DateTime answeredAt,
  }) = _ListeningAttempt;
}
