alter table public.couples
  add column archived_at timestamptz,
  alter column created_by drop not null,
  add constraint couples_archive_has_no_owner
    check ((archived_at is null) = (created_by is not null));

create function smartcouple_private.depart_workspace(target uuid, departing uuid)
returns boolean
language plpgsql security definer set search_path = '' as $$
declare
  owner_id uuid;
  successor uuid;
begin
  select c.created_by into owner_id from public.couples c
    where c.id = target for update;
  if not found or not exists (
    select 1 from public.couple_members m
    where m.couple_id = target and m.user_id = departing
  ) then
    return false;
  end if;

  delete from public.couple_members
    where couple_id = target and user_id = departing;
  update public.invitations
    set status = 'revoked', updated_at = pg_catalog.clock_timestamp()
    where couple_id = target and status = 'pending';

  if owner_id = departing then
    update public.couple_members set role = 'owner'
      where couple_id = target and role = 'partner' returning user_id into successor;
    update public.couples
      set created_by = successor,
          archived_at = case when successor is null then pg_catalog.statement_timestamp() end
      where id = target;
  end if;
  return true;
end;
$$;
revoke execute on function smartcouple_private.depart_workspace(uuid, uuid)
  from public, anon, authenticated, service_role;

create function public.leave_workspace(workspace_id uuid)
returns boolean
language plpgsql security definer set search_path = '' as $$
begin
  if not smartcouple_private.is_verified() then
    raise exception 'Verified identity required' using errcode = '42501';
  end if;
  if not smartcouple_private.depart_workspace(workspace_id, auth.uid()) then
    raise exception 'Workspace membership required' using errcode = '42501';
  end if;
  return true;
end;
$$;
revoke execute on function public.leave_workspace(uuid) from public, anon, authenticated, service_role;
grant execute on function public.leave_workspace(uuid) to authenticated;

create function smartcouple_private.before_account_delete()
returns trigger
language plpgsql security definer set search_path = '' as $$
declare target uuid;
begin
  select cm.couple_id into target from public.couple_members cm where cm.user_id = old.id;
  if found then
    perform smartcouple_private.depart_workspace(target, old.id);
  end if;
  update public.invitations set status = 'revoked', updated_at = pg_catalog.clock_timestamp()
    where invited_email = pg_catalog.lower(old.email) and status = 'pending';
  return old;
end;
$$;
revoke execute on function smartcouple_private.before_account_delete()
  from public, anon, authenticated, service_role;
create trigger smartcouple_prepare_account_delete before delete on auth.users
  for each row execute function smartcouple_private.before_account_delete();
