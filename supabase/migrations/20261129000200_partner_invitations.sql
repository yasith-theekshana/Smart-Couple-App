create table public.invitations (
  id uuid primary key default gen_random_uuid(),
  couple_id uuid not null references public.couples(id) on delete cascade,
  inviter_id uuid not null references public.profiles(id) on delete cascade,
  invited_email text not null check (
    invited_email = lower(invited_email) and char_length(invited_email) <= 254
    and invited_email ~ '^[^[:space:]@[:cntrl:]]+@[^[:space:]@[:cntrl:]]+[.][^[:space:]@[:cntrl:]]+$'
  ),
  status text not null default 'pending'
    check (status in ('pending', 'accepted', 'declined', 'revoked', 'expired')),
  created_at timestamptz not null,
  updated_at timestamptz not null,
  expires_at timestamptz not null check (expires_at = created_at + interval '24 hours'),
  accepted_by uuid references public.profiles(id) on delete cascade,
  accepted_at timestamptz,
  check (
    (status = 'accepted' and accepted_by is not null and accepted_at is not null
      and accepted_at >= created_at and accepted_at < expires_at)
    or (status <> 'accepted' and accepted_by is null and accepted_at is null)
  )
);

create unique index invitations_one_pending_per_email
  on public.invitations(couple_id, invited_email) where status = 'pending';
create index invitations_incoming_idx on public.invitations(invited_email, expires_at)
  where status = 'pending';
create index invitations_workspace_history_idx on public.invitations(couple_id, created_at desc);
create index invitations_inviter_idx on public.invitations(inviter_id);
create index invitations_accepted_by_idx on public.invitations(accepted_by) where accepted_by is not null;

alter table public.invitations enable row level security;
revoke all on public.invitations from public, anon, authenticated, service_role;

create function smartcouple_private.invitation_email()
returns text language plpgsql stable set search_path = '' as $$
declare address text;
begin
  select pg_catalog.lower(u.email) into address from auth.users u
    where u.id = auth.uid() and smartcouple_private.is_verified();
  if address is null then
    raise exception 'Verified account required' using errcode = '42501';
  end if;
  return address;
end;
$$;

-- Serialize invitation mutations for each workspace. Unique membership and
-- seat constraints also protect against races across different workspaces.
create function smartcouple_private.lock_invitation_workspace(target uuid)
returns void language plpgsql set search_path = '' as $$
begin
  perform 1 from public.couples where id = target for update;
  if not found then
    raise exception 'Workspace unavailable' using errcode = '42501';
  end if;
end;
$$;

create function smartcouple_private.owns_invitation_workspace(target uuid)
returns boolean language sql stable set search_path = '' as $$
  select exists (
    select 1 from public.couples c join public.couple_members m on m.couple_id = c.id
    where c.id = target and c.created_by = auth.uid()
      and m.user_id = c.created_by and m.role = 'owner'
  );
$$;

