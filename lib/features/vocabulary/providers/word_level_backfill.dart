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

/// Every word has a level (docs/LISTENING.md, "Word level"). Watched by the
/// signed-in home shell: once the learner's words are loaded, each word still
/// without one — in a deck or not — is queued, once per account and app run.
///
/// Later additions are not queued here: a new word gets its level with its
/// explanation, and the AI content notifier queues it when that leaves it
/// without one (queuing it on insert would classify it twice).
final wordLevelAutoTagProvider = Provider<void>((ref) {
  final backfill = ref.watch(wordLevelBackfillProvider);
  var queued = false;
  ref.listen<AsyncValue<List<VocabularyItem>>>(
    vocabularyNotifierProvider,
    (_, next) {
      final words = next.valueOrNull;
      if (queued || words == null || ref.read(currentUserIdProvider) == null) {
        return;
      }
      queued = true;
      unawaited(backfill.ensure([
        for (final word in words)
          if (word.cefrBand == null) word,
      ]));
    },
    fireImmediately: true,
  );
});

/// Assigns levels to words that have none (classify-word-levels)
/// (docs/LISTENING.md, "Word level").
///
/// Listening only uses words at or below the learner's level, so a word
/// cannot come up until it is tagged. The listening tab queues every deck
/// word without a level as soon as it opens ([ensure]: one batch at a time,
/// in the background). A session start tags its own language's words right
/// away ([tagNow]: batches in parallel) instead of waiting behind the other
/// languages — with hundreds of deck words the queue takes over a minute.
class WordLevelBackfill {
  WordLevelBackfill(this._ref);

  final Ref _ref;

  /// Batches [tagNow] sends at the same time.
  static const int parallelBatches = 4;

  /// Words queued by [ensure] in this app run. Each is queued once, so a word
  /// the model cannot place (or a failed call while offline) is not sent
  /// again and again; the next app run tries once more.
  final Set<String> _queued = {};

  /// Words [tagNow] sent in this app run — at most once each as well.
  final Set<String> _urgent = {};

  /// Words sent in this app run, and the call each one is in while it runs.
  final Set<String> _sent = {};
  final Map<String, Future<bool>> _inFlight = {};
  Future<void>? _running;

  /// Queues the words of [words] that have no level yet, after any run still
  /// going, one batch at a time. Callers do not need to wait for it.
  Future<void> ensure(Iterable<VocabularyItem> words) {
    final pending = [
      for (final word in words)
        if (word.cefrBand == null && _queued.add(word.id)) word.id,
    ];
    if (pending.isEmpty) return _running ?? Future.value();

    final previous = _running ?? Future<void>.value();
    final run = previous.then((_) => _drain(pending));
    _running = run;
    unawaited(run.whenComplete(() {
      if (identical(_running, run)) _running = null;
    }));
    return run;
  }

  /// Tags the words of [words] that have no level yet right away, ahead of
  /// the queue: up to [parallelBatches] batches at a time. A word already in
  /// a call waits for that call instead of being sent again. Completes when
  /// they are all done (or failed); never throws.
  Future<void> tagNow(Iterable<VocabularyItem> words) async {
    final waits = <Future<bool>>{};
    final fresh = <String>[];
    for (final word in words) {
      if (word.cefrBand != null) continue;
      final call = _inFlight[word.id];
      if (call != null) {
        waits.add(call);
      } else if (_urgent.add(word.id)) {
        fresh.add(word.id);
      }
    }
    final batches = [
      for (var i = 0; i < fresh.length; i += WordLevelService.maxWords)
        fresh.sublist(i, math.min(i + WordLevelService.maxWords, fresh.length)),
    ];

    Future<void> sendFresh() async {
      for (var i = 0; i < batches.length; i += parallelBatches) {
        await Future.wait([
          for (final batch in batches.skip(i).take(parallelBatches))
            _send(batch),
        ]);
      }
    }

    await Future.wait<void>([...waits, sendFresh()]);
  }

  /// The background queue: one batch at a time, skipping words already sent
  /// (by [tagNow] meanwhile); the rest waits for the next app run after a
  /// failure.
  Future<void> _drain(List<String> ids) async {
    var i = 0;
    while (i < ids.length) {
      final batch = <String>[];
      while (i < ids.length && batch.length < WordLevelService.maxWords) {
        final id = ids[i++];
        if (!_sent.contains(id)) batch.add(id);
      }
      if (batch.isEmpty) continue;
      if (!await _send(batch)) return;
    }
  }

  /// One classify-word-levels call; the levels it returns are applied to
  /// the vocabulary list. False when it failed.
  Future<bool> _send(List<String> ids) {
    _sent.addAll(ids);
    final call = _classify(ids);
    for (final id in ids) {
      _inFlight[id] = call;
    }
    unawaited(call.whenComplete(() {
      for (final id in ids) {
        if (identical(_inFlight[id], call)) _inFlight.remove(id);
      }
    }));
    return call;
  }

  Future<bool> _classify(List<String> ids) async {
    try {
      final levels = await _ref.read(wordLevelServiceProvider).classify(ids);
      _ref.read(vocabularyNotifierProvider.notifier).applyLevels(levels);
      return true;
    } catch (e) {
      AppLogger.warning('Word levels unavailable', details: e);
      return false;
    }
  }
}
