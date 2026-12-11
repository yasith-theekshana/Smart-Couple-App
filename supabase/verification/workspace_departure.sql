-- Run only on a disposable migrated database.
begin;
insert into auth.users (id, email, email_confirmed_at, raw_user_meta_data) values
  ('71400000-0000-4000-8000-000000000001', 'departure-owner@example.invalid', now(), '{}'),
  ('71400000-0000-4000-8000-000000000002', 'departure-partner@example.invalid', now(), '{}'),
  ('71400000-0000-4000-8000-000000000003', 'departure-outsider@example.invalid', now(), '{}');
select smartcouple_private.backfill_profiles();
set local role authenticated;
set local request.jwt.claim.sub = '71400000-0000-4000-8000-000000000001';
select set_config('smartcouple.departure_workspace', public.create_couple('Departure fixture')::text, true);
select set_config('smartcouple.departure_invitation',
  public.create_partner_invitation(current_setting('smartcouple.departure_workspace')::uuid,
  'departure-partner@example.invalid')::text, true);
insert into public.expenses (couple_id, title, category, amount_minor, paid_by)
select current_setting('smartcouple.departure_workspace')::uuid, 'Retained expense', 'Test', 500, auth.uid();

set local request.jwt.claim.sub = '71400000-0000-4000-8000-000000000003';
do $$ begin
  begin
    perform public.leave_workspace(current_setting('smartcouple.departure_workspace')::uuid);
    raise exception 'Unrelated account could leave this workspace';
  exception when insufficient_privilege then null;
  end;
end $$;

set local request.jwt.claim.sub = '71400000-0000-4000-8000-000000000002';
select public.accept_partner_invitation(current_setting('smartcouple.departure_invitation')::uuid);
select public.leave_workspace(current_setting('smartcouple.departure_workspace')::uuid);
do $$ begin
  assert not exists (select from public.expenses where couple_id =
    current_setting('smartcouple.departure_workspace')::uuid);
end $$;

set local request.jwt.claim.sub = '71400000-0000-4000-8000-000000000001';
do $$ begin
  assert (select created_by = auth.uid() and archived_at is null
    from public.couples where id = current_setting('smartcouple.departure_workspace')::uuid);
  assert (select amount_minor = 500 from public.expenses where couple_id =
    current_setting('smartcouple.departure_workspace')::uuid);
end $$;
do $$ begin
  assert public.load_workspace_activity()->'notices'->0->>'event' = 'left';
end $$;
set local request.jwt.claim.sub = '71400000-0000-4000-8000-000000000002';
select public.manage_workspace_return(current_setting('smartcouple.departure_workspace')::uuid,
  auth.uid(), 'request');
do $$ begin
  assert not exists (select from public.couple_members where user_id = auth.uid());
  begin
    perform public.manage_workspace_return(current_setting('smartcouple.departure_workspace')::uuid,
      auth.uid(), 'approve');
    raise exception 'Former partner approved their own request';
  exception when insufficient_privilege then null;
  end;
end $$;
set local request.jwt.claim.sub = '71400000-0000-4000-8000-000000000001';
do $$ begin
  assert (public.load_workspace_activity()->'returns'->0->>'incoming')::boolean;
end $$;
select public.manage_workspace_return(current_setting('smartcouple.departure_workspace')::uuid,
  '71400000-0000-4000-8000-000000000002', 'approve');
set local request.jwt.claim.sub = '71400000-0000-4000-8000-000000000002';
do $$ begin
  assert public.load_workspace_activity()->'notices'->0->>'event' = 'approved';
  begin
    perform public.delete_workspace(current_setting('smartcouple.departure_workspace')::uuid);
    raise exception 'Partner deleted the workspace';
  exception when insufficient_privilege then null;
  end;
end $$;

set local request.jwt.claim.sub = '71400000-0000-4000-8000-000000000001';
select public.leave_workspace(current_setting('smartcouple.departure_workspace')::uuid);
do $$ begin
  assert not exists (select from public.couples where id = current_setting('smartcouple.departure_workspace')::uuid);
  assert not exists (select from public.expenses where couple_id = current_setting('smartcouple.departure_workspace')::uuid);
end $$;

