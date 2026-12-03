// In-memory fakes for repositories and AI services.
//
// They implement the domain interfaces so tests can drive providers/notifiers
// through the real Riverpod graph without Supabase or network access.

import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'package:unebb/data/services/ai_evaluation_service.dart';
import 'package:unebb/data/services/ai_explanation_service.dart';
import 'package:unebb/data/services/ai_question_service.dart';
import 'package:unebb/data/services/word_level_service.dart';
import 'package:unebb/domain/models/ai_evaluation.dart';
import 'package:unebb/domain/models/deck.dart';
import 'package:unebb/domain/models/memory_state.dart';
import 'package:unebb/domain/models/review_result.dart';
import 'package:unebb/domain/models/review_session.dart';
import 'package:unebb/domain/models/user_error_pattern.dart';
import 'package:unebb/domain/models/vocabulary_item.dart';
import 'package:unebb/domain/repositories/deck_repository.dart';
import 'package:unebb/domain/repositories/error_pattern_repository.dart';
import 'package:unebb/domain/repositories/memory_state_repository.dart';
import 'package:unebb/domain/repositories/review_repository.dart';
import 'package:unebb/domain/repositories/vocabulary_repository.dart';

const kTestUserId = 'user-1';

final _epoch = DateTime.utc(2026, 1, 1);

VocabularyItem vocab(
  String id, {
  String? word,
  String language = 'English',
  String? deckId,
  String? definition = 'a definition',
  String? explanation = 'an explanation',
  String? pronunciation,
  int? cefrBand,
  String userId = kTestUserId,
  DateTime? createdAt,
}) {
  return VocabularyItem(
    id: id,
    userId: userId,
    deckId: deckId,
    word: word ?? 'word-$id',
    language: language,
    pronunciation: pronunciation,
    definition: definition,
    explanation: explanation,
    usage: definition == null ? null : 'usage of ${word ?? id}',
    examples: definition == null ? null : ['example for ${word ?? id}'],
    cefrBand: cefrBand,
    createdAt: createdAt ?? _epoch,
    updatedAt: createdAt ?? _epoch,
  );
}

/// A memory state. [correctCount] and [consecutiveCorrect] default to
/// [repetitions] (a streak of on-schedule recalls); [repetitions] 0 with no
/// correct answer is a word not learnt yet.
MemoryState memory(
  String vocabularyId, {
  int reviewCount = 0,
  double strength = 0.0,
  int? correctCount,
  int incorrectCount = 0,
  int? consecutiveCorrect,
  int interval = 1,
  int repetitions = 0,
  DateTime? nextReviewAt,
  DateTime? lastReviewedAt,
  String userId = kTestUserId,
}) {
  return MemoryState(
    id: 'ms-$vocabularyId',
    userId: userId,
    vocabularyId: vocabularyId,
    stage: 4,
    memoryStrength: strength,
    recallProbability: strength,
    lastReviewedAt: lastReviewedAt,
    nextReviewAt: nextReviewAt ??
        DateTime.now().toUtc().subtract(
              const Duration(minutes: 1),
            ),
    reviewCount: reviewCount,
    correctCount: correctCount ?? repetitions,
    incorrectCount: incorrectCount,
    consecutiveCorrect: consecutiveCorrect ?? repetitions,
    sm2Interval: interval,
    sm2Repetitions: repetitions,
    createdAt: _epoch,
    updatedAt: _epoch,
  );
}

Deck deck(
  String id, {
  String? name,
  String language = 'English',
  int wordCount = 0,
  DateTime? createdAt,
}) {
  return Deck(
    id: id,
    userId: kTestUserId,
    name: name ?? 'Deck $id',
    language: language,
    wordCount: wordCount,
    createdAt: createdAt ?? _epoch,
    updatedAt: createdAt ?? _epoch,
  );
}

/// Postgres CHECK-constraint violation, as surfaced by postgrest.
PostgrestException checkViolation() => const PostgrestException(
      message: 'new row for relation "review_results" violates check '
          'constraint "question_type_valid"',
      code: '23514',
    );

