-- Finance foundation, debts and membership events. Use a disposable Supabase
-- stack with every migration applied. All fixtures are rolled back.
begin;

insert into auth.users (id, email, email_confirmed_at, raw_user_meta_data) values
  ('71200000-0000-4000-8000-00000000000a', 'finance-owner@example.invalid', now(), '{"display_name":"Alex"}'),
  ('71200000-0000-4000-8000-00000000000b', 'finance-partner@example.invalid', now(), '{"display_name":"Sam"}'),
  ('71200000-0000-4000-8000-00000000000c', 'finance-outsider@example.invalid', now(), '{}'),
  ('71200000-0000-4000-8000-00000000000d', 'finance-unverified@example.invalid', null, '{}');
select smartcouple_private.backfill_profiles();

set local role authenticated;
set local request.jwt.claim.sub = '71200000-0000-4000-8000-00000000000a';
select set_config('fin.ws', public.create_couple('Finance home', 'EUR')::text, true);
reset role;
insert into public.couple_members (couple_id, user_id, role)
  values (current_setting('fin.ws')::uuid, '71200000-0000-4000-8000-00000000000b', 'partner');

-- Pure date helpers (private; checked as the database owner).
do $$
begin
  assert smartcouple_private.anchored_day('2027-02-01', 31) = '2027-02-28';
  assert smartcouple_private.anchored_day('2028-02-01', 31) = '2028-02-29';
  assert smartcouple_private.anchored_day('2026-04-01', 31) = '2026-04-30';
  assert smartcouple_private.anchored_day('2026-05-01', 31) = '2026-05-31';
  assert smartcouple_private.add_months('2026-12-01', 1) = '2027-01-01';
  assert smartcouple_private.month_start('2026-02-17') = '2026-02-01';
end;
$$;

-- Test-only accessor for the private outstanding-balance calculation.
create function pg_temp.outstanding(ws uuid, month date, payer uuid)
returns bigint language sql security definer set search_path = '' as $$
  select smartcouple_private.outstanding(ws, month, payer);
$$;
set local role authenticated;

-- Currency: fixed at creation; new rows use it; stored currencies never change.
do $$
declare ws uuid := current_setting('fin.ws')::uuid;
begin
  begin
    perform public.update_couple_settings(ws, 'Finance home', 'USD');
    raise exception 'Workspace currency could change';
  exception when invalid_parameter_value then null;
  end;
  perform public.update_couple_settings(ws, 'Finance home renamed', 'EUR');
  assert (select currency = 'EUR' and name = 'Finance home renamed' from public.couples where id = ws);
  begin
    insert into public.expenses (couple_id, title, category, amount_minor, currency, paid_by)
      values (ws, 'Wrong currency', 'Other', 100, 'USD', auth.uid());
    raise exception 'Foreign currency expense was accepted';
  exception when check_violation then null;
  end;
  insert into public.expenses (couple_id, title, category, amount_minor, currency, paid_by, spent_on)
    values (ws, 'Legacy direct', 'Other', 1500, 'EUR', auth.uid(), '2026-03-10');
  begin
    update public.expenses set currency = 'USD' where couple_id = ws;
    raise exception 'Stored currency could change';
  exception when check_violation then null;
  end;
end;
$$;

-- Budget plans: household target and allocations, recurring defaults and history.
do $$
declare
  ws uuid := current_setting('fin.ws')::uuid;
  a uuid := '71200000-0000-4000-8000-00000000000a';
  b uuid := '71200000-0000-4000-8000-00000000000b';
  o jsonb;
