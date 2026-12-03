import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:unebb/core/constants/languages.dart';
import 'package:unebb/core/exceptions/app_exceptions.dart';
import 'package:unebb/core/services/cache_service.dart';
import 'package:unebb/core/utils/logger.dart';
import 'package:unebb/data/repositories/providers.dart';
import 'package:unebb/data/services/listening_audio_player.dart';
import 'package:unebb/domain/models/deck.dart';
import 'package:unebb/domain/models/listening_attempt.dart';
import 'package:unebb/domain/models/listening_enums.dart';
import 'package:unebb/domain/models/listening_evaluation.dart';
import 'package:unebb/domain/models/listening_item.dart';
import 'package:unebb/domain/models/listening_profile.dart';
import 'package:unebb/domain/models/memory_state.dart';
import 'package:unebb/domain/models/vocabulary_item.dart';
import 'package:unebb/domain/services/listening_level_service.dart';
import 'package:unebb/domain/services/listening_word_picker.dart';
import 'package:unebb/features/auth/providers/auth_provider.dart';
import 'package:unebb/features/auth/providers/profile_provider.dart';
import 'package:unebb/features/decks/providers/deck_providers.dart';
import 'package:unebb/features/vocabulary/providers/vocabulary_providers.dart';
import 'package:unebb/features/vocabulary/providers/word_level_backfill.dart';

/// The learner's listening level in a language (null before the first
/// answer there). Refreshed by the listening tab after a session.
final listeningProfileProvider =
    FutureProvider.autoDispose.family<ListeningProfile?, String>(
  (ref, language) async {
    // Rebuild for another account.
    ref.watch(currentUserIdProvider);
    return ref
        .read(listeningRepositoryProvider)
        .getProfile(SupportedLanguages.normalize(language));
  },
);

/// The language of the learner's most recent listening answer (null before
/// the first): the listening tab starts there when it is still offered.
final lastListeningLanguageProvider =
    FutureProvider.autoDispose<String?>((ref) async {
  ref.watch(currentUserIdProvider);
  final language = await ref.read(listeningRepositoryProvider).lastLanguage();
  return language == null ? null : SupportedLanguages.normalize(language);
});

/// Where a listening session gets the learner's deck words from.
final listeningWordSourceProvider = Provider<ListeningWordSource>(
  ListeningWordSource.new,
);

/// Reads the deck words listening can use (docs/LISTENING.md, "Word pool").
class ListeningWordSource {
  ListeningWordSource(this._ref);

  final Ref _ref;

  /// How long a session start waits for the language's words to get their
  /// level; whatever is left is tagged in the background.
  static const Duration levelWait = Duration(seconds: 20);

  /// The deck words of [language], brought up to date with the server first,
  /// like a review session's words. A word without a level cannot come up,
  /// so the language's untagged words are tagged first (for at most
  /// [levelWait]); any still untagged come back without a band.
  Future<List<ListeningWord>> pool(String language) async {
    final results = await Future.wait<Object>([
      _ref.read(vocabularyNotifierProvider.notifier).sync(),
      _ref.read(memoryStatesMapNotifierProvider.notifier).sync(),
      _ref.read(deckNotifierProvider.future),
    ]);
    var words = results[0] as List<VocabularyItem>;
    final memory = results[1] as Map<String, MemoryState>;
    final decks = results[2] as List<Deck>;
    final picker = _ref.read(listeningWordPickerProvider);

    final untagged = [
      for (final word
          in picker.usableWords(language: language, decks: decks, words: words))
        if (word.cefrBand == null) word,
    ];
    if (untagged.isNotEmpty) {
      // Right away, not behind the other languages' words in the queue.
      await _ref
          .read(wordLevelBackfillProvider)
          .tagNow(untagged)
          .timeout(levelWait, onTimeout: () {});
      // The levels were applied to the vocabulary list.
      words = _ref.read(vocabularyNotifierProvider).valueOrNull ?? words;
    }
    return picker.pool(
      language: language,
      decks: decks,
      words: words,
      memory: memory,
    );
  }
}

