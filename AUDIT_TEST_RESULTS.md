# SmartCouple audit — test results

## 1 December 2026 finance development verification

| Check | Result |
| --- | --- |
| `flutter analyze --no-pub` and `flutter test --no-pub` | Clean analyzer and 31/31 passing at baseline and after the currency and registration changes. The existing off-screen tap warning remains. |
| Registration language regression | The Supabase app widget test opens the language picker from registration, selects English, and verifies the form locale after returning. |
| `flutter build apk --debug --no-pub --dart-define-from-file=supabase.local.json` | Passed. |
| Android `adb install -r` and `adb shell am start -W` | Passed on Pixel 7 emulator `emulator-5554`. The updated app was confirmed as the foreground activity and loaded the existing workspace. |
| Production catalog and currency inventory | Pending authorized read-only SQL access. No production writes performed. |
| Disposable SQL, REST, Realtime and concurrency suites | Pending a configured disposable stack. Neither Ubuntu installation reported the checked tools on PATH. |

Audit date: 1 December 2026. Audit-only: no application, backend, migration, dependency or configuration file was changed. Nothing was written to production.

## 1. Tested revision and environment

| Item | Value |
| --- | --- |
| Branch | `ui/original-restoration` (local, not pushed) |
| Commit | `e91d82cfe3b8e26c599b4378d9e2ae87f6b818d3` (`e91d82c`), working tree clean before the audit |
| UI restoration commits | `27f49e0`, `3c52097` (present). Checkpoint `checkpoint/pre-ui-restoration` → `d5ca3bf` (present) |
| Flutter / Dart | Flutter 3.47.1 stable, Dart 3.13.1 |
| Host | Windows 11, Git Bash and PowerShell. WSL Ubuntu 24.04 available |
| Supabase CLI, Docker, `psql` on Windows | Not installed |
| Supabase CLI in WSL | Not installed (earlier stacks under `~/.supabase/stacks` remain, but the CLI binary is gone). Supabase's PostgreSQL 17.12.0.002 binaries are cached in `~/.supabase/cache/stack/slim-services/postgres/` |
| Android tooling | `adb` not on PATH. No emulator or device was reachable from this session |
| Production project | `rcloiccaojcbohrfcjxx`. Only anonymous, read-only `GET` probes with the publishable key were used |

## 2. Commands executed

| # | Command | Result |
| --- | --- | --- |
| 1 | `git status`, `git log`, `git branch -a`, `git diff d5ca3bf HEAD` | Clean tree. Restoration diff touches UI, theme, l10n and tests only. `household_data.dart`, all repositories, providers, migrations and the Edge Function are byte-identical to `d5ca3bf` |
| 2 | `flutter analyze` | **No issues found** (104 s) |
| 3 | `flutter test` | **31 / 31 passed** (see §3) |
| 4 | Disposable PostgreSQL harness in WSL `/tmp` (§4) | All 10 migrations applied. 5 / 5 SQL suites passed |
| 5 | `python3 supabase/verification/concurrent_memberships.py` against the harness | **Passed** |
| 6 | Audit probes (`probes.sql`, rolled back) against the harness | 15 probes, results in §4.3 |
| 7 | Isolated widget reproductions (scratch package path-depending on the app, `flutter pub get --offline`) | 2 / 2 reproduced the suspected defects (§6) |
| 8 | Europe/Paris DST simulation of Tasks week navigation (Python `zoneinfo`) | Defect reproduced (§6) |
| 9 | Anonymous production `GET` probes (`/rest/v1/*`, `/auth/v1/settings`, `/functions/v1/delete-account`) | §5 |
| 10 | Reference site HTML and JS bundle download (`curl`) for feature strings | Inventory in FEATURE_GAP_REPORT.md |

All harness files, logs and scratch tests are outside the repository, in the session scratchpad (`harness/`, `audit_tests/`, `dst_week.py`, `refsite/`). The disposable database was stopped and deleted after the run.

## 3. Flutter test results

`flutter test`: **31 passed, 0 failed, 0 skipped.**