begin
  perform public.set_budget_plan(ws, '2026-03-01', null, 580000, true);
  perform public.set_budget_plan(ws, '2026-03-15', a, 300000, true);
  perform public.set_budget_plan(ws, '2026-03-01', b, 280000, true);
  -- Upsert: same month updates the row instead of duplicating it.
  perform public.set_budget_plan(ws, '2026-03-01', b, 280000, true);
  assert (select count(*) from public.household_budgets where couple_id = ws) = 3;
  -- Raising the target from June does not change the allocations or March.
  perform public.set_budget_plan(ws, '2026-06-01', null, 600000, true);
  -- A one-month override applies to that month only.
  perform public.set_budget_plan(ws, '2026-08-01', null, 0, false);

  o := public.finance_overview(ws, '2026-05-01');
  assert (o -> 'target' ->> 'amount_minor')::int = 580000;
  assert (o -> 'allocations' -> 0 ->> 'member_id')::uuid = a;
  assert (o -> 'allocations' -> 0 -> 'plan' ->> 'amount_minor')::int = 300000;
  assert (o -> 'allocations' -> 1 -> 'plan' ->> 'amount_minor')::int = 280000;
  assert (public.finance_overview(ws, '2026-07-01') -> 'target' ->> 'amount_minor')::int = 600000;
  assert (public.finance_overview(ws, '2026-03-01') -> 'target' ->> 'amount_minor')::int = 580000;
  assert (public.finance_overview(ws, '2026-08-01') -> 'target' ->> 'amount_minor')::int = 0;
  assert (public.finance_overview(ws, '2026-09-01') -> 'target' ->> 'amount_minor')::int = 600000;
  assert (public.finance_overview(ws, '2027-01-01') -> 'allocations' -> 0 -> 'plan' ->> 'amount_minor')::int = 300000;
  assert public.finance_overview(ws, '2026-02-01') -> 'target' = 'null'::jsonb;
  begin
    perform public.set_budget_plan(ws, '2026-03-01', null, -1, true);
    raise exception 'Negative budget was accepted';
  exception when invalid_parameter_value then null;
  end;
  begin
    perform public.set_budget_plan(ws, '2026-03-01', '71200000-0000-4000-8000-00000000000c', 1, true);
    raise exception 'Outsider allocation was accepted';
  exception when check_violation then null;
  end;
end;
$$;

-- Expenses: shared payments, responsibility splits, recurrence and exceptions.
do $$
declare
  ws uuid := current_setting('fin.ws')::uuid;
  a uuid := '71200000-0000-4000-8000-00000000000a';
  b uuid := '71200000-0000-4000-8000-00000000000b';
  shared uuid := '71200000-0000-4000-8000-0000000000e1';
  rent uuid := '71200000-0000-4000-8000-0000000000e2';
  o jsonb;
