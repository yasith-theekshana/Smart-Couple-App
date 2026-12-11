-- The Edge Function prepares this request after password verification. The
-- Auth delete trigger archives the workspace in the same database transaction.
create table smartcouple_private.combined_account_deletions (
  user_id uuid primary key references auth.users(id) on delete cascade,
  workspace_id uuid not null references public.couples(id) on delete cascade,
  attempt uuid not null unique default gen_random_uuid(),
  expires_at timestamptz not null
);

create function smartcouple_private.archive_workspace(workspace_id uuid, deleting_owner uuid)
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
    insert into smartcouple_private.workspace_notices (recipient, workspace_name, event)
    values (partner_id, workspace.name, 'deleted');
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

revoke execute on function smartcouple_private.archive_workspace(uuid, uuid)
  from public, anon, authenticated, service_role;

create or replace function public.delete_workspace(workspace_id uuid)
returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if not smartcouple_private.is_verified() then
    raise exception 'Workspace owner required' using errcode = '42501';
  end if;
  return smartcouple_private.archive_workspace(workspace_id, auth.uid());
end;
$$;

create function public.prepare_combined_account_deletion(deleting_user uuid, target_workspace uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare request_id uuid;
begin
  if not exists (
    select 1 from public.couples c join public.couple_members m on m.couple_id = c.id
    where c.id = target_workspace and c.created_by = deleting_user
      and m.user_id = deleting_user and m.role = 'owner'
  ) then
    raise exception 'Workspace owner required' using errcode = '42501';
  end if;
  insert into smartcouple_private.combined_account_deletions (user_id, workspace_id, expires_at)
  values (deleting_user, target_workspace, pg_catalog.clock_timestamp() + interval '2 minutes')
  on conflict (user_id) do update
    set workspace_id = excluded.workspace_id, expires_at = excluded.expires_at,
      attempt = excluded.attempt
  returning attempt into request_id;
  return request_id;
end;
$$;

create function public.cancel_combined_account_deletion(request_id uuid)
returns void language sql security definer set search_path = '' as $$
  delete from smartcouple_private.combined_account_deletions where attempt = request_id;
$$;

revoke execute on function public.prepare_combined_account_deletion(uuid, uuid),
  public.cancel_combined_account_deletion(uuid) from public, anon, authenticated, service_role;
grant execute on function public.prepare_combined_account_deletion(uuid, uuid),
  public.cancel_combined_account_deletion(uuid) to service_role;

create or replace function smartcouple_private.before_account_delete()
returns trigger language plpgsql security definer set search_path = '' as $$
declare target uuid;
begin
  select workspace_id into target
    from smartcouple_private.combined_account_deletions
    where user_id = old.id and expires_at > pg_catalog.clock_timestamp()
    for update;
  if found then
    perform smartcouple_private.archive_workspace(target, old.id);
  elsif exists (select 1 from public.couple_members where user_id = old.id) then
    raise exception 'Leave workspace before deleting account' using errcode = 'P0705';
  end if;
  update public.invitations set status = 'revoked', updated_at = pg_catalog.clock_timestamp()
    where invited_email = pg_catalog.lower(old.email) and status = 'pending';
  return old;
end;
$$;
