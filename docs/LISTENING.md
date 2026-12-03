# Listening Practice

The second learning feature. The learner picks a language and a topic; the
app plays one or two spoken sentences at the learner's level; the learner
writes what they understood — in their native language or in the target
language — and gets partial credit for each piece of meaning they caught.
The level adapts after every answer.

> **Status (2026-12-03).** The sections up to "App" describe v1
> (2026-11-30). **v2 — deck words** (every sentence is built around one of
> the learner's deck words; only the languages of the learner's decks are
> offered) is described in "Deck words (v2)" below, which states each v1
> behaviour it changes. Both are implemented and deployed (v2 on
> 2026-12-03, tasks/PROGRESS.md, Phase 22).

The split of responsibilities follows docs/AI_EVALUATION.md:

| Decision | Owner |
|---|---|
| How hard the next sentence is (difficulty, length, pace) | **App** — `ListeningLevelService`, deterministic, unit-tested |
| Writing a sentence that meets that spec | LLM (`generate-listening-item`) |
| Speaking it | Gemini TTS (`generate-listening-item`) |
| Which pieces of meaning the answer caught | LLM (`evaluate-listening`) — classification only |
| Score, ability update, level shown | **App** — `ListeningScoring`, `ListeningLevelService` |

---

## Flow

```text
Listening tab: language · topic · session length (· start level, first time)
  ↓
ListeningLevelService.specFor(ability)            → ListeningSpec (app)
  ↓
generate-listening-item (Edge Function)
  1. OpenAI (gpt-5.6-luna, strict JSON): text, translation, meaning units
  2. length check (deterministic), one retry when off
  3. Gemini 3.8 Flash TTS → WAV
  4. Storage upload + listening_items row
  → item + signed audio URL
  ↓
play (replay, 0.75× slow play) → learner types an answer (or "I don't know")
  ↓
evaluate-listening (Edge Function): per-unit verdict, error types, feedback
  ↓
ListeningScoring.score → ListeningLevelService.update → record_listening_attempt (RPC)
  ↓
result: original text, translation, caught/missed units → next item (prefetched)
```

The next item is generated while the learner works on the current one, from
the ability before the current answer (a one-item lag; ability moves in small
steps, so the lag is not noticeable). Generating an item takes ~10 s (LLM
~3–6 s + TTS ~5 s), so only the first item of a session is waited for.

---

## Level model (`lib/domain/services/listening_level_service.dart`)

### Scale

Ability θ and item difficulty d share one continuous scale, **1.0–6.99**:

| Band | A1 | A2 | B1 | B2 | C1 | C2 |
|---|---|---|---|---|---|---|
| Range | 1.0–1.99 | 2.0–2.99 | 3.0–3.99 | 4.0–4.99 | 5.0–5.99 | 6.0–6.99 |

θ is the difficulty the learner understands at about **75 %**: the next item
is generated at d = θ ("desirable difficulty" — hard enough to learn from,
easy enough to keep going).

A first-time learner picks a start band; θ starts at its middle
(B1 → 3.5). There is no profile row until the first answer is recorded.

### Update (Elo-style, partial credit)

```text
expected  E  = 1 / (1 + exp(−(1.7·(θ − d_eff) + ln 3)))     (E = 0.75 when θ = d_eff)
update    θ' = clamp(θ + K·(s − E), 1.0, 6.99)               s = score 0–1
K         K  = 0.15 + 0.35·exp(−n / 10)                      n = answers so far
               (0.50 for a new learner → ~0.28 after 10 → ~0.17 after 30)
               at least 0.30 after 30+ days without practice
```

A learner who picked the wrong start band is corrected within ~5–10 answers.
The constants are starting values, to be tuned with real attempts.

### Effective difficulty (help used)

Replays and slow playback make an item easier, so the update uses

```text
d_eff = max(1.0, d − min(0.45, 0.15·extraPlays) − (slowUsed ? 0.30 : 0))
extraPlays = max(0, plays − freePlays(band))
freePlays: A1–A2 3 · B1–B2 2 · C1–C2 1        (plays include the automatic first play)
```

