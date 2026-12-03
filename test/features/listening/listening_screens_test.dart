import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:unebb/core/services/cache_service.dart';
import 'package:unebb/data/repositories/providers.dart';
import 'package:unebb/domain/models/deck.dart';
import 'package:unebb/domain/models/listening_enums.dart';
import 'package:unebb/domain/models/listening_profile.dart';
import 'package:unebb/domain/models/vocabulary_item.dart';
import 'package:unebb/domain/services/listening_word_picker.dart';
import 'package:unebb/features/auth/providers/auth_provider.dart';
import 'package:unebb/features/auth/providers/profile_provider.dart';
import 'package:unebb/features/listening/providers/listening_providers.dart';
import 'package:unebb/features/listening/screens/listening_home_screen.dart';
import 'package:unebb/features/listening/screens/listening_session_screen.dart';

import '../../helpers/fakes.dart';
import '../../helpers/listening_fakes.dart';
import '../../helpers/test_app.dart';

/// A Spanish deck with two tagged words unless [decks] / [words] are given.
List<Override> _overrides({
  required FakeListeningRepository repository,
  FakeListeningAiService? ai,
  FakeListeningAudioPlayer? player,
  List<Deck>? decks,
  List<VocabularyItem>? words,
  FakeWordLevelService? levels,
  FakeListeningWordSource? wordSource,
}) =>
    [
      currentUserIdProvider.overrideWithValue(kTestUserId),
      listeningRepositoryProvider.overrideWithValue(repository),
      listeningAiServiceProvider.overrideWithValue(
        ai ?? FakeListeningAiService(),
      ),
      listeningAudioPlayerProvider.overrideWithValue(
        player ?? FakeListeningAudioPlayer(),
      ),
      listeningWordSourceProvider
          .overrideWithValue(wordSource ?? FakeListeningWordSource()),
      deckRepositoryProvider.overrideWithValue(
        FakeDeckRepository(decks ?? [deck('es', language: 'Spanish')]),
      ),
      vocabularyRepositoryProvider.overrideWithValue(FakeVocabularyRepository(
        words ??
            [
              vocab('a', deckId: 'es', language: 'Spanish', cefrBand: 1),
              vocab('b', deckId: 'es', language: 'Spanish', cefrBand: 2),
            ],
      )),
      memoryStateRepositoryProvider
          .overrideWithValue(FakeMemoryStateRepository()),
      wordLevelServiceProvider
          .overrideWithValue(levels ?? FakeWordLevelService()),
      profileProvider.overrideWith((ref) async => const UserProfile(
            id: kTestUserId,
            displayName: 'Tester',
            nativeLanguage: 'Korean',
            learningLanguage: 'Spanish',
          )),
    ];

Finder _chip(String label) => find.widgetWithText(ChoiceChip, label);

/// The "Start listening" button (a FilledButton.icon).
ButtonStyleButton _startButton(WidgetTester tester) =>
    tester.widget<ButtonStyleButton>(find.ancestor(
      of: find.text('Start listening'),
      matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
    ));

/// Lets async work and the 250 ms phase transitions finish (the loading
/// animation repeats forever, so pumpAndSettle cannot be used).
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

