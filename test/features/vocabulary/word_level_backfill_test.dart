// Word levels (docs/LISTENING.md, "Word level"): the model field and the
// background tagging of words that have none.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:unebb/core/services/cache_service.dart';
import 'package:unebb/data/repositories/providers.dart';
import 'package:unebb/domain/models/vocabulary_item.dart';
import 'package:unebb/features/auth/providers/auth_provider.dart';
import 'package:unebb/features/auth/providers/profile_provider.dart';
import 'package:unebb/features/vocabulary/providers/vocabulary_providers.dart';
import 'package:unebb/features/vocabulary/providers/word_level_backfill.dart';

import '../../helpers/fakes.dart';

/// The explanations a new or renamed word asks for never arrive: the level
/// does not depend on them (classify-word-levels is its only judge).
Future<ProviderContainer> _container(
  List<VocabularyItem> words,
  FakeWordLevelService service,
) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final repository = FakeVocabularyRepository(words);
  final explanation = FakeAiExplanationService(repository)
    ..gate = Completer<void>();
  final container = ProviderContainer(overrides: [
    sharedPreferencesProvider.overrideWithValue(prefs),
    currentUserIdProvider.overrideWithValue(kTestUserId),
    vocabularyRepositoryProvider.overrideWithValue(repository),
    memoryStateRepositoryProvider
        .overrideWithValue(FakeMemoryStateRepository()),
    wordLevelServiceProvider.overrideWithValue(service),
    aiExplanationServiceProvider.overrideWithValue(explanation),
    profileProvider.overrideWith((ref) async => null),
  ]);
  addTearDown(container.dispose);
  container.listen(vocabularyNotifierProvider, (_, __) {});
  await container.read(vocabularyNotifierProvider.future);
  return container;
}

Map<String, int?> _bands(ProviderContainer container) => {
      for (final word in container.read(vocabularyNotifierProvider).value!)
        word.id: word.cefrBand,
    };

VocabularyNotifier _vocabulary(ProviderContainer container) =>
    container.read(vocabularyNotifierProvider.notifier);

VocabularyItem _word(ProviderContainer container, String id) => container
    .read(vocabularyNotifierProvider)
    .value!
    .firstWhere((word) => word.id == id);

