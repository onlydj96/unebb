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
import 'package:unebb/features/vocabulary/providers/vocabulary_providers.dart';
import 'package:unebb/features/vocabulary/providers/word_level_backfill.dart';

import '../../helpers/fakes.dart';

Future<ProviderContainer> _container(
  List<VocabularyItem> words,
  FakeWordLevelService service,
) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(overrides: [
    sharedPreferencesProvider.overrideWithValue(prefs),
    currentUserIdProvider.overrideWithValue(kTestUserId),
    vocabularyRepositoryProvider
        .overrideWithValue(FakeVocabularyRepository(words)),
    wordLevelServiceProvider.overrideWithValue(service),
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

  test('many words go in batches of 50', () async {
    final service = FakeWordLevelService();
    final words = [for (var i = 0; i < 120; i++) vocab('w$i')];
    final container = await _container(words, service);

    await container.read(wordLevelBackfillProvider).ensure(words);

    expect(service.calls.map((batch) => batch.length), [50, 50, 20]);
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

  test('levels for words no longer in the list are ignored', () async {
    final service = FakeWordLevelService();
    final container = await _container([vocab('a')], service);

    container
        .read(vocabularyNotifierProvider.notifier)
        .applyLevels({'gone': 2, 'a': 6});

    expect(_bands(container), {'a': 6});
  });

  group('tagging now (a session start)', () {
    test('sends every batch at once instead of one after another', () async {
      final service = FakeWordLevelService()..gate = Completer<void>();
      final words = [for (var i = 0; i < 120; i++) vocab('w$i')];
      final container = await _container(words, service);

      final done = container.read(wordLevelBackfillProvider).tagNow(words);
      await pumpEventQueue();
      // All three batches are out before the first one is answered.
      expect(service.calls.map((batch) => batch.length), [50, 50, 20]);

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
}
