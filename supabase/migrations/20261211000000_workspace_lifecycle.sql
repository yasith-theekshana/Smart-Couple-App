-- A deleted workspace is archived with no members, preserving its shared
-- records and preventing further access or rejoin requests.
create table smartcouple_private.workspace_departures (
  workspace_id uuid not null references public.couples(id) on delete cascade,
  former_partner uuid not null references public.profiles(id) on delete cascade,
  requested boolean not null default false,
  departed_at timestamptz not null default statement_timestamp(),
  primary key (workspace_id, former_partner)
);

create table smartcouple_private.workspace_notices (
  id uuid primary key default gen_random_uuid(),
  recipient uuid not null references public.profiles(id) on delete cascade,
  workspace_name text not null,
  event text not null check (event in ('left', 'deleted', 'approved', 'declined')),
  created_at timestamptz not null default statement_timestamp()
);
create index workspace_notices_recipient_idx
  on smartcouple_private.workspace_notices (recipient, created_at desc);

create table smartcouple_private.workspace_notifications (
  id uuid primary key default gen_random_uuid(),
  event text not null check (event in ('owner_left', 'partner_left', 'deleted')),
  created_at timestamptz not null default statement_timestamp()
);
create index workspace_notifications_recent_idx
  on smartcouple_private.workspace_notifications (created_at desc, id desc);

create policy workspace_updates_read on realtime.messages
  for select to authenticated
  using (realtime.messages.extension = 'broadcast'
    and (select smartcouple_private.is_verified())
    and (select realtime.topic()) = 'workspace-user:' || (select auth.uid())::text);

create function smartcouple_private.signal_workspace_user(recipient uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform realtime.send('{}'::jsonb, 'workspace_access', 'workspace-user:' || recipient::text, true);
end;
$$;

create function public.load_workspace_activity()
returns jsonb language sql stable security definer set search_path = '' as $$
  select pg_catalog.jsonb_build_object(
    'notices', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.to_jsonb(n) - 'recipient' order by n.created_at desc)
      from (
        select * from smartcouple_private.workspace_notices
        where recipient = auth.uid() order by created_at desc limit 20
      ) n
    ), '[]'::jsonb),
    'returns', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'workspace_id', c.id, 'workspace_name', c.name, 'partner_id', d.former_partner,
        'requested', d.requested, 'incoming', c.created_by = auth.uid(), 'partner_name', p.username
      ) order by d.departed_at desc)
      from smartcouple_private.workspace_departures d
      join public.couples c on c.id = d.workspace_id and c.archived_at is null
      join public.profiles p on p.id = d.former_partner
      where not exists (
        select 1 from public.couple_members m
        where m.user_id = d.former_partner or (m.couple_id = c.id and m.role = 'partner')
      ) and (
        (d.former_partner = auth.uid() and c.created_by <> auth.uid())
        or (c.created_by = auth.uid() and d.requested)
      )
    ), '[]'::jsonb)
  ) where smartcouple_private.is_verified();
$$;

create function public.dismiss_workspace_notice(notice_id uuid)
returns void language sql security definer set search_path = '' as $$
  delete from smartcouple_private.workspace_notices
  where id = notice_id and recipient = auth.uid() and smartcouple_private.is_verified();
$$;

create or replace function public.leave_workspace(workspace_id uuid)
returns boolean language plpgsql security definer set search_path = '' as $$
declare
  caller uuid := auth.uid();
  workspace public.couples%rowtype;
  remaining uuid;
  former uuid;
begin
  if not smartcouple_private.is_verified() then
    raise exception 'Verified identity required' using errcode = '42501';
  end if;
  select * into workspace from public.couples where id = workspace_id for update;
  select user_id into remaining from public.couple_members
    where couple_id = workspace_id and user_id <> caller;
  if not smartcouple_private.depart_workspace(workspace_id, caller) then
    raise exception 'Workspace membership required' using errcode = '42501';
  end if;
  insert into smartcouple_private.workspace_notifications (event)
  values (case when caller = workspace.created_by then 'owner_left' else 'partner_left' end);
  if remaining is not null then
    delete from smartcouple_private.workspace_departures d
      where d.workspace_id = workspace.id;
    if caller <> workspace.created_by then
      insert into smartcouple_private.workspace_departures (workspace_id, former_partner)
      values (workspace.id, caller);
    end if;
    insert into smartcouple_private.workspace_notices (recipient, workspace_name, event)
    values (remaining, workspace.name, 'left');
    perform smartcouple_private.signal_workspace_user(remaining);
  else
    for former in
      delete from smartcouple_private.workspace_departures d
      where d.workspace_id = workspace.id returning d.former_partner
    loop
      insert into smartcouple_private.workspace_notices (recipient, workspace_name, event)
      values (former, workspace.name, 'left');
      perform smartcouple_private.signal_workspace_user(former);
    end loop;
  end if;
  return true;
end;
$$;

create function public.delete_workspace(workspace_id uuid)
returns boolean language plpgsql security definer set search_path = '' as $$
declare
  workspace public.couples%rowtype;
  partner_id uuid;