void main() {
  test('the level comes with the row and survives the cache', () {
    final json = vocab('a').toJson();
    expect(json['cefr_band'], isNull);

    final tagged = VocabularyItem.fromJson({...json, 'cefr_band': 4});
    expect(tagged.cefrBand, 4);
    expect(VocabularyItem.fromJson(tagged.toJson()).cefrBand, 4);
  });

  test('only words without a level are sent, and the answer is applied',
      () async {
    final service = FakeWordLevelService()..levels['b'] = 1;
    final words = [vocab('a', cefrBand: 5), vocab('b'), vocab('c')];
    final container = await _container(words, service);

    await container.read(wordLevelBackfillProvider).ensure(words);

    expect(service.calls, [
      ['b', 'c'],
    ]);
    expect(_bands(container), {'a': 5, 'b': 1, 'c': 3});
  });

  test('the queue sends 20 words per call, three calls at a time', () async {
    final service = FakeWordLevelService()..gate = Completer<void>();
    final words = [for (var i = 0; i < 130; i++) vocab('w$i')];
    final container = await _container(words, service);

    final done = container.read(wordLevelBackfillProvider).ensure(words);
    await pumpEventQueue();
    expect(service.calls.map((batch) => batch.length), [20, 20, 20]);

    service.gate!.complete();
    await done;
    expect(
      service.calls.map((batch) => batch.length),
      [20, 20, 20, 20, 20, 20, 10],
    );
    expect(
        service.calls.expand((batch) => batch), [for (final w in words) w.id]);
    expect(_bands(container).values.every((band) => band == 3), isTrue);
  });

  test('a word is tried once per app run, also after a failure', () async {
    final service = FakeWordLevelService()..error = Exception('offline');
    final words = [vocab('a'), vocab('b')];
    final container = await _container(words, service);
    final backfill = container.read(wordLevelBackfillProvider);

    await backfill.ensure(words);
    expect(service.calls, hasLength(1));
    expect(_bands(container), {'a': null, 'b': null});

    service.error = null;
    await backfill.ensure(words);
    await backfill.ensure([...words, vocab('c')]);
    expect(service.calls, [
      ['a', 'b'],
      ['c'],
    ]);
  });

  test('after a failed call the queue stops until the next app run', () async {
    final service = FakeWordLevelService()..error = Exception('offline');
    final words = [for (var i = 0; i < 80; i++) vocab('w$i')];
    final container = await _container(words, service);

    await container.read(wordLevelBackfillProvider).ensure(words);

    // The first three calls were out together; the fourth is not made.
    expect(service.calls.map((batch) => batch.length), [20, 20, 20]);
  });

  test('levels for words no longer in the list are ignored', () async {
    final service = FakeWordLevelService();
    final container = await _container([vocab('a')], service);

    _vocabulary(container).applyLevels({'gone': 2, 'a': 6});

    expect(_bands(container), {'a': 6});
  });

  group('tagging now (a session start)', () {
    test('sends every batch at once instead of one after another', () async {
      final service = FakeWordLevelService()..gate = Completer<void>();
      final words = [for (var i = 0; i < 120; i++) vocab('w$i')];
      final container = await _container(words, service);

      final done = container.read(wordLevelBackfillProvider).tagNow(words);
      await pumpEventQueue();
      // All six batches are out before the first one is answered.
      expect(
        service.calls.map((batch) => batch.length),
        [20, 20, 20, 20, 20, 20],
      );

      service.gate!.complete();
      await done;
      expect(_bands(container).values.every((band) => band == 3), isTrue);
    });

    test('waits for a word the queue is already tagging, without resending',
        () async {
      final service = FakeWordLevelService()..gate = Completer<void>();
      final words = [vocab('a'), vocab('b'), vocab('c')];
      final container = await _container(words, service);
      final backfill = container.read(wordLevelBackfillProvider);

      unawaited(backfill.ensure(words.take(2)));
      await pumpEventQueue();
      final done = backfill.tagNow(words);
      await pumpEventQueue();
      expect(service.calls, [
        ['a', 'b'],
        ['c'],
      ]);

      service.gate!.complete();
      await done;
      expect(_bands(container), {'a': 3, 'b': 3, 'c': 3});
    });

    test('the queue skips words already sent, and a word goes at most once',
        () async {
      final service = FakeWordLevelService()..error = Exception('offline');
      final words = [vocab('a'), vocab('b'), vocab('c')];
      final container = await _container(words, service);
      final backfill = container.read(wordLevelBackfillProvider);

      await backfill.tagNow(words.take(1));
      await backfill.tagNow(words.take(1)); // not sent again this app run
      service.error = null;
      await backfill.ensure(words); // 'a' was sent already
      expect(service.calls, [
        ['a'],
        ['b', 'c'],
      ]);
    });
  });

  group('every word gets a level', () {
    test('each word without one is queued, deck or not', () async {
      final service = FakeWordLevelService();
      final container = await _container([
        vocab('a', deckId: 'd1'),
        vocab('b'), // no deck
        vocab('c', cefrBand: 2),
      ], service);

      container.read(wordLevelAutoTagProvider);
      await pumpEventQueue();
      expect(service.calls, [
        ['a', 'b'],
      ]);
      expect(_bands(container), {'a': 3, 'b': 3, 'c': 2});

      // A change that leaves no word without a level sends nothing.
      _vocabulary(container).applyLevels({'c': 4});
      await pumpEventQueue();
      expect(service.calls, hasLength(1));
    });

    test('a word added later is queued as it appears', () async {
      final service = FakeWordLevelService();
      final container = await _container([vocab('a', cefrBand: 2)], service);
      container.read(wordLevelAutoTagProvider);
      await pumpEventQueue();
      expect(service.calls, isEmpty);

      final id = await _vocabulary(container)
          .addWord(word: 'ephemeral', language: 'English', deckId: 'd1');
      await pumpEventQueue();

      // Without waiting for its explanation.
      expect(service.calls, [
        [id],
      ]);
      expect(_bands(container), {id: 3, 'a': 2});
    });

    test('a new spelling or language is tagged again; other edits keep it',
        () async {
      final service = FakeWordLevelService()..levels['a'] = 2;
      final container = await _container([
        vocab('a', word: 'affect', deckId: 'd1', cefrBand: 4),
      ], service);
      container.read(wordLevelAutoTagProvider);
      await pumpEventQueue();

      // Moved to another deck: the same word, the same level.
      await _vocabulary(container)
          .updateWord(_word(container, 'a').copyWith(deckId: 'd2'));
      await pumpEventQueue();
      expect(service.calls, isEmpty);
      expect(_bands(container), {'a': 4});

      // Renamed: the database cleared the level, the new word is tagged.
      await _vocabulary(container)
          .updateWord(_word(container, 'a').copyWith(word: 'effect'));
      await pumpEventQueue();
      expect(service.calls, [
        ['a'],
      ]);
      expect(_bands(container), {'a': 2});

      // Another language: the same again.
      service.levels['a'] = 5;
      await _vocabulary(container)
          .updateWord(_word(container, 'a').copyWith(language: 'French'));
      await pumpEventQueue();
      expect(service.calls, [
        ['a'],
        ['a'],
      ]);
      expect(_bands(container), {'a': 5});
    });
  });
}
