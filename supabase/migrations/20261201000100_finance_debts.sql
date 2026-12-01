-- Finance debts: manual balances, settlements with explicit reversals, and a
-- monthly ledger that combines manual debts with debts derived from expense
-- payments versus responsibility shares. Automatic debts are calculated from
-- their source expense occurrences and are never stored, so they cannot be
-- duplicated and follow every expense edit.

create table public.finance_debts (
  id uuid primary key default gen_random_uuid(),
  couple_id uuid not null references public.couples (id) on delete restrict,
  created_by uuid default auth.uid() references auth.users (id) on delete set null,
  created_at timestamptz not null default statement_timestamp(),
  updated_by uuid references auth.users (id) on delete set null,
  updated_at timestamptz not null default statement_timestamp(),
  request_id uuid not null,
  month date not null check (extract(day from month) = 1),
  debtor uuid references auth.users (id) on delete set null,
  creditor uuid references auth.users (id) on delete set null,
  amount_minor integer not null check (amount_minor between 1 and 999999999),
  currency text not null check (currency in ('EUR','LKR','USD','GBP','CAD','AUD','INR')),
  note text not null default '' check (char_length(note) <= 200),
  constraint finance_debts_distinct_parties check (debtor is distinct from creditor or debtor is null),
  constraint finance_debts_one_per_request unique (couple_id, request_id, debtor)
);
create index finance_debts_workspace_idx on public.finance_debts (couple_id, month desc);

-- A settlement records a reimbursement made outside the app. A reversal is a
-- separate row that cancels exactly one earlier settlement.
create table public.finance_settlements (
  id uuid primary key,
  couple_id uuid not null references public.couples (id) on delete restrict,
  created_by uuid default auth.uid() references auth.users (id) on delete set null,
  created_at timestamptz not null default statement_timestamp(),
  month date not null check (extract(day from month) = 1),
  payer uuid references auth.users (id) on delete set null,
  payee uuid references auth.users (id) on delete set null,
  amount_minor integer not null check (amount_minor between 1 and 999999999),
  currency text not null check (currency in ('EUR','LKR','USD','GBP','CAD','AUD','INR')),
  settled_on date not null,
  reverses uuid unique references public.finance_settlements (id) on delete restrict,
  constraint finance_settlements_distinct_parties check (payer is distinct from payee or payer is null)
);
create index finance_settlements_workspace_idx on public.finance_settlements (couple_id, month desc);

alter table public.finance_debts enable row level security;
alter table public.finance_settlements enable row level security;
revoke all on public.finance_debts, public.finance_settlements
  from public, anon, authenticated, service_role;
grant select on public.finance_debts, public.finance_settlements to authenticated;
grant update (month, amount_minor, note), delete on public.finance_debts to authenticated;

create policy finance_debts_read on public.finance_debts
  for select to authenticated using (smartcouple_private.is_couple_member(couple_id));
create policy finance_debts_edit on public.finance_debts
  for update to authenticated using (smartcouple_private.is_couple_member(couple_id))
  with check (smartcouple_private.is_couple_member(couple_id));
create policy finance_debts_remove on public.finance_debts
  for delete to authenticated using (smartcouple_private.is_couple_member(couple_id));
create policy finance_settlements_read on public.finance_settlements
  for select to authenticated using (smartcouple_private.is_couple_member(couple_id));

create trigger audit_finance_debts before update on public.finance_debts
  for each row execute function smartcouple_private.touch_finance_audit();
create trigger enforce_finance_debts_currency before insert or update of currency on public.finance_debts
  for each row execute function smartcouple_private.enforce_workspace_currency();
create trigger enforce_finance_settlements_currency before insert on public.finance_settlements
  for each row execute function smartcouple_private.enforce_workspace_currency();
create trigger broadcast_finance_debts after insert or update or delete on public.finance_debts
  for each row execute function smartcouple_private.household_updates();
create trigger broadcast_finance_settlements after insert or update or delete on public.finance_settlements
  for each row execute function smartcouple_private.household_updates();

