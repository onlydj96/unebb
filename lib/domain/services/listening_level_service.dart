import 'dart:math' as math;

import 'package:unebb/core/constants/languages.dart';
import 'package:unebb/domain/models/listening_enums.dart';
import 'package:unebb/domain/models/listening_spec.dart';

/// The outcome of grading one listening answer.
class AbilityUpdate {
  const AbilityUpdate({
    required this.before,
    required this.after,
    required this.expected,
    required this.effectiveDifficulty,
    required this.displayBandBefore,
    required this.displayBand,
  });

  final double before;
  final double after;

  /// The score the model expected (0–1) for this item and help used.
  final double expected;

  /// The item's difficulty after discounting replays and slow playback.
  final double effectiveDifficulty;
  final int displayBandBefore;
  final int displayBand;

  bool get leveledUp => displayBand > displayBandBefore;
  bool get leveledDown => displayBand < displayBandBefore;
}

/// Pure domain service — no Flutter, no Supabase imports.
///
/// Decides how hard the next listening item is and moves the learner's
/// ability after each answer. The LLM never takes part in these decisions.
/// See docs/LISTENING.md ("Level model").
///
/// Ability θ and difficulty d share one scale, 1.0 (A1) – 6.99 (C2). θ is
/// the difficulty the learner understands at about 75 %, so the next item is
/// generated at d = θ:
///
///   expected  E  = 1 / (1 + exp(−(1.7·(θ − d_eff) + ln 3)))
///   update    θ' = clamp(θ + K·(s − E))
///   K            = 0.15 + 0.35·exp(−n / 10), at least 0.30 after 30 idle days
///   d_eff        = d − min(0.45, 0.15·extraPlays) − (slow ? 0.30 : 0)
class ListeningLevelService {
  const ListeningLevelService();

  static const double minAbility = 1.0;
  static const double maxAbility = 6.99;

  /// Steepness of the expected-score curve per band.
  static const double slope = 1.7;

  /// The shown band changes only this far past a band boundary.
  static const double displayMargin = 0.15;

  static const double kFloor = 0.15;
  static const double kBoost = 0.35;
  static const double kDecayAnswers = 10;
  static const double kAfterBreak = 0.30;
  static const int breakDays = 30;

  static const double extraPlayDiscount = 0.15;
  static const double maxPlayDiscount = 0.45;
  static const double slowPlayDiscount = 0.30;

  /// How many recent answers are counted for weak spots.
  static const int weakSpotWindow = 30;

  /// Every [focusEvery]-th item practises a weak spot.
  static const int focusEvery = 3;

  /// Word-count range per band at the start of the band; lengths are
  /// interpolated towards the next band's range.
  static const Map<CefrBand, (int, int)> _bandWords = {
    CefrBand.a1: (4, 7),
    CefrBand.a2: (6, 10),
    CefrBand.b1: (9, 14),
    CefrBand.b2: (14, 20),
    CefrBand.c1: (18, 26),
    CefrBand.c2: (22, 30),
  };

  double clampAbility(double value) =>
      value.clamp(minAbility, maxAbility).toDouble();

  /// The band a point of the scale belongs to (3.42 → B1).
  CefrBand bandOf(double value) =>
      CefrBand.fromLevel(clampAbility(value).floor());

  /// Where a first-time learner starts: the middle of the chosen band.
  double initialAbility(CefrBand start) => start.level + 0.5;

  /// Difficulty of the next item: the learner's ability (≈ 75 % expected).
  double targetDifficulty(double ability) => clampAbility(ability);

  // ── Spec ────────────────────────────────────────────────────────────────

  /// Japanese and Chinese are written without spaces between words, so
  /// their length is counted in characters.
  LengthUnit lengthUnitFor(String language) =>
      _characterFactor(language) == null
          ? LengthUnit.words
          : LengthUnit.characters;

  double? _characterFactor(String language) =>
      switch (SupportedLanguages.normalize(language)) {
        'Japanese' => 2.0,
        'Chinese' => 1.5,
        _ => null,
      };

  /// Fast speech is measured at ~1.35× natural (Spanish ≈ 240 wpm), a jump
  /// kept for C2.
  ListeningPace paceFor(double difficulty) => switch (difficulty) {
        < 2.5 => ListeningPace.slow,
        < 3.5 => ListeningPace.moderate,
        < 6.0 => ListeningPace.natural,
        _ => ListeningPace.fast,
      };

