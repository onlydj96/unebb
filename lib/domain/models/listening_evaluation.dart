import 'package:freezed_annotation/freezed_annotation.dart';

import 'package:unebb/domain/models/listening_enums.dart';

part 'listening_evaluation.freezed.dart';
part 'listening_evaluation.g.dart';

/// The verdict on one meaning unit of an item.
@freezed
abstract class UnitResult with _$UnitResult {
  const factory UnitResult({
    required String id,
    @JsonKey(unknownEnumValue: UnitVerdict.missed)
    @Default(UnitVerdict.missed)
    UnitVerdict verdict,

    /// Short explanation in the learner's native language (may be empty).
    @Default('') String note,
  }) = _UnitResult;

  factory UnitResult.fromJson(Map<String, dynamic> json) =>
      _$UnitResultFromJson(json);
}

/// A word or phrase the learner heard as something else.
@freezed
abstract class MisheardPhrase with _$MisheardPhrase {
  const factory MisheardPhrase({
    @Default('') String expected,
    @Default('') String heard,
  }) = _MisheardPhrase;

  factory MisheardPhrase.fromJson(Map<String, dynamic> json) =>
      _$MisheardPhraseFromJson(json);
}

/// The structured output of `evaluate-listening`.
///
/// It only classifies the answer; the score and the level change are
/// computed by the app (`ListeningScoring`, `ListeningLevelService`).
@freezed
abstract class ListeningEvaluation with _$ListeningEvaluation {
  const factory ListeningEvaluation({
    @JsonKey(unknownEnumValue: AnswerLanguage.other)
    @Default(AnswerLanguage.native)
    AnswerLanguage answerLanguage,
    @Default([]) List<UnitResult> units,
    @JsonKey(
      fromJson: ListeningErrorType.listFromJson,
      toJson: ListeningErrorType.listToJson,
    )
    @Default([])
    List<ListeningErrorType> errorTypes,
    @Default([]) List<MisheardPhrase> misheard,
    @Default('') String feedback,
  }) = _ListeningEvaluation;

  factory ListeningEvaluation.fromJson(Map<String, dynamic> json) =>
      _$ListeningEvaluationFromJson(json);
}