/// One audio player per session screen.
final listeningAudioPlayerProvider =
    Provider.autoDispose<ListeningAudioPlayer>((ref) {
  final player = AudioplayersListeningPlayer();
  ref.onDispose(player.dispose);
  return player;
});

final listeningSessionProvider = StateNotifierProvider.autoDispose<
    ListeningSessionNotifier, ListeningSessionState>(
  // Watching keeps the auto-disposed player alive as long as the session.
  (ref) =>
      ListeningSessionNotifier(ref, ref.watch(listeningAudioPlayerProvider)),
);

/// What the learner chose on the listening tab.
@immutable
class ListeningSessionConfig {
  const ListeningSessionConfig({
    required this.language,
    required this.topic,
    required this.length,
    this.startBand,
  });

  final String language;

  /// Sent to the generator as is ("travel", or the learner's own words).
  final String topic;

  /// Number of sentences in the session.
  final int length;

  /// Where a first-time learner starts; ignored once a profile exists.
  final CefrBand? startBand;
}

enum ListeningPhase {
  idle,
  loading,
  answering,
  evaluating,
  result,
  complete,
  error
}

/// Slow playback rate offered as help.
const double kListeningSlowRate = 0.75;

/// Deck words tried for one item: when the generator cannot use the first,
/// one other word is tried before the error view.
const int kListeningWordAttempts = 2;

@immutable
class ListeningSessionState {
  const ListeningSessionState({
    this.phase = ListeningPhase.idle,
    this.language = '',
    this.length = 0,
    this.index = 0,
    this.item,
    this.plays = 0,
    this.slowUsed = false,
    this.isPlaying = false,
    this.audioFailed = false,
    this.answer = '',
    this.skipped = false,
    this.evaluation,
    this.unitResults = const [],
    this.score,
    this.transcriptionAccuracy,
    this.lastUpdate,
    this.ability = 0,
    this.displayBand = 1,
    this.startAbility = 0,
    this.startDisplayBand = 1,
    this.scores = const [],
    this.sessionErrors = const [],
    this.unsavedCount = 0,
    this.error,
  });

  final ListeningPhase phase;
  final String language;
  final int length;

  /// 0-based position of [item] in the session.
  final int index;
  final ListeningItem? item;

  /// Plays of the current item before it was answered (help used).
  final int plays;
  final bool slowUsed;
  final bool isPlaying;
  final bool audioFailed;

  /// The answer given for the current item (empty when skipped).
  final String answer;
  final bool skipped;

  /// Null when the answer was skipped.
  final ListeningEvaluation? evaluation;

  /// One verdict per unit of [item], in its order.
  final List<UnitResult> unitResults;
  final double? score;
  final double? transcriptionAccuracy;
  final AbilityUpdate? lastUpdate;

  final double ability;
  final int displayBand;
  final double startAbility;
  final int startDisplayBand;

  /// Scores of the answered items, in order.
  final List<double> scores;

  /// Error types of every answer in this session.
  final List<ListeningErrorType> sessionErrors;
  final int unsavedCount;
  final Object? error;

  bool get isLast => index + 1 >= length;

  /// Share of the session done, for the progress bar.
  double get progress {
    if (length == 0) return 0;
    final done = index + (phase == ListeningPhase.result ? 1 : 0);
    return (done / length).clamp(0.0, 1.0);
  }

  double get averageScore =>
      scores.isEmpty ? 0 : scores.reduce((a, b) => a + b) / scores.length;

  /// The most frequent error types of the session (at most three).
  List<ListeningErrorType> get topSessionErrors {
    final counts = <ListeningErrorType, int>{};
    for (final type in sessionErrors) {
      counts[type] = (counts[type] ?? 0) + 1;
    }
    final sorted = counts.entries.toList()
      ..sort((a, b) {
        final byCount = b.value.compareTo(a.value);
        return byCount != 0 ? byCount : a.key.index.compareTo(b.key.index);
      });
    return [for (final entry in sorted.take(3)) entry.key];
  }

