create table public.operations_admin (
  singleton boolean primary key default true check (singleton),
  user_id uuid not null unique references auth.users(id) on delete cascade
);
alter table public.operations_admin enable row level security;
revoke all on public.operations_admin from public, anon, authenticated, service_role;
insert into public.operations_admin (user_id)
select u.id from auth.users u join public.admin_users a on a.user_id=u.id
where lower(u.email)='couplesmart751@gmail.com' and u.email_confirmed_at is not null;

create function public.is_operations_admin() returns boolean
language sql stable security definer set search_path='' as $$
  select smartcouple_private.is_verified() and exists (
    select 1 from public.operations_admin o join public.admin_users a using (user_id)
    where o.user_id=(select auth.uid())
  )
$$;
revoke execute on function public.is_operations_admin() from public, anon, authenticated, service_role;
grant execute on function public.is_operations_admin() to authenticated;

create function smartcouple_private.require_operations_admin() returns void
language plpgsql stable set search_path='' as $$
begin
  if not public.is_operations_admin() then
    raise exception 'Administration access required' using errcode='42501';
  end if;
end $$;
revoke execute on function smartcouple_private.require_operations_admin() from public, anon, authenticated, service_role;

create index operations_couple_created_idx on public.couples (created_at);

create function public.operations_users(
  p_search text default '', p_verified boolean default null, p_status text default null,
  p_language text default null, p_sort text default 'registered', p_desc boolean default true,
  p_page integer default 0
) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare result jsonb;
begin
  perform smartcouple_private.require_operations_admin();
  with filtered as (
    select u.id, u.email::text as email, u.email_confirmed_at is not null as verified,
      u.created_at as registered_at, u.last_sign_in_at,
      case when u.banned_until > statement_timestamp() then 'banned' else 'not_banned' end as status,
      p.preferred_language
    from auth.users u left join public.profiles p on p.id=u.id
    where strpos(lower(coalesce(u.email,'')),lower(left(coalesce(p_search,''),254)))>0
      or coalesce(p_search,'')=''
  ), matching as (
    select * from filtered f
    where (p_verified is null or verified=p_verified)
      and (p_status is null or status=p_status)
      and (p_language is null or preferred_language=p_language)
  ), ranked as (
    select m.*, row_number() over (order by
      case when p_desc then case when p_sort='signin' then last_sign_in_at else registered_at end end desc nulls last,
      case when not p_desc then case when p_sort='signin' then last_sign_in_at else registered_at end end asc nulls last,id
    ) as position from matching m
  ), page as (
    select * from ranked order by position limit 25 offset greatest(coalesce(p_page,0),0)::bigint*25
  )
  select jsonb_build_object('total',(select count(*) from matching),'rows',
    coalesce((select jsonb_agg(to_jsonb(p)-'id'-'position' order by position) from page p),'[]'::jsonb)) into result;
  return result;
end $$;
revoke execute on function public.operations_users(text,boolean,text,text,text,boolean,integer) from public, anon, authenticated, service_role;
grant execute on function public.operations_users(text,boolean,text,text,text,boolean,integer) to authenticated;

create function smartcouple_private.active_workspace_count() returns bigint
language plpgsql stable set search_path='' as $$
declare result bigint;
begin
  if not exists(select 1 from pg_catalog.pg_attribute where attrelid='public.couples'::regclass and attname='archived_at' and not attisdropped) then
    return null;
  end if;
  execute 'select count(*) from public.couples where archived_at is null' into result;
  return result;
end $$;
revoke execute on function smartcouple_private.active_workspace_count() from public, anon, authenticated, service_role;

create function public.operations_workspaces(
  p_from date default null, p_to date default null, p_desc boolean default true, p_page integer default 0
) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare result jsonb;
begin
  perform smartcouple_private.require_operations_admin();
  with matching as (
    select created_at,id from public.couples
    where (p_from is null or created_at >= (p_from::timestamp at time zone 'UTC'))
      and (p_to is null or created_at < ((p_to+1)::timestamp at time zone 'UTC'))
  ), page as (
    select created_at, row_number() over (order by
      case when p_desc then created_at end desc, case when not p_desc then created_at end asc,id
    ) as position
    from matching order by position limit 25 offset greatest(coalesce(p_page,0),0)::bigint*25
  )
  select jsonb_build_object('total',(select count(*) from public.couples),
    'active',smartcouple_private.active_workspace_count(),
    'filtered',(select count(*) from matching),
    'rows',coalesce((select jsonb_agg(created_at order by position) from page),'[]'::jsonb)) into result;
  return result;
