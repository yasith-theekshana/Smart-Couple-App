create table public.calendar_events (
  id uuid primary key default gen_random_uuid(),
  couple_id uuid not null references public.couples(id) on delete restrict,
  created_by uuid default auth.uid() references auth.users(id) on delete set null,
  created_at timestamptz not null default statement_timestamp(),
  updated_at timestamptz not null default statement_timestamp(),
  title text not null check (char_length(btrim(title)) between 1 and 100),
  description text not null default '' check (char_length(description) <= 2000),
  category text not null default '' check (char_length(category) <= 60),
  all_day boolean not null default false,
  starts_at timestamptz,
  ends_at timestamptz,
  start_date date,
  end_date date,
  check (
    (all_day and start_date is not null and end_date is not null and end_date >= start_date
      and starts_at is null and ends_at is null)
    or (not all_day and starts_at is not null and ends_at is not null and ends_at > starts_at
      and start_date is null and end_date is null)
  )
);
create index calendar_events_workspace_idx on public.calendar_events (couple_id, starts_at);
alter table public.calendar_events enable row level security;
revoke all on public.calendar_events from public, anon, authenticated, service_role;
grant select, delete on public.calendar_events to authenticated;
grant insert (couple_id, title, description, category, all_day, starts_at, ends_at, start_date, end_date), update (title, description, category, all_day, starts_at, ends_at, start_date, end_date) on public.calendar_events to authenticated;
create policy calendar_events_read on public.calendar_events
  for select to authenticated using (smartcouple_private.is_couple_member(couple_id));
create policy calendar_events_add on public.calendar_events
  for insert to authenticated with check (created_by = (select auth.uid()) and smartcouple_private.is_couple_member(couple_id));
create policy calendar_events_edit on public.calendar_events
  for update to authenticated using (smartcouple_private.is_couple_member(couple_id))
  with check (smartcouple_private.is_couple_member(couple_id));
create policy calendar_events_remove on public.calendar_events
  for delete to authenticated using (smartcouple_private.is_couple_member(couple_id));
create trigger touch_calendar_events before update on public.calendar_events
  for each row execute function smartcouple_private.touch_updated_at();
create trigger broadcast_calendar_events after insert or update or delete on public.calendar_events
  for each row execute function smartcouple_private.household_updates();
create index calendar_events_all_day_idx on public.calendar_events (couple_id, start_date) where all_day;