begin
  -- Partner A pays 60, partner B pays 40, equal responsibility: one transaction of 100.
  perform public.save_expense(ws, jsonb_build_object(
    'id', shared, 'title', 'Dinner', 'category', 'Leisure', 'spent_on', '2026-04-10',
    'recurrence', 'none', 'responsibility', 'equal',
    'payments', jsonb_build_array(
      jsonb_build_object('member_id', a, 'amount_minor', 6000),
      jsonb_build_object('member_id', b, 'amount_minor', 4000))));
  -- A retry with the same identifier updates instead of duplicating.
  perform public.save_expense(ws, jsonb_build_object(
    'id', shared, 'title', 'Dinner', 'category', 'Leisure', 'spent_on', '2026-04-10',
    'recurrence', 'none', 'responsibility', 'equal',
    'payments', jsonb_build_array(
      jsonb_build_object('member_id', a, 'amount_minor', 6000),
      jsonb_build_object('member_id', b, 'amount_minor', 4000))));
  assert (select amount_minor from public.expenses where id = shared) = 10000;
  assert (select count(*) from public.expenses where id = shared) = 1;
  assert (select paid_by is null from public.expenses where id = shared);
  assert (select count(*) from public.expense_payments where expense_id = shared) = 2;
  assert (select sum(share_minor) from public.expense_shares where expense_id = shared) = 10000;

  -- Monthly rent from 31 January 2026, paid by A, A fully responsible.
  perform public.save_expense(ws, jsonb_build_object(
    'id', rent, 'title', 'Rent', 'category', 'Rent', 'spent_on', '2026-01-31',
    'recurrence', 'monthly', 'responsibility', 'full', 'responsible_member', a,
    'payments', jsonb_build_array(jsonb_build_object('member_id', a, 'amount_minor', 120000))));
  o := public.finance_occurrences(ws, '2026-01-01', '2027-12-31');
  assert (select count(*) from jsonb_array_elements(o) x where (x ->> 'id')::uuid = rent) = 24;
  assert exists (select 1 from jsonb_array_elements(o) x
    where (x ->> 'id')::uuid = rent and x ->> 'occurrence_on' = '2026-02-28');
  assert exists (select 1 from jsonb_array_elements(o) x
    where (x ->> 'id')::uuid = rent and x ->> 'occurrence_on' = '2027-01-31');
  assert exists (select 1 from jsonb_array_elements(o) x
    where (x ->> 'id')::uuid = rent and x ->> 'occurrence_on' = '2026-04-30');
  -- Leap year: February 2028 keeps the 29th.
  assert exists (select 1 from jsonb_array_elements(public.finance_occurrences(ws, '2028-02-01', '2028-02-29')) x
    where (x ->> 'id')::uuid = rent and x ->> 'occurrence_on' = '2028-02-29');

  -- Delete one occurrence, edit one occurrence, change following occurrences.
  perform public.delete_expense(ws, rent, 'occurrence', '2026-05-01');
  perform public.save_expense(ws, jsonb_build_object(
    'id', '71200000-0000-4000-8000-0000000000e3', 'source_expense_id', rent,
    'title', 'Rent (June)', 'category', 'Rent', 'spent_on', '2026-06-30',
    'responsibility', 'full', 'responsible_member', a,
    'payments', jsonb_build_array(jsonb_build_object('member_id', a, 'amount_minor', 125000))),
    'occurrence', '2026-06-01');
  perform public.save_expense(ws, jsonb_build_object(
    'id', '71200000-0000-4000-8000-0000000000e4', 'source_expense_id', rent,
    'title', 'Rent', 'category', 'Rent', 'spent_on', '2026-09-30',
    'responsibility', 'equal',
    'payments', jsonb_build_array(jsonb_build_object('member_id', a, 'amount_minor', 130000))),
    'following', '2026-09-01');
  o := public.finance_occurrences(ws, '2026-05-01', '2026-10-31');
  assert not exists (select 1 from jsonb_array_elements(o) x where x ->> 'occurrence_month' = '2026-05-01'
    and x ->> 'title' like 'Rent%');
  assert (select (x ->> 'amount_minor')::int from jsonb_array_elements(o) x
    where x ->> 'occurrence_month' = '2026-06-01' and x ->> 'title' like 'Rent%') = 125000;
  assert (select count(*) from jsonb_array_elements(o) x
    where x ->> 'occurrence_month' = '2026-06-01' and x ->> 'title' like 'Rent%') = 1;
  assert (select (x ->> 'amount_minor')::int from jsonb_array_elements(o) x
    where x ->> 'occurrence_month' = '2026-08-01' and x ->> 'title' = 'Rent') = 120000;
  assert (select (x ->> 'amount_minor')::int from jsonb_array_elements(o) x
    where x ->> 'occurrence_month' = '2026-10-01' and x ->> 'title' = 'Rent') = 130000;
  assert (select recurrence_until from public.expenses where id = rent) = '2026-08-01';

  -- Percentage and amount splits with deterministic rounding.
  perform public.save_expense(ws, jsonb_build_object(
    'id', '71200000-0000-4000-8000-0000000000e5', 'title', 'Odd', 'category', 'Other',
    'spent_on', '2026-04-11', 'responsibility', 'percent',
    'shares', jsonb_build_array(jsonb_build_object('member_id', a, 'share_bp', 3333),
      jsonb_build_object('member_id', b, 'share_bp', 6667)),
    'payments', jsonb_build_array(jsonb_build_object('member_id', b, 'amount_minor', 1001))));
  assert (select array_agg(share_minor order by member_id) from public.expense_shares
    where expense_id = '71200000-0000-4000-8000-0000000000e5') = array[334, 667];
  begin
    perform public.save_expense(ws, jsonb_build_object(
      'id', gen_random_uuid(), 'title', 'Bad', 'category', 'Other', 'spent_on', '2026-04-11',
      'responsibility', 'percent',
      'shares', jsonb_build_array(jsonb_build_object('member_id', a, 'share_bp', 5000)),
      'payments', jsonb_build_array(jsonb_build_object('member_id', b, 'amount_minor', 100))));
    raise exception 'Percentages not totalling 100 were accepted';
  exception when invalid_parameter_value then null;
  end;
  begin
    perform public.save_expense(ws, jsonb_build_object(
      'id', gen_random_uuid(), 'title', 'Bad', 'category', 'Other', 'spent_on', '2026-04-11',
      'responsibility', 'amount',
      'shares', jsonb_build_array(jsonb_build_object('member_id', a, 'share_minor', 30)),
      'payments', jsonb_build_array(jsonb_build_object('member_id', b, 'amount_minor', 100))));
    raise exception 'Shares not equal to the total were accepted';
  exception when invalid_parameter_value then null;
  end;
  begin
    perform public.save_expense(ws, jsonb_build_object(
      'id', gen_random_uuid(), 'title', 'Bad', 'category', 'Other', 'spent_on', '2026-04-11',
      'payments', jsonb_build_array(jsonb_build_object('member_id', a, 'amount_minor', -5))));
    raise exception 'Negative payment was accepted';
  exception when invalid_parameter_value then null;
  end;
  begin
    perform public.save_expense(ws, jsonb_build_object(
      'id', gen_random_uuid(), 'title', 'Bad', 'category', 'Other', 'spent_on', '2026-04-11',
      'payments', jsonb_build_array(jsonb_build_object(
        'member_id', '71200000-0000-4000-8000-00000000000c', 'amount_minor', 5))));
    raise exception 'Outsider payment was accepted';
  exception when check_violation then null;
  end;
  begin
    update public.expenses set created_by = null where id = shared;
    raise exception 'Expense audit field was writable';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.expense_payments (expense_id, couple_id, member_id, amount_minor)
      values (shared, ws, a, 1);
    raise exception 'Direct payment write was allowed';
  exception when insufficient_privilege then null;
  end;
