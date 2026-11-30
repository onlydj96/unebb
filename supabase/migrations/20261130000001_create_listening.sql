-- Migration: listening practice (docs/LISTENING.md)
--
-- listening_profiles  CURRENT state: the learner's ability per language
-- listening_items     every generated sentence and its audio, written by the
--                     generate-listening-item Edge Function (service role)
-- listening_attempts  HISTORY, append-only, written through
--                     record_listening_attempt()
-- listening-audio     private Storage bucket: <user_id>/<item_id>.wav
--
-- Listening results never touch memory_states: listening ability and word
-- memory are different skills.
--
-- Re-runnable: tables and indexes use IF NOT EXISTS, policies and triggers
-- are dropped before they are created, the bucket insert does nothing on
-- conflict.

-- ============================================================
-- 1. listening_profiles — current state, one row per user and language
-- ============================================================

create table if not exists public.listening_profiles (
  id               uuid primary key default gen_random_uuid(),
  user_id          uuid not null references auth.users (id) on delete cascade,
  language         text not null,

  -- Ability θ on the 1.0–6.99 scale (A1 = 1.x … C2 = 6.x): the difficulty
  -- the learner understands at about 75 %.
  ability          double precision not null,
  -- The band shown to the learner (1 = A1 … 6 = C2), moved with hysteresis.
  display_band     integer not null,
  attempt_count    integer not null default 0,
  last_attempt_at  timestamptz,

  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),

  constraint listening_profiles_user_language_key unique (user_id, language),
  constraint listening_profiles_ability_range check (ability between 1.0 and 6.99),
  constraint listening_profiles_display_band_range check (display_band between 1 and 6),
  constraint listening_profiles_attempt_count_range check (attempt_count >= 0)
);

drop trigger if exists listening_profiles_set_updated_at on public.listening_profiles;
create trigger listening_profiles_set_updated_at
  before update on public.listening_profiles
  for each row execute procedure public.set_updated_at();

alter table public.listening_profiles enable row level security;

-- The app writes the profile only through record_listening_attempt(), which
-- runs with the caller's rights (SECURITY INVOKER), so the caller needs
-- insert and update rights on their own row. A direct write can only change
-- the caller's own ability — the same trust model as memory_states.
drop policy if exists "Users can read own listening profiles" on public.listening_profiles;
create policy "Users can read own listening profiles"
  on public.listening_profiles for select
  using (auth.uid() = user_id);

drop policy if exists "Users can insert own listening profiles" on public.listening_profiles;
create policy "Users can insert own listening profiles"
  on public.listening_profiles for insert
  with check (auth.uid() = user_id);

drop policy if exists "Users can update own listening profiles" on public.listening_profiles;
create policy "Users can update own listening profiles"
  on public.listening_profiles for update
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- ============================================================
-- 2. listening_items — generated sentences (service role writes)
-- ============================================================

create table if not exists public.listening_items (
  id                 uuid primary key default gen_random_uuid(),
  user_id            uuid not null references auth.users (id) on delete cascade,
  language           text not null,
  native_language    text not null,
  topic              text not null,
  difficulty         double precision not null,
  spec               jsonb not null,
  focus              text,

  text               text not null,  -- what is spoken (plain, verbatim)
  display_text       text not null,  -- shown after answering (Japanese: with readings)
  translation        text not null,
  units              jsonb not null, -- [{id, source, meaning, importance}]
  features           text[] not null default '{}',

  voice              text not null,
  audio_path         text not null,  -- listening-audio/<user_id>/<item_id>.wav
  audio_duration_ms  integer not null,

  created_at         timestamptz not null default now(),

  constraint listening_items_difficulty_range check (difficulty between 1.0 and 6.99),
  constraint listening_items_duration_range check (audio_duration_ms > 0)
);

-- generate-listening-item reads the caller's last sentences in a language
-- (avoid list); the leading user_id also serves the RLS filter.
create index if not exists listening_items_user_language_created_idx
  on public.listening_items (user_id, language, created_at desc);

alter table public.listening_items enable row level security;

drop policy if exists "Users can read own listening items" on public.listening_items;
create policy "Users can read own listening items"
  on public.listening_items for select
  using (auth.uid() = user_id);

