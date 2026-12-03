-- Uses the existing Privacy & Legal version catalog.
create or replace function public.current_app_legal(p_kind text) returns jsonb
language sql stable security definer set search_path='' as $$
  select jsonb_build_object('id',id,'kind',kind,'version',version,'effective_on',effective_on,
    'title_fr',title_fr,'title_en',title_en,'content_fr',content_fr,'content_en',content_en)
  from public.app_legal_versions
  where kind=p_kind and status='published' and effective_on<=(statement_timestamp() at time zone 'UTC')::date
  order by effective_on desc,published_at desc,id desc limit 1
$$;

create function public.current_registration_legal() returns jsonb
language sql stable security invoker set search_path='' as $$
  select jsonb_build_object('privacy',public.current_app_legal('privacy'),
    'terms',public.current_app_legal('terms'))
$$;
revoke execute on function public.current_registration_legal() from public, anon, authenticated, service_role;
grant execute on function public.current_registration_legal() to anon, authenticated;

alter table public.app_legal_versions
  add constraint app_legal_version_identity unique (id,kind,version);

create table public.registration_legal_agreements (
  user_id uuid not null references auth.users(id) on delete cascade,
  document_id uuid not null,
  document_kind text not null check (document_kind in ('privacy','terms')),
  document_version text not null,
  displayed_language text not null check (displayed_language in ('fr','en')),
  accepted_at timestamptz not null default clock_timestamp(),
  primary key (user_id,document_id),
  foreign key (document_id,document_kind,document_version)
    references public.app_legal_versions(id,kind,version)
);
create index registration_legal_agreements_document_idx
  on public.registration_legal_agreements(document_id);
alter table public.registration_legal_agreements enable row level security;
revoke all on public.registration_legal_agreements from public,anon,authenticated,service_role;
grant select on public.registration_legal_agreements to authenticated;
create policy registration_legal_agreements_own_read on public.registration_legal_agreements
  for select to authenticated
  using (user_id=(select auth.uid()) and (select smartcouple_private.is_verified()));

create function smartcouple_private.guard_legal_revision() returns trigger
language plpgsql set search_path='' as $$
begin
  if tg_op <> 'INSERT' and old.status='published' then
    raise exception 'Published legal revisions are immutable' using errcode='55000';
  end if;
  if tg_op='DELETE' then return old; end if;
  if new.status='published' then
    perform pg_advisory_xact_lock(261203,1);
  end if;
  return new;
end $$;
revoke execute on function smartcouple_private.guard_legal_revision() from public,anon,authenticated,service_role;
create trigger guard_legal_revision before insert or update or delete
  on public.app_legal_versions for each row execute function smartcouple_private.guard_legal_revision();

create function smartcouple_private.record_signup_agreements() returns trigger
language plpgsql security definer set search_path='' as $$
declare
  agreement jsonb := new.raw_user_meta_data->'registration_agreement';
  current_documents jsonb;
  document jsonb;
  language text;
  accepted_time timestamptz;
  kind text;
begin
  if agreement->'accepted' is distinct from 'true'::jsonb
      or coalesce(agreement->>'language','') not in ('fr','en') then
    raise exception 'Registration agreement required' using errcode='23514';
  end if;
  perform pg_advisory_xact_lock(261203,1);
  current_documents := public.current_registration_legal();
  accepted_time := clock_timestamp();
  foreach kind in array array['privacy','terms'] loop
    document := current_documents->kind;
    if document->>'id' is null
        or document->>'id' is distinct from (agreement->kind)->>'id'
        or document->>'version' is distinct from (agreement->kind)->>'version' then
      raise exception 'Current legal documents required' using errcode='23514';
    end if;
    language := case when agreement->>'language'='en'
      and document->>'title_en' is not null and document->>'content_en' is not null
      then 'en' else 'fr' end;
    insert into public.registration_legal_agreements(
      user_id,document_id,document_kind,document_version,displayed_language,accepted_at
    ) values(new.id,(document->>'id')::uuid,kind,document->>'version',language,accepted_time);
  end loop;
  return new;
end $$;
revoke execute on function smartcouple_private.record_signup_agreements() from public,anon,authenticated,service_role;
create trigger smartcouple_record_signup_agreements after insert on auth.users
  for each row execute function smartcouple_private.record_signup_agreements();
