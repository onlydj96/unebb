import 'package:freezed_annotation/freezed_annotation.dart';

/// CEFR band of a listening item or of the learner's level.
///
/// The ability scale of `ListeningLevelService` runs 1.0–6.99; a band covers
/// one unit of it (B1 = 3.0–3.99). See docs/LISTENING.md.
@JsonEnum(fieldRename: FieldRename.screamingSnake)
enum CefrBand {
  a1,
  a2,
  b1,
  b2,
  c1,
  c2;

  /// 1 (A1) … 6 (C2): the integer part of the ability scale.
  int get level => index + 1;

  /// "A1" … "C2".
  String get label => name.toUpperCase();

  static CefrBand fromLevel(int level) => values[level.clamp(1, 6) - 1];

  /// The band whose label is [label] ("b1", "B1"), or null.
  static CefrBand? tryParse(String? label) {
    final key = label?.trim().toLowerCase();
    for (final band in values) {
      if (band.name == key) return band;
    }
    return null;
  }
}

/// Speaking rate requested from the TTS (the server maps it to a style).
enum ListeningPace { slow, moderate, natural, fast }

/// How sentence length is measured: words for spaced languages, characters
/// for Japanese and Chinese.
enum LengthUnit { words, characters }

/// The language the learner answered in, as judged by the evaluator.
enum AnswerLanguage { native, target, mixed, other }

/// How much a meaning unit counts towards the score.
enum UnitImportance {
  core,
  detail;

  double get weight => switch (this) {
        UnitImportance.core => 2.0,
        UnitImportance.detail => 1.0,
      };
}

/// The evaluator's verdict on one meaning unit.
enum UnitVerdict {
  full,
  partial,
  missed;

  double get value => switch (this) {
        UnitVerdict.full => 1.0,
        UnitVerdict.partial => 0.5,
        UnitVerdict.missed => 0.0,
      };
}

/// Why a learner missed something. A fixed list (never free text) so that
/// answers can be counted and the weakest types practised on purpose.
@JsonEnum(fieldRename: FieldRename.snake)
enum ListeningErrorType {
  negation,
  tense,
  number,
  properNoun,
  functionWord,
  connectedSpeech,
  unknownWord,
  similarSound,
  subjectObject,
  missedClause,
  intent;

  /// The name used by the Edge Functions and the database ("proper_noun").
  String get wire => switch (this) {
        ListeningErrorType.properNoun => 'proper_noun',
        ListeningErrorType.functionWord => 'function_word',
        ListeningErrorType.connectedSpeech => 'connected_speech',
        ListeningErrorType.unknownWord => 'unknown_word',
        ListeningErrorType.similarSound => 'similar_sound',
        ListeningErrorType.subjectObject => 'subject_object',
        ListeningErrorType.missedClause => 'missed_clause',
        _ => name,
      };

  /// Whether a sentence can be written to practise this type on purpose
  /// (an unknown word or a similar sound cannot be planned).
  bool get isFocusable => switch (this) {
        ListeningErrorType.negation ||
        ListeningErrorType.tense ||
        ListeningErrorType.number ||
        ListeningErrorType.properNoun ||
        ListeningErrorType.subjectObject ||
        ListeningErrorType.missedClause ||
        ListeningErrorType.intent ||
        ListeningErrorType.connectedSpeech =>
          true,
        _ => false,
      };

  static ListeningErrorType? fromWire(Object? value) {
    for (final type in values) {
      if (type.wire == value) return type;
    }
    return null;
  }

  /// Known types in [json], in order and without duplicates; unknown values
  /// are dropped rather than failing the whole answer.
  static List<ListeningErrorType> listFromJson(Object? json) {
    if (json is! List) return const [];
    final types = <ListeningErrorType>[];
    for (final value in json) {
      final type = fromWire(value);
      if (type != null && !types.contains(type)) types.add(type);
    }
    return types;
  }

  static List<String> listToJson(List<ListeningErrorType> types) =>
      [for (final type in types) type.wire];
}