  ListeningSessionState copyWith({
    ListeningPhase? phase,
    String? language,
    int? length,
    int? index,
    ListeningItem? item,
    int? plays,
    bool? slowUsed,
    bool? isPlaying,
    bool? audioFailed,
    String? answer,
    bool? skipped,
    ListeningEvaluation? evaluation,
    List<UnitResult>? unitResults,
    double? score,
    double? transcriptionAccuracy,
    AbilityUpdate? lastUpdate,
    double? ability,
    int? displayBand,
    double? startAbility,
    int? startDisplayBand,
    List<double>? scores,
    List<ListeningErrorType>? sessionErrors,
    int? unsavedCount,
    Object? error,
    bool clearAnswerData = false,
    bool clearError = false,
  }) {
    return ListeningSessionState(
      phase: phase ?? this.phase,
      language: language ?? this.language,
      length: length ?? this.length,
      index: index ?? this.index,
      item: item ?? this.item,
      plays: plays ?? this.plays,
      slowUsed: slowUsed ?? this.slowUsed,
      isPlaying: isPlaying ?? this.isPlaying,
      audioFailed: audioFailed ?? this.audioFailed,
      answer: answer ?? (clearAnswerData ? '' : this.answer),
      skipped: skipped ?? (clearAnswerData ? false : this.skipped),
      evaluation: evaluation ?? (clearAnswerData ? null : this.evaluation),
      unitResults:
          unitResults ?? (clearAnswerData ? const [] : this.unitResults),
      score: score ?? (clearAnswerData ? null : this.score),
      transcriptionAccuracy: transcriptionAccuracy ??
          (clearAnswerData ? null : this.transcriptionAccuracy),
      lastUpdate: lastUpdate ?? (clearAnswerData ? null : this.lastUpdate),
      ability: ability ?? this.ability,
      displayBand: displayBand ?? this.displayBand,
      startAbility: startAbility ?? this.startAbility,
      startDisplayBand: startDisplayBand ?? this.startDisplayBand,
      scores: scores ?? this.scores,
      sessionErrors: sessionErrors ?? this.sessionErrors,
      unsavedCount: unsavedCount ?? this.unsavedCount,
      error: error ?? (clearError ? null : this.error),
    );
  }
}

/// Runs one listening session: generate → play → answer → grade → next.
///
/// The level decisions are made by [ListeningLevelService] and the deck word
/// of each sentence by [ListeningWordPicker]; the LLM only writes the
/// sentence and classifies the answer. The next item is generated while the
/// learner works on the current one (from the ability before the current
/// answer).
class ListeningSessionNotifier extends StateNotifier<ListeningSessionState> {
  ListeningSessionNotifier(this._ref, this._player)
      : super(const ListeningSessionState());

  final Ref _ref;
  final ListeningAudioPlayer _player;

  /// Incremented by every (re)start so results of an old session are dropped.
  int _epoch = 0;

  late ListeningSessionConfig _config;
  String _nativeLanguage = SupportedLanguages.defaultNative;

  /// Answers in the language before this session (for K and focus turns).
  int _answersBefore = 0;
  DateTime? _lastAnswerAt;
  List<ListeningErrorType> _weakSpots = const [];

  /// The deck words that may come up in this session: those of the session
  /// language at or below the learner's level when it started.
  List<ListeningWord> _pool = const [];

  /// Words of the learner's latest items before this session.
  Set<String> _recentlyHeard = const {};

  /// The deck word of each item generated in this session, in order.
  final List<String> _sessionWords = [];

  Future<ListeningItem>? _prefetch;
  Future<void> Function()? _retryAction;
  final List<Future<void>> _writes = [];