The score itself is never reduced: it measures understanding.

### Level shown (hysteresis)

`display_band` changes only when θ is 0.15 past a band boundary, so the shown
level does not flicker between two bands:

```text
up   = band(θ − 0.15);  if up > shown → shown = up        ("level up")
down = band(θ + 0.15);  if down < shown → shown = down
```

### Spec for a difficulty (`specFor(d, language)`)

| Band | Sentences | Length (words) at the band start → next band start | Pace |
|---|---|---|---|
| A1 | 1 | 4–7 → 6–10 | slow (d < 2.5) |
| A2 | 1 | 6–10 → 9–14 | slow / moderate (d ≥ 2.5) |
| B1 | 1 | 9–14 → 14–20 | moderate (d < 3.5) / natural |
| B2 | 2 | 14–20 → 18–26 | natural |
| C1 | 2 | 18–26 → 22–30 | natural |
| C2 | 2 | 22–30 | fast |

Lengths interpolate linearly by the fraction of d within its band (rounded),
so difficulty rises smoothly. Japanese and Chinese count characters instead
of words (×2.0 and ×1.5 of the word counts; punctuation and spaces excluded).

Pace thresholds: slow d < 2.5 · moderate d < 3.5 · natural d < 6.0 · fast
(C2 only — fast speech measured at ~1.35× natural, see "TTS").

### Weak spots

The error types of the last 30 answers in the language are counted; the two
most frequent *focusable* types seen at least twice are the learner's weak
spots. Every third item (item sequence number n with n mod 3 = 2, counted over
all answers in the language) asks the generator to include one of them, in
turn. Focusable: `negation`, `tense`, `number`, `proper_noun`,
`subject_object`, `missed_clause`, `intent`, `connected_speech`.

---

## Scoring (`lib/domain/services/listening_scoring.dart`)

Each item carries 2–5 **meaning units** — the pieces of meaning a listener has
to catch (who, what, when, why, negation…). Each is `core` (weight 2) or
`detail` (weight 1). The evaluator only classifies each unit:

| Verdict | Value |
|---|---|
| full | 1.0 |
| partial | 0.5 |
| missed | 0.0 |

`score = Σ weight·value / Σ weight`. "I don't know" scores 0 with every unit
missed and makes no LLM call.

When the answer is in the target language, `transcriptionAccuracy` (1 − word
error rate; character error rate for Japanese/Chinese; case, punctuation and
Latin accents ignored) is shown as an extra figure. It never affects the
score: a correct paraphrase is a correct answer.

### Error types (fixed list — aggregated, so never free text)

`negation` · `tense` · `number` (numbers, times, dates, prices) ·
`proper_noun` · `function_word` (particles, prepositions, articles) ·
`connected_speech` (linking, contractions, reductions) · `unknown_word` ·
`similar_sound` · `subject_object` (who did what to whom) ·
`missed_clause` (a whole part missing) · `intent` (question / request /
suggestion misread)

---

## TTS (Gemini 3.8 Flash TTS)

- Interactions API: `POST https://generativelanguage.googleapis.com/v1beta/interactions`,
  header `x-goog-api-key`, model `gemini-3.8-flash-tts`.
- The text is read **verbatim**; delivery instructions go in
  `annotations: [{type: "speech_metadata", style}]`, never in the text (3.8
  would read them aloud).
- Pace → style (`styleForPace(pace, language)`), measured live 2026-11-30
  (paid key, one sentence per language, the shipped code path):

  | Pace | Style | Japanese | Spanish | English* |
  |---|---|---|---|---|
  | slow | "speaking slowly and clearly" | 3.4 chars/s | 96 wpm | 99 wpm |
  | moderate | "calm and unhurried" | 4.0 chars/s | 114 wpm | 120 wpm |
  | natural | (none) | 5.2 chars/s | 171 wpm | 189 wpm |
  | fast | "lively, quick conversational pace" | 7.2 chars/s | 223 wpm | 255 wpm |

  \* Gemini's General American voices speak a step faster than the others
  (213–290 wpm with no style), so English uses the next slower style for
  every pace: slow "speaking very slowly and clearly, with short pauses
  between phrases", moderate "speaking slowly and clearly", natural "calm and
  unhurried", fast no style. Other languages are not measured and use the
  table as is.
  Wordings tried and dropped: anything with "clearly" or "slower than
  normal" for moderate (as slow as slow), "steady, moderate pace" (no
  effect), "brisk, natural native pace" for fast (English 350 wpm). Durations
  vary ±10 % from run to run.
