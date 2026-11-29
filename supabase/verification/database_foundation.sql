-- Run using psql with ON_ERROR_STOP against an isolated, migrated database.
begin;

insert into auth.users (id, email, email_confirmed_at, raw_user_meta_data) values
  ('70400000-0000-4000-8000-000000000001', 'owner-04@example.invalid', now(),
    '{"display_name":"  Camille  ","preferred_language":"en","role":"admin"}'),
  ('70400000-0000-4000-8000-000000000002', 'partner-04@example.invalid', now(),
    '{"display_name":"   ","preferred_language":"de"}'),
  ('70400000-0000-4000-8000-000000000003', 'other-04@example.invalid', now(),
    '{}'),
  ('70400000-0000-4000-8000-000000000004', 'unverified-04@example.invalid', null,
    '{"display_name":"Unverified"}');

-- Exercise the same administrative function called by the migration.
select smartcouple_private.backfill_profiles();
do $$
begin
  if not exists (select 1 from public.profiles where
      id = '70400000-0000-4000-8000-000000000001'
      and username = 'Camille' and preferred_language = 'en')
     or not exists (select 1 from public.profiles where
      id = '70400000-0000-4000-8000-000000000002'
      and username = 'SmartCouple' and preferred_language = 'fr')
     or exists (select 1 from public.profiles where
      id = '70400000-0000-4000-8000-000000000004') then
    raise exception 'Backfill failed to normalize metadata or filter unverified users';
  end if;
end;
$$;

set local role anon;
do $$
begin
  begin
    perform 1 from public.profiles;
    raise exception 'Anonymous profile read succeeded';
  exception when insufficient_privilege then null;
  end;
  begin
    perform 1 from public.couples;
    raise exception 'Anonymous couple read succeeded';
  exception when insufficient_privilege then null;
  end;
  begin
    perform 1 from public.couple_members;
    raise exception 'Anonymous membership read succeeded';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.ensure_my_profile();
    raise exception 'Anonymous profile RPC succeeded';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.create_couple('Anonymous');
    raise exception 'Anonymous workspace RPC succeeded';
  exception when insufficient_privilege then null;
  end;
end;
$$;
reset role;

-- This confirmed account was created after backfill.
insert into auth.users (id, email, email_confirmed_at, raw_user_meta_data) values
  ('70400000-0000-4000-8000-000000000005', 'new-04@example.invalid', now(),
   '{"display_name":"  New user  ","preferred_language":"fr","role":"owner"}');

set local role authenticated;
set local request.jwt.claim.sub = '70400000-0000-4000-8000-000000000005';
set local request.jwt.claims = '{"sub":"70400000-0000-4000-8000-000000000005","role":"authenticated"}';
do $$
declare
  profile public.profiles;
begin
  profile := public.ensure_my_profile();
  if profile.id is distinct from auth.uid()
     or profile.username is distinct from 'New user'
     or profile.preferred_language is distinct from 'fr' then
    raise exception 'Lazy profile initialization failed';
  end if;
  update public.profiles set username = 'Edited', preferred_language = 'en'
    where id = auth.uid();
  profile := public.ensure_my_profile();
  if profile.username is distinct from 'Edited'
     or profile.preferred_language is distinct from 'en' then
    raise exception 'Idempotent initialization overwrote profile edits';
  end if;
  begin
    update public.profiles set updated_at = '2000-01-01' where id = auth.uid();
    raise exception 'Client could update a server-managed timestamp';
  exception when insufficient_privilege then null;
  end;
  begin
    update public.profiles set preferred_language = 'de' where id = auth.uid();
    raise exception 'Invalid profile language succeeded';
  exception when check_violation then null;
  end;
  begin
    update public.profiles set username = E'\t' where id = auth.uid();
    raise exception 'Whitespace username succeeded';
  exception when check_violation then null;
  end;
end;
$$;
reset role;

set local role authenticated;
set local request.jwt.claim.sub = '70400000-0000-4000-8000-000000000001';
set local request.jwt.claims = '{"sub":"70400000-0000-4000-8000-000000000001","role":"authenticated"}';
do $$
declare
  workspace uuid;
