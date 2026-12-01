-- Use a disposable Supabase stack with migration 20261202000000 applied.
begin;

insert into auth.users (id, email, email_confirmed_at, raw_user_meta_data) values
  ('70900000-0000-4000-8000-000000000001', 'lists-owner@example.invalid', now(), '{}'),
  ('70900000-0000-4000-8000-000000000002', 'lists-outsider@example.invalid', now(), '{}');
select smartcouple_private.backfill_profiles();

-- The outsider owns a separate workspace and list.
set local role authenticated;
set local request.jwt.claim.sub = '70900000-0000-4000-8000-000000000002';
select set_config('smartcouple.other_workspace', public.create_couple('Other home')::text, true);
insert into public.shopping_lists (couple_id, name)
select current_setting('smartcouple.other_workspace')::uuid, 'Other list';

set local request.jwt.claim.sub = '70900000-0000-4000-8000-000000000001';
select set_config('smartcouple.test_workspace', public.create_couple('Lists home')::text, true);

do $$
declare
  workspace uuid := current_setting('smartcouple.test_workspace')::uuid;
  other uuid := current_setting('smartcouple.other_workspace')::uuid;
  weekend uuid;
  foreign_list uuid;
begin
  -- Main-list item: no list, default price 0.
  insert into public.shopping_items (couple_id, title) values (workspace, 'Bread');
  assert (select list_id is null and price_minor = 0 from public.shopping_items where title = 'Bread');

  -- Named list with priced items.
  insert into public.shopping_lists (couple_id, name) values (workspace, 'Weekend') returning id into weekend;
  assert (select created_by = auth.uid() from public.shopping_lists where id = weekend);
  insert into public.shopping_items (couple_id, list_id, title, quantity, unit, price_minor)
  values (workspace, weekend, 'Potato', 2, 'kg', 350), (workspace, weekend, 'Milk', 1, 'L', 199);
  assert (select sum(price_minor * quantity) from public.shopping_items where list_id = weekend) = 899;

  -- Names are unique per workspace, ignoring case and spaces.
  begin
    insert into public.shopping_lists (couple_id, name) values (workspace, '  weekend ');
    raise exception 'Duplicate list name was accepted';
  exception when unique_violation then null;
  end;

  -- Negative prices and blank names are rejected.
  begin
    insert into public.shopping_items (couple_id, title, price_minor) values (workspace, 'Bad', -1);
    raise exception 'Negative price was accepted';
  exception when check_violation then null;
  end;
  begin
    insert into public.shopping_lists (couple_id, name) values (workspace, '   ');
    raise exception 'Blank list name was accepted';
  exception when check_violation then null;
  end;

  -- The outsider's list is invisible and cannot hold this workspace's items.
  assert not exists (select from public.shopping_lists where couple_id = other);
  select id into foreign_list from public.shopping_lists where name = 'Other list';
  assert foreign_list is null;
  set local role postgres;
  select id into foreign_list from public.shopping_lists where name = 'Other list';
  set local role authenticated;
  begin
    insert into public.shopping_items (couple_id, list_id, title) values (workspace, foreign_list, 'Leak');
    raise exception 'Item was attached to another workspace''s list';
  exception when foreign_key_violation then null;
  end;

  -- Audit fields stay protected.
  begin
    update public.shopping_lists set created_by = null where id = weekend;
    raise exception 'List audit field was writable';
  exception when insufficient_privilege then null;
  end;

  -- Renaming works; deleting a list deletes its items only.
  update public.shopping_lists set name = 'Weekend market' where id = weekend;
  assert found;
  delete from public.shopping_lists where id = weekend;
  assert not exists (select from public.shopping_items where list_id = weekend);
  assert exists (select from public.shopping_items where title = 'Bread' and couple_id = workspace);
end;
$$;

-- The outsider cannot read, change or delete this workspace's lists.
set local request.jwt.claim.sub = '70900000-0000-4000-8000-000000000002';
do $$
declare workspace uuid := current_setting('smartcouple.test_workspace')::uuid;
begin
  assert not exists (select from public.shopping_lists where couple_id = workspace);
  begin
    insert into public.shopping_lists (couple_id, name) values (workspace, 'Intruder');
    raise exception 'Outsider could create a list';
  exception when insufficient_privilege then null;
  end;
  delete from public.shopping_lists where couple_id = workspace;
  assert not found;
end;
$$;

-- Anonymous access is refused.
set local role anon;
do $$
begin
  begin
    perform 1 from public.shopping_lists;
    raise exception 'Anonymous list read was allowed';
  exception when insufficient_privilege then null;
  end;
end;
$$;

rollback;
