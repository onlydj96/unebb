import 'package:unebb/domain/models/listening_attempt.dart';
import 'package:unebb/domain/models/listening_enums.dart';
import 'package:unebb/domain/models/listening_profile.dart';

abstract interface class ListeningRepository {
  /// The learner's level in [language], or null before their first answer.
  Future<ListeningProfile?> getProfile(String language);

  /// The error types of the learner's [limit] most recent answers in
  /// [language], newest first, flattened (for weak spots).
  Future<List<ListeningErrorType>> recentErrorTypes(
    String language, {
    int limit = 30,
  });

  /// The language of the learner's most recent answer, or null before the
  /// first one.
  Future<String?> lastLanguage();

  /// The deck words of the learner's [limit] most recent items in
  /// [language], newest first (the words heard recently). Items made
  /// without a deck word are skipped.
  Future<List<String>> recentWordIds(String language, {int limit = 10});

  /// Stores [attempt] and the new profile state in one atomic server call.
  Future<void> recordAttempt(ListeningAttempt attempt);

  /// A new signed URL for the learner's audio at [audioPath]
  /// (`<user_id>/<item_id>.wav`). The URL an item comes with expires after
  /// six hours; a resumed session may need the audio later than that.
  Future<String> signAudioUrl(String audioPath);
}
