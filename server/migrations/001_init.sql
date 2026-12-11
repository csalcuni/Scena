-- Scena — schema iniziale (Postgres / Supabase)
--
-- Come eseguirlo:
--   Supabase Dashboard -> SQL Editor -> New query -> incolla -> Run
--   oppure: psql "$DATABASE_URL" -f server/migrations/001_init.sql
--
-- Lo script è idempotente: si può rieseguire senza errori e senza perdere dati.
-- Tutto vive nello schema `scena`, che PostgREST non espone: il client non
-- parla mai col database, solo con il backend Node.

create schema if not exists scena;

-- updated_at lo scrive sempre il database, mai il client: è la base del
-- last-write-wins deciso in sede di design.
create or replace function scena.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

-- ---------------------------------------------------------------------------
-- Utenti e sessioni
-- ---------------------------------------------------------------------------

create table if not exists scena.users (
  id            uuid primary key default gen_random_uuid(),
  email         text not null,
  password_hash text not null,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  constraint users_email_trimmed check (email = btrim(email)),
  constraint users_email_shape check (position('@' in email) > 1)
);

-- Email unica senza distinzione fra maiuscole e minuscole.
create unique index if not exists users_email_key on scena.users (lower(email));

-- Token opaco: in tabella va solo l'hash (sha256 esadecimale), mai il token.
create table if not exists scena.sessions (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null references scena.users (id) on delete cascade,
  token_hash   text not null unique,
  created_at   timestamptz not null default now(),
  last_used_at timestamptz,
  expires_at   timestamptz not null,
  revoked_at   timestamptz,
  constraint sessions_expiry_after_creation check (expires_at > created_at)
);

create index if not exists sessions_user_key on scena.sessions (user_id);
create index if not exists sessions_expiry_key on scena.sessions (expires_at);

-- ---------------------------------------------------------------------------
-- Catalogo media: condiviso da tutti gli utenti, popolato dal backend via TMDB
-- ---------------------------------------------------------------------------

create table if not exists scena.media_items (
  id                      uuid primary key default gen_random_uuid(),
  tmdb_id                 bigint not null,
  media_type              text not null check (media_type in ('movie', 'tv')),
  title                   text not null,
  original_title          text,
  poster_path             text,
  backdrop_path           text,
  overview                text not null default '',
  release_date            date,
  runtime_minutes         integer check (runtime_minutes is null or runtime_minutes >= 0),
  genres                  jsonb not null default '[]'::jsonb,
  tmdb_vote_average       double precision not null default 0,
  number_of_seasons       integer check (number_of_seasons is null or number_of_seasons >= 0),
  number_of_episodes      integer check (number_of_episodes is null or number_of_episodes >= 0),
  episode_runtime_minutes integer check (episode_runtime_minutes is null or episode_runtime_minutes > 0),
  tv_status               text,
  is_adult                boolean not null default false,
  created_at              timestamptz not null default now(),
  updated_at              timestamptz not null default now(),
  constraint media_items_tmdb_key unique (tmdb_id, media_type),
  constraint media_items_genres_array check (jsonb_typeof(genres) = 'array')
);

-- ---------------------------------------------------------------------------
-- Libreria: una riga per (utente, titolo)
-- ---------------------------------------------------------------------------

create table if not exists scena.library_entries (
  id                uuid primary key default gen_random_uuid(),
  user_id           uuid not null references scena.users (id) on delete cascade,
  media_item_id     uuid not null references scena.media_items (id) on delete restrict,
  status            text not null check (status in ('to_watch', 'in_progress', 'paused', 'completed', 'abandoned')),
  personal_rating   integer check (personal_rating is null or personal_rating between 1 and 10),
  personal_note     text,
  tags              jsonb not null default '[]'::jsonb,
  current_season    integer check (current_season is null or current_season > 0),
  current_episode   integer check (current_episode is null or current_episode > 0),
  last_activity_at  timestamptz not null default now(),
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  constraint library_entries_user_media_key unique (user_id, media_item_id),
  constraint library_entries_tags_array check (jsonb_typeof(tags) = 'array'),
  -- Serve alle chiavi esterne composte delle tabelle figlie: impedisce che una
  -- lista o un evento di un utente puntino a dati di un altro utente.
  constraint library_entries_id_user_key unique (id, user_id)
);

create index if not exists library_entries_user_activity_key
  on scena.library_entries (user_id, last_activity_at desc);
create index if not exists library_entries_media_key
  on scena.library_entries (media_item_id);

-- ---------------------------------------------------------------------------
-- Liste personali ("Da vedere" è quella di default)
-- ---------------------------------------------------------------------------

create table if not exists scena.library_lists (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references scena.users (id) on delete cascade,
  name       text not null check (length(btrim(name)) > 0),
  is_default boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint library_lists_id_user_key unique (id, user_id)
);

create unique index if not exists library_lists_user_name_key
  on scena.library_lists (user_id, lower(btrim(name)));

-- Al massimo una lista di default per utente.
create unique index if not exists library_lists_one_default_key
  on scena.library_lists (user_id) where is_default;

create table if not exists scena.library_list_entries (
  user_id          uuid not null,
  list_id          uuid not null,
  library_entry_id uuid not null,
  added_at         timestamptz not null default now(),
  primary key (list_id, library_entry_id),
  constraint library_list_entries_list_fkey
    foreign key (list_id, user_id) references scena.library_lists (id, user_id) on delete cascade,
  constraint library_list_entries_entry_fkey
    foreign key (library_entry_id, user_id) references scena.library_entries (id, user_id) on delete cascade
);

