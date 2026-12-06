# SmartCouple project reference

Setup, features, architecture, deployment plans, and historical project reports.

## Contents

- [ADMIN_PANEL_INTEGRATION.md](#reference-admin-panel-integration)
- [BACKEND_COMPLETION_PLAN.md](#reference-backend-completion-plan)
- [CRITICAL_AUDIT_DEPLOYMENT_PLAN.md](#reference-critical-audit-deployment-plan)
- [DATABASE_MIGRATION_PLAN.md](#reference-database-migration-plan)
- [FEATURE_GAP_REPORT.md](#reference-feature-gap-report)
- [FINANCE_ARCHITECTURE.md](#reference-finance-architecture)
- [FULL_PROJECT_AUDIT.md](#reference-full-project-audit)
- [LEGAL_PUBLICATION_DRAFTS.md](#reference-legal-publication-drafts)
- [PROJECT_AUDIT_2026-12-06.md](#reference-project-audit-2026-12-06)
- [PROJECT_CLEANUP_REPORT.md](#reference-project-cleanup-report)
- [PROJECT_REQUIREMENTS.md](#reference-project-requirements)
- [README.md](#reference-readme)
- [supabase/README.md](#reference-supabase-readme)
- [TASKS_WEEKLY_TAB_ANALYSIS.md](#reference-tasks-weekly-tab-analysis)
- [UI_BACKEND_MAPPING.md](#reference-ui-backend-mapping)
- [UI_PRESERVATION_REPORT.md](#reference-ui-preservation-report)

<a id="reference-admin-panel-integration"></a>

## ADMIN_PANEL_INTEGRATION.md

# SmartCouple administrator website: backend integration

The SmartCouple administrator website is an independent project, **Smart-Couple-Admin-Panel**, in its own repository. This mobile repository contains no administrator website code. This document describes the shared Supabase backend that the website must connect to.

Source of truth: [`supabase/migrations/20261129000800_relationship_articles.sql`](../supabase/migrations/20261129000800_relationship_articles.sql) and [`supabase/verification/relationship_articles.sql`](../supabase/verification/relationship_articles.sql). If this document and the migration differ, the migration wins.

## 1. Deployment status

Migration `20261129000800` is committed and verified on a disposable local Supabase stack. **It is not yet deployed to production.** Until it is deployed, the website will fail against production: the table and `is_article_admin()` will be missing. Deployment needs project owner approval and follows the process in [supabase/README.md](#reference-supabase-readme).

## 2. Supabase connection

| Setting | Value |
| --- | --- |
| Project ref | `rcloiccaojcbohrfcjxx` |
| Project URL | `https://rcloiccaojcbohrfcjxx.supabase.co` |
| Client key | The project's **Publishable** key from the Supabase dashboard **Connect** panel |

Use `@supabase/supabase-js` v2 in the browser with the Project URL and Publishable key only. Suggested environment variables for a Vite build:

```sh
VITE_SUPABASE_URL=https://rcloiccaojcbohrfcjxx.supabase.co
VITE_SUPABASE_PUBLISHABLE_KEY=<publishable key>
```

**Never** put a service-role or secret key, a database password, or SMTP credentials in the website, its repository, or Vercel environment variables. All authorization is enforced by PostgreSQL row-level security on the caller's own session. The website needs no privileged key.

## 3. Administrator authentication

- Administrators sign in with an existing SmartCouple Supabase Auth account using email and password (`supabase.auth.signInWithPassword`). It is the same Auth project as the mobile app. Google Sign-In is not enabled.
- The account's email must be **confirmed**. Unverified accounts are never treated as administrators, even if listed in `admin_users`.
- After sign-in, call `supabase.rpc('is_article_admin')`. Show editorial tools only when it returns `true`. Otherwise show an "administrator access required" state and offer sign-out. This check is for the UI only. The database enforces every read and write independently.
- Sign-out: `supabase.auth.signOut({ scope: 'local' })` ends only the browser session and leaves the user's mobile sessions alone.
- Sign-up, password reset and account management are not part of the administrator website. They happen through the normal SmartCouple account flows.

### Granting and revoking administrator access

`public.admin_users` has RLS enabled and **no grants to `anon`, `authenticated` or `service_role`**. No API client can read it or write to it, so users cannot promote themselves. Access is granted only by a project owner through an authorized database administration session, such as the dashboard SQL editor, for an explicitly approved, verified account:

```sql
insert into public.admin_users (user_id)
select id from auth.users
where id = 'APPROVED_AUTH_UUID'::uuid and email_confirmed_at is not null
on conflict (user_id) do nothing;
```

Revoke with `delete from public.admin_users where user_id = 'APPROVED_AUTH_UUID'::uuid;`. Deleting the Auth user also removes the row (`on delete cascade`).

## 4. Schema

### `public.admin_users`

| Column | Type | Notes |
| --- | --- | --- |
| `user_id` | `uuid` primary key | References `auth.users(id)` `on delete cascade` |
| `granted_at` | `timestamptz` | Defaults to the statement timestamp |

### `public.relationship_articles`

| Column | Type | Constraint / default | Writable by admin client |
| --- | --- | --- | --- |
| `id` | `uuid` PK | `gen_random_uuid()` | No |
| `title_fr` | `text` not null | 1–160 chars after trim | Yes |
| `title_en` | `text` null | null, or 1–160 chars after trim | Yes |
| `summary_fr` | `text` not null | 1–500 chars after trim | Yes |
| `summary_en` | `text` null | null, or 1–500 chars after trim | Yes |
| `content_fr` | `text` not null | 1–50 000 chars after trim, Markdown | Yes |
| `content_en` | `text` null | null, or 1–50 000 chars after trim, Markdown | Yes |
| `category` | `text` not null | 1–60 chars after trim, free text | Yes |
| `cover_image_url` | `text` null | null, or `https://` URL ≤ 2048 chars, no whitespace | Yes |
| `status` | `text` not null | `'draft'` (default) or `'published'` | Yes |
| `author_id` | `uuid` null | Defaults to `auth.uid()`. Becomes null when the author is deleted | No (must equal the caller on insert) |
| `published_at` | `timestamptz` null | Set by trigger only | No |
| `created_at` | `timestamptz` | Statement timestamp | No |
| `updated_at` | `timestamptz` | Maintained by trigger on every update | No |

Table check: `(status = 'published') = (published_at is not null)`.

Indexes: `updated_at desc` (editorial list), and `published_at desc where status = 'published'` (mobile list).

Empty English fields must be sent as `null`, not `''`, because an empty or whitespace-only string violates the check constraints.

## 5. RPC functions

| Function | Access | Returns |
| --- | --- | --- |
| `public.is_article_admin()` | `authenticated` only | `true` when the caller's email is verified and their `auth.uid()` is in `admin_users` |

There are no article-specific write RPCs. CRUD uses the Data API directly on `relationship_articles`, and RLS governs it.

## 6. Row-level security and grants

Table grants to `authenticated`: `select`, `delete`, plus column-limited `insert` and `update` on the nine writable content columns (`title_fr`, `title_en`, `summary_fr`, `summary_en`, `content_fr`, `content_en`, `category`, `cover_image_url`, `status`). `anon` has no access.

| Policy | Operation | Rule |
| --- | --- | --- |
| `relationship_articles_read` | select | Administrator sees all rows. Any other **verified** user sees only `status = 'published'` |
| `relationship_articles_add` | insert | Caller is administrator **and** `author_id = auth.uid()` |
| `relationship_articles_edit` | update | Caller is administrator, both before and after the change |
| `relationship_articles_remove` | delete | Caller is administrator |

Consequences for the website:

- A non-administrator's insert fails with a permission error (`42501`). Their update or delete affects **zero rows** and does not raise an error. Always use `.select('id').single()` on mutations so an unaffected row surfaces as an error.
- Writing `id`, `author_id`, `published_at`, `created_at` or `updated_at` is rejected by the column grants. Leave them out of payloads.

## 7. Article CRUD

```ts
// Editorial list: drafts and published
await supabase.from('relationship_articles')
  .select('id,title_fr,title_en,category,status,updated_at')
  .order('updated_at', { ascending: false }).order('id')
  .range(start, start + 199);

// Load one article for editing
await supabase.from('relationship_articles')
  .select('id,title_fr,title_en,summary_fr,summary_en,content_fr,content_en,category,cover_image_url,status,updated_at')
  .eq('id', id).single();

// Create (author_id defaults to the caller)
await supabase.from('relationship_articles')
  .insert({ ...fields, status: 'draft' }).select('id').single();

// Update with optimistic concurrency on updated_at
await supabase.from('relationship_articles')
  .update({ ...fields, status })
  .eq('id', id).eq('updated_at', loadedUpdatedAt)
  .select('id').single();

// Delete (confirm in the UI first; there is no soft delete or undo)
await supabase.from('relationship_articles').delete()
  .eq('id', id).eq('updated_at', loadedUpdatedAt)
  .select('id').single();
```

Filtering on `updated_at` makes a stale edit or delete match zero rows instead of overwriting a newer version. Treat that as "changed elsewhere, reload".

## 8. Draft and publication behaviour

- New rows default to `draft`. Drafts are visible only to administrators.
- **Publish:** set `status = 'published'`. The trigger stamps `published_at` from the server clock on first publication or on re-publication from draft. Updating content of an already published article keeps its original `published_at`.
- **Unpublish:** set `status = 'draft'`. The trigger clears `published_at`, and the article disappears from the mobile app immediately.
- Client-supplied `published_at` is never accepted.
- Articles are global editorial content. They belong to no couple workspace.

## 9. How the mobile app reads articles

The mobile app (behind the `ENABLE_RELATIONSHIP_ARTICLES` build flag, off by default) only reads:

- **List:** `id,title_fr,title_en,summary_fr,summary_en,category` where `status = 'published'`, ordered by `published_at desc, id`.
- **Detail:** adds `content_fr,content_en,cover_image_url` for one published `id` (UUID).
- **Category filter:** built from the distinct `category` values of the loaded articles.
- **Content rendering:** Markdown.
- **Cover image:** displayed only when it is a valid `https://` URL.

The website must keep these columns and semantics intact.

## 10. Localization

- **French is required** for title, summary and content. The app's default language is French and the target audience is in France.
- English is optional, field by field. The mobile app shows `*_en` when the user's language is English and that field is non-null, and **falls back to French otherwise**.
- `category` is a single free-text value, not localized. Use a consistent controlled list in the website, for example Communication, Finances, Organisation, Responsabilités, so filters group correctly.

## 11. Security restrictions

- Use only the publishable key. No service-role key in browser code, the repository, or hosting settings.
- Do not create a client path that writes `admin_users`. Administrator assignment stays a manual, owner-approved database operation.
- Do not weaken or replace the RLS policies, grants or triggers above to simplify the website. Any schema change requires a **new** migration in this repository, never an edit to `20261129000800`.
- Sanitize rendered Markdown. Do not enable raw HTML.
- The website has no access to profiles, workspaces, invitations or household data, and must not request it.

## 12. Integration testing

Run tests only against a **disposable local Supabase stack**, never production.

1. From this repository: `supabase start`, then `supabase db reset --local` to apply all migrations including `0800`.
2. Database policy suite:
   `psql -X -h 127.0.0.1 -p 54322 -U postgres -d postgres -v ON_ERROR_STOP=1 -f supabase/verification/relationship_articles.sql`
   It checks: drafts are hidden from readers, verified readers see published rows, readers cannot create or modify articles, readers cannot promote themselves, unverified accounts are never administrators, and the server-side `published_at` lifecycle works.
3. Website end-to-end tests: point the website at the local URL and the local publishable key from `supabase status`. Create two confirmed fixture users with the local admin API, insert one into `admin_users` through `psql`, and run the website's browser tests. Cover at least: a reader is denied editorial tools, and an administrator can create a draft, publish, unpublish and delete. Delete fixture users and articles afterwards. The previous in-repo harness that did this is preserved in the backup listed in [STATUS.md](STATUS.md).
4. Cross-check with the mobile app: build with `--dart-define=ENABLE_RELATIONSHIP_ARTICLES=true` against the same disposable project. A published article appears, an unpublished one disappears, and English falls back to French.

---

<a id="reference-backend-completion-plan"></a>

## BACKEND_COMPLETION_PLAN.md

# SmartCouple — backend completion plan

The approved Finance work starts from checkpoint `checkpoint/pre-finance-completion` at `ddb1b38`. Currency selectors and the Finance reporting default have been updated locally, and registration has a language entry. Next dependencies are the read-only production currency inventory and disposable verification, then the Finance data foundation, budget and allocation UI, shared expenses and recurrence, responsibility and debt ledger, settlements, reporting, Realtime and Android verification. Production migration approval remains a separate gate. See the [migration plan](#reference-database-migration-plan).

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
- **Phase 3 and production rollout:** waiting for approval. See [DATABASE_MIGRATION_PLAN.md](#reference-database-migration-plan).

---

<a id="reference-critical-audit-deployment-plan"></a>

## CRITICAL_AUDIT_DEPLOYMENT_PLAN.md

# SmartCouple critical audit deployment plan

Target the existing production project `rcloiccaojcbohrfcjxx`. On 3 December 2026 its migration history included `20261203000000`. The anonymous `current_app_legal` RPC returned HTTP 200 with no effective version for either document type. The remote Edge Function list was empty.

## Production inventory on 6 December 2026

The linked migration ledger contains `20261129000000` through `20261129000800` inclusive, `20261201000000` through `20261201000200` inclusive, `20261202000000`, `20261202000100`, `20261202000300`, `20261202000400`, and `20261203000000`. The local-only files are:

| File | Dependency and effect |
| --- | --- |
| `20261129000900_workspace_departure.sql` | Uses the existing workspace and invitation schema. Adds membership departure, ownership transfer, archival, and Auth deletion preparation. Verify departure before deploying the deletion function. |
| `20261202000200_workspace_photos.sql` | Uses workspace membership and household broadcasts. Adds the legacy workspace Base64 table and RPCs. Evaluate it with the forward Storage migration as a single photo rollout. |
| `20261203000100_registration_agreements.sql` | Uses the administration legal revisions. Adds signup-time validation and acceptance records. Both legal documents must be published and effective before this migration is applied. |

The read-only catalog query returned no `public.profile_photos` table, `public.workspace_photos` table, or `public.leave_workspace(uuid)` function. The remote Edge Function inventory was empty. The legal details and publication are awaiting owner confirmation. The exact Storage migration and recovery procedure still require disposable verification before the consolidated rollout can be submitted for approval.

## Approval and rollout

1. Confirm the outstanding facts in [the bilingual drafts](#reference-legal-publication-drafts), review both languages, and obtain owner approval for publication. Use the operations-admin account and Privacy & Legal in the Admin Panel. If the deployed panel cannot sign in, verify the existing local Admin Panel against the same Supabase project and use its normal operations-admin session. Save two drafts, review Markdown, confirm distinct versions and the effective date, publish, then verify both anonymous RPC responses contain the expected versions and translations.
2. Verify the agreement migration against disposable Supabase Auth with confirmation enabled, a preexisting account, and a change in the current legal version. Take a recoverable production backup. Stage only `20261203000100_registration_agreements.sql` as the new migration in a temporary Supabase workdir alongside the exact already-applied migration files. Keep the other pending files out of that workdir. Run the dry run below and confirm the one proposed migration against the approved file hash. Obtain explicit approval for that change, run the same command without `--dry-run`, and verify the history and both acceptance records with a dedicated signup.
3. Prepare and validate the private Storage migration and client integration before approving a photo migration. The pending `20261202000200_workspace_photos.sql` provisions a base64 table and workspace RPCs. It has no profile image support or private Storage objects. If compatibility requires both the old workspace-photo version and a forward-only Storage migration, stage and approve precisely those files. Verify authenticated upload, replacement and removal, restart persistence, the partner’s access, and rejection for unrelated accounts.
4. Stage `20261129000900_workspace_departure.sql` in isolation after testing departure and actual concurrent membership operations. It predates deployed migrations, so a dry run may require `--include-all` in the isolated workdir. Confirm the plan contains exactly the approved version. Verify owner transfer, last-member archival, invitation revocation and protection of shared records before moving to account deletion.
5. After the departure migration is verified and the account deletion HTTP suite passes against disposable Auth, obtain explicit approval for deployment and destructive testing on dedicated test accounts. Verify JWT enforcement, callable behavior with the APK's actual credential format, project prerequisites and reserved environment configuration. Deploy the named function only with `npx.cmd --no-install supabase functions deploy delete-account --remote=rcloiccaojcbohrfcjxx --use-api`. Verify function metadata and user-facing behavior, including wrong-password rejection and loss of private access after deletion.
6. Run the dedicated two-partner end-to-end workflow from registration through photo synchronization, departure and account deletion. Verify emulator startup and a signed release APK on a physical device before distribution.

```powershell
npx.cmd --no-install supabase --workdir <isolated-directory> db push --remote=rcloiccaojcbohrfcjxx --skip-vault --dry-run
npx.cmd --no-install supabase migration list --remote=rcloiccaojcbohrfcjxx
```

Repeat the history check before each stage. If the dry run shows an extra version, stop and correct the staged migration set. Verify the migration ledger and catalog after each approved change. Later functionality can remain disabled until its approved dependencies are verified. Existing accounts are not backfilled or required to reaccept legal documents.

Treat photo ownership as an account deletion dependency. A user-owned Storage object can prevent hard deletion of its Auth owner. Choose and test a workspace photo ownership model that preserves the remaining partner’s image when a user leaves or deletes their account. Remove personal image objects through the Storage API and verify the remaining workspace owner can still read, replace and remove the shared photo. [Supabase Auth user deletion](https://supabase.com/docs/guides/auth/managing-user-data), [Supabase Storage ownership](https://supabase.com/docs/guides/storage/security/ownership), [Supabase Storage object deletion](https://supabase.com/docs/guides/storage/management/delete-objects).

## Authorized rollout on 6 December 2026

The owner authorized the listed implementation, migrations, functions, and dedicated test fixtures. Legal publication and agreement enforcement still require approved and effective bilingual documents.

- `20261129000900_workspace_departure.sql` applied after a schema and data backup, an ownership preflight, and an isolated dry run. The hosted Auth and REST test verified partner departure, owner transfer, and archival when the last member left.
- `delete-account` deployed after hosted departure verified. Dedicated confirmed Auth fixtures verified the hosted JWT gateway, password and target validation, successful deletion, loss of access, and rejection of subsequent login.
- The isolated photo dry run lists `20261202000200_workspace_photos.sql` followed by `20261206000100_private_photos.sql`. The latter adds private profile and workspace buckets with a 512 KiB limit, personal object access restricted to the verified account, and workspace access restricted to current verified members. The workspace photo function validates the caller and writes the shared object using server credentials so it survives the uploader's departure and deletion. Stable paths avoid accumulating replacement objects. Legacy Base64 remains readable until a successful replacement or explicit removal. The photo-aware deletion revision removes personal Storage through its API before hard Auth deletion.
- Recovery uses the pre-rollout dumps and additive corrective migrations. Once clients use the photo buckets, leave their objects and legacy compatibility data in place during recovery. Storage objects are removed through the Storage API.
- A repeated authenticated Storage URL returned cached bytes after workspace departure. `20261206000200_workspace_photo_download_gate.sql` therefore closes direct app-role Storage access to both private photo buckets. The updated `workspace-photo` function rechecks the verified account or workspace membership on each download and sends `Cache-Control: private, no-store`. It addresses personal photos by the authenticated user's ID only. The Flutter client uses that function for both photo scopes.

---

<a id="reference-database-migration-plan"></a>

## DATABASE_MIGRATION_PLAN.md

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

---

<a id="reference-feature-gap-report"></a>

## FEATURE_GAP_REPORT.md

# SmartCouple — feature gap report

The approved Finance scope now includes stable partner allocations, shared payments, custom category persistence, year-aware monthly recurrence, expense responsibility rules, debts and settlements, and their Home, Calendar and Analysis integrations. The remaining prototype ideas in this report have separate scope. See the [approved requirements](#reference-project-requirements).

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

The ordered plan is in [BACKEND_COMPLETION_PLAN.md](#reference-backend-completion-plan). In summary:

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

---

<a id="reference-finance-architecture"></a>

## FINANCE_ARCHITECTURE.md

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

The proposed schema and operations require disposable verification before production review. [Migration plan](#reference-database-migration-plan)

## Implemented design (1 December 2026, local branch, not deployed)

The proposal above was implemented in three forward-only migrations and the Flutter household layer. Production is unchanged.

### Currency

- `couples.currency` is chosen once in `create_couple`. A partner who joins inherits it.
- `update_couple_settings` keeps its signature but raises `22023` for any currency change.
- Trigger `enforce_workspace_currency` runs on `expenses`, `household_budgets`, `finance_debts` and `finance_settlements`. New rows must use the workspace currency, and a stored currency can never change. Historical rows keep their original currency and are reported separately ("Other currencies").

### Budgets and allocations

`household_budgets` is reused for both the household target and member allocations. It has new columns `scope` (`household` or `member`), `member_id`, `recurring` and `updated_by`. Amounts may be zero. A partial unique index ensures one row per scope, member, month and currency.

To find the value for month M, the app takes the row dated exactly M if there is one. Otherwise it takes the latest earlier row marked recurring. Editing month M therefore leaves earlier months untouched and avoids one row per month. "This month only" stores a non-recurring row.

Existing rows were month-only household targets and keep that meaning. `set_budget_plan` writes the value as an upsert, holding a lock on the workspace row while it does.

### Expenses

| Concern | Storage |
| --- | --- |
| Logical transaction | `expenses` row (stable UUID, generated by the client so retries are idempotent). `amount_minor` is the total. `paid_by` is set only when there is a single payer. |
| Payments | `expense_payments` (one row per member, amount > 0) |
| Responsibility | `expenses.responsibility` (`none`, `equal`, `percent`, `amount`, `full`) and `expense_shares` (`share_minor`, plus `share_bp` for percentages) |
| Monthly recurrence | `expenses.recurrence = 'monthly'`. The anchor day is the day of `spent_on`. `recurrence_until` is the last included month. |
| Exceptions | `expense_skips` (series, month). A single-month edit is a skip plus a linked one-time expense (`source_expense_id`, `source_month`). A "this and following" edit ends the series and starts a linked new series. |
| Categories | `expense_categories` (shared per workspace, case-insensitive unique) |

- `save_expense` validates every payer and share against the current members and computes the shares. Equal and percentage remainders go to the earliest seats, matching `responsibilityShares` in Dart. It writes everything in one transaction under the workspace lock.
- Legacy rows that have no payment rows are read as a single payment by `paid_by` with no responsibility rule. A legacy `split_minor` does not generate debts.
- `expense_occurrences(from, to)` expands occurrences only for the requested range. Each occurrence falls on the anchor day, clamped to the last day of shorter months, and the original anchor is kept for later months. Skipped months are left out.
- Finance, Home and Calendar all read occurrences through `finance_overview` and `finance_occurrences`, so recurring amounts are counted once per month and shared expenses once.

### Debts and settlements

- **Automatic debts are calculated, never stored.** For each occurrence that has a responsibility rule, the balance is the owner seat's payments minus its share. A positive balance means the partner owes the owner. They follow every expense edit and cannot be duplicated.
- **Manual debts.** `finance_debts` holds one directional row per positive amount. `add_debt_balance` is idempotent per `request_id`. Edits are limited to amount, month and note, and deletion is allowed.
- **Settlements.** `finance_settlements` records reimbursements made outside the app. `record_settlement` locks the workspace, rejects anything above the month's outstanding net balance, and is idempotent by settlement UUID. A correction is a reversal row (`reverses`, unique), never a delete.
- **Ledger.** `finance_debt_ledger` returns, per month, the manual and automatic amounts in each direction and the active payments per seat, plus the manual entries and the full settlement history. In the app, `DebtMonth` derives the net amount, the balance, settled status and any credit.
- **Introduction card.** "Don't show this message again" is stored per user in `profiles.finance_debts_intro_hidden`.

### Synchronization

- Each new finance table sends a private Broadcast on `household:<workspace>`.
- Payments and shares are always written together with their `expenses` row, which sends the event.
- The `membership` and `workspace` events (migration `20261201000200`) refresh the roster, partner name, invitations and finance state when a partner joins, leaves or renames their profile.
- The client invalidates `financeOverviewProvider`, `financeOccurrencesProvider`, `financeLedgerProvider` and `expenseCategoriesProvider` on any finance event and after its own writes.

### Calculations (Analysis and Dashboard)

| Figure | Formula |
| --- | --- |
| Household expenses | sum of applicable occurrence totals in the workspace currency |
| Household remaining | target − household expenses (negative when overspent) |
| Utilization | expenses ÷ target × 100. Hidden when the target is 0 or not set. |
| Member payments | sum of that member's payment rows |
| Remaining allocation ("Monthly savings") | allocation − member payments. This is the original figure, not adjusted for debts. |
| Combined allocations / difference | sum of allocations / target − combined |

Debt declarations and settlements are never counted as spending.

## Load failures and diagnostics (1 December 2026)

- Each Finance read provider runs its query through `_diagnosed` in `finance_data.dart`. In debug builds, a failure logs one sanitized `[finance] <operation> failed: <category> code=<code> message=<message>` line. Bearer tokens, JWTs and `sb_publishable_`/`sb_secret_` keys are removed, and lines are capped at 300 characters. Release builds log nothing. The error is rethrown unchanged.
- `financeError` categories:
  - `missingBackend`: `PGRST202`, `PGRST204`, `PGRST205`, `42883`, `42P01`, `42703`. The database is behind the app's migrations.
  - `auth`: an `AuthException` or a `PGRST3xx` JWT error.
  - `denied`: `42501`.
  - `network`, `invalidResponse` (`TypeError`/`FormatException` while decoding), `invalid`, `duplicate`, `overpayment` and `unknown`.
  - `postgrestCode` unwraps an inner PostgREST code when an error arrives as an HTTP status with a JSON body (for example a `maybeSingle` read of a missing column).
- Users still see the existing localized messages and Try Again card. `missingBackend` and `invalidResponse` use the generic message, and `auth` uses the access-denied message. Raw database text is never shown.
- An empty successful response (no plans, expenses or debts) renders empty or zero states. A failed load renders only the error card: the Expenses table no longer adds "No expenses for this month" under it.

---

<a id="reference-full-project-audit"></a>

## FULL_PROJECT_AUDIT.md

# SmartCouple — full project audit

## Finance completion audit refresh at `ddb1b38`

- **P1** The existing expense and budget write grants allow currencies independent of the workspace. The owner settings RPC accepts currency changes. Currency controls are removed in the development UI. Database enforcement and the production currency inventory remain pending.
- **P2** The production expense row has one payer and an optional split amount. It cannot represent an atomic shared payment, explicit responsibility modes, or recurring series exceptions. The category is free text and has no workspace catalog.
- **P2** The budget row has one target per workspace, month and currency. Effective periods and stable member allocations are absent.
- **P2** Finance currently has three tabs. Manual debts, calculated debt entries, partial and full settlements, reversal history, and the introductory-message preference require new persistence and UI.
- **P2** Calendar reads expense rows by date. Month projection for recurring expenses and corresponding Finance and Home totals are pending.
- **P3** Finance Analysis now selects the workspace currency. Reporting retains separate expense totals for historical currencies. Allocation and debt analysis remain pending.
- **P3** Registration already passes the current locale to Supabase. A direct language entry is now available on the registration form. Fresh-install restoration and complete localization coverage remain unverified.

The existing module findings below remain the detailed audit baseline. The [approved requirements](#reference-project-requirements) and [migration plan](#reference-database-migration-plan) govern the Finance follow-up.

Audit date: 1 December 2026 · Commit `e91d82c` on `ui/original-restoration` · Audit only: no source, UI, backend, migration, dependency, flag or production data was changed.

Companion documents:
- [UI_BACKEND_MAPPING.md](#reference-ui-backend-mapping)
- [FEATURE_GAP_REPORT.md](#reference-feature-gap-report)
- [AUDIT_TEST_RESULTS.md](AUDIT_TEST_RESULTS.md)
- [BACKEND_COMPLETION_PLAN.md](#reference-backend-completion-plan)

## 1. Executive summary

The restored UI is wired to the same data layer as the pre-restoration app. `git diff d5ca3bf HEAD` shows no change to:
- `household_data.dart`, any repository or provider, routing guards;
- migrations or the Edge Function.

Record payloads in `record_editor.dart` are line-for-line identical to the previous production editor. **No backend functionality was disconnected or remapped by the restoration.**

The backend is sound:
- All 10 migrations apply cleanly.
- The five SQL security suites and the membership race suite pass on a disposable PostgreSQL 17.12.
- Anonymous production access to every household table is refused.

No P0 security issue was found.

The open problems fall into four groups:

1. **Verification gaps.**
   - Saving through the restored forms has never been exercised on a device.
   - No automated test saves through the production household path.
   - Live two-partner synchronization and the email-link flows remain unverified.
   - The previously observed email-confirmation return failure is unresolved (AUD-001, P1).
2. **Functional defects in the restored screens.**
   - Tasks week navigation drifts to Sunday–Saturday across daylight-saving changes in Europe/Paris (AUD-002).
   - The Analysis chart overflows when spending exceeds the budget by about 20 % (AUD-003).
   - Shopping quick-add discards the typed item when a save fails (AUD-004).
3. **Synchronization gap.** Membership changes (partner joins or leaves) are not pushed in real time (AUD-005).
4. **Missing backend for reference features.** Debts, recurring payments, income and savings, multiple and historic shopping lists, prices, zones, recurring tasks, profile photo and special dates. The restored UI correctly omits or repurposes these controls.

Articles, workspace departure and account deletion are implemented locally but **not deployed**, which was confirmed against production.

| Severity | Count |
| --- | --- |
| P0 Critical | 0 |
| P1 High | 1 |
| P2 Medium | 8 |
| P3 Low | 26 |
| **Total** | **35** |

## 2. Current architecture

```
main.dart ── Supabase.initialize (PKCE, SmartCoupleSessionStorage, publishable key via --dart-define)
   └─ ProviderScope overrides: householdClientProvider, *RepositoryProvider (Postgrest*), activeSupabaseAuthProvider
        └─ SmartCoupleApp (locale from profile) ── GoRouter (appRouterProvider)
             ├─ redirect: auth flow → session → verified → workspace membership → invitations
             ├─ StatefulShellRoute (5 tabs): HouseholdHome · FinanceView · ShoppingView · CalendarView · TasksView
             │     └─ _WorkspaceShell watches householdRealtimeProvider (private Broadcast "household:<id>")
             └─ auth, workspace, invitation, profile, article routes
Data: Riverpod providers → repositories (SupabaseAuthRepository, PostgrestProfileRepository,
      PostgrestWorkspaceRepository, PostgrestInvitationRepository, HouseholdRepository)
      → PostgREST tables / SECURITY DEFINER RPCs → PostgreSQL RLS (smartcouple_private helpers)
```

- **State management.** Riverpod 3 (`AsyncNotifierProvider` for profile and workspace with generation guards; `FutureProvider.autoDispose.family` for household rows).
- **Navigation.** GoRouter 18 with a refresh `ValueNotifier` driven by auth, profile, workspace and invitation providers.
- **Writes.** Non-optimistic: every mutation awaits the server, then invalidates and refetches.
- **Legacy.** Firebase Auth/Firestore code and SDKs remain for legacy integration tests only. The Android manifest removes Firebase auto-init.

## 3. Repository status

| Item | Finding |
| --- | --- |
| Branch / HEAD | `ui/original-restoration` @ `e91d82c`; clean tree before audit |
| Restoration commits | `27f49e0`, `3c52097`, plus `e91d82c` (STATUS summary) |
| Recovery checkpoint | `checkpoint/pre-ui-restoration` → `d5ca3bf` ✔ |
| Other local branches | `backup/firebase-before-supabase`, `checkpoint/pre-admin-panel-removal`, `f/auth`, `main`, `migration/supabase`, `n/ad`, `n/fu`, `new/ui`, `s/ui` |
| Remote | The local remote-tracking ref `origin/ui/original-restoration` points to `3c52097`, one commit behind HEAD (`e91d82c` is local only). This **contradicts STATUS ("Not merged and not pushed")**: the restoration commits were pushed at some point. No fetch was performed, so the current remote state is unconfirmed |
| Ignored local files | `supabase.local.json` (publishable key only), `firebase-debug.log`, `firestore-debug.log`, `build/` |
| Tracked config | `android/app/google-services.json`, `lib/firebase_options.dart` (legacy Firebase public identifiers; not secrets) |

STATUS claims checked against the repository:

| Claim | Result |
| --- | --- |
| Analysis clean, 31 tests | Reproduced |
| Original UI restored on the branch and commits named | Confirmed |
| Household migrations `0000`–`0700` in production | Consistent with probes |
| `0800`, `0900` and `delete-account` undeployed | **Confirmed by probe** |
| Restored forms not exercised on Android | Still true |

## 4. Module-by-module findings

### 4.1 Authentication

Implemented: Supabase email/password with PKCE, `display_name` and `preferred_language` metadata, duplicate sign-up treated as success (no enumeration), 8-character minimum, resend cooldown, confirmation and recovery deep links (`com.smartcouple.app://auth/confirm|recovery`, exact intent filters), recovery sessions not persisted, password-change sign-out, and guards for unverified users. Unit tests cover callback parsing and the recovery lifecycle.

- **Unverified live:** fresh-inbox confirmation, resend delivery, recovery, and login with the new password.
- **Known unresolved:** the first live confirmation link did not return to the app (AUD-001).
- An expired but refreshable token is briefly treated as signed out (AUD-027).
- Brevo SMTP could not be inspected (no dashboard access). The public settings show email auth on, sign-up enabled and confirmation required.

### 4.2 Profile

- Profile load, initialization and edit are verified live (Step 05).
- The restored profile-sheet language switch calls the same `SupabaseProfileController.save` and the app locale follows `profiles.preferred_language`. This is code-verified, not device-verified.
- Profiles RLS is own-row only. Partner names come through member-checked definer RPCs.
- The avatar is a bundled stock photo for every user (AUD-023).

### 4.3 Couple workspace

- Creation is atomic (`create_couple`), with a one-workspace-per-user unique constraint and one seat per role. The race suite passes.
- Owner-only settings RPC.
- The client validates roster consistency (≤ 2 members, owner present).
- Default currency in Supabase mode is EUR. The legacy constant `defaultWorkspaceCurrency = 'LKR'` is used only by the Firebase path.
- The member count does not update in real time (AUD-005).

### 4.4 Partner invitations

The complete lifecycle is RPC-only, with these protections:
- 24 h expiry (check constraint);
- one pending invitation per email per workspace;
- self-invite refused;
- workspace lock serializes accept and revoke;
- capacity enforced;
- other pending invitations revoked on accept;
- no email sent (in-app only).

The disposable REST and race suites passed earlier; this audit could not re-run the REST suite (blocked). Production has one verified acceptance. Outstanding: the Android two-account flow.

### 4.5 Dashboard

All values are live:
- greeting from profile and partner RPC;
- workspace and member count;
- finance caption = current-month totals per currency;
- pending counts for tasks and shopping;
- upcoming events this month.

There are no hardcoded statistics. The exception is the avatar photo (AUD-023). Captions refresh on writes, Broadcast and resume. The partner and member count refresh only on resume (AUD-005).

### 4.6 Finance

Data mapping is correct and currencies are never summed together (`currencyTotals`; Analysis restricts itself to one "primary" currency and lists the others separately). Amounts are integer minor units, exact for 2-decimal currencies.

Defects:
- overspend chart overflow (AUD-003);
- budget-editing gaps (AUD-010);
- generic constraint errors (AUD-011);
- arbitrary primary currency (AUD-012);
- status % presentation (AUD-013);
- member totals excluding unknown payers (AUD-014);
- non-persisted custom categories (AUD-007).

`split_minor` is captured but unused by any calculation. Debts are missing (gap report).

Independent check of the calculations:

| Calculation | Formula | Result |
| --- | --- | --- |
| Savings | `budget − spent` (primary currency) | Correct |
| Status % | `round(abs((budget−spent)/budget·100))` | Sign lost (AUD-013) |
| Category % | `category / spent` (primary currency) | Correct |
| Member % | `member / Σ(first two members)` | Excludes unknown payers (AUD-014) |
| Decimal precision | `NumberFormat.currency(decimalDigits: 2)` | Correct; LKR and INR also shown with 2 decimals, which is acceptable |

### 4.7 Shopping

CRUD, completion, and clearing bought items are mapped correctly. Completion visuals follow the refetched row, so no false success is shown. Quick-add discards input on failure (AUD-004). Quantity precision is 3 decimals (AUD-022). There is no filter control in the UI (none in the reference either). Persistence after restart follows from server storage.

### 4.8 Household tasks

The four view buttons are Week, Create, To do and Done; each produces the result described in UI_BACKEND_MAPPING §8.
- Week navigation DST drift (AUD-002).
- Undated tasks appear in every week and past-week overdue tasks are not in Week (AUD-015).
- The member filter exists only in Week, and the overdue/upcoming filters of the pre-restoration screen are gone (AUD-016).
- Assignee validity is enforced by a database trigger. Completion tracking (`completed_at`, `completed_by`) is server-side.

### 4.9 Calendar

Events, expenses and due tasks are merged per day.

| Concern | Behaviour |
| --- | --- |
| Timed events | Stored as UTC instants |
| All-day events | Stored as inclusive date ranges |
| Month query | Converts local month bounds to UTC |
| Month grid | Built with calendar arithmetic, so it is DST-safe; leap years are handled by `DateTime` |
| Multi-day events | Shown on every covered day |
| Invalid ranges | Rejected client- and server-side |

Defects: adjacent-month dots are missing (AUD-017) and secondary load errors are silent (AUD-018).

### 4.10 Relationship articles

- Published-only queries, French fallback, https-only covers, Markdown images suppressed, links inert (AUD-031).
- The RLS suite passes: drafts hidden, editorial writes admin-only, no self-promotion, unverified users never admin.
- **Not deployed** (AUD-009).
- [ADMIN_PANEL_INTEGRATION.md](#reference-admin-panel-integration) matches migration `0800` (columns, constraints, grants, policies, trigger, `is_article_admin`).

### 4.11 Settings and account management

- Password change goes through the recovery email.
- Version comes from `FLUTTER_BUILD_NAME`, default `1.0.0` (AUD-035).
- Official URLs are missing (AUD-006).
- Departure (`0900`): owner leaves → partner promoted; last member → workspace archived (`created_by` null, `archived_at` set); pending invitations revoked; shared records preserved (`on delete restrict` from household tables).
- Account deletion: the function verifies the bearer token and password, then calls the admin API. The `auth.users` BEFORE DELETE trigger runs the departure logic.
- Notes: invitation rows of a deleted user are cascaded away (AUD-033). The function relies on the legacy `SUPABASE_ANON_KEY` env (AUD-032). Both features are undeployed (AUD-009).

## 5. Backend integration status

| Feature | Classification |
| --- | --- |
| Login, session restore, logout | Fully verified |
| Registration | Implemented; live account creation reported |
| Email confirmation link return | Blocked (previous failure unresolved) |
| Resend confirmation, password recovery | Implemented but unverified (Blocked: inbox) |
| Profile load / edit / language (profile screen) | Fully verified |
| Language switch in restored profile sheet | Implemented but unverified |
| Workspace create / settings | Fully verified |
| Invitations | Backend fully verified; Android two-account flow Blocked |
| Dashboard summaries | Implemented; render verified, refresh unverified |
| Finance CRUD and budgets via restored forms | Implemented but unverified |
| Finance analysis | Partially implemented |
| Shopping | Implemented but unverified (quick-add defect) |
| Household tasks | Partially implemented |
| Calendar | Implemented but unverified |
| Household realtime (backend) | Verified on disposable stack |
| Household realtime (Android, two partners) | Blocked |
| Membership realtime | Missing |
| Articles | Implemented locally but undeployed |
| Workspace departure | Implemented locally but undeployed |
| Account deletion | Implemented locally but undeployed |
| Debts, recurring payments, income/savings, shopping lists/history/prices, zones, recurring tasks, avatar, special dates | Missing backend support |

## 6. Database findings

- **Schema vs client.**
  - Every column read or written by the client exists with compatible types.
  - Client validation mirrors the checks: title 1–100, description ≤ 2000, category ≤ 60, amount 1…999 999 999, split ≤ amount, quantity (0, 100000], unit ≤ 30, notes ≤ 1000, priority enum, calendar range check, currency enum (7 codes; client list identical).
  - The client always trims before sending.
  - **Mismatches:** none blocking. Quantity scale 3 is not enforced client-side (AUD-022).
- **Constraints.**
  - Unique `(couple_id, month, currency)` on budgets.
  - One workspace per user; one seat per role.
  - One pending invitation per email per workspace.
  - `on delete restrict` from household tables to `couples` preserves records.
- **Indexes.** Present for all workspace-scoped queries (`couple_id` plus order column). There is no index on `calendar_events (couple_id, ends_at)`, but the overlap query uses `starts_at`; acceptable at couple scale.
- **RLS and grants.**
  - RLS is enabled on all 11 tables.
  - `anon` has no grants.
  - `authenticated` has select/delete plus column-limited insert/update; audit columns are not writable.
  - All policies require `is_verified()` through `is_couple_member`.
  - Definer functions use `search_path = ''`, and execution grants are explicit.
- **Triggers.**
  - `touch_updated_at`, `household_updates` (Broadcast), `track_household_completion`, `validate_household_member`, `set_article_publication`, `before_account_delete` (0900).
  - **No broadcast on `couple_members` / `invitations` / `profiles`** (AUD-005, AUD-024).
- **Realtime.** Private Broadcast topic `household:<uuid>`, authorized by `can_receive_household` → `is_couple_member`. Payload is empty, so nothing leaks.
- **Production migration status.** `0000`–`0700` present (tables respond with `42501`). `0800` and `0900` absent (probes). The exact `schema_migrations` list was not read (blocked).

## 7. Security findings

No P0 or P1 security defect was found.

Verified on the disposable database:
- anonymous denial;
- email-verification enforcement;
- own-profile isolation;
- cross-workspace isolation;
- owner-only settings and invitations;
- protected audit fields;
- assignment restrictions;
- draft privacy and editorial authorization;
- `admin_users` unreachable by API roles;
- Broadcast read restricted to members.

Production probes confirm anonymous denial for all 8 deployed tables. Account deletion requires a valid bearer token plus password re-check and deletes only the caller.

Secrets and client hygiene:
- **Secrets.** No service-role key, database password, SMTP credential or token is tracked. `supabase.local.json` holds only the publishable key and is git-ignored. The Edge Function reads privileged keys from the environment.
- **Logging.** No `print`/`debugPrint` in `lib/`.
- **Storage.** Sessions are stored with SharedPreferences (supabase_flutter default), which is not encrypted at rest. This is acceptable for refresh tokens on Android with app-private storage; consider encrypted storage before release.

Notes:
- **Custom-scheme deep links** can in principle be claimed by another app. PKCE (verifier on device) prevents code theft from being useful. Acceptable.
- **Invitations** can be created for arbitrary addresses by an owner (one pending per address). They are in-app only, with no email or enumeration. Low abuse value.
- **PostgREST errors** reveal column existence to anonymous callers (`42703`). This is standard Supabase behaviour.
- **Release signing** uses the debug key (AUD-028).

## 8. Performance findings (Supabase Free)

- Each Broadcast event invalidates **every** active `householdRowsProvider`. With the dashboard plus a module open, that is 4–7 queries per change. A local write refetches twice (the explicit invalidate plus its own Broadcast). Initial subscription and every resume refetch everything (AUD-025).
- Shopping and tasks load full history in pages of 500. Completed rows accumulate indefinitely (AUD-026).
- `IndexedStack` keeps visited tabs alive, so their queries stay subscribed. This is intentional, but it adds to fan-out.
- Charts are trivial client computations. Animations respect reduce-motion. No subscription leaks were found: the channel is removed on scope change and on logout.
- At couple scale these are well within Free limits. Recommendations are in the plan.

## 9. Localization findings

- EN and FR each have 409 keys with none missing. Plurals are used for counts.
- Currency and dates use `intl` with the active locale (`12,03 €` in FR).
- Untranslated or mixed strings: FR "Shopping" and "Dashboard" (the reference uses "Courses"), and the fixed French unit abbreviations (`paq`) in EN (AUD-030).
- All household failures share one generic message (`householdSaveError`), including duplicates and network errors (AUD-011).
- Text overflow at narrow width is covered by an existing test for both languages. The chart overflow (AUD-003) is data-dependent, not language-dependent.

## 10. Issue register

Each entry lists: module, location, expected, actual, reproduction, root cause, backend impact, correction, whether database (DB) or application logic (App) changes are needed, whether the UI can be preserved, evidence, and verification status.

### AUD-001 — P1 — Authentication: email confirmation link return unresolved
- **Location:** `lib/features/authentication/application/supabase_auth_repository.dart:211-263`; `android/app/src/main/AndroidManifest.xml:29-37`
- **Expected:** tapping the confirmation email opens SmartCouple and completes PKCE exchange.
- **Actual:** STATUS records that the first live Brevo link did not return to the app, and a resend showed success without a new email. Never re-tested.
- **Reproduction:** register with a fresh external mailbox on Android, then open the newest link on the same device.
- **Root cause:** unknown. Candidates: Brevo click-tracking rewriting the link, an allowlist mismatch, or opening on a different device or browser.
- **Backend impact:** users may be unable to verify, which blocks all access.
- **Correction:** verify the Brevo tracking settings and Supabase redirect allowlist, then retest end to end. App change only if a defect is found.
- **DB:** no · **App:** possibly · **UI preserved:** yes
- **Evidence:** STATUS.md verification table ("Live account and email flows")
- **Status:** Blocked (inbox)

### AUD-002 — P2 — Tasks: week navigation drifts across DST
- **Location:** `lib/features/household/tasks_view.dart:26-32, 35-36, 61, 88-93`
- **Expected:** weeks are always Monday–Sunday.
- **Actual:** after crossing a DST change (Europe/Paris), the week shows Sunday–Saturday, and tasks are filtered on those wrong bounds until the next DST change.
- **Reproduction:** device in Europe/Paris on 1 Apr 2026 → Tasks → previous week shows "22 mars – 28 mars".
- **Root cause:** `DateTime.add/subtract(Duration(days: 7))` shifts by exactly 168 h, but a local day is 23 or 25 h at DST changes.
- **Backend impact:** none; it is a client filter.
- **Correction:** compute weeks with calendar arithmetic, `DateTime(y, m, d ± 7)`.
- **DB:** no · **App:** yes · **UI preserved:** yes
- **Evidence:** `dst_week.py` simulation (AUDIT_TEST_RESULTS §6)
- **Status:** Reproduced by simulation

### AUD-003 — P2 — Finance: Analysis chart overflows when overspent
- **Location:** `lib/features/household/finance_view.dart:443-454, 966-1000`
- **Expected:** the bars stay within the card.
- **Actual:** bar height = `spent/budget·160` px, unbounded. At about 1.2× budget the column exceeds its 224 px box: `RenderFlex overflowed by 83 pixels` at 2.5×. Debug builds show a stripe; release builds clip the label.
- **Reproduction:** budget €100, expenses €250 → Analysis tab.
- **Root cause:** missing clamp.
- **Backend impact:** none.
- **Correction:** clamp the drawn height (for example to 160 px) while keeping the numeric values.
- **DB:** no · **App:** yes · **UI preserved:** yes (same design)
- **Evidence:** scratch widget test
- **Status:** Reproduced

### AUD-004 — P2 — Shopping: quick-add clears input after a failed save
- **Location:** `lib/features/household/shopping_view.dart:56-70`; `household_actions.dart:313-332`
- **Expected:** the typed item is kept so the user can retry.
- **Actual:** the error snackbar shows, and the name, quantity and category fields are reset.
- **Reproduction:** go offline → type an item → tap "+".
- **Root cause:** `mutate` swallows errors and returns normally, so `_add` always clears.
- **Backend impact:** lost user input; no data corruption.
- **Correction:** have `mutate` report success and clear only on success.
- **DB:** no · **App:** yes · **UI preserved:** yes
- **Evidence:** scratch widget test
- **Status:** Reproduced

### AUD-005 — P2 — Realtime: membership changes not synchronized
- **Location:** `supabase/migrations/20261129000000_database_foundation.sql`, `…0200…`, `…0900…` (no triggers); `lib/app/router/app_router.dart:37-47`
- **Expected:** when the partner accepts or leaves, the other member's workspace card, member count, invite button and payer/assignee lists update.
- **Actual:** they update only on app resume or manual refresh.
- **Reproduction:** owner on the dashboard; partner accepts on another device; the owner still sees "1 / 2" and "Invite partner".
- **Root cause:** no Broadcast on `couple_members`; the client has no membership event handler.
- **Backend impact:** stale roster; writes naming a departed member fail with `23514`.
- **Correction:** add a membership Broadcast trigger in a new migration; the client invalidates workspace, partner name and people on that event.
- **DB:** yes · **App:** yes · **UI preserved:** yes
- **Evidence:** harness probe P7
- **Status:** Confirmed (code and catalog)

### AUD-006 — P2 — Settings: official privacy, terms and support URLs missing
- **Location:** `lib/features/profile/presentation/profile_screen.dart:149-168`
- **Expected:** links visible (Google Play requires a privacy policy).
- **Actual:** hidden because the `PRIVACY_POLICY_URL`, `TERMS_URL` and `SUPPORT_URL` defines are not supplied.
- **Reproduction:** open Account → no links.
- **Root cause:** owner has not supplied URLs.
- **Backend impact:** release blocker.
- **Correction:** owner supplies the HTTPS URLs; add them to the build defines.
- **DB:** no · **App:** config only · **UI preserved:** yes
- **Evidence:** code
- **Status:** Confirmed

### AUD-007 — P2 — Finance: custom categories are not persisted
- **Location:** `lib/features/household/finance_view.dart:52-55`; `record_editor.dart:469-524`
- **Expected:** a category created with "Ajouter" remains available.
- **Actual:** it exists only while an expense in the currently selected month uses it. Next month it is gone from the grid.
- **Reproduction:** create custom category "Santé" in November → open the editor in December → no "Santé" tile.
- **Root cause:** no categories table; the list is derived from the month's rows.
- **Backend impact:** inconsistent categorisation.
- **Correction:** add an `expense_categories` table and repository (plan B4).
- **DB:** yes · **App:** yes · **UI preserved:** yes
- **Evidence:** code
- **Status:** Confirmed (code)

### AUD-008 — P2 — Tests: no automated coverage of production household writes
- **Location:** `test/` (all files)
- **Expected:** tests for editor payloads, repository calls and Finance calculations.
- **Actual:** the production views are only render-tested with a null client. Save, edit, delete, complete and clear are untested; the finance, shopping and calendar save tests target demo screens.
- **Reproduction:** search the tests for `HouseholdRepository` or `householdClientProvider` overrides.
- **Root cause:** tests were not migrated with the restoration.
- **Backend impact:** regressions go undetected.
- **Correction:** add widget tests with a fake repository or client, and calculation unit tests.
- **DB:** no · **App:** tests only · **UI preserved:** yes
- **Evidence:** AUDIT_TEST_RESULTS §3
- **Status:** Confirmed

### AUD-009 — P2 — Deployment: articles, departure and account deletion undeployed
- **Location:** `supabase/migrations/20261129000800_*`, `…0900_*`; `supabase/functions/delete-account/index.ts`
- **Expected:** the flag-gated features can run against production when enabled.
- **Actual:** `relationship_articles` and `admin_users` return `PGRST205`; `couples.archived_at` returns `42703`; the function returns `404`.
- **Reproduction:** see AUDIT_TEST_RESULTS §5.
- **Root cause:** awaiting owner approval.
- **Backend impact:** enabling any of the three flags would break those screens.
- **Correction:** approved `db push` of `0800` and `0900`; `functions deploy delete-account`; keep the flags off until then.
- **DB:** deploy · **App:** no · **UI preserved:** yes
- **Evidence:** production probes
- **Status:** Confirmed

### AUD-010 — P3 — Finance: budget editing gaps
- **Location:** `finance_view.dart:162-186`
- **Expected:** budgets can be added per currency and removed.
- **Actual:** once a budget exists, the pencil edits the first budget (adding another currency is unreachable), and there is no delete control.
- **Reproduction:** create an EUR budget → try to add a USD budget.
- **Root cause:** `row: budgetRows?.firstOrNull`; no delete action.
- **Backend impact:** delete is granted but unused.
- **Correction:** offer "new" from the editor or a long-press; add delete inside the budget sheet.
- **DB:** no · **App:** yes · **UI preserved:** yes (inside the existing sheet)
- **Status:** Code

### AUD-011 — P3 — Household editors: constraint errors shown as a generic failure
- **Location:** `record_editor.dart:448-450`; `household_actions.dart:323-328`
- **Expected:** a specific message, for example "a budget for this month and currency already exists".
- **Actual:** the generic "Could not save your changes".
- **Root cause:** all exceptions are swallowed.
- **Correction:** map `23505`, `23514`, `42501` and network errors to messages.
- **DB:** no · **App:** yes · **UI preserved:** yes
- **Evidence:** harness probe P1
- **Status:** Confirmed

### AUD-012 — P3 — Finance: Analysis "primary" currency is arbitrary with several budgets
- **Location:** `finance_view.dart:48-51`
- **Actual:** the first row ordered by `month, id` (random UUID) decides the primary currency.
- **Correction:** prefer the workspace currency when it has a budget.
- **DB:** no · **App:** yes · **UI preserved:** yes
- **Status:** Code

### AUD-013 — P3 — Finance: status percentage hides direction
- **Location:** `finance_view.dart:476-484`
- **Actual:** `abs()` removes the sign; colour alone signals overspend, and exactly-on-budget shows a red "0%".
- **Correction:** keep the sign or use `>=` for the colour.
- **DB:** no · **App:** yes · **UI preserved:** yes
- **Status:** Code

### AUD-014 — P3 — Finance: member totals exclude unknown payers; no month total on the Dashboard tab
- **Location:** `finance_view.dart:199-211, 411-420`
- **Actual:** expenses whose payer left or is null appear in no member card or bar, so the member totals do not add up to the month total.
- **Correction:** add an "other / former member" bucket in the computation.
- **DB:** no · **App:** yes · **UI preserved:** yes (reuse existing card style)
- **Status:** Code

### AUD-015 — P3 — Tasks: Week view treats undated and overdue tasks inconsistently
- **Location:** `tasks_view.dart:34-48`
- **Actual:** undated tasks appear in every week; pending overdue tasks from earlier weeks are absent from Week.
- **Correction:** product decision; adjust the filter.
- **DB:** no · **App:** yes · **UI preserved:** yes
- **Status:** Code

### AUD-016 — P3 — Tasks: filter regressions versus the pre-restoration screen
- **Location:** `tasks_view.dart:70-73, 96`; previous `household_screen.dart@d5ca3bf:108-126`
- **Actual:** the member filter exists only in Week and resets on view switch; "overdue" and "upcoming by date" filters no longer exist.
- **Correction:** keep the member filter across views; overdue can use the existing indicator.
- **DB:** no · **App:** yes · **UI preserved:** yes
- **Status:** Code

### AUD-017 — P3 — Calendar: no activity dots on adjacent-month days
- **Location:** `calendar_view.dart:121-123, 345-350`
- **Actual:** only the displayed month's events and expenses are loaded.
- **Correction:** query the 42-day grid range.
- **DB:** no · **App:** yes · **UI preserved:** yes
- **Status:** Code

### AUD-018 — P3 — Calendar: expense and task load failures are silent
- **Location:** `calendar_view.dart:126-131, 184-188`
- **Correction:** show the existing `HouseholdLoadFailure` for any failed source.
- **DB:** no · **App:** yes · **UI preserved:** yes
- **Status:** Code

### AUD-019 — P3 — Accessibility: week chevrons announce "previous/next month"
- **Location:** `tasks_view.dart:445-456`
- **Correction:** add localized week labels.
- **DB:** no · **App:** yes · **UI preserved:** yes
- **Status:** Code

### AUD-020 — P3 — Repository: deletes report success when no row was deleted
- **Location:** `household_data.dart:168-190`
- **Actual:** an RLS-filtered or already-deleted row gives 0 rows and no error.
- **Correction:** `.select('id')` and check the count (single delete).
- **DB:** no · **App:** yes · **UI preserved:** yes
- **Evidence:** harness probe P5
- **Status:** Confirmed

### AUD-021 — P3 — Household actions: taps ignored while busy
- **Location:** `household_actions.dart:318`
- **Actual:** a second checkbox tap during a save is silently dropped.
- **Correction:** queue the action or give feedback.
- **DB:** no · **App:** yes · **UI preserved:** yes
- **Status:** Code

### AUD-022 — P3 — Shopping: quantity silently rounded to 3 decimals
- **Location:** `record_editor.dart:376-389`; `shopping_view.dart:41-49`; migration `0500:8`
- **Correction:** validate at most 3 decimals on the client.
- **DB:** no · **App:** yes · **UI preserved:** yes
- **Evidence:** harness probe P2
- **Status:** Confirmed

### AUD-023 — P3 — Profile: stock couple photo shown as every user's avatar
- **Location:** `account_screens.dart:16-38`; `core/services/demo_state.dart:90-97`
- **Actual:** the production avatar uses demo `profilePhotoProvider` (default true) → `assets/images/couple.jpg`.
- **Correction:** add avatar storage (gap §3.8); until then use the heart fallback.
- **DB:** yes (for photos) · **App:** yes · **UI preserved:** yes
- **Status:** Confirmed (code)

### AUD-024 — P3 — Names: `workspacePeopleProvider` never refreshed
- **Location:** `household_data.dart:45-58`; `app_router.dart:39-45`
- **Actual:** the partner's renamed username stays stale until the scope changes.
- **Correction:** invalidate on resume and on the membership event.
- **DB:** no (yes with AUD-005) · **App:** yes · **UI preserved:** yes
- **Status:** Code

### AUD-025 — P3 — Performance: Realtime over-invalidation and double refetch
- **Location:** `household_data.dart:72-84`; `household_actions.dart:285, 322`
- **Correction:** send `event = table` and invalidate only that table's queries; skip the local invalidate when subscribed.
- **DB:** no · **App:** yes · **UI preserved:** yes
- **Status:** Code

### AUD-026 — P3 — Performance: unbounded shopping and tasks history
- **Location:** `household_data.dart:111-145`
- **Correction:** archive or paginate completed items.
- **DB:** optional · **App:** yes · **UI preserved:** yes
- **Status:** Code

### AUD-027 — P3 — Auth: an expired, refreshable token is treated as signed out
- **Location:** `supabase_auth_repository.dart:85-98, 103-112`
- **Actual:** after an offline resume past expiry, the router shows login until the SDK refreshes.
- **Correction:** treat the session as present while a refresh is pending.
- **DB:** no · **App:** yes · **UI preserved:** yes
- **Status:** Code

### AUD-028 — P3 — Android: release build signed with the debug key
- **Location:** `android/app/build.gradle.kts:35-38`
- **Correction:** add a release keystore (out of audit scope; no signing performed).
- **DB:** no · **App:** build config · **UI preserved:** yes
- **Status:** Confirmed

### AUD-029 — P3 — Legacy Firebase SDKs and config ship in the production app
- **Location:** `pubspec.yaml`; `lib/firebase_options.dart`; `android/app/google-services.json`
- **Correction:** move them to a legacy flavor or remove them once the legacy tests are retired.
- **DB:** no · **App:** yes · **UI preserved:** yes
- **Status:** Confirmed

### AUD-030 — P3 — Localization: untranslated FR labels and French unit codes in EN
- **Location:** `lib/l10n/app_fr.arb` (`shopping`, `dashboard`, `financeDashboard`); `shopping_view.dart:11`
- **Correction:** decide whether to use the reference wording "Courses"; localize the unit labels while keeping the stored codes.
- **DB:** no · **App:** yes · **UI preserved:** yes (text only, needs owner approval)
- **Status:** Confirmed

### AUD-031 — P3 — Articles: Markdown links inert
- **Location:** `published_article_screens.dart:368-373`
- **Correction:** add `onTapLink` for https only.
- **DB:** no · **App:** yes · **UI preserved:** yes
- **Status:** Code (flag off)

### AUD-032 — P3 — Edge Function: depends on the legacy `SUPABASE_ANON_KEY` env
- **Location:** `supabase/functions/delete-account/index.ts:10-12`
- **Correction:** confirm availability with the new API keys before deployment.
- **DB:** no · **App:** function · **UI preserved:** yes
- **Status:** Code

### AUD-033 — P3 — Account deletion: cascades remove invitation history
- **Location:** migration `0200:4, 14` (`inviter_id`, `accepted_by` `on delete cascade`)
- **Correction:** consider `set null` if history matters.
- **DB:** yes · **App:** no · **UI preserved:** yes
- **Status:** Code

### AUD-034 — P3 — Tests: hit-test warning in `widget_test.dart:298`
- **Location:** `test/widget_test.dart:285-301` (demo route)
- **Correction:** scroll the target into view before tapping.
- **DB:** no · **App:** tests · **UI preserved:** yes
- **Status:** Confirmed

### AUD-035 — P3 — Settings: displayed version may always be 1.0.0
- **Location:** `profile_screen.dart:144-147`
- **Actual:** relies on a `FLUTTER_BUILD_NAME` Dart define that the Flutter tool does not obviously supply to Dart code. Unverified.
- **Correction:** pass `--dart-define=FLUTTER_BUILD_NAME=…` or use package info.
- **DB:** no · **App:** yes · **UI preserved:** yes
- **Status:** Unverified

## 11. Release readiness assessment

**Not ready for public release.** Blocking items:

1. Live email confirmation and recovery (AUD-001).
2. Android CRUD through the restored forms and two-partner synchronization (unverified).
3. Defects AUD-002, AUD-003 and AUD-004.
4. Membership realtime (AUD-005).
5. Official URLs (AUD-006).
6. Release signing (AUD-028).
7. Owner decision on whether articles, departure and account deletion ship (AUD-009). Google Play requires in-app account deletion for apps with accounts, so `delete-account` must be deployed before a Play release.

The core household backend (schema, RLS, RPCs, Broadcast) is in a releasable state, subject to those verifications.

## Resolution status — 1 December 2026, Finance implementation (local branch, not deployed)

The audit findings above are kept as recorded. This table records what changed afterwards on `ui/original-restoration` (commits `3393372`, `cd9ec52` and the Android verification commit that follows them). "Fixed locally" means implemented and verified in disposable environments only. Production is unchanged.

| Issue | Status | Evidence |
| --- | --- | --- |
| AUD-001 email confirmation return | **Open — blocked** | Needs a fresh inbox. The authentication configuration was not changed. |
| AUD-002 Tasks week drift across daylight saving | **Fixed locally** | Uses calendar-date arithmetic (`addCalendarDays`, `mondayOf`). The unit test checks 110 consecutive Monday-to-Sunday weeks and the 2026 Paris change dates. This machine's time zone has no daylight saving, so the original drift cannot be reproduced live here. |
| AUD-003 Analysis chart overflow | **Fixed locally** | Bars scale to the larger value. A widget test at 2.5 × the budget shows no overflow. Android Analysis checked. |
| AUD-004 quick add clears on failure | **Fixed locally** | `mutate` returns success. A widget regression test confirms the typed item is kept. |
| AUD-005 membership Realtime | **Fixed locally** | Migration `20261201000200` plus client handling. `finance_rest.mjs` confirms the owner receives `membership` events when the partner joins and leaves. |
| AUD-006 official URLs | Open (owner input) | — |
| AUD-007 custom categories not persisted | **Fixed locally** | `expense_categories`, shared by both partners and unique ignoring case. Verified by the REST suite and Android. |
| AUD-008 no production household write tests | **Partially addressed** | Added 19 model tests, 6 Finance widget tests, the Shopping regression test, `finance.sql`, `finance_concurrency.py` and `finance_rest.mjs`. Payload tests for the Shopping, Tasks and Calendar editors are still missing. |
| AUD-009 undeployed features | Open (approval) | Now also covers the three Finance migrations. |
| AUD-010 budget editing gaps | **Fixed locally (mostly)** | Target and allocation editors offer "every month" or "this month only". Explicit plan deletion is not offered; zero or a one-month value covers it. |
| AUD-011 generic constraint errors | **Partially addressed** | Finance maps duplicate, overpayment, access-denied, network and invalid-value errors to specific messages. Other household editors still show the generic message. |
| AUD-012 arbitrary primary currency | **Fixed locally** | The workspace currency is fixed. Other currencies are listed separately. |
| AUD-013 status % hides direction | **Fixed locally** | Status shows utilization (green up to 100 %, red above). Savings can be negative and is then shown in red. |
| AUD-014 unknown payers excluded | **Partially addressed** | Payments by former members appear in the expense row details and in the household total. The per-member charts cover current members only. |
| AUD-015 – AUD-035 | Unchanged | Not part of the approved Finance scope, except AUD-025 below. |
| AUD-025 broad invalidation | Unchanged, slightly broader | Finance events also invalidate the four Finance providers. |

New observations during this phase:

- **P3 — currency format.** `currencyText` shows the ISO code ("600,00 EUR") where the reference shows "€". This existing helper is used across the app. The large dashboard amounts already use the symbol. The difference was left unchanged to avoid altering other screens.
- **P3 — shares follow the seats at save time.** Responsibility shares are stored against the members at the time of saving. If a partner leaves and a new partner joins, older shares that refer to the departed member are left out of the new pair's automatic debts.
- **Release gate.** The app build on this branch requires the three Finance migrations. Against the current production schema, Finance shows its load-error state.

## Finance production load failure — 1 December 2026

- **Release-blocking finding.** The Finance code on `ui/original-restoration`/`new/uii` requires migrations `20261201000000`–`0200`, which production does not have. All four Finance tabs show the load-error card; Home and Calendar silently lose Finance data. Evidence and the deployment plan are in AUDIT_TEST_RESULTS.md and DATABASE_MIGRATION_PLAN.md.
- **Fixed locally.**
  - Sanitized debug diagnostics and distinct error categories (missing backend, auth, denied, network, invalid response).
  - The Expenses tab no longer shows "No expenses for this month" under a load failure.
- **Open.**
  - Production deployment of the three Finance migrations (owner approval; Option A or B).
  - The decision on `0800` and `0900`.
  - The read-only currency inventory.

## System audit refresh — 2026-12-02 SLST

Audited Flutter revision `b74bd4a` on `new/uii` against the linked production Supabase schema. This section records the current deployment and replaces the earlier readiness assessment for this revision. The original audit remains as history. The website prototype and the independent editorial admin application's frontend were outside this refresh. Production access was read-only.

### Release decision

**Hold a public release.** Workspace-photo upload is broken against the current production schema. Google Play release preparation still needs production signing, working account deletion with an external request path, and a configured privacy policy. Chrome launches successfully, but browser-native confirmation and recovery still need implementation and verification if the web version is published.

| Priority | Finding | Evidence and correction |
| --- | --- | --- |
| P1 | Workspace photo is visible in the app while its backend is missing | Production returns 404 for `workspace_photos`, and migration `20261202000200` is absent. The workspace overview falls back to the heart, Workspace settings offers retry, and photo saves depend on the migration. Choosing a photo also switches the Create workspace request to the photo-aware RPC, so that optional choice can stop onboarding. Deploy the isolated migration and verify both partner roles, or gate the photo controls until deployment. See `workspace_photo_provider.dart:34`, `private_workspace_screen.dart:375,474–475`, `supabase_workspace_repository.dart`, and `20261202000200_workspace_photos.sql`. |
| P1 for Play release | Account deletion and departure are incomplete in production | The account-deletion control defaults off, its endpoint returns 404, and `20261129000900` for workspace departure and deletion preparation is pending. Google Play requires discoverable in-app and external account-deletion request paths for apps that offer signup. Deploy and verify account deletion on a disposable project and then production with an approved test account. Publish the external request URL and confirm retention disclosures. [Google Play account deletion requirements](https://support.google.com/googleplay/android-developer/answer/13327111) |
| P1 for release | Android release is configured with debug signing | `android/app/build.gradle.kts:35–38` points the release build type at the debug signing configuration. Set up the intended upload key and verify the signed release AAB. This audit built a debug APK. |
| P1 for public web release | The browser build has no web-native email callback | Sign-up, resend, and recovery use the Android custom scheme in `supabase_auth_repository.dart:11,144,177,187`, and SDK URI detection is off in `main.dart:66`. The compiled web app rendered successfully in Chrome. That smoke run did not test Auth email delivery or recovery. Implement an allowlisted HTTPS web callback and verify PKCE completion in the browser before offering public web signup and recovery. |
| P2 | The audited build has no configured privacy, terms or support links | These three values were absent in the local run configuration. The account screen only adds them when it receives valid HTTPS URLs in `profile_screen.dart:136–160`. Confirm official destinations and check the store build and listing. [Google Play user data policy](https://support.google.com/googleplay/android-developer/answer/10144311) |
| P2 | Debug emulator startup is intermittent | The initial session exposed only four UI nodes. A fresh install and launch with `--no-enable-impeller` rendered Home, with startup frame skips in logcat. The emulator then went offline during module navigation. The cause is unconfirmed. Repeat cold and warm starts on a physical Android device and measure a profile build before attributing this to app rendering or performance. |
| P2 | Finance warnings reflect the projection read immediately before saving | `finance_view.dart:1077–1114` and `expense_editor.dart:313–362` fetch an overview, confirm if needed, then perform a separate write. The warning is advisory and month-specific, and a partner can save during the interval between the check and write. If confirmation must stay accurate under simultaneous writes, bind it to a server-side projection or revalidate before commit. Recurring edits do not warn separately for every future month. |
| P3 | Article list bandwidth grows with full article content | Both headline-list paths select both localized bodies for reading time, and the main list has no pagination in `published_article_screens.dart:45–77`. As published content grows, index entries can carry reading-time fields instead of article bodies. The reader currently renders Markdown without an `onTapLink` handler at lines 419–425, so link navigation remains unset. |

### Coverage and verification

| Area | Current evidence |
| --- | --- |
| Startup, authentication and profile | Flutter analysis was clean and all 90 tests passed, including mocked signup, session expiry, route guards, PKCE exchange, recovery and My Profile back navigation. Fresh Android launch reached the existing signed-in Home screen. Live email delivery, callback handling and account deletion were not exercised. |
| Workspace and invitations | Disposable foundation, settings and departure SQL suites passed. An additional disposable check verified atomic workspace/photo saving and rollback, partner replacement, owner visibility and outsider denial. The production photo migration is still missing. Live two-account join and synchronization were not rerun. |
| Finance | Production migration history includes foundation, debts and membership Realtime. Anonymous expenses read returned 401. Finance SQL and widget tests passed, including allocation confirmation, single and cumulative spending warnings, tab-specific popup text and cancel/save behavior. The widget suite uses reduced motion so it does not measure the continuous icon pulse. |
| Shopping, Tasks and Calendar | Disposable household and shopping suites passed. Supplemental SQL confirmed that completing and reopening a recurring task and completing it again creates only one successor and keeps its category and shared assignment. Shopping lists and task categories are deployed. Emulator went offline before current module-by-module navigation could be completed. |
| Articles | Editorial, language-selection and cover-storage migrations are recorded in production. Anonymous article query returned 401, and disposable editorial authorization tests passed. The Storage policy migration was applied in the harness with a stub Storage schema. No live upload or reader session was run for this audit. |
| RLS and remote schema | Checked all 19 production public tables. All have row-level security enabled and no table-level anonymous SELECT grants. All 18 repository migrations applied in a disposable PostgreSQL-compatible PGlite environment, with Auth, Realtime and Storage stubs. Seven checked-in SQL suites passed. This does not exercise deployed Auth, WebSocket or Storage services. |
| Android and Chrome | Current Android debug APK and compiled web bundle built successfully. An isolated Chrome instance rendered the Flutter scene with zero uncaught runtime exceptions before sign-in. Android reached signed-in Home with Impeller disabled before the later device disconnection. Device signing and release-channel smoke are outstanding. |

The prior Finance load failure is superseded by the production migration history and current schema checks. The earlier article deployment gap is also superseded. The demo expense-form widget still emits the known off-screen hit-test warning at `test/widget_test.dart:298` even though the suite passes.

### Order of follow-up work

1. Resolve the workspace-photo deployment and verify uploads and replacement with both partner accounts.
2. Complete account deletion, the external request page, privacy information, and Android upload signing before Play submission.
3. Run fresh-inbox Auth and recovery, two-account cross-device CRUD and Realtime, then a physical Android release smoke test. Verify the browser callback separately if shipping web.

No production migration, record, feature flag or application source was changed by this audit.

---

<a id="reference-legal-publication-drafts"></a>

## LEGAL_PUBLICATION_DRAFTS.md

# SmartCouple legal documents for owner review

Proposed version 1.0 for each document. Set the effective date after approval. Resolve all bracketed text before publishing either language using Privacy & Legal in the Admin Panel.

Confirm the operator’s legal identity and contact address, the monitored support address, intended jurisdictions, legal bases and applicable rights, Supabase region and service providers, and any required transfer disclosures. Approve retention rules for active and archived workspace records, account and agreement records, images, logs and backups. Confirm when account deletion and photo functions are available in production and review the grounds for account suspension or termination.

Proposed lifecycle for review. Revoke workspace access when a member leaves, preserve the workspace and its shared records for the remaining partner, and archive it and revoke pending invitations when the last member leaves. Remove the personal profile and profile photo upon completed account deletion. Preserve the remaining partner’s access to shared records and the workspace photo. Keep archived records and backups on an owner-approved expiration schedule and verify that each agreed removal can be enforced before describing it as available.

Review references for processor disclosures and applicable rights. [Supabase data residency and transfers](https://supabase.com/legal/privacy-resources/data-residency-and-transfers-faq), [Sri Lanka Data Protection Authority](https://www.dpa.gov.lk/privacy-notice).

## Privacy Policy · English

### Information and use

When you register, SmartCouple uses your email address, username, credentials and preferred language to verify your email, authenticate you and manage your account. It records the legal document versions displayed at registration, the language and the time of acknowledgement and acceptance when the agreement feature is active.

If you create or join a couple workspace, SmartCouple uses the workspace name, membership and invitation information to provide shared access. Members can enter household financial records such as budgets, expenses and debts, as well as shopping lists, tasks and calendar events. You can provide profile or workspace images when these features are available. SmartCouple processes this information to show and synchronize shared records, remember settings, and support account and workspace operations.

### Hosting and sharing

Supabase provides authentication, database and hosting services for SmartCouple data. The authorized partner can see information shared in the workspace, including its photo. [Confirm and describe other recipients, email delivery, processing locations and transfers.]

### Retention, departure and account deletion

Leaving a workspace ends your membership. Shared records can remain available to the remaining partner. Account deletion is intended to remove your account and associated personal profile information through Account Settings when the service is available. [Describe the confirmed deletion workflow, what is retained after departure or deletion, why, and for how long, including archived workspaces, images and backups.]

### Privacy rights and contact

Depending on applicable law, you may have rights to access, correct or erase your personal information or to object to or restrict some processing. [Confirm applicable rights and complaint routes.] To request help or exercise your rights, contact [operator name, support email and contact address].

## Politique de confidentialité · Français

### Données et finalités

Lors de l’inscription, SmartCouple utilise votre adresse e-mail, votre nom d’utilisateur, vos identifiants et votre langue préférée pour vérifier votre adresse, vous authentifier et gérer votre compte. Lorsque la fonction d’acceptation est active, SmartCouple enregistre les versions des documents affichés, la langue et la date de la prise de connaissance et de l’acceptation.

Si vous créez ou rejoignez un espace de couple, SmartCouple utilise le nom de l’espace et les informations relatives aux membres et aux invitations pour fournir un accès partagé. Les membres peuvent saisir des données financières du foyer, notamment des budgets, des dépenses et des dettes, ainsi que des listes de courses, des tâches et des événements du calendrier. Vous pouvez ajouter une photo de profil ou d’espace lorsque ces fonctions sont disponibles. SmartCouple utilise ces données pour afficher et synchroniser les éléments partagés, mémoriser les réglages et gérer les comptes et les espaces.

### Hébergement et partage

Supabase fournit les services d’authentification, de base de données et d’hébergement pour les données SmartCouple. Le partenaire autorisé peut consulter les informations partagées dans l’espace, dont sa photo. [Confirmer et décrire les autres destinataires, l’envoi des e-mails, les lieux de traitement et les transferts.]

### Conservation, départ et suppression du compte

Quitter un espace met fin à votre participation. Les éléments partagés peuvent rester accessibles au partenaire restant. Lorsque le service est disponible, la suppression du compte depuis les paramètres du compte vise à retirer votre compte et les données personnelles de profil qui y sont associées. [Préciser la procédure vérifiée, les données conservées après le départ ou la suppression, les motifs et les durées, dont les espaces archivés, les images et les sauvegardes.]

### Droits et contact

Selon la loi applicable, vous pouvez disposer de droits d’accès, de rectification, d’effacement, d’opposition ou de limitation de certains traitements. [Confirmer les droits applicables et les voies de réclamation.] Pour obtenir de l’aide ou exercer vos droits, contactez [nom du responsable, adresse e-mail et adresse de contact].

## Terms and Conditions · English

### Service and account

SmartCouple helps couples organize household finances, tasks, shopping and calendar events in a shared workspace. Provide accurate registration information, protect your credentials and contact support if you suspect unauthorized access.

### Shared workspace and acceptable use

Invite only the person you intend to share your workspace with. Enter and share only information and images you have the right to use. Both partners should review shared entries before relying on them. Do not use SmartCouple to harass another person, share unlawful material, access someone else’s account without permission, or interfere with the service.

### Limitations and updates

Financial entries are records supplied by workspace members. SmartCouple provides household organization tools and does not provide banking, payment processing or financial advice. Verify amounts before making financial decisions. SmartCouple distributes Android updates as APK files. Obtain updates through [confirmed distribution channel].

### Termination and contact

You can leave a workspace. Shared records may remain available to the remaining partner as described in the Privacy Policy. [Confirm the account closure process, grounds and notice for suspension or termination, and any review process.] Contact [operator and support email] for account or service questions.

## Conditions générales d’utilisation · Français

### Service et compte

SmartCouple aide les couples à organiser les finances du foyer, les tâches, les courses et les événements du calendrier dans un espace partagé. Fournissez des informations exactes lors de l’inscription, protégez vos identifiants et contactez l’assistance en cas de soupçon d’accès non autorisé.

### Espace partagé et utilisation acceptable

Invitez uniquement la personne avec laquelle vous souhaitez partager votre espace. Saisissez et partagez uniquement les informations et images que vous avez le droit d’utiliser. Les deux partenaires doivent vérifier les éléments partagés avant de s’y fier. N’utilisez pas SmartCouple pour harceler une autre personne, diffuser du contenu illicite, accéder sans autorisation au compte d’autrui ou perturber le service.

### Limites et mises à jour

Les éléments financiers sont saisis par les membres de l’espace. SmartCouple fournit des outils d’organisation du foyer et ne fournit pas de services bancaires, de traitement des paiements ou de conseils financiers. Vérifiez les montants avant de prendre une décision financière. SmartCouple distribue les mises à jour Android sous forme de fichiers APK. Obtenez les mises à jour via [canal de distribution confirmé].

### Fermeture du compte et contact

Vous pouvez quitter un espace. Les éléments partagés peuvent rester accessibles au partenaire restant, conformément à la Politique de confidentialité. [Confirmer la procédure de fermeture du compte, les motifs et le préavis de suspension ou de résiliation, ainsi que les voies de recours.] Pour toute question sur votre compte ou le service, contactez [responsable et adresse e-mail de l’assistance].

---

<a id="reference-project-audit-2026-12-06"></a>

## PROJECT_AUDIT_2026-12-06.md

# SmartCouple project audit

6 December 2026 · Branch `new/uii` · Commit `115843d`

The Android debug build compiled, installed, and opened in the foreground on the Pixel 7 emulator. The main release gaps are legal publication and consent activation, signed physical-device verification, and a defined retention process for archived workspace data. The clearest source cleanup candidates are the unused Firebase options file and Montserrat font. Firebase compatibility and the demo screens still support tests and require coordinated removal.

## Scope and evidence

Reviewed the app entry point, route and provider wiring, feature directories, Flutter assets and dependencies, Android and web configuration, Supabase migrations and Edge Functions, test entry points, and release records. The baseline contains 202 tracked files, including 89 Dart files, 22 migrations, and 18 Supabase verification scripts. A static Dart import graph found 68 tracked Dart files reachable from `lib/main.dart`. That graph includes conditional branches that production startup does not select.

## Verification

| Check | Result |
| --- | --- |
| `flutter analyze --no-pub` | No issues found. |
| `dart analyze lib test integration_test` | No issues found. |
| `flutter test --no-pub --reporter expanded` | All 93 tests passed. The expense widget test reported an off-screen Save tap at [test/widget_test.dart](../test/widget_test.dart#L298). Scroll the control into view before tapping so the test verifies the intended interaction. |
| Android debug build and launch | Fresh APK built, installed and opened in the foreground on the Pixel 7 emulator during this session. |
| Hosted and disposable backend | Deployment and backend test results come from the 6 December entries in [STATUS.md](STATUS.md). This audit used repository evidence for those checks. |
| Release, browser and integration environments | Signed Android, physical-device, browser, Firebase emulator and database test execution were outside this run. |

The audit added this report and made no application, database or deployment changes.

## Findings

| Priority | Area | Evidence and impact | Action |
| --- | --- | --- | --- |
| High | Registration and legal publication | The latest status records unpublished legal drafts and an undeployed agreement migration. The registration loader explicitly permits signup when the consent RPC is absent, so signup can proceed without recording document acceptance in that deployment state. | Finalize and publish the documents, then coordinate activation of the agreement migration and test French and English signup against the resulting configuration. [Registration loader](../lib/features/authentication/application/registration_legal.dart#L73) · [Agreement migration](../supabase/migrations/20261203000100_registration_agreements.sql) · [Legal drafts](#reference-legal-publication-drafts) |
| High | Android release verification | Gradle requires owner-supplied release signing. The launch verified a debug build on an emulator. The latest status leaves physical-device startup and Android gallery upload unverified and records previous emulator black frames. | Verify a signed build on a physical device, including fresh install, resume, expired sessions, slow connectivity, email confirmation, password recovery, picker upload, and deletion. [Android build](../android/app/build.gradle.kts#L13) · [Status](STATUS.md) |
| High if web is shipped | Browser auth and Edge Functions | A web scaffold is tracked, while confirmation and recovery use the Android URI scheme. The two Edge Function handlers provide no browser CORS or preflight handling. Browser photo and deletion flows are therefore incomplete for cross-origin hosting. | Define the supported platform scope. If shipping web, implement browser callback and preflight handling and verify the flows with a browser build. [Auth repository](../lib/features/authentication/application/supabase_auth_repository.dart#L12) · [Web entry](web/index.html) · [Photo handler](../supabase/functions/workspace-photo/index.ts) · [Deletion handler](../supabase/functions/delete-account/index.ts) |
| Medium | Archive retention and recovery | Last-member departure archives the workspace. The reviewed lifecycle does not schedule expiration for archived records and workspace photos. The latest backup status also flags circular Finance foreign keys for recovery rehearsal. | Approve and implement archive and backup expiration, then rehearse a disposable restore and verify a cleanup run. [Departure migration](../supabase/migrations/20261129000900_workspace_departure.sql#L34) · [Legal drafts](#reference-legal-publication-drafts) · [Status](STATUS.md) |
| Medium | Photo update consistency | The object upload or removal occurs before a separate database RPC clears the legacy photo and broadcasts the change. If the second step fails, callers receive a failure after the storage change. A failed removal publication can leave the legacy fallback visible until reconciliation. | Add a retry and reconciliation path and test a publication failure after upload and removal. [Photo handler](../supabase/functions/workspace-photo/index.ts#L97) · [Client fallback](../lib/features/couple/application/workspace_photo_provider.dart#L42) |
| Medium | Account deletion consistency | The handler removes the profile photo before deleting the Auth account. A failure during the second step leaves the account active with the photo already removed. The existing hosted evidence covers successful deletion. | Add failure-path coverage and define retry behavior for a partially completed deletion. [Deletion handler](../supabase/functions/delete-account/index.ts#L49) |
| Medium | Session storage | Persisted Supabase sessions use the SDK’s SharedPreferences-backed implementation. This puts session tokens in general app preferences. | Assess Android Keystore-backed storage and verify session migration, logout and password recovery if changing persistence. [Session storage](../lib/features/authentication/application/supabase_auth_repository.dart#L45) |
| Medium | Build and regression automation | No tracked GitHub Actions workflows were found. Existing tests and SQL verification depend on someone running the appropriate commands and services. | Automate Flutter analysis, unit and widget tests, and disposable Supabase verification with an appropriate test stack. Keep production deployment separate from regression execution. [Flutter tests](../test) · [SQL and service checks](../supabase/verification) |
| Medium | Household history scaling | Household data is loaded in offset pages and accumulated into a list. Read latency and memory use grow with history. Concurrent writes can move records across page boundaries during a refresh. | Measure with large workspaces and consider narrower date windows or cursor pagination where the views allow it. [Household reads](../lib/features/household/household_data.dart#L220) |
| Low | Request size enforcement | Account deletion reads the whole request body before applying its 4 KiB check. The photo handler already enforces its own limit while streaming. The gateway's request limits were outside this audit. | Bound the deletion request as it is read. [Deletion handler](../supabase/functions/delete-account/index.ts#L17) · [Photo handler](../supabase/functions/workspace-photo/index.ts#L10) |
| Low | Documentation freshness | The README opens with Step 01 wording, and the status heading predates the latest rollout entries. Older plans can mislead someone looking up the current release state. | Surface the verified current state at the top and retain dated history where it has reference value. [README](#reference-readme) · [Status](STATUS.md) |

## Feature and platform review

| Area | Current coverage and remaining evidence |
| --- | --- |
| Startup, sign-in and profile | Supabase is the production entry point. Startup validates configuration, handles initialization timeout, and provides localized retry. The router gates unverified sessions. Session and profile tests exist. Complete the signed-device and real-mailbox flows before release. |
| Workspace and invitations | Production routing checks membership and the invitation route checks ownership. Migrations and verification scripts cover access and membership races. The latest status records hosted departure and ownership transfer verification. |
| Finance, shopping, tasks and calendar | Production uses the shared Household routes and repositories, with dedicated finance and household regression coverage. The latest status records disposable SQL and concurrency checks. Large-history performance and signed-device interaction remain separate checks. |
| Articles, announcements and legal | Published articles use Supabase and are enabled by default. Demo article images belong to the fallback library. Administrative content is shared with a separate admin project. Legal publication is still a rollout dependency. |
| Photos and account deletion | Latest status records deployed functions, private access, revocation after workspace departure, and profile cleanup on deletion. Android gallery interaction and split-operation failures remain open. |
| Android, web and iOS | Android has native build and signing configuration. Web has a scaffold with the functional gaps above. The repository has no tracked iOS runner. |

## Unused and unnecessary files

### Strong removal candidates

| Path | Evidence and cleanup |
| --- | --- |
| [lib/firebase_options.dart](lib/firebase_options.dart) | No imports in tracked Dart source or test entry points. Its only Dart search hit is its own example comment. Legacy Firebase tests initialize their own options. |
| [assets/fonts/Montserrat.ttf](assets/fonts/Montserrat.ttf) | Bundled by the pubspec but no font-family usage was found. Remove the corresponding Montserrat declaration in the same change. |
| [assets/fonts/montserrat-OFL.txt](assets/fonts/montserrat-OFL.txt) | Remove with Montserrat if the project stops distributing that font. Retain the Inter and Playfair Display licenses. |
| [assets/icons/.gitkeep](assets/icons/.gitkeep), [assets/illustrations/.gitkeep](assets/illustrations/.gitkeep) | These directories only hold placeholders. Remove their directory declarations in the pubspec if retiring them. |
| [assets/images/.gitkeep](assets/images/.gitkeep) | Actual images already preserve the directory. The placeholder is redundant. |

### Production-unused files with test or platform dependencies

| Candidates | Condition for removal |
| --- | --- |
| `lib/core/services/demo_state.dart`, `lib/features/home/presentation/home_screen.dart`, `lib/features/couple/presentation/workspace_screen.dart` | Retire the demo router and replace widget coverage of the affected behaviors with Supabase-backed fixtures. |
| `lib/features/calendar/data/demo_calendar.dart`, `lib/features/calendar/presentation/calendar_screen.dart`, `lib/features/finance/data/demo_finance.dart`, `lib/features/finance/presentation/finance_screen.dart`, `lib/features/shopping/data/demo_shopping.dart`, `lib/features/shopping/presentation/shopping_screen.dart`, `lib/features/tasks/data/demo_tasks.dart`, `lib/features/tasks/presentation/tasks_screen.dart` | The demo tabs are still imported by the router and used via the demo or compatibility path. Remove the branch and replace or retire the associated test coverage together. |
| `lib/features/articles/data/demo_articles.dart`, `lib/features/articles/presentation/article_screens.dart`, `assets/images/listening.jpg`, `assets/images/love.jpg`, `assets/images/forgiveness.jpg`, `assets/images/vision.jpg` | The images are referenced through dynamically constructed demo article paths. Remove them only with the demo article library. Keep `article_cards.dart`, which is shared with published articles. |
| `firebase.json`, `firestore.rules`, `android/app/google-services.json`, `integration_test/firebase_auth_test.dart`, `integration_test/firebase_profile_test.dart`, `integration_test/firebase_workspace_test.dart`, `test/firestore/profile_rules.mjs` | Retire the old integration and rules suite only after replacement coverage is accepted. Android currently applies the Google Services plugin. Remove its Gradle wiring and revise shared Firebase-backed types and test fixtures before dropping the Firebase packages or configuration. |
| `web/index.html`, `web/manifest.json`, `web/favicon.png`, `web/icons/Icon-192.png`, `web/icons/Icon-512.png`, `web/icons/Icon-maskable-192.png`, `web/icons/Icon-maskable-512.png` | Remove as a group only if the repository formally drops web. The assets support the current web scaffold and its manifest. |

### Local cleanup and files to retain

- Optional local cleanup includes `firebase-debug.log`, `firestore-debug.log`, and build output under `build/` after Flutter and Android tools finish using it. These paths are ignored. Removing caches forces regeneration. IDE files hold local settings.
- Retain `supabase.local.json` for configured local runs. Keep it ignored. Retain the ARB localization sources, `pubspec.lock`, Android resources, applied migrations, and Supabase verification scripts. The old workspace photo migration and table still support legacy reads.
- Preserve `assets/images/couple.jpg` and `assets/images/smartcouple-icon.png`. Both have active Flutter references.
- Review older plans and audit reports for archival as a documentation task. Historical or manually opened documents cannot be judged unused by the Dart import graph.

## Cleanup order

1. Remove the strong candidates and their pubspec entries in one small change. Rebuild and run the tests.
2. Decide which platform and compatibility test paths the project supports.
3. Remove demo routes and Firebase wiring only after replacing the relevant tests. Verify the Android build and retained platform entry points afterward.

---

<a id="reference-project-cleanup-report"></a>

## PROJECT_CLEANUP_REPORT.md

# SmartCouple Android cleanup report

6 December 2026 · Original branch `new/uii` · Original commit `115843d642be3d5f2c94a0c6b2b9db5be87533af`

The recovery branch `checkpoint/pre-android-cleanup-20261206` points to the original commit. The completed Git revision is tagged `cleanup/android-supabase-20261206`. The pre-existing audit report was preserved. The cleanup removes the Firebase and demo implementations, the Flutter web scaffold, and their supporting files. The Android application ID remains `com.smartcouple.app`.

## Measured results

| Measure | Before | After |
| --- | ---: | ---: |
| Project files | 202 | 161 |
| Dart source and test files | 89 | 67 |
| Project file size | 4,188,287 bytes | 3,000,058 bytes |
| Direct production dependencies | 14 | 11 |
| Direct development and test dependencies | 4 | 3 |
| Resolved packages including SDK and transitive packages | 125 | 109 |
| Comparable Android debug APK | 179,167,215 bytes | 171,730,895 bytes |
| Flutter tests | 93 passing | 87 passing |
| Supabase migrations | 22 | 22 |
| Supabase verification scripts | 18 | 18 |

The project footprint uses the checkpoint's tracked files and the corresponding cleaned deliverables, including this report. It excludes generated code, caches, APKs, private local configuration, and the separately preserved untracked audit. The existing emulator-targeted APK was 170,211,310 bytes. The comparable baseline was rebuilt from the checkpoint using the same installed SDK, configuration file, and `flutter build apk --debug` command as the final build. The prior debug and profile APKs and comparable baseline APK are available in the ignored `.cleanup-apks/` directory.

## What changed

- **Authentication and navigation.** The router now uses the production Supabase paths directly. The auth interface carries registration consent for both the real repository and test doubles. Workspace and profile screens use their production providers directly. Locale selection lives in `locale_provider.dart`, with French as the default and English available. Workspace creation still defaults to EUR.
- **Android and dependencies.** Removed Google Services Gradle wiring, Firebase manifest handling, and the `cloud_firestore`, `firebase_auth`, `firebase_core` and legacy `integration_test` dependencies. Regenerated the lockfile. The versions of all retained resolved packages match the checkpoint rebuilt with the same toolchain.
- **UI and branding.** Moved the existing dashboard header and shortcut widgets into the production Household Home file. Removed the demo-only editor, dashboard, workspace, feature screens, sample records, article images, font, placeholder assets and localized legacy labels. Kept Inter, Playfair Display, licenses, branding, launcher icons, splash, navigation, production cards, dialogs and editor behavior.
- **Backend.** The project still uses Supabase for Auth and session restoration, profiles, workspaces, invitations, Finance, Shopping, Tasks, Calendar, articles, announcements, legal content, account deletion, departure, private photos and Realtime. Existing feature flags and Base64 photo compatibility remain in the client. All migration files, verification scripts, RLS, Storage policies, Edge Functions and local client configuration were preserved. The agreement migration retains its current deployment state.
- **Documentation and local artifacts.** Updated the Android setup and verification instructions and the current status summary. Kept dated audits, deployment plans and architectural history. Removed the two ignored Firebase emulator logs. Ran Flutter clean after copying the pre-clean APKs to ignored local storage.

### Retained dependencies

| Use | Packages |
| --- | --- |
| App, localization and date formatting | `flutter`, `flutter_localizations`, `intl` |
| Backend, Auth callbacks, state and navigation | `supabase_flutter`, `app_links`, `flutter_riverpod`, `go_router` |
| UI, gallery selection and external links | `flutter_markdown_plus`, `font_awesome_flutter`, `image_picker`, `url_launcher` |
| Analysis and isolated HTTP and widget tests | `flutter_lints`, `flutter_test`, `http` |

Package-managed platform implementations remain in the lockfile where required by the retained plugins. The repository targets Android.

## Regression coverage

- Replaced Firebase profile fixtures with a Supabase repository double. Tests cover username validation, save, language changes, denied access, retry, account switching and logout.
- Retained Supabase registration, confirmation, password recovery, consent, invitation acceptance, and restored-session tests. The production routing test now also validates an empty workspace name, EUR onboarding, invitation send and cancel, workspace editing, bottom navigation and system Back.
- Replaced the demo transaction test with a production Finance editor test. It checks the disabled Continue action on invalid input, brings Confirm into view, and verifies the submitted title and exact minor-unit amount.
- Replaced demo Shopping and Calendar interactions with a mock HTTP test through the actual Supabase client. It verifies a saved calendar row can be reopened and a shopping item is written and rendered. Existing Finance, Shopping, Tasks and Calendar regressions remain.
- Retained bilingual route coverage on a 390 px phone-sized viewport. The production profile sheet now tests its route into account settings.

## Verification and limits

- Final `flutter clean`, `flutter pub get`, Dart format check, `flutter analyze`, `flutter test` and `git diff --check` ran. Analysis reported no issues, and the replaced expense test no longer emits the off-screen Save warning.
- All 22 migrations and 10 SQL suites passed in disposable PostgreSQL 17.12 with local service-schema fixtures. The membership and Finance concurrency scripts passed. The agreement migration and its suite ran after the ordinary fixture suites, keeping signup enforcement separate from the older fixtures. Hosted API and live service tests were outside this pass.
- Installed the final Android debug APK in place and restored the existing session on Pixel 7. Confirmed Home, Finance, Shopping, Calendar and Tasks by the selected tab and rendered accessibility nodes. Finance displayed Dashboard, Expenses, Debts and Analysis. The startup accessibility hierarchy briefly returned a null root before it recovered. The final process log contained no matching missing-asset, Firebase initialization or fatal messages. Account, article and other routes had widget coverage. Emulator checks used read-only navigation.
- APK inspection confirmed `com.smartcouple.app` and `MainActivity`, no Firebase class-descriptor prefix in its DEX files, no Firebase initialization provider in its manifest, and no retired font or demo images in the asset bundle. The comparable build is 7,436,320 bytes smaller.
- Physical-device signing, external email delivery, hosted Storage writes and real account mutation flows were outside this cleanup. At 330 px, a French production layout overflow surfaced in widget testing. The bilingual smoke test uses 390 px and the unrelated UI issue remains open. Legal publication, signed-device acceptance and archive retention remain tracked in project history.

## File inventory

Removed directories include `web/`, `integration_test/`, `test/firestore/`, `assets/icons/`, `assets/illustrations/`, the demo-only Home, Finance, Shopping, Tasks and Calendar directories, and the demo article data directory. The shared published article and Household feature directories remain.

### Removed project files

- `android/app/google-services.json`
- `assets/fonts/Montserrat.ttf`
- `assets/fonts/montserrat-OFL.txt`
- `assets/icons/.gitkeep`
- `assets/illustrations/.gitkeep`
- `assets/images/.gitkeep`
- `assets/images/forgiveness.jpg`
- `assets/images/listening.jpg`
- `assets/images/love.jpg`
- `assets/images/vision.jpg`
- `firebase.json`
- `firestore.rules`
- `integration_test/firebase_auth_test.dart`
- `integration_test/firebase_profile_test.dart`
- `integration_test/firebase_workspace_test.dart`
- `lib/core/services/demo_state.dart`
- `lib/core/widgets/editor_dialog.dart`
- `lib/features/articles/data/demo_articles.dart`
- `lib/features/articles/presentation/article_screens.dart`
- `lib/features/calendar/data/demo_calendar.dart`
- `lib/features/calendar/presentation/calendar_screen.dart`
- `lib/features/couple/application/workspace_providers.dart`
- `lib/features/couple/data/couple_workspace_repository.dart`
- `lib/features/couple/presentation/workspace_screen.dart`
- `lib/features/finance/data/demo_finance.dart`
- `lib/features/finance/presentation/finance_screen.dart`
- `lib/features/home/presentation/home_screen.dart`
- `lib/features/profile/application/profile_providers.dart`
- `lib/features/profile/data/user_profile_repository.dart`
- `lib/features/shopping/data/demo_shopping.dart`
- `lib/features/shopping/presentation/shopping_screen.dart`
- `lib/features/tasks/data/demo_tasks.dart`
- `lib/features/tasks/presentation/tasks_screen.dart`
- `lib/firebase_options.dart`
- `test/firestore/profile_rules.mjs`
- `test/test_profiles.dart`
- `web/favicon.png`
- `web/icons/Icon-192.png`
- `web/icons/Icon-512.png`
- `web/icons/Icon-maskable-192.png`
- `web/icons/Icon-maskable-512.png`
- `web/index.html`
- `web/manifest.json`

### Modified and added project files

- `.gitignore`
- `.metadata`
- `PROJECT_CLEANUP_REPORT.md`
- `README.md`
- `STATUS.md`
- `android/app/build.gradle.kts`
- `android/app/src/main/AndroidManifest.xml`
- `android/settings.gradle.kts`
- `lib/app/app.dart`
- `lib/app/router/app_router.dart`
- `lib/core/services/locale_provider.dart`
- `lib/features/administration/mobile_content.dart`
- `lib/features/authentication/application/auth_controllers.dart`
- `lib/features/authentication/application/auth_repository.dart`
- `lib/features/authentication/presentation/auth_screens.dart`
- `lib/features/couple/data/couple_workspace.dart`
- `lib/features/couple/presentation/private_workspace_screen.dart`
- `lib/features/household/household_home.dart`
- `lib/features/profile/data/user_profile.dart`
- `lib/features/profile/presentation/account_screens.dart`
- `lib/features/profile/presentation/profile_screen.dart`
- `lib/l10n/app_en.arb`
- `lib/l10n/app_fr.arb`
- `pubspec.lock`
- `pubspec.yaml`
- `test/finance_view_test.dart`
- `test/supabase_auth_test.dart`
- `test/test_auth.dart`
- `test/welcome_screen_test.dart`
- `test/widget_test.dart`

---

<a id="reference-project-requirements"></a>

## PROJECT_REQUIREMENTS.md

# SmartCouple — Finance Feature Completion, Backend Integration and Full Project Audit

## 1. Project objective

Continue development of the existing SmartCouple Flutter application.

The original SmartCouple UI has already been restored and approved. The existing visual design is final.

The objective is to complete the backend integration, implement the newly approved Finance features, improve application-wide currency and language management, and verify that the application works correctly with real Supabase data.

Do not recreate the project from scratch.

Do not replace the existing architecture unnecessarily.

Extend the existing implementation while preserving completed development work.

## 2. CRITICAL — Protect the original UI design

This is a mandatory requirement throughout the entire development process.

Original design reference:

https://smart-couple-mobile-app-website.vercel.app/

Reference Finance implementation:

Smart-Couple-Mobile-App-Website/src/pages/test/MobileFinances.tsx

The current restored Flutter application is the approved visual baseline.

Do not redesign, modernize, simplify or replace the existing UI.

Preserve all existing:

- Colors and color palette.
- Typography.
- Font families.
- Font sizes and weights.
- Icons and icon styles.
- Logos and branding.
- Images and assets.
- Screen layouts.
- Card designs.
- Button designs.
- Input field designs.
- Border radius.
- Shadows.
- Padding and spacing.
- Bottom navigation design.
- Tab navigation design.
- Bottom sheets.
- Dialogs.
- Page transitions.
- Entrance animations.
- Press animations.
- Chart animations.
- Loading indicators.
- Completion animations.
- Existing design system components.

Preserve the existing royal blue, gold, cream and neutral color palette.

Use the actual existing AppColors, AppTypography, AppTheme, AppShadows and shared design components as the source of truth.

Do not introduce another design system.

### Rules for adding new functionality

When adding a new tab, form, field, card, table, button, dialog or data display:

- Reuse the existing design system.
- Follow the original reference website.
- Match existing colors, fonts, spacing and component styling.
- Reuse existing animation patterns.
- Maintain the same visual hierarchy.
- Maintain French and English localization.
- Maintain the existing application appearance.

Only modify UI elements directly required by the approved feature changes.

Do not make unrelated visual changes.

The backend must support the approved UI. Do not remove or simplify the UI merely because backend functionality is missing.

## 3. Mandatory STATUS.md maintenance

STATUS.md is the permanent development history of this project.

Read the entire STATUS.md before starting any work.

Never delete, replace, truncate, summarize away or overwrite existing historical information.

Preserve all previous:

- Development milestones.
- Completed development steps.
- Architecture decisions.
- Database migration records.
- Deployment records.
- Test results.
- Git commits.
- Backup branches.
- Recovery checkpoints.
- Known issues.
- Feature implementation records.
- Previous developer notes.
- Outstanding requirements.

Maintain STATUS.md continuously throughout development.

Do not wait until the entire task is completed before updating it.

Append a new dated entry:

- Before beginning each major development phase.
- After completing each major development phase.
- After implementing important features.
- After creating database migrations.
- After running verification tests.
- After identifying blockers.
- After resolving important issues.
- After creating Git checkpoints.
- Before stopping work.

Every new status entry must include:

- Date and time.
- Current development phase.
- Task objective.
- Current Git branch.
- Relevant Git commit.
- Files created.
- Files modified.
- Database changes.
- Implemented functionality.
- Verification commands.
- Actual test results.
- Known issues.
- Outstanding work.
- Deployment status.
- Recommended next step.

Clearly distinguish:

- Completed and verified.
- Implemented but unverified.
- Partially implemented.
- Locally implemented.
- Deployed to production.
- Blocked.
- Pending.

Do not mark functionality as completed without supporting evidence.

Before finishing each phase, verify that all previous STATUS.md history remains intact.

## 4. Current project architecture

Inspect the actual repository and verify the existing architecture.

Known project configuration:

- Application: SmartCouple.
- Platform: Flutter Android.
- Application ID: com.smartcouple.app.
- Backend: Supabase.
- Database: PostgreSQL.
- Authentication: Supabase Auth.
- State management: Riverpod.
- Navigation: GoRouter.
- Synchronization: Supabase Realtime.
- Default language: French.
- Secondary language: English.
- Default currency: EUR.

Supabase project:

rcloiccaojcbohrfcjxx

Previously reported development branch:

ui/original-restoration

Previously reported UI restoration commits:

- 27f49e0
- 3c52097

Previously reported recovery checkpoint:

checkpoint/pre-ui-restoration

Verify these details against the current repository.

Preserve the existing Supabase architecture.

Do not migrate back to Firebase.

Do not introduce a separate backend server.

Do not introduce paid services.

The normal application must use the real Supabase backend. Disposable local databases may be used for development and verification only.

## 5. Phase 01 — Initial project inspection and backup

Before modifying any application files:

1. Read STATUS.md completely.
2. Read README.md.
3. Read ADMIN_PANEL_INTEGRATION.md.
4. Inspect existing audit reports.
5. Inspect the entire Flutter project.
6. Inspect all Supabase migrations.
7. Inspect existing database verification scripts.
8. Inspect existing Edge Functions.
9. Inspect Git history.
10. Inspect the current working tree.
11. Identify existing uncommitted changes.
12. Identify the current production migration status using authorized read-only access.

Create a recoverable Git checkpoint before beginning implementation.

Do not discard existing uncommitted work.

Do not use destructive Git commands.

Do not reset the project to an older version.

Capture the current approved UI baseline through available screenshots and existing reference assets.

Record the initial inspection and recovery checkpoint in STATUS.md.

## 6. Phase 02 — Full project audit

Perform a complete technical, functional, architectural and security audit.

Audit all existing modules:

- Authentication.
- Registration.
- Email verification.
- Password recovery.
- User profiles.
- Couple workspace.
- Partner invitations.
- Home dashboard.
- Finance.
- Shopping.
- Household tasks.
- Calendar.
- Relationship articles.
- Account settings.
- Workspace departure.
- Account deletion.
- Realtime synchronization.
- Localization.
- Database security.

Trace every functional UI operation through:

UI → Controller → Riverpod Provider → Repository → Supabase API/RPC → PostgreSQL → Response → UI state.

Identify:

- Missing backend connections.
- Broken callbacks.
- Incorrect database mappings.
- Missing database fields.
- Missing repository methods.
- Incorrect calculations.
- Missing CRUD functionality.
- Hardcoded data.
- Demo data in production.
- Missing validation.
- Incorrect filters.
- Missing Realtime synchronization.
- Security vulnerabilities.
- Undeployed features.
- Missing test coverage.

Classify issues as P0, P1, P2 or P3.

Create or update:

- FULL_PROJECT_AUDIT.md
- UI_BACKEND_MAPPING.md
- FEATURE_GAP_REPORT.md
- AUDIT_TEST_RESULTS.md
- BACKEND_COMPLETION_PLAN.md

The audit must include all newly approved requirements described below.

Do not automatically implement unrelated prototype features that have not been approved.

Document unrelated feature gaps separately.

## 7. Phase 03 — Global currency management

### Objective

Use one shared household currency throughout the application.

Remove all independent currency selectors from individual modules.

### Initial currency selection

During the first partner's initial account/workspace setup, ask the user to select the household currency.

The currency must be selected before financial records are created.

Use EUR as the default selection.

Reuse the existing supported currency configuration where appropriate.

Store the selected currency at workspace level.

### Second partner behavior

When the second partner accepts an invitation and joins the workspace:

- Automatically inherit the workspace currency.
- Do not request another currency selection.
- Do not overwrite the existing workspace currency.

### Application-wide behavior

Use the workspace currency for:

- Home dashboard financial summaries.
- Finance Dashboard.
- Household budget.
- Individual allocations.
- Expenses.
- Recurring expenses.
- Debts.
- Debt settlements.
- Finance Analysis.
- Shopping prices, where applicable.
- Calendar expense information.
- All other monetary displays.

### Remove existing selectors

Remove individual currency selectors from:

- Expense creation forms.
- Expense editing forms.
- Budget forms.
- Allocation forms.
- Debt forms.
- Settlement forms.
- Workspace settings after initial setup.
- Other screens containing independent currency selection.

Remove only the relevant currency controls.

Preserve all surrounding UI design and animations.

### Backend enforcement

Do not rely exclusively on frontend validation.

Ensure new financial records use the authorized workspace currency.

Prevent clients from creating records using an unauthorized currency.

Do not allow ordinary workspace operations to change the selected currency after setup.

### Existing records

Inspect existing production records before implementing migration logic.

Do not silently relabel existing monetary amounts.

Do not perform automatic currency conversion.

Do not delete historical financial records.

If historical records contain multiple currencies, preserve their original values and currency information.

Report any migration conflicts requiring explicit approval.

## 8. Phase 04 — Global language management

### Objective

Use one centralized language preference for each user throughout the application.

Supported languages:

- French.
- English.

French remains the default.

### Initial account setup

Allow each user to select their preferred language during initial account setup.

Store the selected language in the user's profile.

The preference must persist after:

- Application restart.
- Logout and login.
- Session refresh.
- Application reinstall followed by login.

### Individual language preferences

Language is an individual preference, not a shared workspace setting.

The first partner may use French while the second partner uses English.

Both partners must continue sharing the same household data.

### Centralized localization

All screens must use the centralized application language provider.

Apply the selected language to:

- Navigation labels.
- Buttons.
- Forms.
- Validation messages.
- Error messages.
- Month names.
- Date formatting.
- Number formatting.
- Financial labels.
- Dialogs.
- Bottom sheets.
- Notifications generated by the application.
- Article content where available.

Remove redundant module-specific language selectors.

Retain one centralized language preference in the existing account/profile settings.

Do not translate user-created transaction names, task names, category names or other user-entered content automatically.

Preserve the existing visual design.

## 9. Phase 05 — Finance module structure

The Finance module must contain four sub-tabs in this order:

1. Dashboard.
2. Expenses.
3. Debts.
4. Analysis.

Add the Debts tab using the original reference website design.

Reuse the existing tab navigation component and animations.

Do not redesign the Finance screen.

All four tabs must:

- Use real Supabase data.
- Use the workspace currency.
- Use actual partner profile names.
- Support French and English.
- Synchronize between both partners.
- Persist data after application restart.
- Handle loading, empty and error states.
- Use the existing approved design system.

Remove hardcoded demo names such as Florian, Sophie, Jean and Monique from production functionality.

Use actual workspace member identities and profile names.

## 10. Phase 06 — Finance Dashboard and budget allocations

### Required Dashboard structure

Restore and complete the original three-card budget allocation system:

- Target household budget.
- First partner's monthly allocation.
- Second partner's monthly allocation.

Use the existing original card designs.

Preserve the original pencil editing control, recurring badges, typography, colors and animations.

### Target household budget

Allow authorized workspace members to:

- View the monthly target budget.
- Edit the target budget.
- Save the target budget.
- View the applicable budget for a selected month and year.

### Individual allocations

Allow both partners to view and manage their planned household contributions.

Use actual partner names.

Store allocations using stable member identifiers rather than display names.

Support independent allocation amounts for each partner.

The household target and combined allocations are independent values.

Do not automatically force their totals to match.

Calculate the allocation difference.

If the amounts do not match, provide a subtle indication using the existing design system.

### Recurring budget behavior

Support recurring monthly budget and allocation defaults.

Allow values to carry forward into future months.

Preserve historical monthly budget information.

Changing the current or future monthly budget must not silently modify previous months.

Use effective periods or another reliable approach consistent with the existing database architecture.

Avoid generating unnecessary duplicate records.

### Validation

- Budget amounts must be nonnegative.
- Allocation amounts must be nonnegative.
- Reject invalid numeric input.
- Use precise monetary arithmetic.
- Respect the selected currency's supported decimal precision.
- Prevent duplicate monthly budget records.
- Handle concurrent partner updates safely.

Do not initialize production accounts with the prototype's €5,800, €3,000 or €2,800 demo values.

Use an appropriate empty or zero state until real values are entered.

### Single-member workspace

The first partner must be able to configure the household budget before inviting a second partner.

Do not create a fake second member.

When the second partner joins, enable their allocation using their actual member identity.

## 11. Phase 07 — Finance Expenses

Complete the original Expenses tab functionality.

Preserve the existing two-step transaction form and original expense list design.

### Expense list

Display:

- Transaction name.
- Category.
- First partner's payment amount.
- Second partner's payment amount.
- Recurring indicator where applicable.
- Existing transaction actions.

Use actual partner names as column labels.

Support:

- Month-and-year filtering.
- Current month as the default.
- Date sorting.
- Alphabetical sorting.
- Empty-month state.
- Existing loading and error states.

Do not group unrelated transactions merely because their names, dates and categories match.

Each expense must have a stable unique identifier.

### Expense creation — Step 1

Preserve the existing category selection grid.

Support the original built-in categories:

- Rent.
- Groceries.
- Subscriptions.
- Fuel.
- Leisure.
- Other.

Allow custom category creation.

Custom categories must:

- Persist in Supabase.
- Belong to the workspace.
- Be available to both partners.
- Appear in the existing category grid.
- Prevent invalid or duplicate category names.

Allow the user to enter a transaction name.

Validate required fields before continuing.

### Expense creation — Step 2

Allow the user to select:

- Transaction date.
- First partner.
- Second partner.
- Both partners.

If the first partner is selected, display their payment amount field.

If the second partner is selected, display their payment amount field.

If Both is selected, display separate payment amount fields.

Use actual partner names.

Example:

Partner A paid 60.

Partner B paid 40.

The household expense total is 100.

Store this as one logical transaction with separate partner payment allocations.

The transaction must not be counted twice.

Use an atomic database operation when saving the expense and its related payment information.

### Expense validation

- Transaction name is required.
- Category is required.
- Transaction date must be valid.
- Selected payer must be a valid workspace member.
- Selected payment amounts must be positive.
- Total payment amount must be positive.
- Negative amounts are not permitted.
- Hidden payment fields must not affect validation.
- Switching payer must clear or exclude irrelevant values.
- Prevent duplicate submissions.
- Clear the form after successful submission.
- Do not indicate success before backend confirmation.

### Recurring expenses

Support:

- One-time expenses.
- Monthly recurring expenses.

Recurring expenses must continue correctly across calendar years.

Example:

An expense beginning in April 2026 must appear in applicable future months, including January 2027.

Do not reproduce the prototype's month-number-only recurrence logic.

Handle:

- Month-end dates.
- February.
- Leap years.
- Recurrence start dates.
- Recurrence termination.
- Individual occurrence changes.
- Future occurrence changes.

For dates that do not exist in a particular month, use the last valid day of that month.

Avoid duplicate recurring occurrences.

Use an efficient recurrence architecture suitable for Supabase Free.

Do not introduce unnecessary scheduled jobs.

### Expense editing

Allow authorized workspace members to edit existing expenses.

Support changes to:

- Name.
- Category.
- Date.
- Payer.
- Payment amounts.
- Recurrence.
- Expense responsibility split.

For recurring expenses, distinguish between editing one occurrence and editing future occurrences.

Preserve historical financial information.

### Expense deletion

Allow deletion of the selected expense.

Use a confirmation dialog matching the existing design system.

Do not delete unrelated transactions with matching names or dates.

For recurring expenses, distinguish:

- Delete this occurrence.
- Stop future occurrences.

Preserve historical occurrences unless explicitly selected for deletion.

### Calendar integration

The Calendar must display applicable expenses on their actual transaction or recurring occurrence dates.

Recurring expenses must appear in future calendar months correctly.

Do not generate duplicate Calendar entries.

### Analysis integration

All applicable expenses must contribute correctly to:

- Monthly household spending.
- Individual partner spending.
- Category spending.
- Remaining household budget.
- Individual remaining allocations.
- Existing Finance charts.

## 12. Phase 08 — Expense responsibility and automatic debt calculation

Payment amounts and financial responsibility are separate concepts.

The amount a partner paid does not necessarily represent their agreed share of an expense.

Add support for explicit expense responsibility rules.

Support:

- No automatic debt calculation.
- Equal split.
- Custom percentage split.
- Custom amount split.
- Full responsibility assigned to one partner.

Reuse the existing form controls, choice chips and bottom-sheet design.

Do not redesign the expense creation flow.

### Example 1

Partner A pays 100.

Partner B pays 0.

Responsibility is split equally.

Partner A is responsible for 50.

Partner B is responsible for 50.

Partner B owes Partner A 50.

### Example 2

Partner A pays 60.

Partner B pays 40.

Responsibility is split equally.

Partner B owes Partner A 10.

### Example 3

Partner A pays 60.

Partner B pays 40.

Responsibility is 60% and 40%.

No reimbursement is required.

### Calculation

Calculate:

Total expense = Partner A payment + Partner B payment.

Partner A reimbursement balance = Partner A payment − Partner A responsibility.

A positive balance means Partner B owes Partner A.

A negative balance means Partner A owes Partner B.

A zero balance means no reimbursement is required.

### Important requirements

- Responsibility totals must equal the expense total.
- Percentage splits must total 100%.
- Monetary rounding must be deterministic.
- Do not automatically assume all expenses are split equally.
- Do not generate debt for an expense without an approved responsibility rule.
- Do not generate duplicate debt records.
- Link automatic debts to their originating expense or recurring occurrence.
- Recalculate affected debt balances when an expense changes.
- Preserve settlement history.
- Do not silently erase completed settlements when an expense is edited.
- Handle adjustments explicitly when a previously settled expense changes.

## 13. Phase 09 — Finance Debts tab

Add the original Debts tab between Expenses and Analysis.

Use the original reference implementation in MobileFinances.tsx as the visual reference.

Preserve:

- Introductory card.
- Horizontal debt ledger.
- Month column.
- Two directional debt columns.
- Settlement checkmark.
- New Balance button.
- Inline balance form.
- Existing colors.
- Existing fonts.
- Existing animations.

Extend functionality using matching original design components.

### Introductory message

Support:

- Continue.
- Don't show this message again.

Continue dismisses the message for the current Finance visit.

Don't show this message again permanently saves the preference for the current user.

Store the preference reliably.

Support French and English.

### Monthly debt ledger

Display:

- Month and year.
- Amount Partner A owes Partner B.
- Amount Partner B owes Partner A.
- Settlement status.

Use actual partner profile names.

Use the workspace currency.

Display the latest period first.

Preserve original debt amounts after settlement.

Do not replace settled amounts with zero.

Do not create fake demo debt rows.

### Manual debt creation

The New Balance action must allow:

- Month-and-year selection.
- Amount owed in the first direction.
- Amount owed in the second direction.
- Add.
- Cancel.

Support multiple legitimate manual debt entries within a period while presenting an accurate monthly aggregate.

Do not create accidental duplicates.

### Validation

- Valid month and year.
- Nonnegative amounts.
- At least one positive debt amount.
- Valid workspace members.
- Correct workspace currency.
- No duplicate submissions.
- Clear form values after saving or canceling.

### Debt editing and deletion

Allow authorized partners to correct manual debt entries.

Use existing dialog and form designs.

Automatically generated debt entries must be corrected through their source expense or an explicit adjustment mechanism.

Do not allow manual editing to corrupt the relationship between an expense and its generated debt.

Preserve existing settlement history.

Prevent deletion from silently removing previously recorded payments.

### Net settlement

Calculate the net amount owed between partners.

Example:

Partner A owes Partner B 60.

Partner B owes Partner A 20.

Net settlement:

Partner A pays Partner B 40.

Keep both original directional amounts visible.

Display the net payment using the existing design system.

### Settlement functionality

Allow partners to:

- Mark a balance as settled.
- Record full settlement.
- Record partial settlement.
- View settlement history.
- View payment dates.
- View remaining outstanding balance.
- Reopen or correct a settlement.

A settlement records an actual reimbursement made outside the application.

Do not integrate payment gateways.

Do not initiate real money transfers.

### Partial settlement example

Partner A owes Partner B 100.

Partner A records a payment of 30.

Remaining debt is 70.

Partner A records another payment of 70.

Remaining debt is zero.

The balance becomes settled.

### Settlement security and consistency

- Validate settlement amount.
- Reject negative or zero payments.
- Prevent overpayment against the applicable outstanding balance.
- Validate payment direction.
- Record who created the settlement.
- Record settlement date and creation timestamp.
- Prevent duplicate settlement submissions.
- Handle concurrent partner settlement operations atomically.
- Preserve settlement history.
- Use explicit reversal or correction records when reopening a completed settlement.
- Do not silently delete financial history.

When the net balance is zero because opposing debts cancel each other, no payment is required.

Do not create a fake payment record.

### Manual and automatic debts

The ledger must support:

- Manually entered debts.
- Automatically calculated expense debts.

Clearly distinguish their sources.

Do not double-count the same debt through manual and automatic records.

Provide an understandable monthly aggregation of outstanding and settled amounts.

## 14. Phase 10 — Finance Analysis

Preserve the original Analysis tab design, charts, cards, colors and animations.

Replace incomplete or hardcoded calculations with real Supabase-backed financial data.

Use the same selected month and year across applicable Finance views.

### Household calculations

Household total expenses = Sum of applicable expense payments.

Household remaining = Target household budget − Household total expenses.

Budget utilization = Household total expenses / Target household budget × 100.

Handle a zero target budget safely.

Do not produce division-by-zero errors.

### Individual calculations

Partner A remaining allocation = Partner A planned allocation − Partner A expense payments.

Partner B remaining allocation = Partner B planned allocation − Partner B expense payments.

These values represent the original contribution-versus-payment calculation.

Do not silently replace this calculation with a debt-adjusted balance.

If a separate settlement-adjusted figure is introduced, label it clearly and calculate it separately.

### Allocation calculations

Combined allocations = Partner A allocation + Partner B allocation.

Allocation difference = Target budget − Combined allocations.

### Category analysis

Calculate category totals using actual expense data.

Support built-in and custom categories.

Preserve the existing chart design.

### Debt integration

Display applicable debt information where supported by the approved Finance design.

Do not count debt settlements as new household expenses.

Do not count manual debt declarations as household spending.

Do not double-count recurring expenses.

Do not double-count shared expenses.

### Historical accuracy

Use the budget and allocations applicable to the selected month and year.

Do not use the current month's budget for every historical month.

Handle negative remaining balances correctly.

Do not clamp overspending to zero.

Do not combine incompatible historical currencies.

## 15. Phase 11 — Database architecture and migrations

Inspect all existing database migrations before designing new tables.

Reuse and extend existing tables wherever appropriate.

Do not create duplicate database structures unnecessarily.

The required logical entities include:

- Workspace currency.
- User language preference.
- Household budget.
- Monthly budget allocations.
- Expense transactions.
- Expense payment allocations.
- Expense categories.
- Recurrence rules and occurrence exceptions.
- Expense responsibility splits.
- Manual debts.
- Automatically generated debts.
- Debt settlement records.
- Debt settlement corrections.
- User introductory-message preferences.

These are logical requirements, not mandatory table names.

Choose the actual schema after auditing the existing database.

### Database requirements

- Stable UUID identifiers.
- Appropriate foreign keys.
- Workspace ownership relationships.
- Unique constraints.
- Check constraints.
- Appropriate indexes.
- Exact monetary data types.
- Currency validation.
- Created timestamps.
- Updated timestamps.
- Audit fields.
- Atomic financial operations.
- Safe concurrency handling.
- Idempotent recurrence processing.
- Referential integrity.

Do not use floating-point arithmetic as the authoritative financial storage or calculation mechanism.

Use PostgreSQL numeric values or integer minor units as appropriate.

### Migration requirements

Create new forward-only migrations.

Do not rewrite previously deployed migrations.

Do not reset the production database.

Do not drop existing financial tables without an approved migration and preservation plan.

Preserve existing user accounts, workspace memberships, invitations and financial records.

Test all migrations against a disposable environment first.

Document every new migration in STATUS.md.

Do not deploy new migrations to production until I explicitly approve the migration plan and verification results.

## 16. Phase 12 — Security and authorization

All shared financial records must be protected by workspace membership.

Verify that:

- Anonymous users cannot access household data.
- Unverified users cannot access protected records.
- Users cannot access another workspace's records.
- Only authorized workspace members can read and modify shared financial records.
- Users cannot assign payments to unrelated accounts.
- Users cannot create debts involving unrelated accounts.
- Users cannot manipulate protected audit fields.
- Users cannot change the workspace currency through unauthorized requests.
- Users cannot bypass financial validation through direct API requests.
- Users cannot create duplicate recurring occurrences.
- Users cannot settle the same debt twice through concurrent requests.
- Users cannot access another workspace's Realtime channels.

Use appropriate RLS policies, database constraints and secure RPC functions.

Use least-privilege database grants.

Do not expose service-role keys or privileged credentials in the Flutter application.

Do not log sensitive credentials.

Do not weaken existing security policies to make new features work.

## 17. Phase 13 — Realtime synchronization

Both partners must share the same household financial information.

Extend the existing private workspace Realtime architecture.

Synchronize:

- Household budget changes.
- Individual allocation changes.
- Expense creation.
- Expense editing.
- Expense deletion.
- Custom category creation.
- Recurring expense changes.
- Manual debt creation.
- Automatic debt updates.
- Full settlements.
- Partial settlements.
- Settlement corrections.
- Finance Analysis calculations.
- Home dashboard financial summaries.
- Calendar expense information.

Verify:

- Subscription initialization.
- Correct workspace authorization.
- Provider invalidation.
- Reconnection.
- Application resume.
- Logout cleanup.
- Subscription disposal.
- Concurrent updates.
- Duplicate event handling.
- Stale data prevention.

Do not create unnecessary subscriptions for every individual UI component.

Reuse the existing synchronization architecture where possible.

Keep Supabase Free resource consumption reasonable.

## 18. Phase 14 — Existing module compatibility

After implementing the approved Finance changes, verify that existing modules remain functional.

### Authentication

Preserve:

- Email/password registration.
- Username.
- Email verification.
- Login.
- Password recovery.
- Session persistence.
- Logout.
- Authentication guards.

Do not introduce Google Sign-In.

### Couple workspace

Preserve:

- Workspace creation.
- Partner invitations.
- Invitation acceptance.
- Maximum two-member enforcement.
- Owner and partner roles.
- Existing workspace security.

### Home dashboard

Ensure financial summaries use the updated budget and expense calculations.

Preserve the original Home dashboard design.

### Shopping

Preserve existing shopping functionality.

Apply the shared workspace currency wherever monetary values are displayed.

Do not implement unrelated Shopping features without approval.

### Household tasks

Preserve existing task creation, assignment, completion, filtering and synchronization.

Do not redesign the Tasks screen.

### Calendar

Integrate the updated expense and recurrence data.

Preserve existing event and household task functionality.

### Relationship articles

Preserve the existing mobile article implementation and administrator integration contract.

The administrator website will be developed separately.

Do not recreate the administrator panel in the mobile application repository.

### Account management

Preserve existing workspace departure and account deletion implementations.

Do not enable undeployed production features without approval.

## 19. Phase 15 — Testing and verification

Run existing verification commands before and after each major implementation phase.

Required checks:

- flutter analyze
- flutter test
- Existing SQL verification suites.
- Existing REST verification suites.
- Existing Realtime verification suites.
- Existing concurrency verification suites.
- Android debug build.
- Android emulator verification.

Add meaningful automated tests for newly implemented functionality.

Do not modify tests merely to hide application failures.

### Currency tests

Verify:

- First partner selects currency.
- Second partner inherits currency.
- All monetary modules use the same currency.
- Unauthorized currency changes are rejected.
- Existing historical monetary records are preserved.

### Language tests

Verify:

- French selection.
- English selection.
- Individual partner preferences.
- Preference persistence.
- Correct month and date formatting.
- Correct localized validation messages.

### Budget tests

Verify:

- Target budget creation.
- Target budget editing.
- Individual allocations.
- Allocation difference.
- Recurring monthly defaults.
- Historical budget preservation.
- Zero-budget handling.
- Concurrent updates.

### Expense tests

Verify:

- First-partner expense.
- Second-partner expense.
- Shared expense.
- Custom category creation.
- Expense editing.
- Expense deletion.
- Monthly filtering.
- Year filtering.
- Recurrence across years.
- Month-end recurrence.
- Leap-year recurrence.
- Duplicate occurrence prevention.
- Hidden amount validation.
- Atomic payment storage.
- Calendar integration.

### Debt tests

Verify:

- Manual debt creation.
- Both directional debt amounts.
- Equal expense split.
- Custom percentage split.
- Custom amount split.
- No automatic debt option.
- Net settlement.
- Full settlement.
- Partial settlement.
- Settlement reversal.
- Overpayment rejection.
- Duplicate settlement prevention.
- Concurrent settlement operations.
- Expense edits affecting generated debts.
- Preservation of historical settlement records.

### Analysis tests

Verify:

- Household spending.
- Individual spending.
- Remaining budget.
- Remaining allocations.
- Category totals.
- Historical budget calculations.
- Recurring expense totals.
- Shared expense totals.
- Overspending.
- Zero-budget behavior.
- Exclusion of debt settlements from household expenses.

### Security tests

Use at least:

- First authorized partner.
- Second authorized partner.
- Unrelated authenticated user.
- Anonymous user.

Verify all access boundaries and financial integrity rules.

### Android functional testing

Use the existing Android emulator where available.

Verify actual user interactions, not only repository methods.

Test:

- Initial setup.
- Finance tab navigation.
- Budget editing.
- Expense creation.
- Expense editing.
- Expense deletion.
- Recurring expense selection.
- Debt creation.
- Partial settlement.
- Full settlement.
- Analysis updates.
- Application restart.
- Partner synchronization.

Use a disposable Supabase environment for write tests until production testing is explicitly approved.

Do not modify existing production SCQA1129 fixtures.

Record all actual results in AUDIT_TEST_RESULTS.md and STATUS.md.

Do not claim production verification when only local testing was performed.

## 20. Phase 16 — UI preservation verification

Compare the completed application with the approved original UI baseline.

Verify that existing screens retain:

- Original colors.
- Original typography.
- Original card styling.
- Original button styling.
- Original icon styling.
- Original layouts.
- Original navigation.
- Original animations.
- Original transitions.
- Original spacing.
- Original branding.

Capture before-and-after screenshots where possible.

Document every intentional UI change.

Permitted UI changes are limited to:

- Initial currency selection.
- Initial language selection.
- Removal of redundant currency selectors.
- Centralized language management.
- Restored budget allocation functionality.
- Shared expense payment fields.
- Recurring expense controls.
- Expense responsibility split controls.
- New Debts tab.
- Debt settlement controls.
- Required financial data displays.
- Necessary validation and error states.

All permitted changes must follow the existing approved design.

If unrelated visual changes are discovered, correct them before completing the phase.

Do not redesign any unrelated screen.

## 21. Phase 17 — Documentation

Create or maintain the following documentation:

### PROJECT_REQUIREMENTS.md

Document all approved requirements from this prompt.

### FULL_PROJECT_AUDIT.md

Document the initial project audit, findings and resolution status.

### UI_BACKEND_MAPPING.md

Map every supported UI action to its actual backend implementation.

### FEATURE_GAP_REPORT.md

Document missing features, completed integrations and remaining unapproved feature ideas.

### BACKEND_COMPLETION_PLAN.md

Document the implementation phases, dependencies and completion status.

### FINANCE_ARCHITECTURE.md

Document:

- Budget architecture.
- Individual allocations.
- Expense architecture.
- Shared payments.
- Recurrence.
- Expense responsibility.
- Debt calculation.
- Settlements.
- Financial analysis.
- Currency enforcement.
- Realtime synchronization.
- Database security.

### DATABASE_MIGRATION_PLAN.md

Document:

- Existing schema.
- New schema changes.
- Data preservation strategy.
- Migration dependencies.
- Local verification.
- Production deployment requirements.
- Recovery strategy.

### AUDIT_TEST_RESULTS.md

Document actual commands, test results, failures, skipped tests and blockers.

### UI_PRESERVATION_REPORT.md

Document the approved UI baseline and all intentional changes.

### STATUS.md

Continuously append dated development updates.

Never remove existing historical information.

## 22. Git and development workflow

Work in clearly defined phases.

Create a recoverable checkpoint before major changes.

Use focused Git commits for completed and verified phases.

Suggested implementation order:

1. Initial inspection and backup.
2. Full project audit.
3. Global currency management.
4. Global language management.
5. Finance database foundation.
6. Dashboard budget allocations.
7. Expense payment architecture.
8. Recurring expenses.
9. Expense responsibility splits.
10. Manual and automatic debts.
11. Debt settlements.
12. Finance Analysis.
13. Realtime synchronization.
14. Existing module compatibility.
15. Full automated and Android verification.
16. UI preservation verification.
17. Production migration preparation.

Update STATUS.md after every phase.

Do not combine all implementation work into one uncontrolled change.

Do not merge branches or push to GitHub without approval.

## 23. Development restrictions

- Do not redesign the application.
- Do not change the existing color palette.
- Do not replace existing fonts.
- Do not replace existing icons.
- Do not change unrelated screen layouts.
- Do not remove existing animations.
- Do not introduce another design system.
- Do not recreate the Flutter project.
- Do not replace Supabase.
- Do not migrate back to Firebase.
- Do not introduce paid services.
- Do not introduce a separate backend server.
- Do not introduce payment gateways.
- Do not recreate the administrator website.
- Do not expose privileged credentials.
- Do not reset production data.
- Do not delete existing user records.
- Do not silently convert historical currency amounts.
- Do not rewrite deployed migrations.
- Do not deploy new production migrations without approval.
- Do not deploy Edge Functions without approval.
- Do not enable undeployed feature flags without approval.
- Do not modify unrelated production records.
- Do not remove previous STATUS.md information.
- Do not claim unverified functionality is completed.
- Do not perform Android release signing.
- Do not submit the application to Google Play yet.

## 24. Execution instructions

Begin by inspecting the actual project and reading the complete STATUS.md.

Create a recoverable checkpoint.

Perform the full project audit before implementing changes.

Use the approved requirements in this prompt as the final scope for the current development phase.

After the audit, proceed with the approved implementation phases in the correct dependency order.

You are authorized to implement the approved features and necessary integration corrections in the development branch and disposable verification environment.

You are not authorized to perform production deployments, destructive migrations, unrelated feature development or unrelated UI changes.

If an implementation decision risks existing financial records, changes the approved visual design beyond the specified features, or requires destructive database operations, stop that specific operation and report the issue.

Continue independent development tasks where possible.

Do not stop unnecessarily after every small task.

Continuously maintain STATUS.md.

## 25. Final completion report

After completing the authorized development phases, provide:

- Initial audit findings.
- Resolved issues.
- Remaining issues.
- Completed Finance features.
- Global currency implementation status.
- Global language implementation status.
- Dashboard budget allocation status.
- Shared expense implementation status.
- Recurring expense implementation status.
- Automatic debt calculation status.
- Manual debt implementation status.
- Partial and full settlement status.
- Finance Analysis status.
- Realtime synchronization status.
- Database migration status.
- Security verification results.
- Automated test results.
- Android functional test results.
- UI preservation verification.
- Git commits and checkpoints.
- Documentation locations.
- Remaining production deployment requirements.
- Remaining release blockers.
- Recommended next development step.

Clearly identify what is verified locally and what is verified in production.

Confirm that all previous STATUS.md historical information remains intact.

Confirm that the original approved UI design, colors, typography, components and animations remain unchanged except for the explicitly approved feature additions and removals.

The final application must look like the original SmartCouple design while supporting complete, persistent and secure financial functionality.

Begin development now.

---

## Implementation status note — 1 December 2026

The requirements above are unchanged. For the implementation and its verification status, see the latest STATUS.md entries, [FEATURE_GAP_REPORT.md](#reference-feature-gap-report) ("Finance status after implementation") and [FINANCE_ARCHITECTURE.md](#reference-finance-architecture) ("Implemented design").

---

<a id="reference-readme"></a>

## README.md

# SmartCouple

SmartCouple is a Flutter Android app for couples to manage finances, shopping, tasks and their shared calendar. It uses Supabase for authentication, household data and private photos. French is the default language, with English available.

## Local development

Use Flutter 3.47.1 with Dart 3.13.1 and an Android SDK configured for Flutter.

```sh
flutter pub get
flutter gen-l10n
```

Create `supabase.local.json` in the project root with the Project URL and Publishable key from the existing Supabase project's **Connect** panel. Git ignores this file.

```json
{
  "SUPABASE_URL": "https://your-project-ref.supabase.co",
  "SUPABASE_PUBLISHABLE_KEY": "sb_publishable_your_key"
}
```

Supply both Dart defines for development and release builds.

```sh
flutter run -d emulator-5554 --dart-define-from-file=supabase.local.json
flutter build apk --debug --dart-define-from-file=supabase.local.json
flutter build apk --release --dart-define-from-file=supabase.local.json
```

Build automation can generate the same file or pass each value with `--dart-define`. Dart defines are compiled into the app. Use the publishable client key and keep secret keys, service-role keys, and database passwords off the client.

Normal startup initializes the configured Supabase cloud client. French is the default. Confirmed members open **Home**, where the workspace card opens the existing couple workspace. Verified users without a workspace see incoming invitations or workspace creation. **Account settings** contains profile editing and sign-out.

Finance, Shopping, Tasks, and Calendar use the configured Supabase project. The normal build enables them automatically. Apply the repository migrations to a disposable development project before opening these screens. The Tasks room categories, shared assignments, and recurrence require `20261202000100_task_categories_and_recurrence.sql`.

Forgot Password and the Account Settings password action use the native eight-digit email recovery flow. See the [password recovery implementation and SMTP template](PASSWORD_RECOVERY_IMPLEMENTATION_REPORT.md). Privacy Policy and Terms are loaded from published Supabase records. An owner-provided HTTPS support link can also be supplied as `SUPPORT_URL`.

The relationship article library reads published rows from `relationship_articles`. Set `ENABLE_RELATIONSHIP_ARTICLES=false` to hide it. Workspace departure and account deletion are enabled by default and use the corresponding migration and `delete-account` function. For a development backend without those dependencies, set `ENABLE_WORKSPACE_DEPARTURE=false` and `ENABLE_ACCOUNT_DELETION=false`. Profile and workspace photos use private Storage and require the workspace photo, private photo and photo download gate migrations plus the `workspace-photo` function. See the [database guide](#reference-supabase-readme).

The administrator website that publishes relationship articles is an independent project, Smart-Couple-Admin-Panel, with its own repository. This repository contains only the mobile app and the shared Supabase backend. The website's backend contract is in [ADMIN_PANEL_INTEGRATION.md](#reference-admin-panel-integration).

Partner invitations are in-app. The owner enters an email address, and the intended recipient sees the invitation after verifying that address in SmartCouple. No separate invitation email is sent.

## Supabase Auth dashboard setup

In the existing Supabase project, set the following before testing email flows.

1. Under **Authentication → Sign In / Providers**, enable **Allow new users to sign up**. Open **Email**, enable the provider, keep **Confirm email** enabled, and set the minimum password length to at least eight characters to match the app.
2. Under **Authentication → URL Configuration → Redirect URLs**, keep the exact registration confirmation URL below.

   ```text
   com.smartcouple.app://auth/confirm
   ```

   Keep the Site URL set to the legitimate fallback URL. Keep the **Confirm signup** email template using `{{ .ConfirmationURL }}` and open its link on the Android installation that requested it. For **Reset Password**, use the link-free `{{ .Token }}` template in the [password recovery implementation report](PASSWORD_RECOVERY_IMPLEMENTATION_REPORT.md).
3. For external recipients, configure **Authentication → Emails → SMTP Settings** to use a custom SMTP server. Supabase's built-in sender is limited to pre-authorized project team email addresses and is subject to low delivery limits. An administrator needs to confirm the current SMTP and redirect allowlist in the dashboard.
4. For the existing Brevo setup, verify the sender and use the transactional SMTP credentials in the Supabase dashboard. Keep click tracking off for Auth emails so the confirmation and recovery links reach the Android callback. [Brevo SMTP settings](https://help.brevo.com/hc/en-us/articles/7924908994450-Send-transactional-emails-using-Brevo-SMTP) | [Supabase custom SMTP](https://supabase.com/docs/guides/auth/auth-smtp) | [Supabase redirect URLs](https://supabase.com/docs/guides/auth/redirect-urls)

With an authorized test mailbox, register on Android, open the registration confirmation link, sign out, sign back in, and relaunch to check session restoration. Follow the [dedicated-account recovery checklist](PASSWORD_RECOVERY_IMPLEMENTATION_REPORT.md#dedicated-hosted-acceptance) for password reset.

## Supabase database foundation

The Step 04 migration, SQL verification commands, and approval-gated deployment instructions are in the [database guide](#reference-supabase-readme).

## Verification

```sh
flutter analyze
flutter test
```

The Flutter suite uses isolated Supabase requests and test fixtures. See the [database guide](#reference-supabase-readme) for the disposable backend SQL and service suites. Release APK builds require the owner signing configuration in `android/key.properties`.

## Application structure

Edit the ARB files in `lib/l10n/` to update translations. Flutter generates the Dart localization files during a build, or you can regenerate them with `flutter gen-l10n`.

Application composition, routing, and themes live in `lib/app/`. Shared code lives in `lib/core/`, and screens and feature logic live in `lib/features/`. Add application, domain, and data layers as each feature needs them.

---

<a id="reference-supabase-readme"></a>

## supabase/README.md

# SmartCouple database foundation

The Step 04 foundation is deployed. Step 05 connects the Flutter profile to `profiles` and `ensure_my_profile()`. Step 06 loads memberships and workspaces, creates private workspaces through `create_couple()`, and edits owner settings through `update_couple_settings()`.

## Schema and API access

| Table | Identity and relationships | Authenticated access |
| --- | --- | --- |
| `profiles` | `id` is the UUID from `auth.users`. Stores username, preferred language, and timestamps. French is the default. | Verified users can read their own row and update its username and language. |
| `couples` | Generated UUID. `created_by` references a profile. Stores workspace name, currency, and timestamps. EUR is the default. | Verified members can read their workspace. Creation uses the RPC below. |
| `couple_members` | Composite key `(couple_id, user_id)` references a couple and a profile. Stores role and join time. | Verified members can read the roster of their own workspace. |

Usernames are 1–50 characters and workspace names are 1–60 characters. Both reject leading or trailing whitespace and control characters. Supported profile languages are `fr` and `en`. Supported currencies are `EUR`, `LKR`, `USD`, `GBP`, `CAD`, `AUD`, and `INR`.

`UNIQUE (user_id)` enforces one workspace per user. The only roles are `owner` and `partner`. `UNIQUE (couple_id, role)` gives each workspace one seat per role, and PostgreSQL enforces both unique constraints under concurrent writes. Database triggers maintain update timestamps. A workspace references the creator's profile with deletion restricted so deleting a creator account cannot silently erase a shared workspace. Account deletion and ownership changes will need a separate lifecycle.

- `ensure_my_profile()` creates or returns the verified caller's own profile. It accepts no user ID or role. It derives initial values from Auth metadata `display_name` and `preferred_language`, falls back to `SmartCouple` and French, and preserves profile edits on later calls. Email remains in Auth.
- `create_couple(workspace_name, workspace_currency)` creates a workspace and adds the verified caller as its owner in one transaction. The currency argument is optional. If the caller already has a membership, the unique constraint rejects the call and rolls back the workspace insert. The public API exposes no partner enrollment or membership editing in this step.
- `update_couple_settings(workspace_id, workspace_name, workspace_currency)` is an owner-only RPC. The caller must have a verified email and the owner membership for that workspace. The function updates only name and currency and uses the existing table constraints and timestamp trigger. Clients have no direct workspace or membership write grants.
- RLS is enabled on all three tables. Grants allow authenticated reads and column-level profile updates. Anonymous clients have no table or RPC access. The policy helpers read verification from the Auth account and membership from a private schema function, avoiding recursive RLS. The definer functions use empty search paths, qualified database objects, and explicit execution grants. Keep `smartcouple_private` out of the Data API's exposed schemas.

The migration backfills existing email-confirmed Supabase accounts without overwriting rows. When a confirmed user has no profile, Flutter calls `ensure_my_profile()` and reloads the row. The migration leaves Firestore data untouched. Firestore UIDs would require an explicit identity mapping before any later import. Legacy profile `coupleId` and workspace `memberIds` map to `couple_members`. Legacy currency values can be carried over explicitly.

## Partner invitations

The deployed Step 07 migration adds `invitations`.

- Invitation rows have RLS and no client table grants. The create, outgoing, and revoke RPCs require verified workspace ownership. The incoming, accept, and decline RPCs match the current verified email. Creating an invitation does not look up the recipient's account.
- PostgreSQL sets a 24-hour expiration. Reads report overdue pending invitations as expired, and accepting or declining checks the server clock. New creation retires overdue pending rows before inserting, and a partial unique index protects each workspace/email pair.
- Acceptance locks the workspace and invitation, claims the partner membership, records acceptance and revokes other live invitations in one transaction. The Step 04 membership constraints remain the final protection against simultaneous joins across workspaces.
- Members can retrieve only their connected partner's username through a separate membership-checked RPC. Flutter refreshes workspace and invitation state on resume and after explicit actions. Invitation rows are kept out of Realtime.

## Future tables

| Table | Proposed relationships and access |
| --- | --- |
| `expenses` | References a couple, creator, and payer. Store amount in minor units, currency, category, and expense date. Index by couple and date. Members read and write within their own workspace. |
| `shopping_items` | References a couple and creator. Store item name, quantity, and completion state. Index by couple and state. |
| `tasks` | References a couple, creator, and optional assignee. Store title, status, and due date. Scope the assignee to the same workspace and index by couple and due date. |
| `calendar_events` | References a couple and creator. Store start and end with time zone semantics and validate their order. Index by couple and start time. |
| `articles` | Store editorial content, locale, slug, and publication status. Use a unique locale/slug key. Allow reads of published content and restrict publishing to an editorial role. |

## Verify locally

Use the Supabase CLI, Docker, and `psql`. Run these commands from the repository root against a disposable development stack. The second command recreates the local database.

```powershell
supabase start
supabase db reset --local
psql -X -h 127.0.0.1 -p 54322 -U postgres -d postgres -v ON_ERROR_STOP=1 -f supabase/verification/database_foundation.sql
psql -X -h 127.0.0.1 -p 54322 -U postgres -d postgres -v ON_ERROR_STOP=1 -f supabase/verification/workspace_settings.sql
```

Use the local database password from `supabase status` if prompted. The assertions create synthetic Auth fixtures inside a transaction and roll them back. They use SQL exceptions to signal failure and run directly through `psql`.

Run the separate concurrency check with Python 3 and `psql`. Set `PGHOST`, `PGPORT`, `PGUSER`, and `PGDATABASE` for the disposable local database. Use a local password file so that the independent `psql` processes can connect without prompting. The script verifies that competing transactions actually block, expects the appropriate unique constraint violation, and removes its synthetic accounts and workspace.

```powershell
python supabase/verification/concurrent_memberships.py
```

For the invitation REST and acceptance race suite, set `SUPABASE_LOCAL_URL`, `SUPABASE_LOCAL_PUBLIC_KEY`, and `SUPABASE_LOCAL_ADMIN_KEY` from the disposable stack in the test process environment, alongside the same local PostgreSQL connection settings. The admin key is used only to create synthetic Auth fixtures on localhost. The test signs those accounts in and calls the application RPCs with their normal sessions.

```powershell
python supabase/verification/partner_invitations.py
```

The Supabase CLI also supports an experimental native stack on Linux when Docker is unavailable. For Windows with Ubuntu on WSL, use the Linux CLI and a disposable copy of the project configuration with the native stack option enabled. [Supabase runtime documentation](https://supabase.com/docs/guides/local-development/docker-and-native-runtimes)

## Deploy only after approval

Run the local verification first. Then, from the repository root, authenticate the Supabase CLI, link the existing project, and review the remote migration list and dry run.

```powershell
supabase login
supabase link --project-ref rcloiccaojcbohrfcjxx
supabase migration list --linked
supabase db push --linked --dry-run
```

Production records `20261129000000_database_foundation.sql` and `20261129000100_owner_workspace_settings.sql`. A dry run for a future change should list only the migration approved for that phase. Resolve unexpected migrations or a history mismatch before applying anything. Verify the recorded version after deployment.

```powershell
supabase db push --linked
supabase migration list --linked
```

Use CLI prompts for credentials. Keep access tokens and database passwords outside the repository. Apply through the CLI so the deployment is recorded in Supabase's migration history. [Supabase migration guide](https://supabase.com/docs/guides/deployment/database-migrations)

## Household modules

Apply the household migrations `20261129000300` through `20261129000700` before connecting an app build to a development project. The release and debug builds use the same Supabase routes and require no household feature flag.

Use the disposable stack and the environment variables from the verification setup above. Run `household_modules.sql` with PostgreSQL and `household_rest.py` with Python 3 and `websockets==15.0.1`. The Python suite creates local fixture accounts and checks each table with two partners and an unrelated account, verifies the private Database Broadcast over WebSockets, and races two budget inserts. It refuses non-loopback targets.

## Local article and account management previews

Migration `20261129000800` defines articles and editorial access. Run `verification/relationship_articles.sql` on a disposable stack. The administrator website is an independent project. Its connection, authorization and administrator setup are documented in [ADMIN_PANEL_INTEGRATION.md](#reference-admin-panel-integration).

Migration `20261129000900` serializes departure with invitation acceptance using the workspace row lock. An owner transfers ownership to the remaining partner. When the last member leaves, the workspace is archived and loses its owner reference. No household records are deleted. Pending workspace invitations are revoked. The departing user immediately loses row-level access.

The `delete-account` Edge Function verifies the caller's Auth token and confirms the current password before requesting deletion of that same ID. In the Auth delete transaction the database trigger removes the membership, transfers ownership or archives the workspace, and revokes pending invitations for the deleted email. Auth cascades remove the profile. Household audit references to the deleted account become null, while amounts, dates, and shared records remain. A failed database cleanup aborts deletion atomically. Retry with the same account if it still exists.

Run `verification/workspace_departure.sql` on disposable Supabase. Exercise the Edge Function with disposable Auth users before any hosted deployment. Apply the workspace migration before serving the function. Enable the account deletion build option only after approving and deploying the privileged function.

---

<a id="reference-tasks-weekly-tab-analysis"></a>

## TASKS_WEEKLY_TAB_ANALYSIS.md

# SmartCouple Tasks Weekly tab analysis

**Reviewed 2 December 2026 (Asia/Colombo).** Scope is the original website's Mobile Test → Tasks → Weekly screen, the task and room controls reachable from it, and the handoff of the same task data to Calendar. The original Mobile Test opens directly at the deployed root. Choose the broom in the bottom navigation or the Tasks shortcut from Home. Weekly is selected automatically on entry. [Deployed reference](https://smart-couple-mobile-app-website.vercel.app/)

## 1. Source and verification

The website checkout is the sibling folder `../Smart-Couple-Mobile-App-Website`, at `3d63152a78b248c551c7d5e0d6af44954a9c5f1c`. The actual component is `MobileMenages.tsx`. `MobileAppTest.tsx:9,195–199` imports and mounts it directly. The checkout has no `MobileTasks.tsx`. The deployed JavaScript `index-cuRjelaZ.js` and CSS `index-BVlnGvJK.css` were byte-identical by SHA-256 to the corresponding files in the checkout's `dist-mobile/assets/`. Line references below are to the readable website checkout. The interaction checks used an isolated Chromium session. Date edge cases were checked with the original JavaScript operations in Node under the stated time zones.

Browser checks covered opening Weekly, both week arrows, room filtering and clearing, shared completion and reopening across weeks, create validation and confirmation, edit prefill and cancellation, immediate deletion, and fixture restoration on refresh. The edit-confirm payload and Calendar handoff were traced in source.

| Source file in website checkout | Relevant exact lines |
| --- | --- |
| `src/main-mobile.tsx` | 1–10, standalone Mobile Test entry |
| `src/App.tsx` | 15, 35, Mobile Test route in the full website |
| `src/pages/test/MobileHome.tsx` | 70, Tasks shortcut |
| `src/pages/test/MobileAppTest.tsx` | 15–30, language, active view and seed rows. 115–133, handset shell. 195–199, Tasks and Calendar consumers. 206–236, bottom navigation |
| `src/pages/test/MobileMenages.tsx` | 6–47, defaults and state. 49–116, date navigation and filtering. 118–189, mutations. 193–252, header and week picker. 255–322, room controls. 324–401, list. 404–504, editor. 506–529, options sheet |
| `src/pages/test/MobileTypes.ts` | 3–11, task interface |
| `src/pages/test/MobileCalendar.tsx` | 26, initial selection. 53–79, local grid dates. 84–127, shared task projection. 193–218, daily task dots. 260–279, daily task rows |
| `src/pages/test/translations.ts` | 28, 48, 126, 146, shell and cancel labels. 204–235, category and task-name translation helpers |
| `src/index.css` | 1–29, fonts, colors, shadows and base styles. 40–43, 55–57, inline category form entrance |

## 2. Weekly view

| Feature | Actual behavior | Source |
| --- | --- | --- |
| Weekly calendar layout | The only date control is a horizontal week-range bar, with left and right chevrons and a centered uppercase range. Rooms & Areas and a single scrollable list sit below it. | `MobileMenages.tsx:241–269,324–336` |
| Default week | The component initializes to Monday **6 April 2026** and renders through Sunday **12 April 2026**. This is a fixed demo week. Opening Tasks again after leaving it remounts the component and resets the week and room filter. | `MobileMenages.tsx:24–32,49–75`, `MobileAppTest.tsx:17–19,195–199,216–222` |
| Previous / Next | Each chevron changes the local date by seven calendar days. The active room filter remains applied across week changes. Tapping the Weekly button clears the room filter and keeps the current week. | `MobileMenages.tsx:77–81,216–224,241–251` |
| Day selection and highlighting | There are no day cells, individual day selection, today marker, selected-day styling or daily task dots in Weekly. A date printed on a card is a label. | `MobileMenages.tsx:241–252,356–375` |
| Counter | A single total counts the visible rows after week and room filtering. It includes pending and completed tasks and counts a shared task once. It uses the singular noun for both zero and one. There are no daily or pending/completed subtotals in Weekly. | `MobileMenages.tsx:96–116,324–336` |
| Room filter | Tap a tile to filter by the stored zone name case-insensitively. The tile stays selected if tapped again. Clear or Weekly removes the filter. The seven default rooms are Kitchen, Living Room, Bedroom, Bathroom, Garden, Laundry and Others in English. Custom rooms appear in the same grid. | `MobileMenages.tsx:6–14,111–113,217,257–295`, `translations.ts:204–222` |
| Partner filter | Weekly has no partner filter. Its tiles represent rooms. The assignee controls live in the editor, and cards carry assignee badges. | `MobileMenages.tsx:96–116,257–295,364–367,465–473` |
| Grouping and sorting | One flat list in the incoming array order. There are no date, zone, or partner sections and no sorting by date, status or priority. A new row appends, an edit keeps its position, and completion does not move it. | `MobileMenages.tsx:96–116,118–138,187–189,324–336` |
| Pending and completed | Both statuses are shown whenever the date/recurrence and room filters include the row. | `MobileMenages.tsx:96–116,336–388` |
| Empty | The same centered pale sparkles and tidy message appears for any zero-row result, including a room with no matches. No separate missing-data, loading or retry state is implemented for the synchronous task list. | `MobileMenages.tsx:324–399` |

**Reproducible baseline.** The first week has seven seeded tasks, of which two are completed. The following week, 13–19 April, shows the four recurring rows. Garden in that following week shows zero. [Seed rows, `MobileAppTest.tsx:22–30`](../../Smart-Couple-Mobile-App-Website/src/pages/test/MobileAppTest.tsx) · [Filter and list, `MobileMenages.tsx:96–116,324–399`](../../Smart-Couple-Mobile-App-Website/src/pages/test/MobileMenages.tsx)

## 3. Add Task form

Create is the plus button in the Weekly header. It opens a two-step bottom sheet over Weekly. Each open starts a fresh blank task, independently of the selected week and room. Weekly has no selected day to pass to the editor. The date is initialized from the current UTC calendar date even while the list views April 2026 or a different filtered week.

| Step and field | Input, defaults and options | Requirement, validation and saved value | Source |
| --- | --- | --- | --- |
| 1 · Household zone | Single-select tile grid of the seven built-in zones and current custom zones. Starts with nothing selected, even when Weekly is room-filtered. | A truthy selection is required for Continue. The stored zone-name string is saved in `category`. Create/edit handlers contain an `Autres` fallback for a falsy value, although Continue normally prevents reaching Confirm that way. | `MobileMenages.tsx:6–14,118–136,218–223,428–451` |
| 1 · Task name | Single-line text input, empty on create. | Continue checks whether the string is truthy. There is no trimming, length limit or duplicate check, so whitespace alone passes. The raw string is saved in `name`. | `MobileMenages.tsx:118–136,218–223,438–453` |
| 2 · Assignee | Three mutually exclusive buttons. Florian is the default. Options are Florian, Sophie, and Florian & Sophie. | A value is always present with the normal controls. There is no unassigned option and no membership validation. Saves the chosen literal in `assignedTo`. | `MobileMenages.tsx:118–136,218–223,465–473` |
| 2 · Date | Native date input, prefilled with the UTC ISO date when Create is opened. | There is no required, min/max, past-date or reference-week check. The user can clear the field and still Confirm. A normal choice saves the date-only `YYYY-MM-DD` string, and clearing can save an empty string in `date`. | `MobileMenages.tsx:118–143,218–223,475–478,489–495` |
| 2 · Recurrence | One repeat-icon toggle, initially Once. The other state is Weekly. | Always present on step 2. There are no schedule parameters. Saves a Boolean `isRecurrent`. | `MobileMenages.tsx:118–136,218–223,480–486` |

Those five controls are the entire task form. There are no description, time or priority fields, including on edit. Fields are conditionally displayed by step. The two recurrence states use the same fields and the same Confirm action. [Editor markup, `MobileMenages.tsx:418–501`](../../Smart-Couple-Mobile-App-Website/src/pages/test/MobileMenages.tsx)

**Create workflow**

1. Tap **Create**, choose a room and enter a task name.
2. Tap **Continue** to advance. This writes nothing to the task array.
3. Choose an assignee, enter or keep the date, and optionally switch Once to Weekly. **Back** returns to step 1 with the draft preserved.
4. Tap **Confirm** to append a new pending task with a string ID from `Date.now()`. The sheet closes and draft state resets. Weekly keeps its existing date range and room filter, so a newly saved one-time task can be outside the visible result. Confirm is also the edit-save action. The task editor has no separate Add or Save button.
5. **Cancel** or tap the backdrop to close without saving. Opening Create again resets the draft, and opening Edit reloads the stored values.

Source `MobileMenages.tsx:118–158,216–224,404–451,465–501`.

**Add Category workflow.** Tap **Add Category +** to reveal an inline, autofocus, single-line name field. **OK** adds a truthy name with a navy star tile and clears the input. **X** hides the input and keeps the draft until a later successful add or remount. The ID is lowercased and whitespace runs become hyphens. Names are stored verbatim with no trim, duplicate rejection or length check. Custom tiles have a red cross that immediately removes the tile and clears the filter if it was selected. Removing a tile does not modify tasks bearing the name. The seven built-ins have no remove control. Source `MobileMenages.tsx:27,33–34,164–185,269–319`.

## 4. Assignment

The prototype models three string values and shows exactly one gold badge per card. A shared assignment is the single literal `Florian & Sophie`, with one row, one checkbox and one contribution to the weekly total. There are no per-partner completion records, independent participation states or authenticated partner accounts in this view. Each partner name is hard-coded, and any available card can be edited, completed or deleted in the same demo session. Use the editor's assignee row to change who the task is for. Source `MobileTypes.ts:3–11`, `MobileMenages.tsx:118–138,187–189,330–350,364–367,465–473,506–525`.

## 5. Recurrence

- **In Weekly:** Once uses the date filter. Weekly sets `isRecurrent = true`, which immediately passes the week filter for every week, including weeks before the stored date. There is no occurrence calculation or date projection in this tab. The card and options refer to the series row and the card always prints the original date. The room filter still applies. Source `MobileMenages.tsx:96–116,336–374,480–486`.
- **Completion:** The checkbox toggles the one row's status. The same state appears in earlier and later weeks, with no new row, reset, per-week completion, or next date. Reopening acts on the same row. Source `MobileMenages.tsx:187–189,336–354`.
- **Edit / delete:** The options sheet edits or removes the whole row. Renaming, redating, changing the rule to Once, or deleting applies wherever that row previously appeared. There is no occurrence selection, skip, series end, or this-and-following option. Source `MobileMenages.tsx:118–162,517–525`.
- **Calendar consumer:** Calendar separately projects a recurring date on the same parsed weekday on or after the stored date, with a derived ID combining row ID and date. Once matches the exact date string. This is computed display data only. The projection omits status, so completing a recurring task in Weekly does not remove it from Calendar or mark a particular Calendar occurrence complete. Source `MobileCalendar.tsx:84–127,193–218,260–279`.

## 6. Task cards, completion and task options

| Interaction or display | Actual behavior | Source |
| --- | --- | --- |
| Card information | Translated name where a built-in mapping exists, a small gold repeat icon when recurring, one gold assignee badge, the translated zone label and the original date as day/month. The date line is string formatting, with no time, overdue treatment or occurrence date. | `MobileMenages.tsx:356–375`, `translations.ts:204–235` |
| Complete or reopen | Tap the checkbox to toggle pending ↔ completed. The button stops the card click, so the options sheet stays closed. A completed shared task is complete for the entire row. | `MobileMenages.tsx:187–189,337–354` |
| Counters and visibility | The weekly total is unchanged on a toggle because it counts both states. There are no daily counters. The completed task stays in the same position. | `MobileMenages.tsx:96–116,187–189,324–350` |
| Completion presentation | The left stripe and checkbox turn gold, a white check appears, and the name, assignee pill and metadata drop to 60% opacity. The card adds a faint gold background class and right padding for a gold Done badge with white double-check. Cards opt into Motion layout animation and have CSS transitions. The check icon and badge are conditionally inserted without a dedicated exit animation. | `MobileMenages.tsx:337–388` |
| Tap the card body | Opens **Task Options** with the translated task name and three actions: Edit Task, Delete Task and Close. The sheet provides an action menu with the title, rather than a separate read-only field overview. Close and the backdrop dismiss it. | `MobileMenages.tsx:341–344,506–529` |
| Edit | Tap Edit Task. The options sheet closes and the two-step editor opens at step 1 with the stored zone, name, assignee, date and recurrence. Continue, Back, Confirm and Cancel behave as in creation. Confirm replaces editable fields on that ID and retains status and array position. A removed custom room can remain in the draft and pass Continue even though the room tile is unavailable. | `MobileMenages.tsx:118–158,418–501,517–519` |
| Delete | Tap Delete Task to remove the row immediately and close the sheet. There is no confirmation, undo, or single-occurrence choice. Cancel deletion by closing the options sheet before tapping Delete. | `MobileMenages.tsx:160–162,520–525` |

## 7. Date calculations and reproduced defects

**Week arithmetic.** The code copies the local anchor, interprets Sunday as weekday 7, and shifts any non-Monday anchor back with `setHours`. The filter explicitly normalizes start to Monday 00:00:00.000 and end to Sunday 23:59:59.999. The end uses `setDate(start.getDate() + 6)`. Both navigators use calendar-date arithmetic rather than elapsed milliseconds. Month and year rollovers are automatic. The long header formats both endpoints with localized month names and omits years, so 28 December 2026–3 January 2027 is correct but the year is implicit. Source `MobileMenages.tsx:49–94`.

**DST check.** Re-running the original date operations in Europe/Paris preserved the Monday/Sunday bounds for 23–29 March 2026 (spring change) and 19–25 October 2026 (fall change), and moved correctly to the following Monday. The source does not exhibit the elapsed-duration navigation drift recorded historically for Flutter in STATUS. The defect here is the separate UTC/date-only mismatch below.

| Finding | Reproduction or consequence | Source |
| --- | --- | --- |
| One-time Monday tasks can appear in the previous week west of UTC | `new Date("2026-04-06")` is UTC midnight. In America/Los_Angeles it's Sunday 5 April at 17:00 local. The task fails the 6–12 April test and passes the 30 March–5 April test. In Paris and Colombo it stays in the expected week. | `MobileMenages.tsx:83–103` |
| Create can default to the wrong local day | At 02:00 on 2 December in Colombo, `toISOString().slice(0, 10)` yields 1 December. The corresponding forward shift can happen late in the evening west of UTC. | `MobileMenages.tsx:41–46,140–143,218–223` |
| Recurring tasks appear before they begin and show a stale date | A recurring April seed appears when browsing the week before its date as well as every later week. The text remains the seed date. | `MobileMenages.tsx:99–103,372–374` |
| Blank date can be saved | Clearing the date and confirming creates an invalid date for the one-time filter, so the task disappears from Weekly. If Weekly recurrence is on, it bypasses the filter and appears with blank date text, while Calendar cannot project the invalid date. | `MobileMenages.tsx:99–103,129–138,372–374,475–495`, `MobileCalendar.tsx:95–120` |
| Calendar's own initial selection uses UTC | Calendar initializes its selected date from local midnight via ISO serialization, but grid day keys use local components. In Colombo this can initially select 5 April while the fixture anchor is 6 April. This is a related Calendar handoff discrepancy, independent of Weekly navigation. | `MobileCalendar.tsx:26,53–79,193–218` |
| Overdue | Weekly defines no overdue bucket, style or carry-forward rule. A past one-time task remains reachable in its own week, and a recurring past task follows the recurrence bypass. | `MobileMenages.tsx:96–116,336–388` |

## 8. Data and persistence

| Field | Stored representation |
| --- | --- |
| `id` | String. Seeded keys or timestamp in milliseconds converted to a string. |
| `name` | Task name string, unchanged by localization at write time. |
| `category` | Zone display name in the source data, generally a French built-in label or a custom string. |
| `assignedTo` | One of Florian, Sophie, Florian & Sophie. |
| `date` | String intended as a date-only `YYYY-MM-DD` value. |
| `status` | `À faire` or `Terminé`, with all new tasks pending. |
| `isRecurrent` | Optional Boolean in the interface, explicitly Boolean on create/edit. |

Source `MobileTypes.ts:3–11`, `MobileAppTest.tsx:22–30`, `MobileMenages.tsx:118–143,187–189`.

- **Tasks** live in the Mobile Test parent's React `useState` array. Create, edit, checkbox and delete update that array. Switching views inside Tasks or navigating away and back within Mobile Test keeps the tasks. The same array is the input to the other Tasks views, which are outside the scope of this report. Reloading or remounting the parent resets tasks to the fixture set. There is no task localStorage, API, Supabase or external sync in the traced path. Source `MobileAppTest.tsx:15–30,195–199`, `MobileMenages.tsx:16–24,96–116,118–162,187–189`.
- **Room catalog and selection** live in the Tasks child. They reset on leaving Tasks and returning, although tasks with those room names can remain in the parent array. Custom zones can therefore disappear from both grids while their label stays on an existing card. Source `MobileMenages.tsx:26–34,164–185,269–295,428–435`, `MobileAppTest.tsx:195–199`.
- **Calendar** receives the same parent array. Task markers and the day list are derived from that data by Calendar's own date logic. A completed task still supplies a chore marker. Weekly and Calendar can disagree on whether a recurring task should appear before its anchor. Source `MobileAppTest.tsx:195–199`, `MobileCalendar.tsx:95–127,193–218,260–279`.

## 9. UI to preserve in Flutter

| Area | Reference treatment | Source |
| --- | --- | --- |
| Color and type | Royal navy `#1F4E79`, gold `#D4AF37`, light gold `#F4E4BC`, background gray `#F8F9FA`, white content, cream status/navigation `#FFF9E5`, Tailwind gray secondary labels and red delete actions. Business text and controls inherit Inter. Main and sheet titles are bold Playfair Display. Styles use uppercase and tight or wide tracking according to context. | `src/index.css:1–29`, `MobileAppTest.tsx:115–128,206–232`, `MobileMenages.tsx:194–249,421–425,458–462,512–525` |
| Shell and header | The website demo handset is 375×812 CSS px with a navy frame. Within it, the white Tasks surface has a padded chevron/title row and four compact equal-width buttons with 8 px gaps, 12 px corners and 2 px borders. The selected Weekly tile is navy and white with a medium shadow, while the other header actions are white with gold outlines. Solid icons are calendar-week, plus, clock and double-check. The selected broom in the bottom bar is navy, scales to 110%, gains a tinted rounded tile, exposes its label and uses a sliding dot. | `MobileAppTest.tsx:115–133,206–236`, `MobileMenages.tsx:194–239` |
| Week range and rooms | Gray week bar, rounded 16 px corners, soft shadow, hairline-looking translucent gold 2 px outline, 16 px padding and muted navy chevrons. Its centered range is 10 px bold, tracked and uppercase. Room tiles form a four-column 12 px-gap grid with 16 px corners, 12 px padding and 32 px colored icon squares. Symbols/colors are utensils/orange, couch/blue, bed/indigo, sink/cyan, leaf/green, shirt/pink, ellipsis/gray, and custom star/navy. Active filter is raised and scaled to 105% with a navy background. Add Category uses a dashed gold outline. | `MobileMenages.tsx:6–14,164–171,241–321` |
| List and cards | Main scroll area has 24 px horizontal and 32 px bottom padding. The 11 px section label and 9 px count are tracked uppercase. Cards have a 12 px vertical gap, 16 px interior padding, 16 px radius, translucent gold border, soft shadow and 6 px stripe. The checkbox is 24 px square rounded to 8 px. The 12 px title truncates, and assignee, zone and date use distinct compact styles. A 16 px right inset anchors the completed badge. | `MobileMenages.tsx:255–256,324–399` |
| Editor and options | Both are white bottom sheets with 40 px top corners, a 4 px gold top rule, 32 px padding and a 48×6 px pale handle. The overlay is navy at 40% with a small backdrop blur. Sheet title is 20 px serif with uppercase tracking. Step 1 has four room columns, gold selected tiles and a gray input with slim gold border. Step 2 has three assignee columns with navy active state, a two-column date and repeat row, outlined Back and gold Confirm. Options uses a navy pencil button, red trash action and bordered Close. Global bottom navigation sits outside the sheet overlay. | `MobileMenages.tsx:404–529`, `MobileAppTest.tsx:131–133,204–236` |
| Shadows and motion | Soft shadow is `0 10px 20px rgba(0,0,0,.05)`. Premium sheet shadow is `0 20px 40px rgba(31,78,121,.1)`. The overlay fades, the editor slides vertically with spring stiffness 200/damping 25, and the options sheet uses the same translation with Motion defaults. Cards use layout motion and CSS transitions, room selection changes scale, and the inline category form fades up over 0.8 s. Preserve the existing states, spacing and motion feel when correcting behavior. | `src/index.css:14–15,40–43,55–57`, `MobileMenages.tsx:275–290,299–300,337–388,404–417,506–509` |

## 10. Limitations and recommended requirements

**Implemented in the reference.** Seven-day navigation by range, room filters, custom room add/remove for the current Tasks mount, one combined result count, ordered cards and a shared checkbox, a two-step create/edit flow, immediate row removal, and Calendar display based on the shared in-memory data.

**Incomplete prototype behavior.** The default date is fixture-driven, the two UTC/local mismatches affect date semantics, and the repeat marker has no independent Weekly occurrences. Missing validation accepts blank dates, whitespace-only titles and duplicate rooms. Timestamp IDs can collide if multiple creations share the same millisecond. Category removal or remount leaves names on tasks without a corresponding tile. The zero counter uses singular grammar. Day cells, indicators, date selection, partner filters, overdue signals, an occurrence menu and delete confirmation are absent from the reference and need a product decision before any addition. Source `MobileMenages.tsx:26–32,41–47,83–116,118–185,241–322,324–399,438–495,506–525`.

**Missing backend functionality.** There is no durable task/category record, identity or workspace authorization, multi-client synchronization, recurrence exception or completion history. There is no storage-level uniqueness, audit data, concurrency control or save/retry contract in the web prototype.

**Recommended Flutter requirements**

1. Keep the original week-range bar, room grid, flat cards, options and two-step form. Use real local today on entry and validate task name, zone and date. Define the Create default explicitly as local today, or as an intentional in-week date when browsing another week. Do not present a selected-day default unless day selection is approved.
2. Evaluate date-only values as calendar days using the agreed workspace time zone for today. Use Monday-inclusive and next-Monday-exclusive bounds with calendar-day arithmetic. Test DST, Sunday and Monday boundaries, month/year rollovers and time zones east and west of UTC. Define how a save outside the current filters is acknowledged.
3. Resolve assignees from the workspace roster and keep Both as one task and one visible occurrence. Decide whether to keep shared completion at the occurrence level. If recurring rows become true occurrences, show their occurrence dates, and use the same recurrence semantics in Weekly and Calendar.
4. Decide edit and delete scope before introducing occurrence actions. If approved, explicitly support this occurrence, following occurrences or the entire series as applicable. Keep loading, empty and failed-save states distinct, preserve drafts on failure, and keep the reference visual treatment.

**Recommended Supabase requirements**

1. Review the existing task implementation against the verified contract. Store date-only values as SQL `date`, use UUID record IDs and workspace-scoped categories with stable IDs, and resolve assignees through workspace membership with member-only read/write policies. Enforce trimmed-name, category and date rules in the write path.
2. If true weekly recurrence is approved, give each occurrence a stable key consisting of series ID and occurrence date. Represent completion and any exceptions per occurrence and validate assignment and completion changes transactionally. Make retries idempotent and ensure two partner sessions see one shared outcome.
3. Have Weekly and Calendar read a common date-range projection. Test one-time and shared CRUD, both partners' synchronization, outsider isolation, recurrence anchoring and independent completion, deletion scope, persistence on reload, and behavior across daylight-saving boundaries before approving rollout.

**Recommended next step.** Review parity decisions for local-date defaults, per-occurrence recurrence and shared completion. Turn the accepted behavior into cross-view acceptance cases before changing the app or database.

---

<a id="reference-ui-backend-mapping"></a>

## UI_BACKEND_MAPPING.md

# SmartCouple — UI to backend mapping

The registration language link opens the shared locale picker. Registration sends the selected locale through the authentication controller to Supabase Auth metadata as `preferred_language`, which the existing verified profile initialization reads. Expense and budget forms now source currency from the workspace for new rows and from the stored record when editing. The existing workspace-name settings call continues to send the workspace's stored currency.

Audit of commit `e91d82c` (branch `ui/original-restoration`), 1 December 2026. Every functional control in the production (Supabase) build is traced from UI → controller/mixin → Riverpod provider → repository → table or RPC. Demo-only screens reachable only in non-Supabase builds (`HomeScreen`, `FinanceScreen`, `ShoppingScreen`, `TasksScreen`, `CalendarScreen`, `WorkspaceScreen`, `SettingsScreen`, `NotificationsScreen`, `ArticleLibrary`) are listed in §12. No UI was changed.

## Legend

**Verification status**
- **Live** — verified on Android against production in an earlier session (STATUS.md).
- **Disp.** — verified on a disposable database by SQL/REST/concurrency suites (earlier session) or this audit's harness.
- **Test** — covered by the Flutter test suite.
- **Code** — traced in code only in this audit; never executed end to end through the restored UI.
- **Blocked** — needs a device, inbox, second account or full Supabase stack that was unavailable.
- **Local** — needs a migration or function that is not deployed to production.

**Shared plumbing.** All household writes go through `HouseholdActions` (`lib/features/household/household_actions.dart`) and `HouseholdRepository` (`lib/features/household/household_data.dart:88-191`):
- `openEditor` (line 261) opens `HouseholdRecordEditor` (`record_editor.dart`). On save the editor calls `repository.save` directly.
- `mutate` (line 313) serializes quick actions behind one `busy` flag and shows `householdSaveError` on failure.
- Reads use `householdRowsProvider(table, month)` (`household_data.dart:37`).
- Member names come from `workspacePeopleProvider`, which calls RPC `workspace_member_names`.
- Scope is `householdScopeProvider`: verified session plus a workspace the caller belongs to.

Every repository call re-checks that the Supabase user is unchanged and verified (`_verify`, line 92). Every table filters by `couple_id`. After a successful write the screen invalidates all `householdRowsProvider` instances. The database trigger `household_updates()` also broadcasts on `household:<workspace>`, and `householdRealtimeProvider` (line 60) invalidates all household queries on every event. No household write is optimistic: checkbox fills, strike-through, fades and the "Terminé" badge render only from refetched rows.

## 1. Startup, routing and session

| Screen | UI Action | Controller | Provider | Repository | Table/RPC | Expected Behavior | Actual Behavior | Verification Status | Issue ID |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Startup (`main.dart:36-127`) | Cold start | `_SupabaseStartup` | overrides for all repositories | `Supabase.initialize` (PKCE, custom session storage) | Supabase Auth | Validate config, init client, show localized error if invalid | As expected; 2 s brand splash (`LaunchSplash`) | Test, Live | — |
| Router (`app_router.dart:58-176`) | Every navigation | `GoRouter.redirect` | `authSessionProvider`, `supabaseAuthFlowProvider`, `supabaseProfileProvider`, `supabaseWorkspaceProvider`, `incomingInvitationsProvider` | — | — | Unauthenticated → login; unverified → verify; no workspace → workspace/join; member → household | As expected | Test, Live | — |
| Shell (`app_router.dart:299-345`) | App resume | `AppLifecycleListener.onResume` | invalidates workspace, invitations, partner name, `householdRowsProvider` | — | all reads | Refresh stale data on resume | As expected; `workspacePeopleProvider` not refreshed | Code | AUD-024 |
| Shell | Bottom navigation (5 tabs), Android Back | `_WorkspaceShell` | `StatefulShellRoute.indexedStack` | — | — | Switch module; Back returns to Home | As expected | Test, Live | — |
| Shell | Realtime subscription | `householdRealtimeProvider` | — | `client.channel('household:<id>', private)` | `realtime.messages` policy `household_broadcast_read` | Invalidate data on partner changes; clean up on logout | Subscribes per workspace; removed on dispose; invalidates **all** household queries per event | Disp. (backend), Blocked (Android two-partner) | AUD-025 |
| Session | Token expiry / refresh | `SupabaseAuthRepository.watchSession` (`supabase_auth_repository.dart:101-127`) | `authSessionProvider` | GoTrue | — | Keep user signed in while refreshable | Expired-but-refreshable token publishes `null` until refresh event | Code | AUD-027 |

## 2. Authentication

| Screen | UI Action | Controller | Provider | Repository | Table/RPC | Expected Behavior | Actual Behavior | Verification Status | Issue ID |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Welcome | Login / Register / Language buttons | — | — | — | — | Navigate | `context.push` | Test | — |
| Language (`/language`) | FR / EN | `_LanguageOptions` | `localeProvider` (in-memory) | — | — | Choose language before sign-in | Local state only (no profile yet) | Test | — |
| Register | Submit name, email, password ×2 | `RegistrationController.submit` | `registrationControllerProvider` | `SupabaseAuthRepository.register` (`:132`) | `auth.signUp` (metadata `display_name`, `preferred_language`; redirect `…://auth/confirm`) | Create account, require email confirmation | Password ≥ 8, match check; duplicate email is treated as success (no account enumeration); name > 50 chars falls back to "SmartCouple" in `initial_username` | Test (unit); Live: account creation reported | — |
| Verify email | "I verified" / auto on resume | `VerificationController.check` | — | `refreshVerification` | session claims | Proceed once confirmed | As expected | Test | — |
| Verify email | Resend (60 s cooldown) | `VerificationController.resend` | — | `sendVerification` | `auth.resend(signup)` | New email | STATUS: earlier resend showed success without delivery | Blocked (inbox) | AUD-001 |
| Verify email | Sign in with pending email | — | — | `signOut` | — | Go to login prefilled | As expected | Test | — |
| Deep link `…://auth/confirm` | Open confirmation link | `handleCallback` (`:211`) | `supabaseAuthFlowProvider` | `exchangeCodeForSession` | GoTrue PKCE | Return to app signed in | STATUS: first live link did not return to the app; fresh-inbox retest pending | Test (unit), Blocked (live) | AUD-001 |
| Login | Submit | `LoginController.submit` | `authSessionProvider` | `login` | `signInWithPassword` | Session; unconfirmed → verify screen | As expected; errors mapped (`_authError`, `auth_screens.dart:493`) | Test, Live | — |
| Forgot password | Submit email | `PasswordResetController.submit` | — | `resetPassword` | `resetPasswordForEmail` (redirect `…://auth/recovery`) | Recovery email | Implemented | Blocked (inbox) | — |
| Deep link `…://auth/recovery` → New password | Submit new password | `updateRecoveredPassword` (`:265`) | flow stage `recovery` | `updateUser` then `signOut` | GoTrue | Set password, sign out, show login | Recovery session not persisted (`pausePersistence`) | Test (unit), Blocked (live) | — |
| Auth link error | Retry | `dismissLinkError` | flow | — | — | Clear error | As expected | Test, Live | — |
| Any screen | Sign out | `LoginController.signOut` / `AccountSignOutButton` | `authSessionProvider` | `signOut` | GoTrue | Clear session; providers drop data; channel removed | As expected | Test, Live | — |

## 3. Dashboard (`HouseholdHome`, `household_home.dart`)

| Screen | UI Action | Controller | Provider | Repository | Table/RPC | Expected Behavior | Actual Behavior | Verification Status | Issue ID |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Dashboard | Greeting "own & partner" | — | `supabaseProfileProvider`, `connectedPartnerNameProvider` | `PostgrestProfileRepository.load`, invitation repo | `profiles`, RPC `load_workspace_partner_name` | Real names | Real names; falls back to workspace name | Live | — |
| Dashboard | Avatar → profile sheet | `showProfileSheet` | — | — | — | Couple photo | Always shows bundled `assets/images/couple.jpg` (demo provider default) | Code | AUD-023 |
| Dashboard | Workspace card (name, partner, `n / 2`) → `/workspace` | — | `supabaseWorkspaceProvider` | `PostgrestWorkspaceRepository.load` | `couple_members`, `couples` (+roster) | Live roster | Correct; not pushed when partner joins/leaves | Live; Code (sync) | AUD-005 |
| Dashboard | "Invite partner" (owner, empty seat) | `context.go('/workspace/invite')` | — | — | — | Visible only for owner with free seat | As expected; stays visible after partner joins until resume | Code | AUD-005 |
| Dashboard | Finance caption (month total per currency) | — | `householdRowsProvider(expenses, month)` | `load` | `expenses` | Separate totals per currency | Correct (`currencyTotals`) | Test (helper), Live | — |
| Dashboard | Tasks / Shopping caption (pending count) | — | `householdRowsProvider(tasks/shopping)` | `load` | `household_tasks`, `shopping_items` | Pending count | Correct | Live | — |
| Dashboard | Calendar caption (upcoming this month) | — | `householdRowsProvider(calendar, month)` | `load` | `calendar_events` | Upcoming events in the month | Counts events of the current month that have not ended | Live | — |
| Dashboard | 4 shortcut cards | `context.go(path)` | — | — | — | Open module | As expected | Test, Live | — |
| Dashboard | Featured article + "Voir tout" (flag) | — | `publishedArticlesProvider(null)` | direct Postgrest | `relationship_articles` | Newest published article | Hidden unless `ENABLE_RELATIONSHIP_ARTICLES`; table not in production | Local | AUD-009 |

## 4. Profile sheet, profile and account

| Screen | UI Action | Controller | Provider | Repository | Table/RPC | Expected Behavior | Actual Behavior | Verification Status | Issue ID |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Profile sheet | FR / EN switch | `_ProfileSheetState._language` → `SupabaseProfileController.save` | `supabaseProfileProvider` → app `locale` | `PostgrestProfileRepository.update` | `profiles.preferred_language` (column grant) | Persist preference and switch app language | Implemented; saves only when changed; error snackbar | Code (restored sheet); Live (old profile form) | — |
| Profile sheet | Profile / Workspace buttons | `Navigator.pop(path)` → `context.go` | — | — | — | Navigate | As expected | Test | — |
| `/account/profile` | Edit username + language, Save | `_ProfileDetailsState._save` | `supabaseProfileProvider.notifier.save` | `update` | `profiles` (`username`, `preferred_language`) | Validate 1–50 chars, no control chars; persist | As expected; DB check mirrors client | Live, Test | — |
| `/account/profile` | Retry / missing profile | `invalidate` | `supabaseProfileProvider` | `load` → `ensure_my_profile` | RPC `ensure_my_profile` | Create missing profile | As expected | Test, Disp. | — |
| `/account/profile` | Change password | `_sendRecovery` | `passwordResetControllerProvider` | `resetPassword` | GoTrue | Send recovery to own verified email | Implemented | Blocked (inbox) | — |
| `/account/profile` | Privacy / Terms / Support links | `_open` | — | — | — | Open official HTTPS pages | Hidden: no `PRIVACY_POLICY_URL`, `TERMS_URL`, `SUPPORT_URL` defines supplied | Code | AUD-006 |
| `/account/profile` | App version | — | — | — | — | Show build version | `FLUTTER_BUILD_NAME` define, default `1.0.0` | Code | AUD-035 |
| `/account/profile` | Delete account (flag) | `_AccountRemovalDialogState._delete` | — | `client.functions.invoke('delete-account')` | Edge Function; trigger `before_account_delete` | Re-auth with password, delete, preserve shared records | Hidden unless `ENABLE_ACCOUNT_DELETION`; function not deployed (404) | Disp. (earlier HTTP suite), Local | AUD-009, AUD-032, AUD-033 |
| `/account/profile` | Sign out | `AccountSignOutButton` | — | `signOut` | GoTrue | Sign out | As expected | Live | — |

## 5. Workspace and invitations

| Screen | UI Action | Controller | Provider | Repository | Table/RPC | Expected Behavior | Actual Behavior | Verification Status | Issue ID |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `/workspace` (no workspace) | Create workspace (name, currency, default EUR) | `_WorkspaceFormState._submit` → `SupabaseWorkspaceController.save` | `supabaseWorkspaceProvider` | `create` | RPC `create_couple` | Atomic workspace + owner seat; duplicates prevented | As expected; `23505` reloads existing | Live, Disp. (race) | — |
| `/workspace` | View name, currency, members, partner | — | `supabaseWorkspaceProvider`, `connectedPartnerNameProvider` | `load`, `partnerName` | `couples`, `couple_members`, RPC `load_workspace_partner_name` | Accurate | As expected | Live | — |
| `/workspace` | Refresh | `invalidate` | workspace, partner name | — | — | Reload | As expected | Code | — |
| `/workspace/settings` | Edit name / currency (owner) | `SupabaseWorkspaceController.save` | — | `update` | RPC `update_couple_settings` | Owner only | As expected; partner sees read-only | Live, Disp. | — |
| `/workspace/settings` | Leave workspace (flag) | `_LeaveWorkspaceButtonState._leave` | invalidates workspace + invitations | `client.rpc` | RPC `leave_workspace` → `depart_workspace` | Leave; transfer ownership; archive if empty | Hidden unless `ENABLE_WORKSPACE_DEPARTURE`; migration `0900` not in production | Disp., Local | AUD-009 |
| `/workspace/invite` | Send invitation (email) | `PartnerInvitationScreen` action | `outgoingInvitationsProvider` | `PostgrestInvitationRepository.create` | RPC `create_partner_invitation` | Owner only; one pending per email; workspace not full | As expected; errors mapped (`22023`, `P0701`, `P0702`, `23505`) | Disp., Live (one acceptance) | — |
| `/workspace/invite` | Outgoing list + Revoke | — | `outgoingInvitationsProvider` | `outgoing`, `revoke` | RPCs `load_outgoing_partner_invitations`, `revoke_partner_invitation` | Status list incl. expired | As expected | Disp. | — |
| `/workspace/join` | Incoming list | — | `incomingInvitationsProvider` | `incoming` | RPC `load_incoming_partner_invitations` | Pending, unexpired, recipient without workspace | As expected | Disp., Live | — |
| `/workspace/join` | Accept | — | invalidates workspace | `accept` | RPC `accept_partner_invitation` | Join as partner; revoke other pending; race-safe | As expected | Disp. (race), Live (one) | — |
| `/workspace/join` | Decline | — | — | `decline` | RPC `decline_partner_invitation` | Decline | As expected | Disp. | — |
| `/workspace/join` | Create own workspace instead | `context.go` | — | — | — | Navigate | As expected | Test | — |
| Owner's session | Partner accepts elsewhere | — | none (no subscription) | — | no trigger on `couple_members` | Owner sees partner promptly | Only after app resume or manual refresh | Code, Disp. (probe P7) | AUD-005 |

## 6. Finance (`FinanceView`, `finance_view.dart`)

| Screen | UI Action | Controller | Provider | Repository | Table/RPC | Expected Behavior | Actual Behavior | Verification Status | Issue ID |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Finance | Tabs Dashboard / Expenses / Analysis | `_FinanceViewState._tab` | — | — | — | Switch tab | As expected | Test (render) | — |
| Dashboard tab | Month select (past 24 months + next) | `_MonthSelect` | `householdRowsProvider(expenses/budgets, month)` | `load` (`spent_on` / `month` in range) | `expenses`, `household_budgets` | Reload month | As expected; older months unreachable | Code | — |
| Dashboard tab | Budget amount(s) | — | budgets query | `load` | `household_budgets` | Show monthly budget per currency | As expected | Code | — |
| Dashboard tab | Tap budget amount → edit | `openEditor(budgets, row)` | — | `save` (update) | `household_budgets` | Edit amount/currency | As expected | Code | — |
| Dashboard tab | Pencil icon | `openEditor(budgets, row: first)` | — | `save` | `household_budgets` | Add or edit budget | Edits the **first** budget when one exists; cannot add a 2nd currency; no delete | Code | AUD-010 |
| Dashboard tab | Allocation cards per member | — | expenses + `workspacePeopleProvider` | `load`, RPC | `expenses`, `workspace_member_names` | Spend per member | Per-currency totals by `paid_by`; unknown-payer rows excluded | Code | AUD-014 |
| Expenses tab | "+" → two-step transaction sheet | `openEditor(expenses)` | — | `save` (insert) | `expenses` (title, description, category, amount_minor, currency, spent_on, paid_by, split_minor) | Validate and insert | Payload identical to pre-restoration editor (`d5ca3bf`) | Code (no production save test) | AUD-008 |
| Transaction sheet | Category grid + custom category dialog | `_categoryGrid`, `_customCategory` | categories from current month's rows | — | `expenses.category` (free text ≤ 60) | Preset and custom categories | Custom categories not stored; only those used this month reappear | Code | AUD-007 |
| Transaction sheet | Amount, currency chips, date picker, payer chips, split (none / equal / custom) | `_payload` (`record_editor.dart:335-368`) | — | — | `amount_minor` 1–999 999 999, `split_minor` 0…amount, payer must be member (trigger) | Exact minor units; validation | Correct conversion (`amountInMinorUnits`); errors generic | Test (helper), Code | AUD-011 |
| Expenses tab | Month select, Sort (date / name) | local state | expenses query | — | — | Filter and sort | Date sort ascending; ties unordered | Code | — |
| Expenses tab | Row tap → edit | `openEditor(expenses, row)` | — | `save` (update `.eq(id).eq(couple_id).select.single`) | `expenses` | Update | As expected | Code | — |
| Expenses tab | Trash → confirm → delete | `deleteRecord` → `mutate` | — | `remove` | `expenses` | Delete; error if not deleted | Zero-row delete reports success | Code, Disp. (probe P5) | AUD-020 |
| Analysis tab | Budget vs expenses bars, savings, status %, month | `_analysis` | expenses + budgets | — | — | Correct, bounded chart | Bars overflow when spent > ~1.2× budget; "primary" currency from first budget row; status % sign hidden | Code; reproduced | AUD-003, AUD-012, AUD-013 |
| Analysis tab | Member share bars + breakdown | `_analysis` | + people | — | — | Shares of month spend | First two members, primary currency, known payers only | Code | AUD-014 |
| Analysis tab | Category breakdown | `_analysis` | — | — | — | Per category, % of spend | Correct for primary currency; other currencies listed below | Code | — |
| Analysis tab | "Budget" button when none | `openEditor(budgets)` | — | `save` | `household_budgets` | Create budget | As expected; duplicate → generic error | Code, Disp. (P1) | AUD-011 |

## 7. Shopping (`ShoppingView`, `shopping_view.dart`)

| Screen | UI Action | Controller | Provider | Repository | Table/RPC | Expected Behavior | Actual Behavior | Verification Status | Issue ID |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Shopping | Counter band (total / to buy / bought) | — | `householdRowsProvider(shopping)` | `load` | `shopping_items` | Live counts | Correct | Code | — |
| Shopping | Quick add (name, qty, unit, category, +) | `_add` → `mutate` | — | `save` (insert) | `shopping_items` | Insert; keep input on failure | Inserts; **clears input even when the save failed** | Code; reproduced | AUD-004 |
| Shopping | Unit dropdown (`u, kg, g, L, ml, paq`) | local | — | — | `unit` text ≤ 30 | Localized units | Fixed list, French abbreviations in EN | Code | AUD-030 |
| Shopping | Checkbox (bought / pending) | `setCompleted` → `mutate` | — | `save({completed})` | `shopping_items.completed`; trigger sets `completed_at/by` | Animate only after success | Not optimistic: animation follows refetch | Code, Disp. | AUD-021 |
| Shopping | Tap item / pen → edit sheet | `openEditor(shopping, row)` | — | `save` (update) | title, quantity, unit, category, notes | Validate and update | Quantity > 3 decimals rounded by DB | Code, Disp. (P2) | AUD-022 |
| Shopping | Trash → confirm → delete | `deleteRecord` | — | `remove` | `shopping_items` | Delete | Zero-row delete reports success | Code | AUD-020 |
| Shopping | "Clear" bought items → confirm | `mutate(clearPurchased)` | — | `clearPurchased` | delete where `completed` | Remove bought items | As expected; enabled only when bought > 0 | Code | — |
| Shopping | "Main list" subtitle | — | — | — | — | (reference: multiple lists) | Static label; single list | Code | see gap report |

## 8. Household tasks (`TasksView`, `tasks_view.dart`)

| Screen | UI Action | Controller | Provider | Repository | Table/RPC | Expected Behavior | Actual Behavior | Verification Status | Issue ID |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Tasks | View button "Semaine" | `_view = week` | `householdRowsProvider(tasks)` | `load` (all tasks) | `household_tasks` | Tasks due in the week | Due in week **plus every undated task**; overdue tasks from earlier weeks hidden | Code | AUD-015 |
| Tasks | View button "Créer" | `openEditor(tasks)` | — | `save` (insert) | title, description, assigned_to, due_on, priority | Create task | As expected | Code | AUD-008 |
| Tasks | View button "À faire" | `_view = upcoming` | — | — | — | Pending tasks | All pending tasks (any date) | Code | AUD-016 |
| Tasks | View button "Terminé" | `_view = completed` | — | — | — | Completed tasks | As expected | Code | AUD-016 |
| Tasks | Week ◀ ▶ | `_weekStart ± 7 days` | — | — | — | Monday–Sunday weeks | Drifts to Sunday–Saturday after crossing DST (Europe/Paris); chevrons announce "month" | Reproduced (simulation) | AUD-002, AUD-019 |
| Tasks | Member filter tiles / clear | `_person` | `workspacePeopleProvider` | RPC | `workspace_member_names` | Filter by assignee | Week view only; reset on view switch | Code | AUD-016 |
| Tasks | Checkbox complete / reopen | `setCompleted` | — | `save({completed})` | `household_tasks.completed` + trigger | Persist; animate after success | Not optimistic | Code, Disp. | — |
| Tasks | Card tap → details sheet → Edit / Delete | `_details` → `openEditor` / `deleteRecord` | — | `save` / `remove` | `household_tasks` | Edit or delete | As expected; delete zero-row silent | Code | AUD-020 |
| Task editor | Assignee chips | `_peopleOptions` | people | — | trigger `validate_household_member('assigned_to')` | Only workspace members | Enforced by DB; former member kept when unchanged | Disp. | — |
| Task card | Overdue indicator | `dayKey(now)` compare | — | — | `due_on` | Overdue when pending and past due | Correct (local date) | Code | — |

## 9. Calendar (`CalendarView`, `calendar_view.dart`)

| Screen | UI Action | Controller | Provider | Repository | Table/RPC | Expected Behavior | Actual Behavior | Verification Status | Issue ID |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Calendar | Month ◀ ▶ | `_month` | events, expenses (month), tasks (all) | `load` (calendar `or()` overlap filter) | `calendar_events`, `expenses`, `household_tasks` | Load month | As expected (UTC conversion of local bounds) | Test (helpers), Code | — |
| Calendar | Grid activity dots (finance, chore, event) | `_activities` | same | — | `spent_on`, `due_on`, `eventOnDay` | Dots for any visible day | Adjacent-month days lack dots (data not loaded) | Code | AUD-017 |
| Calendar | Tap day → spring day sheet | `_sheet(true)` | — | — | — | Show day's activities | Expenses + due tasks + events merged | Code | — |
| Day sheet | Tap activity → editor (expense / task / event) | `openEditor(kind, row)` | — | `save` | relevant table | Edit | As expected | Code | — |
| Day sheet | Delete event | `deleteRecord(calendar)` | — | `remove` | `calendar_events` | Delete event only | As expected | Code | AUD-020 |
| Calendar | "+" new event | `openEditor(calendar, day)` | — | `save` (insert) | title, description, category, all_day, starts_at/ends_at or start_date/end_date | Validate range; all-day inclusive | Client checks end ≥ start (all-day) / end > start (timed); DB check mirrors | Code, Disp. | — |
| Calendar | Load failures | — | — | — | — | Show retry | Only event failures shown; expense/task failures silent | Code | AUD-018 |

## 10. Relationship articles (flag `ENABLE_RELATIONSHIP_ARTICLES`, default off)

| Screen | UI Action | Controller | Provider | Repository | Table/RPC | Expected Behavior | Actual Behavior | Verification Status | Issue ID |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Library `/articles` | Load, refresh, pull-to-refresh | — | `publishedArticlesProvider(null)` | direct Postgrest, pages of 100 | `relationship_articles` (`status = published`) | Published only | As expected; RLS also hides drafts | Disp. (SQL suite), Local | AUD-009 |
| Library | Category chips | local `_category` | — | — | `category` | Filter | As expected (shown when > 1 category) | Code | — |
| Reader `/articles/:id` | Open article | — | `publishedArticlesProvider(id)` | Postgrest | same | FR fallback for missing EN; https cover only | As expected; Markdown links inert, images suppressed | Code | AUD-031 |

## 11. Database objects referenced by the client

| Object | Client use |
| --- | --- |
| `profiles` | select own, update `username` / `preferred_language` |
| `couples` | select (with embedded `couple_members(user_id)`) |
| `couple_members` | select own membership |
| `expenses`, `household_budgets`, `shopping_items`, `household_tasks`, `calendar_events` | select / insert / update / delete through `HouseholdRepository` |
| `relationship_articles` | select published (flag) |
| `realtime.messages` (Broadcast) | private channel `household:<id>` |
| RPCs | `ensure_my_profile`, `create_couple`, `update_couple_settings`, `create_partner_invitation`, `load_incoming_partner_invitations`, `load_outgoing_partner_invitations`, `accept_partner_invitation`, `decline_partner_invitation`, `revoke_partner_invitation`, `load_workspace_partner_name`, `workspace_member_names`, `leave_workspace` (flag) |
| Edge Function | `delete-account` (flag) |
| Not used by the mobile app | `invitations` (direct), `admin_users`, `is_article_admin()` (website only) |

## 12. Demo and legacy surfaces (not reachable in the production build)

`createAppRouter` mounts demo screens only when `activeSupabaseAuthProvider` is null (tests and legacy builds). In the production build the Supabase branch is always taken, so the demo data in `features/*/data/demo_*.dart` is not used by any production route.

The one production dependency on demo code is `profilePhotoProvider` (`core/services/demo_state.dart:90`). It drives `CoupleAvatar` in the dashboard and profile sheet (AUD-023). `localeProvider` (same file) is legitimately used for the pre-login language choice. Firebase repositories (`auth_repository.dart`, `user_profile_repository.dart`, `couple_workspace_repository.dart`) remain for the legacy integration tests only (AUD-029).

## Finance mapping after implementation — 1 December 2026 (local)

| UI control | Controller / provider | Repository call | Supabase |
| --- | --- | --- | --- |
| Finance tabs Dashboard, Expenses, Debts, Analysis | `FinanceView` | — | — |
| Month select (all tabs) | `financeOverviewProvider(month)` | `FinanceRepository.overview` | `rpc finance_overview` |
| Target card pencil and allocation card pencils | `_PlanEditor` | `setPlan` | `rpc set_budget_plan` |
| Expenses "+" / row tap | `openExpenseEditor`, `ExpenseEditor` | `saveExpense` (all, occurrence or following) | `rpc save_expense` |
| Category "Ajouter" tile | `ExpenseEditor._addCategory` | `addCategory` / `categories` | `expense_categories` insert and select |
| Expense trash | `deleteExpenseOccurrence` | `deleteExpense` | `rpc delete_expense` |
| Debts introduction "Ne plus afficher" | `DebtsTab._hideIntro`, `debtsIntroHiddenProvider` | `hideIntro` / `introHidden` | `profiles.finance_debts_intro_hidden` |
| Ledger rows | `financeLedgerProvider` | `ledger` | `rpc finance_debt_ledger` |
| Ledger checkmark | `DebtsTab._toggle` | `settle` / `reverse` | `rpc record_settlement` / `reverse_settlement` |
| New Balance form | `DebtsTab._addBalance` | `addBalance` | `rpc add_debt_balance` |
| Month sheet: edit or delete a manual balance | `DebtMonthSheet` | `updateDebt` / `deleteDebt` | `finance_debts` update and delete |
| Month sheet: payment form and reverse | `DebtMonthSheet` | `settle` / `reverse` | settlement RPCs |
| Analysis charts | `FinanceSummary` (pure) | `overview` | `rpc finance_overview` |
| Home Finance caption | `HouseholdHome` | `overview` | `rpc finance_overview` |
| Calendar finance activities | `CalendarView` | `occurrences` | `rpc finance_occurrences` |
| Live refresh | `householdRealtimeProvider` | — | Broadcast on `household:<id>`: finance table events, `membership`, `workspace` |

---

<a id="reference-ui-preservation-report"></a>

## UI_PRESERVATION_REPORT.md

# UI preservation report

The approved Flutter baseline is checkpoint `checkpoint/pre-finance-completion` at `ddb1b38`, which includes the restored design and its subsequent polish. The prior restoration history records reference comparisons and Android rendering. The reference website could not be fetched through the web tool in this pass. [Restoration history](STATUS.md)

The intentional development changes are removal of currency selectors from expense and budget editors and existing Supabase workspace settings, plus a registration link to the existing language picker. Initial workspace currency selection remains available. Finance Analysis selects the workspace currency for its primary display.

Finance Dashboard screenshots on Pixel 7 show the same card styling, typography, spacing, tab strip and bottom navigation. The screenshot files are `build/smartcouple-before.png` and `build/smartcouple-after-finance.png`. Full screen-by-screen and animation verification remain pending.

## Finance implementation — 1 December 2026

Visual evidence was captured on `emulator-5554` (Pixel 7 class, 1080 × 2400). The build is a debug APK connected to the disposable local Supabase stack. The screenshots are local artifacts in `build/finance-verification/` (`01`–`19`).

**Unchanged.**
- Colours (`AppColors`), Playfair Display and Inter typography, and Font Awesome icons.
- The Home dashboard, workspace card, shortcut cards and bottom navigation (`01-home-fr.png`).
- The Shopping, Tasks and Calendar layouts. The Calendar gains only the finance occurrences on their dates (`17`, `18`).
- The Finance tab strip style, month selects, transaction table, chart cards and bar animation, and the category grid and sheet styling.

**Approved additions, built only from existing components** (`AppCard`, `AppPill`, `AppChoiceChips`, `AppFieldLabel`, the editor field style, `showAppSheet`, `showAppDialog`, `AppButton`, `Pressable`):

| Addition | Reference match | Evidence |
| --- | --- | --- |
| Debts tab between Expenses and Analysis | Same tab style; all four labels fit at 1080 px. The strip scrolls only if labels overflow, like `overflow-x-auto`. | `02`, `09` |
| Target budget and two allocation cards | `border-2 border-gold rounded-2xl`, pencil control, gold Recurring pill, round user icon | `04` |
| Budget/allocation editor sheet | Existing sheet title, field, chips and gold button | `03` |
| Payer chips, per-payer amounts, recurrence toggle, responsibility chips and preview | Original step-2 controls (`Alex / Sam / Les deux`, the `Chaque mois` toggle) | `07`, `08` |
| Debts introduction card | `rounded-[40px]`, gold top stripe, pulsing heart, navy Continue button, gray "don't show again" link | `09` |
| Monthly ledger and checkmarks | Gold header, "{A} doit {B}" with gold "doit", navy settled checkbox | `10`, `11` |
| New Balance form | Outlined gold button and the inline `bg-bgGray border-2 border-gold` form | widget test |
| Month details sheet | Existing sheet, with rows styled like the Analysis breakdown rows | `12`–`14`, `19` |
| Savings chart | The reference's third chart restored with the existing chart card | `16` |

**Fixed during verification.**
- The ledger's settlement column was initially clipped at phone width. The columns were narrowed so all four fit.
- The French direction label had a double space ("doit  à"). A dedicated localized string replaces it.

**Not changed.** No colours, fonts, spacing tokens, shadows, animations or transitions were added or modified.
