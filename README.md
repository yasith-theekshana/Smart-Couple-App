# SmartCouple

SmartCouple is an Android app for couples to manage household responsibilities together. Step 01 provides the Flutter application shell with English and French localization.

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
flutter build appbundle --release --dart-define-from-file=supabase.local.json
```

Build automation can generate the same file or pass each value with `--dart-define`. Dart defines are compiled into the app. Use the publishable client key and keep secret keys, service-role keys, and database passwords off the client.

Normal startup initializes the configured Supabase cloud client. French is the default. Confirmed members open **Home**, where the workspace card opens the existing couple workspace. Verified users without a workspace see incoming invitations or workspace creation. **Account settings** contains profile editing and sign-out.

Finance, Shopping, Tasks, and Calendar use the configured Supabase project. The normal build enables them automatically. Apply the repository migrations to a disposable development project before opening these screens. The Tasks room categories, shared assignments, and recurrence require `20261202000100_task_categories_and_recurrence.sql`.

Account settings send password changes through the verified email recovery flow. Add `PRIVACY_POLICY_URL`, `TERMS_URL`, and `SUPPORT_URL` to the same Dart configuration only when the project owner has supplied the official HTTPS destinations.

The relationship article library reads published rows from `relationship_articles`. Set `ENABLE_RELATIONSHIP_ARTICLES=false` to hide it. Workspace departure and account deletion are enabled by default and use the corresponding migration and `delete-account` function. For a development backend without those dependencies, set `ENABLE_WORKSPACE_DEPARTURE=false` and `ENABLE_ACCOUNT_DELETION=false`. Profile and workspace photos use private Storage and require the two photo migrations and the `workspace-photo` function. See the [database guide](supabase/README.md).

The administrator website that publishes relationship articles is an independent project, Smart-Couple-Admin-Panel, with its own repository. This repository contains only the mobile app and the shared Supabase backend. The website's backend contract is in [ADMIN_PANEL_INTEGRATION.md](ADMIN_PANEL_INTEGRATION.md).

Partner invitations are in-app. The owner enters an email address, and the intended recipient sees the invitation after verifying that address in SmartCouple. No separate invitation email is sent.

## Supabase Auth dashboard setup

In the existing Supabase project, set the following before testing email flows.

1. Under **Authentication → Sign In / Providers**, enable **Allow new users to sign up**. Open **Email**, enable the provider, keep **Confirm email** enabled, and set the minimum password length to at least eight characters to match the app.
2. Under **Authentication → URL Configuration → Redirect URLs**, add both exact URLs below.

   ```text
   com.smartcouple.app://auth/confirm
   com.smartcouple.app://auth/recovery
   ```

   Keep the Site URL set to the project's legitimate fallback URL. The app supplies the exact callback for each request. Keep the built-in **Confirm signup** and **Reset password** templates under **Authentication → Emails** using `{{ .ConfirmationURL }}`, which goes through Supabase verification before redirecting. Open the newest email link on the same Android installation that requested it. The PKCE verifier is stored on that installation. A resend or another email flow can supersede an earlier link.
3. For external recipients, configure **Authentication → Emails → SMTP Settings** to use a custom SMTP server. Supabase's built-in sender is limited to pre-authorized project team email addresses and is subject to low delivery limits. An administrator needs to confirm the current SMTP and redirect allowlist in the dashboard.
4. One free option is [Brevo Free](https://help.brevo.com/hc/en-us/articles/208580669-FAQs-What-are-the-limits-of-the-Free-plan), which offers up to 300 emails per day. In Brevo, verify the sender address, authenticate the sending domain where available, and create a transactional SMTP key. In Supabase, turn on **Enable custom SMTP**, set the sender name to SmartCouple and the sender email to the verified address, then enter host `smtp-relay.brevo.com`, port `587`, the Brevo SMTP login, and the SMTP key as the password. Keep those SMTP credentials in the dashboard and leave click tracking off for auth links. [Brevo SMTP settings](https://help.brevo.com/hc/en-us/articles/7924908994450-Send-transactional-emails-using-Brevo-SMTP) · [Supabase custom SMTP](https://supabase.com/docs/guides/auth/auth-smtp) · [Supabase redirect URLs](https://supabase.com/docs/guides/auth/redirect-urls)

With an authorized test mailbox, register on Android, open the confirmation email on that emulator, sign out, sign back in, and relaunch to check session restoration. Then sign out, request a password reset, open the recovery link, update the password, and sign in again. Verify external-user delivery separately with a mailbox outside the project team.

## Firebase migration boundaries

- `features/authentication/application/supabase_auth_repository.dart` backs the active authentication scope. `auth_repository.dart` retains the Firebase implementation and its provider for legacy integration tests. Auth screens still map legacy Firebase errors.
- Supabase profile code reads and updates the caller's `profiles` row and invokes `ensure_my_profile()` if the row is missing. The profile email comes from the Auth session. The Firestore profile path remains available for legacy tests.
- `features/couple/application/workspace_providers.dart` and `features/couple/data/couple_workspace_repository.dart` retain Firestore workspace operations.
- The Android application ID stays `com.smartcouple.app`. Firebase SDK packages and project files support the legacy tests. The Android manifest disables native Firebase auto-initialization for the migration branch.

## Supabase database foundation

The Step 04 migration, SQL verification commands, and approval-gated deployment instructions are in the [database guide](supabase/README.md).

## Legacy Firebase integration tests

With an Android emulator running, explicitly select an integration test and start the Firebase emulators with the `demo-smart-couple` project. The test entry points configure their own Firebase instances.

```sh
firebase emulators:exec --project demo-smart-couple --only auth,firestore "flutter test integration_test/firebase_workspace_test.dart -d emulator-5554 --no-uninstall"
```

The same command can target `integration_test/firebase_auth_test.dart` or `integration_test/firebase_profile_test.dart`.

## Application structure

Edit the ARB files in `lib/l10n/` to update translations. Flutter generates the Dart localization files during a build, or you can regenerate them with `flutter gen-l10n`.

Application composition, routing, and themes live in `lib/app/`. Shared code lives in `lib/core/`, and screens and feature logic live in `lib/features/`. Add application, domain, and data layers as each feature needs them.
