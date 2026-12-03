// Flow tests for ListeningSessionNotifier: the real state machine against
// in-memory fakes (no Supabase, no network, no audio device).

import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:unebb/core/exceptions/app_exceptions.dart';
import 'package:unebb/core/services/cache_service.dart';
import 'package:unebb/data/repositories/providers.dart';
import 'package:unebb/domain/models/listening_enums.dart';
import 'package:unebb/domain/models/listening_profile.dart';
import 'package:unebb/domain/services/listening_word_picker.dart';
import 'package:unebb/features/auth/providers/auth_provider.dart';
import 'package:unebb/features/auth/providers/profile_provider.dart';
import 'package:unebb/features/listening/providers/listening_providers.dart';

import '../../helpers/fakes.dart';
import '../../helpers/listening_fakes.dart';

/// Always draws the first candidate (the pool's order).
class _FirstRandom implements math.Random {
  @override
  double nextDouble() => 0;

  @override
  int nextInt(int max) => 0;

  @override
  bool nextBool() => false;
}

class _Env {
  _Env({
    ListeningProfile? profile,
    List<ListeningErrorType>? recentErrors,
    Map<String, List<ListeningWord>>? pools,
    this.firstWordFirst = false,
  })  : repository = FakeListeningRepository(
          profile: profile,
          recentErrors: recentErrors ?? const [],
        ),
        words = FakeListeningWordSource(pools);

  final FakeListeningRepository repository;
  final FakeListeningWordSource words;
  final ai = FakeListeningAiService();
  final player = FakeListeningAudioPlayer();

  /// Draw words in pool order instead of at random.
  final bool firstWordFirst;
  late final ProviderContainer container;

  List<String?> get requestedWords =>
      [for (final request in ai.generated) request.vocabularyId];

  ListeningSessionNotifier get notifier =>
      container.read(listeningSessionProvider.notifier);
  ListeningSessionState get state => container.read(listeningSessionProvider);
  ListeningSessionProgress? get saved =>
      container.read(cacheServiceProvider).getListeningProgress();

  Future<void> _open() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      currentUserIdProvider.overrideWithValue(kTestUserId),
      listeningRepositoryProvider.overrideWithValue(repository),
      listeningAiServiceProvider.overrideWithValue(ai),
      listeningAudioPlayerProvider.overrideWithValue(player),
      listeningWordSourceProvider.overrideWithValue(words),
      if (firstWordFirst)
        listeningWordPickerProvider
            .overrideWithValue(ListeningWordPicker(random: _FirstRandom())),
      profileProvider.overrideWith((ref) async => const UserProfile(
            id: kTestUserId,
            displayName: 'Tester',
            nativeLanguage: 'Korean',
            learningLanguage: 'Spanish',
          )),
    ]);
    addTearDown(container.dispose);
    // Keep the auto-disposed session alive for the whole test.
    container.listen(listeningSessionProvider, (_, __) {});
  }

  Future<void> start({
    int length = 3,
    CefrBand? startBand = CefrBand.b1,
    String language = 'Spanish',
  }) async {
    await _open();
    await notifier.start(ListeningSessionConfig(
      language: language,
      topic: 'travel',
      length: length,
      startBand: startBand,
    ));
    await pumpEventQueue();
  }

  /// Opens the session again (as after an app restart) from [progress].
  Future<void> resume(ListeningSessionProgress progress) async {
    await _open();
    await notifier.resume(progress);
    await pumpEventQueue();
  }

  /// Answers the current sentence and moves on to the next one.
  Future<void> answerAndNext(String answer) async {
    await notifier.submit(answer);
    await notifier.next();
    await pumpEventQueue();
  }
}

