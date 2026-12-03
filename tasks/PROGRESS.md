# UnEbb Progress

## Current Status

**Phase**: Phases 2–8, 10–11 complete — App ready for deployment

**Last updated**: 2026-10-06

---

## Completed

- [x] All specification documents written (PRODUCT, ARCHITECTURE, DOMAIN, MEMORY_MODEL, AI_EVALUATION, DESIGN_SYSTEM, DATABASE)
- [x] ARCHITECTURE.md updated with Flutter directory structure
- [x] AGENT.md header corrected
- [x] DESIGN_SYSTEM.md filename corrected (was double underscore)
- [x] .gitignore created (protects .env)
- [x] tasks/PLAN.md created
- [x] tasks/BACKLOG.md created
- [x] All BACKLOG decisions resolved (DECISION-1 through DECISION-8)

### Phase 0 — Bootstrap

- [x] `flutter create unebb` (org: com.unebb, project: unebb)
- [x] Core dependencies added to pubspec.yaml
- [x] Dev dependencies added
- [x] Directory structure created per ARCHITECTURE.md
- [x] lib/core/constants.dart created
- [x] lib/main.dart cleaned up
- [x] `dart format` + `flutter analyze` + `flutter test` — all pass

### Phase 1 — Core Infrastructure

- [x] Supabase.initialize() in main.dart (publishableKey)
- [x] ProviderScope + ConsumerWidget (Riverpod)
- [x] core/theme/ — AppColors, AppSpacing, AppRadius, AppTypography, AppTheme.light
- [x] features/auth/providers/auth_provider.dart — authStateChangesProvider + currentUserProvider
- [x] core/router/app_router.dart — GoRouter with _RouterNotifier auth guard
- [x] Placeholder screens: LoginScreen, VocabularyListScreen, ReviewScreen
- [x] `dart format` + `flutter analyze` + `flutter test` (3/3) — all pass

### Phase 2 — Database Migrations

- [x] supabase/migrations/20260929000001_create_profiles.sql
- [x] supabase/migrations/20260929000002_create_vocabulary_items.sql (AI fields)
- [x] supabase/migrations/20260929000003_create_memory_states.sql
- [x] supabase/migrations/20260929000004_create_review_sessions.sql
- [x] supabase/migrations/20260929000005_create_review_results.sql (append-only)
- [x] All tables have RLS enabled + user-scoped policies

### Phase 3 — Domain Layer

- [x] build.yaml — field_rename: snake (json_serializable)
- [x] domain/models/vocabulary_item.dart (Freezed)
- [x] domain/models/ai_evaluation.dart (Freezed, no stage field — DECISION-3)
- [x] domain/models/memory_state.dart (Freezed)
- [x] domain/models/review_result.dart (Freezed, nested AiEvaluation)
- [x] domain/models/review_session.dart (Freezed, List<VocabularyItem> — DECISION-8)
- [x] domain/repositories/ — VocabularyRepository, MemoryStateRepository, ReviewRepository interfaces
- [x] domain/services/memory_service.dart — target-based formula (DECISION-1)
- [x] build_runner — 108 outputs generated
- [x] test/domain/services/memory_service_test.dart — 25/25 tests pass

### Phase 4 — Data Layer

- [x] data/repositories/supabase_vocabulary_repository.dart
- [x] data/repositories/supabase_memory_state_repository.dart
- [x] data/repositories/supabase_review_repository.dart (flattens AiEvaluation into row)
- [x] data/repositories/providers.dart — all Riverpod providers
- [x] data/services/ai_explanation_service.dart — calls generate-explanation Edge Function
- [x] data/services/ai_evaluation_service.dart — calls evaluate-answer Edge Function

### Phase 5 — Auth Feature

- [x] features/auth/providers/auth_provider.dart — signInWithEmail, signUpWithEmail, signOut, upsertProfile
- [x] features/auth/screens/login_screen.dart — full sign-in form
- [x] features/auth/screens/signup_screen.dart — full sign-up form
- [x] features/auth/screens/profile_setup_screen.dart — display name + language selection
- [x] Router updated: /login, /signup, /profile-setup routes
- [x] Auth guard updated: /signup and /profile-setup are public routes

### Phase 6 — Vocabulary Feature

- [x] features/vocabulary/providers/vocabulary_providers.dart — VocabularyNotifier (AsyncNotifier), vocabularyItemProvider (FutureProvider.family)
- [x] VocabularyNotifier.addWord() — creates item + memory state + fires AI explanation
- [x] features/vocabulary/screens/vocabulary_list_screen.dart — real data, pull-to-refresh, loading/empty states
- [x] features/vocabulary/screens/add_word_screen.dart — word + language form
- [x] features/vocabulary/screens/word_detail_screen.dart — full AI content display, delete confirmation
- [x] Router updated: /words/:id, /add-word routes

### Phase 7 — AI Explanation Edge Functions

- [x] supabase/functions/generate-explanation/index.ts — OpenAI gpt-4o-mini, json_object mode, writes to DB via service role
- [x] supabase/functions/evaluate-answer/index.ts — OpenAI gpt-4o-mini, json_object mode, score clamping + validation
- [x] data/repositories/providers.dart updated — aiExplanationServiceProvider, aiEvaluationServiceProvider

