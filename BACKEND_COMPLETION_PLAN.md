# SmartCouple — backend completion plan

The approved Finance work starts from checkpoint `checkpoint/pre-finance-completion` at `ddb1b38`. Currency selectors and the Finance reporting default have been updated locally, and registration has a language entry. Next dependencies are the read-only production currency inventory and disposable verification, then the Finance data foundation, budget and allocation UI, shared expenses and recurrence, responsibility and debt ledger, settlements, reporting, Realtime and Android verification. Production migration approval remains a separate gate. See the [migration plan](DATABASE_MIGRATION_PLAN.md).

Plan only. Nothing in this document has been executed. It is derived from the 1 December 2026 audit (`FULL_PROJECT_AUDIT.md`). Every step must preserve the approved original UI: changes are confined to data, state, validation and wiring inside existing components.

## Ground rules for every phase

- **Schema changes** go in **new** migrations (`2026120…`). Never edit `20261129000000`–`0900`.
- **Each new household table follows the existing pattern:**
  - `couple_id` FK `on delete restrict`;
  - `created_by default auth.uid()`;
  - RLS `is_couple_member(couple_id)` on all four operations;
  - `revoke all`, then explicit column-level insert/update grants;
  - `touch_updated_at`;
  - `household_updates()` Broadcast trigger;
  - `validate_household_member` on person columns;
  - server-set audit fields.
- **Verification sequence per phase:**
  1. disposable stack (SQL suite + REST/Realtime suite);
  2. `flutter analyze` and `flutter test`;
  3. Android on a disposable project;
  4. approved production `db push` (dry run first);
  5. live two-partner check.

  Production writes only with disposable `SCQA*`-style fixtures, cleaned up afterwards. The `SCQA1129` fixtures stay untouched until the owner releases them.
- No new dependencies without approval.

## Phase 0 — Verification prerequisites (no code)

| # | Task | Needs |
| --- | --- | --- |
| 0.1 | Install or restore the Supabase CLI (+ Docker or the native stack) in WSL for full local stacks, so the blocked suites `household_rest.py`, `partner_invitations.py` and `account_deletion.py` can run again | Owner approval to install tooling |
| 0.2 | Fresh-inbox confirmation, resend and recovery on Android; check Brevo click tracking and the Supabase redirect allowlist (AUD-001) | Inbox, dashboard access |
| 0.3 | Android CRUD through the restored forms (all 5 editors, complete/reopen, clear bought, delete) with disposable records | Device or emulator, disposable account |
| 0.4 | Live two-partner check of the `SCQA1129` fixtures and Broadcast delivery on two devices | Second authorized account |

## Phase 1 — Correct defects in existing integrations (app logic only, UI preserved)