set local request.jwt.claim.sub = '71400000-0000-4000-8000-000000000002';
do $$ begin
  assert (select c.created_by = auth.uid() and c.archived_at is null
    from public.couples c where id = current_setting('smartcouple.departure_workspace')::uuid);
  assert (select count(*) = 1 from public.couple_members where couple_id =
    current_setting('smartcouple.departure_workspace')::uuid and role = 'owner' and user_id = auth.uid());
  assert (select amount_minor = 500 from public.expenses where couple_id =
    current_setting('smartcouple.departure_workspace')::uuid);
end $$;
select set_config('smartcouple.deletion_invitation', public.create_partner_invitation(
  current_setting('smartcouple.departure_workspace')::uuid, 'departure-outsider@example.invalid')::text, true);

reset role;
do $$ begin
  begin
    delete from auth.users where id = '71400000-0000-4000-8000-000000000002';
    raise exception 'Account deleted while it still belonged to a workspace';
  exception when sqlstate 'P0705' then null;
  end;
end $$;
set local role authenticated;
set local request.jwt.claim.sub = '71400000-0000-4000-8000-000000000003';
select public.accept_partner_invitation(current_setting('smartcouple.deletion_invitation')::uuid);
set local request.jwt.claim.sub = '71400000-0000-4000-8000-000000000002';
select public.delete_workspace(current_setting('smartcouple.departure_workspace')::uuid);
set local request.jwt.claim.sub = '71400000-0000-4000-8000-000000000003';
do $$ begin
  assert public.load_workspace_activity()->'notices'->0->>'event' = 'deleted';
  assert not exists (select from public.couple_members where user_id = auth.uid());
end $$;
reset role;
delete from auth.users where id in (
  '71400000-0000-4000-8000-000000000001',
  '71400000-0000-4000-8000-000000000002'
);
do $$ begin
  assert (select archived_at is not null and created_by is null
    from public.couples where id = current_setting('smartcouple.departure_workspace')::uuid);
  assert (select amount_minor = 500 and created_by is null and paid_by is null
    from public.expenses where couple_id = current_setting('smartcouple.departure_workspace')::uuid);
  assert not exists (select from public.couple_members where couple_id =
    current_setting('smartcouple.departure_workspace')::uuid);
  assert not exists (select from public.invitations where couple_id =
    current_setting('smartcouple.departure_workspace')::uuid and status = 'pending');
end $$;
set local role authenticated;
set local request.jwt.claim.sub = '71400000-0000-4000-8000-000000000002';
do $$ begin
  assert not smartcouple_private.is_verified();
  assert not exists (select from public.expenses where couple_id =
    current_setting('smartcouple.departure_workspace')::uuid);
end $$;
set local request.jwt.claim.sub = '71400000-0000-4000-8000-000000000003';
select set_config('smartcouple.sole_workspace', public.create_couple('Sole departure')::text, true);
select set_config('smartcouple.sole_invitation',
  public.create_partner_invitation(current_setting('smartcouple.sole_workspace')::uuid,
  'unregistered@example.invalid')::text, true);
select public.leave_workspace(current_setting('smartcouple.sole_workspace')::uuid);
do $$ begin
  assert not exists (select from public.couples where id = current_setting('smartcouple.sole_workspace')::uuid);
end $$;

reset role;
do $$ begin
  assert (select archived_at is not null and created_by is null from public.couples
    where id = current_setting('smartcouple.sole_workspace')::uuid);
  assert (select status = 'revoked' from public.invitations
    where id = current_setting('smartcouple.sole_invitation')::uuid);
end $$;
set local role authenticated;
do $$ begin
  begin
    perform public.operations_workspace_notifications();
    raise exception 'Ordinary account could read workspace notifications';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;
insert into public.admin_users(user_id) values ('71400000-0000-4000-8000-000000000003');
insert into public.operations_admin(user_id) values ('71400000-0000-4000-8000-000000000003');
set local role authenticated;
do $$
declare feed jsonb := public.operations_workspace_notifications();
begin
  assert (feed->>'total')::int = 4;
  assert (select count(*) from jsonb_array_elements(feed->'rows') n where n->>'event' = 'owner_left') = 2;
  assert (select count(*) from jsonb_array_elements(feed->'rows') n where n->>'event' = 'partner_left') = 1;
  assert (select count(*) from jsonb_array_elements(feed->'rows') n where n->>'event' = 'deleted') = 1;
  assert public.operations_workspace_notifications(1)->'rows' = '[]'::jsonb;
end $$;
rollback;
