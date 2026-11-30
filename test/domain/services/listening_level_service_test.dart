import 'package:flutter_test/flutter_test.dart';
import 'package:unebb/domain/models/listening_enums.dart';
import 'package:unebb/domain/services/listening_level_service.dart';

const _sut = ListeningLevelService();

final _now = DateTime.utc(2026, 11, 30, 12);

/// One graded answer on an item at the learner's own level (d = θ), with no
/// help used unless given.
AbilityUpdate _answer({
  required double ability,
  required double score,
  int answers = 0,
  int? displayBand,
  DateTime? lastAnswerAt,
  double? difficulty,
  int plays = 1,
  bool slowUsed = false,
}) {
  return _sut.update(
    ability: ability,
    displayBand: displayBand ?? _sut.bandOf(ability).level,
    answers: answers,
    lastAnswerAt: lastAnswerAt,
    now: _now,
    difficulty: difficulty ?? ability,
    plays: plays,
    slowUsed: slowUsed,
    score: score,
  );
}

void main() {
  group('scale', () {
    test('a first-time learner starts in the middle of the chosen band', () {
      expect(_sut.initialAbility(CefrBand.a1), 1.5);
      expect(_sut.initialAbility(CefrBand.b1), 3.5);
      expect(_sut.initialAbility(CefrBand.c2), 6.5);
    });

    test('bands cover one unit of the scale, clamped at both ends', () {
      expect(_sut.bandOf(1.0), CefrBand.a1);
      expect(_sut.bandOf(1.99), CefrBand.a1);
      expect(_sut.bandOf(2.0), CefrBand.a2);
      expect(_sut.bandOf(3.42), CefrBand.b1);
      expect(_sut.bandOf(6.99), CefrBand.c2);
      expect(_sut.bandOf(0.2), CefrBand.a1);
      expect(_sut.bandOf(9.0), CefrBand.c2);
    });

    test('the next item is generated at the learner\'s ability', () {
      expect(_sut.targetDifficulty(3.42), 3.42);
      expect(_sut.targetDifficulty(0.5), ListeningLevelService.minAbility);
      expect(_sut.targetDifficulty(8.0), ListeningLevelService.maxAbility);
    });
  });

  group('expected score', () {
    test('is 75 % on an item at the learner\'s own level', () {
      expect(_sut.expectedScore(3.5, 3.5), closeTo(0.75, 1e-9));
    });

    test('rises with ability and falls with difficulty', () {
      expect(_sut.expectedScore(4.5, 3.5), greaterThan(0.9));
      expect(_sut.expectedScore(2.5, 3.5), lessThan(0.5));
      expect(
        _sut.expectedScore(3.0, 3.5),
        lessThan(_sut.expectedScore(3.2, 3.5)),
      );
    });
  });

  group('ability update', () {
    test('a correct answer raises the ability', () {
      final result = _answer(ability: 3.5, score: 1.0);
      expect(result.after, greaterThan(3.5));
      // K = 0.5 for a new learner, E = 0.75: +0.125.
      expect(result.after, closeTo(3.625, 1e-9));
    });

    test('an incorrect answer lowers the ability', () {
      final result = _answer(ability: 3.5, score: 0.0);
      expect(result.after, closeTo(3.5 - 0.5 * 0.75, 1e-9));
    });

    test('a partial answer at the expected level leaves the ability', () {
      expect(_answer(ability: 3.5, score: 0.75).after, closeTo(3.5, 1e-9));
    });

    test('repeated correct answers keep raising it, by smaller steps', () {
      var ability = 3.5;
      final steps = <double>[];
      for (var answers = 0; answers < 20; answers++) {
        final next = _answer(
          ability: ability,
          score: 1.0,
          answers: answers,
          lastAnswerAt: _now.subtract(const Duration(days: 1)),
        ).after;
        steps.add(next - ability);
        ability = next;
      }
      expect(ability, greaterThan(4.5));
      for (var i = 1; i < steps.length; i++) {
        expect(steps[i], lessThan(steps[i - 1]));
      }
    });

    test('a wrong start band is corrected within about ten answers', () {
      // Picked B2 but understands nothing at that level.
      var ability = _sut.initialAbility(CefrBand.b2);
      for (var answers = 0; answers < 10; answers++) {
        ability = _answer(ability: ability, score: 0.0, answers: answers).after;
      }
      expect(_sut.bandOf(ability).level, lessThanOrEqualTo(2));
    });

    test('a new learner moves more than an established one', () {
      final fresh = _answer(ability: 3.5, score: 1.0, answers: 0);
      final settled = _answer(ability: 3.5, score: 1.0, answers: 40);
      expect(fresh.after - 3.5, greaterThan(settled.after - 3.5));
    });

    test('step size starts at 0.5 and settles towards 0.15', () {
      expect(_sut.kFactor(answers: 0), closeTo(0.5, 1e-9));
      expect(_sut.kFactor(answers: 10), closeTo(0.2788, 1e-3));
      expect(_sut.kFactor(answers: 30), closeTo(0.1674, 1e-3));
      expect(_sut.kFactor(answers: 500), closeTo(0.15, 1e-6));
    });

    test('after a long break the step size grows again', () {
      expect(
        _sut.kFactor(answers: 100, sinceLastAnswer: const Duration(days: 29)),
        lessThan(0.2),
      );
      expect(
        _sut.kFactor(answers: 100, sinceLastAnswer: const Duration(days: 45)),
        0.30,
      );
      final returning = _answer(
        ability: 3.5,
        score: 0.0,
        answers: 100,
        lastAnswerAt: _now.subtract(const Duration(days: 60)),
      );
      expect(returning.after, closeTo(3.5 - 0.30 * 0.75, 1e-9));
    });

    test('stays within the scale at both ends', () {
      expect(_answer(ability: 6.99, score: 1.0).after, 6.99);
      expect(_answer(ability: 1.0, score: 0.0).after, 1.0);
    });

    test('out-of-range scores are clamped', () {
      expect(
        _answer(ability: 3.5, score: 1.7).after,
        _answer(ability: 3.5, score: 1.0).after,
      );
    });
  });

  group('help used', () {
    test('plays up to the free count do not change the difficulty', () {
      // B1: two free plays.
      expect(
        _sut.effectiveDifficulty(difficulty: 3.5, plays: 2, slowUsed: false),
        3.5,
      );
    });

    test('extra replays and slow playback make the item count as easier', () {
      expect(
        _sut.effectiveDifficulty(difficulty: 3.5, plays: 3, slowUsed: false),
        closeTo(3.35, 1e-9),
      );
      expect(
        _sut.effectiveDifficulty(difficulty: 3.5, plays: 2, slowUsed: true),
        closeTo(3.2, 1e-9),
      );
    });

    test('the replay discount is capped and never goes below the scale', () {
      expect(
        _sut.effectiveDifficulty(difficulty: 3.5, plays: 20, slowUsed: false),
        closeTo(3.05, 1e-9),
      );
      expect(
        _sut.effectiveDifficulty(difficulty: 1.2, plays: 20, slowUsed: true),
        1.0,
      );
    });

    test('lower bands get more free plays', () {
      expect(_sut.freePlays(CefrBand.a1), 3);
      expect(_sut.freePlays(CefrBand.b2), 2);
      expect(_sut.freePlays(CefrBand.c2), 1);
    });

    test('a perfect answer with help earns less than one without', () {
      final unaided = _answer(ability: 3.5, score: 1.0, plays: 1);
      final helped =
          _answer(ability: 3.5, score: 1.0, plays: 6, slowUsed: true);
      expect(helped.after, lessThan(unaided.after));
      expect(helped.effectiveDifficulty, lessThan(3.5));
    });
  });

  group('level shown', () {
    test('moves up only 0.15 past the boundary', () {
      expect(_sut.nextDisplayBand(3, 4.10), 3);
      expect(_sut.nextDisplayBand(3, 4.16), 4);
    });

    test('moves down only 0.15 below the boundary', () {
      expect(_sut.nextDisplayBand(4, 3.90), 4);
      expect(_sut.nextDisplayBand(4, 3.84), 3);
    });

    test('jumps several bands when the ability moved far', () {
      expect(_sut.nextDisplayBand(1, 4.5), 4);
      expect(_sut.nextDisplayBand(5, 2.2), 2);
    });

    test('an update reports a level change', () {
      // Just past B2 but still shown as B1: one more good answer (+0.125)
      // takes it 0.15 past the boundary.
      final up = _answer(ability: 4.05, displayBand: 3, score: 1.0);
      expect(up.after, greaterThan(4.15));
      expect(up.leveledUp, isTrue);
      expect(up.displayBand, 4);
      // One answer from just below the boundary is not enough.
      final almost = _answer(ability: 3.99, displayBand: 3, score: 1.0);
      expect(almost.leveledUp, isFalse);
      final same = _answer(ability: 3.5, displayBand: 3, score: 1.0);
      expect(same.leveledUp || same.leveledDown, isFalse);
    });
  });

  group('spec', () {
    test('A1 at the start: one short sentence, spoken slowly', () {
      final spec = _sut.specFor(1.0, 'English');
      expect(spec.band, CefrBand.a1);
      expect(spec.sentenceCount, 1);
      expect(spec.lengthUnit, LengthUnit.words);
      expect((spec.minLength, spec.maxLength), (4, 7));
      expect(spec.pace, ListeningPace.slow);
    });

    test('lengths interpolate towards the next band', () {
      final spec = _sut.specFor(3.5, 'Spanish');
      expect(spec.band, CefrBand.b1);
      // 9→14 and 14→20, halfway.
      expect((spec.minLength, spec.maxLength), (12, 17));
      expect(spec.pace, ListeningPace.natural);
    });

    test('from B2 on there are two sentences', () {
      expect(_sut.specFor(3.99, 'English').sentenceCount, 1);
      expect(_sut.specFor(4.0, 'English').sentenceCount, 2);
    });

    test('C2 keeps the top range and a fast pace', () {
      final spec = _sut.specFor(6.99, 'English');
      expect(spec.band, CefrBand.c2);
      expect((spec.minLength, spec.maxLength), (22, 30));
      expect(spec.pace, ListeningPace.fast);
    });

    test('pace follows the difficulty; fast speech only at C2', () {
      expect(_sut.paceFor(2.49), ListeningPace.slow);
      expect(_sut.paceFor(2.5), ListeningPace.moderate);
      expect(_sut.paceFor(3.5), ListeningPace.natural);
      expect(_sut.paceFor(5.99), ListeningPace.natural);
      expect(_sut.paceFor(6.0), ListeningPace.fast);
    });

    test('Japanese and Chinese are measured in characters', () {
      final ja = _sut.specFor(3.0, 'Japanese');
      expect(ja.lengthUnit, LengthUnit.characters);
      expect((ja.minLength, ja.maxLength), (18, 28));
      final zh = _sut.specFor(3.0, 'zh');
      expect(zh.lengthUnit, LengthUnit.characters);
      expect((zh.minLength, zh.maxLength), (14, 21));
      expect(_sut.specFor(3.0, 'Korean').lengthUnit, LengthUnit.words);
    });

    test('length never shrinks as the difficulty rises', () {
      var previous = _sut.specFor(1.0, 'English');
      for (var d = 1.1; d < 7.0; d += 0.1) {
        final spec = _sut.specFor(d, 'English');
        expect(spec.minLength, greaterThanOrEqualTo(previous.minLength));
        expect(spec.maxLength, greaterThanOrEqualTo(previous.maxLength));
        expect(spec.maxLength, greaterThan(spec.minLength));
        previous = spec;
      }
    });
  });

  group('weak spots', () {
    test('are the two most frequent focusable types seen twice', () {
      final weak = _sut.weakSpots([
        ListeningErrorType.number,
        ListeningErrorType.tense,
        ListeningErrorType.number,
        ListeningErrorType.unknownWord, // not focusable
        ListeningErrorType.unknownWord,
        ListeningErrorType.unknownWord,
        ListeningErrorType.tense,
        ListeningErrorType.number,
        ListeningErrorType.negation, // only once
      ]);
      expect(weak, [ListeningErrorType.number, ListeningErrorType.tense]);
    });

    test('ties keep the list order of the types', () {
      final weak = _sut.weakSpots([
        ListeningErrorType.intent,
        ListeningErrorType.negation,
        ListeningErrorType.intent,
        ListeningErrorType.negation,
      ]);
      expect(weak, [ListeningErrorType.negation, ListeningErrorType.intent]);
    });

    test('none without repeated errors', () {
      expect(_sut.weakSpots(const []), isEmpty);
      expect(_sut.weakSpots([ListeningErrorType.tense]), isEmpty);
    });

    test('every third item practises one, in turn', () {
      const weak = [ListeningErrorType.number, ListeningErrorType.tense];
      expect(_sut.focusFor(0, weak), isNull);
      expect(_sut.focusFor(1, weak), isNull);
      expect(_sut.focusFor(2, weak), ListeningErrorType.number);
      expect(_sut.focusFor(3, weak), isNull);
      expect(_sut.focusFor(5, weak), ListeningErrorType.tense);
      expect(_sut.focusFor(8, weak), ListeningErrorType.number);
      expect(_sut.focusFor(2, const []), isNull);
    });
  });
}
