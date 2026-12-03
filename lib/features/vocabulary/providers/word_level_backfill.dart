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
/// signed-in home shell: whenever the learner's word list changes (loaded,
/// synced, a word added or edited), each word without a level, in a deck or
/// not, is queued.
///
/// That covers new words and edited ones too: the database clears the level
/// of a word whose spelling or language changed, and the saved row comes
/// back without one.
final wordLevelAutoTagProvider = Provider<void>((ref) {
  final backfill = ref.watch(wordLevelBackfillProvider);
  ref.listen<AsyncValue<List<VocabularyItem>>>(
    vocabularyNotifierProvider,
    (_, next) {
      final words = next.valueOrNull;
      if (words == null || ref.read(currentUserIdProvider) == null) return;
      unawaited(backfill.ensure(words));
    },
    fireImmediately: true,
  );
});

/// A word as classified: its level belongs to this spelling and language.
/// An edited word is a new version, tagged anew.
typedef _Version = (String id, String word, String language);

_Version _versionOf(VocabularyItem word) => (word.id, word.word, word.language);

/// Assigns levels to words that have none (classify-word-levels)
/// (docs/LISTENING.md, "Word level").
///
/// Listening only uses words at or below the learner's level, so a word
/// cannot come up until it is tagged. Every word without a level is queued
/// ([ensure]: in the background, [queueBatches] calls at a time). A session
/// start tags its own language's words right away ([tagNow]: up to
/// [parallelBatches] calls at a time) instead of waiting behind the other
/// languages.
class WordLevelBackfill {
  WordLevelBackfill(this._ref);

  final Ref _ref;

  /// Calls the background queue makes at the same time.
  static const int queueBatches = 3;

  /// Calls [tagNow] makes at the same time.
  static const int parallelBatches = 6;

  /// Versions queued by [ensure] in this app run. Each is queued once, so a
  /// word the model cannot place (or a failed call while offline) is not
  /// sent again and again; the next app run tries once more.
  final Set<_Version> _queued = {};

  /// Versions [tagNow] sent in this app run — at most once each as well.
  final Set<_Version> _urgent = {};

  /// Versions sent in this app run, and the call each one is in while it
  /// runs.
  final Set<_Version> _sent = {};
  final Map<_Version, Future<bool>> _inFlight = {};
  Future<void>? _running;

  /// Queues the words of [words] that have no level yet, after any run still
  /// going. Callers do not need to wait for it.
  Future<void> ensure(Iterable<VocabularyItem> words) {
    final pending = [
      for (final word in words)
        if (word.cefrBand == null && _queued.add(_versionOf(word))) word,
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
  /// the queue: up to [parallelBatches] calls at a time. A word already in a
  /// call waits for that call instead of being sent again. Completes when
  /// they are all done (or failed); never throws.
  Future<void> tagNow(Iterable<VocabularyItem> words) async {
    final waits = <Future<bool>>{};
    final fresh = <VocabularyItem>[];
    for (final word in words) {
      if (word.cefrBand != null) continue;
      final version = _versionOf(word);
      final call = _inFlight[version];
      if (call != null) {
        waits.add(call);
      } else if (_urgent.add(version)) {
        fresh.add(word);
      }
    }
    final batches = _batches(fresh);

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

  /// The background queue: [queueBatches] calls at a time, leaving out words
  /// already sent (by [tagNow] meanwhile); after a failure the rest waits for
  /// the next app run.
  Future<void> _drain(List<VocabularyItem> words) async {
    var rest = words;
    while (rest.isNotEmpty) {
      final unsent = [
        for (final word in rest)
          if (!_sent.contains(_versionOf(word))) word,
      ];
      final round = _batches(unsent).take(queueBatches).toList();
      if (round.isEmpty) return;
      rest =
          unsent.skip(round.fold(0, (n, batch) => n + batch.length)).toList();
      final sent = await Future.wait([for (final batch in round) _send(batch)]);
      if (sent.contains(false)) return;
    }
  }

  static List<List<VocabularyItem>> _batches(List<VocabularyItem> words) => [
        for (var i = 0; i < words.length; i += WordLevelService.maxWords)
          words.sublist(
            i,
            math.min(i + WordLevelService.maxWords, words.length),
          ),
      ];

  /// One classify-word-levels call; the levels it returns are applied to
  /// the vocabulary list. False when it failed.
  Future<bool> _send(List<VocabularyItem> words) {
    final versions = [for (final word in words) _versionOf(word)];
    _sent.addAll(versions);
    final call = _classify([for (final word in words) word.id]);
    for (final version in versions) {
      _inFlight[version] = call;
    }
    unawaited(call.whenComplete(() {
      for (final version in versions) {
        if (identical(_inFlight[version], call)) _inFlight.remove(version);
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