/// Postgres unique violation, as surfaced by postgrest.
PostgrestException uniqueViolation() => const PostgrestException(
      message: 'duplicate key value violates unique constraint',
      code: '23505',
    );

// ---------------------------------------------------------------------------
// Repositories
// ---------------------------------------------------------------------------

class FakeVocabularyRepository implements VocabularyRepository {
  FakeVocabularyRepository([List<VocabularyItem> items = const []])
      : items = [...items];

  final List<VocabularyItem> items;
  int getAllCalls = 0;
  Object? createError;
  int _seq = 0;

  @override
  Future<List<VocabularyItem>> getAll() async {
    getAllCalls++;
    return [...items];
  }

  @override
  Future<List<VocabularyItem>> getUpdatedSince(DateTime since) async => [
        for (final v in items)
          if (!v.updatedAt.isBefore(since)) v,
      ];

  @override
  Future<int> count() async => items.length;

  @override
  Future<Set<String>> getAllIds() async => {for (final v in items) v.id};

  @override
  Future<List<VocabularyItem>> getByDeckId(String deckId) async =>
      items.where((v) => v.deckId == deckId).toList();

  @override
  Future<VocabularyItem?> getById(String id) async =>
      items.where((v) => v.id == id).firstOrNull;

  @override
  Future<VocabularyItem?> findDuplicate({
    required String word,
    required String language,
    String? deckId,
  }) async {
    final normalized = word.trim().toLowerCase();
    return items
        .where((v) =>
            v.language == language &&
            v.word.trim().toLowerCase() == normalized &&
            (deckId == null || v.deckId == deckId))
        .firstOrNull;
  }

  @override
  Future<VocabularyItem> create({
    required String word,
    required String language,
    String? deckId,
  }) async {
    if (createError != null) throw createError!;
    final item = vocab(
      'new-${_seq++}',
      word: word,
      language: language,
      deckId: deckId,
      definition: null,
      explanation: null,
    );
    items.insert(0, item);
    return item;
  }

  /// Like the database: the app never writes the level, and a new spelling
  /// or language clears it (the reset_word_level trigger).
  @override
  Future<VocabularyItem> update(VocabularyItem item) async {
    final index = items.indexWhere((v) => v.id == item.id);
    final stored = items[index];
    final edited = stored.word != item.word || stored.language != item.language;
    final saved = item.copyWith(cefrBand: edited ? null : stored.cefrBand);
    items[index] = saved;
    return saved;
  }

  @override
  Future<void> delete(String id) async => items.removeWhere((v) => v.id == id);

  @override
  Future<VocabularyItem> updateAiContent({
    required String id,
    required String definition,
    required String explanation,
    required String usage,
    required List<String> examples,
    required List<String> synonyms,
    required List<String> collocations,
    required List<String> commonMistakes,
  }) {
    throw UnimplementedError();
  }
}

class FakeMemoryStateRepository implements MemoryStateRepository {
  FakeMemoryStateRepository([List<MemoryState> states = const []])
      : states = [...states];

  final List<MemoryState> states;
  final List<MemoryState> updates = [];
  int getAllCalls = 0;

  /// When set, saving a state throws this (e.g. offline).
  Object? updateError;

  /// When set, the next [update] only completes with this completer (a slow
  /// request); later ones run immediately.
  Completer<void>? nextUpdateGate;

  @override
  Future<List<MemoryState>> getAll() async {
    getAllCalls++;
    return [...states];
  }

  @override
  Future<List<MemoryState>> getUpdatedSince(DateTime since) async => [
        for (final s in states)
          if (!s.updatedAt.isBefore(since)) s,
      ];

  @override
  Future<int> count() async => states.length;

  @override
  Future<Set<String>> getAllVocabularyIds() async =>
      {for (final s in states) s.vocabularyId};

  @override
  Future<MemoryState?> getByVocabularyId(String vocabularyId) async =>
      states.where((s) => s.vocabularyId == vocabularyId).firstOrNull;

