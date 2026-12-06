-- TorneoForge Online Live Sync Schema for Supabase
-- Run this script once in Supabase -> SQL Editor -> New Query -> Run

-- 1. Public read-only tournament snapshots (safe for spectators & Realtime)
create table if not exists public.online_tournaments (
  share_code text primary key,
  tournament_id text not null,
  name text not null,
  sport_name text not null,
  format text not null,
  has_pin boolean not null default false,
  payload jsonb not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_online_tournaments_updated_at
  on public.online_tournaments (updated_at desc);

-- 2. Private organizer secrets table (never readable via REST or Realtime)
create table if not exists public.online_tournament_secrets (
  share_code text primary key
    references public.online_tournaments(share_code) on delete cascade,
  creator_token_hash text,
  pin_hash text,
  updated_at timestamptz not null default now()
);

alter table public.online_tournaments enable row level security;
alter table public.online_tournament_secrets enable row level security;

-- Drop & recreate read policy idempotently
drop policy if exists "Public read online_tournaments" on public.online_tournaments;
create policy "Public read online_tournaments"
  on public.online_tournaments
  for select
  to anon, authenticated
  using (true);

-- Note: No INSERT/UPDATE/DELETE policies on online_tournaments or any policies
-- on online_tournament_secrets. All writes go through SECURITY DEFINER RPCs below.

-- 3. Internal SHA-256 helper (built-in PostgreSQL pg_catalog.sha256)
create or replace function public._tf_sha256(p_input text)
returns text
language sql
immutable
as $$
  select encode(sha256(convert_to(p_input, 'UTF8')), 'hex');
$$;

-- 4. Publish / update a tournament online after validating creatorToken or organizer PIN
create or replace function public.upsert_online_tournament(
  p_share_code text,
  p_tournament_id text,
  p_name text,
  p_sport_name text,
  p_format text,
  p_payload jsonb,
  p_creator_token text default null,
  p_pin text default null,
  p_new_pin text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_code text := upper(trim(coalesce(p_share_code, '')));
  v_clean_token text := nullif(trim(coalesce(p_creator_token, '')), '');
  v_clean_pin text := nullif(trim(coalesce(p_pin, '')), '');
  v_secret public.online_tournament_secrets%rowtype;
  v_token_ok boolean := false;
  v_pin_ok boolean := false;
  v_next_pin_hash text;
  v_has_pin boolean := false;
  v_now timestamptz := now();
begin
  if v_code = '' then
    raise exception 'SHARE_CODE_REQUIRED';
  end if;

  select * into v_secret
  from public.online_tournament_secrets
  where share_code = v_code;

  if not found then
    if v_clean_token is null and nullif(trim(coalesce(p_new_pin, p_pin, '')), '') is null then
      raise exception 'ORGANIZER_TOKEN_OR_PIN_REQUIRED' using errcode = '42501';
    end if;

    v_next_pin_hash := case
      when nullif(trim(coalesce(p_new_pin, p_pin, '')), '') is not null
        then public._tf_sha256(v_code || ':' || trim(coalesce(p_new_pin, p_pin)))
      else null
    end;
    v_has_pin := v_next_pin_hash is not null;

    insert into public.online_tournaments (
      share_code,
      tournament_id,
      name,
      sport_name,
      format,
      has_pin,
      payload,
      created_at,
      updated_at
    ) values (
      v_code,
      coalesce(nullif(trim(p_tournament_id), ''), v_code),
      coalesce(nullif(trim(p_name), ''), 'Torneo'),
      coalesce(nullif(trim(p_sport_name), ''), 'Deporte'),
      coalesce(nullif(trim(p_format), ''), 'league'),
      v_has_pin,
      p_payload,
      v_now,
      v_now
    );

    insert into public.online_tournament_secrets (
      share_code,
      creator_token_hash,
      pin_hash,
      updated_at
    ) values (
      v_code,
      case when v_clean_token is not null then public._tf_sha256(v_clean_token) else null end,
      v_next_pin_hash,
      v_now
    );
  else
    v_token_ok := (
      v_secret.creator_token_hash is not null
      and v_clean_token is not null
      and v_secret.creator_token_hash = public._tf_sha256(v_clean_token)
    );
    v_pin_ok := (
      v_secret.pin_hash is not null
      and v_clean_pin is not null
      and v_secret.pin_hash = public._tf_sha256(v_code || ':' || v_clean_pin)
    );

    if not (v_token_ok or v_pin_ok) then
      raise exception 'INVALID_ORGANIZER_CREDENTIALS' using errcode = '42501';
    end if;

    if p_new_pin is null then
      v_next_pin_hash := v_secret.pin_hash;
    elsif trim(p_new_pin) = '' then
      v_next_pin_hash := null;
    else
      v_next_pin_hash := public._tf_sha256(v_code || ':' || trim(p_new_pin));
    end if;
    v_has_pin := v_next_pin_hash is not null;

    update public.online_tournaments
    set
      tournament_id = coalesce(nullif(trim(p_tournament_id), ''), tournament_id),
      name = coalesce(nullif(trim(p_name), ''), name),
      sport_name = coalesce(nullif(trim(p_sport_name), ''), sport_name),
      format = coalesce(nullif(trim(p_format), ''), format),
      has_pin = v_has_pin,
      payload = p_payload,
      updated_at = v_now
    where share_code = v_code;

    update public.online_tournament_secrets
    set
      pin_hash = v_next_pin_hash,
      updated_at = v_now
    where share_code = v_code;
  end if;

  return jsonb_build_object(
    'ok', true,
    'share_code', v_code,
    'has_pin', v_has_pin,
    'updated_at', v_now
  );
end;
$$;

-- 5. Verify an organizer PIN from another device before unlocking editing
create or replace function public.verify_organizer_pin(
  p_share_code text,
  p_pin text
)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  v_code text := upper(trim(coalesce(p_share_code, '')));
  v_clean_pin text := nullif(trim(coalesce(p_pin, '')), '');
  v_pin_hash text;
begin
  if v_code = '' or v_clean_pin is null then
    return false;
  end if;

  select pin_hash into v_pin_hash
  from public.online_tournament_secrets
  where share_code = v_code;

  if not found or v_pin_hash is null then
    return false;
  end if;

  return v_pin_hash = public._tf_sha256(v_code || ':' || v_clean_pin);
end;
$$;

-- 6. Remove a tournament from online sync (creator token or PIN required)
create or replace function public.delete_online_tournament(
  p_share_code text,
  p_creator_token text default null,
  p_pin text default null
)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  v_code text := upper(trim(coalesce(p_share_code, '')));
  v_clean_token text := nullif(trim(coalesce(p_creator_token, '')), '');
  v_clean_pin text := nullif(trim(coalesce(p_pin, '')), '');
  v_secret public.online_tournament_secrets%rowtype;
  v_token_ok boolean := false;
  v_pin_ok boolean := false;
begin
  if v_code = '' then
    return false;
  end if;

  select * into v_secret
  from public.online_tournament_secrets
  where share_code = v_code;

  if not found then
    return true;
  end if;

  v_token_ok := (
    v_secret.creator_token_hash is not null
    and v_clean_token is not null
    and v_secret.creator_token_hash = public._tf_sha256(v_clean_token)
  );
  v_pin_ok := (
    v_secret.pin_hash is not null
    and v_clean_pin is not null
    and v_secret.pin_hash = public._tf_sha256(v_code || ':' || v_clean_pin)
  );

  if not (v_token_ok or v_pin_ok) then
    raise exception 'INVALID_ORGANIZER_CREDENTIALS' using errcode = '42501';
  end if;

  delete from public.online_tournaments where share_code = v_code;
  return true;
end;
$$;

-- 7. Permissions for mobile client (Publishable/Anon key)
grant select on public.online_tournaments to anon, authenticated;
grant execute on function public.upsert_online_tournament(text, text, text, text, text, jsonb, text, text, text) to anon, authenticated;
grant execute on function public.verify_organizer_pin(text, text) to anon, authenticated;
grant execute on function public.delete_online_tournament(text, text, text) to anon, authenticated;
revoke all on function public._tf_sha256(text) from public;

-- 8. Enable Supabase Realtime updates for spectators
do $$
begin
  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'online_tournaments'
  ) then
    alter publication supabase_realtime add table public.online_tournaments;
  end if;
end $$;

-- 9. Remote discrete sponsor banners (managed directly in Supabase Table Editor)
create table if not exists public.sponsored_banners (
  id text primary key,
  badge text not null default 'PATROCINADO',
  title text not null,
  subtitle text not null,
  contact_email text not null default 'victoromand@gmail.com',
  target_url text,
  is_active boolean not null default true,
  priority int not null default 0,
  starts_at timestamptz,
  ends_at timestamptz,
  updated_at timestamptz not null default now()
);

alter table public.sponsored_banners enable row level security;

drop policy if exists "Public read active sponsored_banners" on public.sponsored_banners;
create policy "Public read active sponsored_banners"
  on public.sponsored_banners
  for select
  to anon, authenticated
  using (
    is_active = true
    and (starts_at is null or starts_at <= now())
    and (ends_at is null or ends_at >= now())
  );

grant select on public.sponsored_banners to anon, authenticated;

-- Optional example sponsor row (uncomment or edit in Table Editor when renting the space):
-- insert into public.sponsored_banners (id, badge, title, subtitle, contact_email, target_url, priority)
-- values (
--   'club_ejemplo',
--   'PATROCINADO',
--   'Canchas El Parque',
--   'Reserva tu cancha nocturna con 15% de descuento',
--   'victoromand@gmail.com',
--   'https://lilkongw.github.io/TorneoForge/',
--   10
-- ) on conflict (id) do nothing;
