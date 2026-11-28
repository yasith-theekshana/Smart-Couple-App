# SmartCouple project status

Updated 29 November 2026

## Current milestone

**Supabase migration Step 03 is implemented. Live email verification is pending.** The existing sign-up, sign-in, verification, and password recovery screens now use Supabase Auth. The app restores regular sessions, observes refresh and logout events, and blocks authenticated navigation until the email is confirmed. The signed-in screen shows account identity and logout. French is the default and English remains available. The Android application ID is `com.smartcouple.app`.

The Project URL and Publishable Key are supplied through Dart defines. The local configuration file, `supabase.local.json`, is Git-ignored. Missing or invalid configuration and initialization failures show localized startup messages. See the [README](README.md#local-development) for development and release commands.

## Verification

| Check | Latest result |
| --- | --- |
| `flutter pub get` | Succeeded |
| `flutter analyze` | Passed with no issues |
| `flutter test` | All 24 tests passed, including six new Auth repository and route tests |
| Android debug build | Built, installed, and launched on `emulator-5554` |
| Android auth links | Both confirmation and recovery URIs resolved to SmartCouple. Malformed callbacks showed the localized error screen, including a recovery callback on cold start. |
| Supabase cloud Auth | Settings returned HTTP 200 with email auth and signups enabled and email confirmation required. A live login request with invalid credentials returned HTTP 400 and issued no session. |
| Live account and email flows | Successful sign-up, email confirmation, login, session restoration, logout, and recovery still need an authorized test mailbox and dashboard verification. |
| Firebase startup | The packaged Android manifest excludes Firebase's automatic initialization provider |

## Repository and backend

- The active local branch is `migration/supabase`. Step 02 and Step 03 changes are uncommitted.
- The local backup branch `backup/firebase-before-supabase` at `446ce17` preserves the Firebase implementation and its cloud-only startup configuration.
- Firebase Auth remains available to legacy tests. Normal startup and account actions use Supabase. The Firestore-backed profile and workspace features remain outside the active Supabase flow.
- No changes were pushed. No Supabase tables or database migrations were deployed.

## Dashboard and remaining work

1. Confirm that the existing Supabase project's redirect allowlist contains `com.smartcouple.app://auth/confirm` and `com.smartcouple.app://auth/recovery`. Keep email confirmation enabled.
2. Confirm the custom SMTP settings. Supabase's built-in sender is limited to authorized project team addresses. The [dashboard setup](README.md#supabase-auth-dashboard-setup) documents Brevo Free as an option for external recipients.
3. Use an authorized mailbox to verify the complete Android account lifecycle, then verify delivery to an external recipient separately.
4. Wait for approval before migrating the profile and workspace data layer. Partner invitations and the production dashboard remain pending.