-- Individual preference for the Debts introduction card.
alter table public.profiles
  add column finance_debts_intro_hidden boolean not null default false;
grant update (finance_debts_intro_hidden) on public.profiles to authenticated;

-- Monthly ledger between the owner seat (first) and the partner seat (second).
-- first_owes / second_owes: manual plus automatic debt in each direction.
-- first_paid / second_paid: active (unreversed) settlements paid by each seat.
create function smartcouple_private.debt_ledger(workspace uuid)
returns table (
  month date,
  manual_first bigint, manual_second bigint,
  auto_first bigint, auto_second bigint,
  first_paid bigint, second_paid bigint
)
language plpgsql stable security definer set search_path = '' as $$
declare
  v_seats uuid[] := smartcouple_private.workspace_seats(workspace);
  v_currency text;
  v_from date;
  v_to date;
begin
  if cardinality(v_seats) < 2 then
    return;
  end if;
  select c.currency into v_currency from public.couples c where c.id = workspace;
  select min(e.spent_on) into v_from from public.expenses e
    where e.couple_id = workspace and e.responsibility <> 'none';
  select greatest(
      smartcouple_private.add_months(smartcouple_private.month_start(current_date), 1) - 1,
      max(e.spent_on))
    into v_to from public.expenses e
    where e.couple_id = workspace and e.responsibility <> 'none' and e.recurrence = 'none';

  return query
  with occurrences as (
    select o.occurrence_month, e.id
    from smartcouple_private.expense_occurrences(
      workspace, coalesce(v_from, current_date), coalesce(v_to, current_date)) o
    join public.expenses e on e.id = o.expense_id
    where e.responsibility <> 'none' and e.currency = v_currency
  ),
  automatic as (
    -- Positive balance: the first seat paid more than its share, so the second owes it.
    select o.occurrence_month as month,
      coalesce((select sum(p.amount_minor) from public.expense_payments p
        where p.expense_id = o.id and p.member_id = v_seats[1]), 0)
      - coalesce((select sum(s.share_minor) from public.expense_shares s
        where s.expense_id = o.id and s.member_id = v_seats[1]), 0) as balance
    from occurrences o
  ),
  entries as (
    select a.month, 0::bigint as mf, 0::bigint as ms,
      greatest(-a.balance, 0)::bigint as af, greatest(a.balance, 0)::bigint as asec,
      0::bigint as pf, 0::bigint as ps
    from automatic a
    union all
    select d.month,
      case when d.debtor = v_seats[1] and d.creditor = v_seats[2] then d.amount_minor else 0 end,
      case when d.debtor = v_seats[2] and d.creditor = v_seats[1] then d.amount_minor else 0 end,
      0, 0, 0, 0
    from public.finance_debts d
    where d.couple_id = workspace and d.currency = v_currency
    union all
    select t.month, 0, 0, 0, 0,
      case when t.payer = v_seats[1] and t.payee = v_seats[2] then t.amount_minor else 0 end,
      case when t.payer = v_seats[2] and t.payee = v_seats[1] then t.amount_minor else 0 end
    from public.finance_settlements t
    where t.couple_id = workspace and t.currency = v_currency and t.reverses is null
      and not exists (select 1 from public.finance_settlements r where r.reverses = t.id)
  )
  select x.month, sum(x.mf)::bigint, sum(x.ms)::bigint, sum(x.af)::bigint, sum(x.asec)::bigint,
    sum(x.pf)::bigint, sum(x.ps)::bigint
  from entries x
  group by x.month
  having sum(x.mf) + sum(x.ms) + sum(x.af) + sum(x.asec) + sum(x.pf) + sum(x.ps) > 0
  order by x.month desc;
end;
$$;

