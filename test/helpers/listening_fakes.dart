// In-memory fakes for the listening feature (no Supabase, no audio device).

import 'dart:async';

import 'package:unebb/data/services/ai_listening_service.dart';
import 'package:unebb/data/services/listening_audio_player.dart';
import 'package:unebb/domain/models/listening_attempt.dart';
import 'package:unebb/domain/models/listening_enums.dart';
import 'package:unebb/domain/models/listening_evaluation.dart';
import 'package:unebb/domain/models/listening_item.dart';
import 'package:unebb/domain/models/listening_profile.dart';
import 'package:unebb/domain/models/listening_spec.dart';
import 'package:unebb/domain/repositories/listening_repository.dart';

/// Three units: u1 core, u2 and u3 detail.
ListeningItem listeningItem(
  String id, {
  double difficulty = 3.5,
  String language = 'Spanish',
  int audioDurationMs = 3000,
}) {
  return ListeningItem(
    itemId: id,
    language: language,
    topic: 'travel',
    difficulty: difficulty,
    text: 'Mañana voy a comprar pan en la panadería.',
    displayText: 'Mañana voy a comprar pan en la panadería.',
    translation: '내일 빵집에서 빵을 살 거예요.',
    units: const [
      ListeningUnit(
        id: 'u1',
        source: 'voy a comprar pan',
        meaning: '빵을 살 거예요',
        importance: UnitImportance.core,
      ),
      ListeningUnit(id: 'u2', source: 'Mañana', meaning: '내일'),
      ListeningUnit(id: 'u3', source: 'en la panadería', meaning: '빵집에서'),
    ],
    audioUrl: 'https://audio.test/$id.wav',
    audioPath: 'user-1/$id.wav',
    audioDurationMs: audioDurationMs,
  );
}

class GenerateRequest {
  GenerateRequest({
    required this.language,
    required this.nativeLanguage,
    required this.topic,
    required this.difficulty,
    required this.spec,
    required this.focus,
  });

  final String language;
  final String nativeLanguage;
  final String topic;
  final double difficulty;
  final ListeningSpec spec;
  final ListeningErrorType? focus;
}

class FakeListeningAiService implements ListeningAiService {
  final List<GenerateRequest> generated = [];
  final List<(String itemId, String answer)> evaluated = [];

  /// Failures for the next generate / evaluate calls (consumed in order).
  final List<Object> generateErrors = [];
  final List<Object> evaluateErrors = [];

  /// Failures of specific generate calls, by 1-based call number.
  final Map<int, Object> failGenerateCall = {};

  ListeningEvaluation evaluation = const ListeningEvaluation(
    answerLanguage: AnswerLanguage.native,
    units: [
      UnitResult(id: 'u1', verdict: UnitVerdict.full),
      UnitResult(id: 'u2', verdict: UnitVerdict.partial, note: '시간 표현'),
      UnitResult(id: 'u3', verdict: UnitVerdict.missed, note: '장소'),
    ],
    errorTypes: [ListeningErrorType.properNoun],
    misheard: [MisheardPhrase(expected: 'panadería', heard: 'panadero')],
    feedback: '핵심은 잘 들었어요.',
  );

  @override
  Future<ListeningItem> generateItem({
    required String language,
    required String nativeLanguage,
    required String topic,
    required double difficulty,
    required ListeningSpec spec,
    ListeningErrorType? focus,
  }) async {
    generated.add(GenerateRequest(
      language: language,
      nativeLanguage: nativeLanguage,
      topic: topic,
      difficulty: difficulty,
      spec: spec,
      focus: focus,
    ));
    final callError = failGenerateCall.remove(generated.length);
    if (callError != null) throw callError;
    if (generateErrors.isNotEmpty) throw generateErrors.removeAt(0);
    return listeningItem(
      'item-${generated.length}',
      difficulty: difficulty,
      language: language,
    );
  }

  @override
  Future<ListeningEvaluation> evaluate({
    required String itemId,
    required String userAnswer,
  }) async {
    evaluated.add((itemId, userAnswer));
    if (evaluateErrors.isNotEmpty) throw evaluateErrors.removeAt(0);
    return evaluation;
  }
}

class FakeListeningRepository implements ListeningRepository {
  FakeListeningRepository({this.profile, this.recentErrors = const []});

  ListeningProfile? profile;
  List<ListeningErrorType> recentErrors;
  final List<ListeningAttempt> recorded = [];

  /// When set, every save throws this.
  Object? recordError;

  @override
  Future<ListeningProfile?> getProfile(String language) async => profile;

  @override
  Future<List<ListeningErrorType>> recentErrorTypes(
    String language, {
    int limit = 30,
  }) async =>
      recentErrors;

  @override
  Future<void> recordAttempt(ListeningAttempt attempt) async {
    final error = recordError;
    if (error != null) throw error;
    recorded.add(attempt);
  }

  final List<String> signed = [];

  /// When set, every signing throws this.
  Object? signError;

  @override
  Future<String> signAudioUrl(String audioPath) async {
    final error = signError;
    if (error != null) throw error;
    signed.add(audioPath);
    return 'https://audio.test/signed/$audioPath';
  }
}

class FakeListeningAudioPlayer implements ListeningAudioPlayer {
  final List<(String url, double rate)> played = [];
  int stops = 0;

  /// When set, the next play throws this.
  Object? playError;

  @override
  Future<void> load(String url) async {}

  @override
  Future<void> play(String url, {double rate = 1.0}) async {
    final error = playError;
    playError = null;
    if (error != null) throw error;
    played.add((url, rate));
  }

  @override
  Future<void> stop() async => stops++;

  @override
  Future<void> dispose() async {}
}