-- No insert / update / delete policies: only the Edge Function (service
-- role) writes items.

-- ============================================================
-- 3. listening_attempts — history, append-only
-- ============================================================

create table if not exists public.listening_attempts (
  id                      uuid primary key default gen_random_uuid(),
  user_id                 uuid not null references auth.users (id) on delete cascade,
  item_id                 uuid not null references public.listening_items (id) on delete cascade,
  language                text not null,

  user_answer             text not null default '',  -- '' for "I don't know"
  answer_language         text,                      -- null for "I don't know"
  skipped                 boolean not null default false,
  plays                   integer not null default 0,
  slow_used               boolean not null default false,

  unit_results            jsonb not null default '[]',  -- [{id, verdict, note}]
  score                   double precision not null,
  transcription_accuracy  double precision,             -- target-language answers only
  error_types             text[] not null default '{}',
  misheard                jsonb not null default '[]',  -- [{expected, heard}]
  feedback                text not null default '',

  item_difficulty         double precision not null,
  effective_difficulty    double precision not null,
  ability_before          double precision not null,
  ability_after           double precision not null,

  answered_at             timestamptz not null default now(),

  constraint listening_attempts_answer_language_check
    check (answer_language is null
      or answer_language in ('native', 'target', 'mixed', 'other')),
  constraint listening_attempts_plays_range check (plays >= 0),
  constraint listening_attempts_score_range check (score between 0.0 and 1.0),
  constraint listening_attempts_transcription_range
    check (transcription_accuracy is null or transcription_accuracy between 0.0 and 1.0),
  constraint listening_attempts_item_difficulty_range check (item_difficulty between 1.0 and 6.99),
  constraint listening_attempts_effective_difficulty_range
    check (effective_difficulty between 1.0 and 6.99),
  constraint listening_attempts_ability_before_range check (ability_before between 1.0 and 6.99),
  constraint listening_attempts_ability_after_range check (ability_after between 1.0 and 6.99)
);

-- The app reads the error types of the last answers in a language.
create index if not exists listening_attempts_user_language_answered_idx
  on public.listening_attempts (user_id, language, answered_at desc);

create index if not exists listening_attempts_item_idx
  on public.listening_attempts (item_id);

alter table public.listening_attempts enable row level security;

drop policy if exists "Users can read own listening attempts" on public.listening_attempts;
create policy "Users can read own listening attempts"
  on public.listening_attempts for select
  using (auth.uid() = user_id);

-- The item must be the caller's own: the foreign key alone would accept any
-- user's item id (foreign key checks bypass RLS).
drop policy if exists "Users can insert own listening attempts" on public.listening_attempts;
create policy "Users can insert own listening attempts"
  on public.listening_attempts for insert
  with check (
    auth.uid() = user_id
    and exists (
      select 1 from public.listening_items i
      where i.id = item_id and i.user_id = auth.uid()
    )
  );

-- No update or delete policies — history is immutable.

-- ============================================================
-- 4. record_listening_attempt() — one answer, one transaction
-- ============================================================
--
-- Inserts the attempt and upserts the profile (ability, shown band, answer
-- count + 1, last answer time) atomically, so a failed save never leaves the
-- profile ahead of or behind the history.
--
-- SECURITY INVOKER: the RLS policies above apply as usual. Values outside the
-- documented ranges are clamped and unknown labels dropped, so a rounding
-- slip on the client never loses an answer to a check constraint.

create or replace function public.record_listening_attempt(
  p_item_id uuid,
  p_language text,
  p_user_answer text,
  p_answer_language text,
  p_skipped boolean,
  p_plays integer,
  p_slow_used boolean,
  p_unit_results jsonb,
  p_score double precision,
  p_transcription_accuracy double precision,
  p_error_types text[],
  p_misheard jsonb,
  p_feedback text,
  p_item_difficulty double precision,
  p_effective_difficulty double precision,
  p_ability_before double precision,
  p_ability_after double precision,
  p_display_band integer,
  p_answered_at timestamptz
)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_language text := btrim(coalesce(p_language, ''));
  v_answered_at timestamptz := coalesce(p_answered_at, now());
  v_ability_after double precision := least(6.99, greatest(1.0, p_ability_after));
  v_display_band integer := least(6, greatest(1, p_display_band));
