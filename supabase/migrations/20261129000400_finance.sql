create table public.expenses (
  id uuid primary key default gen_random_uuid(),
  couple_id uuid not null references public.couples(id) on delete restrict,
  created_by uuid default auth.uid() references auth.users(id) on delete set null,
  created_at timestamptz not null default statement_timestamp(),
  updated_at timestamptz not null default statement_timestamp(),
  title text not null check (char_length(btrim(title)) between 1 and 100),
  description text not null default '' check (char_length(description) <= 2000),
  category text not null check (char_length(btrim(category)) between 1 and 60),
  amount_minor integer not null check (amount_minor between 1 and 999999999),
  currency text not null default 'EUR' check (currency in ('EUR','LKR','USD','GBP','CAD','AUD','INR')),
  spent_on date not null default current_date,
  paid_by uuid references auth.users(id) on delete set null,
  split_minor integer check (split_minor between 0 and amount_minor)
);
create index expenses_workspace_idx on public.expenses (couple_id, spent_on desc);
alter table public.expenses enable row level security;
revoke all on public.expenses from public, anon, authenticated, service_role;
grant select, delete on public.expenses to authenticated;
grant insert (couple_id, title, description, category, amount_minor, currency, spent_on, paid_by, split_minor), update (title, description, category, amount_minor, currency, spent_on, paid_by, split_minor) on public.expenses to authenticated;
create policy expenses_read on public.expenses
  for select to authenticated using (smartcouple_private.is_couple_member(couple_id));
create policy expenses_add on public.expenses
  for insert to authenticated with check (created_by = (select auth.uid()) and smartcouple_private.is_couple_member(couple_id));
create policy expenses_edit on public.expenses
  for update to authenticated using (smartcouple_private.is_couple_member(couple_id))
  with check (smartcouple_private.is_couple_member(couple_id));
create policy expenses_remove on public.expenses
  for delete to authenticated using (smartcouple_private.is_couple_member(couple_id));
create trigger touch_expenses before update on public.expenses
  for each row execute function smartcouple_private.touch_updated_at();
create trigger broadcast_expenses after insert or update or delete on public.expenses
  for each row execute function smartcouple_private.household_updates();
create trigger validate_expenses_paid_by before insert or update of paid_by on public.expenses
  for each row execute function smartcouple_private.validate_household_member('paid_by');

create table public.household_budgets (
  id uuid primary key default gen_random_uuid(),
  couple_id uuid not null references public.couples(id) on delete restrict,
  created_by uuid default auth.uid() references auth.users(id) on delete set null,
  created_at timestamptz not null default statement_timestamp(),
  updated_at timestamptz not null default statement_timestamp(),
  month date not null check (extract(day from month) = 1),
  currency text not null default 'EUR' check (currency in ('EUR','LKR','USD','GBP','CAD','AUD','INR')),
  amount_minor integer not null check (amount_minor between 1 and 999999999),
  unique (couple_id, month, currency)
);
create index household_budgets_workspace_idx on public.household_budgets (couple_id, month desc);
alter table public.household_budgets enable row level security;
revoke all on public.household_budgets from public, anon, authenticated, service_role;
grant select, delete on public.household_budgets to authenticated;
grant insert (couple_id, month, currency, amount_minor), update (month, currency, amount_minor) on public.household_budgets to authenticated;
create policy household_budgets_read on public.household_budgets
  for select to authenticated using (smartcouple_private.is_couple_member(couple_id));
create policy household_budgets_add on public.household_budgets
  for insert to authenticated with check (created_by = (select auth.uid()) and smartcouple_private.is_couple_member(couple_id));
create policy household_budgets_edit on public.household_budgets
  for update to authenticated using (smartcouple_private.is_couple_member(couple_id))
  with check (smartcouple_private.is_couple_member(couple_id));
create policy household_budgets_remove on public.household_budgets
  for delete to authenticated using (smartcouple_private.is_couple_member(couple_id));
create trigger touch_household_budgets before update on public.household_budgets
  for each row execute function smartcouple_private.touch_updated_at();
create trigger broadcast_household_budgets after insert or update or delete on public.household_budgets
  for each row execute function smartcouple_private.household_updates();
