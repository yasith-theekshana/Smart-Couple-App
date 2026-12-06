# SmartCouple audit report

**Audit date:** 6 December 2026, Asia/Colombo  
**Revision:** `7156ca13a9d3811c5147235b8ff9729307476566` on `new/uii`  
**Application:** SmartCouple for Android, `com.smartcouple.app`, version `1.0.0+1`

## Release decision

**The current build is suitable for continued debug testing. Hold public release.** The APK builds and starts on the Android emulator. The current test suite fails three cases after the language selector changed, and static analysis reports one lint. Release signing is unconfigured in this checkout. Legal publication, hosted recovery acceptance, archive retention, and signed physical-device testing remain open.

The audit covers the Android build and startup, authentication and localization, household features, and the repository's Supabase schema, Storage, Edge Functions, and rollout records. The worktree was clean at the start. This audit adds only this report. Hosted status below comes from dated project evidence wherever no fresh production check was performed.

## Current verification

| Check | Result |
| --- | --- |
| `flutter test --no-pub --reporter expanded` | **87 passed, 3 failed.** All 90 tests ran. |
| `flutter analyze --no-pub` | **1 info-level finding** at `auth_screens.dart:948`. No errors or warnings were reported. |
| `flutter build apk --debug --no-pub --dart-define-from-file=supabase.local.json` | **Passed** for the current language selector build. |
| Android install and cold launch | **Passed** on Pixel 7 emulator `emulator-5554`. ADB confirmed SmartCouple's `MainActivity` was the resumed foreground activity. This check covers startup and foreground state. |
| Git and local configuration | `git diff --check` passed. `supabase.local.json` exists locally and is untracked. The release-signing properties file is absent. |
| Hosted Supabase and SQL | Reviewed the migration inventory and recorded rollout results. SQL, REST, Realtime, and concurrency results below are from prior project runs. No fresh hosted calls, writes, or deployments were performed during this audit. |

## Findings by priority

| Priority | Finding | Evidence required to close |
| --- | --- | --- |
| Release blocker | **Release signing and physical-device acceptance are open.** Gradle expects owner-supplied signing via `android/key.properties`, which is absent locally. This audit used a debug APK on an emulator. | Build a signed release and verify fresh install, upgrade, startup, sign-in, background/resume, offline and slow connectivity, expired sessions, and gallery selection on a physical Android device. |
| Release blocker | **Legal publication and registration agreement enforcement are open.** The latest recorded hosted inventory found no effective legal revisions and the agreement migration absent. A passing pre-publication registration test confirms the app deliberately permits signup before rollout. | Approve the French and English revisions, confirm operator and support details, publish the effective documents, and verify the agreement rollout for new and existing accounts. |
| High | **Three automated tests still target the old language controls.** The two Create Account viewport tests expect inline English and French options. The Supabase routing test taps the old inline buttons on the authentication forms. The options now appear on the language picker route. | Open the pill in tests for both forms, select a language, return, and verify locale, entered field values, keyboard behavior and, on registration, agreement state. Rerun the full suite. |
| High | **Hosted password recovery acceptance is incomplete.** The app and repository template match the observed eight-digit code. Mocked verification and navigation tests passed. The hosted template's current wording and a complete hosted reset against a dedicated account remain unverified. | Verify the deployed template and Brevo delivery, then exercise valid, expired and reused codes, unchanged account data, rejection of the old password, and sign-in with the new password. |
| Medium | **Workspace archive retention remains open.** Prior hosted fixtures verified last-member archival and fixture cleanup. The project still records archive retention as unfinished. | Confirm the retention period and verify purge scheduling, authorization, and cleanup for archived workspace data. |
| Medium | **Photo access has historical backend acceptance.** Prior hosted tests covered membership revocation and remaining-partner access. The full Android gallery flow and cross-device behavior remain open. | Verify profile and workspace image selection, cancellation, upload, replacement, removal, and partner refresh on real devices. |
| Medium | **Narrow French layout overflow was previously reported at 330 px.** This run's two failing registration layout tests stopped at assertions for the old UI, so they did not re-establish full coverage for the updated form. | Recheck both languages at 330 px and with large text and the keyboard open. Record the affected screen if the earlier overflow still occurs. |
| Low | **Authentication header lint.** `use_null_aware_elements` flags the optional selector widget in the header. | Use a null-aware collection element and run static analysis again. |

## Feature coverage

| Area | Evidence | Remaining acceptance |
| --- | --- | --- |
| Sign-in and registration | Repository and routing tests cover signup validation, profile language metadata, registration legal states, verification handoff, and session guards. The latest selector changes leave three stale test assertions or actions. | Confirm both picker routes and form preservation in fresh tests. Verify a new hosted signup through inbox confirmation and first sign-in. |
| Password recovery | Tests passed for code entry and paste, route gating, recovery session isolation, duplicate request handling, and return to sign-in. The checked-in email template uses the eight-digit token. | Complete the hosted dedicated-account matrix above. |
| Profiles and workspaces | Automated tests cover profile loading and updates, workspace creation, and invitation and routing flows. Earlier hosted checks covered departure, transfer of ownership, archival and deletion. | Run the signed app through two-device membership and account-lifecycle scenarios. |
| Finance | Passing tests cover expenses and payments, allocation, debts, totals, overspending, shared transactions, and missing backend migrations. Prior finance SQL and concurrency checks passed. | Verify signed-device writes and partner refresh under slow connectivity. |
| Shopping, Tasks and Calendar | Passing tests cover shopping lists, quick-add failure recovery, task filters and editing, calendar views, and representative Shopping and Calendar writes through mocked Supabase requests. | Verify live partner synchronization and retry behavior on two devices. |
| Articles and administration | Article reading-time tests passed. The repository includes article publication, administrative data, and legal schema. The independent admin site is outside this checkout. | Verify the current admin deployment and the publish-to-mobile workflow for both locales. |
| Storage, Realtime and data isolation | The repository contains 22 migrations and 10 SQL verification suites. The prior cleanup run passed all 22 migrations, all 10 suites, and both concurrency scripts. A later recorded photo rollout verified gated downloads and private Realtime with dedicated accounts. | Re-run the disposable backend suite for a release candidate and compare the approved production migration ledger and function versions. |

## Release acceptance order

1. Restore the three language selector regressions in the test suite and clear the analyzer finding.
2. Publish the approved legal documents, verify registration enforcement, and confirm archive retention.
3. Complete live email confirmation and eight-digit recovery with dedicated accounts.
4. Build and test the signed Android release on a physical device, then complete the two-account household and private-photo checks.
5. Record the signed artifact version, deployed migrations and function versions, and final test results.

## Repository evidence

- [Current language selector and analyzer location](../lib/features/authentication/presentation/auth_screens.dart)
- [Authentication form viewport tests](../test/welcome_screen_test.dart) and [Supabase authentication tests](../test/supabase_auth_test.dart)
- [Android signing configuration](../android/app/build.gradle.kts)
- [Recovery email template](../supabase/templates/password_recovery_otp.html) and [recovery implementation report](PASSWORD_RECOVERY_IMPLEMENTATION_REPORT.md)
- [Dated project verification and rollout history](STATUS.md) and [backend verification scripts](../supabase/verification/)
