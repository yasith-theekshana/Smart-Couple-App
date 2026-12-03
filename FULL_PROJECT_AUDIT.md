# SmartCouple — full project audit

## Finance completion audit refresh at `ddb1b38`

- **P1** The existing expense and budget write grants allow currencies independent of the workspace. The owner settings RPC accepts currency changes. Currency controls are removed in the development UI. Database enforcement and the production currency inventory remain pending.
- **P2** The production expense row has one payer and an optional split amount. It cannot represent an atomic shared payment, explicit responsibility modes, or recurring series exceptions. The category is free text and has no workspace catalog.
- **P2** The budget row has one target per workspace, month and currency. Effective periods and stable member allocations are absent.
- **P2** Finance currently has three tabs. Manual debts, calculated debt entries, partial and full settlements, reversal history, and the introductory-message preference require new persistence and UI.
- **P2** Calendar reads expense rows by date. Month projection for recurring expenses and corresponding Finance and Home totals are pending.
- **P3** Finance Analysis now selects the workspace currency. Reporting retains separate expense totals for historical currencies. Allocation and debt analysis remain pending.
- **P3** Registration already passes the current locale to Supabase. A direct language entry is now available on the registration form. Fresh-install restoration and complete localization coverage remain unverified.

The existing module findings below remain the detailed audit baseline. The [approved requirements](PROJECT_REQUIREMENTS.md) and [migration plan](DATABASE_MIGRATION_PLAN.md) govern the Finance follow-up.

Audit date: 1 December 2026 · Commit `e91d82c` on `ui/original-restoration` · Audit only: no source, UI, backend, migration, dependency, flag or production data was changed.

Companion documents:
- [UI_BACKEND_MAPPING.md](UI_BACKEND_MAPPING.md)
- [FEATURE_GAP_REPORT.md](FEATURE_GAP_REPORT.md)
- [AUDIT_TEST_RESULTS.md](AUDIT_TEST_RESULTS.md)
- [BACKEND_COMPLETION_PLAN.md](BACKEND_COMPLETION_PLAN.md)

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
- [ADMIN_PANEL_INTEGRATION.md](ADMIN_PANEL_INTEGRATION.md) matches migration `0800` (columns, constraints, grants, policies, trigger, `is_article_admin`).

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