  /// What an item of [difficulty] in [language] must look like.
  ListeningSpec specFor(double difficulty, String language) {
    final d = clampAbility(difficulty);
    final band = bandOf(d);
    final next =
        band == CefrBand.c2 ? band : CefrBand.fromLevel(band.level + 1);
    final fraction = d - band.level;
    final (minStart, maxStart) = _bandWords[band]!;
    final (minNext, maxNext) = _bandWords[next]!;
    final factor = _characterFactor(language) ?? 1.0;

    int length(int start, int end) =>
        ((start + (end - start) * fraction) * factor).round();

    final minLength = length(minStart, minNext);
    final maxLength = math.max(length(maxStart, maxNext), minLength + 1);
    return ListeningSpec(
      band: band,
      sentenceCount: d < 4.0 ? 1 : 2,
      lengthUnit: lengthUnitFor(language),
      minLength: minLength,
      maxLength: maxLength,
      pace: paceFor(d),
    );
  }

  // ── Help used ─────────────────────────────────────────────────────────────

  /// Plays (the automatic first play included) that do not make an item
  /// count as easier.
  int freePlays(CefrBand band) => switch (band) {
        CefrBand.a1 || CefrBand.a2 => 3,
        CefrBand.b1 || CefrBand.b2 => 2,
        CefrBand.c1 || CefrBand.c2 => 1,
      };

  /// [difficulty] minus the help the learner used: extra replays and slow
  /// playback make an item easier, so a good score earns less.
  double effectiveDifficulty({
    required double difficulty,
    required int plays,
    required bool slowUsed,
  }) {
    final extraPlays = math.max(0, plays - freePlays(bandOf(difficulty)));
    final discount = math.min(maxPlayDiscount, extraPlayDiscount * extraPlays) +
        (slowUsed ? slowPlayDiscount : 0.0);
    return math.max(minAbility, difficulty - discount);
  }

  // ── Ability update ────────────────────────────────────────────────────────

  /// The score expected from a learner of [ability] on an item of
  /// [difficulty]: 0.75 when they are equal.
  double expectedScore(double ability, double difficulty) =>
      1 / (1 + math.exp(-(slope * (ability - difficulty) + math.log(3))));

  /// Step size: large while the level is still being found, small once it
  /// is known, larger again after a long break.
  double kFactor({required int answers, Duration? sinceLastAnswer}) {
    final k = kFloor + kBoost * math.exp(-answers / kDecayAnswers);
    if (sinceLastAnswer != null && sinceLastAnswer.inDays >= breakDays) {
      return math.max(k, kAfterBreak);
    }
    return k;
  }

  /// The band to show for [ability] when [current] is shown now.
  int nextDisplayBand(int current, double ability) {
    final up = bandOf(ability - displayMargin).level;
    final down = bandOf(ability + displayMargin).level;
    if (up > current) return up;
    if (down < current) return down;
    return current;
  }

  /// Grades one answer: [score] 0–1 on an item of [difficulty].
  AbilityUpdate update({
    required double ability,
    required int displayBand,
    required int answers,
    required DateTime? lastAnswerAt,
    required DateTime now,
    required double difficulty,
    required int plays,
    required bool slowUsed,
    required double score,
  }) {
    final before = clampAbility(ability);
    final effective = effectiveDifficulty(
      difficulty: difficulty,
      plays: plays,
      slowUsed: slowUsed,
    );
    final expected = expectedScore(before, effective);
    final k = kFactor(
      answers: answers,
      sinceLastAnswer:
          lastAnswerAt == null ? null : now.difference(lastAnswerAt),
    );
    final after = clampAbility(before + k * (score.clamp(0.0, 1.0) - expected));
    return AbilityUpdate(
      before: before,
      after: after,
      expected: expected,
      effectiveDifficulty: effective,
      displayBandBefore: displayBand,
      displayBand: nextDisplayBand(displayBand, after),
    );
  }

  // ── Weak spots ────────────────────────────────────────────────────────────

  /// The two most frequent focusable error types (seen at least twice) in
  /// the error types of the learner's recent answers.
  List<ListeningErrorType> weakSpots(List<ListeningErrorType> recentErrors) {
    final counts = <ListeningErrorType, int>{};
    for (final type in recentErrors) {
      if (type.isFocusable) counts[type] = (counts[type] ?? 0) + 1;
    }
    final frequent = counts.entries.where((e) => e.value >= 2).toList()
      ..sort((a, b) {
        final byCount = b.value.compareTo(a.value);
        return byCount != 0 ? byCount : a.key.index.compareTo(b.key.index);
      });
    return [for (final entry in frequent.take(2)) entry.key];
  }

  /// The weak spot the item with sequence number [sequence] (answers in the
  /// language before it) should practise, or null for a regular item.
  ListeningErrorType? focusFor(
    int sequence,
    List<ListeningErrorType> weakSpots,
  ) {
    if (weakSpots.isEmpty || sequence % focusEvery != focusEvery - 1) {
      return null;
    }
    return weakSpots[(sequence ~/ focusEvery) % weakSpots.length];
  }
}
