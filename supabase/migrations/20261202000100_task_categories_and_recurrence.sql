create table public.task_categories (
  couple_id uuid not null references public.couples(id) on delete cascade,
  name text not null check (name = btrim(name) and char_length(name) between 1 and 40),
  primary key (couple_id, name)
);
create unique index task_categories_workspace_name on public.task_categories (couple_id, lower(name));
alter table public.task_categories enable row level security;
revoke all on public.task_categories from public, anon, authenticated, service_role;
grant select, insert on public.task_categories to authenticated;
create policy task_categories_read on public.task_categories
  for select to authenticated using (smartcouple_private.is_couple_member(couple_id));
create policy task_categories_add on public.task_categories
  for insert to authenticated with check (smartcouple_private.is_couple_member(couple_id));
create trigger broadcast_task_categories after insert on public.task_categories
  for each row execute function smartcouple_private.household_updates();

alter table public.household_tasks
  add column category text not null default 'others'
    check (category in ('kitchen', 'living_room', 'bedroom', 'bathroom', 'garden', 'laundry', 'others')),
  add column custom_category text,
  add column assigned_to_both boolean not null default false,
  add column recurrence text not null default 'once'
    check (recurrence in ('once', 'daily', 'weekly')),
  add column previous_occurrence uuid unique,
  add foreign key (couple_id, custom_category) references public.task_categories(couple_id, name),
  add check (custom_category is null or category = 'others'),
  add check (not assigned_to_both or assigned_to is null),
  add check (recurrence = 'once' or due_on is not null);

grant insert (category, custom_category, assigned_to_both, recurrence),
  update (category, custom_category, assigned_to_both, recurrence)
  on public.household_tasks to authenticated;

create function smartcouple_private.schedule_next_task()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  insert into public.household_tasks (
    couple_id, title, description, assigned_to, due_on, priority,
    category, custom_category, assigned_to_both, recurrence, previous_occurrence
  ) values (
    new.couple_id, new.title, new.description,
    case when exists (select 1 from public.couple_members
      where couple_id = new.couple_id and user_id = new.assigned_to)
      then new.assigned_to end,
    new.due_on + case new.recurrence when 'daily' then 1 else 7 end,
    new.priority, new.category, new.custom_category, new.assigned_to_both,
    new.recurrence, new.id
  ) on conflict (previous_occurrence) do nothing;
  return null;
end;
$$;
revoke all on function smartcouple_private.schedule_next_task() from public, anon, authenticated;
create trigger schedule_next_task after update of completed on public.household_tasks
  for each row when (new.completed and not old.completed and new.recurrence <> 'once')
  execute function smartcouple_private.schedule_next_task();
