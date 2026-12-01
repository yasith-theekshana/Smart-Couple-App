-- Finance foundation: one fixed currency per workspace, recurring budget and
-- allocation plans, shared expense payments, responsibility splits,
-- year-aware monthly recurrence with exceptions, and persistent categories.
-- Forward-only: existing rows keep their identifiers, dates, amounts and
-- currencies. Legacy expenses (single `paid_by`, no payment rows) are read as
-- one payment by `paid_by` and carry no responsibility rule.

-- ---------------------------------------------------------------------------
-- Shared helpers
-- ---------------------------------------------------------------------------

create function smartcouple_private.month_start(day date)
returns date language sql immutable set search_path = '' as $$
  select day - (extract(day from day)::integer - 1);
$$;

create function smartcouple_private.add_months(month date, months integer)
returns date language sql immutable set search_path = '' as $$
  select (month + pg_catalog.make_interval(months => months))::date;
$$;

-- Day `anchor` of `month`, clamped to the month's last day.
create function smartcouple_private.anchored_day(month date, anchor integer)
returns date language sql immutable set search_path = '' as $$
  select month + (least(
    anchor,
    extract(day from (smartcouple_private.add_months(month, 1) - 1))::integer
  ) - 1);
$$;

create function smartcouple_private.require_member(workspace uuid)
returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null or not smartcouple_private.is_couple_member(workspace) then
    raise exception 'Workspace membership required' using errcode = '42501';
  end if;
end;
$$;

-- Current members ordered by seat: the owner first, then the partner.
create function smartcouple_private.workspace_seats(workspace uuid)
returns uuid[] language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(m.user_id order by m.role), '{}')
  from public.couple_members m where m.couple_id = workspace;
$$;

-- New financial rows use the workspace currency; stored currencies never change.
create function smartcouple_private.enforce_workspace_currency()
returns trigger language plpgsql security definer set search_path = '' as $$
declare expected text;
begin
  if tg_op = 'UPDATE' then
    if new.currency is distinct from old.currency then
      raise exception 'Record currency cannot change' using errcode = '23514';
    end if;
    return new;
  end if;
  select c.currency into expected from public.couples c where c.id = new.couple_id;
  if new.currency is distinct from expected then
    raise exception 'Workspace currency required' using errcode = '23514';
  end if;
  return new;
end;
$$;