| File | Tests | What it covers |
| --- | --- | --- |
| `test/household_data_test.dart` | 2 | `amountInMinorUnits`, `currencyTotals`, `eventOnDay`, `eventIsUpcoming` |
| `test/supabase_auth_test.dart` | 8 | Supabase auth repository (PKCE, metadata, callbacks, recovery), routing guards, production module routing (render only: asserts `FinanceView`, `ShoppingView`, `TasksView`, `CalendarView`, `HouseholdHome` appear) |
| `test/supabase_profile_test.dart` | 3 | Profile load, `ensure_my_profile`, update |
| `test/supabase_startup_test.dart` | 1 | Startup configuration errors |
| `test/widget_test.dart` | 17 | Legacy demo routes and Firebase-path screens (`FinanceScreen`, `ShoppingScreen`, `CalendarScreen`, demo invitation) |

Observation: `test/widget_test.dart:298` ("Expense form validates and saves a new transaction", demo route) prints a *"tap() derived an Offset that would not hit test"* warning. The test still passes.

### Coverage gaps

- **No test saves anything through the production household path.** In the routing test `householdClientProvider` is null, so `HouseholdRecordEditor`, `HouseholdRepository.save/remove/clearPurchased`, `HouseholdActions.mutate` and the Supabase payloads are never exercised. The finance, shopping and calendar "save" tests run against the legacy demo screens.
- No test covers Finance calculations (allocation, analysis, savings, percentages), Tasks view filters, week navigation, Calendar activity merging or the profile-sheet language switch.
- No test covers Realtime invalidation (`householdRealtimeProvider`) or resume invalidation.
- No test covers `LeaveWorkspaceButton` or `AccountRemoval`.
- `integration_test/` contains only the three legacy Firebase emulator tests. They were not run: they need the Firebase emulator and an Android device.

## 4. SQL verification results (disposable database)

### 4.1 Environment and its limits

A throwaway PostgreSQL 17.12 instance was initialised in WSL `/tmp/smartcouple-audit` from Supabase's cached server binaries. It had a Unix socket and loopback-only TCP, trust authentication, and no network exposure. Supabase-managed objects were replaced by **minimal stubs** (`harness/bootstrap.sql`): roles `anon`, `authenticated` and `service_role`; `auth.users` (id, email, email_confirmed_at, raw_user_meta_data, banned_until); `auth.uid()` reading `request.jwt.claim.sub` / `request.jwt.claims`; `realtime.messages` with RLS, `realtime.topic()` and `realtime.send()`.

This is **not** a full Supabase stack. GoTrue, PostgREST, Realtime and the Edge runtime are absent, so REST, WebSocket and HTTP suites could not run (§7). Supabase's default grants are absent, which can only make the harness *stricter* than hosted Supabase.

### 4.2 Results

| Step | Result |
| --- | --- |
| `20261129000000` … `20261129000900` (10 migrations, in order, `ON_ERROR_STOP`) | **All applied** |
| `verification/database_foundation.sql` | **PASSED** |
| `verification/workspace_settings.sql` | **PASSED** |
| `verification/household_modules.sql` | **PASSED** |
| `verification/relationship_articles.sql` | **PASSED** |
| `verification/workspace_departure.sql` | **PASSED** |
| `verification/concurrent_memberships.py` (loopback TCP) | **PASSED**: "Concurrent workspace creation passed. One owner membership and no orphan workspace." "Concurrent partner-seat test passed. The workspace has exactly two members." |

### 4.3 Audit probes (all rolled back)

| Probe | Observation | Related issue |
| --- | --- | --- |
| P1 duplicate budget, same month and currency | `23505` on `household_budgets_couple_id_month_currency_key` | AUD-011 |
| P2 shopping quantity `1.2345` | Stored as `1.235` (silent rounding, `numeric(10,3)`) | AUD-022 |
| P3 expense with empty description | Accepted (client sends `''`) | — |
| P4 whitespace-only category | Rejected by check constraint | — |
| P5 outsider deletes another workspace's expense | 0 rows, **no error** | AUD-020 |
| P6 household write | One `realtime.messages` row per change, topic `household:<id>`, empty payload | — |
| P7 triggers on `couples`, `couple_members`, `invitations`, `profiles` | Only `touch_updated_at`. **No broadcast** for membership, invitation or profile changes | AUD-005, AUD-024 |
| P8 Broadcast read with topic set | Outsider sees 0 messages, partner sees 2 | — |
| P9 invitation to a full workspace | `P0702 Workspace full` | — |
| P10 partner edits owner-created expense | Allowed (shared-record design) | — |
| P11 member writes `created_by` | `permission denied` (column grants) | — |
| P12 `workspace_member_names` | Member sees both names. Outsider gets `42501` | — |
| P13 unverified partner reads expenses | 0 rows | — |
| P14 `relationship_articles`, `leave_workspace(uuid)` | Present after local migrations | — |
| P15 anonymous read of `shopping_items` | `permission denied` | — |