### Phase 8 — Review Feature

- [x] features/review/providers/review_providers.dart — ReviewUiState, ReviewPhase enum, ReviewNotifier (StateNotifier)
- [x] ReviewNotifier: startSession() → load due words → create session → filter AI-ready items
- [x] ReviewNotifier: submitAnswer() → AI evaluation → MemoryService → update MemoryState → save ReviewResult
- [x] ReviewNotifier: nextWord() → advance or complete session
- [x] features/review/screens/review_screen.dart — full 7-phase UI (loading, empty, answering, evaluating, showResult, complete, error)
- [x] Score breakdown display + memory strength delta indicator

### Phase 10 — Design System Polish

- [x] app_theme.dart — FilledButton, OutlinedButton, ListTile, PopupMenu 전역 테마 추가
- [x] shared/widgets/memory_indicator.dart — MemoryIndicator (색상 막대) + MemoryStrengthDelta (이전→이후)
- [x] shared/widgets/vocabulary_card.dart — VocabularyCard (MemoryIndicator 통합, AI 로딩 스피너)
- [x] shared/widgets/feedback_card.dart — FeedbackCard (피드백 + weakPoint 하이라이트)
- [x] MemoryStateRepository.getAll() — 인터페이스 + Supabase 구현 추가
- [x] memoryStatesMapProvider — vocabulary_providers.dart에 Map<String, MemoryState> 프로바이더 추가
- [x] VocabularyListScreen — VocabularyCard 통합, memoryStrength 연동, _WordTile 제거
- [x] ReviewScreen — AnimatedSwitcher (250ms) 페이즈 전환, FeedbackCard + MemoryStrengthDelta 공유 위젯 사용
- [x] WordDetailScreen — BorderRadius.circular(12) → AppRadius.mediumBorder 토큰 적용

### Phase 11 — Testing & Hardening

- [x] widget_test.dart — 5개 테스트 추가 (AddWordScreen 2개, VocabularyListScreen 1개, WordDetailScreen 2개)
- [x] AddWordScreen: 폼 필드 렌더링 + 빈 입력 시 유효성 검사 오류 표시
- [x] VocabularyListScreen: 단어 카드 렌더링 (memoryStatesMapProvider 오버라이드)
- [x] WordDetailScreen: AI 콘텐츠 표시 + "Word not found" 케이스
- [x] 에러 핸들링 검토:
  - Repository 예외 → Riverpod AsyncError / ReviewPhase.error / SnackBar ✓
  - AI 서비스 non-200 응답 → 명시적 Exception 발생 ✓
  - generateExplanation 실패 → fire-and-forget `.ignore()` (단어는 저장됨) ✓
  - Auth 만료 → Supabase 자동 갱신 + GoRouter auth guard 리다이렉트 ✓
  - completeSession 실패 → 의도적으로 무시 (비중요) ✓

---

## Verification (2026-10-06)

```
dart format lib/ test/       → 48 files formatted, no changes
flutter analyze              → No issues found
flutter test                 → 33/33 tests passed
  - 25 unit tests (MemoryService)
  - 8 widget tests (Login, VocabularyList×2, AddWord×2, WordDetail×2, Review)
```

---

## Phase Log

| Phase | Status | Notes |
|-------|--------|-------|
| 0 — Bootstrap | **Complete** | |
| 1 — Core Infrastructure | **Complete** | |
| 2 — Database Migrations | **Complete** | 5 migration files, all with RLS |
| 3 — Domain Layer | **Complete** | 25/25 tests pass |
| 4 — Data Layer | **Complete** | |
| 5 — Auth Feature | **Complete** | Login, signup, profile setup |
| 6 — Vocabulary Feature | **Complete** | List, add, detail, delete |
| 7 — AI Explanation | **Complete** | 2 Edge Functions + 2 Flutter services |
| 8 — Review Feature | **Complete** | Full session lifecycle + memory update |
| 9 — Voice Input | Deferred | STT service not decided |
| 10 — Design Polish | **Complete** | Shared widgets, AnimatedSwitcher, design tokens |
| 11 — Testing | **Complete** | 33/33 tests, error handling review |
| 12 — Stabilization pass | **Complete** | 2026-11-09, see below |

---

## Phase 12 — Stabilization pass (2026-11-09)

Bugs were reproduced with tests first (9 of 10 new review-flow tests failed
on the old code), then fixed.

### Data integrity / security
- [x] Sign-out or account switch no longer shows the previous user's cached
      words/decks/progress (`CacheService.bindToUser`, `currentUserIdProvider`;
      user-scoped notifiers rebuild; stale background syncs are discarded via
      `BuildGeneration`)
- [x] Migration `20261109000001`: `review_results.question_type` accepted
      neither `meaning` (leftover `question_type_valid` constraint) nor
      `knowledge` ("I don't know")
- [x] Edge Functions resolve the real user (`_shared/auth.ts`);
      `generate-explanation` only reads/writes the caller's own row (it used
      the service role on any `vocabulary_id`) and validates the AI output

### Review flow
- [x] Phase guards: double taps no longer skip words or trigger duplicate AI
      evaluations; fading-out views ignore taps