  ListeningLevelService get _levels => _ref.read(listeningLevelServiceProvider);
  ListeningWordPicker get _picker => _ref.read(listeningWordPickerProvider);

  void _emit(ListeningSessionState next) {
    if (mounted) state = next;
  }

  bool _isCurrent(int epoch) => mounted && epoch == _epoch;

  // ── Session lifecycle ────────────────────────────────────────────────────

  Future<void> start(ListeningSessionConfig config) async {
    final epoch = ++_epoch;
    _config = ListeningSessionConfig(
      language: SupportedLanguages.normalize(config.language),
      topic: config.topic.trim(),
      length: math.max(1, config.length),
      startBand: config.startBand,
    );
    _prefetch = null;
    _retryAction = () => start(config);
    _emit(ListeningSessionState(
      phase: ListeningPhase.loading,
      language: _config.language,
      length: _config.length,
    ));

    final ListeningProfile? profile;
    final List<ListeningErrorType> recentErrors;
    final List<ListeningWord> pool;
    final List<String> heard;
    try {
      final nativeRead = readNativeLanguage(_ref);
      final profileRead =
          _ref.read(listeningRepositoryProvider).getProfile(_config.language);
      final errorsRead = _recentErrors();
      final poolRead =
          _ref.read(listeningWordSourceProvider).pool(_config.language);
      final heardRead = _recentWords();
      await Future.wait<Object?>(
          [nativeRead, profileRead, errorsRead, poolRead, heardRead]);
      _nativeLanguage = await nativeRead;
      profile = await profileRead;
      recentErrors = await errorsRead;
      pool = await poolRead;
      heard = await heardRead;
    } catch (e, st) {
      if (_isCurrent(epoch)) _fail(e, st, retry: () => start(config));
      return;
    }
    if (!_isCurrent(epoch)) return;

    final ability = profile?.ability ??
        _levels.initialAbility(_config.startBand ?? CefrBand.a2);
    final displayBand = profile?.displayBand ?? _levels.bandOf(ability).level;

    // Every sentence is built around a deck word at or below the learner's
    // level as it stands when the session starts (docs/LISTENING.md).
    final level = CefrBand.fromLevel(displayBand);
    final eligible = _picker.eligible(pool, level);
    if (eligible.isEmpty) {
      _fail(
        _noWords(pool, level),
        StackTrace.current,
        retry: () => start(config),
      );
      return;
    }
    _pool = eligible;
    _recentlyHeard = heard.toSet();
    _sessionWords.clear();
    _answersBefore = profile?.attemptCount ?? 0;
    _lastAnswerAt = profile?.lastAttemptAt;
    _weakSpots = _levels.weakSpots(recentErrors);
    _emit(state.copyWith(
      ability: ability,
      displayBand: displayBand,
      startAbility: ability,
      startDisplayBand: displayBand,
    ));
    await _showItem(epoch, index: 0, pending: null);
  }

  /// Why no deck word can come up at [level]: none in the language, some
  /// still without a level (another try in a moment may work), or none at or
  /// below [level].
  NoListeningWordsException _noWords(List<ListeningWord> pool, CefrBand level) {
    return NoListeningWordsException(
      language: _config.language,
      level: pool.isEmpty ? null : level.label,
      stillLevelling: pool.any((word) => word.band == null),
    );
  }

  /// Recently heard words only lower their odds: without them every word is
  /// fresh.
  Future<List<String>> _recentWords() async {
    try {
      return await _ref.read(listeningRepositoryProvider).recentWordIds(
            _config.language,
            limit: ListeningWordPicker.heardWindow,
          );
    } catch (e) {
      AppLogger.warning('Recent listening words unavailable', details: e);
      return const [];
    }
  }

