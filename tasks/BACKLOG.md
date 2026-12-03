# UnEbb Backlog — Open Decisions & Future Work

---

## CRITICAL — Must Resolve Before Implementation

These are specification gaps or conflicts that block implementation.

---

### [DECISION-1] Memory Strength Update Formula

**RESOLVED 2026-09-29** — Option D (custom formula):

```
target = isCorrect ? (0.5 + overallScore × 0.5) : (overallScore × 0.25)
strength = prev + (target − prev) × 0.35
if isCorrect && consecutiveCorrect > 1:
  strength += clamp((consecutiveCorrect − 1) × 0.02, 0.0, 0.08)
strength = clamp(strength, 0.0, 1.0)
```

Correct answer pulls strength toward [0.5, 1.0]; incorrect toward [0.0, 0.25].
Correctness threshold: overallScore >= 0.6.
MEMORY_MODEL.md updated.

---

### [DECISION-1-original] Memory Strength Update Formula

**Blocks**: Phase 3 (Domain Layer), specifically `MemoryService.updateMemoryStrength()`

**Problem**: `docs/MEMORY_MODEL.md` lists the inputs to the update function but provides no algorithm.

Inputs defined:
- previous memory strength
- AI evaluation score (overallScore)
- response correctness (correct / incorrect)
- elapsed time since last review
- consecutive correct answers
- previous review count

**Question**: What formula produces the new memory strength from these inputs?

**Options to consider**:
- A) Simple weighted average: `new = prev * decay + overall_score * weight`
- B) Additive correction: correct → `strength + delta`, incorrect → `strength - delta` (scaled by score)
- C) SM-2-style interval multiplier applied to strength
- D) Custom formula defined by the team

**Action required**: Define and document the formula in `docs/MEMORY_MODEL.md` before Phase 3 begins.

---

### [DECISION-2] `recall_probability` Purpose and Calculation

**RESOLVED 2026-09-29** — Option A (MVP): `recall_probability` is set equal to `memory_strength` at update time. Column is retained in DB to enable future Ebbinghaus time-decay (Phase 11+). Domain model keeps the field but it mirrors memory_strength for now.

---

### [DECISION-2-original] `recall_probability` Purpose and Calculation

**Blocks**: Phase 2 (migrations) and Phase 3 (domain model)

**Problem**: `docs/DATABASE.md` has a `recall_probability` column in `memory_states`, but `docs/MEMORY_MODEL.md` has no mention of it. It is unclear if this is distinct from `memory_strength` or how it is calculated.

**Question**: What is `recall_probability`?

**Options**:
- A) Alias for `memory_strength` — remove duplicate column
- B) A time-decayed probability calculated from `memory_strength` and `last_reviewed_at` (e.g. Ebbinghaus decay applied at query time)
- C) A separate stored value updated at each review

**Action required**: Define in `docs/MEMORY_MODEL.md` and align with `docs/DATABASE.md`.

---

### [DECISION-3] `AiEvaluation.stage` Field Conflict

**RESOLVED 2026-09-29** — Option A: `stage` removed from `AiEvaluation`. Stage is always derived by `MemoryService.stageFromStrength()`. DOMAIN.md updated.

---

### [DECISION-3-original] `AiEvaluation.stage` Field Conflict

**Blocks**: Phase 3 (domain model), Phase 8 (review feature)

**Problem**: `docs/DOMAIN.md` lists `stage` as a field on `AiEvaluation`. `docs/AI_EVALUATION.md` explicitly states:

> "The LLM must NOT determine review schedules" and "The LLM should NOT determine the user's final memory stage."

The structured output example in `docs/AI_EVALUATION.md` has no `stage` field.

**Question**: Should `AiEvaluation` have a `stage` field?

**Options**:
- A) Remove `stage` from `AiEvaluation` domain model — stage is always derived by `MemoryService` from the score (consistent with AI_EVALUATION.md)
- B) Keep `stage` as a computed field on the Flutter side after evaluation is received — not from the LLM
- C) Add a `suggestedStage` that the LLM proposes but the app may override

**Recommendation**: Option A — remove `stage` from `AiEvaluation`. Stage is calculated by `MemoryService`. `AiEvaluation` should only carry scores and feedback.

**Action required**: Update `docs/DOMAIN.md` to remove `stage` from `AiEvaluation`, or document explicitly what it represents.

---

### [DECISION-4] `VocabularyItem.definition` and `.explanation` Origin

**RESOLVED 2026-09-29**: All AI fields stored on `vocabulary_items` row as nullable columns. User provides only `word` + `language`; AI fills definition, explanation, usage, examples, synonyms, collocations, common_mistakes. No manual override in MVP. DOMAIN.md and DATABASE.md updated.

---

### [DECISION-4-original] `VocabularyItem.definition` and `.explanation` Origin

**Blocks**: Phase 6 (Vocabulary Feature), Phase 7 (AI Explanation)