  @override
  Future<MemoryState> create({required String vocabularyId}) async {
    final state = memory(vocabularyId);
    states.add(state);
    return state;
  }

  @override
  Future<List<MemoryState>> createBatch({
    required List<String> vocabularyIds,
  }) async {
    final created = vocabularyIds.map((id) => memory(id)).toList();
    states.addAll(created);
    return created;
  }

  @override
  Future<MemoryState> update(MemoryState state) async {
    final gate = nextUpdateGate;
    nextUpdateGate = null;
    if (gate != null) await gate.future;
    final error = updateError;
    if (error != null) throw error;
    updates.add(state);
    final index = states.indexWhere((s) => s.id == state.id);
    if (index >= 0) states[index] = state;
    return state;
  }

  @override
  Future<MemoryState?> updateIfNewer(MemoryState state) async {
    final error = updateError;
    if (error != null) throw error;
    final index = states.indexWhere((s) => s.id == state.id);
    if (index < 0) return null;
    final saved = states[index].lastReviewedAt;
    final reviewed = state.lastReviewedAt;
    if (saved != null && reviewed != null && !saved.isBefore(reviewed)) {
      return null;
    }
    updates.add(state);
    states[index] = state;
    return state;
  }
}

class FakeReviewRepository implements ReviewRepository {
  final List<ReviewResult> results = [];
  final List<String> completedSessions = [];
  final List<int> completedItemCounts = [];
  Object? addResultError;
  int _seq = 0;

  @override
  Future<ReviewSession> createSession({
    required List<String> vocabularyIds,
  }) async {
    return ReviewSession(
      id: 'session-${_seq++}',
      userId: kTestUserId,
      startedAt: DateTime.now().toUtc(),
      totalItems: vocabularyIds.length,
      completedItems: 0,
    );
  }

  @override
  Future<ReviewSession?> getById(String id) async => null;

  @override
  Future<ReviewSession> completeSession(
    String id, {
    int? completedItems,
  }) async {
    completedSessions.add(id);
    if (completedItems != null) completedItemCounts.add(completedItems);
    return ReviewSession(
      id: id,
      userId: kTestUserId,
      startedAt: DateTime.now().toUtc(),
      completedAt: DateTime.now().toUtc(),
      totalItems: 0,
      completedItems: completedItems ?? 0,
    );
  }

  @override
  Future<ReviewResult> addResult({
    required String sessionId,
    required ReviewResult result,
  }) async {
    if (addResultError != null) throw addResultError!;
    results.add(result);
    return result;
  }
}

class FakeErrorPatternRepository implements ErrorPatternRepository {
  final List<List<String>> upserts = [];

  @override
  Future<List<UserErrorPattern>> getForWord({
    required String vocabularyId,
    int limit = 5,
  }) async =>
      const [];

  @override
  Future<List<UserErrorPattern>> getGlobal({int limit = 5}) async => const [];

  @override
  Future<Map<String, List<UserErrorPattern>>> getForMultipleWords({
    required List<String> vocabularyIds,
    int limit = 5,
  }) async =>
      const {};

  @override
  Future<void> recordPatterns({
    required String vocabularyId,
    required List<String> patternTexts,
  }) async {
    upserts.add(patternTexts);
  }
}

class FakeDeckRepository implements DeckRepository {
  FakeDeckRepository([List<Deck> decks = const []]) : decks = [...decks];

  final List<Deck> decks;
  Object? createError;
  int _seq = 0;

  @override
  Future<List<Deck>> getAll() async => [...decks];

  @override
  Future<Deck?> getById(String id) async =>
      decks.where((d) => d.id == id).firstOrNull;

  @override
  Future<Deck> create({
    required String name,
    required String language,
    String? description,
  }) async {
    if (createError != null) throw createError!;
    final created = deck('deck-new-${_seq++}', name: name, language: language);
    decks.insert(0, created);
    return created;
  }

  @override
  Future<Deck> update(Deck deck) async => deck;

  @override
  Future<void> delete(String id) async => decks.removeWhere((d) => d.id == id);
}

