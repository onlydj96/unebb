import 'dart:async';

import 'package:audioplayers/audioplayers.dart';

/// Plays the generated speech of a listening item.
abstract interface class ListeningAudioPlayer {
  /// Starts buffering [url] so the first play starts sooner.
  Future<void> load(String url);

  /// Plays [url] from the start at [rate] (1.0 normal, 0.75 slow). Completes
  /// when playback reaches the end or is stopped; throws when the audio
  /// cannot be loaded or played.
  Future<void> play(String url, {double rate = 1.0});

  /// Stops playback (a pending [play] completes).
  Future<void> stop();

  Future<void> dispose();
}

/// [ListeningAudioPlayer] on `audioplayers`, streaming the signed Storage
/// URL. The source stays loaded after it finishes ([ReleaseMode.stop]), so
/// replays do not download the audio again.
class AudioplayersListeningPlayer implements ListeningAudioPlayer {
  AudioplayersListeningPlayer() {
    _ready = _player.setReleaseMode(ReleaseMode.stop);
    _completions = _player.onPlayerComplete.listen((_) => _finishPlay());
  }

  final AudioPlayer _player = AudioPlayer();
  late final Future<void> _ready;
  late final StreamSubscription<void> _completions;

  String? _loadedUrl;
  Completer<void>? _playing;

  @override
  Future<void> load(String url) async {
    await _ready;
    if (_loadedUrl == url) return;
    _loadedUrl = null;
    await _player.setSourceUrl(url);
    _loadedUrl = url;
  }

  @override
  Future<void> play(String url, {double rate = 1.0}) async {
    // Ends a play in progress and rewinds: every play starts at the top.
    await stop();
    await load(url);
    final done = _playing = Completer<void>();
    await _player.resume();
    // The rate applies only once playback has started (audioplayers).
    await _player.setPlaybackRate(rate);
    return done.future;
  }

  void _finishPlay() {
    final playing = _playing;
    _playing = null;
    if (playing != null && !playing.isCompleted) playing.complete();
  }

  @override
  Future<void> stop() async {
    _finishPlay();
    await _ready;
    await _player.stop();
  }

  @override
  Future<void> dispose() async {
    _finishPlay();
    await _completions.cancel();
    await _player.dispose();
  }
}
