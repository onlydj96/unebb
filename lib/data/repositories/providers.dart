import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:unebb/data/repositories/supabase_deck_repository.dart';
import 'package:unebb/data/repositories/supabase_error_pattern_repository.dart';
import 'package:unebb/data/repositories/supabase_listening_repository.dart';
import 'package:unebb/data/repositories/supabase_memory_state_repository.dart';
import 'package:unebb/data/repositories/supabase_review_repository.dart';
import 'package:unebb/data/repositories/supabase_vocabulary_repository.dart';
import 'package:unebb/data/services/ai_evaluation_service.dart';
import 'package:unebb/data/services/ai_explanation_service.dart';
import 'package:unebb/data/services/ai_listening_service.dart';
import 'package:unebb/data/services/ai_question_service.dart';
import 'package:unebb/data/services/word_level_service.dart';
import 'package:unebb/domain/repositories/deck_repository.dart';
import 'package:unebb/domain/repositories/error_pattern_repository.dart';
import 'package:unebb/domain/repositories/listening_repository.dart';
import 'package:unebb/domain/repositories/memory_state_repository.dart';
import 'package:unebb/domain/repositories/review_repository.dart';
import 'package:unebb/domain/repositories/vocabulary_repository.dart';
import 'package:unebb/domain/services/listening_level_service.dart';
import 'package:unebb/domain/services/listening_scoring.dart';
import 'package:unebb/domain/services/listening_word_picker.dart';
import 'package:unebb/domain/services/memory_service.dart';
import 'package:unebb/domain/services/review_queue_builder.dart';

final supabaseClientProvider = Provider<SupabaseClient>(
  (_) => Supabase.instance.client,
);

final vocabularyRepositoryProvider = Provider<VocabularyRepository>((ref) {
  return SupabaseVocabularyRepository(ref.read(supabaseClientProvider));
});

final memoryStateRepositoryProvider = Provider<MemoryStateRepository>((ref) {
  return SupabaseMemoryStateRepository(ref.read(supabaseClientProvider));
});

final reviewRepositoryProvider = Provider<ReviewRepository>((ref) {
  return SupabaseReviewRepository(ref.read(supabaseClientProvider));
});

final memoryServiceProvider = Provider<MemoryService>(
  (_) => const MemoryService(),
);

final reviewQueueBuilderProvider = Provider<ReviewQueueBuilder>(
  (_) => const ReviewQueueBuilder(),
);

final aiExplanationServiceProvider = Provider<AiExplanationService>((ref) {
  return AiExplanationService(ref.read(supabaseClientProvider));
});

final aiEvaluationServiceProvider = Provider<AiEvaluationService>((ref) {
  return AiEvaluationService(ref.read(supabaseClientProvider));
});

final aiQuestionServiceProvider = Provider<AiQuestionService>((ref) {
  return AiQuestionService(ref.read(supabaseClientProvider));
});

final wordLevelServiceProvider = Provider<WordLevelService>((ref) {
  return WordLevelService(ref.read(supabaseClientProvider));
});

final errorPatternRepositoryProvider = Provider<ErrorPatternRepository>((ref) {
  return SupabaseErrorPatternRepository(ref.read(supabaseClientProvider));
});

final deckRepositoryProvider = Provider<DeckRepository>((ref) {
  return SupabaseDeckRepository(ref.read(supabaseClientProvider));
});

final listeningRepositoryProvider = Provider<ListeningRepository>((ref) {
  return SupabaseListeningRepository(ref.read(supabaseClientProvider));
});

final listeningAiServiceProvider = Provider<ListeningAiService>((ref) {
  return ListeningAiService(ref.read(supabaseClientProvider));
});

final listeningLevelServiceProvider = Provider<ListeningLevelService>(
  (_) => const ListeningLevelService(),
);

final listeningScoringProvider = Provider<ListeningScoring>(
  (_) => const ListeningScoring(),
);

final listeningWordPickerProvider = Provider<ListeningWordPicker>(
  (_) => ListeningWordPicker(),
);