| # | Change | Issue | Files | Tests to add |
| --- | --- | --- | --- | --- |
| 1.1 | Calendar arithmetic for weeks: `DateTime(y, m, d ± 7)`, end = `DateTime(y, m, d + 6)` | AUD-002 | `tasks_view.dart` | Unit test with fixed dates around 29 Mar / 25 Oct (pure date math) |
| 1.2 | Clamp analysis bar heights; keep the values exact | AUD-003 | `finance_view.dart` | Widget test with spent = 2.5 × budget, no overflow |
| 1.3 | `mutate` returns `bool`; quick-add clears only on success | AUD-004 | `household_actions.dart`, `shopping_view.dart` | Widget test with a failing fake repository |
| 1.4 | Map `23505` / `23514` / `42501` / network errors to specific localized messages (new ARB keys, same text widget) | AUD-011 | `record_editor.dart`, `household_actions.dart`, ARB | Unit test |
| 1.5 | Single delete uses `.select('id')` and errors on 0 rows | AUD-020 | `household_data.dart` | Repository test with a fake client |
| 1.6 | Validate shopping quantity ≤ 3 decimals | AUD-022 | `record_editor.dart`, `shopping_view.dart` | Unit test |
| 1.7 | Finance: primary currency = workspace currency when budgeted; signed status %; "other/former member" bucket in totals; budget "new" and "delete" inside the existing budget sheet | AUD-010, -012, -013, -014 | `finance_view.dart`, `record_editor.dart` | Calculation unit tests (extract pure functions) |
| 1.8 | Tasks: member filter persists across views; owner decision on undated and overdue handling in Week | AUD-015, -016 | `tasks_view.dart` | Widget test of each view button |
| 1.9 | Calendar: load the 42-day grid range; show the failure card for any failed source | AUD-017, -018 | `calendar_view.dart`, `household_data.dart` (range query) | Unit test of range bounds |
| 1.10 | Profile avatar: use the existing heart fallback instead of the demo stock photo until avatars exist | AUD-023 | `account_screens.dart` | Widget test |
| 1.11 | Invalidate `workspacePeopleProvider` on resume | AUD-024 | `app_router.dart` | Router test |
| 1.12 | Treat expired-but-refreshable sessions as present | AUD-027 | `supabase_auth_repository.dart` | Auth unit test |
| 1.13 | Week chevron semantics labels; Markdown `onTapLink` (https only) | AUD-019, -031 | `tasks_view.dart`, `published_article_screens.dart` | — |
| 1.14 | Production household test suite: editor payloads for all 5 tables, `HouseholdRepository` calls (fake client), completion, clear bought | AUD-008 | `test/` | — |

Dependencies: none on the database. 1.14 should land alongside 1.1–1.9.

## Phase 2 — Membership synchronization (DB + app)

| # | Change | Issue |
| --- | --- | --- |
| 2.1 | Migration: `after insert or delete on couple_members` → `realtime.send('{}','membership','household:'||couple_id,true)`; optionally `after update of username on profiles` → broadcast to the user's workspace | AUD-005, AUD-024 |
| 2.2 | Client: `householdRealtimeProvider` handles `membership` by invalidating `supabaseWorkspaceProvider`, `connectedPartnerNameProvider`, `workspacePeopleProvider` and the outgoing invitations | AUD-005 |
| 2.3 | Extend `household_modules.sql` / `household_rest.py`: a membership event reaches the remaining member; a departed member is no longer authorized on the topic | — |

Depends on Phase 0.1 for verification.

## Phase 3 — Deploy existing local features (approval-gated, no code changes)

| # | Task | Notes |
| --- | --- | --- |
| 3.1 | `db push` `0800` (articles), then owner-approved `admin_users` insert for a verified editor | Unblocks Smart-Couple-Admin-Panel |
| 3.2 | `db push` `0900` (workspace departure). Then add `archived_at` awareness to `PostgrestWorkspaceRepository.load`, which already rejects a null owner | Re-run `workspace_departure.sql` locally first |
| 3.3 | Deploy `delete-account`. Confirm `SUPABASE_ANON_KEY` is available or switch to the publishable-key env (AUD-032). Decide on invitation-history cascade (AUD-033) | Required for Google Play (in-app account deletion) |
| 3.4 | Enable flags per feature only after 3.1–3.3 and a live check | — |
| 3.5 | Supply official URLs (AUD-006); configure release signing (AUD-028) | Owner action |

## Phase 4 — Missing backend for reference features

Ordered by user value and dependency. Each item: migration → SQL/REST suites → repository (`HouseholdTable` entry or a dedicated repository) → providers → wire the existing restored components (re-enable the hidden reference controls only with owner approval of their appearance, which must match the original design).

