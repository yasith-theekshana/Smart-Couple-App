alter table smartcouple_private.workspace_notices
  drop constraint workspace_notices_event_check,
  add constraint workspace_notices_event_check check (
    event in ('left', 'deleted', 'approved', 'declined', 'account_deleted', 'workspace_and_account_deleted')
  );

-- Keep the relationship after the original owner leaves or deletes the
-- workspace. Dismissing a notice must not suppress a later account notice.
create table smartcouple_private.former_workspace_owners (
  owner_id uuid not null references public.profiles(id) on delete cascade,
  recipient uuid not null references public.profiles(id) on delete cascade,
  workspace_id uuid not null references public.couples(id) on delete cascade,
  recorded_at timestamptz not null default statement_timestamp(),
  primary key (owner_id, recipient, workspace_id)
);
create index former_workspace_owners_recipient_idx
  on smartcouple_private.former_workspace_owners (recipient);

create function smartcouple_private.record_workspace_owner_transfer()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into smartcouple_private.former_workspace_owners (owner_id, recipient, workspace_id)
  values (old.created_by, new.created_by, new.id)
  on conflict (owner_id, recipient, workspace_id)
  do update set recorded_at = excluded.recorded_at;
  return null;
end;
$$;
revoke execute on function smartcouple_private.record_workspace_owner_transfer()
  from public, anon, authenticated, service_role;

create trigger record_workspace_owner_transfer
  after update of created_by on public.couples for each row
  when (old.created_by is not null and new.created_by is not null
    and old.created_by is distinct from new.created_by)
  execute function smartcouple_private.record_workspace_owner_transfer();

create function smartcouple_private.archive_workspace(workspace_id uuid, deleting_owner uuid, notice_event text)
returns boolean language plpgsql security definer set search_path = '' as $$
declare
  workspace public.couples%rowtype;
  partner_id uuid;
begin
  select * into workspace from public.couples where id = workspace_id for update;
  if not found or workspace.created_by is distinct from deleting_owner
    or not exists (select 1 from public.couple_members m
      where m.couple_id = workspace.id and m.user_id = deleting_owner and m.role = 'owner') then
    raise exception 'Workspace owner required' using errcode = '42501';
  end if;
  insert into smartcouple_private.workspace_notifications (event) values ('deleted');
  for partner_id in
    select m.user_id from public.couple_members m
      where m.couple_id = workspace.id and m.user_id <> deleting_owner
    union
    select d.former_partner from smartcouple_private.workspace_departures d
      where d.workspace_id = workspace.id
  loop
    if notice_event = 'deleted' then
      insert into smartcouple_private.former_workspace_owners (owner_id, recipient, workspace_id)
      values (deleting_owner, partner_id, workspace.id) on conflict do nothing;
    end if;
    insert into smartcouple_private.workspace_notices (recipient, workspace_name, event)
    values (partner_id, workspace.name, notice_event);
    perform smartcouple_private.signal_workspace_user(partner_id);
  end loop;
  delete from smartcouple_private.workspace_departures d where d.workspace_id = workspace.id;
  delete from public.couple_members where couple_id = workspace.id;
  update public.invitations set status = 'revoked', updated_at = pg_catalog.clock_timestamp()
    where couple_id = workspace.id and status = 'pending';
  update public.couples set created_by = null, archived_at = statement_timestamp()
    where id = workspace.id;
  return true;
end;
$$;

revoke execute on function smartcouple_private.archive_workspace(uuid, uuid, text)
  from public, anon, authenticated, service_role;

create or replace function smartcouple_private.archive_workspace(workspace_id uuid, deleting_owner uuid)
returns boolean language sql security definer set search_path = '' as $$
  select smartcouple_private.archive_workspace(workspace_id, deleting_owner, 'deleted');
$$;

create or replace function smartcouple_private.before_account_delete()
returns trigger language plpgsql security definer set search_path = '' as $$
declare target uuid;
  affected record;
begin
  select workspace_id into target
    from smartcouple_private.combined_account_deletions
    where user_id = old.id and expires_at > pg_catalog.clock_timestamp()
    for update;
  if found then
    perform smartcouple_private.archive_workspace(target, old.id, 'workspace_and_account_deleted');
  elsif exists (select 1 from public.couple_members where user_id = old.id) then
    raise exception 'Leave workspace before deleting account' using errcode = 'P0705';
  else
    for affected in
      select distinct on (f.recipient) f.recipient, c.name
      from smartcouple_private.former_workspace_owners f
      join public.couples c on c.id = f.workspace_id
      where f.owner_id = old.id
      order by f.recipient, f.recorded_at desc, f.workspace_id
    loop
      insert into smartcouple_private.workspace_notices (recipient, workspace_name, event)
      values (affected.recipient, affected.name, 'account_deleted');
      perform smartcouple_private.signal_workspace_user(affected.recipient);
    end loop;
  end if;
  update public.invitations set status = 'revoked', updated_at = pg_catalog.clock_timestamp()
    where invited_email = pg_catalog.lower(old.email) and status = 'pending';
  return old;
end;
$$;