- Verbatim: 12 generated sentences (all paces, three languages),
  transcribed back by `gemini-3.8-flash`, matched their text word for word —
  the style is never spoken. (One transcription came back cut short; the
  audio was whole and two repeats were complete.)
- Voices: standard-accent voices from the Extended Voice Library
  ("Conversational / Edu" where available), two women and two men per
  language: Tokyo Japanese, Castilian Spanish, General American English
  (the calmest measured: erinome, sadaltager, despina, schedar), Paris
  French, German, Italian, Brazilian Portuguese, Seoul Korean; Russian and
  Mandarin have two voices each. The voice is picked per item
  (deterministic from the item id) so the learner hears several speakers.
  Spanish is Castilian: the library has no Latin American voices.
- Output: WAV (RIFF, 24 kHz, mono, 16-bit) by default — stored as is.
- Cost: ~24 audio tokens per second of speech; a 4 s sentence ≈ 100 tokens
  (≈ $0.001 at $9 / 1M audio tokens, $18 from 2027-01-01). Slow speech costs
  more (longer audio). Calls take ~5 s.
- Secret: `GEMINI_API_KEY` (Edge Function secret only — never in the app).
- **Quota:** the Free Tier allows 10 `gemini-3.8-flash-tts` requests per
  day (one per item); billing is enabled on the app's key. A per-minute limit
  remains: 3 parallel calls (~40/min) got 429s, sequential calls a few seconds
  apart did not. The app makes at most 2 at once (current item + prefetch),
  then one per answer — fine for one learner, to revisit before more users.
  A Gemini 429 comes back as 502 "TTS rate limit exceeded".
- Provider code sits behind `supabase/functions/_shared/tts.ts`, so another
  provider can be added per language later.

---

## API contract

Both functions: `POST`, signed-in user required (`requireUser`), errors as
plain text with status 400 (invalid input), 401, 404 (item not found),
500 (server configuration), 502 / 504 (AI failure / timeout).

### `generate-listening-item`

Request:

```json
{
  "language": "Japanese",
  "native_language": "Korean",
  "topic": "travel",
  "difficulty": 3.42,
  "spec": {
    "band": "B1",
    "sentence_count": 1,
    "length_unit": "characters",
    "min_length": 20,
    "max_length": 31,
    "pace": "moderate"
  },
  "focus": "number"
}
```

- `topic`: free text, trimmed and cut to 60 characters (preset topics are
  sent as English phrases such as "travel"); treated as data in the prompt.
- `difficulty`: 1.0–7.0, clamped to 6.99. `band`: A1–C2. `sentence_count`:
  1–2. `length_unit`: `words` | `characters`. `pace`: `slow` | `moderate` |
  `natural` | `fast`. `focus`: one of the 8 focusable error types or
  `null`/absent (anything else is a 400).
- The function avoids repeating the learner's last 10 sentences in the
  language (read from `listening_items`).
- Timing: ~10 s typically; worst case just under a minute (25 s first LLM
  call, a 12 s retry only when the first reply was quick, 20 s TTS). The app
  waits 75 s.

Response (200):

