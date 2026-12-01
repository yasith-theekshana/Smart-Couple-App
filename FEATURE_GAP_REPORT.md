# SmartCouple — feature gap report

The approved Finance scope now includes stable partner allocations, shared payments, custom category persistence, year-aware monthly recurrence, expense responsibility rules, debts and settlements, and their Home, Calendar and Analysis integrations. The remaining prototype ideas in this report have separate scope. See the [approved requirements](PROJECT_REQUIREMENTS.md).

Audit of commit `e91d82c`, 1 December 2026. Compares three things:

- the original reference website (https://smart-couple-mobile-app-website.vercel.app/), using its production JavaScript bundle `assets/index-cuRjelaZ.js` because the HTML is only a shell;
- the original Flutter demo implementation (`839444c`, still present under `lib/features/*/data/demo_*.dart`);
- the restored production app and its Supabase backend.

No UI or backend was changed.

## 1. Status vocabulary

| Status | Meaning |
| --- | --- |
| Fully verified | Exercised end to end against production on Android, or by the backend suites plus Android |
| Implemented but unverified | Code path complete; not exercised through the restored UI |
| Partially implemented | Works with known functional defects or missing parts |
| Missing backend support | The reference has it; no table, column or RPC exists |
| Implemented locally but undeployed | Migration or function exists and passes disposable tests; absent from production |
| Blocked | Verification needs an inbox, device, second account or full local stack |

## 2. Feature matrix

| Module | Reference feature (FR label in bundle) | Restored mobile UI | Backend | Status |
| --- | --- | --- | --- | --- |
| Auth | Sign-up, login, logout, session restore | Present | Supabase Auth, PKCE | Fully verified (login, restore, logout on Android); sign-up reported working |
| Auth | Email confirmation via link | Present | `…://auth/confirm` | **Blocked**: earlier live link failed to return to the app (AUD-001) |
| Auth | Password recovery | Present | `…://auth/recovery` | Implemented but unverified (Blocked: inbox) |
| Profile | Username, language FR/EN ("Français (FR)") | Present (profile sheet and profile screen) | `profiles` | Fully verified (profile screen); sheet switch implemented but unverified |
| Profile | "Changer la photo" / "Change Photo"; "Mon Profil (Prochainement)" | Avatar shows bundled couple photo, no change control | None | **Missing backend support** (storage bucket, `profiles.avatar_url`) |
| Workspace | Couple workspace, currency, partner | Present | `couples`, `couple_members`, RPCs | Fully verified |
| Invitations | Invite / accept / decline / revoke | Present | RPCs `0200` | Backend fully verified; Android two-account flow Blocked |
| Workspace | Leave workspace, transfer, archive | Flag-gated | `0900` | **Implemented locally but undeployed** |
| Account | Delete account | Flag-gated | Edge Function `delete-account` | **Implemented locally but undeployed** |
| Dashboard | Greeting, avatar, shortcuts, featured article | Present | Real data | Implemented; render verified on Android; live refresh unverified |
| Finance | Tabs Dashboard / Dépenses / Analyse | Present | `expenses`, `household_budgets` | Implemented but unverified (restored forms not exercised) |
| Finance | Tab **Dettes**, "Déclarer dette", "Marquer comme réglé", "Sophie doit / Florian doit", "Réglement" | **Not shown** | None (`split_minor` stored but never netted) | **Missing backend support** |
| Finance | "Paiement récurrent", "Récurrence", "Récurrent" | Not shown | None | **Missing backend support** |
| Finance | "Contribution (Revenu)" income per partner | Not shown | None | **Missing backend support** |
| Finance | "Économies mensuelles" / "Monthly Savings" chart | Not shown (Analysis shows budget − spent "Savings" only) | None (depends on income) | **Missing backend support** |
| Finance | "Budget Conjoint" / "Edit Shared Budget" | Present as monthly budget per currency | `household_budgets` | Partially implemented (AUD-010) |
| Finance | Category grid + "Nouvelle catégorie" | Present | `expenses.category` free text | Partially implemented: custom categories are not persisted (AUD-007) |
| Finance | Analysis charts "Budget Ciblé vs Dépenses mensuelles", "Répartition" | Present | Derived client-side | Partially implemented: overspend overflow (AUD-003) |
| Shopping | Single list, quick add, quantity, unit, category, bought / pending, clear | Present | `shopping_items` | Implemented but unverified; quick-add failure loses input (AUD-004) |
| Shopping | Multiple named lists: "Créer Liste", "Nommer la liste", "Liste Principale" | Static "Liste principale" subtitle only | None | **Missing backend support** |
| Shopping | List history: "Anciennes Listes", "Hist. Listes", "Sélectionnez une liste pour la restaurer" | Not shown | None | **Missing backend support** |
| Shopping | Estimated prices: "Prix Est. (€)", "Budget Estimé" | Price cell replaced by bought count | None | **Missing backend support** |
| Tasks | Week view, create, to-do, done, details sheet | Present | `household_tasks` | Partially implemented (AUD-002, AUD-015, AUD-016) |
| Tasks | Zones / rooms: "Zones / Pièces", "Ajouter une zone +", "Cuisine", "Salon", "Vêtements"; "Étape 1: Zone & Nom" | Zone grid repurposed as **member filter** | None | **Missing backend support** |
| Tasks | "Tâche récurrente" / recurrence | Not shown | None | **Missing backend support** |
| Tasks | Assignment, priority, due date | Present | `assigned_to` (member-validated), `priority`, `due_on` | Implemented but unverified |
| Calendar | Month grid, day sheet merging events, expenses and chores | Present | 3 tables | Implemented but unverified; adjacent-month dots missing (AUD-017) |
| Calendar | "Marquer une date spéciale" / "Spécial" (important day) | Events shown with "Spécial" label; no special-date flag | `calendar_events.category` free text | Partially implemented (category can stand in; no anniversary/recurring flag) |
| Articles | "Bibliothèque", category filter, reader | Flag-gated | `0800` | **Implemented locally but undeployed** |
| Settings | Privacy, terms, support links | Hidden (no URLs) | Dart defines | Blocked on owner-supplied URLs (AUD-006) |
| Realtime | Partner sees household changes live | Present | Private Broadcast | Backend verified on disposable stack; Android two-partner **Blocked** |
| Realtime | Partner sees membership changes live | — | No trigger on `couple_members` | **Missing** (AUD-005) |

## 3. Missing backend features — detail

Every entry below is absent from the database, the repositories and the state management. All new tables must follow the existing pattern: `couple_id` FK `on delete restrict`, `created_by default auth.uid()`, RLS via `smartcouple_private.is_couple_member`, column-level insert/update grants, `touch_updated_at`, `household_updates()` broadcast trigger, and member validation for person columns.

### 3.1 Debts and settlement — Priority: High

- **Reference.** Debts tab listing who owes whom ("Sophie doit X €"), "Déclarer dette" form, "Marquer comme réglé", plus a disclaimer toggle (`hideDettesDisclaimer`).
- **Mobile today.** Not shown. Expenses store `paid_by` and `split_minor` (the partner's share), but nothing nets them.
- **Missing database.**
  - Table `debts` (`couple_id`, `debtor_id`, `creditor_id`, `amount_minor`, `currency`, `reason`, `incurred_on`, `settled_at`, `settled_by`), with members validated on both person columns and a check that `debtor_id <> creditor_id`.
  - Optional view or RPC `workspace_balances(workspace_id)` that combines `split_minor` from expenses with open debts, **per currency**.
- **Missing RPCs.** `settle_debt(id)` (sets `settled_at/by` atomically) or a direct update limited by column grants.
- **Repository / state.** Add `HouseholdTable.debts`; a balance provider per currency.
- **Security.** Member-only RLS. Only members can be named. Settlement fields must be server-set, like `completed_at/by`.

### 3.2 Recurring payments — Priority: Medium

- **Reference.** "Paiement récurrent" toggle on expenses; recurring flag shown in lists.
- **Missing database.**
  - Table `recurring_expenses` (template fields plus `frequency` `weekly|monthly|yearly`, `next_due_on`, `active`).
  - A materialisation strategy: either a client "generate due occurrences" RPC (`materialize_recurring_expenses(workspace_id)` with idempotency on `(template_id, occurrence_on)`) or pg_cron. pg_cron adds Free-plan load; the RPC is preferred.
- **Security.** Idempotent unique key so two partners cannot double-generate.

### 3.3 Partner income contributions and savings chart — Priority: Medium

- **Reference.** "Contribution (Revenu)" per partner per month; "Économies mensuelles" chart (income − expenses).
- **Missing database.** Table `incomes` (`couple_id`, `member_id`, `month` first-of-month, `currency`, `amount_minor`, unique on `(couple_id, member_id, month, currency)`).
- **State.** Savings = Σ income − Σ expenses per currency per month. Never mix currencies.
- **Security.** Income is sensitive. Confirm with the owner whether both partners may see each other's income (current RLS model: yes).

### 3.4 Multiple named shopping lists and history — Priority: Medium

- **Reference.** Create and name lists, select active list, archive ("Anciennes Listes") and restore.
- **Missing database.**
  - Table `shopping_lists` (`couple_id`, `name` 1–60, `archived_at`).
  - `shopping_items.list_id uuid not null` FK to it. This needs a backfill migration that creates one "Liste principale" per workspace and assigns existing items, then sets `not null`.
  - The list must belong to the same `couple_id` (trigger or composite FK `(list_id, couple_id)`).
- **Repository.** `load` filters by `list_id`. `clearPurchased` is scoped to the list. Archive and restore are updates.

### 3.5 Estimated shopping prices — Priority: Low

- `shopping_items.estimated_price_minor integer null check (between 0 and 999999999)` and `price_currency` (default workspace currency). The "Budget Estimé" total is client-side per currency.

### 3.6 Custom household zones and recurring tasks — Priority: Low (zones), Medium (recurring)

- **Zones.**
  - Table `household_zones` (`couple_id`, `name` 1–40, unique per workspace) with defaults seeded on workspace creation or lazily.
  - `household_tasks.zone_id` FK (same-workspace check).
  - The zone grid currently filters by member; restoring zone semantics changes behaviour, not appearance.
- **Recurring tasks.** `household_tasks.recurrence` (`none|daily|weekly|monthly`) plus a "complete and roll forward" RPC that inserts the next occurrence atomically when a recurring task is completed.

### 3.7 Persisted custom expense categories — Priority: Medium

- Table `expense_categories` (`couple_id`, `name` 1–60, unique per workspace, case-insensitive). The editor's `categories` list then comes from this table instead of only the current month's expenses.

### 3.8 Profile photo — Priority: Low

- Private Storage bucket `avatars` with path `<uid>/…` and RLS allowing the owner to write and workspace members to read.
- `profiles.avatar_url`.
- A member-scoped RPC returning partner avatar paths, since `profiles` RLS is own-row only.

### 3.9 Special dates — Priority: Low

- `calendar_events.kind` (`event|special`) and optional yearly recurrence for anniversaries. Today "Spécial" is a display label for all events.

### 3.10 Membership realtime — Priority: High

- No broadcast for `couple_members` / `invitations`, so the owner does not see a partner join, and the remaining member does not see a departure, until resume.
- Add a trigger on `couple_members` (insert/delete) that sends `realtime.send('{}', 'membership', 'household:'||couple_id, true)`. The client then invalidates `supabaseWorkspaceProvider`, `connectedPartnerNameProvider` and `workspacePeopleProvider` on that event. A departed member loses channel authorization automatically.

## 4. Incomplete integrations (backend exists, connection incomplete)

| Area | Gap | Issue |
| --- | --- | --- |
| Finance budgets | Cannot add a second-currency budget once one exists; no delete control | AUD-010 |
| Finance categories | Custom categories only from current month's expenses | AUD-007 |
| Finance analysis | Overspend chart overflow; arbitrary primary currency; status % sign | AUD-003, AUD-012, AUD-013 |
| Finance allocation | Unknown-payer expenses excluded; no month total on Dashboard tab | AUD-014 |
| Shopping | Quick-add input lost on failure | AUD-004 |
| Tasks | DST week drift; undated / overdue handling; member filter only in Week | AUD-002, AUD-015, AUD-016 |
| Calendar | Adjacent-month dots; silent secondary load errors | AUD-017, AUD-018 |
| Profile | Stock avatar from demo provider | AUD-023 |
| Names | `workspace_member_names` not refreshed on resume / realtime | AUD-024 |

## 5. Undeployed functionality

| Item | Local status | Production status (anonymous probe, 1 Dec 2026) | Flag |
| --- | --- | --- | --- |
| `20261129000800_relationship_articles.sql` | Applied; `relationship_articles.sql` passed (audit harness) | Table missing (`PGRST205`) | `ENABLE_RELATIONSHIP_ARTICLES` (off) |
| `20261129000900_workspace_departure.sql` | Applied; `workspace_departure.sql` passed (audit harness) | `couples.archived_at` missing (`42703`) | `ENABLE_WORKSPACE_DEPARTURE` (off) |
| `supabase/functions/delete-account` | HTTP suite passed in an earlier session; not re-run (blocked) | `404 NOT_FOUND` | `ENABLE_ACCOUNT_DELETION` (off) |
| Administrator assignment (`admin_users`) | Manual SQL only | Not possible until `0800` is deployed | — |

## 6. Required future implementation

The ordered plan is in [BACKEND_COMPLETION_PLAN.md](BACKEND_COMPLETION_PLAN.md). In summary:

1. Fix the defects that misrepresent existing data or lose input (AUD-002, -003, -004).
2. Add membership realtime (AUD-005).
3. Finish live verification (auth links, two-partner Android).
4. Deploy `0800`, `0900` and `delete-account` with approval.
5. Build the missing features in priority order: debts/balances → income and savings → recurring payments → shopping lists, history and prices → persisted categories → recurring tasks and zones → avatar → special dates.

## Finance status after implementation — 1 December 2026

The classifications below are for the local branch. None of these features is deployed to production.

| Feature | Classification |
| --- | --- |
| Fixed workspace currency (creation choice, partner inherits, backend enforcement) | Implemented and verified locally |
| Individual language preference (FR default, EN) | Implemented and verified locally (restart persistence on Android; server-stored per user) |
| Target budget and partner allocations, recurring defaults, history | Implemented and verified locally |
| Shared expenses with per-partner payments (atomic, idempotent) | Implemented and verified locally |
| Persistent custom categories | Implemented and verified locally |
| Monthly recurrence across years, month end, leap years, exceptions (this month / following / whole series) | Implemented and verified locally (SQL suite, model tests). Single-occurrence and following edits were tested through RPCs only, not on Android. |
| Responsibility splits (none, equal, percentage, amounts, one partner) | Implemented and verified locally |
| Debts tab: introduction, ledger, New Balance form, net calculation | Implemented and verified locally |
| Manual debts: create, edit amount, delete | Create verified on the REST stack and in a widget test; edit and delete implemented, not exercised on Android |
| Automatic expense-based debts | Implemented and verified locally |
| Partial and full settlement, history, reversal, overpayment rejection, concurrency | Implemented and verified locally |
| Finance Analysis (real calculations, savings chart, AUD-003) | Implemented and verified locally |
| Home Finance caption | Implemented and verified locally |
| Calendar one-time and recurring occurrences | Implemented and verified locally |
| Realtime for finance tables and membership (AUD-005) | Implemented and verified locally |
| Production deployment of all of the above | Pending approval |
| Debts across partner changes (shares stored against the former seat) | Known limitation |