create index if not exists library_list_entries_entry_key
  on scena.library_list_entries (library_entry_id);

-- ---------------------------------------------------------------------------
-- Storico di visione (append-only)
-- ---------------------------------------------------------------------------

create table if not exists scena.viewing_events (
  id               uuid primary key default gen_random_uuid(),
  user_id          uuid not null,
  library_entry_id uuid not null,
  event_type       text not null check (event_type in ('started', 'episode_watched', 'paused', 'resumed', 'completed', 'abandoned')),
  season           integer check (season is null or season > 0),
  episode          integer check (episode is null or episode > 0),
  occurred_at      timestamptz not null default now(),
  note             text,
  constraint viewing_events_entry_fkey
    foreign key (library_entry_id, user_id) references scena.library_entries (id, user_id) on delete cascade
);

create index if not exists viewing_events_entry_key
  on scena.viewing_events (library_entry_id);
create index if not exists viewing_events_user_time_key
  on scena.viewing_events (user_id, occurred_at desc);

-- ---------------------------------------------------------------------------
-- Suggerimenti scartati
-- ---------------------------------------------------------------------------

create table if not exists scena.dismissed_suggestions (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null references scena.users (id) on delete cascade,
  tmdb_id      bigint not null,
  media_type   text not null check (media_type in ('movie', 'tv')),
  reason       text not null,
  dismissed_at timestamptz not null default now(),
  constraint dismissed_suggestions_user_media_key unique (user_id, tmdb_id, media_type)
);

create index if not exists dismissed_suggestions_user_key
  on scena.dismissed_suggestions (user_id);

-- ---------------------------------------------------------------------------
-- Preferenze: una riga per utente (prima era `id = 1`, single-row)
-- ---------------------------------------------------------------------------

create table if not exists scena.user_preferences (
  user_id                  uuid primary key references scena.users (id) on delete cascade,
  streaming_services       jsonb not null default '[]'::jsonb,
  preferred_genres         jsonb not null default '[]'::jsonb,
  avoided_genres           jsonb not null default '[]'::jsonb,
  preferred_runtime_minutes integer not null default 120 check (preferred_runtime_minutes > 0),
  hard_exclusions          jsonb not null default '{}'::jsonb,
  theme_mode               text not null default 'system' check (theme_mode in ('system', 'light', 'dark')),
  onboarding_completed     boolean not null default false,
  created_at               timestamptz not null default now(),
  updated_at               timestamptz not null default now(),
  constraint user_preferences_arrays check (
    jsonb_typeof(streaming_services) = 'array'
    and jsonb_typeof(preferred_genres) = 'array'
    and jsonb_typeof(avoided_genres) = 'array'
    and jsonb_typeof(hard_exclusions) = 'object'
  )
);

-- ---------------------------------------------------------------------------
-- Cache delle risposte TMDB, lato backend. Era `cached_entries` in Drift.
-- Non è per utente: la stessa risposta serve a tutti.
-- ---------------------------------------------------------------------------

create table if not exists scena.tmdb_cache (
  cache_key  text primary key,
  payload    jsonb not null,
  cached_at  timestamptz not null default now()
);

create index if not exists tmdb_cache_age_key on scena.tmdb_cache (cached_at);

-- ---------------------------------------------------------------------------
-- Trigger updated_at
-- ---------------------------------------------------------------------------

drop trigger if exists users_touch on scena.users;
create trigger users_touch before update on scena.users
  for each row execute function scena.set_updated_at();

drop trigger if exists media_items_touch on scena.media_items;
create trigger media_items_touch before update on scena.media_items
  for each row execute function scena.set_updated_at();

drop trigger if exists library_entries_touch on scena.library_entries;
create trigger library_entries_touch before update on scena.library_entries
  for each row execute function scena.set_updated_at();

drop trigger if exists library_lists_touch on scena.library_lists;
create trigger library_lists_touch before update on scena.library_lists
  for each row execute function scena.set_updated_at();

drop trigger if exists user_preferences_touch on scena.user_preferences;
create trigger user_preferences_touch before update on scena.user_preferences
  for each row execute function scena.set_updated_at();

-- ---------------------------------------------------------------------------
-- Chiusura: lo schema non è raggiungibile dalle API pubbliche di Supabase.
-- RLS senza policy + revoca dei grant: se un domani esponessi lo schema,
-- anon e authenticated non vedrebbero comunque nulla. Il backend si connette
-- con il ruolo `postgres` (owner), che non è soggetto a RLS.
-- ---------------------------------------------------------------------------

alter table scena.users                enable row level security;
alter table scena.sessions             enable row level security;
alter table scena.media_items          enable row level security;
alter table scena.library_entries      enable row level security;
alter table scena.library_lists        enable row level security;
alter table scena.library_list_entries enable row level security;
alter table scena.viewing_events       enable row level security;
alter table scena.dismissed_suggestions enable row level security;
alter table scena.user_preferences     enable row level security;
alter table scena.tmdb_cache           enable row level security;

do $$
begin
  if exists (select 1 from pg_roles where rolname = 'anon') then
    revoke all on all tables in schema scena from anon;
  end if;
  if exists (select 1 from pg_roles where rolname = 'authenticated') then
    revoke all on all tables in schema scena from authenticated;
  end if;
end;
$$;
