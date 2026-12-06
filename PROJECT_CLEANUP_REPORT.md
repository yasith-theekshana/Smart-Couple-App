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