begin
  if (select count(*) from public.profiles) <> 1 then
    raise exception 'Profile read is not scoped to caller';
  end if;
  update public.profiles set username = 'Unauthorized'
    where id = '70400000-0000-4000-8000-000000000002';
  if found then raise exception 'Cross-user profile modification succeeded'; end if;

  workspace := public.create_couple('  Workspace A  ');
  if not exists (select 1 from public.couples where id = workspace
      and name = 'Workspace A' and currency = 'EUR' and created_by = auth.uid())
     or not exists (select 1 from public.couple_members where couple_id = workspace
      and user_id = auth.uid() and role = 'owner') then
    raise exception 'Workspace creation and owner link did not occur together';
  end if;
  begin
    perform public.create_couple('Duplicate workspace');
    raise exception 'Second workspace assignment succeeded';
  exception when unique_violation then null;
  end;
  begin
    insert into public.couple_members (couple_id, user_id, role)
    values (workspace, '70400000-0000-4000-8000-000000000002', 'partner');
    raise exception 'Direct partner assignment succeeded';
  exception when insufficient_privilege then null;
  end;
  begin
    update public.couple_members set role = 'partner' where couple_id = workspace;
    raise exception 'Direct role change succeeded';
  exception when insufficient_privilege then null;
  end;
  begin
    delete from public.couple_members where couple_id = workspace;
    raise exception 'Direct membership deletion succeeded';
  exception when insufficient_privilege then null;
  end;
  begin
    perform smartcouple_private.backfill_profiles();
    raise exception 'Authenticated backfill succeeded';
  exception when insufficient_privilege then null;
  end;
end;
$$;
reset role;

do $$
declare
  workspace uuid;
begin
  if exists (select 1 from public.couples where name = 'Duplicate workspace') then
    raise exception 'Failed membership left an orphan workspace';
  end if;
  select id into strict workspace from public.couples
    where created_by = '70400000-0000-4000-8000-000000000001';
  -- Privileged setup only. The application cannot add this member in Step 04.
  insert into public.couple_members (couple_id, user_id, role)
  values (workspace, '70400000-0000-4000-8000-000000000002', 'partner');
  begin
    insert into public.couple_members (couple_id, user_id, role)
    values (workspace, '70400000-0000-4000-8000-000000000002', 'owner');
    raise exception 'Duplicate member succeeded';
  exception when unique_violation then null;
  end;
  begin
    insert into public.couple_members (couple_id, user_id, role)
    values (workspace, '70400000-0000-4000-8000-000000000003', 'partner');
    raise exception 'Third member succeeded';
  exception when unique_violation then null;
  end;
  begin
    insert into public.couple_members (couple_id, user_id, role)
    values (workspace, '70400000-0000-4000-8000-000000000003', 'admin');
    raise exception 'Invented role bypassed capacity';
  exception when check_violation then null;
  end;
end;
$$;

set local role authenticated;
set local request.jwt.claim.sub = '70400000-0000-4000-8000-000000000002';
set local request.jwt.claims = '{"sub":"70400000-0000-4000-8000-000000000002","role":"authenticated"}';
do $$
begin
  if (select count(*) from public.couples) <> 1
     or (select count(*) from public.couple_members) <> 2
     or (select count(*) from public.profiles) <> 1 then
    raise exception 'Partner cannot see their workspace, or can see a private profile';
  end if;
  begin
    perform public.create_couple('Partner duplicate workspace');
    raise exception 'Partner acquired a second workspace';
  exception when unique_violation then null;
  end;
end;
$$;

set local request.jwt.claim.sub = '70400000-0000-4000-8000-000000000003';
set local request.jwt.claims = '{"sub":"70400000-0000-4000-8000-000000000003","role":"authenticated"}';
do $$
begin
  perform public.create_couple('Workspace B');
  if (select count(*) from public.couples) <> 1
     or (select count(*) from public.couple_members) <> 1
     or not exists (select 1 from public.couples where name = 'Workspace B') then
    raise exception 'Cross-workspace disclosure';
  end if;
end;
$$;
reset role;

-- Keep existing rows while simulating loss of verified status for a member.
update auth.users set email_confirmed_at = null
  where id = '70400000-0000-4000-8000-000000000001';
set local role authenticated;
set local request.jwt.claim.sub = '70400000-0000-4000-8000-000000000001';
set local request.jwt.claims = '{"sub":"70400000-0000-4000-8000-000000000001","role":"authenticated"}';
do $$
begin
  if exists (select 1 from public.profiles)
     or exists (select 1 from public.couples)
     or exists (select 1 from public.couple_members) then
    raise exception 'Unverified account could read private data';
  end if;
  update public.profiles set username = 'Unauthorized' where id = auth.uid();
  if found then raise exception 'Unverified profile update succeeded'; end if;
  begin
    perform public.ensure_my_profile();
    raise exception 'Unverified profile RPC succeeded';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.create_couple('Unverified');
    raise exception 'Unverified workspace RPC succeeded';
  exception when insufficient_privilege then null;
  end;
end;
$$;
reset role;

select smartcouple_private.backfill_profiles();
do $$
begin
  if not exists (select 1 from public.profiles where
      id = '70400000-0000-4000-8000-000000000005' and username = 'Edited') then
    raise exception 'Backfill overwrote an existing profile';
  end if;
end;
$$;

rollback;