void main() {
  test('a first-time learner starts at the middle of the chosen band',
      () async {
    final env = _Env();
    await env.start(startBand: CefrBand.b1);

    final first = env.ai.generated.first;
    expect(first.difficulty, 3.5);
    expect(first.spec.band, CefrBand.b1);
    expect(first.language, 'Spanish');
    expect(first.nativeLanguage, 'Korean');
    expect(first.topic, 'travel');
    expect(first.focus, isNull);

    expect(env.state.phase, ListeningPhase.answering);
    expect(env.state.item?.itemId, 'item-1');
    expect(env.state.displayBand, 3);
  });

  test('the item plays once by itself and the next one is prepared', () async {
    final env = _Env();
    await env.start();

    expect(env.player.played, [('https://audio.test/item-1.wav', 1.0)]);
    expect(env.state.plays, 1);
    expect(env.state.isPlaying, isFalse);
    // Item 2 is generated while the learner works on item 1.
    expect(env.ai.generated, hasLength(2));
  });

  test('an answer is evaluated, scored, and moves the level', () async {
    final env = _Env();
    await env.start();

    await env.notifier.submit('  내일 빵을 사요  ');
    expect(env.ai.evaluated.single, ('item-1', '내일 빵을 사요'));

    final state = env.state;
    expect(state.phase, ListeningPhase.result);
    // (2 × 1 + 1 × 0.5 + 1 × 0) / 4
    expect(state.score, closeTo(0.625, 1e-9));
    expect(state.unitResults.map((r) => r.verdict), [
      UnitVerdict.full,
      UnitVerdict.partial,
      UnitVerdict.missed,
    ]);
    // Below the expected 75 % on an item at the learner's level.
    expect(state.ability, lessThan(3.5));
    expect(state.lastUpdate?.before, 3.5);
    expect(state.transcriptionAccuracy, isNull);

    await pumpEventQueue();
    final saved = env.repository.recorded.single;
    expect(saved.itemId, 'item-1');
    expect(saved.language, 'Spanish');
    expect(saved.userAnswer, '내일 빵을 사요');
    expect(saved.answerLanguage, AnswerLanguage.native);
    expect(saved.skipped, isFalse);
    expect(saved.plays, 1);
    expect(saved.score, closeTo(0.625, 1e-9));
    expect(saved.errorTypes, [ListeningErrorType.properNoun]);
    expect(saved.misheard.single.heard, 'panadero');
    expect(saved.abilityBefore, 3.5);
    expect(saved.abilityAfter, state.ability);
    expect(saved.itemDifficulty, 3.5);
    expect(saved.displayBand, 3);
  });

  test('an answer in the target language also gets a dictation match',
      () async {
    final env = _Env();
    env.ai.evaluation = env.ai.evaluation.copyWith(
      answerLanguage: AnswerLanguage.target,
    );
    await env.start();
    await env.notifier.submit('manana voy a comprar pan en la panaderia');
    expect(env.state.transcriptionAccuracy, 1.0);
  });

  test('"I don\'t know" scores 0 without an evaluation call', () async {
    final env = _Env();
    await env.start();

    env.notifier.skip();
    await pumpEventQueue();

    expect(env.ai.evaluated, isEmpty);
    expect(env.state.phase, ListeningPhase.result);
    expect(env.state.score, 0.0);
    expect(env.state.skipped, isTrue);
    expect(env.state.ability, lessThan(3.5));
    final saved = env.repository.recorded.single;
    expect(saved.skipped, isTrue);
    expect(saved.userAnswer, '');
    expect(saved.answerLanguage, isNull);
    expect(saved.unitResults.every((r) => r.verdict == UnitVerdict.missed),
        isTrue);
  });

  test('replays and slow playback before answering count as help', () async {
    final env = _Env();
    await env.start();

    await env.notifier.play();
    await env.notifier.play(slow: true);
    expect(env.player.played.last.$2, kListeningSlowRate);
    expect(env.state.plays, 3);
    expect(env.state.slowUsed, isTrue);

    env.notifier.skip();
    await pumpEventQueue();
    final saved = env.repository.recorded.single;
    expect(saved.plays, 3);
    expect(saved.slowUsed, isTrue);
    // B1: two free plays → one extra (−0.15) and slow (−0.30).
    expect(saved.effectiveDifficulty, closeTo(3.05, 1e-9));

    // Listening again on the result screen is not help.
    await env.notifier.play();
    expect(env.state.plays, 3);
  });

  test('a play that fails is not counted and is reported', () async {
    final env = _Env();
    env.player.playError = Exception('no audio device');
    await env.start();

    expect(env.state.audioFailed, isTrue);
    expect(env.state.plays, 0);
    await env.notifier.play();
    expect(env.state.audioFailed, isFalse);
    expect(env.state.plays, 1);
  });

  test('the next item is the prepared one', () async {
    final env = _Env();
    await env.start();
    await env.notifier.submit('answer');
    await env.notifier.next();
    await pumpEventQueue();

    expect(env.state.phase, ListeningPhase.answering);
    expect(env.state.index, 1);
    expect(env.state.item?.itemId, 'item-2');
    expect(env.state.answer, isEmpty);
    expect(env.state.plays, 1);
    // Item 3 is prepared now; nothing was generated twice.
    expect(env.ai.generated, hasLength(3));
  });

  test('a returning learner continues from the stored level', () async {
    final env = _Env(
      profile: ListeningProfile(
        language: 'Spanish',
        ability: 4.2,
        displayBand: 4,
        attemptCount: 2,
        lastAttemptAt: DateTime.utc(2026, 11, 29),
      ),
      recentErrors: const [
        ListeningErrorType.number,
        ListeningErrorType.number,
        ListeningErrorType.tense,
      ],
    );
    await env.start(startBand: CefrBand.a1);

    final first = env.ai.generated.first;
    expect(first.difficulty, 4.2);
    expect(first.spec.band, CefrBand.b2);
    expect(first.spec.sentenceCount, 2);
    // Answers so far: 2 → this item is number 2 of the turn: practise the
    // weakest spot.
    expect(first.focus, ListeningErrorType.number);
    expect(env.ai.generated[1].focus, isNull);
    expect(env.state.displayBand, 4);
  });

  test('the session ends with a summary once the last answer is saved',
      () async {
    final env = _Env();
    await env.start(length: 2);

    await env.notifier.submit('first');
    await env.notifier.next();
    await pumpEventQueue();
    env.notifier.skip();
    expect(env.state.isLast, isTrue);
    await env.notifier.next();
    await pumpEventQueue();

    final state = env.state;
    expect(state.phase, ListeningPhase.complete);
    expect(state.scores, [closeTo(0.625, 1e-9), 0.0]);
    expect(state.averageScore, closeTo(0.3125, 1e-9));
    expect(state.topSessionErrors, [ListeningErrorType.properNoun]);
    expect(state.unsavedCount, 0);
    expect(env.repository.recorded, hasLength(2));
    // A two-item session prepares only the second item.
    expect(env.ai.generated, hasLength(2));
  });

  test('unsaved answers do not stop the session and are counted', () async {
    final env = _Env();
    env.repository.recordError = Exception('offline');
    await env.start(length: 1);

    await env.notifier.submit('answer');
    expect(env.state.phase, ListeningPhase.result);
    await env.notifier.next();
    await pumpEventQueue();

    expect(env.state.phase, ListeningPhase.complete);
    expect(env.state.unsavedCount, 1);
  });

  test('a failed generation can be retried', () async {
    final env = _Env();
    env.ai.generateErrors.add(Exception('AI service error'));
    await env.start();

    expect(env.state.phase, ListeningPhase.error);
    await env.notifier.retry();
    await pumpEventQueue();
    expect(env.state.phase, ListeningPhase.answering);
    expect(env.state.item, isNotNull);
  });

  test('a failed prefetch is generated again when it is needed', () async {
    final env = _Env();
    // Call 2 is the prefetch of the second item.
    env.ai.failGenerateCall[2] = Exception('prefetch failed');
    await env.start();
    expect(env.state.phase, ListeningPhase.answering);

    await env.notifier.submit('answer');
    await env.notifier.next();
    await pumpEventQueue();

    expect(env.state.phase, ListeningPhase.answering);
    expect(env.state.index, 1);
    // Generated again (call 3) instead of failing the session.
    expect(env.state.item?.itemId, 'item-3');
  });

  test('a failed evaluation keeps the answer and can be retried', () async {
    final env = _Env();
    await env.start();
    env.ai.evaluateErrors.add(Exception('timeout'));

    await env.notifier.submit('mi respuesta');
    expect(env.state.phase, ListeningPhase.error);
    expect(env.repository.recorded, isEmpty);

    await env.notifier.retry();
    await pumpEventQueue();
    expect(env.state.phase, ListeningPhase.result);
    expect(env.ai.evaluated.map((e) => e.$2), ['mi respuesta', 'mi respuesta']);
    expect(env.repository.recorded, hasLength(1));
  });

  test('an empty answer is ignored', () async {
    final env = _Env();
    await env.start();
    await env.notifier.submit('   ');
    expect(env.state.phase, ListeningPhase.answering);
    expect(env.ai.evaluated, isEmpty);
  });

  group('deck words', () {
    test('every sentence is built around a deck word of the language',
        () async {
      final env = _Env();
      await env.start();

      expect(env.words.asked, ['Spanish']);
      // The current item and the prepared one: two different words.
      expect(env.requestedWords, hasLength(2));
      expect(env.requestedWords.toSet(), hasLength(2));
      expect(env.requestedWords.every({'w1', 'w2', 'w3'}.contains), isTrue);
      expect(env.state.item?.target?.vocabularyId, env.requestedWords.first);
      // The words heard lately are asked for once, for the language.
      expect(env.repository.recentWordQueries, [('Spanish', 10)]);
    });

    test(
        'a word comes back only after every word was used, never twice '
        'in a row', () async {
      final env = _Env(pools: {'Spanish': spanishWords(2)});
      await env.start(length: 3);
      for (var i = 0; i < 2; i++) {
        env.notifier.skip();
        await env.notifier.next();
        await pumpEventQueue();
      }

      final words = env.requestedWords;
      expect(words, hasLength(3));
      expect(words[1], isNot(words[0]));
      expect(words[2], words[0]);
    });

    test('a word the generator cannot use is replaced once', () async {
      final env = _Env(firstWordFirst: true);
      env.ai.unusableWords.add('w1');
      await env.start();

      expect(env.requestedWords.take(2), ['w1', 'w2']);
      expect(env.state.phase, ListeningPhase.answering);
      expect(env.state.item?.target?.vocabularyId, 'w2');
    });

    test('a second word the generator cannot use shows the error', () async {
      final env = _Env(firstWordFirst: true);
      env.ai.unusableWords.addAll({'w1', 'w2'});
      await env.start();

      expect(env.requestedWords, ['w1', 'w2']);
      expect(env.state.phase, ListeningPhase.error);
      expect(env.state.error, isA<ListeningWordNotUsedException>());
    });

    test('without deck words in the language nothing is generated', () async {
      final env = _Env(pools: {'Japanese': spanishWords()});
      await env.start(language: 'Spanish');

      expect(env.ai.generated, isEmpty);
      expect(env.state.phase, ListeningPhase.error);
      expect(
        env.state.error,
        isA<NoListeningWordsException>()
            .having((e) => e.language, 'language', 'Spanish'),
      );
    });

    test('only words at or below the learner\'s level come up', () async {
      final env = _Env(pools: {
        'Spanish': const [
          ListeningWord(vocabularyId: 'a1', word: 'a1', band: CefrBand.a1),
          ListeningWord(vocabularyId: 'b1', word: 'b1', band: CefrBand.b1),
          ListeningWord(vocabularyId: 'b2', word: 'b2', band: CefrBand.b2),
          ListeningWord(vocabularyId: 'new', word: 'new'), // not tagged yet
        ],
      });
      await env.start(length: 4, startBand: CefrBand.b1);
      for (var i = 0; i < 3; i++) {
        env.notifier.skip();
        await env.notifier.next();
        await pumpEventQueue();
      }

      expect(env.requestedWords, hasLength(4));
      expect(env.requestedWords.toSet(), {'a1', 'b1'});
    });

    test('a returning learner\'s shown level decides, for the whole session',
        () async {
      final env = _Env(
        profile: const ListeningProfile(
          language: 'Spanish',
          ability: 2.5,
          displayBand: 2,
          attemptCount: 20,
        ),
        pools: {
          'Spanish': const [
            ListeningWord(vocabularyId: 'a2', word: 'a2', band: CefrBand.a2),
            ListeningWord(vocabularyId: 'b1', word: 'b1', band: CefrBand.b1),
          ],
        },
      );
      await env.start(length: 2, startBand: null);

      expect(env.requestedWords, ['a2', 'a2']);
    });

    test(
        'without a word at the level nothing is generated, and the level '
        'is named', () async {
      final env = _Env(pools: {
        'Spanish': const [
          ListeningWord(vocabularyId: 'c1', word: 'c1', band: CefrBand.c1),
        ],
      });
      await env.start(startBand: CefrBand.a2);

      expect(env.ai.generated, isEmpty);
      expect(env.state.phase, ListeningPhase.error);
      expect(
        env.state.error,
        isA<NoListeningWordsException>()
            .having((e) => e.language, 'language', 'Spanish')
            .having((e) => e.level, 'level', 'A2')
            .having((e) => e.stillLevelling, 'stillLevelling', isFalse),
      );
    });

    test('words still without a level stop it as worth another try', () async {
      // The words at the level may be among those not tagged yet.
      final env = _Env(pools: {
        'Spanish': const [
          ListeningWord(vocabularyId: 'c1', word: 'c1', band: CefrBand.c1),
          ListeningWord(vocabularyId: 'new', word: 'new'),
        ],
      });
      await env.start(startBand: CefrBand.a2);

      expect(env.ai.generated, isEmpty);
      expect(
        env.state.error,
        isA<NoListeningWordsException>()
            .having((e) => e.stillLevelling, 'stillLevelling', isTrue),
      );
    });

    test('a failed read of the recent words does not stop the session',
        () async {
      final env = _Env();
      env.repository.recentWordsError = Exception('offline');
      await env.start();

      expect(env.state.phase, ListeningPhase.answering);
      expect(env.state.item?.target, isNotNull);
    });
  });

  group('resume', () {
    test('a resumed session goes on with the deck words not heard yet',
        () async {
      // Words in pool order: w1 for the first sentence, w2 prepared next.
      final first = _Env(firstWordFirst: true);
      await first.start(length: 3);
      await first.notifier.submit('first');
      await pumpEventQueue();

      final progress = first.saved!;
      // Only the sentence that was heard counts, not the prepared one.
      expect(progress.sessionWords, ['w1']);

      final second = _Env(firstWordFirst: true);
      await second.resume(progress);
      expect(second.state.phase, ListeningPhase.answering);
      expect(second.requestedWords.first, 'w2');
    });

    test('a resumed session keeps the level it started at for its words',
        () async {
      final first = _Env();
      await first.start(length: 3, startBand: CefrBand.b1);
      await first.notifier.submit('first');
      await pumpEventQueue();

      // Only a C1 word now: above the B1 the session started at.
      final second = _Env(pools: {
        'Spanish': const [
          ListeningWord(vocabularyId: 'c1', word: 'c1', band: CefrBand.c1),
        ],
      });
      await second.resume(first.saved!);
      expect(second.ai.generated, isEmpty);
      expect(
        second.state.error,
        isA<NoListeningWordsException>().having((e) => e.level, 'level', 'B1'),
      );
    });

    test('nothing is saved before the first answer', () async {
      final env = _Env();
      await env.start();

      await env.notifier.saveProgress(); // app paused
      expect(env.saved, isNull);
    });

    test('each answer saves the place; resuming goes on with the next sentence',
        () async {
      final env = _Env();
      await env.start(length: 3);
      await env.notifier.submit('first');
      await pumpEventQueue();

      final progress = env.saved!;
      expect(progress.language, 'Spanish');
      expect(progress.topic, 'travel');
      expect(progress.completedCount, 1);
      expect(progress.remainingCount, 2);
      expect(progress.ability, env.state.ability);
      expect(progress.startAbility, 3.5);
      expect(progress.sessionErrors, [ListeningErrorType.properNoun]);
      // Answered: the next sentence is a new one.
      expect(progress.item, isNull);

      final next = _Env();
      await next.resume(progress);

      final state = next.state;
      expect(state.phase, ListeningPhase.answering);
      expect(state.index, 1);
      expect(state.length, 3);
      expect(state.scores, progress.scores);
      // The level goes on from the last answer; the summary compares with
      // where the session started.
      expect(state.ability, progress.ability);
      expect(state.startAbility, 3.5);
      expect(next.ai.generated.first.topic, 'travel');
      expect(next.ai.generated.first.nativeLanguage, 'Korean');

      // Finish: the summary covers the whole session, the place is cleared.
      await next.answerAndNext('second');
      next.notifier.skip();
      await next.notifier.next();
      await pumpEventQueue();
      expect(next.state.phase, ListeningPhase.complete);
      expect(next.state.scores, hasLength(3));
      expect(next.state.sessionErrors, hasLength(2));
      expect(next.saved, isNull);
    });

    test('a sentence left unanswered is asked again with renewed audio',
        () async {
      final env = _Env();
      await env.start(length: 3);
      await env.answerAndNext('first');
      expect(env.state.item?.itemId, 'item-2');
      await env.notifier.play(); // heard twice before leaving

      await env.notifier.saveProgress(); // app paused
      final progress = env.saved!;
      expect(progress.completedCount, 1);
      expect(progress.item?.itemId, 'item-2');

      final next = _Env();
      await next.resume(progress);

      expect(next.state.phase, ListeningPhase.answering);
      expect(next.state.index, 1);
      expect(next.state.item?.itemId, 'item-2');
      expect(next.repository.signed, ['user-1/item-2.wav']);
      expect(next.player.played.single.$1,
          'https://audio.test/signed/user-1/item-2.wav');
      // Plays start over after the break.
      expect(next.state.plays, 1);
      // Only the sentence after it was generated.
      expect(next.ai.generated, hasLength(1));
    });

    test('the old audio URL is kept when it cannot be renewed', () async {
      final env = _Env();
      await env.start(length: 3);
      await env.answerAndNext('first');
      await env.notifier.saveProgress();

      final next = _Env()..repository.signError = Exception('offline');
      await next.resume(env.saved!);

      expect(next.state.item?.audioUrl, 'https://audio.test/item-2.wav');
      expect(next.state.phase, ListeningPhase.answering);
    });

    test('an answer checked after the app was left still moves the place on',
        () async {
      final env = _Env();
      await env.start(length: 3);
      await env.answerAndNext('first');

      final submitting = env.notifier.submit('second');
      expect(env.state.phase, ListeningPhase.evaluating);
      await env.notifier.saveProgress(); // paused while checking
      await submitting;
      await pumpEventQueue();

      final progress = env.saved!;
      expect(progress.completedCount, 2);
      expect(progress.item, isNull);
    });

    test('saved progress is offered only in the same language', () async {
      final env = _Env();
      await env.start(length: 3);
      await env.notifier.submit('first');
      await pumpEventQueue();

      expect(env.notifier.savedProgress('es'), isNotNull);
      expect(env.notifier.savedProgress('Japanese'), isNull);

      await env.notifier.clearProgress();
      expect(env.notifier.savedProgress('Spanish'), isNull);
    });
  });
}
