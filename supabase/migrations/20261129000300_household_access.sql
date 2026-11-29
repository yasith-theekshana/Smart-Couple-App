create function smartcouple_private.household_updates()
returns trigger language plpgsql security definer set search_path = '' as $$
declare workspace uuid;
begin
  workspace := case when tg_op = 'DELETE' then old.couple_id else new.couple_id end;
  perform realtime.send('{}'::jsonb, tg_table_name, 'household:' || workspace::text, true);
  return null;
end;
$$;
revoke execute on function smartcouple_private.household_updates() from public, anon, authenticated, service_role;

create function smartcouple_private.can_receive_household(topic_name text)
returns boolean language sql stable set search_path = '' as $$
  select case when topic_name ~ '^household:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    then smartcouple_private.is_couple_member(substring(topic_name from 11)::uuid)
    else false end;
$$;
revoke execute on function smartcouple_private.can_receive_household(text) from public, anon, authenticated, service_role;
grant execute on function smartcouple_private.can_receive_household(text) to authenticated;

create policy household_broadcast_read on realtime.messages
for select to authenticated using (
  extension = 'broadcast' and smartcouple_private.can_receive_household(realtime.topic())
);

create function public.workspace_member_names(workspace_id uuid)
returns table(user_id uuid, username text)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not smartcouple_private.is_couple_member(workspace_id) then
    raise exception 'Workspace membership required' using errcode = '42501';
  end if;
  return query
    select m.user_id, p.username
    from public.couple_members m join public.profiles p on p.id = m.user_id
    where m.couple_id = workspace_id order by m.role;
end;
$$;
revoke execute on function public.workspace_member_names(uuid) from public, anon, authenticated, service_role;
grant execute on function public.workspace_member_names(uuid) to authenticated;

create function smartcouple_private.validate_household_member()
returns trigger language plpgsql security definer set search_path = '' as $$
declare target uuid;
begin
  if tg_op = 'UPDATE' then
    if (to_jsonb(old) ->> tg_argv[0]) is not distinct from (to_jsonb(new) ->> tg_argv[0]) then
      return new;
    end if;
  end if;
  target := (to_jsonb(new) ->> tg_argv[0])::uuid;
  if target is not null and not exists (
    select 1 from public.couple_members m where m.couple_id = new.couple_id and m.user_id = target
  ) then
    raise exception 'Selected account is not a member' using errcode = '23514';
  end if;
  return new;
end;
$$;
revoke execute on function smartcouple_private.validate_household_member() from public, anon, authenticated, service_role;

create function smartcouple_private.track_household_completion()
returns trigger language plpgsql set search_path = '' as $$
begin
  if tg_op = 'UPDATE' then
    if old.completed = new.completed then return new; end if;
  end if;
  new.completed_at := case when new.completed then statement_timestamp() end;
  new.completed_by := case when new.completed then auth.uid() end;
  return new;
end;
$$;
revoke execute on function smartcouple_private.track_household_completion() from public, anon, authenticated, service_role;