```json
{
  "item_id": "uuid",
  "language": "Japanese",
  "topic": "travel",
  "difficulty": 3.42,
  "text": "明日の朝、駅の前で友達と会う予定です。",
  "display_text": "明日(あした)の朝(あさ)、駅(えき)の前(まえ)で友達(ともだち)と会(あ)う予定(よてい)です。",
  "translation": "내일 아침 역 앞에서 친구를 만날 예정입니다.",
  "units": [
    { "id": "u1", "source": "明日の朝", "meaning": "내일 아침", "importance": "detail" },
    { "id": "u2", "source": "駅の前で", "meaning": "역 앞에서", "importance": "detail" },
    { "id": "u3", "source": "友達と会う予定です", "meaning": "친구를 만날 예정이다", "importance": "core" }
  ],
  "features": ["time_expression"],
  "voice": "ja-jp-tutor-3",
  "audio_url": "https://<project>.supabase.co/storage/v1/object/sign/listening-audio/...",
  "audio_path": "<user_id>/<item_id>.wav",
  "audio_duration_ms": 4080
}
```

- `language`: normalized ("ja" → "Japanese"); the app uses the same name as
  the profile key.
- `text`: what is spoken (kana readings and angle-bracket tags are stripped
  from Japanese text). `display_text`: shown after answering — Japanese
  carries hiragana readings after each kanji word (`kanjiReadingRule`); other
  languages repeat `text`.
- `units`: 2–5, always renumbered `u1…uN`, at least one `core`; `source` is
  a fragment of `text`, `meaning` is in the native language.
- `features` ⊆ `number`, `negation`, `proper_noun`, `question`,
  `time_expression`, `idiom`, `contraction`.
- `audio_url` is a signed URL valid for 6 hours.

### `evaluate-listening`

Request: `{ "item_id": "uuid", "user_answer": "역 앞에서 친구를 만나요" }`
(answer trimmed; empty is a 400, longer than 500 characters is cut). The reference (text, translation, units,
languages) is read from the caller's own `listening_items` row — the client
cannot alter it.

Response (200):

```json
{
  "answer_language": "native",
  "units": [
    { "id": "u1", "verdict": "missed", "note": "'明日の朝'(내일 아침)를 놓쳤어요." },
    { "id": "u2", "verdict": "full", "note": "" },
    { "id": "u3", "verdict": "partial", "note": "'予定です'는 '~할 예정이다'예요." }
  ],
  "error_types": ["tense"],
  "misheard": [{ "expected": "予定", "heard": "よて" }],
  "feedback": "장소는 잘 들었어요. 시간 표현 '明日の朝'와 '予定'에 주의해 보세요."
}
```

- `answer_language`: `native` | `target` | `mixed` | `other`.
- `units`: exactly the item's units, in the item's order (the function adds
  any unit the model left out as `missed` and drops unknown ids).
- `error_types`: 0–3 values from the fixed list. `misheard`: 0–3 pairs.
- `feedback` and `note`: native language, short; Japanese quoted in them
  carries readings.

### `record_listening_attempt` (Postgres function, SECURITY INVOKER)

Called by the app after scoring. Inserts the `listening_attempts` row and
upserts the `listening_profiles` row (ability, shown band, answer count +1,
last answer time — never moved backwards) in one transaction.

It is lenient so a rounding slip never loses an answer: ability and
difficulties are clamped to 1.0–6.99, the band to 1–6, score and
transcription accuracy to 0–1, plays to ≥ 0; unknown error types are dropped
and an unknown answer language becomes NULL. It raises an error without a
signed-in user, without a language, or when score, item difficulty,
ability after or band is NULL. A skipped answer is sent with
`p_user_answer = ''`, `p_answer_language = NULL`, every unit `missed`.

```text
record_listening_attempt(
  p_item_id uuid, p_language text, p_user_answer text, p_answer_language text,
  p_skipped boolean, p_plays integer, p_slow_used boolean,
  p_unit_results jsonb, p_score double precision,
  p_transcription_accuracy double precision, p_error_types text[],
  p_misheard jsonb, p_feedback text,
  p_item_difficulty double precision, p_effective_difficulty double precision,
  p_ability_before double precision, p_ability_after double precision,
  p_display_band integer, p_answered_at timestamptz
) returns void
```

---

## Data (migration `20261130000001_create_listening.sql`)

