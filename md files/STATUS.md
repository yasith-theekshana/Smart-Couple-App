# SmartCouple project status

Updated 6 December 2026

SmartCouple is an Android-only Flutter application with Supabase for authentication, household data, content, private photos and Realtime. The Android cleanup retires Firebase, the demo routes and assets, and the Flutter web scaffold. See the [cleanup report](PROJECT_REFERENCE.md#reference-project-cleanup-report) for the verification results and file inventory.

The local authentication audit fixes are complete. Flutter analysis is clean, all 102 tests pass, and the rebuilt Android debug APK cold-launched on the Pixel 7 emulator. See the [final local audit fix report](FINAL_LOCAL_AUDIT_FIX_REPORT.md) for the responsive layout matrix and emulator limitations.

The release work still includes dedicated hosted signup and recovery acceptance, legal publication and agreement activation, signed physical-device testing, and archive retention. The dated milestones below preserve the development and deployment history.

## Current milestone

**The original SmartCouple UI is restored on the production app (30 November 2026).** The reference website's design system — colours, Playfair Display and Inter typography, Font Awesome icons, the SmartCouple logo, cards, sheets, modals, bottom navigation and motion — is rebuilt natively in Flutter and drives the Supabase-connected dashboard, Finance, Shopping, Household Tasks, Calendar, article reader and profile sheet. The generic household list layout recorded below is **superseded**. Backend, providers, repositories, routing guards and feature flags are unchanged. Work is on local branch `ui/original-restoration`; checkpoint `checkpoint/pre-ui-restoration` points to `d5ca3bf`.

**The administrator website has been removed from the mobile repository (29 November 2026).** It will be developed as the independent project Smart-Couple-Admin-Panel. The shared article schema, editorial authorization, RLS and SQL security suite stay here. The backend contract is in [ADMIN_PANEL_INTEGRATION.md](PROJECT_REFERENCE.md#reference-admin-panel-integration). References below to the integrated `admin-panel/` editorial panel describe a **superseded** architecture and are kept as history.

**Household migrations are deployed.** Production project `rcloiccaojcbohrfcjxx` records all five household migrations through `20261129000700`. The default app configuration enables Finance, Shopping, Household Tasks, and Calendar. The disabled-shortcut and undeployed-migration descriptions below are preserved as earlier status snapshots.

**Articles and account management have local implementations.** Article publishing, workspace departure, and the account-deletion endpoint have disposable database or HTTP verification. The article and departure migrations and the privileged deletion function await production deployment. The site awaits administrator setup and publication approval. *(Updated: "the site" is now the independent Smart-Couple-Admin-Panel project, which needs migration `20261129000800` in production and an owner-approved `admin_users` entry before it can publish.)*

**Supabase Step 07 is deployed.** The user reported that invitation creation and acceptance worked. A read-only production query confirmed one accepted invitation tied to a verified partner in a two-member workspace. The fresh test address supplied for follow-up had no registered account or active invitation when checked. Invitations are in-app. Supabase Auth sends the separate email confirmation.

**Email confirmation handoff updated.** The verification screen now offers a direct route to sign-in with the pending email prefilled when the browser handled confirmation. Supabase still verifies the email before granting access. End-to-end confirmation with a fresh inbox and automatic callback remains pending.

**Verified members now land on the SmartCouple dashboard after sign-in and session restoration.** It uses the existing welcome header, shortcut cards, and bottom navigation. The workspace card shows the real workspace, member count, and partner when available. The account avatar opens account settings. Owners can invite a partner while their workspace has an open seat. Finance, shopping, tasks, and calendar shortcuts are visible and disabled until the household feature flag is enabled. *(Superseded: the household flag was removed and the shortcuts are active in the normal build.)*

**Steps 08–12 are in progress.** The dashboard is active in the normal build. The finance, shopping, tasks, and calendar screens require the `ENABLE_HOUSEHOLD_MODULES` Dart define. A disposable Supabase stack applied the five new migrations through `20261129000700`. The household SQL suite passed, covering member writes, outsider isolation, anonymous access, protected audit fields, and assignment restrictions. Full REST, Realtime, concurrency, and live two-account checks remain pending. Steps 13–15 remain open. *(Superseded: the flag was removed, the migrations are deployed, and the disposable REST, Realtime and concurrency suites passed. The live second-partner check is still pending.)*

**Supabase Step 06 is implemented.** Verified users load their profile and membership before seeing workspace onboarding or the real overview. Workspace creation uses the existing atomic RPC and defaults to EUR. Account settings holds profile editing and logout. Demo household routes are excluded. Production records the owner-only settings migration `20261129000100`.

**Supabase Step 05 is implemented and verified on Android.** The profile remains available in account settings. The app loads the caller's production profile by Auth UUID and initializes a missing profile through `ensure_my_profile()`. It supports username and language edits, retry, and logout. Email comes from Supabase Auth.

**Supabase Step 04B is deployed.** Production project `rcloiccaojcbohrfcjxx` records migration `20261129000000`. The foundation adds profiles, private couple workspaces, and workspace membership with row-level security. See the [database guide](PROJECT_REFERENCE.md#reference-supabase-readme) for the schema and verification commands.

**Supabase migration Step 03 is implemented. Live email verification is pending.** The existing sign-up, sign-in, verification, and password recovery screens use Supabase Auth. The app restores regular sessions, observes refresh and logout events, and blocks authenticated navigation until the email is confirmed. French is the default and English remains available. The Android application ID is `com.smartcouple.app`.

The Project URL and Publishable Key are supplied through Dart defines. The local configuration file, `supabase.local.json`, is Git-ignored. Missing or invalid configuration and initialization failures show localized startup messages. See the [README](PROJECT_REFERENCE.md#reference-readme) for development and release commands.

## Verification

| Check | Latest result |
| --- | --- |
| `flutter pub get` | Succeeded on 30 November 2026 after the original UI restoration (adds `font_awesome_flutter`). *(Earlier result, superseded: succeeded on 29 November 2026 after the administrator panel removal.)* |
| `flutter analyze` | No issues on 30 November 2026 after the original UI restoration. *(Earlier result, superseded: no issues on 29 November 2026 after the administrator panel removal.)* |
| `flutter test` | All 31 tests passed on 30 November 2026 after the original UI restoration. The production routing test also asserts the original-design screen of every module. *(Earlier results, superseded: all 31 passed on 29 November 2026 after the administrator panel removal; before that, all 29 tests passed, including the browser confirmation handoff, Home after workspace creation and invitation acceptance, Home after session restoration, and logout isolation.)* |
| Android debug build (original UI restoration) | `flutter build apk --debug --dart-define-from-file=supabase.local.json` built `app-debug.apk` on 30 November 2026. Installed and launched on `emulator-5554`. A profile APK was also built for faster on-device screenshots; no release signing was performed. |
| Original UI on Android | On `emulator-5554` against production data, the restored dashboard, Finance (Dashboard, Expenses and Analysis), the new-transaction sheet, Shopping, Household Tasks, Calendar with its day sheet, the profile sheet and the workspace screen rendered in the original design. No production records were created or modified; the `SCQA1129` fixtures were only viewed. Saving records through the new forms on Android was not exercised. |
| Android debug build (admin panel removal) | `flutter build apk --debug --dart-define-from-file=supabase.local.json` built `app-debug.apk` on 29 November 2026. Not installed on the emulator for this task. |
| Administrator panel removal | `admin-panel/` and `supabase/verification/editorial_browser.py` removed. A repository search found no remaining website code, dependencies or broken `admin-panel` links. The article migration, RLS and `relationship_articles.sql` suite are unchanged. |
| Android dashboard | Rebuilt and installed the debug APK on `emulator-5554`. Verified that the restored session opens the dashboard with the welcome header, existing Supabase workspace, four disabled household shortcuts, and Home navigation. *(Superseded: the shortcuts are active and the dashboard uses the restored original design.)* |
| Step 07 database and REST | Passed on disposable Supabase with PostgreSQL 17.12. Verified pre-registration and existing-account invitations, email and ownership restrictions, duplicate prevention, expiry, decline, revocation and replay protection. Two simultaneous acceptances waited on the workspace lock. Exactly one joined, the roster stayed at two, and other live invitations were revoked. A fresh Auth session still saw the membership. |
| Step 07 Android | Debug APK built, installed, and launched on `emulator-5554`. The signed-in owner's invitation form loaded with Send invitation enabled against production. End-to-end testing awaits the authorized recipient account. |
| Step 07 production | Approved migration `20261129000200_partner_invitations.sql` applied to `rcloiccaojcbohrfcjxx`. Catalog checks confirmed RLS and no direct client invitation or membership writes. The anonymous invitation table and incoming RPC both returned HTTP 401. |
| Step 06 database security | Local Supabase SQL, two-account REST, and concurrency checks passed. Production returned HTTP 401 for anonymous workspace and membership reads. A rolled-back production test rejected duplicate creation. The deployed settings RPC grants execution to authenticated users and requires verified ownership without granting direct table writes. |
| Step 06 Android workspace | A workspace created from the app appeared in production with one owner membership. The workspace and member count survived a cold restart. A live currency edit succeeded and was restored to the user's original value. A rolled-back production check confirmed owner name editing. Account settings stayed accessible, and logout removed the profile and workspace from view. |
| Step 05 Android profile | Loaded the existing production profile, saved a temporary username and French preference, and verified both after a cold restart. The database confirmed the write and updated timestamp. The original username and English preference were restored and reloaded. Logout removed the profile from view. |
| Step 04B SQL | The migration and prepared security suite passed on a disposable Supabase native stack in WSL with PostgreSQL 17.12, including profile initialization and fixture backfill. |
| Step 04B concurrency | Independent PostgreSQL connections raced to create a workspace for the same user and to claim the same partner seat. Both contenders blocked and then received the expected unique violation. |
| Step 04B Data API | Local password-authenticated fixtures confirmed own-profile access, cross-user filtering, and rejection of direct membership writes. Anonymous reads were rejected for all three tables. |
| Hosted preflight and deployment | The production catalog had no conflicting objects. The dry run listed only the approved migration, and the CLI recorded it after deployment. The migration was absent from the checked GitHub refs and nothing was pushed. |
| Hosted backfill and RLS | All three tables exist with RLS enabled. One of one eligible verified users received a profile matching Auth metadata. The anonymous REST API rejected reads on all three tables. A hosted SQL authenticated-role check using the existing account's identity saw its own profile and had no membership write grants. Two-account REST verification was performed locally. |
| Android debug build | Rebuilt, installed, and launched on `emulator-5554` for final verification |
| Android auth links | Both confirmation and recovery URIs resolved to SmartCouple. Malformed callbacks showed the localized error screen, including a recovery callback on cold start. |
| Supabase cloud Auth | Settings returned HTTP 200 with email auth and signups enabled and email confirmation required. A live login request with invalid credentials returned HTTP 400 and issued no session. |
| Live account and email flows | The first Brevo confirmation email arrived, but opening its link did not return the user to SmartCouple. A resend showed success without a new email arriving. The user later confirmed an account was visible in Supabase and signed in. On the emulator, the signed-in screen survived a cold restart and signing out returned to login. Recovery delivery, password reset, and login with the new password remain unverified. |
| Firebase startup | The packaged Android manifest excludes Firebase's automatic initialization provider |

## Repository and backend

- Step 06 verification ran on `s/ui` at `95dca19` with uncommitted Step 06 changes.
- The local backup branch `backup/firebase-before-supabase` at `446ce17` preserves the Firebase implementation and its cloud-only startup configuration.
- Firebase Auth and Firestore remain available to legacy tests. Normal startup, account actions, profiles, workspaces, and partner invitations use Supabase.
- Production has the database foundation, owner-only workspace settings, and partner invitation migrations. The new household migrations remain local. No changes were pushed. *(Superseded: the household migrations through `20261129000700` are deployed. See the current milestone.)*
- Step 13–14 work is committed as `080f4ad` on `s/ui` and `n/fu`. The administrator panel removal was performed on `n/fu` and is uncommitted. Recovery point: local branch `checkpoint/pre-admin-panel-removal` at `080f4ad`. *(Superseded: the removal is committed as `d5ca3bf` on `n/ad`.)*
- The original UI restoration is on local branch `ui/original-restoration`: `27f49e0` (design system and production screens) and `3c52097` (polish and STATUS entry), on top of `d5ca3bf`. Recovery point: local branch `checkpoint/pre-ui-restoration` at `d5ca3bf`. Not merged and not pushed.
- Administrator panel backup outside the project: `E:/Personal project/Smart Couple mobile app/admin-panel-backup-2026-11-29/` (panel source, browser-test harness, and a Git bundle of the checkpoint branch).
- Production migrations: `20261129000000` through `20261129000700` deployed. `20261129000800` (articles) and `20261129000900` (workspace departure) are committed locally and not deployed. The `delete-account` Edge Function is not deployed.
- The administrator website is the independent project Smart-Couple-Admin-Panel. Its backend contract is [ADMIN_PANEL_INTEGRATION.md](PROJECT_REFERENCE.md#reference-admin-panel-integration).

## Dashboard and remaining work

1. The project owner reports that the confirmation and recovery URLs are allowlisted and that Brevo custom SMTP is configured. The public settings endpoint confirmed email auth, signups, and required email confirmation. Verifying delivery and email links requires an inbox interaction. See the [dashboard setup](PROJECT_REFERENCE.md#reference-readme).
2. Retry with a fresh confirmation link opened on the same Android installation. If Brevo rewrites the link and the failure persists, use a sender that can leave transactional links intact. Then verify password login, session restoration, logout, recovery delivery, and login with the new password.
3. Verify production invitation creation and acceptance with two authorized accounts, including any email-verification inbox steps.

### Household and subsequent phases

- Verify every dashboard shortcut and bottom tab on the updated production-connected Android build. Verify shared CRUD and persistence with the two authorized partner sessions.
- Complete Step 13 relationship articles (the web administrator website is now the independent Smart-Couple-Admin-Panel project; see [ADMIN_PANEL_INTEGRATION.md](PROJECT_REFERENCE.md#reference-admin-panel-integration)), Step 14 account and workspace management, and Step 15 final security, localization, and end-to-end verification after household validation.
- For the current production household check, sign in as the second partner on the emulator. Verify access to the four `SCQA1129` fixtures, update Shopping, complete the assigned task, and remove the test fixtures after verification.
- Supply official HTTPS URLs for privacy, terms, and support. Confirm the editorial account and review production rollout of the local article and workspace-departure migrations. Administrator assignment, website publishing, and privileged Edge Function deployment require approval.
- Finish fresh-inbox email confirmation and recovery, production editorial-to-mobile publication, and final Step 15 verification.
- Develop and host Smart-Couple-Admin-Panel in its own repository against [ADMIN_PANEL_INTEGRATION.md](PROJECT_REFERENCE.md#reference-admin-panel-integration). It is outside the scope of this repository.
- Commit the administrator panel removal on `n/fu` when approved. *(Done: committed as `d5ca3bf` on `n/ad`.)*
- Restore the original SmartCouple mobile UI from the reference website. *(Done on `ui/original-restoration`; see the 30 November entry.)*
- Review the restored UI on `ui/original-restoration` and merge it when approved.
- Exercise create, edit, complete and delete through the restored forms on Android with disposable records or the two authorized partner accounts, then clean up any test data.
- Verify the cream status band on a device or emulator that does not mask the status bar area.
- Check the flag-gated article, workspace-departure and account-deletion screens in the restored design against a disposable Supabase project.

## Development history

### 25 November 2026, 01:10–01:50 SLST — Step 01, Flutter application foundation

**Historical record.** Commits `eb690e6` and `839444c` recorded the Flutter application shell and the first native UI and demo flows. English and French localization formed part of the application foundation. See the [project README](PROJECT_REFERENCE.md#reference-readme).

### 29 November 2026, 02:07–02:31 SLST — Firebase backup and Step 02, Supabase integration

**Historical record.** Commit `446ce17` preserved the cloud Firebase startup on `backup/firebase-before-supabase`. The original Step 02 report recorded Supabase Flutter SDK 2.18.3, working Supabase cloud initialization, a clean Flutter analysis, 18 passing tests, and a successful Android build and launch with package ID `com.smartcouple.app`. Firebase Auth and repositories were scheduled for subsequent migration. Commit `1a5fc05` records the Supabase migration work on the current branch.

### Earlier household preview — Superseded verification snapshot

**Steps 08–12 were in progress.** The workspace dashboard and the finance, shopping, tasks, and calendar screens were available behind the `ENABLE_HOUSEHOLD_MODULES` Dart define. A disposable Supabase stack applied the five migrations through `20261129000700`. The household SQL suite passed, covering member writes, outsider isolation, anonymous access, protected audit fields, and assignment restrictions. Full REST, Realtime, concurrency, and live two-account checks were pending. Steps 13–15 remained open.

**Android debug build and launch.** The APK built with the existing Supabase configuration and the household modules disabled, then installed and launched on `emulator-5554`.

### 29 November 2026, 22:58 SLST — Steps 08–12, household database deployment

**Verification status.** Disposable Supabase passed the foundation, workspace settings, and household SQL suites, the workspace and invitation membership races, and the [household REST and Realtime suite](../supabase/verification/household_rest.py). Two members performed CRUD on all five tables and received private Broadcast events; anonymous reads, unrelated workspace access and modifications, protected audit edits, and invalid assignments were denied. Concurrent inserts for the same monthly budget produced one success and one conflict.

**Deployment.** The dry run listed exactly five new migrations. Supabase applied `20261129000300_household_access.sql`, `20261129000400_finance.sql`, `20261129000500_shopping.sql`, `20261129000600_tasks.sql`, and `20261129000700_calendar.sql` to production. The catalog confirmed all five tables with RLS and four policies each, member read grants, protected audit fields, Broadcast triggers, a private channel policy, and a member-only roster RPC. Existing migration files were preserved.

**Implementation.** Removed the household feature flag from normal startup. The existing dashboard and bottom navigation open the production repositories. Finance displays separate monthly totals by currency, Shopping and Household Tasks show pending counts, and Calendar shows upcoming events in the displayed month. Android CRUD and two-account production synchronization are tracked separately from the disposable environment results.

### 29 November 2026, 23:03 SLST — Steps 08–12, default build and production checks

**Verification status.** `flutter pub get`, Dart formatting, and `flutter analyze` succeeded. All 31 Flutter tests passed. The original 29 tests remain, with the routing test extended to check every shortcut, every tab, selected-tab state, and Android Back. Two new tests cover currency conversion and calendar date boundaries. The production-enabled debug build succeeded without the old define.

**Live production.** All five Data API tables returned HTTP 401 to anonymous requests. The production Realtime replication slot became active after the signed-in app connected. The project owner reported that the household screens work. The emulator showed the real two-member dashboard and loaded Finance and Household Tasks. Live verification of shared CRUD, logout and persistence for both partners is still pending. The disposable REST suite remains the evidence for full CRUD and Realtime delivery.

### 29 November 2026, 23:16–23:29 SLST — Steps 08–12, live Android navigation and first-partner writes

**Verification status.** The final household APK was installed and launched on `emulator-5554`. With the first partner signed in, Android opened the four production screens through each dashboard card and each bottom tab, and Home returned from each module.

**Live records.** The first partner created and read a labeled expense, shopping item, assigned task, and timed calendar event in the normal production app. Aggregate production queries independently confirmed all four rows, the exact expense amount, and assignment to the partner. These `SCQA1129` fixtures are reserved for second-partner verification before cleanup.

### 29 November 2026, 23:29 SLST — Step 13, relationship articles and editorial preview

**Implementation.** Added migration `20261129000800_relationship_articles.sql`, a published-only mobile preview with category filtering and French fallback, and the React, TypeScript, and Vite editorial panel (`admin-panel/README.md`). The panel supports secure sign-in, database-managed administrator checks, article search and filters, editing, localized Markdown preview, publish, unpublish, and confirmed deletion. Original editorial drafts (`admin-panel/article-drafts.md`) are ready for review.

**Superseded architecture.** The integrated `admin-panel/` directory was removed from this repository on 29 November 2026. Its files remain in commit `080f4ad` on branch `checkpoint/pre-admin-panel-removal` and in the external backup listed in the removal entry below. The migration and SQL suite in this entry remain active.

**Verification status.** The disposable [article SQL suite](../supabase/verification/relationship_articles.sql) passed. It verified draft privacy, verified-user access to published articles, denial of normal-user mutation and self-promotion, and server publication timestamps. TypeScript and the Vite production build passed. Production article deployment, authorized administrator assignment, hosting approval, and browser-to-mobile verification remain pending.

### 29 November 2026, 23:29 SLST — Step 14, settings and account management preview

**Implementation.** Account settings can request a password reset through the existing verified-email flow and show the app version. Official privacy, terms, and support URLs can be supplied through Dart configuration. Migration `20261129000900_workspace_departure.sql` supports leaving, ownership transfer, and archiving an empty workspace. The [account deletion function](../supabase/functions/delete-account/index.ts) checks the current caller and password before deletion. Departure and deletion preserve household records.

**Verification status.** The disposable [workspace departure SQL suite](../supabase/verification/workspace_departure.sql) passed. The [local account deletion HTTP suite](../supabase/verification/account_deletion.py) rejected unauthenticated and wrong-password calls and arbitrary target IDs. It verified owner transfer, archive on final departure, audit cleanup, retry rejection, and continued visibility of shared records to the remaining member. No privileged function was deployed. The destructive controls remain gated in the normal Android build.

### 29 November 2026, 23:50 SLST — Administrator website separated from the mobile repository

**Decision.** The web administrator panel will be developed as the independent project Smart-Couple-Admin-Panel in its own repository. This supersedes the integrated `admin-panel/` architecture recorded in the Step 13 entry. The mobile app keeps only published-article reading. The shared Supabase backend stays in this repository.

**Checkpoint and backup.** Local branch `checkpoint/pre-admin-panel-removal` points to `080f4ad`, which contains the complete Step 13–14 work including the panel source. The panel source (without `node_modules`, `dist` or `test-results`), the panel browser-test harness, and a Git bundle of the checkpoint branch were copied outside the project to `E:/Personal project/Smart Couple mobile app/admin-panel-backup-2026-11-29/`. Nothing was pushed.

**Removed.** The whole `admin-panel/` directory: React and TypeScript source, Vite and TypeScript configuration, Playwright configuration and tests, `package.json`, `package-lock.json`, `.env.example`, `.gitignore`, `README.md`, the editorial drafts, and the untracked `node_modules`, `dist` and `test-results`. Also removed `supabase/verification/editorial_browser.py`, which existed only to run the panel's Playwright tests. The Flutter app had no administrator routes, screens, dependencies or assets, so `pubspec.yaml` and `lib/` are unchanged.

**Preserved.** Migration `20261129000800_relationship_articles.sql` (unmodified and still undeployed), `admin_users`, `is_article_admin()`, the article RLS policies, grants and publication trigger, the `relationship_articles.sql` security suite, the mobile published-article reader, and all feature flags with their defaults (`ENABLE_RELATIONSHIP_ARTICLES`, `ENABLE_WORKSPACE_DEPARTURE` and `ENABLE_ACCOUNT_DELETION` off). No migration, Edge Function or production record was changed or deployed. No mobile UI was changed.

**Documentation.** Added [ADMIN_PANEL_INTEGRATION.md](PROJECT_REFERENCE.md#reference-admin-panel-integration) with the backend contract for the independent website: connection, schema, authorization, RLS, CRUD, publication lifecycle, localization, security restrictions, and integration testing. README.md and supabase/README.md now point to it instead of the removed panel guide.

**Verification status.** `flutter pub get` succeeded. `flutter analyze` reported no issues. All 31 Flutter tests passed, unchanged from the baseline. `flutter build apk --debug --dart-define-from-file=supabase.local.json` built `build/app/outputs/flutter-apk/app-debug.apk`. A repository search found no remaining administrator website code, dependencies or broken `admin-panel` links. The remaining mentions are historical STATUS.md text and the integration guide.

**Remaining work.** Production deployment of `20261129000800` and `20261129000900`, owner-approved administrator assignment, and the `delete-account` Edge Function deployment all still require approval. Development and hosting of Smart-Couple-Admin-Panel happen in its own repository. Mobile UI restoration awaits separate instructions.

### 30 November 2026, 00:00–01:30 SLST — Original UI restoration

**Checkpoint.** The administrator panel removal was already committed as `d5ca3bf` on `n/ad`. Local branch `checkpoint/pre-ui-restoration` points to it, and the restoration was made on the new local branch `ui/original-restoration`. Nothing was pushed.

**Sources inspected.** The reference website's compiled React bundle and stylesheet (Tailwind tokens, framer-motion transitions), screenshots of every reference tab rendered in headless Chrome, the original Flutter UI from `839444c`, and the production data layer. Before screenshots of the generic production UI were captured on `emulator-5554`.

**Design system.** `AppColors` now uses the reference tokens (`#1F4E79`, `#D4AF37`, cream `#FFF9E5`, background `#F8F9FA`, `#2ECC71`, `#E74C3C` and the Tailwind gray scale), `AppShadows` reproduces `shadow-soft`, `shadow-premium` and the Tailwind shadows, and `AppTypography` renders headings in Playfair Display and labels in bold, widely tracked Inter, as the reference actually renders them. Added `font_awesome_flutter` (solid icons as in `fa-solid`) and the original logo `assets/images/smartcouple-icon.png`. New shared components: `AppEntrance`, `Pressable` (`active:scale-95`), `AppSectionTitle`, `AppIconTile`, `AppPill`, `AppChoiceChips`, `AppFieldLabel`, `showAppSheet` and `showAppDialog`, `BrandMark`, `LaunchSplash`, article cards, and the reference bottom navigation.

**Animations.** 2 s cold-start brand splash (`scale .8 → 1.1`, fade, 1.5 s ease-out); tab and page entrances (fade with ±20 px slide, 0.4 s); bottom-navigation scale 1.1, colour and label fade with the sliding `nav-dot`; bottom sheets sliding up on framer's default spring over a blurred royal backdrop; centred modals scaling from 0.9; press feedback on cards and buttons; finance tab re-entrance; chart bars growing with `backOut` easing and a 0.2 s stagger; the calendar day sheet's spring (stiffness 220, damping 25); shopping and task completion transitions (checkbox fill, fade to 40 %, stripe colour, "Terminé" badge). Animations respect the platform reduce-motion setting.

**Screens.** Production dashboard (greeting, avatar, workspace card, responsibility shortcuts with live captions, featured article when articles are enabled); profile sheet with the FR/EN switch saved through the existing profile controller; Finance with Dashboard, Expenses and Analysis tabs, the transaction table, the two-step transaction sheet with the original category grid and custom categories, and monthly budgets; Shopping with the counter band, quick add and striped item cards; Household Tasks with the four view buttons, week navigator, member filter tiles, task cards and the task details sheet; Calendar with the month grid, activity dots and day sheet combining events, expenses and due tasks; article library and reader; brand splash and welcome screen. Auth, workspace, invitation and account screens inherit the restored components and modal styling. `HouseholdScreen` remains the router entry point and now renders the module screens; record validation and payloads were moved unchanged into `record_editor.dart`.

**Verification.** `flutter pub get`, `dart format` and `flutter analyze` (no issues). All 31 Flutter tests passed; the production routing test now also asserts the original-design screen of every module, and four legacy finders were updated for uppercase labels and Font Awesome icons. Debug and profile APKs built; the debug APK is installed on `emulator-5554`. The emulator showed the restored dashboard, Finance (all three tabs), the transaction sheet, Shopping, Tasks, Calendar, the profile sheet and the workspace screen against production data. The `SCQA1129` fixtures were viewed only, not modified.

**Unsupported reference features (not shown).** Debt declaration and settlement, recurring payments and tasks, partner income contributions and the savings chart that depends on them, multiple named shopping lists and list history, estimated shopping prices, and custom household zones have no database support. The shopping price cell shows the real purchased count instead; the zone grid is a filter by assigned member.

**Known differences.** The emulator masks the status bar area in black, so the cream status band (painted edge-to-edge) could not be confirmed there. English labels keep the existing English translations where they differed from the reference's mixed English strings. Article reading remains behind `ENABLE_RELATIONSHIP_ARTICLES`, and workspace departure and account deletion behind their flags; their screens use the restored components but were not exercised against a disposable backend in this session.

**Remaining work.** Live two-partner verification of shared CRUD, fresh-inbox email confirmation and recovery, and production deployment of `20261129000800`, `20261129000900` and the `delete-account` function (each requires approval). Review the restored UI and merge `ui/original-restoration` when approved.

### 1 December 2026 — Full project audit (audit only, no implementation)

**Scope.** Technical, functional, architectural, database, security, performance and localization audit of commit `e91d82c` on `ui/original-restoration`:
- every production screen and control traced from UI to Supabase;
- migrations `20261129000000`–`0900` and the `delete-account` function;
- the reference website bundle versus the restored app.

No application source, UI, backend, migration, dependency, flag or production record was changed.

**Status.** Complete for everything that could run in this environment. The blocked items are listed below.

**Findings.** 35 issues: P0 0, P1 1, P2 8, P3 26. The UI restoration did not disconnect or remap any backend operation; the data layer and record payloads are unchanged from `d5ca3bf`. Main defects:
- Tasks week navigation drifts to Sunday–Saturday across daylight-saving changes (AUD-002).
- The Finance Analysis chart overflows when spending exceeds the budget by about 20 % (AUD-003).
- Shopping quick-add clears the typed item when a save fails (AUD-004).
- Partner join and leave are not pushed in real time (AUD-005).
- The previously observed email-confirmation return failure is unresolved (AUD-001, P1).

**Verified in this audit.**
- `flutter analyze`: no issues. `flutter test`: 31 / 31 passed.
- On a disposable PostgreSQL 17.12 in WSL (cached Supabase binaries with minimal `auth` and `realtime` stubs), all 10 migrations applied. `database_foundation.sql`, `workspace_settings.sql`, `household_modules.sql`, `relationship_articles.sql` and `workspace_departure.sql` passed, as did `concurrent_memberships.py`.
- Anonymous production probes:
  - all 8 deployed tables refuse anonymous access;
  - `relationship_articles` and `admin_users` are absent, so `0800` is not deployed;
  - `couples.archived_at` is absent, so `0900` is not deployed;
  - `delete-account` returns 404.

**Unverified.** Unverified or blocked in this audit:
- saving through the restored forms on Android;
- live two-partner synchronization;
- fresh-inbox confirmation, resend and recovery;
- REST, Realtime-over-WebSocket and account-deletion HTTP suites (no Supabase CLI or Docker installed);
- Android build and launch (no device reachable);
- production migration list and catalog (no authorized database session);
- Brevo SMTP settings.

**Repository note.** The remote-tracking ref `origin/ui/original-restoration` is at `3c52097`, so the restoration commits were pushed at some point, contrary to the earlier "not pushed" note. `e91d82c` is local only.

**Missing backend functionality.** Debts and settlement, recurring payments, partner income and the savings chart, multiple named shopping lists and history, estimated prices, custom zones, recurring tasks, persisted custom categories, profile photo, special dates, and membership realtime.

**Outstanding deployment requirements.** Each needs approval:
- `20261129000800` and `20261129000900`;
- the `delete-account` function (needed for Google Play account deletion);
- administrator assignment;
- official privacy, terms and support URLs;
- release signing.

**Reports.**
- [FULL_PROJECT_AUDIT.md](PROJECT_REFERENCE.md#reference-full-project-audit)
- [UI_BACKEND_MAPPING.md](PROJECT_REFERENCE.md#reference-ui-backend-mapping)
- [FEATURE_GAP_REPORT.md](PROJECT_REFERENCE.md#reference-feature-gap-report)
- [AUDIT_TEST_RESULTS.md](AUDIT_TEST_RESULTS.md)
- [BACKEND_COMPLETION_PLAN.md](PROJECT_REFERENCE.md#reference-backend-completion-plan)

**Next steps.** These await owner approval:
1. Restore the full local Supabase tooling and run the blocked suites.
2. Complete the live email and two-partner Android verification.
3. Fix AUD-002, AUD-003 and AUD-004 with production household tests.
4. Add membership realtime.
5. Deploy `0800`, `0900` and `delete-account`.
6. Build the missing features in the plan's order.

Phases 08–15 are not marked complete.

### 2026-12-01 10:26 SLST — Finance completion phase 01, baseline inspection

Objective: refresh the approved UI and backend audit before implementation. Branch: ui/original-restoration. Baseline: ddb1b38. Local recovery checkpoint: checkpoint/pre-finance-completion. Git status showed no working-tree changes before this entry. Files created: none. Files modified: STATUS.md. Database and deployment: no changes. Implementation: pending. Verification: git status --short --branch, git log and git branch confirmed the baseline and checkpoint. Outstanding: current production catalog and currency inventory, reference comparison, and baseline tests. Next: audit existing paths and run baseline checks.

### 2026-12-01 10:27 SLST — Finance completion phases 02–03, audit refresh and currency UI start

Objective: begin workspace-currency adoption while preserving historical currency values. Branch ui/original-restoration at ddb1b38. The latest commit only adds the existing audit reports and status history. No new production catalog or currency inventory was obtained. Findings: initial setup already defaults to EUR and passes a currency to the creation RPC; expenses and budgets expose per-record choices, the workspace owner can change currency, and Finance Analysis can pick an arbitrary budget currency. Registration already forwards the active locale to Supabase Auth metadata. Files created: none. Files modified: STATUS.md. Database changes and deployment: none. Verification: branch, checkpoint, source inspection, and audit-report diff. Flutter checks started. Next: remove redundant selectors, preserve stored record currency, and validate the workspace currency back-end separately.

### 2026-12-01 10:30 SLST — Finance completion phase 04, language setup start

Objective: expose the existing language preference directly during registration. Branch ui/original-restoration at ddb1b38, checkpoint/pre-finance-completion. Files created: PROJECT_REQUIREMENTS.md. Files modified so far: STATUS.md, private_workspace_screen.dart, record_editor.dart and finance_view.dart. Currency UI implemented and verified by the existing Flutter suite. Database and deployment: none. Verification: baseline and currency flutter analyze --no-pub clean, flutter test --no-pub 31/31 both times, git diff --check passed. Known issue: production currency enforcement awaits a read-only inventory. Outstanding: language registration access and end-to-end persistence verification. Next: reuse existing language route.

### 2026-12-01 10:34 SLST — Finance completion phases 01–04, verified development checkpoint

Objective: preserve the approved baseline and verify the first workspace currency and language form changes. Branch ui/original-restoration, parent ddb1b38, recovery branch checkpoint/pre-finance-completion. Created PROJECT_REQUIREMENTS.md, DATABASE_MIGRATION_PLAN.md, FINANCE_ARCHITECTURE.md and UI_PRESERVATION_REPORT.md. Updated the five audit reports, STATUS.md, four Flutter screens and the Supabase routing test. Implemented: currency choices limited to Supabase workspace creation, new financial forms use workspace currency, edits retain stored currency, Analysis defaults to workspace currency, and registration links to the shared language picker. Verification: flutter analyze --no-pub clean; flutter test --no-pub 31/31, including the registration locale regression; Android debug APK build, adb install -r and adb shell am start -W passed on emulator-5554. Before and after Finance dashboard renders matched visually aside from status-bar time. Existing test hit-test warning persists. Database, production deployment and production writes: none. Outstanding: authorized production read-only catalog and currency inventory, verified disposable stack, backend enforcement, complete localization verification, Finance foundation and features, and full Android and UI verification. Next: run the read-only inventory in DATABASE_MIGRATION_PLAN.md and provision a disposable Supabase stack. Git diff against the baseline confirms STATUS.md changes are append-only.

### 2026-12-01 18:06 SLST — Finance delivery status and emulator check

- **Objective and revision.** Record what is available in the current emulator build and what remains in the approved Finance scope. Branch: `ui/original-restoration`. Local implementation commit: `7a2cb5c`. Recovery checkpoint: `checkpoint/pre-finance-completion` at `ddb1b38`.
- **Implemented.** Initial workspace currency selection defaults to EUR. New expense and budget forms use the workspace currency, historical edits retain the currency already stored on the row, and the existing Supabase workspace settings form omits the currency selector. Finance Analysis uses the workspace currency for its primary comparison. Registration links to the existing French and English language picker.
- **Verified.** Prior `flutter analyze --no-pub` was clean, `flutter test --no-pub` passed 31 of 31 tests, and the Android debug APK built and installed. On `emulator-5554`, `adb shell am start -W` and `dumpsys activity activities` confirmed the foreground activity. Opened the Monthly Budget editor without saving and inspected the capture at `build/smartcouple-budget-editor.png`. The amount displayed its existing Rs currency and the form had no currency selector. The registration locale switch was verified in the widget test. Android registration and language persistence across reinstall remain unverified.
- **Pending Finance functionality.** The emulator currently shows Dashboard, Expenses and Analysis. The Debts tab belongs between Expenses and Analysis and is pending implementation along with manual debts, expense-based debt calculation, direction and net balance, partial and full settlement, and settlement reversals. Planned partner allocations, recurring budget defaults, atomic shared payments, persistent custom categories, year-aware recurring expenses and exceptions, and responsibility splits also remain pending. The corresponding reporting, Calendar, Home and Real18:06 integrations still need implementation and verification.
- **Database and deployment.** No schema change, production data write or deployment in this update. Backend currency enforcement and the read-only inventory of production currency combinations remain pending. The inventory is needed for decisions affecting historical production records. Local development can continue independently with disposable data.
- **Files.** Modified `STATUS.md`. The emulator capture is a local artifact under `build/`. No application source was changed in this update.
- **Next step.** Continue with the local Finance schema and ledger, then implement and exercise the Debts tab against a disposable Supabase environment. Review historical currency handling separately once the production read-only inventory is available.

### 2026-12-01 18:15 SLST — Finance implementation, Phase A: baseline and checkpoint

- **Phase and objective.** Continue the approved Finance scope from the Codex handover. Re-read STATUS.md in full, PROJECT_REQUIREMENTS.md, the audit reports, FINANCE_ARCHITECTURE.md, DATABASE_MIGRATION_PLAN.md, UI_PRESERVATION_REPORT.md and the reference `MobileFinances.tsx`. Verify the baseline before implementation.
- **Branch and commits.** `ui/original-restoration`. The uncommitted 18:06 STATUS entry was committed unchanged as `9fd61d9`. New recovery checkpoint: `checkpoint/pre-finance-implementation` at `9fd61d9`. Earlier checkpoints are unchanged.
- **Verified baseline.** `flutter analyze --no-pub`: no issues. `flutter test --no-pub`: 31 of 31 passed. `git diff --check`: clean. The Codex currency and language changes in `7a2cb5c` match their STATUS description: the workspace creation selector is kept, the Supabase settings selector is hidden, editors use the row or workspace currency, Analysis uses the workspace currency, and registration links to `/language`.
- **Documentation finding.** The 18:06 entry contains the typo "Real18:06 integrations" where "Realtime integrations" was intended. It is left unchanged because history is append-only.
- **Environment.**
  - `emulator-5554` is connected through the Android SDK `adb`.
  - WSL has no Supabase CLI or Docker. The CLI 3.4.0 binary used for earlier native stacks is no longer present.
  - The native service cache is present: PostgreSQL 17.12, PostgREST 16.6, Auth 2.198, Realtime 2.177 and Edge Runtime.
  - The disposable PostgreSQL harness from the 1 December audit is reused for SQL and concurrency verification.
  - REST, Realtime-over-WebSocket and HTTP suites still need the CLI or a manually orchestrated native stack.
- **Database and deployment.** None.
- **Next step.** Phase B: forward-only Finance migrations, with currency enforcement verified on the disposable database.
### 2026-12-01 19:05 SLST — Finance implementation, Phase B: database foundation (local, disposable verification)

- **Objective.** Forward-only schema and secure RPCs for:
  - workspace currency enforcement;
  - recurring budget and allocation plans;
  - atomic shared expense payments;
  - responsibility splits;
  - year-aware monthly recurrence with exceptions;
  - persistent categories;
  - manual and automatic debts;
  - settlements with reversals;
  - membership Realtime.
- **Branch.** `ui/original-restoration`, parent `9fd61d9`.
- **Files created.**
  - `supabase/migrations/20261201000000_finance_foundation.sql`
  - `supabase/migrations/20261201000100_finance_debts.sql`
  - `supabase/migrations/20261201000200_membership_realtime.sql`
  - `supabase/verification/finance.sql`
  - `supabase/verification/finance_concurrency.py`
- **Files modified.** `supabase/verification/workspace_settings.sql`. It now asserts that the workspace currency is fixed, the approved behaviour change: a currency change or an invalid currency raises `22023`, and the rename still works. Deployed migrations `20261129000000`–`0900` are untouched.
- **Database changes (local only).**
  - **Currency.** `update_couple_settings` keeps the same signature but rejects any currency change. A trigger requires the workspace currency on new `expenses`, `household_budgets`, `finance_debts` and `finance_settlements` rows, and stored currencies cannot change.
  - **Budget plans.** `household_budgets` gains `scope`, `member_id`, `recurring` and `updated_by`. Amounts may now be zero. Partial unique indexes replace the old unique key. Existing rows stay month-only household targets. `set_budget_plan` upserts under a workspace row lock.
  - **Expenses.** `expenses` gains `responsibility`, `recurrence`, `recurrence_until`, `source_expense_id`, `source_month` and `updated_by`.
  - **New tables.** `expense_payments`, `expense_shares`, `expense_skips`, `expense_categories`, `finance_debts` and `finance_settlements`. Each has member RLS, read-only grants except categories and manual-debt corrections, Broadcast triggers and the workspace-currency trigger. `profiles.finance_debts_intro_hidden` stores the per-user preference.
  - **Expense RPCs.** `save_expense` (all, occurrence or following), `delete_expense`, `finance_overview` and `finance_occurrences`.
  - **Debt RPCs.** `finance_debt_ledger`, `add_debt_balance`, `record_settlement` (overpayment check, idempotent identifier, workspace lock) and `reverse_settlement` (explicit reversal, unique per settlement).
  - **Automatic debts.** These are derived from payments minus shares per occurrence and never stored, so expense edits update them and duplicates cannot occur.
  - **Membership events.** `couple_members`, `couples` and profile renames broadcast `membership` and `workspace` events on the existing private topic.
- **Bug found and fixed during verification.** The first version of the audit trigger stamped `updated_by` during the account-deletion `on delete set null` cascade, which broke `workspace_departure.sql`. Nested referential updates now keep audit fields.
- **Verification.** Disposable PostgreSQL 17.12 in WSL, using cached Supabase binaries with minimal `auth` and `realtime` stubs.
  - All 13 migrations applied in order.
  - `database_foundation.sql`, `workspace_settings.sql`, `household_modules.sql`, `relationship_articles.sql`, `workspace_departure.sql` and the new `finance.sql` passed.
  - `concurrent_memberships.py` passed.
  - `finance_concurrency.py` passed: two 60.00 settlements raced against a 100.00 debt, leaving one recorded and the other rejected; a duplicate settlement request was recorded once; concurrent budget edits left one row.
  - The disposable database was removed.
- **Not verified.** PostgREST, Auth and Realtime WebSocket behaviour. The SQL stubs do not prove the Data API or socket delivery.
- **Deployment.** None. Production remains at `20261129000700`. Deploying these migrations with `db push` would also push the undeployed `0800` and `0900` unless the owner decides otherwise.
- **Next step.** Flutter data layer and Finance UI on the existing design system.

### 2026-12-01 18:46 SLST — Finance implementation, Phases C–L: Flutter Finance, integrations and audit fixes (local)

- **Timestamp correction.** The previous entry's heading says 19:05. It was actually written at 18:24 SLST. The heading is left unchanged because history is append-only.
- **Objective.** Connect the approved Finance scope to the original UI:
  - the Dashboard plans;
  - shared, recurring and split expenses;
  - the Debts tab, ledger and settlements;
  - real Analysis;
  - Home, Calendar and Realtime integration;
  - the AUD-002, -003, -004 and -005 fixes.
- **Branch.** `ui/original-restoration`, parent `3393372`.
- **Files created.**
  - Data and logic: `lib/features/household/finance_models.dart` (pure models and calculations mirroring the database rounding) and `finance_data.dart` (repository, providers, error mapping).
  - UI: `finance_widgets.dart` (shared form widgets reproducing the existing editor styles), `expense_editor.dart` and `finance_debts.dart`.
  - Tests: `test/finance_models_test.dart`, `test/finance_view_test.dart` and `test/household_regressions_test.dart`.
- **Files modified.**
  - `lib/features/household/`: `finance_view.dart`, `record_editor.dart`, `household_data.dart`, `household_actions.dart`, `household_home.dart`, `calendar_view.dart`, `shopping_view.dart`, `tasks_view.dart`.
  - Localization: `lib/l10n/app_en.arb` and `app_fr.arb`, with 67 new keys in each language.
- **Implemented locally.**
  - **Tabs.** Finance has four tabs in the approved order: Dashboard, Expenses, Debts, Analysis. The tab strip keeps its styling and scrolls horizontally only when labels do not fit, like the reference's `overflow-x-auto`.
  - **Dashboard.** The original three cards are restored: target budget plus one allocation per real member, in seat order. Each card has the pencil control and a Recurring badge. Values are edited in a bottom sheet with "Every month" or "This month only". When allocations differ from the target, a subtle gray line shows the difference. Single-member workspaces show one card.
  - **Expenses.** The list shows one row per occurrence, with each member's payment column and a repeat icon for recurring rows, and keeps the month and date/A–Z filters.
  - **Transaction sheet.** The two-step sheet keeps the original category grid. Custom categories are saved to Supabase and checked for duplicates. Step 2 adds date, payer chips (A, B or both) with one amount field per selected payer, the original recurrence toggle and the responsibility split (none, equal, percentage, amounts or one partner) with a live debt preview. Recurring edits apply to this month, this and following, or the whole series. A failed save keeps the entered values, and a retry reuses the same expense identifier.
  - **Delete.** Deleting a recurring expense offers this month, this and following, or the whole series.
  - **Debts tab.** It has the introduction card with Continue (this visit) and "Don't show this message again" (saved to the profile), the horizontally scrollable monthly ledger with real names, both directional amounts and the net, and the settlement checkmark. The checkmark records a full settlement, or reopens a settled month through explicit reversals. The inline New Balance form has month, two amounts, Add and Cancel. Each month opens a detail sheet showing:
    - manual versus expense-based debts, with source expenses listed;
    - the net payment and any credit after corrections;
    - payment history with reversals;
    - manual-entry edit and delete;
    - a partial-payment form with a date.
  - **Analysis.** Budget versus spending uses the applicable plan and payment totals. Bars scale to the larger value, which fixes AUD-003. Status shows the utilization percentage. The reference's third chart, monthly savings per member (allocation minus payments), is restored, with combined allocations and the difference. Category totals remain, and historical other-currency totals are listed separately.
  - **Home.** The Finance caption shows the month's payment total, including recurring occurrences.
  - **Calendar.** One-time and recurring expense occurrences appear on their dates across the visible grid, and tapping one opens the expense editor.
  - **Realtime (AUD-005).** The existing private channel now also listens for the new finance events and for `membership` and `workspace` events. Membership events reload the workspace, partner name, people and invitations.
  - **AUD-002.** Tasks week navigation uses calendar-date arithmetic (`addCalendarDays`, `mondayOf`).
  - **AUD-004.** `mutate` returns success, and Shopping quick add clears only after a confirmed save.
- **Verification.**
  - `dart format`: no changes needed. `flutter analyze --no-pub`: no issues. `git diff --check`: clean.
  - `flutter test --no-pub`: 57 of 57 passed. That is the original 31 plus 26 new: 19 model and calculation tests, 6 Finance widget tests (tab order, dashboard plans and difference, shared expense columns, Analysis at 2.5× the budget without overflow, the Debts introduction, ledger and New Balance form, and a single-member workspace), and 1 Shopping failure regression.
  - The AUD-002 test asserts Monday-to-Sunday midnight weeks over 110 weeks and the 2026 Paris daylight-saving dates. The machine's time zone (Sri Lanka) has no daylight-saving changes, so the drift itself is not reproducible here; the fix removes the elapsed-time arithmetic that caused it.
- **Not yet verified.** Android build and launch with these changes, the REST and Realtime WebSocket path, and live two-partner synchronization.
- **Deployment.** None.
- **Next step.** Android debug build and emulator check, then attempt a native disposable Supabase stack for the REST, Realtime and Android end-to-end checks.

### 2026-12-01 19:15 SLST — Finance implementation, Phases M–O: disposable Supabase stack, REST/Realtime, Android verification and documentation

- **Objective.** Verify the Finance implementation against a real Supabase API and Realtime (not only PostgreSQL), and on Android with the restored forms. Then update all project reports.
- **Branch.** `ui/original-restoration`, parent `cd9ec52`.
- **Files created.**
  - `supabase/verification/finance_rest.mjs`: Node 22, no dependencies; Data API, Auth and the private Realtime WebSocket.
  - Local evidence, not committed: screenshots `build/finance-verification/00`–`19`.
  - Scratch tooling outside the repository: native stack launcher, gateway and emulator driver.
- **Files modified.**
  - `lib/main.dart`: debug builds may use `http://10.0.2.2` for a disposable local stack. Release builds still require https. The debug network-security config already limits cleartext to that host.
  - `lib/features/household/finance_debts.dart`: ledger columns narrowed so the settlement checkmark is visible at phone width; new `financeOwesTo` label fixes the French "doit  à" double space.
  - `lib/l10n/app_en.arb` and `app_fr.arb`.
  - Documentation: FULL_PROJECT_AUDIT.md (resolution table), UI_BACKEND_MAPPING.md, FEATURE_GAP_REPORT.md, AUDIT_TEST_RESULTS.md, BACKEND_COMPLETION_PLAN.md, FINANCE_ARCHITECTURE.md, DATABASE_MIGRATION_PLAN.md (rollout plan), UI_PRESERVATION_REPORT.md and PROJECT_REQUIREMENTS.md. Existing text was kept; new dated sections were appended.
- **Disposable stack.** Launched without the Supabase CLI or Docker, from the cached native services:
  - Supabase PostgreSQL 17.12 image with its own init migrations;
  - Auth 2.198, PostgREST 16.6 and Realtime 2.177 (self-hosted tenant);
  - a dependency-free Node gateway on :54321 that maps the local demo publishable key to the anon JWT.

  All 13 migrations applied in order as `postgres`. No production project, paid service or new dependency was used.
- **Results.**
  - `flutter analyze`: no issues. `flutter test`: 57/57. `git diff --check`: clean.
  - All six SQL suites, `concurrent_memberships.py` and `finance_concurrency.py` passed on the native image as well as the harness.
  - `finance_rest.mjs`: 44/44 checks passed, including Broadcast delivery to the other partner for membership, budget, expense, category, debt and settlement events.
  - Android (`emulator-5554`, debug APK on the local stack, disposable Alex/Sam accounts):
    - sign-in and restored session after restart;
    - recurring target and allocations;
    - the partner's REST writes appearing live;
    - expense via the two-step sheet with the equal-split preview;
    - Debts introduction hidden permanently;
    - ledger, then partial, full and reversed settlement;
    - Analysis and the savings chart;
    - recurring rent in the Calendar on the 31st;
    - the Home caption;
    - English persisting after restart.
  - The two UI issues found on the device were fixed and re-verified.
- **Not run or blocked.**
  - `household_rest.py`, `partner_invitations.py` and `account_deletion.py` need the Python `websockets` package, which is not installed; installing it would be a new dependency.
  - Fresh-inbox email (AUD-001).
  - Daylight-saving time zone on a device.
  - Two physical devices at once.
  - Production read-only currency inventory: no authorized database session.
- **Known issues.**
  - Amounts use the ISO code ("EUR"), because the existing `currencyText` helper predates this work.
  - Responsibility shares are tied to the seats at save time.
  - The app build on this branch requires the new migrations before any release.
- **Deployment.** None. Production remains at `20261129000700`.
- **Environment state.** The emulator now has the local-stack debug build installed. The production session is stored under a different key and is untouched. Reinstall a production-config build after the migrations are approved and deployed. The disposable stack is stopped and deleted at the end of this session.
- **Remaining work.**
  - Owner approval and the production rollout in DATABASE_MIGRATION_PLAN.md.
  - Decision on deploying `0800` and `0900` together with the Finance migrations.
  - Production read-only currency inventory.
  - Fresh-inbox email verification.
  - Optional: install Python `websockets` to re-run the older REST suites.
  - Payload tests for the Shopping, Tasks and Calendar editors (AUD-008).
- **Recommended next step.** Owner review of the Finance UI on the local-stack build. Then run the read-only currency inventory and approve the migration rollout.

### 2026-12-01 22:38 SLST — Finance integration bug: investigation start

- **Bug.** The Android debug build configured with `supabase.local.json` (production project `rcloiccaojcbohrfcjxx`) shows "Could not load this information" with Try Again on the Finance Dashboard for December 2026. The budget and allocation cards show dashes. The report says Dashboard, Expenses, Debts and Analysis all fail. Treated as release-blocking.
- **Branch and commit.** `new/uii` at `3a75cbe`, the same commit as `ui/original-restoration`. The working tree was clean.
- **Recovery checkpoint.** New local branch `checkpoint/pre-finance-integration-fix` at `3a75cbe`. Earlier checkpoints are unchanged. A copy of STATUS.md was taken before this entry, to check append-only history later.
- **Read before starting.** All of STATUS.md, plus DATABASE_MIGRATION_PLAN.md, FINANCE_ARCHITECTURE.md, the three Finance migrations, `finance_data.dart`, the Finance view, Debts, Home and Calendar consumers, and `supabase.local.json` (URL only; the key was not printed).
- **Hypothesis.** This branch calls Finance RPCs from migrations `20261201000000`–`0200`. Those migrations have not been deployed (see the 19:15 entry and step 5 of the migration plan).
- **Database and deployment.** None.
- **Next step.** Confirm the exact production errors with read-only API probes, then on the emulator.

### 2026-12-01 22:46 SLST — Finance integration bug: root cause confirmed

- **Branch and commit.** `new/uii` at `3a75cbe`, with uncommitted diagnostics (see the next entries).
- **Root cause.** The production database `rcloiccaojcbohrfcjxx` does not have the Finance migrations `20261201000000`, `20261201000100` and `20261201000200`. The app on this branch calls their functions, tables and columns. This is a deployment gap, not an application bug: the migration plan (step 5) already says the build must ship only after those migrations are live.
- **Production API evidence.** Anonymous GET probes with the publishable key. GET cannot execute volatile functions, so nothing was written.
  - All nine Finance RPCs return `404 PGRST202` ("Could not find the function … in the schema cache"): `finance_overview(month, workspace_id)`, `finance_occurrences`, `finance_debt_ledger`, `set_budget_plan`, `save_expense`, `delete_expense`, `add_debt_balance`, `record_settlement` and `reverse_settlement`.
  - All six Finance tables return `404 PGRST205`: `expense_categories`, `expense_payments`, `expense_shares`, `expense_skips`, `finance_debts` and `finance_settlements`.
  - The new columns return `400 42703`: `profiles.finance_debts_intro_hidden`, `household_budgets.scope` and `expenses.recurrence`.
  - Controls: the deployed `expenses`, `household_budgets` and `profiles` return `401 42501` (exist, anonymous denied). So the schema cache is current, and the objects are genuinely absent.
  - Also confirmed: `relationship_articles` returns `PGRST205` and `couples.archived_at` returns `42703`, so `20261129000800` and `20261129000900` are still undeployed.
- **Android reproduction.** On `emulator-5554`, the production-config debug build restored the real two-member workspace. Sanitized `[finance]` logcat lines (new debug-only diagnostics):
  - **Dashboard, Expenses and Analysis:** `finance_overview` returned `PGRST202`. All three tabs gate on the overview.
  - **Debts:** first `profiles.finance_debts_intro_hidden` (HTTP 400 wrapping `42703`; the introduction card is shown anyway), then after Continue `finance_debt_ledger` returned `PGRST202`.
  - **Home:** the Finance caption was silently missing (overview failure). **Calendar:** expense occurrences were silently missing (`finance_occurrences`).
- **Secondary defect found.** On Expenses, a failed load showed the error card and also "No expenses for this month", so a failure read like an empty month.
- **Authorized catalog access.** Not available: there is no Supabase CLI, `psql` or database session for production on this machine. Migration history, function signatures, grants, RLS and the currency inventory could not be read directly. The API probes above were used instead.
- **Production writes.** None. No production record was viewed beyond what the app's own screens show.

### 2026-12-01 22:50 SLST — Finance integration bug: pending production migrations

| Migration | Purpose | Depends on | Production |
| --- | --- | --- | --- |
| `20261129000800_relationship_articles.sql` | Articles, `admin_users`, editorial RLS | `0000` | Not deployed. Unrelated to Finance. |
| `20261129000900_workspace_departure.sql` | `couples.archived_at`, `leave_workspace`, account-deletion trigger | `0000`–`0700` | Not deployed. Unrelated to Finance (app use is behind `ENABLE_WORKSPACE_DEPARTURE`, off). |
| `20261201000000_finance_foundation.sql` | Fixed workspace currency, budget plans, payments, shares, skips, categories, expense and overview RPCs | `0000`, `0100`, `0300`, `0400` | **Required.** Not deployed. |
| `20261201000100_finance_debts.sql` | Manual debts, settlements with reversals, ledger RPCs, intro preference column | `20261201000000` | **Required.** Not deployed. |
| `20261201000200_membership_realtime.sql` | Membership and workspace Broadcast events (AUD-005) | `0000`, `0300` | **Required** for live partner refresh. Not deployed. |

- **Independence check.** The three Finance migrations do not reference any object created by `0800` or `0900`. The only shared object is `public.couples`: `0900` adds a column and `0200` adds a trigger.
- **Ordering caveat.** `supabase db push` applies every pending local migration in version order, so it would also deploy `0800` and `0900`. Deploying Finance alone needs an explicit decision (see the deployment plan entry).
- **Historical currency.** The Finance migrations do not convert, relabel or delete any amount. Existing rows keep their currency, become `scope = 'household'` and non-recurring budgets, and legacy expenses are read as single payments. The currency trigger only rejects new rows in another currency and any change of a stored currency. The production currency inventory is still pending (no authorized session).

### 2026-12-01 23:05 SLST — Finance integration bug: corrections implemented

- **Branch.** `new/uii`, parent `3a75cbe`.
- **Files modified.**
  - `lib/features/household/finance_data.dart`:
    - new `FinanceError` categories `auth`, `missingBackend` and `invalidResponse`;
    - `postgrestCode` unwraps codes delivered as HTTP 400 with a JSON body;
    - `financeDiagnostic` produces sanitized lines;
    - the debug-only `_diagnosed` wrapper on the overview, occurrences, ledger, categories and intro-flag providers.
  - `lib/features/household/finance_widgets.dart`: the new categories map to the existing localized messages.
  - `lib/features/household/finance_view.dart`: the Expenses table body is empty, instead of showing "No expenses for this month", when the load failed.
  - `test/finance_view_test.dart`: helper options for errors and empty data, plus 3 regression widget tests.
- **Files created.** `test/finance_errors_test.dart` (6 tests).
- **Unchanged.**
  - Colours, fonts, icons, layouts, cards, buttons, spacing, navigation and animations.
  - The four Finance tabs, the error card and Try Again.
  - No demo data, and no migration file.
- **Migration changes.** None. The migrations are correct; they are only undeployed.

### 2026-12-01 23:15 SLST — Finance integration bug: local verification complete

- **Flutter.** `flutter analyze --no-pub`: no issues. `flutter test --no-pub`: 66/66 passed. `git diff --check`: clean. The Expenses regression test failed against the previous `finance_view.dart` and passes with the fix.
- **Disposable Supabase.** Native PostgreSQL 17.12, Auth, PostgREST and Realtime from the cached CLI services in WSL, with a local gateway.
  - **Production-equivalent order (Finance without `0800`/`0900`).** 4 applicable SQL suites, `concurrent_memberships.py`, `finance_concurrency.py` and the catalog check passed. `finance_rest.mjs` passed the 40 Finance checks, then stopped at its `0900`-only departure step.
  - **All 13 in order.** Everything passed, including `finance_rest.mjs` 44/44.
  - **Finance first, then `0800` and `0900` late.** Everything passed, including 44/44.
  - The stacks were removed afterwards.
- **Android against the production-equivalent stack.** All four tabs, Home, Calendar, live partner edit, settlements and reversal, and cold-restart persistence were correct. Zero `[finance]` failures in logcat. Values are in AUDIT_TEST_RESULTS.md. Screenshots are in `build/finance-integration-fix/` (local, Git-ignored).
- **Android with production config.** Reinstalled the corrected build. All four tabs still fail, as expected, with exact diagnostics. Expenses no longer claims an empty month.
- **Not verified.**
  - Production catalog and currency inventory (no authorized session).
  - Two physical devices.
  - Production two-partner flow (needs deployment).
  - The test UI driver typed into forms only on the login screen. Earlier sessions exercised the expense and budget forms on Android; this session exercised writes through authenticated REST.

### 2026-12-01 23:18 SLST — Finance integration bug: production deployment plan prepared

- **Plan.** "Production deployment plan for the Finance load failure" in DATABASE_MIGRATION_PLAN.md.
  - **Option A:** `db push` of all five pending migrations.
  - **Option B:** Finance only, with `0800` and `0900` later via `--include-all`.
  - Each option has backup, inventory, dry-run, post-deployment probe, catalog and Android checks.
  - **Recovery:** forward-only.
- **Docs updated (appended).** DATABASE_MIGRATION_PLAN.md, FINANCE_ARCHITECTURE.md, AUDIT_TEST_RESULTS.md and FULL_PROJECT_AUDIT.md.
- **Production deployment status.** Not deployed. Awaiting explicit owner approval of Option A or B. No production data was modified.

### 2026-12-01 23:22 SLST — Finance integration bug: stopping point

- **Branch and commits.** Branch `new/uii`; corrections committed as `9abec33` on top of `3a75cbe`. Recovery checkpoint: `checkpoint/pre-finance-integration-fix` at `3a75cbe`. Nothing was pushed or merged; `ui/original-restoration` was not moved.
- **Bug.** All four Finance tabs fail against production.
- **Root cause.** Migrations `20261201000000`, `0100` and `0200` are not deployed. Errors: `PGRST202` (RPCs), `PGRST205` (tables) and `42703` (columns).
- **Resolution status.** Locally verified. **Not resolved in production.** The production-connected app cannot load Finance until the three migrations are deployed.
- **Remaining blockers.**
  1. Owner approval of deployment Option A or B.
  2. Backup and read-only currency inventory with an authorized session.
  3. Post-deployment probes and the two-partner Android check.
- **Emulator state.** The production-config debug build of `9abec33` is installed on `emulator-5554`.
- **STATUS integrity.** The text before this session's first entry is byte-identical to the copy taken at the start.
- **Recommended next step.** Approve Option B (Finance only) or Option A (all five). Then run the pre-deployment steps in DATABASE_MIGRATION_PLAN.md.

### 2026-12-01 23:40 SLST — Finance deployment: pre-deployment checks on production (read-only)

- **Access.** The owner logged in and linked Supabase CLI 3.5.0 (`npx supabase`) to `rcloiccaojcbohrfcjxx`. The direct database host is IPv6-only and unreachable from WSL, so the dumps and queries used the IPv4 session pooler with the CLI's temporary login role. Credentials were never printed or saved in the repository.
- **Migration history.** `supabase migration list` and `supabase_migrations.schema_migrations` both end at `20261129000700`. Pending: `0800`, `0900`, `20261201000000`, `0100` and `0200`.
- **Backup.** CLI-generated `pg_dump` 17.12 scripts. `schema.sql` (55 KB) and `data.sql` (21 KB, 44 tables' data) are saved in `E:/Personal project/Smart Couple mobile app/db-backups/2026-12-01-pre-finance-migrations/`, outside the repository and not committed, because they contain user data.
- **Currency inventory** (read-only transaction, rolled back):
  - one workspace, in LKR;
  - expenses: 2 rows, all LKR;
  - household budgets: 1 row, LKR.
  - **No historical currency conflicts.** No `split_minor` values and no non-positive amounts.
- **Catalog.** None of the Finance functions or tables exist yet. The `household_budgets` constraints `household_budgets_amount_minor_check` and `household_budgets_couple_id_month_currency_key` exist with the names the Finance migration drops.
- **Production writes.** None. **Deployment.** Not started; awaiting the owner's explicit choice of Option A or B.

### 2026-12-01 23:55 SLST — Finance deployment: Option B deployed to production and verified

- **Approval.** The project owner explicitly approved Option B (Finance migrations only) in this session.
- **Procedure.**
  1. `20261129000800` and `20261129000900` were moved out of `supabase/migrations/` for the push.
  2. `npx supabase db push --remote --dry-run` listed exactly `20261201000000_finance_foundation.sql`, `20261201000100_finance_debts.sql` and `20261201000200_membership_realtime.sql`.
  3. `npx supabase db push --remote --yes` applied all three without errors.
  4. The two held files were moved back immediately and are unchanged; the working tree was clean.
- **Migration history.** Remote is now `0000`–`0700` plus `20261201000000`, `0100` and `0200`. `0800` and `0900` remain undeployed. Deploying them later needs `supabase db push --remote --include-all`.
- **Post-deployment checks.**
  - **Anonymous probes.** Finance tables, the six Finance RPCs and the new columns now return `401 42501` (previously `PGRST202`/`PGRST205`/`42703`). `set_budget_plan`, `save_expense` and `delete_expense` rejected the blank probe values (`22P02`/`22007`) before reaching the privilege check, so the catalog confirmed them instead.
  - **Catalog** (read-only transaction):
    - RLS is on for all 6 tables, with 1–3 policies each.
    - All 9 RPCs are executable by `authenticated` and not `anon`.
    - There are no `anon` table grants.
    - The `broadcast_expense_categories`, `_expense_skips`, `_finance_debts`, `_finance_settlements`, `_couple_members`, `_couples` and `_profile_names` triggers exist.
  - **Data preserved.** 2 expenses (LKR, same total) and 1 budget (LKR, same amount, now `household`, non-recurring).
- **Android, production build `9abec33` on `emulator-5554`.** Viewing only; no records were created.
  - **Home:** Finance caption LKR 10,000.00.
  - **Dashboard:** December target Rs 120,000; allocations not set.
  - **Expenses:** "Home rent", Dec 1, LKR 10,000.00.
  - **Debts:** introduction, then the empty ledger ("No balances yet").
  - **Analysis:** savings LKR 110,000.00 at 8%.
  - **Calendar:** Home rent on December 1.
  - Zero `[finance]` failures in logcat.
  - Screenshots: `build/finance-integration-fix/d01`–`d05`.
- **Resolution.** **The Finance load failure is resolved in production** for the signed-in partner.
- **Remaining.**
  1. Two-partner production check: create and edit through the forms, with live sync on a second device or account, using disposable `SCQA*` records that are removed afterwards.
  2. Decide on `0800` and `0900`.
  3. Release a build from this branch (production now has the schema it requires).

### 2026-12-02 00:07 SLST — Finance Expenses table and editor changes requested by the owner

- **Branch.** `new/uii`, parent `a81e60b`. The owner explicitly asked for these UI changes, overriding the earlier "no UI change" restriction for these items only.
- **Expenses table.**
  - Each member's amount is on one line in the reference style ("50,000.00 Rs", "60.00€"). Long values shrink instead of wrapping (previously "LKR50,000.\n00").
  - A member who did not pay shows 0.00 in the column colour instead of a dash.
  - Amount columns are 84 px with an 8 px gap, in both header and rows.
- **Row menu.** The trash icon is replaced by a three-dot menu with Edit (navy) and Delete (red).
  - Delete keeps the existing confirmation, including the occurrence, following or whole-series choice for recurring expenses.
  - Tapping the row still opens the editor.
- **Edit confirmation.** Saving changes to an existing expense now asks "Save changes?" (French: "Enregistrer les modifications ?"). New expenses save directly.
- **Expense form.** The "Who is responsible" section (No debt, Equal, Percentage, Amounts, One partner, plus the debt preview) is removed. Step 2 keeps date, payer (member, member, Both), amounts and recurrence.
  - New expenses are saved with no responsibility rule, so they no longer create automatic debts. The Debts tab still supports manual balances and settlements.
  - Editing an existing expense keeps its stored rule. The owner's two production expenses use "one partner" (`full`).
- **Files.** `finance_view.dart`, `finance_widgets.dart` (`tableAmount`), `expense_editor.dart`, `app_en.arb` and `app_fr.arb` (`householdActions`, `financeSaveChangesTitle`, `financeSaveChangesConfirm`), and `test/finance_view_test.dart` (Expenses amount format updated for the requested change, plus 2 new tests).
- **Verification.**
  - `flutter analyze`: no issues. `flutter test`: 68/68. `git diff --check`: clean.
  - Production-config debug build on `emulator-5554`: the table, menu, delete confirmation (cancelled), edit step 2 without the responsibility section, and the "Save changes?" dialog (cancelled) were all checked.
  - **No production record was created, changed or deleted.** A read-only query confirmed Hospital's `updated_at` equals its `created_at` and `expense_skips` is empty.
  - Note: one earlier automated tap sequence changed form fields on screen; validation blocked that save and the form was cancelled.
  - Screenshots: `build/finance-integration-fix/e01`–`e08` and `f01`–`f02`.

### 2026-12-02 00:21 SLST — Production Finance data audit (owner request)

- **Branch.** `new/uii` at `c6f8f48`. No code, frontend or migration change.
- **Owner concerns.**
  1. **"75000 is stored as 7500000".** By design. `amount_minor` stores the smallest currency unit, so 75,000.00 LKR is 7,500,000 and the app divides by 100. All tables use integer minor units to avoid rounding errors.
  2. **"A shared expense has responsibility none".** By design for the current form. The shared split is stored in `expense_payments` (vehicale rent: test1 25,000.00 + test2 50,000.00 = 75,000.00). `responsibility` is the debt-sharing rule, and the form no longer sets it (removed at the owner's request), so new expenses store `none`. The owner confirmed that sharing means choosing Both and entering each partner's amount, and asked for no frontend change.
- **Audit results** (read-only transactions):
  - Payments equal the total for every expense with payment rows. The legacy row had none, as expected.
  - No cross-workspace or non-member payments.
  - Shares are consistent (Home rent: `full`, test2).
  - Budgets: household 200,000; allocations 125,000 and 75,000; December, non-recurring.
  - Category "Health".
  - The Home rent December skip ("this month only" delete).
  - Manual balances: 100.00 and 200.00.
  - One 50,000.00 settlement by test2 in December.
- **Finding, reported and not changed.** December's settlement exceeds its current balance by about 49,900.00, which the ledger shows as credit. This most likely happened because the settled Hospital expense was deleted afterwards. The owner did not request a warning.
- **Production write (owner-approved).** Deleted the old fixture `SCQA1129Expense` (12.34 LKR, 29 Nov 2026) in a guarded transaction that required exactly one row. It had no dependent rows. The other `SCQA1129` fixtures (shopping item, task, calendar event) were not touched.

### 2026-12-02 00:56 SLST — Shopping lists, estimated prices and the original three-tile layout (local, not deployed)

- **Branch.** `new/uii`, parent `4cc56e3`. Requested by the owner, matching the reference Shopping screen.
- **Migration** `supabase/migrations/20261202000000_shopping_lists.sql` (forward-only, additive):
  - New table `shopping_lists`: name of 1–60 characters, unique per workspace ignoring case and spaces. Member RLS, `select`/`delete` grants plus column-level `insert(couple_id, name)`/`update(name)`, the `touch_updated_at` trigger and the `household_updates` Broadcast.
  - New `shopping_items` columns:
    - `list_id`: null means the main list. A composite foreign key to `(id, couple_id)` keeps items in their own workspace; `on delete cascade` deletes a list's items with it.
    - `price_minor`: estimated unit price in minor units of the workspace currency, `0`–`999999999`, default 0.
  - Existing items stay on the main list with price 0 and keep their category.
- **App changes.**
  - **Tiles:** Total, To Buy and Est. Budget (Σ price × quantity of the selected list) replace Bought.
  - **Actions:** Create list (name dialog with a duplicate check; switches to the new list), History (sheet of the main and named lists with date, item count and estimated total; tap to open, trash to delete) and Delete. Delete removes the selected list and its items, or clears the main list, after confirmation. Clear purchased is replaced.
  - **Filter:** chips under the actions switch between the main list and each named list. The header shows the current list name.
  - **Quick add:** Qty, Unit and Est. price (currency symbol) replace Category.
  - **Item cards:** the line total on the right, and "2kg • 3.50€/kg" underneath.
  - **Item editor:** Est. price replaces Category for Shopping; the stored category is not modified.
  - **Realtime:** `shopping_lists` events refresh the lists and items.
- **Files.** `household_data.dart` (`ShoppingList`, `shoppingListsProvider`, create, delete and clear-main), `shopping_view.dart`, `record_editor.dart`, `app_en.arb` and `app_fr.arb` (13 keys, plural summary), the new `test/shopping_lists_test.dart` (3 tests) and the new `supabase/verification/shopping_lists.sql`.
- **Verification.**
  - `flutter analyze`: no issues. `flutter test`: 71/71. `git diff --check`: clean.
  - **Disposable stack** (production-equivalent order plus the new migration): `database_foundation`, `workspace_settings`, `household_modules`, `finance` and the new `shopping_lists` suites passed. The new suite covers main-list defaults, priced totals, duplicate and blank names, negative prices, cross-workspace list rejection, protected audit fields, rename, cascade delete, outsider denial and anonymous denial.
  - **Android against that stack** (disposable Alex and Sam):
    - add a priced item (7,00€);
    - create Weekend and Party (the screen switches to the new list);
    - per-list totals and the filter chips;
    - the partner's REST insert appearing live (2,50€);
    - History with counts and totals;
    - deleting Party with confirmation (the database confirmed its item was removed and the others kept).
  - **Bug found and fixed on device.** A new list was briefly treated as "deleted elsewhere" before the list refresh arrived, so the screen stayed on the main list.
  - The stack was removed. Screenshots: `build/finance-integration-fix/s01`–`s07`.
- **Deployment.** Not deployed. **The production app must not ship this build until `20261202000000` is live.** Without it, list loading returns `PGRST205` and adding an item fails because `list_id` and `price_minor` are missing. Pending owner approval.

### 2026-12-02 01:01 SLST — Shopping lists migration deployed to production and verified

- **Approval.** The owner explicitly approved deploying `20261202000000_shopping_lists.sql`.
- **Backup.** CLI-generated `pg_dump` 17.12 through the IPv4 pooler: `schema.sql` (114 KB) and `data.sql` (26 KB) in `E:/Personal project/Smart Couple mobile app/db-backups/2026-12-02-pre-shopping-lists/`, outside the repository. pg_dump warned about the `expenses` self-reference (`source_expense_id`); restoring would need `--disable-triggers`.
- **Procedure.** `0800` and `0900` were held aside. `db push --remote --dry-run` listed only `20261202000000_shopping_lists.sql`, and `db push --remote --yes` applied it. The held files were restored immediately; the working tree was clean.
- **Checks.**
  - Migration history ends at `20261202000000`.
  - Anonymous `shopping_lists` and `shopping_items(list_id, price_minor)` requests return `401 42501`.
  - RLS is on with 4 policies; `anon` has no select and `authenticated` has select.
  - The `broadcast_shopping_lists` and `touch_shopping_lists` triggers exist.
  - The one existing item (`SCQA1129Shopping`) is on the main list with price 0 and is otherwise unchanged.
- **Android (production build, view only).** Shopping shows Main Shopping List; Total 1, To Buy 1, Est. Budget 0.00 Rs; Create list, History and Delete; the list chip; Qty, Unit and Est. Price (Rs); and the item "1 • 0.00 Rs". No errors in logcat. Screenshot: `build/finance-integration-fix/p10-shopping-prod.png`. No production record was created or changed.
- **Pending.** `0800` and `0900` (need `db push --include-all` when approved). Nothing pushed to Git.

### 2026-12-02 01:38 SLST — Shopping tab audit (audit only, no changes)

- **Branch.** `new/uii` at `71a0f0e`. Code, database and production data were read only; nothing was modified.
- **Production data** (read-only):
  - 2 lists and 6 items (4 in named lists, 2 on the main list), none bought.
  - No item has a category; one item has an empty unit (the `SCQA1129Shopping` fixture).
  - Completion audit fields are consistent.
  - Column grants match the migration: `couple_id` is insert-only, and there are no audit-field grants.
- **No P0 or P1 defects. Security is sound:** member-only RLS, composite foreign key against cross-workspace lists, protected audit fields, and anonymous access refused.
- **Findings (P3).**
  1. A failed list creation always says "A list with this name already exists", even for network errors, on top of the generic save-error message.
  2. A failure to load the lists is silent: only the main list is shown and there is no Try Again.
  3. Quick add uses the raw selected list ID, so an item added while a just-deleted list is still selected fails with a foreign-key error.
  4. The editor shows quantity as "1.0" (PostgREST numeric) where the card shows "1".
  5. Quantities with more than 3 decimals are rounded silently by `numeric(10,3)`.
  6. Quick add offers 6 fixed units; the editor accepts free text.
  7. The Est. price label uppercases the currency symbol ("RS").
  8. Symbol-after-number formatting ("7.00$") is unusual for USD and GBP.
  9. `clearPurchased` and the `shoppingBought`, `householdClear` and `householdClearConfirm` strings are now unused.
- **Functional gaps.**
  - No rename-list or move-item-between-lists control (the database supports both).
  - No "clear bought items only".
  - History is a list switcher; lists are not archived.
  - Est. Budget includes bought items (as in the reference).
  - Home "Pending" counts every list.
- **Not verified.** Two physical devices on production; the REST/Realtime suite for shopping lists (`household_rest.py` needs Python `websockets`).
- **Leftover fixture.** `SCQA1129Shopping` is still in production.

### 2026-12-02 01:45 SLST — Shopping: list dropdown and rename list (owner request)

- **Branch.** `new/uii`, parent `c08a2fd`. No migration change: `update(name)` and the per-workspace unique name index already exist in `20261202000000` (deployed).
- **Changes.**
  - **Dropdown.** The list filter chips are replaced by the gold dropdown already used in Finance (`GoldSelect`), listing the main list and every named list. Its value is always one of its options: a just-created list that has not loaded yet shows the main list until it arrives.
  - **Rename.** A gold-bordered pencil button beside the dropdown renames the selected named list and is disabled on the main list. It reuses the list-name dialog, prefilled with the current name, with a client duplicate check (excluding the list itself) and the database unique index as the final guard.
  - Strings `shoppingRenameList` ("Rename list" / "Renommer la liste").
- **Files.** `household_data.dart` (`renameShoppingList`), `shopping_view.dart`, `app_en.arb`, `app_fr.arb` and `test/shopping_lists_test.dart`. The dropdown test replaces the chip test; a new rename test covers disabled on main, prefilled name and empty-name rejection.
- **Verification.**
  - `flutter analyze`: no issues. `flutter test`: 72/72. `git diff --check`: clean.
  - Production build on `emulator-5554`, view only: the dropdown listed Main Shopping List, list2 and Weekend party. Selecting Weekend party showed its 2 items and 100.00 Rs. The rename dialog opened prefilled and was cancelled. No errors in logcat.
  - **No production record was changed.** Saving a rename was not run on the live data; renaming is covered by the `shopping_lists.sql` suite.

### 2026-12-02 01:55 SLST — Calendar: add menu with event or expense (owner request)

- **Branch.** `new/uii`, parent `d001d9c`. No database change.
- **Change.** Calendar's gold + button opens a menu with two options:
  - **New Event** opens the existing calendar event form, unchanged.
  - **Add expense** switches to the Finance tab and opens its **Expenses** sub-tab on the month of the day selected in Calendar.
- **Mechanism.** `financeTabRequestProvider` (Riverpod `Notifier`) carries `(tab, month)`. `FinanceView` listens with `listenManual(fireImmediately: true)`, so a request made before Finance was first opened also applies, and clears the request after applying it. Calendar calls `context.go('/finance')`. `_FinanceTab` became the public `FinanceTab`; the private `_FinanceTabs` widget is unchanged.
- **Files.** `calendar_view.dart` (`_AddMenu`, `_openExpenses`), `finance_view.dart` (request provider and listener), `app_en.arb` and `app_fr.arb` (`calendarAddExpense`: "Add expense" / "Ajouter une dépense"), and `test/finance_view_test.dart` (new test: a request switches Dashboard to Expenses on March).
- **Verification.**
  - `flutter analyze`: no issues. `flutter test`: 73/73. `git diff --check`: clean.
  - Production build on `emulator-5554`, view only:
    - + showed New Event and Add expense.
    - Add expense opened Finance on Expenses for December, both before Finance had been opened and after Finance had been left on Dashboard.
    - New Event opened the usual event form, which was cancelled.
  - No errors in logcat. Screenshots: `build/finance-integration-fix/c01`–`c03`. No production record was created or changed.

### 2026-12-02 02:06 SLST — Calendar: upcoming list, filter and red expired dots (owner request)

- **Branch.** `new/uii`, parent `4b6de7e`. No database change.
- **Changes** (`calendar_view.dart`).
  - **Opening Calendar** no longer slides up today's day sheet: the panel starts closed. Tapping a day still opens that day's sheet.
  - **Upcoming** section under the grid:
    - every event that has not ended (all months, `calendar_events` without a month filter);
    - every payment occurrence from today to 90 days ahead (`finance_occurrences`, so recurring expenses appear once per date);
    - sorted by date; each card shows the date (and time for timed events) and opens the event or expense editor;
    - its own loading, empty ("Nothing planned in the next 3 months") and Try Again states.
  - **Filter chips** All / Events / Payments apply to the grid dots and the Upcoming list. Tasks show only under All.
  - **Expired:** on days before today, event and payment dots are red (`AppColors.danger`), with a "● Expired" legend under the grid.
  - Strings in English and French: `calendarFilterAll`, `calendarFilterEvents`, `calendarFilterPayments`, `calendarNoUpcoming`, `calendarExpired`.
- **Tests.** New `test/calendar_upcoming_test.dart` (3 tests): no sheet on open, only future items in Upcoming, the filter, and red dots for yesterday's event and payment (the filter removes the payment dot).
- **Verification.**
  - `flutter analyze`: no issues. `flutter test`: 76/76. `git diff --check`: clean.
  - Production build on `emulator-5554`, view only:
    - Calendar opened on the grid with no sheet.
    - Upcoming listed "vehicale rent" (Thu 17 Dec, LKR 75,000.00) and "new event 1" (Fri 18 Dec).
    - December has no past items. November showed a red dot on the 29th (the past `SCQA1129` fixture event).
    - No errors in logcat. Screenshots: `build/finance-integration-fix/u01`–`u03`.
  - No production record was changed.

### 2026-12-02 02:13 SLST — Calendar: list first, Upcoming/Expired filter, calendar icon (owner request)

- **Branch.** `new/uii`, parent `93d4f01`. No database change.
- **Changes** (`calendar_view.dart`).
  - Calendar opens on the list. **The month grid is hidden** until the new calendar icon in the header (left of +) is tapped. The icon turns navy while the grid is shown; tapping again hides it. The grid keeps its navigator, red expired dots, legend and day sheet.
  - **Two filter rows:** Upcoming / Expired, and All / Events / Payments. The type filter also applies to the grid dots.
  - **Upcoming:** events not yet ended and payments from today to 90 days ahead, soonest first.
  - **Expired:** ended events and payments from the last 90 days, most recent first, with a red left stripe.
  - The section title, empty message and Try Again follow the selected view.
  - Strings in English and French: `calendarShowMonth`, `calendarHideMonth`, `calendarNoExpired`.
- **Tests.** `test/calendar_upcoming_test.dart` rewritten (4 tests): list without grid on open; Expired with the type filter; the type filter; the icon showing and hiding the grid with red dots.
- **Verification.**
  - `flutter analyze`: no issues. `flutter test`: 77/77. `git diff --check`: clean.
  - Production build on `emulator-5554`, view only:
    - Calendar opened on the Upcoming list without the grid: vehicale rent 17 Dec, new event 1 18 Dec, Home rent 1 Jan, vehicale rent 17 Jan, Home rent 1 Feb, ...
    - Expired showed the 29 Nov `SCQA1129` event with a red stripe.
    - The calendar icon showed the December grid with the legend.
    - No errors in logcat. Screenshots: `build/finance-integration-fix/v01`–`v03`.
  - No production record was changed.

### 2026-12-02 02:19 SLST — Calendar: Upcoming/Expired moved into the list heading dropdown (owner request)

- **Branch.** `new/uii`, parent `00593e9`. No database change.
- **Change.** The Upcoming / Expired chip row is removed. The list heading (section-title style with a gold chevron) is a dropdown: tapping it opens a menu with Upcoming and Expired (in red), marks the selected option with a gold check, and changes the heading. The All / Events / Payments chips are unchanged. New string `calendarChooseList` ("Choose what to show" / "Choisir l'affichage") for the tooltip.
- **Files.** `calendar_view.dart` (`_WhenSelect`), `app_en.arb`, `app_fr.arb`, and `test/calendar_upcoming_test.dart` (the Expired test now uses the dropdown and checks the chips are gone).
- **Verification.**
  - `flutter analyze`: no issues. `flutter test`: 77/77. `git diff --check`: clean.
  - Production build on `emulator-5554`, view only: no chip row; the UPCOMING heading opened the menu; choosing Expired changed the heading and listed the 29 Nov event. No errors in logcat. Screenshots: `build/finance-integration-fix/w01`–`w02`.
  - No production record was changed.

### 2026-12-02 02:24 SLST — Calendar: every opening of the tab starts on Upcoming (owner request)

- **Branch.** `new/uii`, parent `11ecd7b`. No database change.
- **Problem.** The bottom-navigation tabs are a kept-alive `StatefulShellRoute.indexedStack`, so Calendar kept its last state (Expired, the open grid or a day sheet) when the user came back.
- **Change** (`calendar_view.dart`). Calendar listens to `GoRouter.routerDelegate`. When the location changes to `/calendar` from another page, through the bottom tab or the Home shortcut, it resets to Upcoming, the All filter, the grid hidden and the day sheet closed. The listener is attached in `didChangeDependencies` and removed in `dispose`; without a router (unit tests) nothing changes.
- **Tests.** New test in `test/calendar_upcoming_test.dart` with a real two-branch `StatefulShellRoute`: Expired and the grid, leave, return, and expect Upcoming with the grid hidden. It fails on the previous code ("Found 0 widgets with text UPCOMING") and passes now.
- **Verification.**
  - `flutter analyze`: no issues. `flutter test`: 78/78. `git diff --check`: clean.
  - Production build on `emulator-5554`, view only: Expired, then the Home tab, then Agenda showed UPCOMING with vehicale rent first. Expired, then Home, then the Calendar shortcut also showed UPCOMING. No errors in logcat. No production record was changed.

### 2026-12-02 SLST — Original website Tasks Weekly analysis

- **Scope.** Mobile Test > Tasks > Weekly, its task and room controls, and its task-data handoff to Calendar. Read the existing STATUS history. This was documentation work.
- **Sources inspected.** Website checkout `3d63152a78b248c551c7d5e0d6af44954a9c5f1c`. `src/pages/test/MobileMenages.tsx` is the Weekly implementation. Related sources were `MobileAppTest.tsx`, `MobileHome.tsx`, `MobileTypes.ts`, `MobileCalendar.tsx`, `translations.ts`, `src/App.tsx`, `src/main-mobile.tsx` and `src/index.css`. The deployed JS and CSS were byte-identical to the local mobile build.
- **Findings.** The reference opens 6–12 April 2026 with a week range, room filters and one combined count. The two-step editor saves zone, title, assignee, date and Once/Weekly recurrence. Shared assignment is one row and one checkbox. Recurring tasks bypass the Weekly date filter and share their status across all weeks. Calendar instead projects dates from the anchor. Tasks are in memory and reset on refresh. UTC parsing shifts Monday tasks into the previous week west of UTC and can give Create the wrong local date.
- **Verification.** Headless Chromium covered navigation, filtering, completion, create, edit prefill and cancel, deletion and refresh using disposable prototype state. Date arithmetic was checked under Asia/Colombo, Europe/Paris and America/Los_Angeles.
- **Report.** [TASKS_WEEKLY_TAB_ANALYSIS.md](PROJECT_REFERENCE.md#reference-tasks-weekly-tab-analysis) contains workflows, source line references, UI details, limitations and implementation requirements.
- **Recommended next step.** Agree on local-date defaults, occurrence semantics and shared completion before planning Flutter or Supabase changes.

## 2026-12-02 18:27:16 +05:30 · Production editorial migration
- Applied only canonical migration 20261129000800_relationship_articles.sql to Supabase project rcloiccaojcbohrfcjxx using an isolated migration directory. The production dry run listed one migration, no seed files and no roles. Vault changes were skipped.
- Both foundation helpers existed and all target editorial objects were absent before deployment. Canonical and supplemental SQL verification passed against disposable PostgreSQL. No Flutter source, flag or unrelated migration was changed.

### 2026-12-02 SLST — Tasks rollout, profile photos and Android debug startup

- **Tasks production migration.** Applied only `20261202000100_task_categories_and_recurrence.sql` to Supabase project `rcloiccaojcbohrfcjxx`. The new `public.task_categories` table replaced the Data API 404 with the expected anonymous 401. Row-level security, authenticated read access, two category policies and the next-occurrence trigger were verified. A private pre-migration snapshot confirmed that all prior fields on the existing task were preserved.
- **Tasks UI.** Commits `25433f1` and `eebe9b2` cover the two-step task editor, room categories, assignments, recurrence, and the later filter and delete controls. Weekly filters match the saved room and stay selected until another room or Clear is chosen. Cards expose a delete action with confirmation. The regression test covers filtering, clearing and cancelling deletion. In the signed-in emulator, clearing Bedroom changed the displayed count from one to five, matching Supabase at the time. No tasks were saved under Kitchen at that check.
- **Profile photos.** The local Flutter implementation adds an optional gallery picker during verified couple workspace setup and an add/replace action under Account → Profile. The picture is private to its owner and also appears on the Home avatar. The Android debug build succeeded, all 80 Flutter tests passed, and static analysis was clean. Disposable database checks covered owner-only access, replacement, the size limit and cleanup when a profile is deleted.
- **Profile-photo deployment pending.** Production was checked again for this update. Migration `20261202000200_profile_photos.sql` is pending and `public.profile_photos` is absent. The account menu and Profile page opened on the emulator, but photo loading displayed a retry action and the Data API returned HTTP 404. Live photo saving awaits deployment and an authenticated upload check.
- **Android debug startup.** One launch built and installed successfully, then crashed on Flutter's Impeller rendering thread with a zero maximum texture size and native `SIGSEGV`. A later launch stalled at the Flutter logo with Impeller disabled, with no matching crash in its logs. The latest fresh launch with Impeller disabled reached the signed-in Home screen on `emulator-5554`, with the debugger attached. The cause of the isolated splash stall remains unconfirmed.

  ```powershell
  flutter run -d emulator-5554 --no-enable-impeller --dart-define-from-file=supabase.local.json
  ```

## 2026-12-02 19:23:25 +05:30 · Production article language migration
- Applied only canonical migration 20261202000300_article_language_selection.sql to rcloiccaojcbohrfcjxx after an exact isolated dry run. The live article table had zero rows at preflight. No unrelated migrations, roles, seeds or vault changes were applied.
- Production verification passed for an English-only draft with the editorial role. The verification draft was rolled back. Mobile reader release and feature flag changes remain pending.

## 2026-12-02 19:43:54 +05:30 · Production article cover storage
- Applied only 20261202000400_article_cover_storage.sql to rcloiccaojcbohrfcjxx after an isolated dry run. The article-covers bucket was absent at preflight. No unrelated migrations, role, seed, or vault changes were applied.

### 2026-12-02 19:45 SLST — Welcome page: photo hero layout (owner request)

- **Branch.** `new/uii`, parent `016716d`. The owner chose the "Photo hero" option; colors, the SMARTCOUPLE name and the logo are unchanged.
- **Change** (`WelcomeScreen` in `auth_screens.dart`).
  - The couple photo fills about 55% of the screen height edge to edge (220–520 px) and fades into the page background.
  - The unchanged `BrandMark` (logo, SMART/COUPLE, gold bar, tagline, splash animation) overlaps the end of the fade.
  - Log in and Create account are anchored at the bottom above the safe area.
  - Language is a white pill with a globe icon over the photo, top right.
  - The layout fills tall screens and scrolls on short ones.
- **Asset note.** `assets/images/couple.jpg` is only 200 × 300 px, so it looks soft at full width. A replacement of about 1080 × 1350 px or more would make it sharp; the file was not changed.
- **Tests.** New `test/welcome_screen_test.dart`: 320 × 568 and 412 × 915 without overflow; brand, both buttons and Language present; on the tall phone the buttons are visible without scrolling.
- **Verification.**
  - `flutter analyze`: no issues. `flutter test`: 82/82 (the working tree also contains another session's uncommitted work).
  - Checked on `emulator-5554` through a temporary preview entry point (`tool/welcome_preview.dart`, deleted afterwards), so the signed-in production session was not signed out for the check.
- **Repository note.** This commit contains only `auth_screens.dart`, `test/welcome_screen_test.dart` and this entry. Another session's uncommitted changes (workspace and profile photos, article migrations `20261202000200`–`0400`, `main.dart`, `pubspec`, `web/` and its STATUS entries) were left untouched and uncommitted.
- **Emulator.** After reinstalling the production build (built from the shared working tree, so it includes the other session's uncommitted code), the app opened on the sign-in page: the saved production session is no longer present. The cause is unconfirmed (the other session also uses this emulator and changed startup code). The owner needs to sign in again.

### 2026-12-02 19:51 SLST — Log in and Create account pages restyled like the welcome page (owner request)

- **Branch.** `new/uii`, parent `61faad5`. Colors, name and logo are unchanged; no authentication logic, validation, navigation target or error handling changed.
- **Change** (`AuthFormScreen` in `auth_screens.dart`, all four modes).
  - The gold-bordered card and plain header are replaced by `_AuthHero`: the couple photo (26% of the height, 170–250 px plus the status bar) fading into the page, a round white back button, the SmartCouple logo overlapping the fade, the Playfair title, a gold bar and a subtitle for Log in and Create account.
  - The form sits directly on the page.
  - New `_SwitchLink` under Log in ("No account yet? Create account") and Create account ("Already have an account? Log in").
  - The Language text button on Create account and Forgot password on Log in are kept.
- **Strings** (English and French): `authLoginSubtitle`, `authRegisterSubtitle`, `authNoAccount`, `authHaveAccount`.
- **Tests.** `test/welcome_screen_test.dart` gains Log in and Create account on 320 × 568 and 412 × 915 (no overflow, title, button, switch link, Forgot password or Language, 4 fields).
- **Verification.**
  - `flutter analyze`: no issues. `flutter test`: all passed, including the existing registration and login flow tests.
  - On `emulator-5554` (production build, signed out), the French Connexion and Inscription pages rendered in the new layout, and the switch link opened Inscription. No account was created or signed in.
- **Repository note.** Only `auth_screens.dart`, `test/welcome_screen_test.dart`, these four `.arb` keys and this entry are committed. The other session's uncommitted `.arb` keys, STATUS entries and files stay uncommitted.

### 2026-12-02 19:56 SLST — Log in and Create account: photo removed (owner request)

- **Branch.** `new/uii`, parent `820b8c2`.
- **Change.** `_AuthHero` no longer shows the couple photo or its fade on any auth form (Log in, Create account, Forgot password, New password). It keeps the round back button at the top left, the SmartCouple logo, the Playfair title, the gold bar, the subtitle and the switch link. The welcome page keeps its photo. No colors, logic or text changed.
- **Tests.** `test/welcome_screen_test.dart` now also asserts that the logo is the only image on Log in and Create account. `flutter analyze`: no issues. `flutter test`: all passed (86 in the shared working tree).
- **Emulator.** On `emulator-5554` (production build, signed out), Connexion and Inscription rendered without the photo; Inscription now fits on one screen. Nothing was submitted.
- **Repository note.** Only `auth_screens.dart`, the test and this entry are committed; the other session's uncommitted work is untouched.

### 2026-12-02 20:07 SLST — My profile redesign and account-owner badge (owner request)

- **Branch.** `new/uii`, parent `f3debc7`. Existing colors (navy, gold, cream, white) and typography; no data or behaviour change.
- **Header** (`_ProfileHero`). A cream card with a gold border holds the round couple photo (`CoupleAvatar`, 88 px), the name in Playfair and the email. Name and email are shown only here, so the details card no longer repeats them.
- **Account owner.** When the signed-in profile created the couple workspace (`CoupleWorkspace.isCreator`), the header adds a gold pill (crown, "AUTHOR OF OUR LOVE STORY", heart) and the italic line "You wrote the first page of {workspace}." French: "Auteur de notre histoire d'amour" and "Vous avez écrit la première page de {workspace}." The partner who joined later sees no badge. While editing, the header shrinks (56 px photo, no badge) so the form stays in view.
- **Details card.** Icon rows for email verified (green check), language and, for the legacy Firebase profile, account created. Edit profile, Save changes, Cancel and Sign out are unchanged.
- **Account card.** Change password (and any privacy, terms or support links) become icon rows with a chevron. The version line is shown under the card.
- **Strings:** `profileOwnerBadge`, `profileOwnerLine` (placeholder `workspace`).
- **Tests.** The existing profile tests pass unchanged. `test/supabase_auth_test.dart` gains two assertions: the workspace creator sees the badge and the line.
  - `flutter analyze`: no issues. `flutter test`: 86/86 (shared working tree).
  - **Not checked on the emulator:** the emulator is signed out, and the agent has no password to sign in.
- **Repository note.** `profile_screen.dart` is committed whole and therefore also carries the other session's small spacing change before the account card; its hiding of the initials avatar is superseded by the new header. Only my keys were staged in the `.arb` files and only my assertions in `supabase_auth_test.dart`; the other session's remaining uncommitted work is untouched.
- Live verification passed: the authenticated editorial user uploaded a test PNG, its public URL returned the expected bytes and image type, and the temporary object was removed through Storage. No article records were changed.

## 2026-12-02 · Articles connected in the normal build
- **Change.** `ENABLE_RELATIONSHIP_ARTICLES` now defaults to on, so the dashboard shows the newest published article under "View all" and `/articles` and `/articles/:id` read production `relationship_articles` (migrations `0800`, `0300`, `0400` are already deployed). The flag can still be set to `false`.
- **Design.** Library rows show the estimated reading time ("5 min · Read", 200 words per minute from the article body in the reader's language with the existing French/English fallback) instead of the publication date; the newest article has a stronger gold outline. The reader's meta line shows the reading time beside the date. New string `articleMinutes` (EN/FR).
- **Data.** The library query now also selects `content_fr` and `content_en` to measure reading time, then drops the bodies from memory. No migration.
- **Tests.** `flutter analyze`: no issues. `flutter test`: 86/86 plus the new `test/article_reading_time_test.dart` (2/2).
  - **Emulator.** Debug APK installed on `emulator-5554` against production: the dashboard showed the published article card under "View all", and the library showed it with "3 min · Read" and the gold outline. The reader was not opened.

### 2026-12-02 SLST — System audit refresh

- Audited `new/uii` at `b74bd4a`. Static analysis was clean, all 90 Flutter tests passed, and the Android debug and web builds succeeded. The current web build rendered in isolated Chrome. A fresh Android run reached signed-in Home with Impeller disabled before the emulator later disconnected.
- All 18 migrations applied in disposable SQL. Seven existing SQL suites and supplemental workspace-photo and task-recurrence checks passed. Production read-only checks confirmed deployed Finance, Tasks and article migrations and row-level security on all 19 public tables.
- **Open release items.** Workspace-photo migration and workspace departure remain pending in production, and the deletion endpoint returns 404. Play release also needs the external account-deletion path, privacy configuration and upload signing. Web confirmation and recovery still use the Android callback scheme.
- **Reports.** [Full audit](PROJECT_REFERENCE.md#reference-full-project-audit) and [test results](AUDIT_TEST_RESULTS.md#2026-12-02-slst--system-audit-refresh-revision-b74bd4a). Production access was read-only. Prior status history was preserved.

## 2026-12-03 00:41:57 +05:30 · Administration expansion in development
- Recovery checkpoint at b74bd4a. New canonical migration 20261203000000 adds narrowly scoped operations access, announcements, APK release configuration and legal revisions. Independent registration-agreement migration remains outside this expansion. No production deployment.
- Integrated Android update checks and dismissible Home announcements locally. Legal reader wiring and verification are underway.

## 2026-12-03 09:58:55 +05:30 · Production administration expansion schema
- The owner explicitly approved only 20261203000000_administration_modules.sql. Disposable SQL verification and a fresh isolated production dry run passed. Applied that one migration to rcloiccaojcbohrfcjxx. No legal content, announcements, or APK settings were seeded. Separate registration-agreement, workspace-departure, and workspace-photo migrations were excluded.

### 2026-12-03 SLST — Registration agreement and Android restart checkpoint

- **Admin deployment diagnosis.** The recorded Vercel URL responded with HTTP 200, but Chrome showed “Configuration required” on the sign-in, dashboard, and recovery routes at the time of inspection. The deployed bundle lacked the expected Supabase project URL. The local admin checkout had both required environment variables. A working production sign-in and Vercel dashboard settings were not verified in that check.
- **Registration agreement.** Local Flutter code adds the unchecked bilingual agreement and links to the shared legal reader. It checks the current version IDs before signup and requires renewed agreement if they change. Migration `20261203000100_registration_agreements.sql` records separate privacy acknowledgements and terms acceptances using the Auth user ID and a database timestamp. The disposable SQL suite passed. The migration remains outside the approved administration-schema deployment recorded above. Initial legal publication, live Auth verification, and signed APK delivery remain pending.
- **Android restart.** The current debug APK built and installed on Pixel 7 (`emulator-5554`) with Impeller disabled. After a black screen was reported, the emulator display was woken and SmartCouple was force-stopped and relaunched. A fresh UI snapshot confirmed visible app controls. App data was preserved.

### 2026-12-03 22:47:19 SLST — Critical audit baseline and production inspection

- Flutter branch `new/uii` at `b74bd4a` and Admin Panel branch `live-supabase-integration` at `7901bd1`. Both contained uncommitted work. Saved the HEAD references, tracked and staged patches, and nonignored untracked files to `build/critical-audit-baseline.zip`.
- Read the audit, test evidence, migration plan, integration guide and both status histories. Linked production migration listing verified administration version 20261203000000 and identified 20261129000900, 20261202000200 and 20261203000100 as local only. The local photo filename is 20261202000200_workspace_photos.sql.
- Started the local verification and Android investigation. Pixel emulator-5554 is connected. Retained logs show an earlier successful frame after restart; the reported black screen has no established root cause.

### 2026-12-03 23:05:27 SLST — Critical audit local changes and deployment preparation

- Flutter branch `new/uii` at `b74bd4a`. Admin Panel branch `live-supabase-integration` at `7901bd1` was inspected without edits.
- Privacy and Terms had no current effective production version. Prepared English and French owner-review drafts and a proposed retention lifecycle in `LEGAL_PUBLICATION_DRAFTS.md`. The operator and support contacts, exact retention periods, and review approval remain outstanding. No publication occurred.
- Production returned HTTP 404 for both photo table names. The pending `20261202000200_workspace_photos.sql` provisions only the workspace base64 data and RPCs. Updated the Flutter workspace repository, controller, screen and both locale files so workspace creation succeeds before attempting the optional photo and explains how to retry. Private Storage and profile photo integration remain open.
- Extended `supabase/verification/workspace_departure.sql` for partner departure and voluntary last-member archival. Set explicit JWT verification for `delete-account` in `supabase/config.toml` and added malformed request rejection and an HTTP assertion. The production function list was empty.
- A disposable PostgreSQL 17 database with Supabase service schema stubs passed the nine existing SQL suites and the membership and Finance concurrency scripts. Two isolated production dry runs proposed exactly one migration each, `20261203000100_registration_agreements.sql` and `20261129000900_workspace_departure.sql`. No production changes were applied. See `CRITICAL_AUDIT_DEPLOYMENT_PLAN.md`.
- Built and installed a debug APK. The earlier installed APK rendered with Impeller on OpenGLES and with Impeller disabled. The debug reinstall default launch exceeded Android's initial wait during native asset and surface initialization, then rendered the signed-in Home. No Flutter exception was observed in the captured startup. The originally reported persistent black screen remains unconfirmed. No physical device was connected and Android release signing configuration was absent.

### 2026-12-03 23:12:11 SLST — Critical audit Auth, deletion and regression verification

- Flutter branch `new/uii` at `b74bd4a`. `flutter pub get`, `flutter analyze --no-pub`, `flutter test --no-pub` and `git diff --check` passed. The Flutter suite passed 92 tests, with the pre-existing offscreen Expense Save tap warning. The new test verifies that a failed optional photo RPC preserves the newly created workspace. Restored the pre-run dependency lock after verification.
- Native disposable GoTrue and Mailpit verified rejection of signup without agreement, local email delivery and confirmation, new and existing account login, and exactly two versioned, language-specific acceptance records for the new user. No acceptance was backfilled for the existing account.
- The actual deletion handler under the cached Edge Runtime verified missing auth, malformed JSON, target-ID rejection, password rejection, owner transfer, continued partner access, blocked access for the deleted identity, login rejection, retry rejection and last-member archival using disposable accounts. Database authorization used the staged PostgreSQL checks. Hosted gateway JWT behavior, full REST and Realtime service suites, live Storage, and the production account lifecycle remain pending.
- Rebuilt the debug APK from the final tested Flutter changes. Android eventually reported 29 Home accessibility nodes on default Impeller. A later screenshot captured a black foreground frame with those nodes still available. This supports a display or surface lifecycle problem in the emulator. Renderer comparison is in progress.

### 2026-12-03 23:26:35 SLST — Critical audit Android reproduction and remaining gates

- Captured black frames on Pixel 7 with Impeller enabled and disabled, including a frame where SmartCouple still exposed all 29 Home accessibility nodes. A debug-only TextureView experiment also produced black frames on both foreground resumes and was reverted. Android Settings itself produced a black frame before recovery. This establishes an emulator-wide symptom; the underlying graphics or system failure remains undetermined.
- Rebuilt and installed the standard-renderer debug APK again. A regular guest reboot left the emulator offline. Restarted the same AVD without its quick-boot snapshot using the runtime software GPU override and preserved its data. Android eventually completed boot, and native Settings rendered. SmartCouple still produced a black foreground frame afterward, so the workaround did not resolve the full issue. Physical-device testing and a signed release build remain pending. No release signing configuration was present.
- A read-only production settings check found no configured public support email. Both legal drafts, the proposed lifecycle and the isolated rollout steps are recorded in `LEGAL_PUBLICATION_DRAFTS.md` and `CRITICAL_AUDIT_DEPLOYMENT_PLAN.md`. Confirm operator/contact and retention details for review before approval and publication. Private photo integration, hosted REST/Realtime and Storage verification, and separately approved deployment and live acceptance tests remain open.

### 2026-12-06 SLST — Critical issues verification and startup recovery

- **Revision.** Working branch `new/uii`, base `bc156d9`. Recovery branch `checkpoint/critical-issues-20261206` points at the clean starting revision.
- **Android startup.** `lib/main.dart` now displays the localized startup failure and Retry after 15 seconds if Supabase initialization stalls. Retry shares an in-flight SDK initialization and starts a fresh attempt after a failure. The debug APK built with the standard renderer. An in-place install and cold start on Pixel 7 restored the signed-in Home, with a rendered screenshot and 29 Android UI nodes. This run does not establish the cause of the earlier emulator-wide black frames. Fresh-install, connectivity, expired-session and physical-device coverage remain open. The release build requires the owner-supplied signing configuration in `android/key.properties`.
- **Legal and agreement.** The owner did not confirm the outstanding legal information. The read-only production legal inventory returned zero rows. Both drafts remain unpublished and registration enforcement remains undeployed. Disposable Auth and Mailpit passed agreement rejection, signup, email confirmation, acceptance recording and existing-account sign-in.
- **Departure and deletion.** Added an actual invitation acceptance versus owner departure race in both transaction orders to `supabase/verification/concurrent_memberships.py`. Disposable PostgreSQL verified ownership transfer when acceptance wins and archival with invitation revocation when departure wins. The disposable Edge Runtime handler passed authentication, wrong-password, target substitution, owner transfer, revoked access, retry and archival checks. Hosted gateway behavior and production lifecycle remain unverified.
- **Photos and production.** `CRITICAL_AUDIT_DEPLOYMENT_PLAN.md` now records the fresh migration ledger. The local file at version `20261202000200` is `20261202000200_workspace_photos.sql`. The production catalog has neither photo table nor the departure RPC, and the linked Edge Function inventory is empty. Private Storage integration, Base64 compatibility and photo cleanup still need implementation and testing before deployment approval. No production changes or live test fixtures were applied.
- **Regression.** `flutter pub get` succeeded, Flutter analysis reported no issues, and 92 Flutter tests passed with the existing Expense Save hit-test warning. All nine SQL suites passed in disposable PostgreSQL with service schema stubs, along with membership and Finance concurrency. Hosted REST, Realtime and Storage coverage remain open.
- **Android follow-up.** Backgrounding with Home and reopening the existing task restored 29 UI nodes. For physical-device verification on a dedicated test phone with USB debugging enabled, run `adb devices -l`, then `adb -s <phone-serial> install -r build/app/outputs/flutter-apk/app-debug.apk`. Start with `adb -s <phone-serial> shell am start -W -n com.smartcouple.app/.MainActivity`. Use a phone without SmartCouple for the fresh-install case. Repeat cold and warm launches, background and resume, and relaunch with a dedicated signed-in account, an expired test session, airplane mode, and a throttled connection. Capture `adb -s <phone-serial> logcat -d` locally if a screen stalls. Once owner signing is configured, build with `flutter build apk --release --dart-define-from-file=supabase.local.json` and repeat the matrix on a compatible clean test device.

### 2026-12-06 SLST — Authorized workspace departure rollout

- Applied only `20261129000900_workspace_departure.sql` to production after the owner authorized the rollout. The disposable tests covered both invitation race orders. The isolated dry run proposed exactly one file, its SHA-256 matched the repository copy, and the preflight found zero ownership inconsistencies across three production workspaces.
- Captured schema and data with native PostgreSQL 17.12 through the IPv4 pooler. Backups are outside Git in `db-backups/2026-12-06-pooler-013027`. The data-only dump reported circular foreign keys in expenses and finance settlements. A recovery restore would require a disposable rehearsal with triggers disabled while loading those records.
- Production migration applied from branch `new/uii` at base revision `bc156d9`. Legal publication remains gated on owner-approved content. No agreement or photo migration was included in this rollout.

### 2026-12-06 SLST — Hosted departure, private photos, and account deletion

- **Backend rollout.** Applied only `20261202000200_workspace_photos.sql` and `20261206000100_private_photos.sql` in the photo stage after an isolated dry run and disposable SQL verification. Both photo buckets are private and capped at 512 KiB. Workspace writes use the server-owned fixed object path and validated workspace membership. The client reads existing Base64 until the initial replacement or removal succeeds. Production functions `workspace-photo` v1 and `delete-account` v2 are active with JWT verification enabled.
- **Dedicated hosted tests.** `supabase/verification/hosted_departure.mjs` verified partner and owner departure, last-member archival, private workspace and profile uploads, replacement and removal, rejection of unrelated callers, continued partner access, password validation, rejected target substitution, account deletion, profile-object cleanup and loss of Auth access. A follow-up production inventory found zero dedicated test accounts or archived test workspaces. The hosted photo removal test initially observed a stale object response without cache busting. Flutter downloads now include a fresh cache nonce.
- **App changes.** The existing workspace settings and profile controls now select, preview, replace and remove private images. The photo provider refreshes after workspace broadcasts and subscription. Departure and deletion are enabled by default. Registration checks for the agreement migration before requiring documents and consent. The account form remains usable while that migration is absent. The legal links remain available.
- **Verification.** All ten disposable SQL suites passed, including new photo access tests, plus membership and finance concurrency checks. Disposable Auth, Mailpit and Edge Runtime also passed with a test Storage API response for personal photo cleanup. The production debug APK installed and started on the Pixel 7 emulator. Hosted API tests used dedicated accounts, while end-to-end photo selection through the Android picker and physical-device release verification remain open.
- **Release gates.** The legal drafts still need approval and effective publication before applying `20261203000100_registration_agreements.sql`. The production ledger confirms it is absent. Owner signing is still unconfigured. Branch `new/uii`, base revision `bc156d9`.

### 2026-12-06 SLST — Private photo cache fix and final hosted verification

- A repeat request to a direct Storage URL could return cached workspace photo bytes after the requesting partner left. Deployed `workspace-photo` v2, then applied only `20261206000200_workspace_photo_download_gate.sql` after its isolated dry run and disposable SQL tests. Both photo buckets now deny direct app-role access. The photo function checks current identity or membership on every download and returns a private, no-store response.
- The final hosted test verified the same photo URL is denied after departure, direct Storage is denied even to active members, and a remaining partner receives the update over private Realtime. It also passed profile and workspace upload, replacement and removal, ownership transfer, last-member archival, profile-object cleanup during deletion, and loss of Auth access. Dedicated fixture writes were confined to the test accounts and their workspaces.
- Flutter analyzed cleanly and passed 93 tests, including pre-publication registration. All ten disposable SQL suites and membership and finance concurrency checks passed. The final debug APK built and installed on Pixel 7. The emulator initially returned no accessibility root during the cold transition. The app subsequently showed 29 UI nodes and retained them on foreground resume. Full gallery upload from Android, slow-network and expired-session coverage, and a signed physical-device run remain open.
- A cold launch with emulator Wi-Fi and mobile data disabled rendered 12 app accessibility nodes. Restored the original network settings and cold-started the app again. The final production inventory confirmed all four authorized rollout migrations, agreement migration absent, and zero remaining dedicated accounts, test archives or private photo objects after cleanup. `git diff --check` passed.

### 2026-12-06 SLST - Android-only Supabase cleanup

- Started from `new/uii` at `115843d642be3d5f2c94a0c6b2b9db5be87533af`. The recovery branch is `checkpoint/pre-android-cleanup-20261206`. The final cleanup commit is identified by `cleanup/android-supabase-20261206`.
- Removed the Firebase SDK wiring, Firestore repositories and emulator suite, demo routes and assets, Montserrat, and the Flutter web scaffold. Retained the existing Android UI, French and English, EUR onboarding, app ID, Supabase schema, migrations, functions, and private photo integration. Updated the router, auth interface, workspace and profile screens, locale handling, Gradle, manifests, dependencies and onboarding documentation.
- Migrated the automated coverage to production routes and isolated Supabase fixtures, including Finance editor saves, profile editing, invitation and workspace flows, and Shopping and Calendar writes. Flutter analyze reported no issues, the formatter check was clean, and all 87 tests passed without the previous expense tap warning. All 22 migrations, 10 SQL suites, and both concurrency scripts passed on disposable PostgreSQL.
- The production-configured debug APK built, installed and launched on Pixel 7. Read-only checks opened Home, Finance, Shopping, Calendar and Tasks against the existing session. The comparable APK shrank from 179,167,215 to 171,730,895 bytes. No production records or deployment settings were changed.
- Legal publication, agreement activation, signed physical-device verification and archive retention remain open. Follow-up also includes the French layout overflow seen at 330 px. The [cleanup report](PROJECT_REFERENCE.md#reference-project-cleanup-report) contains the measured results and exact file inventory.

### 2026-12-06 SLST - Native password recovery codes

- Replaced Android browser-based password reset with a six-digit Supabase recovery OTP. Forgot Password and the Account Settings password action open the native French/English verification screen. Registration email confirmation still uses its existing link.
- The recovery route is gated by server verification and uses an in-memory session. The password update ends that session and returns to Sign In with confirmation.
- Flutter analysis passed and all 89 Flutter tests passed. The configured debug APK installed and resumed on Pixel 7. Android resolved the registration confirmation URI and had no handler for the retired recovery URI.
- The [password recovery report](PASSWORD_RECOVERY_FIX_REPORT.md) contains the complete French/English Brevo-delivered HTML template and hosted acceptance checklist. Saving the template and testing actual delivery, old/new passwords, expired and reused codes, and profile/workspace preservation with a dedicated hosted account remain pending.

### 2026-12-06 SLST - Recovery screens and email template rollout

- Added the recovery request instructions, six digit boxes with native editing and paste, and a success screen with Back to Sign In. The recovery session stays out of household routes and ends before confirmation.
- Added the standalone Supabase OTP HTML template and clarified rollout ordering for older link-based APKs. The resend interval and minimum password length can be configured to match the existing Auth project. Registration confirmation remains unchanged.
- Flutter dependency resolution, analysis and all 90 tests passed. The configured debug APK installed and resumed on Pixel 7 after a cold app relaunch. Recovery screens were exercised in widget tests.
- The [implementation report](PASSWORD_RECOVERY_IMPLEMENTATION_REPORT.md) includes the subject, exact Dashboard instructions and dedicated-account acceptance checklist. Publishing the hosted template and verifying live Brevo delivery and password behavior remain open.

### 2026-12-06 SLST - Match the hosted eight-digit recovery code

- A delivered recovery email showed that hosted Supabase issues eight digits. The Android input, paste limit, validation messages and local email template now match.
- Flutter analysis and all 90 tests passed, including eight-digit paste through mocked Supabase verification. The rebuilt APK installed and cold-launched on Pixel 7. Hosted email wording still needs the updated template if it currently says six digits.

### 2026-12-06 SLST - Language selection on authentication forms

- Create Account and Sign In now show French and English buttons above the form. The form switches language in place. Registration stores the selected language for the new profile, and existing accounts continue to use their saved profile language after sign-in.
- Flutter analysis and all 90 tests passed. Widget tests confirmed selection on both forms and preserved typed sign-in text. The debug APK installed and launched on Pixel 7.

### 2026-12-06 SLST - Local audit follow-up

- Updated three regressions to exercise the language pill and picker on Sign In and Create Account. Verified French and English switching, form drafts, keyboard dismissal in the picker, and agreement preservation when returning without changing the legal language. Cleared the optional header child lint.
- Verified all eight authentication screens at 320, 330, 360, 390 and 430 px in both languages, with 1× and 2× text scaling and simulated keyboard insets. Fixed wrapping for long validation messages and the French Articles header overflow at 330 px.
- Verified eight-digit native OTP with local fixtures, including numeric input, focus progression, deletion, paste, code rejection and reuse, cooldown, cancellation, interrupted recovery, password validation, update and session cleanup. The bilingual `{{ .Token }}` email template already matches the eight-digit implementation. Hosted email and account acceptance remain open.
- Dependency resolution, static analysis, all 102 Flutter tests, whitespace checks and the debug APK build passed. The APK installed and returned 29 app accessibility nodes after a cold launch on the original Pixel 7 emulator profile. Android system timeouts prevented signed-out navigation in an isolated emulator profile. The full signed-out flow was verified with local Flutter tests. No production records or deployments were changed.