## 5. Production read-only probes

Only anonymous `GET` requests with the publishable key. No authentication, no writes, no RPC calls. The `SCQA1129` fixtures were not touched.

| Request | Response | Interpretation |
| --- | --- | --- |
| `GET /rest/v1/{profiles, couples, expenses, shopping_items, household_tasks, calendar_events, household_budgets, invitations}` | `401` / `42501` for each | Tables exist; anonymous access denied |
| `GET /rest/v1/relationship_articles`, `/rest/v1/admin_users` | `404` / `PGRST205` table not found | **Migration `0800` not deployed** |
| `GET /rest/v1/couples?select=archived_at` | `400` / `42703` column does not exist | **Migration `0900` not deployed** |
| `GET /functions/v1/delete-account` | `404 NOT_FOUND` | **Edge Function not deployed** |
| `GET /auth/v1/settings` | `disable_signup: false`, `mailer_autoconfirm: false`, email provider enabled | Sign-up open, email confirmation required |

The exact production migration list (`supabase migration list --linked`) could not be read: there is no CLI and no authorized database session. Deployment of `0000`–`0700` is inferred from the table probes and STATUS.md.

## 6. Reproductions of audit findings

| ID | Method | Result |
| --- | --- | --- |
| AUD-003 | Scratch widget test: `FinanceView` with a 100.00 EUR budget and 250.00 EUR spent, Analysis tab | `A RenderFlex overflowed by 83 pixels on the bottom.` |
| AUD-004 | Scratch widget test: `ShoppingView` quick-add with a client whose save throws | Error snackbar shown, **and** the name field is empty afterwards (input lost) |
| AUD-002 | `dst_week.py`, Europe/Paris, same absolute-time arithmetic as Dart `DateTime.add(Duration)` | From week 30 Mar 2026, "previous" gives **Sun 22 – Sat 28 Mar**. From 19 Oct 2026, "next" gives **Sun 25 – Sat 31 Oct**. The drift persists until the next DST change |

The scratch widget process did not exit after the assertions printed (a pending timer from the scratch `SupabaseClient`), so it was stopped manually once both results had been printed.

## 7. Failed, skipped and blocked tests

| Test | Status | Reason |
| --- | --- | --- |
| `verification/household_rest.py` (REST CRUD, private Broadcast over WebSocket, budget race) | **Blocked** | Needs a full local Supabase stack (PostgREST, GoTrue, Realtime). Supabase CLI and Docker are not installed. Installing them needs approval |
| `verification/partner_invitations.py` (two-account REST invitation lifecycle) | **Blocked** | Same reason |
| `verification/account_deletion.py` (Edge Function HTTP) | **Blocked** | Needs Supabase CLI `functions serve` / Deno and local GoTrue |
| `integration_test/firebase_*.dart` | **Skipped** | Legacy Firebase path. Needs the Firebase emulator and an Android device |
| Android build, install and launch | **Blocked** | No `adb` and no reachable emulator in this session. Not rebuilt. Last build per STATUS: 30 Nov 2026 |
| Android create, edit, complete and delete through restored forms | **Blocked** | Same reason, plus no authorized disposable accounts |
| Live two-partner synchronization on Android | **Blocked** | Needs the second authorized partner account and a device |
| Email confirmation, resend and recovery (fresh inbox) | **Blocked** | No inbox access |
| Brevo SMTP configuration | **Not inspected** | Dashboard access not available. `/auth/v1/settings` shows only that email auth is on |
| Production migration list, catalog, RLS and grants | **Blocked** | No authorized read-only database session or CLI link |
| Failed tests | None | — |