`listening_profiles` — **current state**, one row per user and language
(`unique (user_id, language)`): `ability` (1.0–6.99), `display_band` (1–6),
`attempt_count`, `last_attempt_at`, timestamps. The app writes it only
through `record_listening_attempt`; because that function runs with the
caller's rights (SECURITY INVOKER), RLS lets users read, insert and update
their own row — the same trust model as `memory_states`.

`listening_items` — every generated item: `language`, `native_language`,
`topic`, `difficulty`, `spec` jsonb, `focus`, `text`, `display_text`,
`translation`, `units` jsonb, `features` text[], `voice`, `audio_path`,
`audio_duration_ms`, `created_at`. Inserted by `generate-listening-item`
(service role, scoped to the caller). RLS: read own.

`listening_attempts` — **history**, append-only: `item_id`, `language`,
`user_answer`, `answer_language`, `skipped`, `plays`, `slow_used`,
`unit_results` jsonb (`[{id, verdict, note}]`), `score` (0–1),
`transcription_accuracy` (nullable), `error_types` text[], `misheard` jsonb,
`feedback`, `item_difficulty`, `effective_difficulty`, `ability_before`,
`ability_after`, `answered_at`. RLS: read own, insert own (the item must be
the caller's); no update or delete.

Storage bucket `listening-audio` (private): `<user_id>/<item_id>.wav`,
uploaded by the function; RLS lets users read their own folder.

Listening results never touch `memory_states`: listening ability and word
memory are different skills, and mixing them would corrupt SM-2 scheduling.

---

## App

- Bottom tab **Listening** (`/listening`): language (default: profile's
  learning language), current level ("B1 · adapts automatically") or start
  band picker on first use, topic chips (presets + custom), session length
  5 / 10.
- Session (`/listening/session`): loading → play / replay / slow play
  (0.75×) → answer (text) or "I don't know" → result (score ring, original
  with readings, translation, units ✓ / △ / ✗ with notes, misheard pairs,
  feedback, level change) → next → session summary (average score, level
  before → after, most frequent error types this session).
- Audio: `audioplayers`, from the signed URL (works on every platform the app
  builds for); slow play uses the player's playback rate.
- A failed save of an attempt does not stop the session; the summary tells the
  learner how many results were not saved.
- Resume (like an interrupted review): the session's place is kept on the
  device after every answer and when the app is left or the screen closed
  (`listening_session_progress`, 24 h, one session per account). Opening a
  session in the same language then asks "continue / start new". Continuing
  keeps the topic, length, answers so far (for the summary) and the level
  after the last answer; a sentence left unanswered is asked again with a
  newly signed audio URL (plays start over), otherwise the next one is
  generated. Nothing is kept before the first answer. With deck words (v2)
  the progress also keeps the deck word of each sentence shown
  (`session_words`; a sentence prepared but never heard does not count), and
  a resumed session draws from the words at or below the level it started
  at, the ones used so far waiting their turn.

## Deck words (v2)

**Implemented 2026-12-03** (tasks/PROGRESS.md, Phase 22). Decisions:
BACKLOG DECISION-13 … 15.

Listening is built from the learner's decks. Only the languages of the
learner's decks are offered, and every sentence contains one of the
learner's own words — only words at or below the learner's level. Word
study and listening stay two separate skills and meet only in *what is
heard*: a word reviewed this week soon comes up in a sentence, and harder
words join as the listening level rises.

Listening stays listening practice. v2 adds **no** word practice to it: no
word quiz, no review button, no "caught / missed your word" verdict and no
word statistics. Listening still never writes `memory_states`; it only reads
when a word was last reviewed.

### Who decides what (additions)

| Decision | Owner |
|---|---|
| Which languages are offered | **App** — from the learner's decks |
| Which deck word the next sentence contains | **App** — `ListeningWordPicker` (pure Dart, unit-tested, random source injected) |
| A word's level (CEFR band) | LLM — `classify-word-levels` only, once per spelling and language |
| Which words may come up | **App** — those at or below the learner's level (`ListeningWordPicker.eligible`) |
| Writing the sentence around the word | LLM (`generate-listening-item`) |
| Whether the word is in the sentence | `generate-listening-item`, deterministic check |

### Flow (v2)

```text
Listening tab: language (from the decks) · topic (Auto by default) · session length
  ↓
session start: word pool of the language (untagged words tagged first, ≤ 20 s)
               · words used by the last 10 items
               → the words at or below the learner's level, kept for the session
  ↓
for every item (the first one and each prefetch):
  ListeningLevelService.specFor(ability)          → spec (as v1)
  ListeningWordPicker.pick(…)                     → one deck word
  generate-listening-item (+ vocabulary_id)       → a sentence that contains it
      word still missing after the retry → 422 → the app picks another word, once
  ↓
answer → evaluate → score → level update          (as v1)
  ↓
result: the deck word is underlined in the original; nothing else changes
```

### Languages offered

- A language is offered when the learner has a deck in it that holds at
  least one usable word (see "Word pool"). An empty deck offers nothing,
  because there would be no word to put in a sentence.
- The languages are chips (a toggle) in the order of the deck list, most
  recently reviewed deck first. With one language, its name is shown without
  a toggle.
- Selected at first: the language of the learner's most recent listening
  answer when it is offered, otherwise the first chip. (v1 offered all ten
  supported languages and started from the profile's learning language.)
- None offered → empty state ("Listening builds its sentences from your
  decks' words") with a button to the deck list; no level and no start
  button.
- The level stays per language. A language that is no longer offered (its
  decks deleted) keeps its `listening_profiles` row, and its level resumes
  when a deck in the language comes back.

### Word pool

Read at session start: the words in the learner's decks whose deck language
is the session language **and** whose own language is too (a word saved in
another language than its deck is left out). Languages are compared after
`SupportedLanguages.normalize`. Words without a deck are not used.

### Word level (`vocabulary_items.cefr_band`)

- 1–6 = A1–C2, the scale of the listening band, for every language
  (Japanese, Chinese and Korean words are placed on the same scale). A
  word's band and an item's band therefore compare directly.
- One judge, so the learner has nothing to do: the `classify-word-levels`
  Edge Function (`gpt-5.6-luna`, `reasoning_effort: "low"`, strict JSON;
  the words numbered and JSON-quoted as data). `generate-explanation` does
  not assign levels (it did until 2026-12-03, see "Calibration" below).
- The rule (`WORD_LEVEL_RULE`, `_shared/word_level.ts`) is an absolute
  scale: the frequency anchors of the generator's band guide (~800 / 1,500
  / 3,000 / 5,000 most common words …) and, for every band, example words
  in English, Spanish and Japanese (none taken from a learner's decks).
  Each word is judged on its own against the anchors, never against the
  other words of the request: a list of easy words stays easy, and the
  easiest word of a hard list is not A1 for that.
- A model call sees at most 20 words (`CLASSIFY_BATCH`): the longer the
  list, the stronger the pull to grade it on a curve. A request names 1–50
  of the caller's words (`{ "vocabulary_ids": [uuid, …] }`); a longer one
  is split and its calls run side by side. Response
  `{ "levels": [{ "vocabulary_id", "cefr_band" }] }`: the bands the
  requested words already had — so an app whose copy of the words is behind
  learns them too — and those written now.
- Each band is written on its own word (one PATCH per word), only while the
  word still has none **and** keeps the spelling and language it was
  classified under: a word edited during the call never gets the old
  word's level.
- The level belongs to the spelling and the language: the database clears
  it when either changes (trigger `vocabulary_items_reset_level`), and the
  saved row comes back without one. Other edits (deck, definition) keep it.
- Every word has a band, in a deck or not. The home shell
  (`wordLevelAutoTagProvider`) queues each word without one whenever the
  word list changes — loaded, synced, a word added or edited — once per
  spelling and language in an app run: a word the model cannot place, or a
  failed call, is tried again at the next app run.
- `WordLevelBackfill` sends the queue in the background, 20 words per call
  and three calls at a time; after a failed call the rest waits for the next
  app run. A session start does not wait in that queue: it sends its own
  language's untagged words right away (`tagNow`: up to six calls at a time;
  a word already in a call is waited for, not sent again).
- The app never writes the band: it is left out of word updates.
- NULL until tagged, and an untagged word never comes up. A session start
  waits up to 20 s (`ListeningWordSource.levelWait`) for its language's
  words to be tagged; any left over stay out of that session. When that
  leaves no word at the level, the session says the levels are still being
  checked and offers a retry (not the "add easier words" message).
- The band decides which words may come up, so a wrong tag lets a word in
  too early or keeps it out too long. It is not shown in the app yet.

#### Calibration (2026-12-03)

The first levels came from `gpt-4o-mini`: with each new word's explanation,
and in lists of 50 for the older words. The lists were graded on a curve —
an easy Spanish deck spread up to B2, rare English words put at A1 — so the
levels said more about the other words of the list than about the word. Fix:
one judge with a stronger model, the absolute scale with anchor words, at
most 20 words per model call. Every band was cleared once (migration
`20261203000003_word_level_recalibration.sql`, which also adds the reset on
edit) and the apps tagged all words again.

### Picking the word (`ListeningWordPicker`)

First a filter, then a weighted lottery. Only words tagged at or below the
learner's level may come up — a word above it never does, however few
words are left. Among them, each candidate gets tickets and one is drawn
with a probability proportional to its tickets. Always taking the top score
would replay the same few words; the lottery lets every word come up now
and then.

```text
eligible    the pool's words tagged at or below the learner's level: the
            level shown when the session starts (the chosen start band the
            first time), kept for the whole session
candidates  the eligible words used least so far in this session (unused
            words first, then every word in turn), never the previous item's
            word while there are 2+

tickets(w) = study(w) × heard(w)

study   last reviewed ≤ 7 days ago     × 2
        reviewed earlier               × 1
        never reviewed                 × ½
heard   used by one of the 10 items before this session   × ½   (≈ the previous session)
        otherwise                                         × 1
```

Example, learner at B1:

| Word | Band | Situation | Tickets |
|---|---|---|---|
| appointment | A2 | reviewed yesterday | 2 |
| deadline | B1 | reviewed 5 days ago, used in the previous session | 2 × ½ = 1 |
| reserve | A1 | reviewed 3 weeks ago | 1 |
| negotiate | B2 | reviewed 3 weeks ago | — above the level |
| ambiguous | C1 | never reviewed | — above the level |
| deal | — | not tagged yet | — |

appointment is drawn half the time, deadline and reserve a quarter each.
negotiate joins once the learner reaches B2, ambiguous at C1: harder words
come in as the level rises.

- The level is fixed when the session starts because the shown level moves
  with hysteresis and can change during a session; a change applies from
  the next session. (Within a session the item's own band can sit one below
  the shown level for a while after a drop; the words stay those of the
  level the session started at.)

- "Last reviewed" is `memory_states.last_reviewed_at` (no row = never
  reviewed), read only.
- "Used by an item" is `listening_items.vocabulary_id` of the learner's 10
  most recent items in the language, read at session start.
- The constants are starting values, to be tuned with real sessions.

### Writing the sentence

- When the constraints pull apart, the priority is **the word = the level**
  (both required), then the weak-spot focus, then the topic.
- The word appears once, in whatever form the sentence needs (go → went,
  食べる → 食べました).
- The word is at or below the learner's level, so the v1 rule "no word or
  structure above the level" holds for the whole text, the word included.
  The item's difficulty is not adjusted for the word: every sentence now
  holds one of the learner's words, so the ability adapts to exactly what
  is practised.
- The topic bends to the word, never the reverse. A new first topic preset,
  **Auto**, is the default; it is sent as "whatever everyday subject suits
  the learner's word". The v1 presets and the custom topic stay.
- The word is text the learner typed. Like the topic, it is data in the
  prompt, never instructions.

### API changes — `generate-listening-item`

Request, one new field:

```json
{ "vocabulary_id": "uuid" }
```

- The function reads the word from the caller's own `vocabulary_items` row:
  404 when the row is not the caller's, 400 when its language is not
  `language`, 500 when the read fails.
- When the field is absent, the function behaves as in v1 (no deck word).
  This is kept only so an older app build still works; the v2 app always
  sends it.

Response, one new field:

```json
"target": {
  "vocabulary_id": "uuid",
  "word": "友達",
  "form": "友達",
  "display_form": "友達(ともだち)"
}
```

- `form` is the words of `text` that carry the learner's word, as spoken.
  `display_form` is the same words in `display_text` (equal to `form`
  outside Japanese). The app underlines the first occurrence of
  `display_form`.
- The item is usable only when `form` occurs in `text` (ignoring case; the
  text's own spelling is kept). `display_form` is looked up in
  `display_text`, then `form` itself; when neither is there it is "" and
  nothing is underlined — a cosmetic loss, never a reason to reject the
  item. A missing word is one more thing the one retry (shared with the
  length check) asks for, and the reply that carries the word is kept. If
  no reply carries it, the function returns **422** "Target word not used":
  a sentence without the word is never served. Length stays best-effort as
  in v1. The function does not check that `form` is a correct inflection
  of the word, because irregular forms (go → went) cannot be checked
  deterministically.
- On a 422 the app picks another word (the failed one excluded) and asks
  once more; a second failure shows the usual error view.

### Data changes

```text
vocabulary_items   + cefr_band       smallint NULL, 1–6 (A1–C2), AI-assigned;
                                     cleared when word or language changes (trigger)
listening_items    + vocabulary_id   uuid NULL → vocabulary_items (on delete set null)
                   + target          jsonb NULL   {word, form, display_form}
```

v1 items keep NULL in both new columns. Deleting a word leaves its items
intact: `vocabulary_id` becomes NULL and `target.word` keeps the text.

### App changes

- Listening tab: language chips from the decks with the selection rules
  above (`ListeningRepository.lastLanguage` gives the last answer's
  language), the empty state, and topic chips with Auto first. The tab says
  nothing about which words the sentences use: that follows from the level
  (at C1 every word at or below C1, at A1 only the A1 words), and the start
  button is on whenever the level is known.
- Session: at the start the pool (`ListeningWordSource`: vocabulary, memory
  states and decks, synced like a review session, untagged words tagged
  first) and the recently heard words (`recentWordIds`) are read, and the
  words at or below the shown level are kept. None →
  `NoListeningWordsException`: the error view names the level when the
  language has words ("None of your Spanish words is at A2 or below yet.
  Add easier words to practise at this level.") and offers only Back. A
  word is picked for every item (the first and each prefetch) and sent with
  the request; on a 422 (`ListeningWordNotUsedException`) one other word is
  tried.
- Result: the deck word is underlined in the original (`display_form`, or
  `form` when there is no display text). The rest of the result, the
  session summary and the level update stay as in v1.

### Edge cases

| Situation | Behaviour |
|---|---|
| No deck with a usable word | Empty state; nothing to start |
| Words in the language, but none at or below the learner's level | The session says so and offers only Back; a higher start band (first time) or easier words make it possible. A word above the level is never used instead |
| Words whose level is not known yet | Not used; a session start tags them right away and waits up to 20 s. If that leaves no word at the level: "Your Spanish words are still getting their levels. Try again in a moment." with Retry |
| Fewer words than sentences in the session | The session runs; words repeat once every word has been used |
| Only never-reviewed words | Used normally (all are at × ½, so their relative odds do not change) |
| A word saved in another language than its deck, or a word without a deck | Not used |
| The learner's word does not fit the spec's length | The word wins; the length is best-effort as in v1 |

## Follow-ups (in neither v1 nor v2)

- Voice answers (STT), adding unknown words from a sentence to a deck.
- Compressed audio (WAV is ~48 KB per second) and an audio retention policy.
- A shared item bank across learners (cuts TTS and LLM cost per learner).
  It is less useful from v2 on, because sentences are built around each
  learner's own words.
- Manual level reset; listening statistics screen.
- Deck words: choosing single decks, using words without a deck, showing a
  word's level on its card and letting the learner correct it (the level
  decides when a word may come up); tuning the word-picker constants on
  real sessions.