end;
$$;

-- Persistent custom categories are shared and unique per workspace.
do $$
declare ws uuid := current_setting('fin.ws')::uuid;
begin
  insert into public.expense_categories (couple_id, name) values (ws, 'Health');
  begin
    insert into public.expense_categories (couple_id, name) values (ws, 'health');
    raise exception 'Duplicate category was accepted';
  exception when unique_violation then null;
  end;
  begin
    insert into public.expense_categories (couple_id, name) values (ws, ' Padded');
    raise exception 'Invalid category name was accepted';
  exception when check_violation then null;
  end;
end;
$$;

-- Debts: automatic and manual, net balance, settlements and reversals.
do $$
declare
  ws uuid := current_setting('fin.ws')::uuid;
  a uuid := '71200000-0000-4000-8000-00000000000a';
  b uuid := '71200000-0000-4000-8000-00000000000b';
  req uuid := '71200000-0000-4000-8000-0000000000d1';
  l jsonb;
  april jsonb;
begin
  -- April automatic debts: Dinner (A paid 60, equal) -> B owes A 10;
  -- Odd (B paid 10.01, A responsible 3.34) -> A owes B 3.34.
  l := public.finance_debt_ledger(ws);
  assert (l ->> 'first')::uuid = a and (l ->> 'second')::uuid = b;
  select m into april from jsonb_array_elements(l -> 'months') m where m ->> 'month' = '2026-04-01';
  assert (april ->> 'auto_second')::int = 1000;
  assert (april ->> 'auto_first')::int = 334;
  -- Recurring rent from October is split equally while A pays: B owes A 650 a month.
  assert (select (m ->> 'auto_second')::int from jsonb_array_elements(l -> 'months') m
    where m ->> 'month' = '2026-10-01') = 65000;
  -- Fully assigned rent does not create debt.
  assert not exists (select 1 from jsonb_array_elements(l -> 'months') m
    where m ->> 'month' = '2026-02-01');

  -- Manual balance: A owes B 60, B owes A 20 in March; a retry adds nothing.
  perform public.add_debt_balance(ws, req, '2026-03-01', 6000, 2000);
  perform public.add_debt_balance(ws, req, '2026-03-01', 6000, 2000);
  assert (select count(*) from public.finance_debts where couple_id = ws) = 2;
  begin
    perform public.add_debt_balance(ws, gen_random_uuid(), '2026-03-01', 0, 0);
    raise exception 'Empty balance was accepted';
  exception when invalid_parameter_value then null;
  end;
  -- Net: A pays B 40. B cannot pay; A cannot overpay.
  begin
    perform public.record_settlement(ws, gen_random_uuid(), '2026-03-01', b, 100, current_date);
    raise exception 'Settlement in the wrong direction was accepted';
  exception when check_violation then null;
  end;
  begin
    perform public.record_settlement(ws, gen_random_uuid(), '2026-03-01', a, 4001, current_date);
    raise exception 'Overpayment was accepted';
  exception when check_violation then null;
  end;
  begin
    perform public.record_settlement(ws, gen_random_uuid(), '2026-03-01', a, 0, current_date);
    raise exception 'Zero settlement was accepted';
  exception when invalid_parameter_value then null;
  end;
  -- Partial then full settlement; a retried request is not recorded twice.
  perform public.record_settlement(ws, '71200000-0000-4000-8000-0000000000f1', '2026-03-01', a, 1500, '2026-03-20');
  perform public.record_settlement(ws, '71200000-0000-4000-8000-0000000000f1', '2026-03-01', a, 1500, '2026-03-20');
  assert pg_temp.outstanding(ws, '2026-03-01', a) = 2500;
  perform public.record_settlement(ws, '71200000-0000-4000-8000-0000000000f2', '2026-03-01', a, 2500, '2026-03-25');
  assert pg_temp.outstanding(ws, '2026-03-01', a) = 0;
  begin
    perform public.record_settlement(ws, gen_random_uuid(), '2026-03-01', a, 1, current_date);
    raise exception 'Payment after full settlement was accepted';
  exception when check_violation then null;
  end;
  -- Original amounts stay visible after settlement.
  select m into april from jsonb_array_elements(public.finance_debt_ledger(ws) -> 'months') m
    where m ->> 'month' = '2026-03-01';
  assert (april ->> 'manual_first')::int = 6000 and (april ->> 'manual_second')::int = 2000;
  assert (april ->> 'first_paid')::int = 4000;
  -- Reversal reopens the balance and cannot be repeated.
  perform public.reverse_settlement(ws, '71200000-0000-4000-8000-0000000000f2', '71200000-0000-4000-8000-0000000000f3');
  perform public.reverse_settlement(ws, '71200000-0000-4000-8000-0000000000f2', '71200000-0000-4000-8000-0000000000f3');
  assert pg_temp.outstanding(ws, '2026-03-01', a) = 2500;
  begin
    perform public.reverse_settlement(ws, '71200000-0000-4000-8000-0000000000f2', gen_random_uuid());
    raise exception 'Double reversal was accepted';
  exception when unique_violation then null;
  end;
  assert (select count(*) from public.finance_settlements where couple_id = ws) = 3;
  begin
    insert into public.finance_settlements (id, couple_id, month, payer, payee, amount_minor, currency, settled_on)
      values (gen_random_uuid(), ws, '2026-03-01', a, b, 1, 'EUR', current_date);
    raise exception 'Direct settlement write was allowed';
  exception when insufficient_privilege then null;
  end;
  -- Correcting a manual debt keeps settlement history; the excess shows as a credit.
  update public.finance_debts set amount_minor = 1000
    where couple_id = ws and debtor = a and month = '2026-03-01';
  assert pg_temp.outstanding(ws, '2026-03-01', a) = 0;
  assert pg_temp.outstanding(ws, '2026-03-01', b) = 2500;
  assert (select count(*) from public.finance_settlements where couple_id = ws) = 3;

  update public.profiles set finance_debts_intro_hidden = true where id = a;
  assert (select finance_debts_intro_hidden from public.profiles where id = a);