## 8. Supporting evidence locations

Session scratchpad (outside the repository): `harness/results/*.log` (migration, suite, probe and concurrency logs), `audit_tests/results.txt` (widget reproductions), `dst_week.py` (DST simulation), `refsite/bundle.js` (reference bundle used for the feature inventory).

## Finance implementation verification — 1 December 2026 (disposable environments)

| Check | Result |
| --- | --- |
| `flutter analyze --no-pub` | No issues |
| `flutter test --no-pub` | **57 / 57 passed** (31 existing + 26 new) |
| `git diff --check` | Clean |
| SQL suites, minimal harness (PostgreSQL 17.12 with stubs) | All 13 migrations applied. `database_foundation`, `workspace_settings` (updated for the fixed currency), `household_modules`, `relationship_articles`, `workspace_departure` and `finance` passed. |
| SQL suites, native Supabase image (real roles, `auth` from Auth 2.198, `realtime` from Realtime 2.177) | Same 13 migrations applied. Same 6 suites passed. |
| `concurrent_memberships.py` | Passed (harness and native image) |
| `finance_concurrency.py` | Passed: competing settlements (one recorded, overpayment rejected), duplicate settlement request recorded once, concurrent budget edits leave one row |
| `finance_rest.mjs` (Data API, Auth, private Realtime WebSocket through the local gateway) | **44 checks passed**: invitation join, inherited and fixed currency, plan carry-forward, shared idempotent expense, member validation, categories, automatic and manual debts, overpayment `23514`, settlement and reversal, individual intro preference, outsider and anonymous denial, direct-write denial, departure. Membership, budget, expense, category, debt and settlement Broadcast events were each delivered to the other partner. |
| `household_rest.py`, `partner_invitations.py`, `account_deletion.py` | **Not run.** They need the Python `websockets` package, which is not installed in WSL; installing it would be a new dependency. `finance_rest.mjs` covers the same Realtime path without dependencies. |
| Android debug build (local-stack config) | Built, installed and launched on `emulator-5554` |
| Android flows on the local stack (disposable Alex/Sam accounts) | See below |

Android checks that passed on the local stack:
- password sign-in;
- dashboard with real names and 2/2 members;
- target and two allocations saved and shown as recurring;
- partner writes over REST appearing live in the owner's Expenses tab (shared 60 / 40 transaction, and monthly rent anchored on the 31st);
- expense created through the two-step sheet with the equal-split preview "Sam doit 50,00 EUR à Alex";
- Debts introduction hidden permanently, persisting after an app restart;
- ledger net 540 € with manual and automatic sources;
- partial payment of 140 €, then the remaining 400 € (month shown as settled), then a reversal back to 400 € with the history kept;
- Analysis: 4 400 € saved, 24 %, savings 2 840 / 1 560, categories;
- Calendar showing the 1 December items and the 31 December rent;
- English selected in the profile sheet, persisting after restart, with user-entered names left untranslated.

Not verified:
- Production: no deployment and no production writes.
- Fresh-inbox email flows (AUD-001).
- Daylight-saving behaviour on a device set to a DST time zone.
- Reinstall followed by login (language), which is covered only through the server-stored `preferred_language`.
- Two physical devices at once: the partner was driven over the Data API.

## Finance integration bug — 1 December 2026 (production load failure)

