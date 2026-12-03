# UnEbb Database Specification

## Database

PostgreSQL via Supabase.

All user-owned tables must use Row Level Security.

---

# Profiles

Extends Supabase Auth user information.

```text
profiles

id                  uuid PK
display_name        text
native_language     text
learning_language   text
created_at          timestamptz
updated_at          timestamptz
```

`id` references `auth.users.id`.

---

# Vocabulary Items

Stores vocabulary registered by users.

```text
vocabulary_items

id                  uuid PK
user_id             uuid FK
word                text
language            text

definition           text
explanation          text

created_at           timestamptz
updated_at           timestamptz
```

Index:

```text
(user_id)
(user_id, word)
```

---

# Memory States

Stores the current memory state for each vocabulary item.

```text
memory_states

id                    uuid PK
user_id               uuid FK
vocabulary_id         uuid FK UNIQUE

memory_strength       double precision
recall_probability    double precision

stage                  integer

last_reviewed_at       timestamptz
next_review_at         timestamptz

review_count           integer
correct_count          integer
incorrect_count        integer
consecutive_correct    integer

created_at             timestamptz
updated_at             timestamptz
```

Constraints:

```text
memory_strength:
0.0 <= value <= 1.0

recall_probability:
0.0 <= value <= 1.0

stage:
1 <= value <= 4
```

---

# Review Sessions

Represents a learning session.

```text
review_sessions

id
user_id

started_at
completed_at

total_items
completed_items
```

---

# Review Results

Every recall attempt must be stored.

This table represents the historical learning log.

```text
review_results

id
user_id
session_id
vocabulary_id

answer_type
user_answer

meaning_score
usage_score
example_score
grammar_score
overall_score

feedback
weak_point

previous_memory_strength
updated_memory_strength

reviewed_at
```

`answer_type`:

```text
text
voice
```

---

# Important Data Principle

`memory_states` represents:

CURRENT STATE

while:

`review_results` represents:

HISTORY

Never overwrite historical review results.

A row is inserted once its answer is final. While the learner can still
take an answer back (review undo, see docs/MEMORY_MODEL.md), it is held on
the client, so a slip never has to be deleted from the history.

Example:

```text
Vocabulary
    │
    ├──── MemoryState
    │
    │     current memory
    │
    └──── ReviewResults
          │
          ├── Review #1
          ├── Review #2
          ├── Review #3
          └── Review #4
```

This historical data will later be used for personalized memory modeling.

---

# Row Level Security

Users may only access records where:

```sql
auth.uid() = user_id
```

Apply appropriate RLS policies to all user-owned tables.

Users must never be able to read or modify another user's learning data.

---

# AI Data Flow

```text
User Answer
     ↓
Flutter
     ↓
Supabase Edge Function
     ↓
OpenAI API
     ↓
Structured Evaluation
     ↓
Validate Response
     ↓
Memory Model
     ↓
Update memory_states
     +
Insert review_results
```

The evaluation result must be validated before database persistence.

---

# Future Personalization

Review history must be retained because future versions may estimate:

- personalized forgetting rate
- word difficulty
- user-specific memory decay
- optimal review intervals
- learning patterns

Therefore historical learning data must not be discarded even when the current MemoryState changes.

---

# Listening Practice

Same principle as words: a **current state** table and an append-only
**history** table (details and the `record_listening_attempt` function in
docs/LISTENING.md).

```text
listening_profiles     current level per (user, language): ability,
                       display_band, attempt_count, last_attempt_at
listening_items        generated sentences: text, display_text,
                       translation, units, spec, audio_path …
listening_attempts     every answer: unit_results, score, error_types,
                       ability_before / ability_after … (append-only)
```

Storage bucket `listening-audio` (private): `<user_id>/<item_id>.wav`.

All three tables use Row Level Security (`auth.uid() = user_id`); items are
written by the `generate-listening-item` Edge Function, attempts and
profiles only through `record_listening_attempt`.

v2 (docs/LISTENING.md "Deck words (v2)"; migrations `20261203000001` and
`20261203000002`) adds `vocabulary_items.cefr_band` (1–6 = A1–C2,
AI-assigned) and `listening_items.vocabulary_id` / `target` (the deck word
a sentence was built around; `on delete set null`).

Migration `20261203000003` adds the trigger `vocabulary_items_reset_level`
(`public.reset_word_level()`, `before update of word, language`): a new
spelling or language clears `cefr_band`, because the level belonged to the
previous word. It also cleared every band once, so all words were classified
again by the recalibrated `classify-word-levels` (docs/LISTENING.md,
"Calibration").
