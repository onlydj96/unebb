import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:unebb/core/utils/logger.dart';
import 'package:unebb/data/repositories/providers.dart';
import 'package:unebb/data/services/word_level_service.dart';
import 'package:unebb/domain/models/vocabulary_item.dart';
import 'package:unebb/features/auth/providers/auth_provider.dart';
import 'package:unebb/features/vocabulary/providers/vocabulary_providers.dart';

/// One per account: a new account starts with nothing tried.
final wordLevelBackfillProvider = Provider<WordLevelBackfill>((ref) {
  ref.watch(currentUserIdProvider);
  return WordLevelBackfill(ref);
});

/// Assigns levels to words that have none (classify-word-levels), in the
/// background (docs/LISTENING.md, "Word level").
///
/// Listening only uses words at or below the learner's level, so a word
/// cannot come up until it is tagged: the listening tab starts this as soon
/// as it opens, and a session start waits a little for its language's words.
class WordLevelBackfill {
  WordLevelBackfill(this._ref);

  final Ref _ref;

  /// Words sent in this app run. Each is tried once, so a word the model
  /// cannot place (or a failed call while offline) is not sent again and
  /// again; the next app run tries once more.
  final Set<String> _tried = {};
  Future<void>? _running;

  /// Tags the words of [words] that have no level yet, after any run still
  /// going. Callers do not need to wait for it.
  Future<void> ensure(Iterable<VocabularyItem> words) {
    final pending = [
      for (final word in words)
        if (word.cefrBand == null && _tried.add(word.id)) word.id,
    ];
    if (pending.isEmpty) return _running ?? Future.value();

    final previous = _running ?? Future<void>.value();
    final run = previous.then((_) => _tag(pending));
    _running = run;
    unawaited(run.whenComplete(() {
      if (identical(_running, run)) _running = null;
    }));
    return run;
  }

  Future<void> _tag(List<String> ids) async {
    for (var start = 0;
        start < ids.length;
        start += WordLevelService.maxWords) {
      final end = math.min(start + WordLevelService.maxWords, ids.length);
      try {
        final levels = await _ref
            .read(wordLevelServiceProvider)
            .classify(ids.sublist(start, end));
        _ref.read(vocabularyNotifierProvider.notifier).applyLevels(levels);
      } catch (e) {
        // The rest waits for the next app run.
        AppLogger.warning('Word levels unavailable', details: e);
        return;
      }
    }
  }
}