begin
  if v_user_id is null then
    raise exception 'record_listening_attempt requires a signed-in user'
      using errcode = '42501';
  end if;
  if v_language = '' then
    raise exception 'record_listening_attempt requires a language'
      using errcode = '22023';
  end if;
  -- Checked here because the clamps below would turn NULL into a bound
  -- (GREATEST/LEAST skip NULL).
  if p_score is null or p_item_difficulty is null or p_ability_after is null
      or p_display_band is null then
    raise exception 'record_listening_attempt requires score, difficulty, ability and band'
      using errcode = '22023';
  end if;

  insert into public.listening_attempts (
    user_id, item_id, language,
    user_answer, answer_language, skipped, plays, slow_used,
    unit_results, score, transcription_accuracy, error_types, misheard, feedback,
    item_difficulty, effective_difficulty, ability_before, ability_after,
    answered_at
  ) values (
    v_user_id, p_item_id, v_language,
    coalesce(p_user_answer, ''),
    case
      when p_answer_language in ('native', 'target', 'mixed', 'other')
        then p_answer_language
    end,
    coalesce(p_skipped, false),
    greatest(0, coalesce(p_plays, 0)),
    coalesce(p_slow_used, false),
    coalesce(p_unit_results, '[]'::jsonb),
    least(1.0, greatest(0.0, p_score)),
    -- GREATEST/LEAST skip NULL (greatest(0.0, NULL) is 0.0), so keep NULL
    -- explicitly: it means "not a target-language answer".
    case
      when p_transcription_accuracy is not null
        then least(1.0, greatest(0.0, p_transcription_accuracy))
    end,
    coalesce(
      array(
        select distinct label
        from unnest(p_error_types) as label
        where label in (
          'negation', 'tense', 'number', 'proper_noun', 'function_word',
          'connected_speech', 'unknown_word', 'similar_sound',
          'subject_object', 'missed_clause', 'intent'
        )
      ),
      '{}'::text[]
    ),
    coalesce(p_misheard, '[]'::jsonb),
    coalesce(p_feedback, ''),
    least(6.99, greatest(1.0, p_item_difficulty)),
    least(6.99, greatest(1.0, coalesce(p_effective_difficulty, p_item_difficulty))),
    least(6.99, greatest(1.0, coalesce(p_ability_before, p_ability_after))),
    v_ability_after,
    v_answered_at
  );

  insert into public.listening_profiles as p (
    user_id, language, ability, display_band, attempt_count, last_attempt_at
  ) values (
    v_user_id, v_language, v_ability_after, v_display_band, 1, v_answered_at
  )
  on conflict (user_id, language) do update
  set ability = excluded.ability,
      display_band = excluded.display_band,
      attempt_count = p.attempt_count + 1,
      -- greatest() ignores NULL, so the first answer sets it.
      last_attempt_at = greatest(p.last_attempt_at, excluded.last_attempt_at);
end;
$$;

revoke all on function public.record_listening_attempt(
  uuid, text, text, text, boolean, integer, boolean, jsonb, double precision,
  double precision, text[], jsonb, text, double precision, double precision,
  double precision, double precision, integer, timestamptz
) from public, anon;

grant execute on function public.record_listening_attempt(
  uuid, text, text, text, boolean, integer, boolean, jsonb, double precision,
  double precision, text[], jsonb, text, double precision, double precision,
  double precision, double precision, integer, timestamptz
) to authenticated;

-- ============================================================
-- 5. Storage: listening-audio (private)
-- ============================================================
--
-- generate-listening-item uploads <user_id>/<item_id>.wav with the service
-- role and returns a signed URL. Learners may read (and sign URLs for) their
-- own folder only.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('listening-audio', 'listening-audio', false, 5242880, array['audio/wav'])
on conflict (id) do nothing;

drop policy if exists "Users can read own listening audio" on storage.objects;
create policy "Users can read own listening audio"
  on storage.objects for select
  to authenticated
  using (
    bucket_id = 'listening-audio'
    and (storage.foldername(name))[1] = (select auth.uid()::text)
  );