- [x] History inserts are best-effort; a DB rejection no longer kills the
      session; failed AI steps can be retried or skipped instead of
      restarting the whole session
- [x] Words without AI content get it generated before evaluation
      (previously `evaluate-answer` returned 400)
- [x] Dashboard/deck memory data is updated after every review
- [x] Resume: correct totals, graded word not asked again, progress actually
      saved on close (`ref` was used in `dispose`, which always threw)
- [x] Review order: weakest words were sent to the low-priority tier
      (`1 - strength`); ordering moved to `ReviewQueueBuilder` (domain, tested)
- [x] Voice mode: "don't know" looped forever; outgoing views wiped the new
      view's callbacks; know/don't-know buttons threw a layout exception
- [x] Result screen shows a meaningful breakdown (meaning, translation, word
      usage, grammar, naturalness) and the score actually used for scheduling
- [x] Translation exercise is prefetched while the learner types the meaning;
      memory state + history are saved in parallel

### Vocabulary / decks
- [x] AI content status (generating/failed) is tracked per word with retry
      buttons instead of endless spinners; concurrent requests are deduplicated
- [x] Editing a word's spelling/language regenerates its explanation;
      edit screen no longer crashes on languages outside the list
- [x] Duplicate words/decks give friendly messages (DB unique violations were
      shown raw); words added to a deck default to the deck's language
- [x] Background sync replaces stale cached data; deck word counts and
      "recent" ordering are derived locally (the deck list no longer downloads
      the whole review history)
- [x] Deleting a deck removes its (cascade-deleted) words locally

### UX
- [x] All screens localized (en/ko); no more Korean-only dialogs in the
      English UI or English-only dashboard in the Korean UI
- [x] Friendly error messages everywhere (`friendlyErrorMessage`)
- [x] Login/sign-up validation; accounts without a profile are routed to
      profile setup; "Edit profile" works; sign-out always confirms
- [x] "All words" screen (`/words`) so words outside decks are reachable
- [x] l10n now generated into `lib/l10n` (`synthetic-package: false`)

### Verification (2026-11-09)

```
dart format lib test   → formatted
flutter analyze        → No issues found
flutter test           → 94/94 passed (was 40/42)
tsc --strict (Edge Functions, Deno shim) → OK
```

### Follow-ups (need project access)
- `supabase db push` for migration `20261109000001`
- `supabase functions deploy generate-explanation evaluate-answer generate-question`
- Confirm the `evaluate-answer` model id (`gpt-5.6-luna`) exists for the account

## Phase 24 — Word levels recalibrated: one judge, an absolute scale (2026-12-03)

Reported: the Spanish and Japanese decks hold mostly basic words, yet many
Spanish words sat at B1–B2, while some rare English words were at A1. Cause:
`gpt-4o-mini` judged each list of 50 on a curve, spreading it over the
scale, and two judges (`generate-explanation`, `classify-word-levels`)
meant two calibrations (docs/LISTENING.md, "Calibration"; BACKLOG
DECISION-14).

- [x] One judge: `classify-word-levels` only, now `gpt-5.6-luna`
      (`reasoning_effort: "low"`); `generate-explanation` no longer asks for
      or writes `cefr_band`
