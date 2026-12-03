-- Migration: a CEFR band per word (docs/LISTENING.md, "Deck words (v2)").
--
-- cefr_band is the level of the word on the listening scale: 1–6 = A1–C2,
-- for every language. The LLM assigns it — generate-explanation together
-- with the explanation, classify-word-levels for words that predate it —
-- and NULL means "not assigned yet". Listening only builds sentences around
-- deck words at or below the learner's level, so an untagged word is not
-- used. It is never shown and never used by the memory model.
--
-- The updated_at trigger bumps every tagged row, so clients pick the band up
-- through the regular delta sync.

alter table public.vocabulary_items
  add column if not exists cefr_band smallint;

alter table public.vocabulary_items
  drop constraint if exists vocabulary_items_cefr_band_range;
alter table public.vocabulary_items
  add constraint vocabulary_items_cefr_band_range
  check (cefr_band is null or cefr_band between 1 and 6);

comment on column public.vocabulary_items.cefr_band is
  'CEFR band of the word, 1–6 = A1–C2 (AI-assigned; NULL until assigned). '
  'Listening only uses deck words at or below the learner''s level.';