**Problem**: `docs/DOMAIN.md` has `definition` and `explanation` as fields on `VocabularyItem`. It is unclear if these are:

- User-provided at word creation
- AI-generated when a word is added
- A mix (user types word, AI fills the rest)

**PRODUCT.md** says: "For each word AI can generate: definition, Korean explanation, usage, example sentences..."

**Questions**:
1. Are `definition` and `explanation` the only fields stored on `vocabulary_items`? Or are `usage`, `examples`, `synonyms`, `collocations`, `common_mistakes` also stored?
2. If AI generates them, are they stored on the `vocabulary_items` row or in a separate table?
3. Can a user manually override the AI-generated content?

**Action required**: Decide what AI-generated content is persisted and update `docs/DOMAIN.md` and `docs/DATABASE.md` accordingly.

---

### [DECISION-5] Edge Function API Contracts

**RESOLVED 2026-09-29**: Contracts finalised as in PLAN.md with error handling: `{ error: string }` on 400/500. Both functions validate input and return structured JSON.

---

### [DECISION-5-original] Edge Function API Contracts

**Blocks**: Phase 7 (AI Explanation), Phase 8 (Review Feature)

**Problem**: `docs/ARCHITECTURE.md` and `docs/AI_EVALUATION.md` specify that OpenAI calls go through Edge Functions, but no Edge Function signatures are defined.

**Functions needed**:

**`generate-explanation`**
- Request: `{ word: string, language: string }`
- Response: `{ definition, explanation, usage, examples[], synonyms[], collocations[], common_mistakes[] }`
- Error handling: ?

**`evaluate-answer`**
- Request: `{ word, definition, user_answer, answer_type, previous_weak_points? }`
- Response: `{ meaning_score, usage_score, example_score, grammar_score, overall_score, feedback, weak_point }`
- Error handling: ?

**Action required**: Define full request/response schemas and error codes before implementation.

---

## IMPORTANT — Should Resolve Before Related Phase

---

### [DECISION-6] Auth Methods

**RESOLVED 2026-09-29**: Email + password for MVP.

---

### [DECISION-6-original] Auth Methods

**Blocks**: Phase 5 (Auth Feature)

**Question**: What authentication methods does UnEbb support at MVP?

**Options**: Email + password, Magic link, Google OAuth, Apple Sign-In

**Action required**: Decide before implementing auth screens.

---

### [DECISION-7] Voice STT Service

**Blocks**: Phase 9 (Voice Input)

**Question**: Which STT service is used for voice answers?

**Options**:
- A) OpenAI Whisper via Edge Function (consistent with existing OpenAI usage)
- B) Device-native STT (Flutter `speech_to_text` package — free, offline, no extra backend)
- C) Third-party service

**Note**: Phase 9 is already deferred. Decision not urgent.

---

### [DECISION-8] `ReviewSession.vocabularyItems` Field Type

**RESOLVED 2026-09-29**: `List<VocabularyItem>` — full objects loaded at session start.

---

### [DECISION-8-original] `ReviewSession.vocabularyItems` Field Type

**Blocks**: Phase 3 (domain model)

**Question**: In the `ReviewSession` domain model, is `vocabularyItems` a `List<VocabularyItem>` (full objects loaded at session start) or `List<String>` (IDs fetched on demand)?

**Recommendation**: `List<VocabularyItem>` — load the session batch upfront for offline resilience.

---

## Listening Practice — Decisions (2026-11-30)

See docs/LISTENING.md.

### [DECISION-9] Speech for listening practice

**RESOLVED 2026-11-30** — Server TTS with **Gemini 3.8 Flash TTS**
(`gemini-3.8-flash-tts`, Interactions API) through the
`generate-listening-item` Edge Function; the WAV is stored in Storage and
played from a signed URL.

- Device TTS (`flutter_tts`) was rejected: robotic, too clean (overstates
  real listening ability), and voices are missing on some devices.
- Compared (2026-11 public leaderboards): Gemini 3.8 Flash TTS ranks first
  for Japanese and (Mexican) Spanish and is tied at the top for English
  (VoiceArena); ElevenLabs Eleven v4 is consistently second to fifth and
  cannot control speed. OpenAI's TTS models shut down on 2027-01-06.
- Gemini takes the delivery style separately from the text
  (`speech_metadata.style`), so the level's pace is never read aloud
  (verified by transcribing 12 sentences back). The style ladder was
  calibrated live: Spanish 96 / 114 / 171 / 223 wpm, Japanese 3.4 / 4.0 /
  5.2 / 7.2 chars/s, English (one step slower, its voices are fast)
  99 / 120 / 189 / 255 wpm for slow / moderate / natural / fast; fast is used
  for C2 only. Regional voices from the Extended Voice Library give standard
  accents (Tokyo, Castilian, General American…).