end;
$$;

-- Outsider: no reads, no writes, no RPC access.
set local request.jwt.claim.sub = '71200000-0000-4000-8000-00000000000c';
do $$
declare ws uuid := current_setting('fin.ws')::uuid;
begin
  assert not exists (select from public.expense_payments where couple_id = ws);
  assert not exists (select from public.finance_debts where couple_id = ws);
  assert not exists (select from public.finance_settlements where couple_id = ws);
  assert not exists (select from public.expense_categories where couple_id = ws);
  update public.finance_debts set amount_minor = 1 where couple_id = ws;
  assert not found;
  begin
    perform public.finance_overview(ws, '2026-04-01');
    raise exception 'Outsider read the finance overview';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.finance_debt_ledger(ws);
    raise exception 'Outsider read the ledger';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.record_settlement(ws, gen_random_uuid(), '2026-03-01',
      '71200000-0000-4000-8000-00000000000a', 1, current_date);
    raise exception 'Outsider recorded a settlement';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.set_budget_plan(ws, '2026-03-01', null, 1, true);
    raise exception 'Outsider changed the budget';
  exception when insufficient_privilege then null;
  end;
end;
$$;

-- Unverified account: denied.
set local request.jwt.claim.sub = '71200000-0000-4000-8000-00000000000d';
do $$
begin
  begin
    perform public.finance_overview(current_setting('fin.ws')::uuid, '2026-04-01');
    raise exception 'Unverified account read the finance overview';
  exception when insufficient_privilege then null;
  end;