create function smartcouple_private.touch_finance_audit()
returns trigger language plpgsql set search_path = '' as $$
begin
  -- Referential actions (for example clearing a deleted account's identifier)
  -- run as nested triggers and keep the existing audit fields.
  if pg_catalog.pg_trigger_depth() > 1 then
    return new;
  end if;
  new.updated_at := pg_catalog.statement_timestamp();
  new.updated_by := auth.uid();
  return new;
end;
$$;

-- ---------------------------------------------------------------------------
-- Workspace currency: chosen once at creation, then fixed
-- ---------------------------------------------------------------------------

create or replace function public.update_couple_settings(
  workspace_id uuid,
  workspace_name text,
  workspace_currency text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  caller uuid := auth.uid();
  fixed_currency text;
begin
  if caller is null or not smartcouple_private.is_verified() then
    raise exception 'Verified account required' using errcode = '42501';
  end if;

  update public.couples as c
  set name = pg_catalog.regexp_replace(workspace_name, '^[[:space:]]+|[[:space:]]+$', '', 'g')
  where c.id = workspace_id and c.created_by = caller
    and exists (
      select 1 from public.couple_members as m
      where m.couple_id = c.id and m.user_id = caller and m.role = 'owner'
    )
  returning c.currency into fixed_currency;

  if not found then
    raise exception 'Workspace owner required' using errcode = '42501';
  end if;
  if workspace_currency is distinct from fixed_currency then
    raise exception 'Workspace currency cannot change' using errcode = '22023';
  end if;
end;
$$;

create trigger enforce_expenses_currency before insert or update of currency on public.expenses
  for each row execute function smartcouple_private.enforce_workspace_currency();
create trigger enforce_household_budgets_currency before insert or update of currency on public.household_budgets
  for each row execute function smartcouple_private.enforce_workspace_currency();

-- ---------------------------------------------------------------------------
-- Budget plans: household target and member allocations
-- ---------------------------------------------------------------------------
-- A row applies to its own month. A recurring row also applies to every later
-- month until the next row of the same scope and member. Existing rows are
-- month-specific household targets.

alter table public.household_budgets
  add column scope text not null default 'household',
  add column member_id uuid references auth.users (id) on delete set null,
  add column recurring boolean not null default false,
  add column updated_by uuid references auth.users (id) on delete set null,
  add constraint household_budgets_scope_valid check (scope in ('household', 'member')),
  add constraint household_budgets_household_has_no_member check (scope = 'member' or member_id is null),
  drop constraint household_budgets_amount_minor_check,
  add constraint household_budgets_amount_valid check (amount_minor between 0 and 999999999),
  drop constraint household_budgets_couple_id_month_currency_key;

create unique index household_budgets_household_month
  on public.household_budgets (couple_id, month, currency) where scope = 'household';
create unique index household_budgets_member_month
  on public.household_budgets (couple_id, member_id, month, currency)
  where scope = 'member' and member_id is not null;
create trigger validate_household_budgets_member before insert or update of member_id on public.household_budgets
  for each row execute function smartcouple_private.validate_household_member('member_id');

create function smartcouple_private.plan_row(
  workspace uuid, target_month date, target_member uuid, target_currency text
)
returns public.household_budgets language sql stable set search_path = '' as $$
  select b.* from public.household_budgets b
  where b.couple_id = workspace and b.currency = target_currency
    and b.scope = case when target_member is null then 'household' else 'member' end
    and b.member_id is not distinct from target_member
    and (b.month = target_month or (b.recurring and b.month < target_month))
  order by (b.month = target_month) desc, b.month desc
  limit 1;
$$;

create function public.set_budget_plan(
  workspace_id uuid,
  plan_month date,
  plan_member uuid,
  amount integer,
  is_recurring boolean
)
returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_currency text;
  v_month date := smartcouple_private.month_start(plan_month);
  v_result uuid;
begin
  perform smartcouple_private.require_member(workspace_id);
  if plan_month is null or is_recurring is null or amount is null
     or amount < 0 or amount > 999999999 then
    raise exception 'Invalid budget plan' using errcode = '22023';
  end if;
  -- Serializes concurrent plan edits of the workspace.
  select c.currency into v_currency from public.couples c where c.id = workspace_id for update;
  if plan_member is not null and not (plan_member = any (smartcouple_private.workspace_seats(workspace_id))) then
    raise exception 'Selected account is not a member' using errcode = '23514';
  end if;

  if plan_member is null then
    insert into public.household_budgets as b
      (couple_id, created_by, updated_by, month, currency, amount_minor, scope, recurring)
    values (workspace_id, auth.uid(), auth.uid(), v_month, v_currency, amount, 'household', is_recurring)
    on conflict (couple_id, month, currency) where scope = 'household'
    do update set amount_minor = excluded.amount_minor, recurring = excluded.recurring
    returning b.id into v_result;
  else
    insert into public.household_budgets as b
      (couple_id, created_by, updated_by, month, currency, amount_minor, scope, member_id, recurring)
    values (workspace_id, auth.uid(), auth.uid(), v_month, v_currency, amount, 'member', plan_member, is_recurring)
    on conflict (couple_id, member_id, month, currency) where scope = 'member' and member_id is not null
    do update set amount_minor = excluded.amount_minor, recurring = excluded.recurring
    returning b.id into v_result;
  end if;
  return v_result;
end;
$$;

create trigger audit_household_budgets before update on public.household_budgets
  for each row execute function smartcouple_private.touch_finance_audit();

-- ---------------------------------------------------------------------------
-- Expenses: payments, responsibility and monthly recurrence
-- ---------------------------------------------------------------------------

alter table public.expenses
  add column responsibility text not null default 'none',
  add column recurrence text not null default 'none',
  add column recurrence_until date,
  add column source_expense_id uuid references public.expenses (id) on delete set null,
  add column source_month date,
  add column updated_by uuid references auth.users (id) on delete set null,
  add constraint expenses_responsibility_valid
    check (responsibility in ('none', 'equal', 'percent', 'amount', 'full')),
  add constraint expenses_recurrence_valid check (recurrence in ('none', 'monthly')),
  add constraint expenses_recurrence_until_valid check (
    recurrence_until is null or (
      recurrence = 'monthly'
      and extract(day from recurrence_until) = 1
      and recurrence_until >= spent_on - (extract(day from spent_on)::integer - 1)
    )
  ),
  add constraint expenses_source_month_valid
    check (source_month is null or extract(day from source_month) = 1);

create trigger audit_expenses before update on public.expenses
  for each row execute function smartcouple_private.touch_finance_audit();

create table public.expense_payments (
  id uuid primary key default gen_random_uuid(),
  expense_id uuid not null references public.expenses (id) on delete cascade,
  couple_id uuid not null references public.couples (id) on delete restrict,
  member_id uuid references auth.users (id) on delete set null,
  amount_minor integer not null check (amount_minor between 1 and 999999999),
  unique (expense_id, member_id)
);
create index expense_payments_workspace_idx on public.expense_payments (couple_id);

create table public.expense_shares (
  id uuid primary key default gen_random_uuid(),
  expense_id uuid not null references public.expenses (id) on delete cascade,
  couple_id uuid not null references public.couples (id) on delete restrict,
  member_id uuid references auth.users (id) on delete set null,
  share_minor integer not null check (share_minor between 0 and 999999999),
  share_bp integer check (share_bp between 0 and 10000),
  unique (expense_id, member_id)
);
create index expense_shares_workspace_idx on public.expense_shares (couple_id);

-- An omitted occurrence of a recurring expense (delete or single edit).
create table public.expense_skips (
  expense_id uuid not null references public.expenses (id) on delete cascade,
  couple_id uuid not null references public.couples (id) on delete restrict,
  month date not null check (extract(day from month) = 1),
  created_by uuid default auth.uid() references auth.users (id) on delete set null,
  created_at timestamptz not null default statement_timestamp(),
  primary key (expense_id, month)
);
create index expense_skips_workspace_idx on public.expense_skips (couple_id);

create table public.expense_categories (
  id uuid primary key default gen_random_uuid(),
  couple_id uuid not null references public.couples (id) on delete restrict,
  created_by uuid default auth.uid() references auth.users (id) on delete set null,
  created_at timestamptz not null default statement_timestamp(),
  name text not null,
  constraint expense_categories_name_valid check (
    char_length(name) between 1 and 60
    and name !~ '^[[:space:]]|[[:space:]]$|[[:cntrl:]]'
  )
);
create unique index expense_categories_unique_name
  on public.expense_categories (couple_id, lower(name));

alter table public.expense_payments enable row level security;
alter table public.expense_shares enable row level security;
alter table public.expense_skips enable row level security;
alter table public.expense_categories enable row level security;
revoke all on public.expense_payments, public.expense_shares, public.expense_skips,
  public.expense_categories from public, anon, authenticated, service_role;
grant select on public.expense_payments, public.expense_shares, public.expense_skips,
  public.expense_categories to authenticated;
grant insert (couple_id, name), delete on public.expense_categories to authenticated;

create policy expense_payments_read on public.expense_payments
  for select to authenticated using (smartcouple_private.is_couple_member(couple_id));
create policy expense_shares_read on public.expense_shares
  for select to authenticated using (smartcouple_private.is_couple_member(couple_id));
create policy expense_skips_read on public.expense_skips
  for select to authenticated using (smartcouple_private.is_couple_member(couple_id));
create policy expense_categories_read on public.expense_categories
  for select to authenticated using (smartcouple_private.is_couple_member(couple_id));
create policy expense_categories_add on public.expense_categories
  for insert to authenticated
  with check (created_by = (select auth.uid()) and smartcouple_private.is_couple_member(couple_id));
create policy expense_categories_remove on public.expense_categories
  for delete to authenticated using (smartcouple_private.is_couple_member(couple_id));

create trigger broadcast_expense_skips after insert or update or delete on public.expense_skips
  for each row execute function smartcouple_private.household_updates();
create trigger broadcast_expense_categories after insert or update or delete on public.expense_categories
  for each row execute function smartcouple_private.household_updates();

-- Writes one logical expense with its payments and responsibility shares.
-- Payments are positive amounts by distinct current members. Responsibility
-- shares are rounded deterministically: remainders go to the owner seat first.
create function smartcouple_private.write_expense(
  workspace uuid, expense jsonb, forced_recurrence text, source uuid, source_occurrence date
)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_seats uuid[] := smartcouple_private.workspace_seats(workspace);
  v_count integer := cardinality(smartcouple_private.workspace_seats(workspace));
  v_currency text;
  v_id uuid := (expense ->> 'id')::uuid;
  v_existing public.expenses;
  v_mode text := coalesce(expense ->> 'responsibility', 'none');
  v_recurrence text := coalesce(forced_recurrence, expense ->> 'recurrence', 'none');
  v_spent date := (expense ->> 'spent_on')::date;
  v_item jsonb;
  v_member uuid;
  v_amount bigint;
  v_total bigint := 0;
  v_payers uuid[] := '{}';
  v_shares bigint[];
  v_basis integer[];
  v_allocated bigint;
  v_remainder bigint;
  i integer;
begin
  if v_id is null or v_spent is null or v_recurrence not in ('none', 'monthly') then
    raise exception 'Invalid expense' using errcode = '22023';
  end if;
  select c.currency into v_currency from public.couples c where c.id = workspace;

  if jsonb_typeof(expense -> 'payments') is distinct from 'array'
     or jsonb_array_length(expense -> 'payments') = 0 then
    raise exception 'A payment is required' using errcode = '22023';
  end if;
  for v_item in select value from jsonb_array_elements(expense -> 'payments') loop
    v_member := (v_item ->> 'member_id')::uuid;
    v_amount := (v_item ->> 'amount_minor')::bigint;
    if v_member is null or not (v_member = any (v_seats)) then
      raise exception 'Selected account is not a member' using errcode = '23514';
    end if;
    if v_member = any (v_payers) then
      raise exception 'Duplicate payer' using errcode = '22023';
    end if;
    if v_amount is null or v_amount < 1 or v_amount > 999999999 then
      raise exception 'Invalid payment' using errcode = '22023';
    end if;
    v_payers := v_payers || v_member;
    v_total := v_total + v_amount;
  end loop;
  if v_total > 999999999 then
    raise exception 'Invalid expense total' using errcode = '22023';
  end if;

  v_shares := array_fill(0::bigint, array[v_count]);
  v_basis := array_fill(0, array[v_count]);
  if v_mode = 'none' then
    v_shares := null;
  elsif v_count < 2 then
    raise exception 'Responsibility needs two members' using errcode = '22023';
  elsif v_mode = 'equal' then
    for i in 1 .. v_count loop
      v_shares[i] := v_total / v_count;
    end loop;
    for i in 1 .. (v_total % v_count)::integer loop
      v_shares[i] := v_shares[i] + 1;
    end loop;
  elsif v_mode = 'full' then
    i := array_position(v_seats, (expense ->> 'responsible_member')::uuid);
    if i is null then
      raise exception 'Selected account is not a member' using errcode = '23514';
    end if;
    v_shares[i] := v_total;
  elsif v_mode in ('percent', 'amount') then
    if jsonb_typeof(expense -> 'shares') is distinct from 'array' then
      raise exception 'Shares are required' using errcode = '22023';
    end if;
    for v_item in select value from jsonb_array_elements(expense -> 'shares') loop
      i := array_position(v_seats, (v_item ->> 'member_id')::uuid);
      if i is null then
        raise exception 'Selected account is not a member' using errcode = '23514';
      end if;
      if v_mode = 'percent' then
        v_basis[i] := (v_item ->> 'share_bp')::integer;
        if v_basis[i] is null or v_basis[i] < 0 or v_basis[i] > 10000 then
          raise exception 'Invalid percentage' using errcode = '22023';
        end if;
      else
        v_amount := (v_item ->> 'share_minor')::bigint;
        if v_amount is null or v_amount < 0 or v_amount > v_total then
          raise exception 'Invalid share' using errcode = '22023';
        end if;
        v_shares[i] := v_amount;
      end if;
    end loop;
    if v_mode = 'percent' then
      if (select sum(b) from unnest(v_basis) as b) <> 10000 then
        raise exception 'Percentages must total 100' using errcode = '22023';
      end if;
      v_allocated := 0;
      for i in 1 .. v_count loop
        v_shares[i] := (v_total * v_basis[i]) / 10000;
        v_allocated := v_allocated + v_shares[i];
      end loop;
      v_remainder := v_total - v_allocated;
      i := 1;
      while v_remainder > 0 loop
        if v_basis[i] > 0 then
          v_shares[i] := v_shares[i] + 1;
          v_remainder := v_remainder - 1;
        end if;
        i := i % v_count + 1;
      end loop;
    elsif (select sum(s) from unnest(v_shares) as s) <> v_total then
      raise exception 'Shares must equal the total' using errcode = '22023';
    end if;
  else
    raise exception 'Invalid responsibility' using errcode = '22023';
  end if;

  select * into v_existing from public.expenses e where e.id = v_id for update;
  if found then
    if v_existing.couple_id <> workspace then
      raise exception 'Expense not found' using errcode = '42501';
    end if;
    update public.expenses e set
      title = expense ->> 'title',
      description = coalesce(expense ->> 'description', ''),
      category = expense ->> 'category',
      amount_minor = v_total,
      spent_on = v_spent,
      paid_by = case when cardinality(v_payers) = 1 then v_payers[1] end,
      split_minor = null,
      responsibility = v_mode,
      recurrence = v_recurrence,
      recurrence_until = case
        when v_recurrence = 'monthly'
          and v_existing.recurrence_until >= smartcouple_private.month_start(v_spent)
        then v_existing.recurrence_until end
    where e.id = v_id;
    delete from public.expense_payments p where p.expense_id = v_id;
    delete from public.expense_shares s where s.expense_id = v_id;
  else
    insert into public.expenses (
      id, couple_id, created_by, updated_by, title, description, category, amount_minor,
      currency, spent_on, paid_by, responsibility, recurrence, source_expense_id, source_month
    ) values (
      v_id, workspace, auth.uid(), auth.uid(), expense ->> 'title',
      coalesce(expense ->> 'description', ''), expense ->> 'category', v_total, v_currency,
      v_spent, case when cardinality(v_payers) = 1 then v_payers[1] end, v_mode, v_recurrence,
      source, source_occurrence
    );
  end if;

  insert into public.expense_payments (expense_id, couple_id, member_id, amount_minor)
  select v_id, workspace, (p.value ->> 'member_id')::uuid, (p.value ->> 'amount_minor')::integer
  from jsonb_array_elements(expense -> 'payments') as p;
  if v_shares is not null then
    insert into public.expense_shares (expense_id, couple_id, member_id, share_minor, share_bp)
    select v_id, workspace, v_seats[n], v_shares[n],
      case when v_mode = 'percent' then v_basis[n] end
    from generate_subscripts(v_seats, 1) as n;
  end if;
  return v_id;
end;
$$;

-- Saves an expense. `apply_to` selects what a recurring edit changes:
-- 'all' (the expense or whole series), 'occurrence' (one month, stored as a
-- linked one-time expense plus a skip) or 'following' (ends the series before
-- `occurrence_month` and continues with a new linked series).
create function public.save_expense(
  workspace_id uuid,
  expense jsonb,
  apply_to text default 'all',
  occurrence_month date default null
)
returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_source public.expenses;
  v_month date := smartcouple_private.month_start(occurrence_month);
begin
  perform smartcouple_private.require_member(workspace_id);
  -- Serializes writes per workspace so retries and partner edits stay consistent.
  perform 1 from public.couples c where c.id = workspace_id for update;
  if apply_to = 'all' then
    return smartcouple_private.write_expense(workspace_id, expense, null, null, null);
  elsif apply_to not in ('occurrence', 'following') or v_month is null then
    raise exception 'Invalid edit scope' using errcode = '22023';
  end if;

  select * into v_source from public.expenses e
    where e.id = (expense ->> 'source_expense_id')::uuid and e.couple_id = workspace_id
    for update;
  if not found or v_source.recurrence <> 'monthly'
     or v_month < smartcouple_private.month_start(v_source.spent_on)
     or (v_source.recurrence_until is not null and v_month > v_source.recurrence_until) then
    raise exception 'Occurrence not found' using errcode = '22023';
  end if;
  if (expense ->> 'id')::uuid = v_source.id then
    raise exception 'A new identifier is required' using errcode = '22023';
  end if;

  if apply_to = 'occurrence' then
    insert into public.expense_skips as k (expense_id, couple_id, month)
      values (v_source.id, workspace_id, v_month) on conflict do nothing;
    return smartcouple_private.write_expense(workspace_id, expense, 'none', v_source.id, v_month);
  end if;
  if v_month = smartcouple_private.month_start(v_source.spent_on) then
    raise exception 'Edit the whole series instead' using errcode = '22023';
  end if;
  update public.expenses e
    set recurrence_until = smartcouple_private.add_months(v_month, -1)
    where e.id = v_source.id;
  return smartcouple_private.write_expense(workspace_id, expense, 'monthly', v_source.id, v_month);
end;
$$;

-- Deletes an expense ('all'), one occurrence ('occurrence') or the occurrences
-- from `occurrence_month` onward ('following').
create function public.delete_expense(
  workspace_id uuid,
  expense_id uuid,
  apply_to text default 'all',
  occurrence_month date default null
)
returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_target public.expenses;
  v_month date := smartcouple_private.month_start(occurrence_month);
begin
  perform smartcouple_private.require_member(workspace_id);
  perform 1 from public.couples c where c.id = workspace_id for update;
  select * into v_target from public.expenses e
    where e.id = delete_expense.expense_id and e.couple_id = workspace_id for update;
  if not found then
    raise exception 'Expense not found' using errcode = 'P0002';
  end if;
  if apply_to = 'all'
     or (apply_to = 'following' and v_month <= smartcouple_private.month_start(v_target.spent_on)) then
    delete from public.expenses e where e.id = v_target.id;
  elsif v_target.recurrence <> 'monthly' or v_month is null
        or apply_to not in ('occurrence', 'following') then
    raise exception 'Invalid delete scope' using errcode = '22023';
  elsif apply_to = 'occurrence' then
    insert into public.expense_skips as k (expense_id, couple_id, month)
      values (v_target.id, workspace_id, v_month) on conflict do nothing;
  else
    update public.expenses e
      set recurrence_until = smartcouple_private.add_months(v_month, -1)
      where e.id = v_target.id
        and (e.recurrence_until is null or e.recurrence_until >= v_month);
  end if;
end;
$$;

-- Expense occurrences between two days: one-time expenses on their date and
-- monthly expenses on their anchor day (clamped to short months), minus skips.
create function smartcouple_private.expense_occurrences(workspace uuid, from_day date, to_day date)
returns table (expense_id uuid, occurrence_on date, occurrence_month date)
language sql stable security definer set search_path = '' as $$
  select e.id, o.day, smartcouple_private.month_start(o.day)
  from public.expenses e
  cross join lateral (
    select case when e.recurrence = 'monthly'
      then smartcouple_private.anchored_day(m, extract(day from e.spent_on)::integer)
      else e.spent_on end as day
    from generate_series(
      0,
      case when e.recurrence = 'monthly' then
        (extract(year from age(
          least(coalesce(e.recurrence_until, smartcouple_private.month_start(to_day)),
                smartcouple_private.month_start(to_day)),
          smartcouple_private.month_start(e.spent_on)
        )) * 12 + extract(month from age(
          least(coalesce(e.recurrence_until, smartcouple_private.month_start(to_day)),
                smartcouple_private.month_start(to_day)),
          smartcouple_private.month_start(e.spent_on)
        )))::integer
      else 0 end
    ) n
    cross join lateral (select smartcouple_private.add_months(
      smartcouple_private.month_start(e.spent_on), n) as m) months
  ) o
  where e.couple_id = workspace
    and e.spent_on <= to_day
    and o.day between from_day and to_day
    and not exists (
      select 1 from public.expense_skips s
      where s.expense_id = e.id and s.month = smartcouple_private.month_start(o.day)
    );
$$;

-- Occurrences with payments and shares, as JSON for the app.
create function smartcouple_private.occurrence_json(workspace uuid, from_day date, to_day date)
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object(
    'id', e.id,
    'occurrence_on', o.occurrence_on,
    'occurrence_month', o.occurrence_month,
    'title', e.title,
    'description', e.description,
    'category', e.category,
    'currency', e.currency,
    'amount_minor', e.amount_minor,
    'spent_on', e.spent_on,
    'recurrence', e.recurrence,
    'recurrence_until', e.recurrence_until,
    'responsibility', e.responsibility,
    'source_expense_id', e.source_expense_id,
    'legacy_split_minor', e.split_minor,
    'created_by', e.created_by,
    'payments', coalesce(
      (select jsonb_agg(jsonb_build_object('member_id', p.member_id, 'amount_minor', p.amount_minor)
        order by p.member_id) from public.expense_payments p where p.expense_id = e.id),
      jsonb_build_array(jsonb_build_object('member_id', e.paid_by, 'amount_minor', e.amount_minor))),
    'shares', coalesce(
      (select jsonb_agg(jsonb_build_object('member_id', s.member_id, 'share_minor', s.share_minor,
        'share_bp', s.share_bp) order by s.member_id)
        from public.expense_shares s where s.expense_id = e.id), '[]'::jsonb)
  ) order by o.occurrence_on desc, e.created_at desc, e.id), '[]'::jsonb)
  from smartcouple_private.expense_occurrences(workspace, from_day, to_day) o
  join public.expenses e on e.id = o.expense_id;
