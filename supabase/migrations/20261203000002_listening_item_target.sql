-- Migration: the deck word of a listening item (docs/LISTENING.md,
-- "Deck words (v2)").
--
-- From v2 every sentence is built around one of the learner's deck words.
-- vocabulary_id is that word: NULL for v1 items, and once the word is
-- deleted (the item itself stays). target keeps the word as it was and
-- where the text carries it: {word, form, display_form}.
--
-- The app reads vocabulary_id of the learner's latest items in a language
-- to tell which words were heard recently
-- (listening_items_user_language_created_idx serves that read). Items are
-- still written only by generate-listening-item, which checks that the word
-- is the caller's own.

alter table public.listening_items
  add column if not exists vocabulary_id uuid
    references public.vocabulary_items (id) on delete set null,
  add column if not exists target jsonb;

-- Deleting a word sets its items' vocabulary_id to NULL: without an index
-- that would scan every listening item.
create index if not exists listening_items_vocabulary_idx
  on public.listening_items (vocabulary_id)
  where vocabulary_id is not null;

comment on column public.listening_items.vocabulary_id is
  'The deck word the sentence was built around (v2); NULL for v1 items and '
  'deleted words.';
comment on column public.listening_items.target is
  '{word, form, display_form}: the deck word as it was, and where the text '
  'carries it.';
