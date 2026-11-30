import 'package:flutter_test/flutter_test.dart';
import 'package:unebb/domain/models/listening_enums.dart';
import 'package:unebb/domain/models/listening_evaluation.dart';
import 'package:unebb/domain/models/listening_item.dart';
import 'package:unebb/domain/services/listening_scoring.dart';

const _sut = ListeningScoring();

const _units = [
  ListeningUnit(
      id: 'u1', source: 'my phone died', importance: UnitImportance.core),
  ListeningUnit(id: 'u2', source: 'on the way'),
  ListeningUnit(id: 'u3', source: 'to the station'),
];

UnitResult _r(String id, UnitVerdict verdict) =>
    UnitResult(id: id, verdict: verdict);

void main() {
  group('score', () {
    test('everything caught is 1, nothing caught is 0', () {
      expect(
        _sut.score(_units, [
          _r('u1', UnitVerdict.full),
          _r('u2', UnitVerdict.full),
          _r('u3', UnitVerdict.full),
        ]),
        1.0,
      );
      expect(_sut.score(_units, _sut.allMissed(_units)), 0.0);
    });

    test('core units weigh twice as much, partial counts half', () {
      // (2 × 0.5 + 1 × 1 + 1 × 0) / 4
      final score = _sut.score(_units, [
        _r('u1', UnitVerdict.partial),
        _r('u2', UnitVerdict.full),
        _r('u3', UnitVerdict.missed),
      ]);
      expect(score, 0.5);
    });

    test('a unit without a verdict counts as missed; unknown ids are ignored',
        () {
      final score = _sut.score(_units, [
        _r('u1', UnitVerdict.full),
        _r('u9', UnitVerdict.full),
      ]);
      expect(score, 0.5);
    });

    test('an item without units scores 0', () {
      expect(_sut.score(const [], const []), 0.0);
    });
  });

  group('align', () {
    test('returns one result per unit, in the item\'s order', () {
      final aligned = _sut.align(_units, [
        _r('u3', UnitVerdict.full),
        _r('x', UnitVerdict.full),
        _r('u1', UnitVerdict.partial),
      ]);
      expect(aligned.map((r) => r.id), ['u1', 'u2', 'u3']);
      expect(aligned.map((r) => r.verdict), [
        UnitVerdict.partial,
        UnitVerdict.missed,
        UnitVerdict.full,
      ]);
    });

    test('"I don\'t know" misses every unit', () {
      expect(
        _sut.allMissed(_units).map((r) => (r.id, r.verdict)),
        [
          ('u1', UnitVerdict.missed),
          ('u2', UnitVerdict.missed),
          ('u3', UnitVerdict.missed),
        ],
      );
    });
  });

  group('transcription accuracy', () {
    test('ignores case and punctuation', () {
      expect(
        _sut.transcriptionAccuracy(
          reference: 'I would have called you, but my phone died.',
          answer: 'i would have called you but my phone died',
          language: 'English',
        ),
        1.0,
      );
    });

    test('is 1 − word error rate', () {
      expect(
        _sut.transcriptionAccuracy(
          reference: 'one two three four five six seven eight nine ten',
          answer: 'one two three four five six seven eight nine eleven',
          language: 'English',
        ),
        closeTo(0.9, 1e-9),
      );
      // A missing word and an extra word are errors too.
      expect(
        _sut.transcriptionAccuracy(
          reference: 'see you tomorrow',
          answer: 'see you see tomorrow morning',
          language: 'English',
        ),
        closeTo(1 / 3, 1e-9),
      );
    });

    test('ignores Latin accents, which cannot be heard', () {
      expect(
        _sut.transcriptionAccuracy(
          reference: '¿Mañana vas a la panadería?',
          answer: 'manana vas a la panaderia',
          language: 'Spanish',
        ),
        1.0,
      );
    });

    test('compares characters for Japanese', () {
      expect(
        _sut.transcriptionAccuracy(
          reference: '明日、駅で会う。',
          answer: '明日駅で会う',
          language: 'Japanese',
        ),
        1.0,
      );
      expect(
        _sut.transcriptionAccuracy(
          reference: '明日駅で会う',
          answer: '明日駅に会う',
          language: 'ja',
        ),
        closeTo(5 / 6, 1e-9),
      );
    });

    test('never goes below 0, and is null without a reference', () {
      expect(
        _sut.transcriptionAccuracy(
          reference: 'hello',
          answer: 'something completely different and long',
          language: 'English',
        ),
        0.0,
      );
      expect(
        _sut.transcriptionAccuracy(
          reference: '...',
          answer: 'hello',
          language: 'English',
        ),
        isNull,
      );
    });
  });
}