| # | Feature | Migration | Repository / state | Security | Depends on |
| --- | --- | --- | --- | --- | --- |
| 4.1 | **Debts and settlement** | `debts` table; `settle_debt(id)` RPC or column-limited update; `workspace_balances(workspace_id)` returning per-currency net (debts + `split_minor`) | `HouseholdTable.debts`; balance provider | Member-validated debtor/creditor, `debtor <> creditor`, server-set `settled_at/by` | Phase 1.7 |
| 4.2 | **Partner income** + **savings chart** | `incomes` (unique couple, member, month, currency) | Income provider; savings = income − expenses per currency | Owner decision on visibility | 4.1 optional |
| 4.3 | **Recurring payments** | `recurring_expenses`; `materialize_recurring_expenses(workspace_id)` idempotent on `(template_id, occurrence_on)` | Call on Finance open/resume | Idempotency against both partners generating | 4.1 |
| 4.4 | **Persisted custom categories** | `expense_categories` (case-insensitive unique per workspace) | Editor categories from table | Member RLS | — (fixes AUD-007) |
| 4.5 | **Multiple shopping lists + history** | `shopping_lists`; `shopping_items.list_id` with backfill to "Liste principale", then `not null`; same-workspace check | List provider; `load`/`clearPurchased` scoped to list; archive/restore | Composite FK or trigger | — |
| 4.6 | **Estimated prices** | `shopping_items.estimated_price_minor`, `price_currency` | Per-currency estimated total | Check constraints | 4.5 |
| 4.7 | **Recurring tasks** | `household_tasks.recurrence`; `complete_task(id)` RPC that rolls the next occurrence forward atomically | Completion via RPC for recurring tasks | Lock row; idempotent | Phase 1.8 |
| 4.8 | **Custom zones** | `household_zones`; `household_tasks.zone_id` (same workspace) | Zone grid filters by zone (behaviour change, same appearance) | Member RLS | 4.7 optional |
| 4.9 | **Profile photo** | Storage bucket `avatars` (private), `profiles.avatar_url`, member-scoped RPC for the partner avatar | Avatar provider replaces the demo provider | Storage RLS: owner write, member read | Phase 1.10 |
| 4.10 | **Special dates** | `calendar_events.kind`, optional yearly recurrence | Calendar marks special days | — | — |
| 4.11 | **Completed-history retention** | Optional `archived_at` on shopping/tasks or server cleanup RPC | Paged loads | — | AUD-026 |

## Phase 5 — Performance (recommendations)

- Invalidate only the table named in the Broadcast event; skip the local invalidate when the channel is subscribed (AUD-025).
- Paginate or archive completed rows (AUD-026).
- Optional `(couple_id, ends_at)` index if calendars grow.

## Phase 6 — Final verification (Step 15)

Full security suites on the disposable stack, REST/Realtime/concurrency/HTTP suites, Android end-to-end in FR and EN, two-partner live synchronization, release build signed with the release key (owner), then update STATUS.md.

## Recommended order

`0` → `1` (1.1–1.4 and 1.14 first) → `2` → `3` → `4.1` → `4.4` → `4.2` → `4.3` → `4.5` → `4.6` → `4.7` → `4.8` → `4.9` → `4.10` → `5` → `6`.

## Progress — 1 December 2026 (Finance implementation, local)

- **Phase 0.1:** partially met without installing tooling. A disposable native stack was assembled from the cached CLI services (PostgreSQL, Auth, PostgREST, Realtime) with a dependency-free gateway. The Python REST suites still need the `websockets` package.
- **Phase 1:**
  - 1.1 (AUD-002), 1.2 (AUD-003) and 1.3 (AUD-004) are done.
  - 1.7 is done through the Finance rewrite: workspace currency, signed status, budget editing.
  - 1.4 is partly done (Finance errors only).
  - 1.14 is partly done: Finance coverage was added; the Shopping, Tasks and Calendar editors are still uncovered.
- **Phase 2:** done locally (2.1–2.3), with the membership trigger verified over Realtime.
- **Phase 4:**
  - 4.1 debts and settlement, 4.2 savings chart (based on allocations rather than an income table), 4.3 recurring payments (expanded on read, so no scheduler is needed) and 4.4 persisted categories are done locally.
  - 4.5–4.11 remain out of the approved Finance scope.
- **Phase 3 and production rollout:** waiting for approval. See [DATABASE_MIGRATION_PLAN.md](DATABASE_MIGRATION_PLAN.md).
