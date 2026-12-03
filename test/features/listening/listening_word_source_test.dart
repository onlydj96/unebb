// ListeningWordSource: the deck words a session starts with, tagged first.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:unebb/core/services/cache_service.dart';
import 'package:unebb/data/repositories/providers.dart';
import 'package:unebb/domain/models/listening_enums.dart';
import 'package:unebb/features/auth/providers/auth_provider.dart';
import 'package:unebb/features/listening/providers/listening_providers.dart';
import 'package:unebb/features/vocabulary/providers/vocabulary_providers.dart';

import '../../helpers/fakes.dart';

Future<ProviderContainer> _container(FakeWordLevelService levels) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(overrides: [
    sharedPreferencesProvider.overrideWithValue(prefs),
    currentUserIdProvider.overrideWithValue(kTestUserId),
    vocabularyRepositoryProvider.overrideWithValue(FakeVocabularyRepository([
      vocab('a', deckId: 'es', language: 'Spanish'), // no level yet
      vocab('b', deckId: 'es', language: 'Spanish', cefrBand: 2),
      vocab('c', deckId: 'en', language: 'English'), // another language
      vocab('d', language: 'Spanish'), // no deck
    ])),
    memoryStateRepositoryProvider
        .overrideWithValue(FakeMemoryStateRepository([memory('b')])),
    deckRepositoryProvider.overrideWithValue(FakeDeckRepository([
      deck('es', language: 'Spanish'),
      deck('en', language: 'English'),
    ])),
    wordLevelServiceProvider.overrideWithValue(levels),
  ]);
  addTearDown(container.dispose);
  container.listen(vocabularyNotifierProvider, (_, __) {});
  return container;
}

void main() {
  test("the language's words without a level are tagged before the pool",
      () async {
    final levels = FakeWordLevelService()..levels['a'] = 1;
    final container = await _container(levels);

    final pool =
        await container.read(listeningWordSourceProvider).pool('Spanish');

    // Only the Spanish deck word without a level was sent.
    expect(levels.calls, [
      ['a'],
    ]);
    expect(
      {for (final word in pool) word.vocabularyId: word.band},
      {'a': CefrBand.a1, 'b': CefrBand.a2},
    );
  });

  test('a word the tagging could not reach comes back without a level',
      () async {
    final levels = FakeWordLevelService()..error = Exception('offline');
    final container = await _container(levels);

    final pool =
        await container.read(listeningWordSourceProvider).pool('Spanish');

    expect(
      {for (final word in pool) word.vocabularyId: word.band},
      {'a': null, 'b': CefrBand.a2},
    );
  });
}
