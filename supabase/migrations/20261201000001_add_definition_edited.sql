-- Migration: learner-edited definitions
--
-- A learner can rewrite the AI definition of a word (edit word screen).
-- definition_edited marks such a definition so generate-explanation keeps it
-- when it regenerates the rest of the content (renamed word, Japanese content
-- refreshed for kanji readings).

alter table public.vocabulary_items
  add column if not exists definition_edited boolean not null default false;