  /// Goes on with an interrupted session: the answers so far count toward
  /// the summary, the level continues from the last answer, and a sentence
  /// left unanswered is asked again. Its plays start over, like a word
  /// asked again in a resumed review: listening again after a break is not
  /// help.
  Future<void> resume(ListeningSessionProgress progress) async {
    final epoch = ++_epoch;
    _config = ListeningSessionConfig(
      language: progress.language,
      topic: progress.topic,
      length: progress.length,
      startBand: progress.startBand,
    );
    _prefetch = null;
    _retryAction = () => resume(progress);
    _answersBefore = progress.answersBefore;
    _lastAnswerAt = progress.lastAnswerAt;
    final index = progress.completedCount;
    _emit(ListeningSessionState(
      phase: ListeningPhase.loading,
      language: progress.language,
      length: progress.length,
      index: index,
      ability: progress.ability,
      displayBand: progress.displayBand,
      startAbility: progress.startAbility,
      startDisplayBand: progress.startDisplayBand,
      scores: progress.scores,
      sessionErrors: progress.sessionErrors,
      unsavedCount: progress.unsavedCount,
    ));

    // None of these throw: each falls back to a default.
    _nativeLanguage = await readNativeLanguage(_ref);
    final recentErrors = await _recentErrors();
    final heard = await _recentWords();
    final saved = progress.item;
    final item = saved == null ? null : await _withFreshAudio(saved);
    // The deck words can fail to load (offline without a cache).
    final List<ListeningWord> pool;
    try {
      pool =
          await _ref.read(listeningWordSourceProvider).pool(_config.language);
    } catch (e, st) {
      if (_isCurrent(epoch)) _fail(e, st, retry: () => resume(progress));
      return;
    }
    if (!_isCurrent(epoch)) return;
    _weakSpots = _levels.weakSpots(recentErrors);

    // The words of the level the session started at, as when it began; the
    // words it used so far wait their turn (docs/LISTENING.md).
    final level = CefrBand.fromLevel(progress.startDisplayBand);
    final eligible = _picker.eligible(pool, level);
    if (eligible.isEmpty) {
      _fail(
        _noWords(pool, level),
        StackTrace.current,
        retry: () => resume(progress),
      );
      return;
    }
    _pool = eligible;
    _recentlyHeard = heard.toSet();
    _sessionWords
      ..clear()
      ..addAll(progress.sessionWords);

    await _showItem(
      epoch,
      index: index,
      pending: item == null ? null : Future.value(item),
    );
  }

  /// [item] with a newly signed audio URL: the one it came with expires six
  /// hours after the sentence was made. Keeps that URL when signing fails
  /// (e.g. offline); it may still be valid.
  Future<ListeningItem> _withFreshAudio(ListeningItem item) async {
    if (item.audioPath.isEmpty) return item;
    try {
      final url = await _ref
          .read(listeningRepositoryProvider)
          .signAudioUrl(item.audioPath);
      return item.copyWith(audioUrl: url);
    } catch (e) {
      AppLogger.warning('Could not renew the listening audio URL', details: e);
      return item;
    }
  }

  // ── Progress persistence ─────────────────────────────────────────────────

  /// Saved progress of an unfinished session in [language], if any.
  ListeningSessionProgress? savedProgress(String language) {
    try {
      final progress = _ref.read(cacheServiceProvider).getListeningProgress();
      if (progress == null ||
          progress.language != SupportedLanguages.normalize(language) ||
          progress.completedCount == 0 ||
          progress.remainingCount <= 0) {
        return null;
      }
      return progress;
    } catch (e) {
      AppLogger.warning('Failed to read listening progress', details: e);
      return null;
    }
  }

