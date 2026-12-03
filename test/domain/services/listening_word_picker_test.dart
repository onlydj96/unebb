import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:unebb/domain/models/listening_enums.dart';
import 'package:unebb/domain/services/listening_word_picker.dart';

import '../../helpers/fakes.dart';

final _now = DateTime.utc(2026, 12, 3, 12);

ListeningWord _word(
  String id, {
  CefrBand? band,
  int? reviewedDaysAgo,
}) {
  return ListeningWord(
    vocabularyId: id,
    word: id,
    band: band,
    lastReviewedAt: reviewedDaysAgo == null
        ? null
        : _now.subtract(Duration(days: reviewedDaysAgo)),
  );
}

/// Returns the given values from nextDouble, in order.
class _FixedRandom implements math.Random {
  _FixedRandom(this.values);

  final List<double> values;

  @override
  double nextDouble() => values.removeAt(0);

  @override
  int nextInt(int max) => throw UnimplementedError();

  @override
  bool nextBool() => throw UnimplementedError();
}

// The example of docs/LISTENING.md ("Picking the word").
final _appointment =
    _word('appointment', band: CefrBand.a2, reviewedDaysAgo: 1);
final _deadline = _word('deadline', band: CefrBand.b1, reviewedDaysAgo: 5);
final _reserve = _word('reserve', band: CefrBand.a1, reviewedDaysAgo: 21);
final _negotiate = _word('negotiate', band: CefrBand.b2, reviewedDaysAgo: 21);
final _ambiguous = _word('ambiguous', band: CefrBand.c1);
final _untagged = _word('deal', reviewedDaysAgo: 1);
final _all = [
  _appointment,
  _deadline,
  _reserve,
  _negotiate,
  _ambiguous,
  _untagged,
];

