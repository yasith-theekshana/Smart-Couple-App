-- Run on the disposable stack after applying migrations.
begin;

insert into auth.users (id, email, email_confirmed_at, raw_user_meta_data) values
  ('70600000-0000-4000-8000-000000000001', 'owner-step06@example.invalid', now(), '{}'),
  ('70600000-0000-4000-8000-000000000002', 'partner-step06@example.invalid', now(), '{}'),
  ('70600000-0000-4000-8000-000000000003', 'unrelated-step06@example.invalid', now(), '{}'),
  ('70600000-0000-4000-8000-000000000004', 'unverified-step06@example.invalid', null, '{}');
select smartcouple_private.backfill_profiles();

set local role authenticated;
set local request.jwt.claim.sub = '70600000-0000-4000-8000-000000000001';
set local request.jwt.claims = '{"sub":"70600000-0000-4000-8000-000000000001","role":"authenticated"}';
select set_config('smartcouple.test_workspace', public.create_couple('Original')::text, true);
do $$
declare
  workspace uuid := current_setting('smartcouple.test_workspace')::uuid;
begin
  perform public.update_couple_settings(workspace, '  Edited  ', 'EUR');
  if not exists (select 1 from public.couples where id = workspace
    and name = 'Edited' and currency = 'EUR'
    and created_by = auth.uid() and updated_at >= created_at) then
    raise exception 'Verified owner failed to update permitted fields';
  end if;
  -- Since 20261201000000 the workspace currency is fixed at creation.
  begin
    perform public.update_couple_settings(workspace, 'Renamed', 'GBP');
    raise exception 'Workspace currency changed';
  exception when invalid_parameter_value then null;
  end;
  begin
    perform public.update_couple_settings(workspace, 'Edited', 'XYZ');
    raise exception 'Invalid currency accepted';
  exception when invalid_parameter_value then null;
  end;
  if not exists (select 1 from public.couples where id = workspace
    and name = 'Edited' and currency = 'EUR') then
    raise exception 'Rejected currency change altered the workspace';
  end if;
  begin
    update public.couples set name = 'Direct write' where id = workspace;
    raise exception 'Direct table write accepted';
  exception when insufficient_privilege then null;
  end;
end;
$$;
reset role;

-- Fixture only. Step 06 exposes no public partner enrollment.
insert into public.couple_members (couple_id, user_id, role) values
  (current_setting('smartcouple.test_workspace')::uuid,
   '70600000-0000-4000-8000-000000000002', 'partner');

do $$
declare
  fixture_id uuid;
  workspace uuid := current_setting('smartcouple.test_workspace')::uuid;
begin
  foreach fixture_id in array array[
    '70600000-0000-4000-8000-000000000002'::uuid,
    '70600000-0000-4000-8000-000000000003'::uuid,
    '70600000-0000-4000-8000-000000000004'::uuid
  ] loop
    perform set_config('request.jwt.claim.sub', fixture_id::text, true);
    perform set_config('request.jwt.claims',
      jsonb_build_object('sub', fixture_id, 'role', 'authenticated')::text, true);
    set local role authenticated;
    begin
      perform public.update_couple_settings(workspace, 'Unauthorized', 'EUR');
      raise exception 'Non-owner edited workspace';
    exception when insufficient_privilege then null;
    end;
    reset role;
  end loop;
  set local role anon;
  begin
    perform public.update_couple_settings(workspace, 'Anonymous', 'EUR');
    raise exception 'Anonymous settings RPC succeeded';
  exception when insufficient_privilege then null;
  end;
  reset role;
end;
$$;

rollback;
