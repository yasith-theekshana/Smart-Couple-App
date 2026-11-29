create schema smartcouple_private;
revoke all on schema smartcouple_private from public, anon, authenticated, service_role;
grant usage on schema smartcouple_private to authenticated;

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  username text not null,
  preferred_language text not null default 'fr',
  created_at timestamptz not null default statement_timestamp(),
  updated_at timestamptz not null default statement_timestamp(),
  constraint profiles_username_valid check (
    char_length(username) between 1 and 50
    and username !~ '^[[:space:]]|[[:space:]]$|[[:cntrl:]]'
  ),
  constraint profiles_language_valid check (preferred_language in ('fr', 'en'))
);

create table public.couples (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  created_by uuid not null references public.profiles (id) on delete restrict,
  currency text not null default 'EUR',
  created_at timestamptz not null default statement_timestamp(),
  updated_at timestamptz not null default statement_timestamp(),
  constraint couples_name_valid check (
    char_length(name) between 1 and 60
    and name !~ '^[[:space:]]|[[:space:]]$|[[:cntrl:]]'
  ),
  constraint couples_currency_valid check (
    currency in ('EUR', 'LKR', 'USD', 'GBP', 'CAD', 'AUD', 'INR')
  )
);

create index couples_created_by_idx on public.couples (created_by);

create table public.couple_members (
  couple_id uuid not null references public.couples (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  role text not null,
  joined_at timestamptz not null default statement_timestamp(),
  constraint couple_members_pkey primary key (couple_id, user_id),
  constraint couple_members_one_workspace unique (user_id),
  constraint couple_members_role_valid check (role in ('owner', 'partner')),
  -- The two possible roles are also the two available seats. PostgreSQL's
  -- unique index arbitrates concurrent attempts to occupy the same seat.
  constraint couple_members_one_per_role unique (couple_id, role)
);

alter table public.profiles enable row level security;
alter table public.couples enable row level security;
alter table public.couple_members enable row level security;

revoke all on public.profiles, public.couples, public.couple_members
  from public, anon, authenticated, service_role;
grant select on public.profiles, public.couples, public.couple_members
  to authenticated;
grant update (username, preferred_language) on public.profiles to authenticated;

create function smartcouple_private.touch_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := pg_catalog.statement_timestamp();
  return new;
end;
$$;

create trigger profiles_touch_updated_at before update on public.profiles
for each row execute function smartcouple_private.touch_updated_at();

create trigger couples_touch_updated_at before update on public.couples
for each row execute function smartcouple_private.touch_updated_at();

create function smartcouple_private.is_verified()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from auth.users as u
    where u.id = (select auth.uid())
      and u.email_confirmed_at is not null
      and nullif(u.email, '') is not null
      and (u.banned_until is null or u.banned_until <= pg_catalog.now())
  );
$$;

create function smartcouple_private.is_couple_member(workspace_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select (select smartcouple_private.is_verified()) and exists (
    select 1 from public.couple_members as m
    where m.couple_id = workspace_id and m.user_id = (select auth.uid())
  );
$$;

create policy profiles_read_own on public.profiles
for select to authenticated
using (id = (select auth.uid()) and (select smartcouple_private.is_verified()));

create policy profiles_update_own on public.profiles
for update to authenticated
using (id = (select auth.uid()) and (select smartcouple_private.is_verified()))
with check (id = (select auth.uid()) and (select smartcouple_private.is_verified()));

create policy couples_read_members on public.couples
for select to authenticated
using (smartcouple_private.is_couple_member(id));

create policy couple_members_read_workspace on public.couple_members
for select to authenticated
using (smartcouple_private.is_couple_member(couple_id));

create function smartcouple_private.initial_username(metadata jsonb)
returns text
language sql
immutable
set search_path = ''
as $$
  select coalesce((
    select candidate
    from (
      select case when pg_catalog.jsonb_typeof(metadata -> 'display_name') = 'string'
        then pg_catalog.regexp_replace(
          metadata ->> 'display_name', '^[[:space:]]+|[[:space:]]+$', '', 'g'
        )
      end as candidate
    ) as names
    where pg_catalog.char_length(candidate) between 1 and 50
      and candidate !~ '[[:cntrl:]]'
  ), 'SmartCouple');
$$;

create function smartcouple_private.initial_language(metadata jsonb)
returns text
language sql
immutable
set search_path = ''
as $$
  select case when metadata ->> 'preferred_language' = 'en' then 'en' else 'fr' end;
$$;

-- Invoker-only administrative backfill, shared by the migration and its tests.
create function smartcouple_private.backfill_profiles()
returns void
language sql
set search_path = ''
as $$
  insert into public.profiles (id, username, preferred_language)
  select u.id,
    smartcouple_private.initial_username(u.raw_user_meta_data),
    smartcouple_private.initial_language(u.raw_user_meta_data)
  from auth.users as u
  where u.email_confirmed_at is not null and nullif(u.email, '') is not null
    and (u.banned_until is null or u.banned_until <= pg_catalog.now())
  on conflict (id) do nothing;
$$;

create function public.ensure_my_profile()
returns public.profiles
language plpgsql
security definer
set search_path = ''
as $$
declare
  caller uuid := auth.uid();
  profile public.profiles;
begin
  if caller is null or not smartcouple_private.is_verified() then
    raise exception 'Verified account required' using errcode = '42501';
  end if;

  insert into public.profiles (id, username, preferred_language)
  select u.id,
    smartcouple_private.initial_username(u.raw_user_meta_data),
    smartcouple_private.initial_language(u.raw_user_meta_data)
  from auth.users as u where u.id = caller
  on conflict (id) do nothing;

  select * into strict profile from public.profiles where id = caller;
  return profile;
end;
$$;

create function public.create_couple(workspace_name text, workspace_currency text default 'EUR')
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  caller uuid := auth.uid();
  workspace_id uuid;
begin
  if caller is null or not smartcouple_private.is_verified() then
    raise exception 'Verified account required' using errcode = '42501';
  end if;

  perform public.ensure_my_profile();
  insert into public.couples (name, created_by, currency)
  values (
    pg_catalog.regexp_replace(workspace_name, '^[[:space:]]+|[[:space:]]+$', '', 'g'),
    caller,
    workspace_currency
  )
  returning id into workspace_id;

  insert into public.couple_members (couple_id, user_id, role)
  values (workspace_id, caller, 'owner');

  return workspace_id;
end;
$$;

revoke execute on all functions in schema smartcouple_private
  from public, anon, authenticated, service_role;
grant execute on function smartcouple_private.is_verified(),
  smartcouple_private.is_couple_member(uuid) to authenticated;

revoke execute on function public.ensure_my_profile(), public.create_couple(text, text)
  from public, anon, authenticated, service_role;
grant execute on function public.ensure_my_profile(), public.create_couple(text, text)
  to authenticated;

select smartcouple_private.backfill_profiles();