void main() {
  group('listening tab', () {
    testWidgets('asks a first-time learner where to start', (tester) async {
      await tester.pumpWidget(await testApp(
        const ListeningHomeScreen(),
        overrides: _overrides(repository: FakeListeningRepository()),
      ));
      await _settle(tester);

      expect(find.text('WHERE SHOULD WE START?'), findsOneWidget);
      expect(find.text('A2 · Elementary'), findsOneWidget);
      expect(find.text('Spanish'), findsWidgets);
      expect(find.text('Travel'), findsOneWidget);
      expect(find.text('5 sentences'), findsOneWidget);
      expect(find.text('Start listening'), findsOneWidget);
    });

    testWidgets('shows the current level of a returning learner',
        (tester) async {
      await tester.pumpWidget(await testApp(
        const ListeningHomeScreen(),
        overrides: _overrides(
          repository: FakeListeningRepository(
            profile: const ListeningProfile(
              language: 'Spanish',
              ability: 4.4,
              displayBand: 4,
              attemptCount: 12,
            ),
          ),
        ),
      ));
      await _settle(tester);

      expect(find.text('B2'), findsOneWidget);
      expect(find.text('Upper intermediate'), findsOneWidget);
      expect(find.textContaining('12 sentences answered'), findsOneWidget);
      expect(find.text('WHERE SHOULD WE START?'), findsNothing);
    });

    testWidgets(
        'offers only the languages of decks with words, the last one '
        'practised first', (tester) async {
      await tester.pumpWidget(await testApp(
        const ListeningHomeScreen(),
        overrides: _overrides(
          repository: FakeListeningRepository()..lastAnswerLanguage = 'es',
          decks: [
            deck('ja', language: 'Japanese'),
            deck('es', language: 'Spanish'),
            deck('en', language: 'English'), // empty
          ],
          words: [
            vocab('a', deckId: 'ja', language: 'Japanese', cefrBand: 1),
            vocab('b', deckId: 'es', language: 'Spanish', cefrBand: 1),
            vocab('c', deckId: 'es', language: 'Spanish', cefrBand: 2),
            vocab('d', language: 'English'), // no deck
          ],
        ),
      ));
      await _settle(tester);

      expect(_chip('Japanese'), findsOneWidget);
      expect(_chip('Spanish'), findsOneWidget);
      expect(find.text('English'), findsNothing);
      expect(tester.widget<ChoiceChip>(_chip('Spanish')).selected, isTrue);

      await tester.tap(_chip('Japanese'));
      await _settle(tester);
      expect(tester.widget<ChoiceChip>(_chip('Japanese')).selected, isTrue);
    });

    testWidgets(
        'says nothing about the words: the start is on whatever their levels',
        (tester) async {
      await tester.pumpWidget(await testApp(
        const ListeningHomeScreen(),
        overrides: _overrides(
          repository: FakeListeningRepository(),
          // Above the first-time A2 start, and one still without a level.
          words: [
            vocab('a', deckId: 'es', language: 'Spanish', cefrBand: 4),
            vocab('b', deckId: 'es', language: 'Spanish', cefrBand: 5),
          ],
          levels: FakeWordLevelService()..error = Exception('offline'),
        ),
      ));
      await _settle(tester);

      expect(find.textContaining('or below'), findsNothing);
      expect(find.textContaining('level of'), findsNothing);
      expect(_startButton(tester).enabled, isTrue);
    });

    testWidgets('one language is shown without a toggle, Auto topic first',
        (tester) async {
      await tester.pumpWidget(await testApp(
        const ListeningHomeScreen(),
        overrides: _overrides(repository: FakeListeningRepository()),
      ));
      await _settle(tester);

      expect(find.text('LANGUAGE'), findsOneWidget);
      expect(find.text('Spanish'), findsOneWidget);
      expect(_chip('Spanish'), findsNothing);
      expect(tester.widget<ChoiceChip>(_chip('Auto')).selected, isTrue);
    });

    testWidgets('without deck words it points to the decks', (tester) async {
      await tester.pumpWidget(await testApp(
        const ListeningHomeScreen(),
        overrides: _overrides(
          repository: FakeListeningRepository(),
          decks: [deck('es', language: 'Spanish')],
          words: [vocab('a', language: 'Spanish')], // not in a deck
        ),
      ));
      await _settle(tester);

      expect(find.text('Listening is built from your decks'), findsOneWidget);
      expect(find.text('Go to decks'), findsOneWidget);
      expect(find.text('Start listening'), findsNothing);
    });

    testWidgets('deck words without a level are sent to be tagged',
        (tester) async {
      final levels = FakeWordLevelService();
      await tester.pumpWidget(await testApp(
        const ListeningHomeScreen(),
        overrides: _overrides(
          repository: FakeListeningRepository(),
          levels: levels,
          words: [
            vocab('a', deckId: 'es', language: 'Spanish'),
            vocab('b', deckId: 'es', language: 'Spanish', cefrBand: 2),
            vocab('c', language: 'Spanish'), // no deck: never used
          ],
        ),
      ));
      await _settle(tester);

      expect(levels.calls, [
        ['a'],
      ]);
    });
  });

  group('session', () {
    testWidgets('listen, answer, see what was caught, finish', (tester) async {
      final repository = FakeListeningRepository();
      final ai = FakeListeningAiService();
      final player = FakeListeningAudioPlayer();
      await tester.pumpWidget(await testApp(
        const ListeningSessionScreen(
          config: ListeningSessionConfig(
            language: 'Spanish',
            topic: 'travel',
            length: 1,
            startBand: CefrBand.b1,
          ),
        ),
        overrides: _overrides(repository: repository, ai: ai, player: player),
      ));
      await _settle(tester);

      // Answering: played once automatically, nothing typed yet.
      expect(find.text('What did you hear?'), findsOneWidget);
      expect(find.text('Played once'), findsOneWidget);
      expect(find.text('1 / 1'), findsOneWidget);
      final check = find.widgetWithText(FilledButton, 'Check');
      expect(tester.widget<FilledButton>(check).onPressed, isNull);

      await tester.enterText(find.byType(TextField), '내일 빵을 사요');
      await tester.pump();
      expect(tester.widget<FilledButton>(check).onPressed, isNotNull);
      await tester.tap(check);
      await _settle(tester);

      // Result: 62 %, the original, the meaning and each unit.
      expect(find.text('You caught part of it'), findsOneWidget);
      expect(find.text('Mañana voy a comprar pan en la panadería.'),
          findsOneWidget);
      // The deck word the sentence was built around is underlined.
      final original = tester
          .widget<Text>(find.text('Mañana voy a comprar pan en la panadería.'));
      final spans = (original.textSpan! as TextSpan).children!;
      final underlined = [
        for (final span in spans.cast<TextSpan>())
          if (span.style?.decoration == TextDecoration.underline) span.text,
      ];
      expect(underlined, ['pan']);
      expect(find.text('내일 빵집에서 빵을 살 거예요.'), findsOneWidget);
      expect(find.text('voy a comprar pan'), findsOneWidget);
      expect(find.text('장소'), findsOneWidget); // unit note
      expect(find.textContaining('panadero'), findsOneWidget); // misheard
      expect(find.text('Names & places'), findsOneWidget);
      expect(repository.recorded, hasLength(1));

      await tester.tap(find.text('See results'));
      await _settle(tester);

      expect(find.text('Session complete!'), findsOneWidget);
      expect(find.textContaining('Level B1'), findsOneWidget);
      expect(find.text('Practice again'), findsOneWidget);
    });

    testWidgets('"I don\'t know" shows the answer without an evaluation',
        (tester) async {
      final ai = FakeListeningAiService();
      await tester.pumpWidget(await testApp(
        const ListeningSessionScreen(
          config: ListeningSessionConfig(
            language: 'Spanish',
            topic: 'travel',
            length: 3,
          ),
        ),
        overrides: _overrides(repository: FakeListeningRepository(), ai: ai),
      ));
      await _settle(tester);

      await tester.tap(find.text("I don't know"));
      await _settle(tester);

      expect(ai.evaluated, isEmpty);
      expect(find.text('Most of it got away'), findsOneWidget);
      expect(find.text('Skipped'), findsOneWidget);
      expect(find.text('Next sentence'), findsOneWidget);
    });

    testWidgets('a generation failure offers a retry', (tester) async {
      final ai = FakeListeningAiService()
        ..generateErrors.add(Exception('AI service error'));
      await tester.pumpWidget(await testApp(
        const ListeningSessionScreen(
          config: ListeningSessionConfig(
            language: 'Spanish',
            topic: 'travel',
            length: 2,
          ),
        ),
        overrides: _overrides(repository: FakeListeningRepository(), ai: ai),
      ));
      await _settle(tester);

      expect(find.text('Retry'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await _settle(tester);
      expect(find.text('What did you hear?'), findsOneWidget);
    });

    testWidgets(
        'while words are still getting their levels it asks to try again',
        (tester) async {
      await tester.pumpWidget(await testApp(
        const ListeningSessionScreen(
          config: ListeningSessionConfig(
            language: 'Spanish',
            topic: 'travel',
            length: 5,
            startBand: CefrBand.a1,
          ),
        ),
        overrides: _overrides(
          repository: FakeListeningRepository(),
          wordSource: FakeListeningWordSource({
            'Spanish': const [
              ListeningWord(vocabularyId: 'c1', word: 'c1', band: CefrBand.c1),
              ListeningWord(vocabularyId: 'new', word: 'new'),
            ],
          }),
        ),
      ));
      await _settle(tester);

      expect(
        find.text('Your Spanish words are still getting their levels. '
            'Try again in a moment.'),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Back'), findsOneWidget);
    });

    testWidgets(
        'without a single word at the level the session says so, '
        'with no retry', (tester) async {
      final ai = FakeListeningAiService();
      await tester.pumpWidget(await testApp(
        const ListeningSessionScreen(
          config: ListeningSessionConfig(
            language: 'Spanish',
            topic: 'travel',
            length: 5,
            startBand: CefrBand.a1,
          ),
        ),
        overrides: _overrides(
          repository: FakeListeningRepository(),
          ai: ai,
          wordSource: FakeListeningWordSource({
            'Spanish': const [
              ListeningWord(vocabularyId: 'c1', word: 'c1', band: CefrBand.c1),
            ],
          }),
        ),
      ));
      await _settle(tester);

      expect(ai.generated, isEmpty);
      expect(
        find.text('None of your Spanish words is at A1 or below yet. '
            'Add easier words to practise at this level.'),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsNothing);
      expect(find.text('Back'), findsOneWidget);
    });
  });

  group('resume', () {
    /// Prefs holding a Spanish travel session left after 2 of 5 sentences.
    Map<String, Object> unfinished({String language = 'Spanish'}) => {
          CacheKeys.owner: kTestUserId,
          CacheKeys.listeningSessionProgress: jsonEncode(
            ListeningSessionProgress(
              language: language,
              topic: 'travel',
              length: 5,
              scores: const [0.5, 1.0],
              ability: 3.6,
              displayBand: 3,
              startAbility: 3.5,
              startDisplayBand: 3,
              savedAt: DateTime.now(),
            ).toJson(),
          ),
        };

    const dailyLife = ListeningSessionScreen(
      config: ListeningSessionConfig(
        language: 'Spanish',
        topic: 'daily life',
        length: 10,
      ),
    );

    testWidgets('offers to continue an unfinished session', (tester) async {
      final ai = FakeListeningAiService();
      await tester.pumpWidget(await testApp(
        dailyLife,
        overrides: _overrides(repository: FakeListeningRepository(), ai: ai),
        prefs: unfinished(),
      ));
      await _settle(tester);

      expect(find.text('Continue where you left off?'), findsOneWidget);
      expect(
        find.text('Last time you answered 2 of 5 sentences on "Travel".'),
        findsOneWidget,
      );
      expect(ai.generated, isEmpty);

      await tester.tap(find.text('Continue'));
      await _settle(tester);

      expect(find.text('3 / 5'), findsOneWidget);
      expect(find.text('What did you hear?'), findsOneWidget);
      expect(ai.generated.first.topic, 'travel');
    });

    testWidgets('starting over drops the unfinished session', (tester) async {
      final ai = FakeListeningAiService();
      await tester.pumpWidget(await testApp(
        dailyLife,
        overrides: _overrides(repository: FakeListeningRepository(), ai: ai),
        prefs: unfinished(),
      ));
      await _settle(tester);

      await tester.tap(find.text('Start New'));
      await _settle(tester);

      expect(find.text('1 / 10'), findsOneWidget);
      expect(ai.generated.first.topic, 'daily life');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(CacheKeys.listeningSessionProgress), isNull);
    });

    testWidgets('a session in another language is not offered', (tester) async {
      await tester.pumpWidget(await testApp(
        dailyLife,
        overrides: _overrides(repository: FakeListeningRepository()),
        prefs: unfinished(language: 'Japanese'),
      ));
      await _settle(tester);

      expect(find.text('Continue where you left off?'), findsNothing);
      expect(find.text('1 / 10'), findsOneWidget);
    });
  });
}
