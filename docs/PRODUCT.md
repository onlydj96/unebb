# UnEbb Product Specification

## Product Vision

UnEbb is an AI-powered adaptive vocabulary learning application.

The application helps users retain vocabulary by estimating
their memory state and scheduling reviews before words are forgotten.

The system is inspired by the Ebbinghaus forgetting curve,
but review intervals must adapt to each user's actual performance.

## Core Principle

Do not simply show vocabulary repeatedly.

The system must:

1. estimate understanding
2. estimate memory strength
3. predict forgetting
4. schedule reviews
5. test recall
6. analyze answers
7. update memory state

## Core Learning Loop

Word Registration
→ Learn
→ Recall Test
→ AI Evaluation
→ Memory Update
→ Review Scheduling
→ Recall Test
→ Repeat

## MVP Features

### Vocabulary

Users can:

- add words
- edit words
- delete words
- organize words
- see learning status

### AI Explanation

For each word AI can generate:

- definition
- Korean explanation
- usage
- example sentences
- common mistakes
- synonyms
- collocations

### Recall Test

The app asks:

"Explain this word in your own words."

Users can answer using:

- text
- voice

### AI Evaluation

The AI evaluates:

- meaning understanding
- usage understanding
- example quality
- grammar
- confidence

### Memory Stage

Stage 1 — Well Known

Stage 2 — Mostly Known

Stage 3 — Vaguely Known

Stage 4 — Unknown

### Adaptive Review

Review scheduling should consider:

- memory stage
- previous reviews
- answer quality
- time since last review
- consecutive correct answers
- incorrect answers

## Listening Practice (second feature)

The learner picks a language, a topic and (the first time) a start level.
The app plays one or two sentences at the learner's level, spoken by a
native-accent voice; the learner writes what they understood — in their
native language or in the target language. Each piece of meaning they
caught earns partial credit, and the level adapts after every answer, so
the sentences get harder as listening improves (longer, more complex,
faster).

The listening level is kept apart from word memory: it never changes a
word's review schedule. Full specification: docs/LISTENING.md.

**Deck words (v2, 2026-12-03).** Listening
is built from the learner's own decks. Only the languages of their decks
are offered, and every sentence contains one of their words — only words
at or below their level. Words studied this week come up first, and harder
ones join as the listening level rises. What is studied is soon heard, and listening does not turn into word
practice: it has no word quiz or word statistics, and it still never
changes a word's review schedule.