end $$;
revoke execute on function public.operations_workspaces(date,date,boolean,integer) from public, anon, authenticated, service_role;
grant execute on function public.operations_workspaces(date,date,boolean,integer) to authenticated;

create table public.app_announcements (
  id uuid primary key default gen_random_uuid(),
  title_fr text not null check (length(btrim(title_fr)) between 1 and 160),
  message_fr text not null check (length(btrim(message_fr)) between 1 and 10000),
  title_en text check (length(btrim(title_en)) between 1 and 160),
  message_en text check (length(btrim(message_en)) between 1 and 10000),
  kind text not null check (kind in ('general','update','important','feature')),
  status text not null default 'draft' check (status in ('draft','published')),
  starts_at timestamptz not null,
  expires_at timestamptz,
  created_at timestamptz not null default statement_timestamp(),
  updated_at timestamptz not null default statement_timestamp(),
  check (expires_at is null or expires_at>starts_at)
);
create index app_announcements_schedule_idx on public.app_announcements (starts_at,expires_at) where status='published';
alter table public.app_announcements enable row level security;
revoke all on public.app_announcements from public, anon, authenticated, service_role;
grant select, delete on public.app_announcements to authenticated;
grant insert(title_fr,message_fr,title_en,message_en,kind,status,starts_at,expires_at),
  update(title_fr,message_fr,title_en,message_en,kind,status,starts_at,expires_at) on public.app_announcements to authenticated;
create policy announcements_admin on public.app_announcements for all to authenticated
  using ((select public.is_operations_admin())) with check ((select public.is_operations_admin()));
create policy announcements_reader on public.app_announcements for select to authenticated
  using (status='published' and starts_at<=statement_timestamp()
    and (expires_at is null or expires_at>statement_timestamp())
    and (select smartcouple_private.is_verified()));
create trigger touch_app_announcements before update on public.app_announcements
  for each row execute function smartcouple_private.touch_updated_at();

create table public.app_release_settings (
  singleton boolean primary key default true check (singleton),
  latest_version text not null check (latest_version ~ '^[0-9]+\.[0-9]+\.[0-9]+$'),
  latest_build integer not null check (latest_build between 1 and 2100000000),
  minimum_version text not null check (minimum_version ~ '^[0-9]+\.[0-9]+\.[0-9]+$'),
  minimum_build integer not null check (minimum_build between 1 and latest_build),
  apk_url text not null check (length(apk_url)<=2048 and apk_url ~ '^https://[^[:space:][:cntrl:]]+$'),
  released_on date not null,
  notes_fr text not null default '' check (length(notes_fr)<=10000),
  notes_en text not null default '' check (length(notes_en)<=10000),
  update_required boolean not null default false,
  support_email text not null check (length(support_email)<=254 and support_email ~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$'),
  support_url text check (length(support_url)<=2048 and support_url ~ '^https://[^[:space:][:cntrl:]]+$'),
  support_phone text check (length(support_phone)<=40),
  updated_at timestamptz not null default statement_timestamp(),
  check (string_to_array(minimum_version,'.')::numeric[] <= string_to_array(latest_version,'.')::numeric[]),
  check (not update_required or minimum_build>1)
);
alter table public.app_release_settings enable row level security;
revoke all on public.app_release_settings from public, anon, authenticated, service_role;
grant select on public.app_release_settings to anon,authenticated;
grant insert(latest_version,latest_build,minimum_version,minimum_build,apk_url,released_on,notes_fr,notes_en,update_required,support_email,support_url,support_phone),
  update(latest_version,latest_build,minimum_version,minimum_build,apk_url,released_on,notes_fr,notes_en,update_required,support_email,support_url,support_phone)
  on public.app_release_settings to authenticated;
create policy release_public_read on public.app_release_settings for select to anon,authenticated using (true);
create policy release_admin_insert on public.app_release_settings for insert to authenticated with check ((select public.is_operations_admin()));
create policy release_admin_update on public.app_release_settings for update to authenticated using ((select public.is_operations_admin())) with check ((select public.is_operations_admin()));
create trigger touch_app_release_settings before update on public.app_release_settings
  for each row execute function smartcouple_private.touch_updated_at();

create table public.app_legal_versions (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('privacy','terms')),
  version text not null check (version ~ '^[0-9]+(\.[0-9]+){0,2}$' and length(version)<=24),
  title_fr text not null check (length(btrim(title_fr)) between 1 and 160),
  content_fr text not null check (length(btrim(content_fr)) between 1 and 50000),
  title_en text check (length(btrim(title_en)) between 1 and 160),
  content_en text check (length(btrim(content_en)) between 1 and 50000),
  effective_on date not null,
  status text not null default 'draft' check (status in ('draft','published')),
  published_at timestamptz,
  created_at timestamptz not null default statement_timestamp(),
  updated_at timestamptz not null default statement_timestamp(),
  unique(kind,version),
  check ((status='published')=(published_at is not null))
);
create index app_legal_current_idx on public.app_legal_versions (kind,effective_on desc,published_at desc) where status='published';
alter table public.app_legal_versions enable row level security;
revoke all on public.app_legal_versions from public, anon, authenticated, service_role;
grant select on public.app_legal_versions to authenticated;
grant insert(kind,version,title_fr,content_fr,title_en,content_en,effective_on,status),
  update(kind,version,title_fr,content_fr,title_en,content_en,effective_on,status) on public.app_legal_versions to authenticated;
