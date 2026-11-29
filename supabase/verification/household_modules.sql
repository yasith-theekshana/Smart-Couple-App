-- Use a disposable Supabase stack with the household migrations applied.
begin;

insert into auth.users (id, email, email_confirmed_at, raw_user_meta_data) values
  ('70800000-0000-4000-8000-000000000001', 'household-owner@example.invalid', now(), '{}'),
  ('70800000-0000-4000-8000-000000000002', 'household-outsider@example.invalid', now(), '{}');
select smartcouple_private.backfill_profiles();
set local role authenticated;
set local request.jwt.claim.sub = '70800000-0000-4000-8000-000000000001';
select set_config('smartcouple.test_workspace', public.create_couple('Fixture home')::text, true);

insert into public.expenses (couple_id, title, category, amount_minor, paid_by)
select current_setting('smartcouple.test_workspace')::uuid, 'Fixture expense', 'Food', 1000, auth.uid();
insert into public.shopping_items (couple_id, title, completed)
select current_setting('smartcouple.test_workspace')::uuid, 'Fixture item', true;
insert into public.household_tasks (couple_id, title, assigned_to)
select current_setting('smartcouple.test_workspace')::uuid, 'Fixture task', auth.uid();
insert into public.calendar_events (couple_id, title, all_day, start_date, end_date)
select current_setting('smartcouple.test_workspace')::uuid, 'Fixture event', true, current_date, current_date;

do $$
declare workspace uuid := current_setting('smartcouple.test_workspace')::uuid;
begin
  assert (select count(*) from public.workspace_member_names(workspace)) = 1;
  assert (select completed_by = auth.uid() and completed_at is not null
    from public.shopping_items where couple_id = workspace);
  begin
    update public.expenses set created_by = null where couple_id = workspace;
    raise exception 'Expense audit field was writable';
  exception when insufficient_privilege then null;
  end;
  begin
    update public.household_tasks set assigned_to = '70800000-0000-4000-8000-000000000002'
    where couple_id = workspace;
    raise exception 'Unrelated account could be assigned a task';
  exception when check_violation then null;
  end;
end;
$$;

set local request.jwt.claim.sub = '70800000-0000-4000-8000-000000000002';
do $$
declare workspace uuid := current_setting('smartcouple.test_workspace')::uuid;
begin
  assert not exists (select from public.expenses where couple_id = workspace);
  assert not exists (select from public.shopping_items where couple_id = workspace);
  assert not exists (select from public.household_tasks where couple_id = workspace);
  assert not exists (select from public.calendar_events where couple_id = workspace);
  delete from public.shopping_items where couple_id = workspace;
  assert not found;
  begin
    insert into public.shopping_items (couple_id, title) values (workspace, 'Outsider');
    raise exception 'Outsider could write to the workspace';
  exception when insufficient_privilege then null;
  end;
end;
$$;

set local role anon;
do $$
begin
  begin
    perform 1 from public.expenses;
    raise exception 'Anonymous expense access was granted';
  exception when insufficient_privilege then null;
  end;
end;
$$;

rollback;
