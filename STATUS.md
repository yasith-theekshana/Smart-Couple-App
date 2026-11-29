# SmartCouple project status

Updated 29 November 2026

## Current milestone

**Supabase Step 07 is deployed.** The user reported that invitation creation and acceptance worked. A read-only production query confirmed one accepted invitation tied to a verified partner in a two-member workspace. The fresh test address supplied for follow-up had no registered account or active invitation when checked. Invitations are in-app. Supabase Auth sends the separate email confirmation.

**Email confirmation handoff updated.** The verification screen now offers a direct route to sign-in with the pending email prefilled when the browser handled confirmation. Supabase still verifies the email before granting access. End-to-end confirmation with a fresh inbox and automatic callback remains pending.

**Verified members now land on the SmartCouple dashboard after sign-in and session restoration.** It uses the existing welcome header, shortcut cards, and bottom navigation. The workspace card shows the real workspace, member count, and partner when available. The account avatar opens account settings. Owners can invite a partner while their workspace has an open seat. Finance, shopping, tasks, and calendar shortcuts are visible and disabled until the household feature flag is enabled.

**Steps 08–12 are in progress.** The workspace dashboard and the finance, shopping, tasks, and calendar screens are available behind the `ENABLE_HOUSEHOLD_MODULES` Dart define. A disposable Supabase stack applied the five new migrations through `20261129000700`. The household SQL suite passed, covering member writes, outsider isolation, anonymous access, protected audit fields, and assignment restrictions. Full REST, Realtime, concurrency, and live two-account checks remain pending. Steps 13–15 remain open.

**Supabase Step 06 is implemented.** Verified users load their profile and membership before seeing workspace onboarding or the real overview. Workspace creation uses the existing atomic RPC and defaults to EUR. Account settings holds profile editing and logout. Demo household routes are excluded. Production records the owner-only settings migration `20261129000100`.

**Supabase Step 05 is implemented and verified on Android.** The profile remains available in account settings. The app loads the caller's production profile by Auth UUID and initializes a missing profile through `ensure_my_profile()`. It supports username and language edits, retry, and logout. Email comes from Supabase Auth.

**Supabase Step 04B is deployed.** Production project `rcloiccaojcbohrfcjxx` records migration `20261129000000`. The foundation adds profiles, private couple workspaces, and workspace membership with row-level security. See the [database guide](supabase/README.md) for the schema and verification commands.

**Supabase migration Step 03 is implemented. Live email verification is pending.** The existing sign-up, sign-in, verification, and password recovery screens use Supabase Auth. The app restores regular sessions, observes refresh and logout events, and blocks authenticated navigation until the email is confirmed. French is the default and English remains available. The Android application ID is `com.smartcouple.app`.

The Project URL and Publishable Key are supplied through Dart defines. The local configuration file, `supabase.local.json`, is Git-ignored. Missing or invalid configuration and initialization failures show localized startup messages. See the [README](README.md#local-development) for development and release commands.

## Verification

| Check | Latest result |
| --- | --- |
| `flutter pub get` | Succeeded |
| `flutter analyze` | Passed with no issues on the final verification run |
| `flutter test` | All 29 tests passed, including the browser confirmation handoff, Home after workspace creation and invitation acceptance, Home after session restoration, and logout isolation |
| Android debug build and launch | APK built with the existing Supabase configuration and the household modules disabled, then installed and launched on `emulator-5554` |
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
- Production has the database foundation, owner-only workspace settings, and partner invitation migrations. The new household migrations remain local. No changes were pushed.

## Dashboard and remaining work

1. The project owner reports that the confirmation and recovery URLs are allowlisted and that Brevo custom SMTP is configured. The public settings endpoint confirmed email auth, signups, and required email confirmation. Verifying delivery and email links requires an inbox interaction. See the [dashboard setup](README.md#supabase-auth-dashboard-setup).
2. Retry with a fresh confirmation link opened on the same Android installation. If Brevo rewrites the link and the failure persists, use a sender that can leave transactional links intact. Then verify password login, session restoration, logout, recovery delivery, and login with the new password.
3. Verify production invitation creation and acceptance with two authorized accounts, including any email-verification inbox steps.
