import 'package:flutter_test/flutter_test.dart';
import 'package:unebb/domain/models/listening_enums.dart';
import 'package:unebb/domain/models/listening_evaluation.dart';
import 'package:unebb/domain/models/listening_item.dart';
import 'package:unebb/domain/models/listening_profile.dart';
import 'package:unebb/domain/models/listening_spec.dart';

void main() {
  group('generate-listening-item response', () {
    test('parses the contract example', () {
      final item = ListeningItem.fromJson({
        'item_id': '0c6f3b1e-1111-4a5b-8c9d-123456789abc',
        'language': 'Japanese',
        'topic': 'travel',
        'difficulty': 3,
        'text': '明日の朝、駅の前で友達と会う予定です。',
        'display_text': '明日(あした)の朝(あさ)、駅(えき)の前(まえ)で友達(ともだち)と会(あ)う予定(よてい)です。',
        'translation': '내일 아침 역 앞에서 친구를 만날 예정입니다.',
        'units': [
          {
            'id': 'u1',
            'source': '明日の朝',
            'meaning': '내일 아침',
            'importance': 'detail'
          },
          {
            'id': 'u3',
            'source': '友達と会う予定です',
            'meaning': '친구를 만날 예정이다',
            'importance': 'core'
          },
        ],
        'features': ['time_expression'],
        'voice': 'ja-jp-tutor-3',
        'audio_url': 'https://example.supabase.co/storage/v1/object/sign/x',
        'audio_path': 'user/item.wav',
        'audio_duration_ms': 4080,
      });
      expect(item.itemId, '0c6f3b1e-1111-4a5b-8c9d-123456789abc');
      expect(item.difficulty, 3.0);
      expect(item.units.last.importance, UnitImportance.core);
      expect(item.units.first.meaning, '내일 아침');
      expect(item.audioDurationMs, 4080);
      expect(item.displayText, startsWith('明日(あした)'));
      // Made without a deck word (v1 contract).
      expect(item.target, isNull);
    });

    test('parses the deck word of a v2 item', () {
      final item = ListeningItem.fromJson({
        'item_id': 'item-1',
        'language': 'Japanese',
        'difficulty': 3.4,
        'text': '駅で友達と会う。',
        'display_text': '駅(えき)で友達(ともだち)と会(あ)う。',
        'audio_url': 'https://x/item-1.wav',
        'target': {
          'vocabulary_id': 'word-1',
          'word': '友達',
          'form': '友達',
          'display_form': '友達(ともだち)',
        },
      });
      expect(
        item.target,
        const ListeningTarget(
          vocabularyId: 'word-1',
          word: '友達',
          form: '友達',
          displayForm: '友達(ともだち)',
        ),
      );
      expect(
        ListeningItem.fromJson({...item.toJson(), 'target': null}).target,
        isNull,
      );
    });

    test('tolerates an unknown importance', () {
      final unit = ListeningUnit.fromJson({'id': 'u1', 'importance': 'vital'});
      expect(unit.importance, UnitImportance.detail);
    });
  });

  group('evaluate-listening response', () {
    test('parses the contract example', () {
      final evaluation = ListeningEvaluation.fromJson({
        'answer_language': 'native',
        'units': [
          {'id': 'u1', 'verdict': 'missed', 'note': '놓쳤어요'},
          {'id': 'u2', 'verdict': 'full', 'note': ''},
          {'id': 'u3', 'verdict': 'partial', 'note': ''},
        ],
        'error_types': ['tense', 'proper_noun'],
        'misheard': [
          {'expected': '予定', 'heard': 'よて'},
        ],
        'feedback': '장소는 잘 들었어요.',
      });
      expect(evaluation.answerLanguage, AnswerLanguage.native);
      expect(evaluation.units.map((u) => u.verdict), [
        UnitVerdict.missed,
        UnitVerdict.full,
        UnitVerdict.partial,
      ]);
      expect(evaluation.errorTypes, [
        ListeningErrorType.tense,
        ListeningErrorType.properNoun,
      ]);
      expect(evaluation.misheard.single.heard, 'よて');
    });

    test('drops unknown and repeated error types, maps unknown values', () {
      final evaluation = ListeningEvaluation.fromJson({
        'answer_language': 'klingon',
        'units': [
          {'id': 'u1', 'verdict': 'almost'},
        ],
        'error_types': ['number', 'grammar', 'number', 42, 'connected_speech'],
      });
      expect(evaluation.answerLanguage, AnswerLanguage.other);
      expect(evaluation.units.single.verdict, UnitVerdict.missed);
      expect(evaluation.errorTypes, [
        ListeningErrorType.number,
        ListeningErrorType.connectedSpeech,
      ]);
      expect(evaluation.feedback, '');
      expect(evaluation.misheard, isEmpty);
    });

    test('error types round-trip through their wire names', () {
      for (final type in ListeningErrorType.values) {
        expect(ListeningErrorType.fromWire(type.wire), type);
      }
      expect(
        ListeningErrorType.listToJson([
          ListeningErrorType.subjectObject,
          ListeningErrorType.missedClause,
        ]),
        ['subject_object', 'missed_clause'],
      );
    });
  });

  test('a spec is sent with the contract field names and values', () {
    const spec = ListeningSpec(
      band: CefrBand.b1,
      sentenceCount: 1,
      lengthUnit: LengthUnit.characters,
      minLength: 20,
      maxLength: 31,
      pace: ListeningPace.moderate,
    );
    expect(spec.toJson(), {
      'band': 'B1',
      'sentence_count': 1,
      'length_unit': 'characters',
      'min_length': 20,
      'max_length': 31,
      'pace': 'moderate',
    });
  });

  test('a profile is read from its database row', () {
    final profile = ListeningProfile.fromJson({
      'id': 'p1',
      'user_id': 'user-1',
      'language': 'Spanish',
      'ability': 4,
      'display_band': 4,
      'attempt_count': 12,
      'last_attempt_at': '2026-11-29T10:00:00Z',
      'created_at': '2026-11-01T10:00:00Z',
    });
    expect(profile.ability, 4.0);
    expect(profile.displayBand, 4);
    expect(profile.attemptCount, 12);
    expect(profile.lastAttemptAt, DateTime.utc(2026, 11, 29, 10));
  });

  test('CEFR bands parse their labels', () {
    expect(CefrBand.tryParse('b2'), CefrBand.b2);
    expect(CefrBand.tryParse(' C1 '), CefrBand.c1);
    expect(CefrBand.tryParse('Z9'), isNull);
    expect(CefrBand.fromLevel(9), CefrBand.c2);
    expect(CefrBand.b1.label, 'B1');
  });
}
