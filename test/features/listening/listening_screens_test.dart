import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:unebb/data/repositories/providers.dart';
import 'package:unebb/domain/models/deck.dart';
import 'package:unebb/domain/models/listening_enums.dart';
import 'package:unebb/domain/models/listening_profile.dart';
import 'package:unebb/domain/models/vocabulary_item.dart';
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
      listeningWordSourceProvider.overrideWithValue(FakeListeningWordSource()),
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
      // A first-time learner starts at A2 unless they pick another band.
      expect(
        find.text(
            'Sentences are built from your 2 words at A2 or below, in 1 deck'),
        findsOneWidget,
      );

      await tester.tap(_chip('Japanese'));
      await _settle(tester);
      expect(tester.widget<ChoiceChip>(_chip('Japanese')).selected, isTrue);
      expect(
        find.text(
            'Sentences are built from your 1 word at A2 or below, in 1 deck'),
        findsOneWidget,
      );
    });

    testWidgets(
        'words above the level do not count; without any, there is no start',
        (tester) async {
      await tester.pumpWidget(await testApp(
        const ListeningHomeScreen(),
        overrides: _overrides(
          repository: FakeListeningRepository(),
          words: [
            vocab('a', deckId: 'es', language: 'Spanish', cefrBand: 4), // B2
            vocab('b', deckId: 'es', language: 'Spanish', cefrBand: 5), // C1
          ],
        ),
      ));
      await _settle(tester);

      expect(
        find.text('None of your Spanish words is at A2 or below yet. '
            'Add easier words to practise at this level.'),
        findsOneWidget,
      );
      expect(_startButton(tester).enabled, isFalse);

      // Starting higher makes the B2 word fit.
      await tester.tap(find.text('B2 · Upper intermediate'));
      await _settle(tester);
      expect(
        find.text(
            'Sentences are built from your 1 word at B2 or below, in 1 deck'),
        findsOneWidget,
      );
      expect(_startButton(tester).enabled, isTrue);
    });

    testWidgets('a returning learner gets the words at their shown level',
        (tester) async {
      await tester.pumpWidget(await testApp(
        const ListeningHomeScreen(),
        overrides: _overrides(
          repository: FakeListeningRepository(
            profile: const ListeningProfile(
              language: 'Spanish',
              ability: 3.4,
              displayBand: 3,
              attemptCount: 8,
            ),
          ),
          words: [
            vocab('a', deckId: 'es', language: 'Spanish', cefrBand: 3),
            vocab('b', deckId: 'es', language: 'Spanish', cefrBand: 4),
          ],
        ),
      ));
      await _settle(tester);

      expect(
        find.text(
            'Sentences are built from your 1 word at B1 or below, in 1 deck'),
        findsOneWidget,
      );
    });

    testWidgets('words whose level is being checked keep the start on',
        (tester) async {
      await tester.pumpWidget(await testApp(
        const ListeningHomeScreen(),
        overrides: _overrides(
          repository: FakeListeningRepository(),
          // The tagging does not finish: both words stay untagged.
          levels: FakeWordLevelService()..error = Exception('offline'),
          words: [
            vocab('a', deckId: 'es', language: 'Spanish'),
            vocab('b', deckId: 'es', language: 'Spanish'),
          ],
        ),
      ));
      await _settle(tester);

      expect(find.text('Checking the level of 2 words…'), findsOneWidget);
      expect(find.textContaining('None of your'), findsNothing);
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
  });
}