| Check | Environment | Result |
| --- | --- | --- |
| Anonymous GET probes | Production `rcloiccaojcbohrfcjxx` | 9 Finance RPCs `404 PGRST202`; 6 Finance tables `404 PGRST205`; `profiles.finance_debts_intro_hidden`, `household_budgets.scope`, `expenses.recurrence` `400 42703`; controls `expenses`, `household_budgets`, `profiles` `401 42501`. Root cause: the Finance migrations are not deployed. |
| Android reproduction | `emulator-5554`, production config | Dashboard, Expenses and Analysis failed on `finance_overview` (`PGRST202`). Debts failed on the intro column (`42703`) and `finance_debt_ledger` (`PGRST202`). The Home caption and Calendar expenses were silently missing. |
| `flutter analyze` | Local | No issues |
| `flutter test` | Local | 66/66 passed (57 earlier plus 9 new: 6 error-classification and diagnostic tests, 3 Finance widget regressions). The Expenses regression fails on the previous view and passes with the fix. |
| `git diff --check` | Local | Clean |
| Disposable stack, production-equivalent (`0000`–`0700` plus the 3 Finance migrations) | WSL native services | `database_foundation`, `workspace_settings`, `household_modules`, `finance` passed. `concurrent_memberships.py` and `finance_concurrency.py` passed. `finance_rest.mjs` 40/40 Finance checks; the 4 departure checks need `0900` (`leave_workspace`). Catalog: 6 tables with RLS; 9 RPCs executable by `authenticated` only. |
| Disposable stack, all 13 in order | WSL native services | All 6 SQL suites, both concurrency suites, `finance_rest.mjs` 44/44 |
| Disposable stack, Finance first then `0800`/`0900` late | WSL native services | All 6 SQL suites, both concurrency suites, `finance_rest.mjs` 44/44 |
| Android against the production-equivalent stack | `emulator-5554`, two seeded partners | See below. Zero `[finance]` failures in logcat. |
| Android with production config after the fix | `emulator-5554` | Still fails (expected until deployment). Expenses shows only the error card. The diagnostics name `PGRST202` and `42703`. |

**Android against the production-equivalent stack.** The fixtures covered: a recurring target and allocations from October, a one-month December override, a custom category, individual, shared, recurring, full-responsibility and percentage-split expenses, a manual debt, and partial, full and reversed settlements.

- **Home:** caption 1 450,39 EUR.
- **Dashboard:** 2 600 one-month target; recurring allocations 1 200 and 1 100; difference 300.
- **Expenses:** date and A–Z sorting; the shared expense in one row with both payments; rent recurring on the 31st.
- **Debts:**
  - Hiding the introduction persisted.
  - December: 625,00 against 60,99, net 464,01 after a 100,00 partial payment.
  - November settled; October reopened by the reversal.
  - The detail sheet lists the source expenses and payment history.
  - A partner edit to the shared expense arrived live (net 444,01, still one row).
- **Analysis:** savings 1 149,61 and status 56%; per-member remaining 969,61 and −120,00; category totals. Settlements were not counted as spending.
- **Calendar:** rent on 31 December and the veterinarian expense on the 10th.
- **Cold restart:** the session was restored with the same totals.

**Not run.**
- Production catalog, migration history and currency inventory: no authorized database session.
- Two physical devices.
- Production two-partner check: needs deployment.

## 2026-12-02 SLST — System audit refresh, revision `b74bd4a`

| Check | Result |
| --- | --- |
| `flutter analyze --no-pub` | Passed with no issues. |
| `flutter test --no-pub` | 90 passed. Existing demo expense test still emits an off-screen tap warning at `test/widget_test.dart:298`. |
| Disposable SQL | 18 migrations applied. Seven suites passed: database foundation, Finance, household modules, relationship articles, shopping lists, workspace departure, and workspace settings. Supplemental workspace-photo and task-recurrence checks passed. Harness used PGlite with Auth, Realtime and Storage stubs. |
| Production read-only checks | 19 public tables with RLS enabled and no anonymous SELECT grants. Anonymous article, task and expense requests returned 401. Workspace photos and delete-account returned 404. Auth settings returned 200. Finance, Tasks and article migrations are recorded. Workspace departure and workspace photos are pending. |
| Chrome | `flutter build web` succeeded. An isolated Chrome instance loaded the compiled Flutter scene with zero recorded uncaught exceptions before sign-in. |
| Android | Debug APK built and installed. Fresh run with Impeller disabled reached signed-in Home. An earlier session stalled and the device connection went offline during the later module walk-through. |
| Release and live workflows | Fresh-inbox email flows, paired production writes, WebSocket delivery, Play signing, a physical-device smoke test and production account deletion were outside verified coverage. |

See [FULL_PROJECT_AUDIT.md](FULL_PROJECT_AUDIT.md#system-audit-refresh--2026-12-02-slst) for release findings and follow-up.
