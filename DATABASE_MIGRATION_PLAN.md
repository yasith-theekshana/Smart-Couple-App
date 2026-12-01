# Finance migration plan

The existing `expenses` and `household_budgets` tables store exact integer minor units with an explicit currency. Budgets are unique by workspace, month and currency. The owner settings RPC currently accepts currency changes. Production catalog and currency inventory remain pending.

Run this aggregate inspection using an authorized production read-only database session. It reports currency combinations and counts without listing individual users or transaction values.

```sql
begin read only;
select version from supabase_migrations.schema_migrations order by version;
select 'expenses' as source, c.currency as workspace_currency,
       e.currency as record_currency, count(*) as records
from public.expenses e join public.couples c on c.id = e.couple_id
group by c.currency, e.currency
union all
select 'household_budgets', c.currency, b.currency, count(*)
from public.household_budgets b join public.couples c on c.id = b.couple_id
group by c.currency, b.currency
order by 1, 2, 3;
rollback;
```

Use forward-only migrations. Preserve existing IDs, dates, amounts and currency codes. Keep historical currency rows available as originally recorded. Apply workspace currency validation to new financial entries and preserve the currency on legacy edits. Any conflict that requires rewriting historical data needs explicit approval.

Validate each migration on a disposable stack with SQL, REST, private Realtime and concurrent partner tests. Before production rollout, obtain approval for the reviewed migration and verification results, capture a recoverable backup, and confirm the deployed migration list. Use additive corrective migrations for schema recovery and reserve backup restoration for an approved recovery operation.

## Finance migrations prepared on 1 December 2026 (local, not deployed)

| Version | Purpose |
| --- | --- |
| `20261201000000_finance_foundation.sql` | Fixed workspace currency (`update_couple_settings` rejects changes, plus a currency trigger). Budget plans in `household_budgets` (scope, member, recurring, zero allowed). Expense responsibility and monthly recurrence columns. `expense_payments`, `expense_shares`, `expense_skips` and `expense_categories`. RPCs `set_budget_plan`, `save_expense`, `delete_expense`, `finance_overview` and `finance_occurrences`. |
| `20261201000100_finance_debts.sql` | `finance_debts`, `finance_settlements` (reversals), `profiles.finance_debts_intro_hidden`. RPCs `finance_debt_ledger`, `add_debt_balance`, `record_settlement` and `reverse_settlement`. |
| `20261201000200_membership_realtime.sql` | Private `membership` and `workspace` Broadcast events from `couple_members`, `couples` and profile renames (AUD-005) |

Each migration is additive:
- Existing IDs, dates, amounts and currencies are kept.
- `household_budgets` loses its old `(couple_id, month, currency)` unique constraint. Partial unique indexes on the same columns (household scope), plus member scope, replace it, so existing rows still satisfy the new rule.
- Existing budget rows become `scope = 'household'` and `recurring = false`, which is their current meaning.
- Legacy expenses keep `paid_by` and `split_minor`. They are read as a single payment with no responsibility rule.

### Verification evidence (disposable environments only)

1. **Minimal PostgreSQL harness** (Supabase PostgreSQL 17.12 binaries with `auth` and `realtime` stubs). All 13 migrations applied. Passed: `database_foundation.sql`, `workspace_settings.sql` (updated for the fixed currency), `household_modules.sql`, `relationship_articles.sql`, `workspace_departure.sql`, `finance.sql`, `concurrent_memberships.py` and `finance_concurrency.py`.
2. **Native Supabase stack from the cached CLI services** (Supabase PostgreSQL image with its own init migrations, Auth 2.198, PostgREST 16.6, Realtime 2.177 and a local gateway). The same 13 migrations applied in order as the `postgres` role. The same SQL and concurrency suites passed. `finance_rest.mjs` passed 44 checks over the Data API, Auth and the private Realtime WebSocket.

### Production rollout (requires owner approval)

1. Run the read-only inventory in the first section of this document. Any existing `expenses` or `household_budgets` row whose currency differs from its workspace keeps that currency. Such rows are shown under "Other currencies" and excluded from the workspace-currency totals and automatic debts. Conversion or relabelling still needs separate approval.
2. Inventory budget rows: rows with the same month and different currencies remain valid. Only rows in the workspace currency are used as targets.
3. Decide the order with `20261129000800` (articles) and `20261129000900` (workspace departure). `supabase db push` applies every pending local migration in version order, so it would deploy all five. Deploying the finance migrations alone would require the owner to defer or deploy the earlier two first. The finance migrations do not depend on them.
4. Take a recoverable backup and run `supabase db push --dry-run`. Confirm the list, push, then confirm with `supabase migration list` and a catalog check:
   - RLS is enabled on the six new tables;
   - grants are `select` only, except categories (insert and delete) and manual debts (update of amount, month and note, and delete);
   - the Broadcast triggers exist;
   - anonymous `401` on each new table.
5. Release the matching app build only after the migrations are live. The new app calls `finance_overview`, `finance_occurrences` and `finance_debt_ledger`; against the current production schema, Finance would show its load-error state.
6. Repeat the two-partner Android check in production with disposable `SCQA*`-style records, then remove them. The `SCQA1129` fixtures stay untouched.

Rollback strategy: forward-only. A corrective migration may restore the old unique key on `household_budgets` only if no member allocation rows exist. Backup restoration is reserved for an approved recovery operation.