  /// Saves where the session stands so it can be resumed later. Called after
  /// every answer and when the app is left or the screen closed. Nothing is
  /// saved before the first answer; a finished session clears it.
  Future<void> saveProgress() async {
    if (!mounted) return;
    final answered = state.scores.length;
    if (state.length == 0 || answered == 0) return;
    try {
      final cache = _ref.read(cacheServiceProvider);
      if (answered >= state.length) {
        await cache.clearListeningProgress();
        return;
      }
      await cache.saveListeningProgress(ListeningSessionProgress(
        language: _config.language,
        topic: _config.topic,
        length: _config.length,
        startBand: _config.startBand,
        scores: state.scores,
        sessionErrors: state.sessionErrors,
        ability: state.ability,
        displayBand: state.displayBand,
        startAbility: state.startAbility,
        startDisplayBand: state.startDisplayBand,
        answersBefore: _answersBefore,
        lastAnswerAt: _lastAnswerAt,
        unsavedCount: state.unsavedCount,
        // The sentence on screen, as long as it is not answered.
        item: state.index == answered ? state.item : null,
        // The words of the sentences shown so far; one prepared in advance
        // but never heard is made again on resume, maybe with another word.
        sessionWords: _sessionWords.take(state.index + 1).toList(),
        savedAt: DateTime.now(),
      ));
    } catch (e) {
      AppLogger.warning('Failed to save listening progress', details: e);
    }
  }

  /// Drops saved progress (the learner chose to start a new session).
  Future<void> clearProgress() async {
    try {
      await _ref.read(cacheServiceProvider).clearListeningProgress();
    } catch (e) {
      AppLogger.warning('Failed to clear listening progress', details: e);
    }
  }

  /// Weak spots are an extra: without them every item is a regular one.
  Future<List<ListeningErrorType>> _recentErrors() async {
    try {
      return await _ref.read(listeningRepositoryProvider).recentErrorTypes(
            _config.language,
            limit: ListeningLevelService.weakSpotWindow,
          );
    } catch (e) {
      AppLogger.warning('Recent listening errors unavailable', details: e);
      return const [];
    }
  }

  /// Loads the item at [index] (from [pending] when it was prefetched),
  /// shows it, starts preparing the next one and plays it once.
  Future<void> _showItem(
    int epoch, {
    required int index,
    required Future<ListeningItem>? pending,
  }) async {
    _emit(state.copyWith(phase: ListeningPhase.loading, clearError: true));
    ListeningItem item;
    try {
      item = await (pending ?? _generate(index));
    } catch (e) {
      if (!_isCurrent(epoch)) return;
      if (pending == null) {
        _fail(e, StackTrace.current,
            retry: () => _showItem(epoch, index: index, pending: null));
        return;
      }
      // The prefetch failed: try once more now that the learner is waiting.
      try {
        item = await _generate(index);
      } catch (e, st) {
        if (_isCurrent(epoch)) {
          _fail(e, st,
              retry: () => _showItem(epoch, index: index, pending: null));
        }
        return;
      }
    }
    if (!_isCurrent(epoch)) return;

    _emit(state.copyWith(
      phase: ListeningPhase.answering,
      index: index,
      item: item,
      plays: 0,
      slowUsed: false,
      isPlaying: false,
      audioFailed: false,
      clearAnswerData: true,
      clearError: true,
    ));
    _prefetch = index + 1 < _config.length ? _prefetchItem(index + 1) : null;
    unawaited(play());
  }

  /// Generates the item at [index] around a deck word drawn by
  /// [ListeningWordPicker]. When the generator cannot use the word, another
  /// one is tried, up to [kListeningWordAttempts] words.
  Future<ListeningItem> _generate(int index) async {
    final epoch = _epoch;
    final difficulty = _levels.targetDifficulty(state.ability);
    final sequence = _answersBefore + index;
    final failed = <String>{};
    while (true) {
      final word = _picker.pick(
        pool: _pool,
        now: DateTime.now().toUtc(),
        usedInSession: _sessionWords,
        recentlyHeard: _recentlyHeard,
        exclude: failed,
      );
      if (word == null) {
        // Only words the generator could not use are left.
        if (failed.isNotEmpty) throw const ListeningWordNotUsedException();
        throw NoListeningWordsException(language: _config.language);
      }
      try {
        final item = await _ref.read(listeningAiServiceProvider).generateItem(
              language: _config.language,
              nativeLanguage: _nativeLanguage,
              topic: _config.topic,
              difficulty: difficulty,
              spec: _levels.specFor(difficulty, _config.language),
              focus: _levels.focusFor(sequence, _weakSpots),
              vocabularyId: word.vocabularyId,
            );
        if (_isCurrent(epoch)) _sessionWords.add(word.vocabularyId);
        return item;
      } on ListeningWordNotUsedException {
        failed.add(word.vocabularyId);
        if (failed.length >= kListeningWordAttempts) rethrow;
      }
    }
  }

