-- Migration: word levels from one calibrated judge (docs/LISTENING.md,
-- "Word level").
--
-- 1. A word's level belongs to its spelling and language: editing either
--    clears it, and the app has the edited word classified again
--    (classify-word-levels, the only judge). generate-explanation used to
--    re-assign the level with the regenerated explanation; it no longer
--    assigns levels.
--
-- 2. Every level assigned so far is cleared, once. gpt-4o-mini graded each
--    list of 50 words on a curve (an easy Spanish deck spread up to B2, rare
--    English words at A1), so all words are classified again on the absolute
--    scale. The updated_at trigger bumps every cleared row, so the apps pick
--    the change up through the regular delta sync and queue the words.

create or replace function public.reset_word_level()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.word is distinct from old.word or new.language is distinct from old.language then
    new.cefr_band := null;
  end if;
  return new;
end;
$$;

comment on function public.reset_word_level() is
  'Clears vocabulary_items.cefr_band when the word or its language changes: '
  'the level belonged to the previous word.';

drop trigger if exists vocabulary_items_reset_level on public.vocabulary_items;
create trigger vocabulary_items_reset_level
  before update of word, language on public.vocabulary_items
  for each row execute function public.reset_word_level();

update public.vocabulary_items
  set cefr_band = null
  where cefr_band is not null;
