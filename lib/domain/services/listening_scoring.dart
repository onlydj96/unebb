import 'dart:math' as math;

import 'package:unebb/core/constants/languages.dart';
import 'package:unebb/domain/models/listening_enums.dart';
import 'package:unebb/domain/models/listening_evaluation.dart';
import 'package:unebb/domain/models/listening_item.dart';

/// Pure domain service — turns the evaluator's per-unit verdicts into a
/// score. See docs/LISTENING.md ("Scoring").
///
/// score = Σ weight·value / Σ weight, with core units weighing 2 and detail
/// units 1, and full / partial / missed worth 1 / 0.5 / 0.
class ListeningScoring {
  const ListeningScoring();

  /// One result per unit of the item, in the item's order: a unit the
  /// evaluator left out counts as missed, unknown ids are dropped.
  List<UnitResult> align(List<ListeningUnit> units, List<UnitResult> results) {
    final byId = {for (final result in results) result.id: result};
    return [
      for (final unit in units)
        byId[unit.id] ?? UnitResult(id: unit.id, verdict: UnitVerdict.missed),
    ];
  }

  /// Every unit missed — the result of "I don't know".
  List<UnitResult> allMissed(List<ListeningUnit> units) => [
        for (final unit in units)
          UnitResult(id: unit.id, verdict: UnitVerdict.missed),
      ];

  /// The weighted share of the item's meaning that was caught (0–1).
  double score(List<ListeningUnit> units, List<UnitResult> results) {
    final verdicts = {for (final r in results) r.id: r.verdict};
    var total = 0.0;
    var earned = 0.0;
    for (final unit in units) {
      final weight = unit.importance.weight;
      total += weight;
      earned += weight * (verdicts[unit.id]?.value ?? 0.0);
    }
    return total == 0 ? 0.0 : earned / total;
  }

  /// How closely an answer written in the target language matches the
  /// spoken [reference]: 1 − word error rate (character error rate for
  /// Japanese and Chinese). Case, punctuation and Latin accents are ignored.
  /// Null when the reference has nothing to compare.
  ///
  /// Shown for information only: a correct paraphrase is a correct answer,
  /// so this never affects the score.
  double? transcriptionAccuracy({
    required String reference,
    required String answer,
    required String language,
  }) {
    final byCharacter = switch (SupportedLanguages.normalize(language)) {
      'Japanese' || 'Chinese' => true,
      _ => false,
    };
    final expected = _tokens(reference, byCharacter);
    if (expected.isEmpty) return null;
    final actual = _tokens(answer, byCharacter);
    final errors = _editDistance(expected, actual);
    return (1 - errors / expected.length).clamp(0.0, 1.0).toDouble();
  }

  static final _punctuation = RegExp(r'[\p{P}\p{S}]', unicode: true);
  static final _space = RegExp(r'\s+');

  static const _accents = {
    'á': 'a', 'à': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a', 'å': 'a', //
    'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', //
    'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i', //
    'ó': 'o', 'ò': 'o', 'ô': 'o', 'ö': 'o', 'õ': 'o', //
    'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u', //
    'ñ': 'n', 'ç': 'c', 'ß': 'ss',
  };

  List<String> _tokens(String text, bool byCharacter) {
    final folded = text
        .toLowerCase()
        .split('')
        .map((char) => _accents[char] ?? char)
        .join()
        .replaceAll(_punctuation, ' ');
    if (byCharacter) {
      return folded
          .replaceAll(_space, '')
          .runes
          .map(String.fromCharCode)
          .toList();
    }
    return folded.split(_space).where((t) => t.isNotEmpty).toList();
  }

  /// Levenshtein distance between two token lists.
  int _editDistance(List<String> a, List<String> b) {
    var previous = List<int>.generate(b.length + 1, (i) => i);
    for (var i = 1; i <= a.length; i++) {
      final current = List<int>.filled(b.length + 1, 0)..[0] = i;
      for (var j = 1; j <= b.length; j++) {
        final substitution = previous[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1);
        current[j] = math.min(
          substitution,
          math.min(previous[j] + 1, current[j - 1] + 1),
        );
      }
      previous = current;
    }
    return previous[b.length];
  }
}
