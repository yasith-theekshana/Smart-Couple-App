create table public.shopping_items (
  id uuid primary key default gen_random_uuid(),
  couple_id uuid not null references public.couples(id) on delete restrict,
  created_by uuid default auth.uid() references auth.users(id) on delete set null,
  created_at timestamptz not null default statement_timestamp(),
  updated_at timestamptz not null default statement_timestamp(),
  title text not null check (char_length(btrim(title)) between 1 and 100),
  quantity numeric(10,3) not null default 1 check (quantity > 0 and quantity <= 100000),
  unit text not null default '' check (char_length(unit) <= 30),
  category text not null default '' check (char_length(category) <= 60),
  notes text not null default '' check (char_length(notes) <= 1000),
  completed boolean not null default false,
  completed_at timestamptz,
  completed_by uuid references auth.users(id) on delete set null
);
create index shopping_items_workspace_idx on public.shopping_items (couple_id, completed, created_at desc);
alter table public.shopping_items enable row level security;
revoke all on public.shopping_items from public, anon, authenticated, service_role;
grant select, delete on public.shopping_items to authenticated;
grant insert (couple_id, title, quantity, unit, category, notes, completed), update (title, quantity, unit, category, notes, completed) on public.shopping_items to authenticated;
create policy shopping_items_read on public.shopping_items
  for select to authenticated using (smartcouple_private.is_couple_member(couple_id));
create policy shopping_items_add on public.shopping_items
  for insert to authenticated with check (created_by = (select auth.uid()) and smartcouple_private.is_couple_member(couple_id));
create policy shopping_items_edit on public.shopping_items
  for update to authenticated using (smartcouple_private.is_couple_member(couple_id))
  with check (smartcouple_private.is_couple_member(couple_id));
create policy shopping_items_remove on public.shopping_items
  for delete to authenticated using (smartcouple_private.is_couple_member(couple_id));
create trigger touch_shopping_items before update on public.shopping_items
  for each row execute function smartcouple_private.touch_updated_at();
create trigger broadcast_shopping_items after insert or update or delete on public.shopping_items
  for each row execute function smartcouple_private.household_updates();
create trigger track_shopping_items before insert or update of completed on public.shopping_items
  for each row execute function smartcouple_private.track_household_completion();
