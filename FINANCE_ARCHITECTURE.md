# Finance architecture

## Current development baseline

Riverpod scopes household queries to the signed-in workspace. The repository reads and writes Supabase tables protected by verified membership and listens to the private workspace Broadcast channel. Finance, Home and Calendar read the existing expense rows through this household layer. The current budget is an exact minor-unit amount keyed by workspace, month and currency. An expense currently has one payer and an optional split amount.

New forms use the workspace currency. Existing forms use the row's stored currency when editing. Finance Analysis uses the workspace currency for its primary budget comparison and reports other expense currencies separately.

## Proposed development

- Retain the expense UUID as the logical transaction identity. Store payer amounts under that identity and validate their membership and totals in one write transaction.
- Model a household target and member allocations as independent values with effective months. Retain distinct historical amounts and resolve the applicable period at read time.
- Persist workspace categories and recurring series with month-specific exceptions. Expand only the requested date range. Anchor occurrences to the intended day of month and clamp short months to their last day.
- Record responsibility separately from payments. Calculate debt from the difference between each member's paid amount and agreed responsibility. Preserve the source transaction identity.
- Preserve directional ledger entries and settlement history. Serialize competing settlement operations per workspace and use a request identity to make retries idempotent. Represent corrections with explicit reversals.
- Reuse the private workspace subscription to invalidate shared Finance, Home and Calendar results. Keep exact minor units for authoritative arithmetic and retain original currencies on legacy records.

The proposed schema and operations require disposable verification before production review. [Migration plan](DATABASE_MIGRATION_PLAN.md)