end;
$$;

-- Anonymous: denied.
set local role anon;
do $$
begin
  begin
    perform 1 from public.finance_debts;
    raise exception 'Anonymous debt access was granted';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.finance_overview(current_setting('fin.ws')::uuid, '2026-04-01');
    raise exception 'Anonymous RPC access was granted';
  exception when insufficient_privilege then null;
  end;
end;
$$;

-- Departure keeps shared history: the partner leaves, records remain.
reset role;
delete from public.couple_members
  where couple_id = current_setting('fin.ws')::uuid and user_id = '71200000-0000-4000-8000-00000000000b';
do $$
declare ws uuid := current_setting('fin.ws')::uuid;
begin
  assert (select count(*) from public.expense_payments where couple_id = ws
    and member_id = '71200000-0000-4000-8000-00000000000b') >= 1;
  assert (select count(*) from public.finance_settlements where couple_id = ws) = 3;
  assert exists (select 1 from realtime.messages where topic = 'household:' || ws and event = 'membership');
  -- Private Broadcast events for finance writes and workspace changes.
  assert exists (select 1 from realtime.messages where topic = 'household:' || ws and event = 'expenses');
  assert exists (select 1 from realtime.messages where topic = 'household:' || ws and event = 'expense_skips');
  assert exists (select 1 from realtime.messages where topic = 'household:' || ws and event = 'household_budgets');
  assert exists (select 1 from realtime.messages where topic = 'household:' || ws and event = 'finance_debts');
  assert exists (select 1 from realtime.messages where topic = 'household:' || ws and event = 'finance_settlements');
  assert exists (select 1 from realtime.messages where topic = 'household:' || ws and event = 'expense_categories');
  assert exists (select 1 from realtime.messages where topic = 'household:' || ws and event = 'workspace');
  assert (select bool_and(private) from realtime.messages where topic = 'household:' || ws);
end;
$$;

rollback;
