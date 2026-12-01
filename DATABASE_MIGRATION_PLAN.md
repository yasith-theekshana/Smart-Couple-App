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

## Production deployment plan for the Finance load failure (1 December 2026, awaiting approval)

**Why this is needed.** The production-connected app on `ui/original-restoration` and `new/uii` shows "Could not load this information" on all four Finance tabs. Production `rcloiccaojcbohrfcjxx` returns `404 PGRST202` for every Finance RPC, `404 PGRST205` for the six Finance tables and `400 42703` for the new columns. The local build is verified against a disposable stack. It cannot work in production until the three Finance migrations are live.

**Required migrations, in order.**
1. `20261201000000_finance_foundation.sql`
2. `20261201000100_finance_debts.sql`
3. `20261201000200_membership_realtime.sql`

Each depends only on deployed migrations (`0000`–`0700`). None references `0800` or `0900`.

**Pending but unrelated.** `20261129000800_relationship_articles.sql` and `20261129000900_workspace_departure.sql` are older and still undeployed. The owner must choose one of:

- **Option A: deploy all five** with `supabase db push`, which applies them in version order. Verified on a disposable stack: all 13 migrations, all six SQL suites, both concurrency suites and `finance_rest.mjs` 44/44. This also publishes the article tables (no administrator is assigned, so nothing can be published) and the departure RPC (the app keeps it behind `ENABLE_WORKSPACE_DEPARTURE`, off). It also installs the `before delete on auth.users` trigger.
- **Option B: deploy the Finance migrations only** (recommended if `0800` and `0900` are not yet approved). `db push` cannot skip older pending versions. Instead, apply the three files with `supabase migration up --linked` after moving `0800` and `0900` out of `supabase/migrations/` for that one command, then move them back. Alternatively, run each file in the SQL editor and record it with `supabase migration repair --status applied <version>`. Verified on a disposable stack:
  - **Finance only:** `database_foundation`, `workspace_settings`, `household_modules` and `finance` suites, both concurrency suites, and `finance_rest.mjs` 40/40 Finance checks. The 4 remaining checks call `leave_workspace` from `0900` and cannot run without it.
  - **Then `0800` and `0900` applied afterwards, out of order:** all six SQL suites, both concurrency suites and 44/44 REST checks passed. Later deploying them needs `supabase db push --include-all`.

**Before deploying (owner).**
1. Take a recoverable backup: Dashboard backup or PITR point, or `supabase db dump --linked` of schema and data.
2. Run the read-only currency inventory at the top of this document. Rows in another currency are kept and reported separately; nothing is converted or relabelled.
3. Run `supabase migration list --linked` and confirm the remote ends at `20261129000700`.
4. Run `supabase db push --dry-run` (Option A) or review the exact three files (Option B).

**After deploying.**
1. `supabase migration list --linked` shows the chosen versions.
2. Repeat the anonymous probes. The Finance RPCs and tables must change from `404 PGRST202`/`PGRST205` to `401 42501`. The columns must change from `42703` to `401`.
3. Catalog check (SQL editor, read-only):
   - RLS is enabled on the six new tables.
   - The nine RPCs are executable by `authenticated` and not by `anon`.
   - The Broadcast triggers exist.
4. On Android with the production build, open each Finance tab. Logcat must have no `[finance] … failed` lines. Then run the two-partner check with disposable `SCQA*` records and remove them afterwards.

**Recovery.** Forward-only. The migrations are additive and do not modify existing amounts, currencies or IDs. If something goes wrong, the app remains in its current load-error state (no data loss). Fix forward with a corrective migration. Backup restoration needs separate approval.

**Status.** Not deployed. Deployment requires explicit owner approval of Option A or B.

**Deployed 1 December 2026, 23:50 SLST (Option B, owner-approved).** `20261201000000`, `0100` and `0200` are live on `rcloiccaojcbohrfcjxx` after a backup (schema and data dumps outside the repository), a clean currency inventory (single LKR workspace, no conflicts) and a dry run listing only those three files. Post-deployment probes, the catalog check and Android verification passed. `0800` and `0900` remain pending and need `db push --include-all` when approved.

## Shopping lists migration (2 December 2026, awaiting approval)

`20261202000000_shopping_lists.sql` adds `shopping_lists` and the `shopping_items.list_id` and `price_minor` columns. It is additive: existing items stay on the main list with price 0 and keep their category, and nothing is converted or deleted. It depends only on deployed migrations (`0000`, `0300`, `0500`). Verified on a production-equivalent disposable stack with all applicable suites plus the new `shopping_lists.sql`.

Deployment order: if `0800` and `0900` are still held back, deploy it the same way as the Finance migrations (hold the two files aside, `db push --remote --dry-run` must list only this file, then push). After deployment, `shopping_lists` must answer `401 42501` to anonymous requests.