- [x] `WORD_LEVEL_RULE`: an absolute scale — each word judged on its own
      against the anchors, never against the rest of the list, no spreading;
      anchor words for every band in English, Spanish and Japanese (none
      from a learner's decks)
- [x] At most 20 words per model call (`CLASSIFY_BATCH`): a request of up
      to 50 is split and its calls run side by side; the app sends 20 per
      call (`WordLevelService.maxWords`)
- [x] Each level is written on its own word, only while it keeps the
      spelling and language it was classified under; only a write that
      failed everywhere fails the request (a word edited meanwhile does not)
- [x] Migration `20261203000003`: trigger `vocabulary_items_reset_level`
      clears the level on a new spelling or language; every band cleared
      once
- [x] App: `wordLevelAutoTagProvider` queues on every change of the word
      list (new and edited words included), once per spelling and language
      in an app run; Phase 23's `AiContentNotifier` hook is gone; the queue
      makes three calls at a time, a session start six

### Verification (2026-12-03)

```
dart format --set-exit-if-changed lib test → 0 changed
flutter analyze        → No issues found
flutter test           → 356/356 passed (word level tests rewritten: queue of
                         20 × 3, stop after a failure, new words, edited words)
deno check / lint      → clean (39 files)
deno test --allow-env supabase/functions → 118 passed (4 new)
migrations             → all 21 applied to a throwaway supabase/postgres
                         17.12 container, the three 20261203 ones twice;
                         same word keeps its level, a new spelling, a new
                         language, or word and level written together clear
                         it; the recalibration clears every band
```

### Deployed (2026-12-03)
- [x] `git push` main (with Phase 22's fix and Phase 23)
- [x] `supabase functions deploy classify-word-levels generate-explanation`
      (v2, v12): the downloaded sources match the commit; anonymous calls
      get 401
- [x] `supabase db push --remote` — migration `20261203000003`; the history
      matches the repo (21 migrations); all 447 bands cleared. Before, A1 …
      C2: English 2 · 5 · 9 · 62 · 139 · 6, Spanish 5 · 48 · 41 · 24 · 1 · 0,
      Japanese 71 · 30 · 3 · 1 · 0 · 0
- [x] Re-tagged by the app (20:04, all 447): English 0 · 6 · 7 · 105 · 102
      · 3, Spanish 11 · 43 · 60 · 5 · 0 · 0, Japanese 95 · 9 · 1 · 0 · 0 · 0

## Phase 23 — Every word gets a level (2026-12-03)

Superseded the same day by Phase 24: the explanation no longer brings the
level, and one queue on every word-list change replaces both hooks below.

Until now only the listening tab and a session start sent words without a
level to `classify-word-levels`, and only deck words. Now every word has
one (docs/LISTENING.md, "Word level"):

- [x] New words: the explanation brings the level; when it does not (no
      valid band in the reply, or the explanation failed) the word is
      queued right away (`AiContentNotifier`)
- [x] At sign-in the home shell watches `wordLevelAutoTagProvider`: every
      word still without a level — in a deck or not — is queued once per
      account and app run. The listening tab no longer queues words itself
- [x] Production backfill: the 46 words left without a level (the lost last
      call of Phase 22's first run, plus 2 words without a deck) were
      classified by WORD_LEVEL_RULE and written where `cefr_band` was still
      NULL — A1 27, A2 3, B1 1, B2 2, C1 12, C2 1. The local `.env` has no
      OpenAI key, so not by the function's model; all 447 words have a
      level now
- [x] `flutter test` 356/356 (4 new)

## Phase 22 — Listening × decks: a deck word in every sentence (2026-12-03)

Listening v2 (docs/LISTENING.md, "Deck words (v2)"): every sentence is
built around one of the learner's deck words, and the listening tab offers
only the languages of the learner's decks. Word study and listening meet
only in what is heard: no word practice inside listening, and listening
still never writes `memory_states`. Decisions: BACKLOG DECISION-13 … 15.

- [x] Word level: `vocabulary_items.cefr_band` (1–6 = A1–C2, migration
      `20261203000001`); `generate-explanation` assigns it with the
      explanation (shared `WORD_LEVEL_RULE`); new Edge Function
      `classify-word-levels` tags up to 50 untagged words per call;
      `WordLevelBackfill` sends untagged deck words from the listening tab
      in the background; the client never writes the band
- [x] Domain (pure Dart, unit-tested): `ListeningWordPicker` — languages
      offered, word pool, only words tagged at or below the learner's level
      (`eligible`, fixed when the session starts), tickets = study recency ×
      recently heard, weighted draw (unused words first, then every word in
      turn, never twice in a row)
- [x] `generate-listening-item`: optional `vocabulary_id` (the caller's own
      word; 404 / 400 otherwise); static prompt rules for the learner's
      word; `target_form` / `target_display_form` located in the text; the
      retry also asks for a missing word and keeps the reply that has it;
      still missing → 422. `listening_items.vocabulary_id` (on delete set
      null, partial index) and `target` (migration `20261203000002`)
- [x] App: the session reads the pool (untagged words tagged first, up to
      20 s) and the words of the last 10 items, keeps the words at or below
      the shown level, picks one per item (the first and each prefetch),
      tries one other word after a 422, stops with
      `NoListeningWordsException` without words (naming the level; Back
      only); the result underlines the word. Listening tab: language chips
      from the decks (the last language first), empty state with a way to
      the decks, Auto topic first; no word counts — which words come up
      follows from the level
- [x] Strings (en/ko): topicAuto, listeningNoWords*, listeningGoToDecks
- [x] Revised the same day: the first version only gave words above the
      level fewer tickets (and told the generator the word could be above
      the level); now such words never come up (BACKLOG DECISION-15)

### Verification (2026-12-03)

```
dart format --set-exit-if-changed lib test → 0 changed
flutter analyze        → No issues found
flutter test           → 320/320 passed (37 new: 14 word picker, 9 session,
                         6 listening tab and session screen, 2 word source,
                         5 word levels, 1 model)
deno check / lint      → clean (39 files)
deno test --allow-env supabase/functions → 113 passed (27 new)
migrations             → all 19 applied to a throwaway supabase/postgres
                         17.12 container (storage schema stubbed), the two
                         new ones twice; cefr_band 7 rejected; deleting a
                         word keeps its item (vocabulary_id NULL, target kept)
```

Not verified: the three changed or new prompts against the models (no
OpenAI calls were made), the tab and the underline on a device.

### Merged with fix/memory-model-v2 (2026-12-03)
- [x] Phases 20 and 21 below came in with the merge. `generate-explanation`
      keeps a learner-edited definition (Phase 20) and assigns `cefr_band`:
      the band goes with the rest of the content either way
- [x] Resume (Phase 21) keeps the deck words:
      `ListeningSessionProgress.sessionWords` holds the word of each sentence
      shown (a sentence prepared but never heard does not count); a resumed
      session draws from the words at or below the level it started at
- [x] `flutter test` 347/347, `deno test` 113 passed, check / lint clean

### Deployed (2026-12-03)
- [x] `supabase db push --remote` — migrations `20261203000001`,
      `20261203000002`; the history matches the repo (20 migrations)
- [x] `supabase functions deploy classify-word-levels generate-listening-item`
      (v1, v3), then `generate-explanation` (v11) after the merge: production
      ran Phase 20's version, which main alone would have undone. All three
      verify JWTs; anonymous calls get 401

### Fix: the first session after the update found no word (2026-12-03)

Reported from a device: "No deck words in Spanish for listening". Production
data (read-only): all 119 Spanish deck words tagged (A1 5, A2 48, B1 41,
B2 24, C 1), Spanish listening level A1. The tab had queued all 444 deck
words of three languages, tagged one call of 50 after another (11:43:47 →
11:44:58); the session waited 20 s in that queue, before the five A1 words
had their level, and said "add easier words" without a retry. (The last
call of that run, 44 old English and Japanese words, never came back; they
are retried on the next app run.)

- [x] `WordLevelBackfill.tagNow`: a session start sends its own language's
      untagged words right away, up to four calls of 50 in parallel; a word
      already in a call is waited for, and the queue skips words already
      sent
- [x] `classify-word-levels` also returns the bands the requested words
      already had, so an app whose copy of the words is behind learns them
- [x] Words still without a level → `NoListeningWordsException
      (stillLevelling)`: "Your … words are still getting their levels. Try
      again in a moment." with Retry
- [x] `flutter test` 352/352 (5 new), `deno test` 114 passed (1 new),
      check / lint clean

### Follow-ups
- Spot-check the AI word levels per language (Japanese and Chinese
  especially): they now decide when a word may come up
- Try sessions with real deck words per language: Japanese conjugations,
  long phrases, the Auto topic

## Phase 21 — Resume an interrupted listening session (2026-12-01)

Like the review's "continue previous session": a listening session cut off
by closing the screen or the app can be picked up again.

- [x] `ListeningSessionProgress` in `CacheService` (user-scoped, 24 h):
      config, scores, session errors, level, the unanswered sentence
- [x] `ListeningSessionNotifier.saveProgress / resume / savedProgress /
      clearProgress`; saved after every answer and on pause / close
- [x] `ListeningRepository.signAudioUrl`: a resumed sentence gets a fresh
      signed URL (the original expires after 6 h)
- [x] Session screen: "continue / start new" dialog for the same language
- [x] Strings (en/ko): listeningResumeTitle, listeningResumeMessage

### Verification (2026-12-01)

```
dart format            → formatted
flutter analyze        → No issues found
flutter test           → 307/307 passed
```

## Phase 20 — Edit a word's definition (2026-11-30)

The AI definition is the reference reviews grade against, so a learner can
now rewrite it when theirs fits better (e.g. "no fue hasta A que B" →
"A하고 나서야 비로소 B했다").

- [x] Edit word screen: a Definition field (shown once the word has one,
      required), saved with the spelling / language
- [x] `VocabularyItem.definitionEdited` (column `definition_edited`):
      `updateWord(item, definition:)` marks a changed definition as the
      learner's; renaming keeps it and regenerates only the rest
- [x] `generate-explanation` keeps an edited definition, and skips its write
      when the learner rewrote the definition while it was generating
- [x] Strings (en/ko): definitionRequired, definitionEditHelper

### Verification (2026-11-30)

```
dart format lib test   → formatted
flutter analyze        → No issues found
flutter test           → 295/295 passed
deno test              → not run (Deno not installed locally)
```

### Deployed (2026-11-30)
- [x] `supabase db push` — migration `20261201000001` (saving a word sends
      `definition_edited`; without it the save failed with PGRST204)
- [x] `supabase functions deploy generate-explanation`

## Phase 19 — Listening practice (2026-11-30)

The second learning feature (docs/LISTENING.md): pick a language and a
topic, hear one or two sentences at your level spoken by a native-accent
voice, write what you understood in your own language or the target
language, get partial credit per piece of meaning; the level adapts after
every answer. Decisions: BACKLOG DECISION-9 … 12.

- [x] Domain (pure Dart, unit-tested): `ListeningLevelService` — Elo-style
      ability 1.0–6.99 (A1–C2), items at the learner's ability (≈ 75 %
      expected), K 0.5 → 0.15 (0.3 after a 30-day break), replays / slow
      playback discount the difficulty, shown band with 0.15 hysteresis,
      spec per difficulty (sentences, length in words or characters, pace),
      weak spots → every third item practises one; `ListeningScoring` —
      weighted unit verdicts, dictation match (WER/CER) for target-language
      answers; models `ListeningItem`, `ListeningEvaluation`,
      `ListeningProfile`, `ListeningSpec`, `ListeningAttempt`, enums
- [x] Data: `SupabaseListeningRepository` (profile, recent error types,
      `record_listening_attempt` RPC), `ListeningAiService` (2 Edge
      Functions), `AudioplayersListeningPlayer` (new dependency
      `audioplayers` 6.8.1; plays the signed Storage URL, 0.75× slow play)
- [x] App: Listening tab (language, level card or start band, topic presets
      + custom, 5 / 10 sentences) and session screen (auto-play, replay,
      slow, answer or "I don't know", result with original / translation /
      units ✓△✗ / misheard / feedback / level change, summary). The next
      item is generated while the current one is answered
- [x] `StepPage` and `BusyView` moved from the review screen to
      `shared/widgets` and used by both features
- [x] Supabase: migration `20261130000001_create_listening.sql` (3 tables
      with RLS, `record_listening_attempt`, private `listening-audio`
      bucket); Edge Functions `generate-listening-item` (gpt-5.6-luna
      strict JSON, length check + one retry, Gemini 3.8 Flash TTS, Storage,
      signed URL) and `evaluate-listening` (per-unit verdicts, fixed error
      types); `_shared/tts.ts` (Gemini Interactions API, style metadata for
      pace, regional voice catalog)
- [x] Strings (en/ko): navListening, listening*, cefr*, topic*

### Verification (2026-11-30)

```
dart format --set-exit-if-changed lib test → 0 changed
flutter analyze        → No issues found
flutter test           → 283/283 passed (74 new: 54 domain, 15 notifier, 5 widget)
deno check / lint      → clean (32 files)
deno test --allow-env supabase/functions → 86 passed (56 new)
migration              → applied twice to a throwaway supabase/postgres
                         17.12 container; RPC, clamps and RLS exercised
live TTS (Gemini)      → ja / es / en through _shared/tts.ts, 4–6 s per call
```

### Live TTS calibration (2026-11-30, paid key)

Through `_shared/tts.ts`, one sentence per language:

| Pace | Japanese | Spanish | English (one step slower) |
|---|---|---|---|
| slow | 3.4 chars/s | 96 wpm | 99 wpm |
| moderate | 4.0 chars/s | 114 wpm | 120 wpm |
| natural | 5.2 chars/s | 171 wpm | 189 wpm |
| fast (C2 only) | 7.2 chars/s | 223 wpm | 255 wpm |

- [x] Moderate is now "calm and unhurried" (the earlier wordings were as
      slow as slow); fast is "lively, quick conversational pace" (the
      earlier one gave English 350 wpm) and only used from d 6.0 (C2)
- [x] English voices speak 213–290 wpm with no style, so English uses the
      next slower style; the two fastest English voices (achird, callirrhoe)
      were replaced by despina and schedar
- [x] 12 generated sentences transcribed back by `gemini-3.8-flash`:
      verbatim, the style is never spoken
- [x] Billing works (past the Free Tier's 10 requests a day); 3 parallel
      calls hit the per-minute limit, sequential calls do not — fine for one
      learner (the app makes at most 2 at once)

Not verified: the OpenAI prompts of the two new functions against the
model (no OpenAI calls were made), playback on devices.

### Follow-ups (need project access)
- `supabase db push` (migration `20261130000001`)
- `supabase secrets set --env-file supabase/functions/.env` (GEMINI_API_KEY)
- `supabase functions deploy generate-listening-item evaluate-listening`
- Try a real session per language (OpenAI prompts, device playback)

## Phase 18 — Review undo: take back the last answer (2026-11-20)

A slip in a review (wrong button, typo, misheard voice answer, "next"
tapped before reading) used to stick: the word was graded and scheduled as
answered. The review app bar now has an undo button (↶, "방금 한 답
되돌리기"), always in the same place, disabled when there is nothing to
take back.

- [x] `ReviewNotifier.undo` / `ReviewUiState.canUndo`: meaning input →
      "Do you know this word?"; translation input → meaning input (the same
      exercise follows, no AI call); a graded answer — or the previous
      word's, until the current one is answered — → the step it was given
      on, the answer back in the field with the cursor at the end
- [x] The undone review's memory state is restored (local map, server);
      per-word save chain so the undo never overtakes the review it takes
      back; a review queued offline is dropped from the queue
- [x] One level: answering the next word makes the previous answer final.
      Its `review_results` row and error patterns are recorded only then
      (or at session end / app background / screen close) — history stays
      append-only and slips never reach it, nor the "patterns to watch"
- [x] Never while the AI works, from the error view or after the session
- [x] New string (en/ko): undoLastAnswer

### Verification (2026-11-20)

```
dart format --set-exit-if-changed lib test → 0 changed
flutter analyze        → No issues found
flutter test           → 209/209 passed (14 new: 12 notifier, 2 widget)
```

## Phase 17 — Memory model v2: honest memory levels (2026-11-20)

The dashboard showed 338 of 390 reviewed words as "critical" (위험). Live
data: 246 had never been recalled (mostly "I don't know" on first sight),
78 were recalled once and merely due, 14 were real lapses.

- [x] A correct answer always leaves a word good or strong:
      `peakStrength(interval)` 1–21 days → 0.70–0.80 (good), 21 days–1 year
      → 0.80–1.0 (strong). The old scale put a first recall at exactly 0.30,
      the weak/critical boundary, so any decay made it critical the minute
      it was due
- [x] Strength holds through the due day, then decays ×0.9 per interval
      overdue (good → weak → critical over days to months)
- [x] New level **learning** (학습 중): reviewed but never recalled — not
      counted as critical. `MemoryService.readingOf` → `MemoryReading`
      (`MemoryLevel` + strength) drives the dashboard, word list and detail
- [x] A correct answer after a miss is the first recall even before the
      word is due again (used to stay critical until the next day)
- [x] Misses before a word was ever recalled no longer lower the ease
      factor (live data: never-recalled words had sunk to EF 1.30–1.96)
- [x] Due dates are learning days (04:00 local), so reviewing earlier in
      the day than last time still finds a word due
- [x] Review queue priority uses the current (decayed) strength
- [x] Never-reviewed words show no memory bar in word lists; percentages
      round down so a level's bound shows only once reached
- [x] Migration `20261120000001_memory_model_v2.sql`: 20 words whose
      recalled meaning the pre-11-16 rule graded as a miss count as
      recalled; EF 2.5 back for never-recalled words; stored
      strength/stage on the new scale

### Verification (2026-11-20)

```
dart format lib test   → OK
flutter analyze        → No issues found
flutter test           → 194/194 passed
```

The migration was dry-run read-only against the linked project (step 1:
20 rows, step 2: 0, step 3: 227, step 4: 390).

## Phase 16 — Writing practice after a wrong answer (2026-11-15)

After "I don't know" (explanation) and after a failed meaning answer, the
single "next" button is replaced by a choice: **Move on** / **Write a
sentence** (그냥 넘어가기 / 문장 만들기).

- [x] "Write a sentence" reuses the translation exercise (`generatingTranslation`
      → `translationInput` → `evaluatingTranslation`) with
      `ReviewUiState.isPractice`, then shows the new `showPracticeResult` view
- [x] Practice is feedback only: the word was already graded as a miss, so
      there is no second SM-2 update, no extra `review_results` row and no
      change to the session's correct count. Detected patterns are still
      persisted (they feed later AI feedback)
- [x] After a failed meaning answer the exercise prefetched while typing is
      reused; after "I don't know" it is generated on demand (no prefetch, so
      learners who move on cost no AI call)
- [x] Practice can be left from the input view ("Move on", text and voice);
      a half-typed sentence is cleared. Generation failure → error view with
      Retry (back to the choice) / Skip word (`PracticeUnavailableException`)
- [x] Not offered without AI content (`canPractice`): the old single button
      is shown instead
- [x] New strings (en/ko): moveOn, writeASentence, writingPractice,
      practiceNotGraded, errorPracticeUnavailable

### Verification (2026-11-16)

Pinned Flutter 3.29.3 (FVM), fresh worktree of each commit, CI steps:

```
dart format --set-exit-if-changed lib test → 0 changed (after gen-l10n)
flutter analyze        → No issues found
flutter test           → 168/168 passed (11 new: 7 notifier, 4 widget)
```

A fresh checkout's `flutter pub get` generates the l10n files before the
package config exists, in the newer "tall" style, which then fails the
format check. CI and `make dev` now run `flutter gen-l10n` once more after
`pub get`, which restores the committed output.

## Phase 15 — Japanese: kanji readings everywhere, word-usage check (2026-11-12)

Reported: kanji in explanations/feedback came without readings, and a
translation that contained the target kanji was graded "word not used".

Root cause (verified on production data): 100 imported Japanese words are
stored as `language = 'ja'` (also `en`, `es`), while the Edge Functions only
recognised `"Japanese"`. For those words:
- `evaluate-answer` used the alphabetic `\b…\b` regex, which can never match
  kanji/kana → every answer was "NOT FOUND", and the prompt told the model
  to "trust this verification completely" → feedback such as "목표 단어
  「思う」는 사용되지 않은 것으로 처리" for the answer "…思う".
- `generate-explanation` skipped the kanji reading rule and wrote IPA
  (`/byōin/`) as the pronunciation; most imported words only had a
  definition, so no reading was ever shown.

- [x] `_shared/language.ts`: ISO codes → names in all three functions;
      migration `20261112000001` renames stored codes (skips the one word
      that already exists under the name: `adjacent`)
- [x] `_shared/word_usage.ts`: Japanese check recognises inflections
      (思う→思った, 働く→働いて, 高い→高かった, 勉強する→勉強した, 食べる/見る)
      and ignores spacing/width/reading annotations; Unicode word boundaries
      for alphabetic languages (`café`, `sí` never matched)
- [x] A "not found" is no longer stated as fact: the model re-reads the
      answer (other inflections, kana spelling) before calling the word missing
- [x] `evaluate-answer`: feedback, weak_point and patterns annotate every
      kanji word with its reading (shared `kanjiReadingRule`)
- [x] `generate-question`: the question stays free of readings (`word_hint`
      is always the stored word)
- [x] App: Japanese content without a kana pronunciation is regenerated once
      (review prefetch, "don't know", word detail; falls back to the old
      content on failure); reading shown under the word on the "wrong
      answer" and result screens; kana-only words no longer repeat
      themselves; TTS/STT locale also for `ja`-coded words

### Verification (2026-11-12)

```
flutter analyze        → No issues found
flutter test           → 139/139 passed
node --test supabase/functions/_shared/word_usage_test.ts → 9/9 passed
tsc --strict (Edge Functions, Deno shim) → OK
```

### Follow-ups (need project access)
- `supabase db push` for migration `20261112000001`
- `supabase functions deploy evaluate-answer generate-explanation generate-question`

## Phase 14 — App logo (2026-11-12)

New logo from `assets/logo/logo.svg` + `assets/logo/icon.png`.

- [x] Launcher icons (Android + iOS) regenerated from `icon.png`: corners
      filled (source had black corners and edge specks), Android adaptive
      foreground fitted to the 66/108 safe zone with no extra inset, themed
      (monochrome) icon added; adaptive background `#FDFAFA` (icon's own
      background)
- [x] In-app `BrandMark` now draws the book symbol from the SVG paths;
      `BrandWordmark` / new `BrandLockup` use the logotype (Nunito Black,
      bundled, SIL OFL); `BrandPulse` animates the recall arc
- [x] Sign-in leads with the stacked logo; sign-up / profile setup show the
      mark above the title; dashboard app bar and hero, settings footer and
      session-complete screen use the new mark
- [x] Verified with rendered previews; `flutter analyze` clean,
      `flutter test` 132/132
- [x] App icon redone without the logotype: symbol only, rendered from
      `logo.svg` by `tool/generate_app_icons.py` (adaptive background now
      `#FFFDFC`); dashboard app bar shows the logotype only and the review
      hero card no longer carries the mark

### Follow-ups
- Android/iOS native splash is still white (consider flutter_native_splash
  with the mark on `#FFFDFC`)
- Web / Windows / macOS icons are still the Flutter defaults

## Phase 13 — Visual redesign: "brand intersection" (2026-11-09)

Whole-app UI/UX redesign on the huemint palette
`#FFFDFC · #4E3029 · #B23B40 · #73C09C` (see docs/DESIGN_SYSTEM.md).

- [x] Tokens: paper/cocoa/crimson/mint + derived surfaces, text, tones
      (`AppTone`), memory scale crimson → ochre → lichen → mint
- [x] Typography: bundled Fraunces serif for words/numerals; component
      themes derive text styles from the merged text theme
- [x] Full component theme (pill buttons, filled inputs, nav bar, chips,
      sheets, dialogs, snackbars, slider, radio, tooltips)
- [x] New shared components: BrandMark/BrandPulse, AppEmptyState, AppNotice,
      ScoreRing, SectionLabel, TagPill, word-content widgets
- [x] Login/sign-up/profile setup on a shared `AuthScaffold` with the brand
      mark; dashboard cocoa hero with due count, serif stats and a
      "memory health" distribution bar; deck/word lists as sand cards with
      language-coded avatars; extended FABs hidden while lists are empty
- [x] Review: progress bar in the app bar, centred flash card, "know / don't
      know" as mint / crimson tiles, pinned primary actions, animated score
      ring with verdict, brand-mark loading state
- [x] Review options moved from a dialog to a bottom sheet
- [x] New strings (en/ko): greetingName, dueNowLabel, memoryHealth,
      addFirstWord, addWordHelper, answerIncorrect, verdictPass, verdictFail

### Verification (2026-11-09)

```
dart format lib test   → formatted
flutter analyze        → No issues found
flutter test           → 132/132 passed (after concurrent behavioural fixes)
```

Rendered previews of every main screen with the real theme and fonts were
reviewed (fixed: button/app-bar text losing the font family, collapsed
memory-health bar, missing IPA glyphs in the serif, invisible hero icon).

### Follow-ups
- ~~Regenerate launcher icons~~ — done in Phase 14
- Android/iOS native splash still white

## Phase 12b — Fixes from an independent review (2026-11-09)

An independent read-only review of Phase 12 found 12 issues; each was
verified against the code (and library sources) and fixed with a regression
test.

- [x] An offline token-refresh failure (gotrue emits it as a stream *error*
      while keeping the session) was read as "signed out": the cache was
      wiped and the user sent to first-run profile setup. `currentUserProvider`
      now reads gotrue's `currentUser`.
- [x] Router: a failed or reloading profile fetch (which still carries the
      signed-out `null`) no longer counts as "missing profile";
      `/profile-setup` requires a session.
- [x] Review screen: outgoing views are no longer remounted on every
      transition (voice views re-spoke words, fields re-grabbed focus) —
      shared `PhaseSwitcher` layout; also used by the word-added screen.
- [x] Voice yes/no: "I don't know", "모르겠어요", "不知道", "no sé" were read as
      "yes" (substring match) → `parseKnowsWordAnswer` checks negations first.
- [x] Voice: the previous step's transcript could be submitted as the next
      answer (cleared when a new prompt is spoken).
- [x] Renaming a word while its explanation was generating kept the old
      word's content (forced regeneration now runs after the pending one;
      the Edge Function skips the write if the word changed).
- [x] A single failed profile fetch broke reviews and AI generation until
      restart (`readNativeLanguage` falls back to the default and retries).
- [x] Saving the edit screen could wipe AI content that arrived after it
      opened; its delete button stayed disabled on first load; deleting left
      a lone page outside the tab shell.
- [x] Closing the review screen while AI content was generating threw
      "used after dispose"; dismissing the resume dialog with Back deleted
      the saved progress; a double tap on "Practice now" requested two
      exercises.

### Verification (2026-11-09, after Phase 12b and Phase 13)

```
flutter analyze        → No issues found
flutter test           → 132/132 passed
tsc --strict (Edge Functions, Deno shim) → OK
```
