-- Private Broadcast events for workspace membership and settings changes, so
-- the remaining partner refreshes names, member counts and the finance seats
-- when a partner joins, leaves, renames their profile or the workspace changes.
-- Events reuse the existing private `household:<workspace>` topic, whose read
-- policy already limits delivery to current verified members.

create function smartcouple_private.membership_updates()
returns trigger language plpgsql security definer set search_path = '' as $$
declare workspace uuid;
begin
  if tg_table_name = 'couple_members' then
    workspace := case when tg_op = 'DELETE' then old.couple_id else new.couple_id end;
    perform realtime.send('{}'::jsonb, 'membership', 'household:' || workspace::text, true);
  elsif tg_table_name = 'couples' then
    perform realtime.send('{}'::jsonb, 'workspace', 'household:' || new.id::text, true);
  elsif tg_table_name = 'profiles' then
    for workspace in
      select m.couple_id from public.couple_members m where m.user_id = new.id
    loop
      perform realtime.send('{}'::jsonb, 'membership', 'household:' || workspace::text, true);
    end loop;
  end if;
  return null;
end;
$$;
revoke execute on function smartcouple_private.membership_updates()
  from public, anon, authenticated, service_role;

create trigger broadcast_couple_members after insert or update or delete on public.couple_members
  for each row execute function smartcouple_private.membership_updates();
create trigger broadcast_couples after update on public.couples
  for each row execute function smartcouple_private.membership_updates();
create trigger broadcast_profile_names after update of username on public.profiles
  for each row when (old.username is distinct from new.username)
  execute function smartcouple_private.membership_updates();
