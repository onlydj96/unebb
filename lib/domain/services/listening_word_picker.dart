import 'dart:math' as math;

import 'package:unebb/core/constants/languages.dart';
import 'package:unebb/domain/models/deck.dart';
import 'package:unebb/domain/models/listening_enums.dart';
import 'package:unebb/domain/models/memory_state.dart';
import 'package:unebb/domain/models/vocabulary_item.dart';

/// A deck word a listening sentence can be built around.
class ListeningWord {
  const ListeningWord({
    required this.vocabularyId,
    required this.word,
    this.deckId,
    this.band,
    this.lastReviewedAt,
  });

  final String vocabularyId;
  final String word;

  /// The deck the word is in.
  final String? deckId;

  /// The word's level; null until it has been tagged.
  final CefrBand? band;

  /// When the word was last reviewed; null = never.
  final DateTime? lastReviewedAt;

  @override
  String toString() => 'ListeningWord($word)';
}

/// Pure domain service — no Flutter, no Supabase imports.
///
/// Decides which languages listening offers, which deck words may come up and
/// which one the next sentence contains (docs/LISTENING.md, "Deck words
/// (v2)"). The LLM only writes the sentence around the word.
///
/// Only words at or below the learner's level may come up ([eligible]): the
/// level of a word is its AI-assigned CEFR band, and a word without one is
/// not used until it has been tagged. Among them the word is drawn by a
/// weighted lottery:
///
///   tickets(w) = study(w) × heard(w)
///   study  reviewed within 7 days ×2 · earlier ×1 · never ×½
///   heard  used by one of the 10 items before this session ×½
///
/// Recently studied words come up soon, and harder words join as the
/// listening level rises. The constants are starting values, to be tuned with
/// real sessions.
class ListeningWordPicker {
  ListeningWordPicker({math.Random? random})
      : _random = random ?? math.Random();

  final math.Random _random;

  static const Duration recentStudy = Duration(days: 7);
  static const double studiedRecently = 2;
  static const double studiedEarlier = 1;
  static const double neverStudied = 0.5;

  static const double heardRecently = 0.5;

  /// How many of the learner's latest items count as "recently heard"
  /// (about the previous session).
  static const int heardWindow = 10;

  // ── Languages and words ────────────────────────────────────────────────

  /// The languages listening offers: those of [decks] that hold at least one
  /// usable word, in the order of [decks] (the deck list: most recently
  /// reviewed first).
  List<String> offeredLanguages(
    List<Deck> decks,
    List<VocabularyItem> words,
  ) {
    final deckLanguage = {
      for (final deck in decks)
        deck.id: SupportedLanguages.normalize(deck.language),
    };
    final usableDecks = <String>{
      for (final word in words)
        if (_isUsable(word, deckLanguage)) word.deckId!,
    };
    final languages = <String>[];
    for (final deck in decks) {
      final language = deckLanguage[deck.id]!;
      if (usableDecks.contains(deck.id) && !languages.contains(language)) {
        languages.add(language);
      }
    }
    return languages;
  }

  /// The learner's words listening can use in [language]: words in the
  /// learner's decks of that language that are saved in it too. Words
  /// without a deck are not used.
  List<VocabularyItem> usableWords({
    required String language,
    required List<Deck> decks,
    required List<VocabularyItem> words,
  }) {
    final target = SupportedLanguages.normalize(language);
    final deckLanguage = {
      for (final deck in decks)
        if (SupportedLanguages.normalize(deck.language) == target)
          deck.id: target,
    };
    return [
      for (final word in words)
        if (_isUsable(word, deckLanguage)) word,
    ];
  }

  /// [usableWords] as listening words: with their band (null until tagged)
  /// and when they were last reviewed.
  List<ListeningWord> pool({
    required String language,
    required List<Deck> decks,
    required List<VocabularyItem> words,
    required Map<String, MemoryState> memory,
  }) {
    return [
      for (final word
          in usableWords(language: language, decks: decks, words: words))
        ListeningWord(
          vocabularyId: word.id,
          word: word.word.trim(),
          deckId: word.deckId,
          band: switch (word.cefrBand) {
            final int level => CefrBand.fromLevel(level),
            null => null,
          },
          lastReviewedAt: memory[word.id]?.lastReviewedAt,
        ),
    ];
  }

  /// The words of [pool] that may come up for a learner at [level]: tagged
  /// at or below it. An untagged word never comes up.
  List<ListeningWord> eligible(List<ListeningWord> pool, CefrBand level) => [
        for (final word in pool)
          if (word.band case final band? when band.level <= level.level) word,
      ];

  /// In a deck of [deckLanguage] and saved in that deck's language.
  bool _isUsable(VocabularyItem word, Map<String, String> deckLanguage) {
    final language = deckLanguage[word.deckId];
    return language != null &&
        word.word.trim().isNotEmpty &&
        SupportedLanguages.normalize(word.language) == language;
  }

  // ── The lottery ──────────────────────────────────────────────────────

  /// The tickets [word] gets in the lottery.
  double tickets(
    ListeningWord word, {
    required DateTime now,
    Set<String> recentlyHeard = const {},
  }) {
    final reviewedAt = word.lastReviewedAt;
    final study = reviewedAt == null
        ? neverStudied
        : now.difference(reviewedAt) <= recentStudy
            ? studiedRecently
            : studiedEarlier;

    final heard =
        recentlyHeard.contains(word.vocabularyId) ? heardRecently : 1.0;
    return study * heard;
  }

  /// Draws the word of the next item from [pool] — the [eligible] words —
  /// or null when [pool] (less [exclude]) is empty.
  ///
  /// [usedInSession] holds the words of this session's items in order, the
  /// last one being the previous item's. Unused words come first; once every
  /// word has been used, the least used ones come up in turn, never the
  /// previous item's word twice in a row (unless it is the only word).
  /// [exclude] holds words that must not come up now (one the generator
  /// could not use).
  ListeningWord? pick({
    required List<ListeningWord> pool,
    required DateTime now,
    List<String> usedInSession = const [],
    Set<String> recentlyHeard = const {},
    Set<String> exclude = const {},
  }) {
    final available = [
      for (final word in pool)
        if (!exclude.contains(word.vocabularyId)) word,
    ];
    if (available.isEmpty) return null;

    final uses = <String, int>{};
    for (final id in usedInSession) {
      uses[id] = (uses[id] ?? 0) + 1;
    }
    final previous = usedInSession.isEmpty ? null : usedInSession.last;
    final fresh = available.length == 1
        ? available
        : [
            for (final word in available)
              if (word.vocabularyId != previous) word,
          ];
    final fewest =
        fresh.map((word) => uses[word.vocabularyId] ?? 0).reduce(math.min);
    final candidates = [
      for (final word in fresh)
        if ((uses[word.vocabularyId] ?? 0) == fewest) word,
    ];

    final weights = [
      for (final word in candidates)
        tickets(word, now: now, recentlyHeard: recentlyHeard),
    ];
    final total = weights.fold<double>(0, (sum, weight) => sum + weight);
    var draw = _random.nextDouble() * total;
    for (var i = 0; i < candidates.length; i++) {
      draw -= weights[i];
      if (draw < 0) return candidates[i];
    }
    return candidates.last; // rounding at the very end of the range
  }
}