// ---------------------------------------------------------------------------
// AI services
// ---------------------------------------------------------------------------

class EvalCall {
  EvalCall({
    required this.word,
    required this.definition,
    required this.evalType,
    required this.userAnswer,
  });

  final String word;
  final String definition;
  final String evalType;
  final String userAnswer;
}

class FakeAiEvaluationService implements AiEvaluationService {
  FakeAiEvaluationService(
      {this.meaningScore = 0.9, this.translationScore = 0.9});

  double meaningScore;
  double translationScore;
  final List<EvalCall> calls = [];

  /// When set, evaluations wait for this completer (lets tests fire
  /// concurrent actions while a call is in flight).
  Completer<void>? gate;

  /// Thrown by the next evaluation only (simulates a transient failure).
  Object? nextError;

  @override
  Future<AiEvaluation> evaluateAnswer({
    required String word,
    required String language,
    required String definition,
    required String usage,
    required String userAnswer,
    required String answerType,
    String evalType = 'meaning',
    String? questionContext,
    List<String> knownPatterns = const [],
    String? nativeLanguage,
  }) async {
    calls.add(EvalCall(
      word: word,
      definition: definition,
      evalType: evalType,
      userAnswer: userAnswer,
    ));
    if (gate != null) await gate!.future;
    final error = nextError;
    if (error != null) {
      nextError = null;
      throw error;
    }
    final score = evalType == 'translation' ? translationScore : meaningScore;
    return AiEvaluation(
      meaningScore: score,
      usageScore: score,
      exampleScore: score,
      grammarScore: score,
      overallScore: score,
      feedback: 'feedback for $word',
      detectedPatterns: score < 0.6 ? const ['pattern'] : const [],
    );
  }
}

class FakeAiQuestionService implements AiQuestionService {
  int calls = 0;
  Object? error;

  @override
  Future<QuestionContent> generateTranslationQuestion({
    required String word,
    required String language,
    required String definition,
    required String usage,
    required List<String> examples,
    required String nativeLanguage,
  }) async {
    calls++;
    if (error != null) throw error!;
    return QuestionContent(
      questionType: 'translation',
      sentence: 'sentence for $word',
      wordHint: word,
    );
  }
}

class FakeAiExplanationService implements AiExplanationService {
  FakeAiExplanationService(this.vocabRepo);

  final FakeVocabularyRepository vocabRepo;
  final List<String> calls = [];
  Object? error;
  Completer<void>? gate;

  /// Pronunciation written by generated content (null keeps the current one).
  String? pronunciation;

  @override
  Future<VocabularyItem> generateExplanation({
    required String vocabularyId,
    required String word,
    required String language,
    required String nativeLanguage,
  }) async {
    calls.add(vocabularyId);
    if (gate != null) await gate!.future;
    if (error != null) throw error!;
    final current = vocabRepo.items.firstWhere((v) => v.id == vocabularyId);
    final updated = current.copyWith(
      pronunciation: pronunciation ?? current.pronunciation,
      // Like the Edge Function: the level is not its business, and a
      // definition the learner wrote is kept.
      definition: current.definitionEdited
          ? current.definition
          : 'generated definition of $word',
      explanation: 'generated explanation of $word',
      usage: 'generated usage of $word',
      examples: ['generated example of $word'],
    );
    await vocabRepo.update(updated);
    return updated;
  }
}

/// Tags every word it is sent: with [levels] when named, else [defaultBand].
class FakeWordLevelService implements WordLevelService {
  final List<List<String>> calls = [];
  final Map<String, int> levels = {};
  int defaultBand = 3;

  /// When set, every call throws this.
  Object? error;

  /// When set, calls are answered only once it completes (slow requests).
  Completer<void>? gate;

  @override
  Future<Map<String, int>> classify(List<String> vocabularyIds) async {
    calls.add([...vocabularyIds]);
    final held = gate;
    if (held != null) await held.future;
    final failure = error;
    if (failure != null) throw failure;
    return {for (final id in vocabularyIds) id: levels[id] ?? defaultBand};
  }
}
