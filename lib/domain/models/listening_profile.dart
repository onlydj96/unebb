import 'package:freezed_annotation/freezed_annotation.dart';

part 'listening_profile.freezed.dart';
part 'listening_profile.g.dart';

/// The learner's current listening level in one language
/// (`listening_profiles` — current state; the history is in
/// `listening_attempts`).
@freezed
abstract class ListeningProfile with _$ListeningProfile {
  const factory ListeningProfile({
    required String language,

    /// Ability on the 1.0–6.99 scale: the difficulty understood at ~75 %.
    required double ability,

    /// The band shown to the learner (1 = A1 … 6 = C2); it lags [ability]
    /// slightly so it does not flicker between two bands.
    required int displayBand,
    @Default(0) int attemptCount,
    DateTime? lastAttemptAt,
  }) = _ListeningProfile;

  factory ListeningProfile.fromJson(Map<String, dynamic> json) =>
      _$ListeningProfileFromJson(json);
}