- Cost ≈ $0.001 per sentence ($9 / 1M audio tokens; doubles 2027-01-01).
  The provider sits behind `_shared/tts.ts`.

### [DECISION-10] Listening level model

**RESOLVED 2026-11-30** — Elo-style continuous ability (1.0–6.99 = A1–C2)
with partial-credit scores, in the pure domain service
`ListeningLevelService`. Items are generated at the learner's ability
(≈ 75 % expected); K shrinks with experience; replays/slow playback discount
the difficulty; the shown band has hysteresis. The learner's chosen start
band is only the starting point. Constants are first estimates, to be tuned
with real attempts.

### [DECISION-11] Answer language and grading

**RESOLVED 2026-11-30** — Free: the learner answers in their native
language or the target language; the evaluator detects which. The LLM
classifies predefined meaning units (full / partial / missed) and picks
error types from a fixed list; the app computes the score. Dictation
accuracy (target-language answers) is informational only.

### [DECISION-12] Listening audio storage

**RESOLVED 2026-11-30** — WAV as returned by Gemini (24 kHz mono, ~48 KB/s)
in the private `listening-audio` bucket, per user; 6-hour signed URLs.
Compression and a retention policy are follow-ups (see below).

---

## Listening × Decks — Decisions (2026-12-03)

See docs/LISTENING.md, "Deck words (v2)". Implemented 2026-12-03
(tasks/PROGRESS.md, Phase 22).

### [DECISION-13] Listening is built from the learner's decks

**RESOLVED 2026-12-03** — Every listening sentence contains one word from
the learner's decks in the session language. Only the languages of decks
that hold words are offered. Word study and listening meet only in *what is
heard*. Listening gets no word-practice features (no word quiz, review
button, per-word verdict or word statistics) and still never writes
`memory_states`.

- Only words tagged at or below the learner's level come up (the level
  shown when the session starts), so the whole sentence stays at the level.
  No such word → the session says so (Back only); the tab itself shows no
  word counts. The item's difficulty is not adjusted for the word, so the
  ability adapts to sentences that hold the learner's own words, which is
  what is practised.
- Priority when the constraints conflict: word = level > weak-spot focus >
  topic. The new default topic is "Auto".
- Not in v2: choosing single decks, words without a deck.

### [DECISION-14] A level per word

**RESOLVED 2026-12-03, revised the same day** — `vocabulary_items.cefr_band`
holds 1–6 = A1–C2, the listening scale, for every language. One LLM judge
assigns it: `classify-word-levels` (`gpt-5.6-luna`), on an absolute scale
with anchor words per band, at most 20 words per model call. A new spelling
or language clears it (database trigger) and the app has the word tagged
again. It decides which words may come up: only those at or below the
learner's level, and an untagged word waits for its tag.

- Rejected: letting the generation LLM choose among candidate words. The
  choice could not be explained or tested, and it breaks the rule that the
  app decides what is practised and the LLM only writes.
- Rejected: manual tagging, and per-language frequency lists (data to
  maintain for ten languages).
- Rejected after use (first version): the level as one more field of
  `generate-explanation` (`gpt-4o-mini`), plus a backfill sending lists of
  50. The lists were graded on a curve (an easy Spanish deck spread up to
  B2, rare English words at A1), and two judges meant two calibrations. All
  bands were cleared once and assigned again (docs/LISTENING.md,
  "Calibration").

### [DECISION-15] Which deck word a sentence contains

**RESOLVED 2026-12-03, revised the same day** — The pure domain service
`ListeningWordPicker` first keeps the words tagged at or below the
learner's level, then draws one by a weighted lottery: tickets = study
recency (×2 when reviewed within 7 days, ×1 earlier, ×½ never) × recently
heard (×½); unused words first, then every word in turn, never twice in a
row. Recently studied words come up soon, and harder words join as the
listening level rises. The constants are first estimates.

- Rejected (the first version): giving words above the level fewer tickets
  (2 one band above, 1 further) instead of leaving them out. It still put
  hard words into low-level sentences, and the tags exist to prevent that.
- Rejected: always the top score (the same few words every session).
- Rejected: weak words first, which turns listening into word practice (see
  DECISION-13).

---

## FUTURE — Post-MVP

- Listening: voice answers (STT); add unknown words from a sentence to a
  deck; compressed audio (Opus/MP3) and audio retention; a shared item bank
  across learners (cuts TTS/LLM cost per learner); manual level reset and a
  listening statistics screen; tune the level-model constants on real data
- Listening deck words (after v2): choose single decks, use words without a
  deck, show a word's level on its card, tune the word-picker constants

These items are acknowledged but intentionally deferred.

- Personalized forgetting rate estimation (per MEMORY_MODEL.md "Important" note)
- Word difficulty estimation per user
- Learning statistics dashboard
- Export / import vocabulary
- Shared word lists
- Multiple languages per session
- Push notification review reminders
