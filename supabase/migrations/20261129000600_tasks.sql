create table public.household_tasks (
  id uuid primary key default gen_random_uuid(),
  couple_id uuid not null references public.couples(id) on delete restrict,
  created_by uuid default auth.uid() references auth.users(id) on delete set null,
  created_at timestamptz not null default statement_timestamp(),
  updated_at timestamptz not null default statement_timestamp(),
  title text not null check (char_length(btrim(title)) between 1 and 100),
  description text not null default '' check (char_length(description) <= 2000),
  assigned_to uuid references auth.users(id) on delete set null,
  due_on date,
  priority text not null default 'normal' check (priority in ('low','normal','high')),
  completed boolean not null default false,
  completed_at timestamptz,
  completed_by uuid references auth.users(id) on delete set null
);
create index household_tasks_workspace_idx on public.household_tasks (couple_id, completed, due_on);
alter table public.household_tasks enable row level security;
revoke all on public.household_tasks from public, anon, authenticated, service_role;
grant select, delete on public.household_tasks to authenticated;
grant insert (couple_id, title, description, assigned_to, due_on, priority, completed), update (title, description, assigned_to, due_on, priority, completed) on public.household_tasks to authenticated;
create policy household_tasks_read on public.household_tasks
  for select to authenticated using (smartcouple_private.is_couple_member(couple_id));
create policy household_tasks_add on public.household_tasks
  for insert to authenticated with check (created_by = (select auth.uid()) and smartcouple_private.is_couple_member(couple_id));
create policy household_tasks_edit on public.household_tasks
  for update to authenticated using (smartcouple_private.is_couple_member(couple_id))
  with check (smartcouple_private.is_couple_member(couple_id));
create policy household_tasks_remove on public.household_tasks
  for delete to authenticated using (smartcouple_private.is_couple_member(couple_id));
create trigger touch_household_tasks before update on public.household_tasks
  for each row execute function smartcouple_private.touch_updated_at();
create trigger broadcast_household_tasks after insert or update or delete on public.household_tasks
  for each row execute function smartcouple_private.household_updates();
create trigger track_household_tasks before insert or update of completed on public.household_tasks
  for each row execute function smartcouple_private.track_household_completion();
create trigger validate_household_tasks_assigned_to before insert or update of assigned_to on public.household_tasks
  for each row execute function smartcouple_private.validate_household_member('assigned_to');
