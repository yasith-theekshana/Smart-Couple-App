-- Named shopping lists and estimated prices (original Shopping design).
-- Forward-only and additive: existing items stay on the main list
-- (list_id null) with an estimated price of 0, and keep their category.

create table public.shopping_lists (
  id uuid primary key default gen_random_uuid(),
  couple_id uuid not null references public.couples(id) on delete restrict,
  name text not null check (char_length(btrim(name)) between 1 and 60),
  created_by uuid default auth.uid() references auth.users(id) on delete set null,
  created_at timestamptz not null default statement_timestamp(),
  updated_at timestamptz not null default statement_timestamp(),
  -- Target of the composite foreign key below, so an item can only belong to
  -- a list of its own workspace.
  constraint shopping_lists_id_workspace unique (id, couple_id)
);
create unique index shopping_lists_workspace_name
  on public.shopping_lists (couple_id, lower(btrim(name)));
alter table public.shopping_lists enable row level security;
revoke all on public.shopping_lists from public, anon, authenticated, service_role;
grant select, delete on public.shopping_lists to authenticated;
grant insert (couple_id, name), update (name) on public.shopping_lists to authenticated;
create policy shopping_lists_read on public.shopping_lists
  for select to authenticated using (smartcouple_private.is_couple_member(couple_id));
create policy shopping_lists_add on public.shopping_lists
  for insert to authenticated
  with check (created_by = (select auth.uid()) and smartcouple_private.is_couple_member(couple_id));
create policy shopping_lists_edit on public.shopping_lists
  for update to authenticated using (smartcouple_private.is_couple_member(couple_id))
  with check (smartcouple_private.is_couple_member(couple_id));
create policy shopping_lists_remove on public.shopping_lists
  for delete to authenticated using (smartcouple_private.is_couple_member(couple_id));
create trigger touch_shopping_lists before update on public.shopping_lists
  for each row execute function smartcouple_private.touch_updated_at();
create trigger broadcast_shopping_lists after insert or update or delete on public.shopping_lists
  for each row execute function smartcouple_private.household_updates();

-- Items: optional list (deleting a list deletes its items) and an estimated
-- unit price in minor units of the workspace currency.
alter table public.shopping_items
  add column list_id uuid,
  add column price_minor integer not null default 0
    check (price_minor between 0 and 999999999),
  add constraint shopping_items_list foreign key (list_id, couple_id)
    references public.shopping_lists (id, couple_id) on delete cascade;
create index shopping_items_list_idx on public.shopping_items (couple_id, list_id);
grant insert (list_id, price_minor), update (list_id, price_minor)
  on public.shopping_items to authenticated;