-- Ledger, manual entries and settlement history as JSON for the app.
create function public.finance_debt_ledger(workspace_id uuid)
returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_seats uuid[];
begin
  perform smartcouple_private.require_member(workspace_id);
  v_seats := smartcouple_private.workspace_seats(workspace_id);
  return jsonb_build_object(
    'currency', (select c.currency from public.couples c where c.id = workspace_id),
    'first', v_seats[1],
    'second', v_seats[2],
    'months', coalesce((
      select jsonb_agg(jsonb_build_object(
        'month', l.month,
        'manual_first', l.manual_first, 'manual_second', l.manual_second,
        'auto_first', l.auto_first, 'auto_second', l.auto_second,
        'first_paid', l.first_paid, 'second_paid', l.second_paid) order by l.month desc)
      from smartcouple_private.debt_ledger(workspace_id) l), '[]'::jsonb),
    'debts', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', d.id, 'month', d.month, 'debtor', d.debtor, 'creditor', d.creditor,
        'amount_minor', d.amount_minor, 'currency', d.currency, 'note', d.note,
        'created_by', d.created_by, 'created_at', d.created_at)
        order by d.month desc, d.created_at desc)
      from public.finance_debts d where d.couple_id = workspace_id), '[]'::jsonb),
    'settlements', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', t.id, 'month', t.month, 'payer', t.payer, 'payee', t.payee,
        'amount_minor', t.amount_minor, 'currency', t.currency, 'settled_on', t.settled_on,
        'reverses', t.reverses, 'created_by', t.created_by, 'created_at', t.created_at,
        'reversed', exists (select 1 from public.finance_settlements r where r.reverses = t.id))
        order by t.month desc, t.created_at desc)
      from public.finance_settlements t where t.couple_id = workspace_id), '[]'::jsonb)
  );
end;
$$;

-- Adds a manual balance for a month: what the first seat owes the second and
-- what the second owes the first. Retrying the same request is harmless.
create function public.add_debt_balance(
  workspace_id uuid,
  request_id uuid,
  month date,
  first_owes integer,
  second_owes integer
)
returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_seats uuid[];
  v_currency text;
  v_month date := smartcouple_private.month_start(add_debt_balance.month);
begin
  perform smartcouple_private.require_member(workspace_id);
  select c.currency into v_currency from public.couples c where c.id = workspace_id for update;
  v_seats := smartcouple_private.workspace_seats(workspace_id);
  if cardinality(v_seats) < 2 then
    raise exception 'Two members are required' using errcode = '22023';
  end if;
  if request_id is null or v_month is null
     or coalesce(first_owes, -1) < 0 or coalesce(second_owes, -1) < 0
     or first_owes > 999999999 or second_owes > 999999999
     or first_owes + second_owes = 0 then
    raise exception 'Invalid balance' using errcode = '22023';
  end if;
  insert into public.finance_debts as d
    (couple_id, created_by, request_id, month, debtor, creditor, amount_minor, currency)
  select workspace_id, auth.uid(), add_debt_balance.request_id, v_month, x.debtor, x.creditor,
    x.amount, v_currency
  from (values (v_seats[1], v_seats[2], first_owes), (v_seats[2], v_seats[1], second_owes))
    as x (debtor, creditor, amount)
  where x.amount > 0
  on conflict on constraint finance_debts_one_per_request do nothing;
end;
$$;

-- Outstanding amount the payer owes the payee for a month (0 when none).
create function smartcouple_private.outstanding(workspace uuid, target_month date, payer uuid)
returns bigint language sql stable security definer set search_path = '' as $$
  select greatest(0, coalesce((
    select case when payer = s[1]
      then (l.manual_first + l.auto_first) - (l.manual_second + l.auto_second)
           - l.first_paid + l.second_paid
      else (l.manual_second + l.auto_second) - (l.manual_first + l.auto_first)
           - l.second_paid + l.first_paid end
    from smartcouple_private.debt_ledger(workspace) l,
      (select smartcouple_private.workspace_seats(workspace) as s) seats
    where l.month = target_month), 0));
$$;