begin
  select * into workspace from public.couples where id = workspace_id for update;
  if not found or workspace.created_by is distinct from auth.uid()
    or not smartcouple_private.is_verified()
    or not smartcouple_private.is_couple_member(workspace_id) then
    raise exception 'Workspace owner required' using errcode = '42501';
  end if;
  insert into smartcouple_private.workspace_notifications (event) values ('deleted');
  for partner_id in
    select m.user_id from public.couple_members m
      where m.couple_id = workspace.id and m.user_id <> auth.uid()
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

create function public.manage_workspace_return(target_workspace uuid, partner_id uuid, action text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  caller uuid := auth.uid();
  workspace public.couples%rowtype;
  departure smartcouple_private.workspace_departures%rowtype;
begin
  if not smartcouple_private.is_verified() then
    raise exception 'Verified identity required' using errcode = '42501';
  end if;
  select * into workspace from public.couples
    where id = target_workspace and archived_at is null for update;
  if not found then
    raise exception 'Workspace unavailable' using errcode = '42501';
  end if;
  select * into departure from smartcouple_private.workspace_departures d
    where d.workspace_id = workspace.id and d.former_partner = partner_id;
  if not found or exists (
    select 1 from public.couple_members m
    where m.user_id = partner_id or (m.couple_id = workspace.id and m.role = 'partner')
  ) then
    raise exception 'Return unavailable' using errcode = '42501';
  end if;
  if action = 'request' and caller = partner_id and caller <> workspace.created_by then
    update smartcouple_private.workspace_departures
      set requested = true where workspace_id = workspace.id and former_partner = partner_id;
    perform smartcouple_private.signal_workspace_user(workspace.created_by);
  elsif action in ('approve', 'decline') and caller = workspace.created_by and departure.requested then
    if action = 'approve' then
      insert into public.couple_members (couple_id, user_id, role)
      values (workspace.id, partner_id, 'partner');
      delete from smartcouple_private.workspace_departures
        where workspace_id = workspace.id and former_partner = partner_id;
      perform smartcouple_private.signal_workspace_user(caller);
      update public.invitations set status = 'revoked', updated_at = pg_catalog.clock_timestamp()
        where couple_id = workspace.id and status = 'pending';
    else
      update smartcouple_private.workspace_departures
        set requested = false where workspace_id = workspace.id and former_partner = partner_id;
    end if;
    insert into smartcouple_private.workspace_notices (recipient, workspace_name, event)
    values (partner_id, workspace.name, case action when 'approve' then 'approved' else 'declined' end);
    perform smartcouple_private.signal_workspace_user(partner_id);
  else
    raise exception 'Return action unavailable' using errcode = '42501';
  end if;
end;
$$;

-- Serialize membership insertion with hard account deletion, including
-- invitation acceptance and creating a new workspace.
create function smartcouple_private.lock_active_member_account()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform 1 from auth.users where id = new.user_id and deleted_at is null for key share;
  if not found then
    raise exception 'Active account required' using errcode = '42501';
  end if;
  return new;
end;
$$;
create trigger lock_active_member_account before insert on public.couple_members
  for each row execute function smartcouple_private.lock_active_member_account();

create or replace function smartcouple_private.before_account_delete()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from public.couple_members where user_id = old.id) then
    raise exception 'Leave workspace before deleting account' using errcode = 'P0705';
  end if;
  update public.invitations set status = 'revoked', updated_at = pg_catalog.clock_timestamp()
    where invited_email = pg_catalog.lower(old.email) and status = 'pending';
  return old;
end;
$$;

revoke execute on function smartcouple_private.signal_workspace_user(uuid),
  smartcouple_private.lock_active_member_account() from public, anon, authenticated, service_role;
revoke execute on function public.load_workspace_activity(), public.dismiss_workspace_notice(uuid),
  public.delete_workspace(uuid), public.manage_workspace_return(uuid, uuid, text)
  from public, anon, authenticated, service_role;
grant execute on function public.load_workspace_activity(), public.dismiss_workspace_notice(uuid),
  public.delete_workspace(uuid), public.manage_workspace_return(uuid, uuid, text) to authenticated;

create function public.operations_workspace_notifications(p_page integer default 0)
returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare result jsonb;
begin
  perform smartcouple_private.require_operations_admin();
  select pg_catalog.jsonb_build_object(
    'total', (select count(*) from smartcouple_private.workspace_notifications),
    'rows', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.to_jsonb(n) order by n.created_at desc, n.id desc)
      from (
        select id, event, created_at from smartcouple_private.workspace_notifications
        order by created_at desc, id desc
        limit 25 offset greatest(coalesce(p_page, 0), 0)::bigint * 25
      ) n
    ), '[]'::jsonb)
  ) into result;
  return result;
end;
$$;
revoke execute on function public.operations_workspace_notifications(integer)
  from public, anon, authenticated, service_role;
grant execute on function public.operations_workspace_notifications(integer) to authenticated;
