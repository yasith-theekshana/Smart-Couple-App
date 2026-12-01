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
