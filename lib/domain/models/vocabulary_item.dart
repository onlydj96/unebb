import 'package:freezed_annotation/freezed_annotation.dart';

part 'vocabulary_item.freezed.dart';
part 'vocabulary_item.g.dart';

@freezed
abstract class VocabularyItem with _$VocabularyItem {
  const factory VocabularyItem({
    required String id,
    required String userId,
    String? deckId,
    required String word,
    required String language,
    // AI-generated fields — null until generate-explanation runs
    String? pronunciation,
    String? definition,
    // True once the learner rewrote [definition] themselves: regenerating the
    // AI content keeps it instead of replacing it.
    @Default(false) bool definitionEdited,
    String? explanation,
    String? usage,
    List<String>? examples,
    List<String>? synonyms,
    List<String>? collocations,
    List<String>? commonMistakes,

    /// CEFR band of the word, 1–6 = A1–C2, assigned by the server
    /// (classify-word-levels); null until assigned, and again once the
    /// spelling or language changes. Listening only builds sentences around
    /// words at or below the learner's level (docs/LISTENING.md).
    int? cefrBand,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) = _VocabularyItem;

  factory VocabularyItem.fromJson(Map<String, dynamic> json) =>
      _$VocabularyItemFromJson(json);
}
