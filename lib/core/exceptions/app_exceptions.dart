import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// Base exception class for application-specific errors.
sealed class AppException implements Exception {
  const AppException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Thrown when attempting to add a word that already exists.
///
/// [existingDeckId] is the deck that already contains the word, when known
/// (null for words outside any deck or when the server did not say).
class DuplicateWordException extends AppException {
  const DuplicateWordException({
    required this.word,
    this.existingDeckId,
  }) : super('Word "$word" already exists');

  final String word;
  final String? existingDeckId;
}

/// Thrown when creating a deck whose name is already used by the user.
class DuplicateDeckException extends AppException {
  const DuplicateDeckException({required this.name})
      : super('A deck named "$name" already exists');

  final String name;
}

/// Thrown when AI content (definition, explanation…) could not be produced.
class AiContentUnavailableException extends AppException {
  const AiContentUnavailableException({required this.word})
      : super('AI content for "$word" is not available');

  final String word;
}

/// Thrown when the optional writing-practice sentence for a word could not
/// be generated.
class PracticeUnavailableException extends AppException {
  const PracticeUnavailableException({required this.word})
      : super('No practice sentence available for "$word"');

  final String word;
}

/// generate-listening-item could not write a sentence that contains the
/// learner's deck word (HTTP 422): the session picks another word.
class ListeningWordNotUsedException extends AppException {
  const ListeningWordNotUsedException()
      : super('The sentence did not contain the deck word');
}

/// Listening has no deck word to build a sentence around in [language]: no
/// word at all, or — with [level] ("B1") — none at or below that level.
/// With [stillLevelling] some of the words have no level yet, so trying again
/// in a moment may well work.
class NoListeningWordsException extends AppException {
  const NoListeningWordsException({
    required this.language,
    this.level,
    this.stillLevelling = false,
  }) : super('No deck words in $language for listening'
            '${level == null ? '' : ' at $level or below'}'
            '${stillLevelling ? ' (levels still being checked)' : ''}');

  final String language;
  final String? level;
  final bool stillLevelling;
}

/// Postgres SQLSTATE helpers for errors surfaced by PostgREST.
abstract final class PgErrorCodes {
  static const uniqueViolation = '23505';
  static const checkViolation = '23514';

  static bool isUniqueViolation(Object error) =>
      error is PostgrestException && error.code == uniqueViolation;
}