create policy legal_admin_read on public.app_legal_versions for select to authenticated using ((select public.is_operations_admin()));
create policy legal_admin_insert on public.app_legal_versions for insert to authenticated with check ((select public.is_operations_admin()));
create policy legal_admin_draft_update on public.app_legal_versions for update to authenticated using (status='draft' and (select public.is_operations_admin())) with check ((select public.is_operations_admin()));
create function smartcouple_private.set_legal_publication() returns trigger
language plpgsql set search_path='' as $$
begin
  if new.status='published' then new.published_at:=statement_timestamp(); end if;
  return new;
end $$;
revoke execute on function smartcouple_private.set_legal_publication() from public, anon, authenticated, service_role;
create trigger publish_legal_version before insert or update on public.app_legal_versions
  for each row execute function smartcouple_private.set_legal_publication();
create trigger touch_app_legal_versions before update on public.app_legal_versions
  for each row execute function smartcouple_private.touch_updated_at();

create function public.current_app_legal(p_kind text) returns jsonb
language sql stable security definer set search_path='' as $$
  select jsonb_build_object('id',id,'kind',kind,'version',version,'effective_on',effective_on,
    'title_fr',title_fr,'title_en',title_en,'content_fr',content_fr,'content_en',content_en)
  from public.app_legal_versions
  where kind=p_kind and status='published' and effective_on<=(statement_timestamp() at time zone 'UTC')::date
  order by effective_on desc,published_at desc,id desc limit 1
$$;
revoke execute on function public.current_app_legal(text) from public, anon, authenticated, service_role;
grant execute on function public.current_app_legal(text) to anon,authenticated;

create function public.operations_dashboard(p_period text default '7') returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare
  utc_today date := (statement_timestamp() at time zone 'UTC')::date;
  utc_month date := date_trunc('month',utc_today)::date;
  utc_year date := date_trunc('year',utc_today)::date;
  first_day date;
  step interval;
  result jsonb;
begin
  perform smartcouple_private.require_operations_admin();
  first_day := case p_period when 'year' then utc_year when '30' then utc_today-29 else utc_today-6 end;
  step := case when p_period='year' then interval '1 month' else interval '1 day' end;
  with buckets as (
    select d from generate_series(first_day::timestamp,utc_today::timestamp,step) g(d)
  )
  select jsonb_build_object(
    'users',(select jsonb_build_object('total',count(*),'verified',count(email_confirmed_at),
      'unverified',count(*)-count(email_confirmed_at),
      'today',count(*) filter (where created_at >= (utc_today::timestamp at time zone 'UTC')),
      'month',count(*) filter (where created_at >= (utc_month::timestamp at time zone 'UTC'))) from auth.users),
    'workspaces',jsonb_build_object('total',(select count(*) from public.couples),'active',smartcouple_private.active_workspace_count()),
    'announcements',(select jsonb_build_object('total',count(*),
      'published',count(*) filter(where status='published'),
      'draft',count(*) filter(where status='draft'),
      'expired',count(*) filter(where status='published' and expires_at<=statement_timestamp())) from public.app_announcements),
    'release',(select jsonb_build_object('version',latest_version,'released_on',released_on) from public.app_release_settings),
    'registrations',(select jsonb_agg(jsonb_build_object('date',d::date,'count',(
      select count(*) from auth.users u where u.created_at>=(d at time zone 'UTC') and u.created_at<((d+step) at time zone 'UTC')
    )) order by d) from buckets)
  ) into result;
  return result;
end $$;
revoke execute on function public.operations_dashboard(text) from public, anon, authenticated, service_role;
grant execute on function public.operations_dashboard(text) to authenticated;