  Future<ListeningItem> _prefetchItem(int index) {
    final future = _generate(index);
    // Surfaced when the item is needed; never an unhandled error.
    future.ignore();
    return future;
  }

  // ── Playback ─────────────────────────────────────────────────────────────

  /// Plays the current item (or stops it while playing). Plays before the
  /// answer count as help; replays on the result screen do not.
  Future<void> play({bool slow = false}) async {
    final item = state.item;
    final phase = state.phase;
    if (item == null ||
        (phase != ListeningPhase.answering && phase != ListeningPhase.result)) {
      return;
    }
    if (state.isPlaying) {
      await _player.stop();
      return;
    }
    final counts = phase == ListeningPhase.answering;
    final epoch = _epoch;
    _emit(state.copyWith(
      isPlaying: true,
      audioFailed: false,
      plays: counts ? state.plays + 1 : null,
      slowUsed: counts && slow ? true : null,
    ));
    final rate = slow ? kListeningSlowRate : 1.0;
    try {
      await _player.play(item.audioUrl, rate: rate).timeout(
            _playTimeout(item, rate),
            onTimeout: _player.stop,
          );
      if (_isCurrent(epoch) && state.item == item) {
        _emit(state.copyWith(isPlaying: false));
      }
    } catch (e) {
      AppLogger.warning('Listening audio failed', details: e);
      if (_isCurrent(epoch) && state.item == item) {
        // A play that never started is not help.
        _emit(state.copyWith(
          isPlaying: false,
          audioFailed: true,
          plays: counts ? math.max(0, state.plays - 1) : null,
        ));
      }
    }
  }

  /// Gives up waiting for a completion event that never comes.
  Duration _playTimeout(ListeningItem item, double rate) {
    if (item.audioDurationMs <= 0) return const Duration(seconds: 60);
    return Duration(milliseconds: (item.audioDurationMs / rate).round()) +
        const Duration(seconds: 5);
  }

  // ── Answering ──────────────────────────────────────────────────────────

  Future<void> submit(String answer) async {
    final text = answer.trim();
    final item = state.item;
    if (text.isEmpty ||
        item == null ||
        state.phase != ListeningPhase.answering) {
      return;
    }
    final epoch = _epoch;
    unawaited(_player.stop());
    _emit(state.copyWith(
      phase: ListeningPhase.evaluating,
      answer: text,
      isPlaying: false,
    ));
    try {
      final evaluation = await _ref
          .read(listeningAiServiceProvider)
          .evaluate(itemId: item.itemId, userAnswer: text);
      if (!_isCurrent(epoch)) return;
      _grade(item, answer: text, evaluation: evaluation);
    } catch (e, st) {
      if (!_isCurrent(epoch)) return;
      _fail(e, st, retry: () async {
        _emit(
            state.copyWith(phase: ListeningPhase.answering, clearError: true));
        await submit(text);
      });
    }
  }

  /// "I don't know": every unit missed, no evaluation call.
  void skip() {
    final item = state.item;
    if (item == null || state.phase != ListeningPhase.answering) return;
    unawaited(_player.stop());
    _grade(item, answer: '', evaluation: null);
  }