$$;

create function smartcouple_private.plan_json(plan public.household_budgets)
returns jsonb language sql immutable set search_path = '' as $$
  select case when (plan).id is null then null else jsonb_build_object(
    'id', (plan).id, 'amount_minor', (plan).amount_minor, 'recurring', (plan).recurring,
    'month', (plan).month, 'member_id', (plan).member_id, 'currency', (plan).currency) end;
$$;

-- Applicable plans and the month's expense occurrences.
create function public.finance_overview(workspace_id uuid, month date)
returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  fixed_currency text;
  first_day date := smartcouple_private.month_start(month);
  seats uuid[];
begin
  perform smartcouple_private.require_member(workspace_id);
  select c.currency into fixed_currency from public.couples c where c.id = workspace_id;
  seats := smartcouple_private.workspace_seats(workspace_id);
  return jsonb_build_object(
    'currency', fixed_currency,
    'month', first_day,
    'target', smartcouple_private.plan_json(
      smartcouple_private.plan_row(workspace_id, first_day, null, fixed_currency)),
    'allocations', coalesce((
      select jsonb_agg(jsonb_build_object(
        'member_id', s.member,
        'plan', smartcouple_private.plan_json(
          smartcouple_private.plan_row(workspace_id, first_day, s.member, fixed_currency)))
        order by s.ord)
      from unnest(seats) with ordinality as s(member, ord)), '[]'::jsonb),
    'occurrences', smartcouple_private.occurrence_json(
      workspace_id, first_day, smartcouple_private.add_months(first_day, 1) - 1)
  );