-- Records a full or partial settlement against the month's outstanding net
-- balance. The workspace row lock serializes competing settlements, and the
-- client-generated identifier makes a retry return without a second record.
create function public.record_settlement(
  workspace_id uuid,
  settlement_id uuid,
  month date,
  payer uuid,
  amount integer,
  settled_on date
)
returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_seats uuid[];
  v_currency text;
  v_month date := smartcouple_private.month_start(record_settlement.month);
  v_payee uuid;
  v_existing public.finance_settlements;
begin
  perform smartcouple_private.require_member(workspace_id);
  select c.currency into v_currency from public.couples c where c.id = workspace_id for update;
  select * into v_existing from public.finance_settlements t where t.id = settlement_id;
  if found then
    if v_existing.couple_id <> workspace_id or v_existing.month <> v_month
       or v_existing.payer is distinct from record_settlement.payer
       or v_existing.amount_minor <> amount then
      raise exception 'Settlement identifier already used' using errcode = '23505';
    end if;
    return;
  end if;
  v_seats := smartcouple_private.workspace_seats(workspace_id);
  if cardinality(v_seats) < 2 or not (record_settlement.payer = any (v_seats)) then
    raise exception 'Selected account is not a member' using errcode = '23514';
  end if;
  if settlement_id is null or v_month is null or settled_on is null
     or amount is null or amount < 1 then
    raise exception 'Invalid settlement' using errcode = '22023';
  end if;
  if amount > smartcouple_private.outstanding(workspace_id, v_month, record_settlement.payer) then
    raise exception 'Settlement exceeds the outstanding balance' using errcode = '23514';
  end if;
  v_payee := case when record_settlement.payer = v_seats[1] then v_seats[2] else v_seats[1] end;
  insert into public.finance_settlements
    (id, couple_id, created_by, month, payer, payee, amount_minor, currency, settled_on)
  values (settlement_id, workspace_id, auth.uid(), v_month, record_settlement.payer, v_payee,
    amount, v_currency, settled_on);
end;
$$;

-- Cancels one settlement with an explicit reversal record.
create function public.reverse_settlement(
  workspace_id uuid,
  settlement_id uuid,
  reversal_id uuid
)
returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_original public.finance_settlements;
begin
  perform smartcouple_private.require_member(workspace_id);
  perform 1 from public.couples c where c.id = workspace_id for update;
  if exists (select 1 from public.finance_settlements t
             where t.id = reversal_id and t.reverses = settlement_id) then
    return;
  end if;
  select * into v_original from public.finance_settlements t
    where t.id = settlement_id and t.couple_id = workspace_id;
  if not found or v_original.reverses is not null or reversal_id is null then
    raise exception 'Settlement not found' using errcode = 'P0002';
  end if;
  if exists (select 1 from public.finance_settlements t where t.reverses = settlement_id) then
    raise exception 'Settlement already reversed' using errcode = '23505';
  end if;
  insert into public.finance_settlements
    (id, couple_id, created_by, month, payer, payee, amount_minor, currency, settled_on, reverses)
  values (reversal_id, workspace_id, auth.uid(), v_original.month, v_original.payer,
    v_original.payee, v_original.amount_minor, v_original.currency, current_date, v_original.id);
end;
$$;

revoke execute on function
  smartcouple_private.debt_ledger(uuid),
  smartcouple_private.outstanding(uuid, date, uuid)
  from public, anon, authenticated, service_role;
revoke execute on function
  public.finance_debt_ledger(uuid),
  public.add_debt_balance(uuid, uuid, date, integer, integer),
  public.record_settlement(uuid, uuid, date, uuid, integer, date),
  public.reverse_settlement(uuid, uuid, uuid)
  from public, anon, authenticated, service_role;
grant execute on function
  public.finance_debt_ledger(uuid),
  public.add_debt_balance(uuid, uuid, date, integer, integer),
  public.record_settlement(uuid, uuid, date, uuid, integer, date),
  public.reverse_settlement(uuid, uuid, uuid)
  to authenticated;