  void _grade(
    ListeningItem item, {
    required String answer,
    required ListeningEvaluation? evaluation,
  }) {
    final scoring = _ref.read(listeningScoringProvider);
    final skipped = evaluation == null;
    final results = skipped
        ? scoring.allMissed(item.units)
        : scoring.align(item.units, evaluation.units);
    final score = scoring.score(item.units, results);
    final transcription = evaluation?.answerLanguage == AnswerLanguage.target
        ? scoring.transcriptionAccuracy(
            reference: item.text,
            answer: answer,
            language: item.language,
          )
        : null;
    final now = DateTime.now().toUtc();
    final answersSoFar = _answersBefore + state.scores.length;
    final update = _levels.update(
      ability: state.ability,
      displayBand: state.displayBand,
      answers: answersSoFar,
      lastAnswerAt: _lastAnswerAt,
      now: now,
      difficulty: item.difficulty,
      plays: state.plays,
      slowUsed: state.slowUsed,
      score: score,
    );
    _lastAnswerAt = now;
    final errors = evaluation?.errorTypes ?? const <ListeningErrorType>[];

    _record(ListeningAttempt(
      itemId: item.itemId,
      language: _config.language,
      userAnswer: answer,
      answerLanguage: evaluation?.answerLanguage,
      skipped: skipped,
      plays: state.plays,
      slowUsed: state.slowUsed,
      unitResults: results,
      score: score,
      transcriptionAccuracy: transcription,
      errorTypes: errors,
      misheard: evaluation?.misheard ?? const [],
      feedback: evaluation?.feedback ?? '',
      itemDifficulty: item.difficulty,
      effectiveDifficulty: update.effectiveDifficulty,
      abilityBefore: update.before,
      abilityAfter: update.after,
      displayBand: update.displayBand,
      answeredAt: now,
    ));

    _emit(state.copyWith(
      phase: ListeningPhase.result,
      answer: answer,
      skipped: skipped,
      evaluation: evaluation,
      unitResults: results,
      score: score,
      transcriptionAccuracy: transcription,
      lastUpdate: update,
      ability: update.after,
      displayBand: update.displayBand,
      scores: [...state.scores, score],
      sessionErrors: [...state.sessionErrors, ...errors],
      isPlaying: false,
    ));
    // Also when the app was left while this answer was being checked: the
    // progress saved then still shows the sentence as unanswered.
    unawaited(saveProgress());
  }

  /// Saves in the background; a failure does not stop the session.
  void _record(ListeningAttempt attempt) {
    final epoch = _epoch;
    final write = _ref
        .read(listeningRepositoryProvider)
        .recordAttempt(attempt)
        .catchError((Object e, StackTrace st) {
      AppLogger.error('Saving a listening answer failed',
          error: e, stackTrace: st);
      if (_isCurrent(epoch)) {
        _emit(state.copyWith(unsavedCount: state.unsavedCount + 1));
      }
    });
    _writes.add(write);
  }

  // ── Navigation ─────────────────────────────────────────────────────────

  Future<void> next() async {
    if (state.phase != ListeningPhase.result) return;
    final epoch = _epoch;
    unawaited(_player.stop());
    if (state.isLast) {
      _emit(state.copyWith(phase: ListeningPhase.loading, isPlaying: false));
      await Future.wait(List.of(_writes));
      if (_isCurrent(epoch)) {
        _emit(state.copyWith(phase: ListeningPhase.complete));
      }
      return;
    }
    final pending = _prefetch;
    _prefetch = null;
    await _showItem(epoch, index: state.index + 1, pending: pending);
  }

  Future<void> retry() async {
    final action = _retryAction;
    if (action != null) await action();
  }

  void _fail(Object error, StackTrace stackTrace,
      {required Future<void> Function() retry}) {
    AppLogger.error('Listening session step failed',
        error: error, stackTrace: stackTrace);
    _retryAction = retry;
    _emit(state.copyWith(
      phase: ListeningPhase.error,
      error: error,
      isPlaying: false,
    ));
  }

  @override
  void dispose() {
    _epoch++;
    super.dispose();
  }
}