create function public.create_partner_invitation(workspace_id uuid, recipient_email text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  caller_email text := smartcouple_private.invitation_email();
  address text := pg_catalog.lower(pg_catalog.btrim(recipient_email));
  timestamp_now timestamptz;
  new_id uuid;
begin
  if address is null or char_length(address) > 254
      or address !~ '^[^[:space:]@[:cntrl:]]+@[^[:space:]@[:cntrl:]]+[.][^[:space:]@[:cntrl:]]+$' then
    raise exception 'Invalid invitation email' using errcode = '22023';
  end if;
  if caller_email = address then
    raise exception 'Self invitation' using errcode = 'P0701';
  end if;
  if not smartcouple_private.owns_invitation_workspace(workspace_id) then
    raise exception 'Workspace owner required' using errcode = '42501';
  end if;
  perform smartcouple_private.lock_invitation_workspace(workspace_id);
  if not smartcouple_private.owns_invitation_workspace(workspace_id) then
    raise exception 'Workspace owner required' using errcode = '42501';
  end if;
  if exists (select 1 from public.couple_members m where m.couple_id = workspace_id and m.role = 'partner') then
    raise exception 'Workspace full' using errcode = 'P0702';
  end if;
  timestamp_now := pg_catalog.clock_timestamp();
  update public.invitations i set status = 'expired', updated_at = timestamp_now
    where i.couple_id = workspace_id and i.status = 'pending' and i.expires_at <= timestamp_now;
  insert into public.invitations(couple_id, inviter_id, invited_email, created_at, updated_at, expires_at)
  values (workspace_id, auth.uid(), address, timestamp_now, timestamp_now, timestamp_now + interval '24 hours')
  returning id into new_id;
  return new_id;
end;
$$;

create function public.load_incoming_partner_invitations()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare address text := smartcouple_private.invitation_email();
begin
  return (
    select coalesce(jsonb_agg(to_jsonb(visible) order by visible.created_at desc), '[]'::jsonb)
    from (
      select i.id, i.couple_id, c.name as workspace_name, p.username as inviter_name,
        i.status, i.created_at, i.expires_at
      from public.invitations i join public.couples c on c.id = i.couple_id
      join public.profiles p on p.id = i.inviter_id
      where i.invited_email = address and i.status = 'pending'
        and i.expires_at > statement_timestamp()
        and not exists (select 1 from public.couple_members m where m.user_id = auth.uid())
        and not exists (select 1 from public.couple_members m where m.couple_id = i.couple_id and m.role = 'partner')
      order by i.created_at desc limit 50
    ) visible
  );
end;
$$;

create function public.load_outgoing_partner_invitations(workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform smartcouple_private.invitation_email();
  if not smartcouple_private.owns_invitation_workspace(workspace_id) then
    raise exception 'Workspace owner required' using errcode = '42501';
  end if;
  return (
    select coalesce(jsonb_agg(to_jsonb(visible) order by (visible.status = 'pending') desc, visible.created_at desc), '[]'::jsonb)
    from (
      select i.id, i.couple_id, i.invited_email, i.created_at, i.expires_at,
        case when i.status = 'pending' and i.expires_at <= statement_timestamp() then 'expired' else i.status end as status
      from public.invitations i
      where i.couple_id = workspace_id and i.inviter_id = auth.uid()
      order by (i.status = 'pending' and i.expires_at > statement_timestamp()) desc, i.created_at desc
      limit 50
    ) visible
  );
end;
$$;

create function public.accept_partner_invitation(invitation_id uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  address text := smartcouple_private.invitation_email();
  invitation public.invitations;
  target uuid;
  timestamp_now timestamptz;
begin
  select i.couple_id into target from public.invitations i
    where i.id = invitation_id and i.invited_email = address;
  if not found then
    raise exception 'Invitation unavailable' using errcode = '42501';
  end if;
  perform smartcouple_private.lock_invitation_workspace(target);
  select * into invitation from public.invitations i
    where i.id = invitation_id and i.invited_email = address for update;
  timestamp_now := pg_catalog.clock_timestamp();
  if not found or invitation.status <> 'pending' or invitation.expires_at <= timestamp_now then
    raise exception 'Invitation unavailable' using errcode = 'P0703';
  end if;
  if exists (select 1 from public.couple_members m where m.user_id = auth.uid()) then
    raise exception 'Workspace membership already exists' using errcode = 'P0704';
  end if;
  if not exists (
    select 1 from public.couples c join public.couple_members m on m.couple_id = c.id
    where c.id = target and c.created_by = invitation.inviter_id and m.user_id = c.created_by and m.role = 'owner'
  ) or exists (select 1 from public.couple_members m where m.couple_id = target and m.role = 'partner') then
    raise exception 'Workspace full or unavailable' using errcode = 'P0702';
  end if;
  perform public.ensure_my_profile();
  insert into public.couple_members(couple_id, user_id, role, joined_at)
    values (target, auth.uid(), 'partner', timestamp_now);
  update public.invitations i set status = 'accepted', accepted_by = auth.uid(),
    accepted_at = timestamp_now, updated_at = timestamp_now where i.id = invitation_id;
  update public.invitations i
    set status = case when i.expires_at <= timestamp_now then 'expired' else 'revoked' end, updated_at = timestamp_now
    where i.couple_id = target and i.status = 'pending';
  return target;
end;
$$;

create function public.decline_partner_invitation(invitation_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  address text := smartcouple_private.invitation_email();
  invitation public.invitations;
  timestamp_now timestamptz;
begin
  select * into invitation from public.invitations i
    where i.id = invitation_id and i.invited_email = address for update;
  timestamp_now := pg_catalog.clock_timestamp();
  if not found or invitation.status <> 'pending' or invitation.expires_at <= timestamp_now then
    raise exception 'Invitation unavailable' using errcode = 'P0703';
  end if;
  update public.invitations i set status = 'declined', updated_at = timestamp_now
  where i.id = invitation_id;
end;
$$;

create function public.revoke_partner_invitation(invitation_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare target uuid;
begin
  perform smartcouple_private.invitation_email();
  select i.couple_id into target from public.invitations i
    where i.id = invitation_id and i.inviter_id = auth.uid()
      and smartcouple_private.owns_invitation_workspace(i.couple_id);
  if not found then
    raise exception 'Invitation unavailable' using errcode = '42501';
  end if;
  perform smartcouple_private.lock_invitation_workspace(target);
  update public.invitations i set status = 'revoked', updated_at = clock_timestamp()
    where i.id = invitation_id and i.inviter_id = auth.uid()
      and smartcouple_private.owns_invitation_workspace(target)
      and i.status = 'pending' and i.expires_at > clock_timestamp();
  if not found then
    raise exception 'Invitation unavailable' using errcode = 'P0703';
  end if;
end;
$$;

create function public.load_workspace_partner_name(workspace_id uuid)
returns text language plpgsql stable security definer set search_path = '' as $$
begin
  if not smartcouple_private.is_couple_member(workspace_id) then
    raise exception 'Workspace membership required' using errcode = '42501';
  end if;
  return (
    select p.username from public.couple_members m join public.profiles p on p.id = m.user_id
    where m.couple_id = workspace_id and m.user_id <> auth.uid()
  );
end;
$$;

revoke execute on function smartcouple_private.invitation_email(),
  smartcouple_private.lock_invitation_workspace(uuid),
  smartcouple_private.owns_invitation_workspace(uuid)
  from public, anon, authenticated, service_role;

revoke execute on function public.create_partner_invitation(uuid, text),
  public.load_incoming_partner_invitations(), public.load_outgoing_partner_invitations(uuid),
  public.accept_partner_invitation(uuid), public.decline_partner_invitation(uuid),
  public.revoke_partner_invitation(uuid), public.load_workspace_partner_name(uuid)
  from public, anon, authenticated, service_role;
grant execute on function public.create_partner_invitation(uuid, text),
  public.load_incoming_partner_invitations(), public.load_outgoing_partner_invitations(uuid),
  public.accept_partner_invitation(uuid), public.decline_partner_invitation(uuid),
  public.revoke_partner_invitation(uuid), public.load_workspace_partner_name(uuid)
  to authenticated;