void main() {
  final picker = ListeningWordPicker();

  group('languages offered', () {
    test('the languages of decks holding a usable word, in deck-list order',
        () {
      final decks = [
        deck('es', language: 'Spanish'), // only an English word inside
        deck('ja', language: 'ja'), // stored as an ISO code
        deck('en-empty', language: 'English'),
        deck('en', language: 'English'),
        deck('ja2', language: 'Japanese'),
      ];
      final words = [
        vocab('1', deckId: 'es', language: 'English'),
        vocab('2', deckId: 'ja', language: 'Japanese'),
        vocab('3', deckId: 'en', language: 'English'),
        vocab('4', deckId: 'ja2', language: 'Japanese'),
        vocab('5', language: 'French'), // no deck
      ];
      expect(picker.offeredLanguages(decks, words), ['Japanese', 'English']);
    });

    test('no deck with a word offers nothing', () {
      expect(picker.offeredLanguages([deck('d')], [vocab('a')]), isEmpty);
      expect(picker.offeredLanguages(const [], const []), isEmpty);
    });
  });

  group('word pool', () {
    test("words of the language's decks, saved in that language", () {
      final decks = [
        deck('ja', language: 'Japanese'),
        deck('ja-old', language: 'ja'),
        deck('en', language: 'English'),
      ];
      final words = [
        vocab('a', word: ' 友達 ', deckId: 'ja', language: 'Japanese'),
        vocab('b', deckId: 'ja-old', language: 'ja', cefrBand: 2),
        vocab('c', deckId: 'ja', language: 'English'), // another language
        vocab('d', deckId: 'en', language: 'English'),
        vocab('e', language: 'Japanese'), // no deck
      ];
      final reviewed = DateTime.utc(2026, 12, 1);
      final pool = picker.pool(
        language: 'Japanese',
        decks: decks,
        words: words,
        memory: {'b': memory('b', lastReviewedAt: reviewed)},
      );

      expect(pool.map((w) => w.vocabularyId), ['a', 'b']);
      expect(pool.first.word, '友達');
      expect(pool.first.deckId, 'ja');
      expect(pool.first.band, isNull);
      expect(pool.first.lastReviewedAt, isNull);
      expect(pool.last.band, CefrBand.a2);
      expect(pool.last.lastReviewedAt, reviewed);
      expect(
        picker
            .usableWords(language: 'Japanese', decks: decks, words: words)
            .map((w) => w.id),
        ['a', 'b'],
      );
    });
  });

  group('words that may come up', () {
    List<String> eligibleAt(CefrBand level) => [
          for (final word in picker.eligible(_all, level)) word.vocabularyId,
        ];

    test('only words tagged at or below the level', () {
      expect(eligibleAt(CefrBand.a1), ['reserve']);
      expect(eligibleAt(CefrBand.b1), ['appointment', 'deadline', 'reserve']);
      expect(
        eligibleAt(CefrBand.b2),
        ['appointment', 'deadline', 'reserve', 'negotiate'],
      );
    });

    test('a word without a level never comes up, whatever the level', () {
      expect(eligibleAt(CefrBand.c2), isNot(contains('deal')));
      expect(eligibleAt(CefrBand.c2), hasLength(5));
    });
  });

  group('tickets', () {
    double tickets(ListeningWord word, {Set<String>? heard}) =>
        picker.tickets(word, now: _now, recentlyHeard: heard ?? const {});

    test('the documented example', () {
      expect(tickets(_appointment), 2); // reviewed yesterday
      expect(tickets(_deadline, heard: {'deadline'}), 1); // 2 × ½
      expect(tickets(_reserve), 1); // three weeks ago
      expect(tickets(_ambiguous), 0.5); // never reviewed
      expect(tickets(_ambiguous, heard: {'ambiguous'}), 0.25);
    });

    test('a review exactly 7 days ago is still recent', () {
      expect(tickets(_word('x', reviewedDaysAgo: 7)), 2);
      expect(tickets(_word('x', reviewedDaysAgo: 8)), 1);
    });
  });

  group('drawing a word', () {
    // The words that may come up at B1.
    final b1 = picker.eligible(_all, CefrBand.b1);

    ListeningWord? draw(
      List<double> values, {
      List<ListeningWord>? pool,
      List<String> used = const [],
      Set<String> heard = const {},
      Set<String> exclude = const {},
    }) {
      return ListeningWordPicker(random: _FixedRandom(values)).pick(
        pool: pool ?? b1,
        now: _now,
        usedInSession: used,
        recentlyHeard: heard,
        exclude: exclude,
      );
    }

    test('in proportion to the tickets', () {
      // Not heard recently, deadline gets 2 too: 2 · 2 · 1 of 5.
      expect(draw([0.0])?.vocabularyId, 'appointment');
      expect(draw([0.39])?.vocabularyId, 'appointment'); // 1.95
      expect(draw([0.41])?.vocabularyId, 'deadline'); // 2.05
      expect(draw([0.79])?.vocabularyId, 'deadline'); // 3.95
      expect(draw([0.81])?.vocabularyId, 'reserve'); // 4.05
      expect(draw([0.99])?.vocabularyId, 'reserve'); // 4.95
    });

    test('over many draws the odds follow the tickets', () {
      final picker = ListeningWordPicker(random: math.Random(7));
      final counts = <String, int>{};
      const draws = 20000;
      for (var i = 0; i < draws; i++) {
        final word = picker.pick(
          pool: b1,
          now: _now,
          recentlyHeard: {'deadline'},
        )!;
        counts[word.vocabularyId] = (counts[word.vocabularyId] ?? 0) + 1;
      }
      // 2 : 1 : 1 of 4 — appointment half the time.
      expect(counts['appointment']! / draws, closeTo(0.5, 0.02));
      expect(counts['deadline']! / draws, closeTo(0.25, 0.02));
      expect(counts['reserve']! / draws, closeTo(0.25, 0.02));
    });

    test('a word used in this session waits until every word was used', () {
      expect(
        draw([0.0], used: ['appointment', 'deadline'])?.vocabularyId,
        'reserve',
      );
    });

    test('then words repeat in turn, never twice in a row', () {
      final used = ['appointment', 'deadline', 'reserve'];
      // Everything used once: anything but the previous word (reserve),
      // 2 · 2 of 4.
      expect(draw([0.99], used: used)?.vocabularyId, 'deadline');
      // appointment and deadline twice, reserve once: the least used come
      // first, even against appointment's tickets.
      expect(
        draw([0.0], used: [...used, 'appointment', 'deadline'])?.vocabularyId,
        'reserve',
      );
    });

    test('a single word may repeat', () {
      expect(
        draw([0.5], pool: [_deadline], used: ['deadline', 'deadline'])
            ?.vocabularyId,
        'deadline',
      );
    });

    test('an excluded word never comes up', () {
      expect(draw([0.0], exclude: {'appointment'})?.vocabularyId, 'deadline');
      expect(draw([0.0], pool: [_deadline], exclude: {'deadline'}), isNull);
    });

    test('an empty pool draws nothing', () {
      expect(draw([0.0], pool: const []), isNull);
    });
  });
}
