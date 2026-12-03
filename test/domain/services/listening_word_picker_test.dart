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
final _negotiate = _word('negotiate', band: CefrBand.b2, reviewedDaysAgo: 21);
final _ambiguous = _word('ambiguous', band: CefrBand.c1);
final _example = [_appointment, _deadline, _negotiate, _ambiguous];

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
      final reviewed = DateTime.utc(2026, 12, 1);
      final pool = picker.pool(
        language: 'Japanese',
        decks: decks,
        words: [
          vocab('a', word: ' 友達 ', deckId: 'ja', language: 'Japanese'),
          vocab('b', deckId: 'ja-old', language: 'ja', cefrBand: 2),
          vocab('c', deckId: 'ja', language: 'English'), // another language
          vocab('d', deckId: 'en', language: 'English'),
          vocab('e', language: 'Japanese'), // no deck
        ],
        memory: {'b': memory('b', lastReviewedAt: reviewed)},
      );

      expect(pool.map((w) => w.vocabularyId), ['a', 'b']);
      expect(pool.first.word, '友達');
      expect(pool.first.band, isNull);
      expect(pool.first.lastReviewedAt, isNull);
      expect(pool.last.band, CefrBand.a2);
      expect(pool.last.lastReviewedAt, reviewed);
    });
  });

  group('tickets', () {
    double tickets(ListeningWord word, CefrBand band, {Set<String>? heard}) =>
        picker.tickets(word,
            itemBand: band, now: _now, recentlyHeard: heard ?? const {});

    test('the documented example at band B1', () {
      expect(tickets(_appointment, CefrBand.b1), 6);
      expect(tickets(_deadline, CefrBand.b1, heard: {'deadline'}), 3);
      expect(tickets(_negotiate, CefrBand.b1), 2);
      expect(tickets(_ambiguous, CefrBand.b1), 0.5);
    });

    test('harder words get more tickets as the level rises', () {
      expect(tickets(_negotiate, CefrBand.b2), 3);
      expect(tickets(_ambiguous, CefrBand.b2), 1);
      expect(tickets(_ambiguous, CefrBand.c1), 1.5);
    });

    test('an untagged word counts as one band above the item', () {
      final untagged = _word('x', reviewedDaysAgo: 2);
      expect(tickets(untagged, CefrBand.a1), 4); // 2 × 2
      expect(tickets(untagged, CefrBand.c2), 4);
    });

    test('a review exactly 7 days ago is still recent', () {
      expect(
          tickets(
              _word('x', band: CefrBand.a1, reviewedDaysAgo: 7), CefrBand.a1),
          6);
      expect(
          tickets(
              _word('x', band: CefrBand.a1, reviewedDaysAgo: 8), CefrBand.a1),
          3);
    });
  });

  group('drawing a word', () {
    ListeningWord? draw(
      List<double> values, {
      List<ListeningWord>? pool,
      List<String> used = const [],
      Set<String> heard = const {},
      Set<String> exclude = const {},
    }) {
      return ListeningWordPicker(random: _FixedRandom(values)).pick(
        pool: pool ?? _example,
        itemBand: CefrBand.b1,
        now: _now,
        usedInSession: used,
        recentlyHeard: heard,
        exclude: exclude,
      );
    }

    test('in proportion to the tickets', () {
      // Not heard recently, deadline gets 6 too: 6 · 6 · 2 · 0.5 of 14.5.
      expect(draw([0.0])?.vocabularyId, 'appointment');
      expect(draw([0.41])?.vocabularyId, 'appointment'); // 5.9
      expect(draw([0.42])?.vocabularyId, 'deadline'); // 6.1
      expect(draw([0.82])?.vocabularyId, 'deadline'); // 11.9
      expect(draw([0.84])?.vocabularyId, 'negotiate'); // 12.2
      expect(draw([0.99])?.vocabularyId, 'ambiguous'); // 14.4
    });

    test('over many draws the odds follow the tickets', () {
      final picker = ListeningWordPicker(random: math.Random(7));
      final counts = <String, int>{};
      const draws = 20000;
      for (var i = 0; i < draws; i++) {
        final word = picker.pick(
          pool: _example,
          itemBand: CefrBand.b1,
          now: _now,
          recentlyHeard: {'deadline'},
        )!;
        counts[word.vocabularyId] = (counts[word.vocabularyId] ?? 0) + 1;
      }
      // 6 : 3 : 2 : 0.5 of 11.5 — appointment about half the time.
      expect(counts['appointment']! / draws, closeTo(6 / 11.5, 0.02));
      expect(counts['deadline']! / draws, closeTo(3 / 11.5, 0.02));
      expect(counts['negotiate']! / draws, closeTo(2 / 11.5, 0.02));
      expect(counts['ambiguous']! / draws, closeTo(0.5 / 11.5, 0.01));
    });

    test('a word used in this session waits until every word was used', () {
      expect(
        draw([0.0], used: ['appointment', 'deadline'])?.vocabularyId,
        'negotiate',
      );
      expect(
        draw([0.99], used: ['appointment', 'deadline', 'negotiate'])
            ?.vocabularyId,
        'ambiguous',
      );
    });

    test('then words repeat in turn, never twice in a row', () {
      final used = ['appointment', 'deadline', 'negotiate', 'ambiguous'];
      // Everything used once: anything but the previous word (ambiguous),
      // 6 · 6 · 2 of 14.
      expect(draw([0.99], used: used)?.vocabularyId, 'negotiate');
      // appointment and deadline twice, the others once: the least used
      // come first, even against appointment's many tickets.
      expect(
        draw([0.0], used: [...used, 'appointment', 'deadline'])?.vocabularyId,
        'negotiate',
      );
    });

    test('a single word may repeat', () {
      final only = [_deadline];
      expect(
        draw([0.5], pool: only, used: ['deadline', 'deadline'])?.vocabularyId,
        'deadline',
      );
    });

    test('an excluded word never comes up', () {
      expect(
        draw([0.0], exclude: {'appointment'})?.vocabularyId,
        'deadline',
      );
      expect(draw([0.0], pool: [_deadline], exclude: {'deadline'}), isNull);
    });

    test('an empty pool draws nothing', () {
      expect(draw([0.0], pool: const []), isNull);
    });
  });
}
