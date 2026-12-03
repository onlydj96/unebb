import 'package:unebb/core/l10n/l10n.dart';
import 'package:unebb/core/theme/app_tone.dart';
import 'package:unebb/domain/models/listening_enums.dart';

/// A preset topic: [prompt] is what the generator receives (English), the
/// label is shown in the learner's language.
class ListeningTopic {
  const ListeningTopic(this.prompt, this._label);

  final String prompt;
  final String Function(AppLocalizations l10n) _label;

  String label(AppLocalizations l10n) => _label(l10n);
}

/// The "Auto" topic: the sentence's subject follows the learner's deck word
/// (the word always wins over the topic, docs/LISTENING.md).
const String kListeningAutoTopic =
    "whatever everyday subject suits the learner's word";

/// Auto first: it is the default.
final listeningTopics = <ListeningTopic>[
  ListeningTopic(kListeningAutoTopic, (l) => l.topicAuto),
  ListeningTopic('daily life', (l) => l.topicDailyLife),
  ListeningTopic('travel', (l) => l.topicTravel),
  ListeningTopic('food and restaurants', (l) => l.topicFood),
  ListeningTopic('work and school', (l) => l.topicWork),
  ListeningTopic('shopping', (l) => l.topicShopping),
  ListeningTopic('health', (l) => l.topicHealth),
  ListeningTopic('hobbies and free time', (l) => l.topicHobbies),
  ListeningTopic('news and current events', (l) => l.topicNews),
];

/// How [prompt] (a session's topic) is shown: a preset's label, or the
/// learner's own words.
String topicLabel(AppLocalizations l10n, String prompt) {
  for (final topic in listeningTopics) {
    if (topic.prompt == prompt) return topic.label(l10n);
  }
  return prompt;
}

/// Longest custom topic sent to the generator.
const int kListeningTopicMaxLength = 60;

/// Session lengths offered on the listening tab.
const List<int> kListeningSessionLengths = [5, 10];

extension ListeningLabels on AppLocalizations {
  String cefrName(CefrBand band) => switch (band) {
        CefrBand.a1 => cefrA1,
        CefrBand.a2 => cefrA2,
        CefrBand.b1 => cefrB1,
        CefrBand.b2 => cefrB2,
        CefrBand.c1 => cefrC1,
        CefrBand.c2 => cefrC2,
      };

  String errorTypeLabel(ListeningErrorType type) => switch (type) {
        ListeningErrorType.negation => listeningErrorNegation,
        ListeningErrorType.tense => listeningErrorTense,
        ListeningErrorType.number => listeningErrorNumber,
        ListeningErrorType.properNoun => listeningErrorProperNoun,
        ListeningErrorType.functionWord => listeningErrorFunctionWord,
        ListeningErrorType.connectedSpeech => listeningErrorConnectedSpeech,
        ListeningErrorType.unknownWord => listeningErrorUnknownWord,
        ListeningErrorType.similarSound => listeningErrorSimilarSound,
        ListeningErrorType.subjectObject => listeningErrorSubjectObject,
        ListeningErrorType.missedClause => listeningErrorMissedClause,
        ListeningErrorType.intent => listeningErrorIntent,
      };

  String verdictLabel(UnitVerdict verdict) => switch (verdict) {
        UnitVerdict.full => listeningCaught,
        UnitVerdict.partial => listeningPartly,
        UnitVerdict.missed => listeningMissed,
      };

  String scoreVerdict(double score) => switch (score) {
        >= 0.8 => listeningVerdictHigh,
        >= 0.5 => listeningVerdictMid,
        _ => listeningVerdictLow,
      };
}

/// Tone of a listening score: mint when caught, ochre when partly, crimson
/// when mostly missed.
AppTone listeningScoreTone(double score) => switch (score) {
      >= 0.8 => AppTone.success,
      >= 0.5 => AppTone.warning,
      _ => AppTone.error,
    };

AppTone verdictTone(UnitVerdict verdict) => switch (verdict) {
      UnitVerdict.full => AppTone.success,
      UnitVerdict.partial => AppTone.warning,
      UnitVerdict.missed => AppTone.error,
    };