end;
$$;

create function public.finance_occurrences(workspace_id uuid, from_day date, to_day date)
returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform smartcouple_private.require_member(workspace_id);
  if from_day is null or to_day is null or to_day < from_day or to_day - from_day > 1100 then
    raise exception 'Invalid range' using errcode = '22023';
  end if;
  return smartcouple_private.occurrence_json(workspace_id, from_day, to_day);
end;
$$;

revoke execute on function
  smartcouple_private.month_start(date),
  smartcouple_private.add_months(date, integer),
  smartcouple_private.anchored_day(date, integer),
  smartcouple_private.require_member(uuid),
  smartcouple_private.workspace_seats(uuid),
  smartcouple_private.enforce_workspace_currency(),
  smartcouple_private.touch_finance_audit(),
  smartcouple_private.plan_row(uuid, date, uuid, text),
  smartcouple_private.plan_json(public.household_budgets),
  smartcouple_private.write_expense(uuid, jsonb, text, uuid, date),
  smartcouple_private.expense_occurrences(uuid, date, date),
  smartcouple_private.occurrence_json(uuid, date, date)
  from public, anon, authenticated, service_role;

revoke execute on function
  public.set_budget_plan(uuid, date, uuid, integer, boolean),
  public.save_expense(uuid, jsonb, text, date),
  public.delete_expense(uuid, uuid, text, date),
  public.finance_overview(uuid, date),
  public.finance_occurrences(uuid, date, date)
  from public, anon, authenticated, service_role;
grant execute on function
  public.set_budget_plan(uuid, date, uuid, integer, boolean),
  public.save_expense(uuid, jsonb, text, date),
  public.delete_expense(uuid, uuid, text, date),
  public.finance_overview(uuid, date),
  public.finance_occurrences(uuid, date, date)
  to authenticated;
