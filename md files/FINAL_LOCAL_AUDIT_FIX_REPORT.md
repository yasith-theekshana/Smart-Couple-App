# SmartCouple final local audit fix report

6 December 2026 · Android `com.smartcouple.app` · version `1.0.0+1`  
Branch `new/uii`, starting revision `7156ca13a9d3811c5147235b8ff9729307476566`. The branch advanced to `7da8ae1` during the run, and final verification includes the current working-tree fixes.

The local audit fixes are implemented. All 102 Flutter tests passed, static analysis reported zero findings, and the Android debug APK built and installed. Release acceptance still requires hosted email verification, approved legal publication and agreement activation, a retention decision, and signed physical-device testing.

## Original findings and resolution

| Finding | Root cause and resolution |
| --- | --- |
| Create Account viewport test at 320 px failed | The test expected `ENGLISH (EN)` and `FRANÇAIS (FR)` inside the registration form. It now opens the language pill, selects French in the picker, and uses the picker’s back control to return. |
| Create Account tall-phone viewport test failed | The test had the same stale inline-button expectations. It now follows the same picker route at 412 px and verifies the returned registration form. |
| Supabase routing and default-French test failed | The test tapped the removed inline language buttons on Sign In and Create Account. It now exercises the actual picker route in both directions and checks locale, draft fields, keyboard visibility and registration agreement state. |
| Authentication header lint | The row used an explicit null check and assertion to add an optional child. Dart’s `?languageSelector` collection element implements the same conditional inclusion. |
| French overflow at 330 px | The earlier production-layout report was reproduced on `/articles` as a 6.6 px overflow. The unbounded title left too little width for the back label. The header now bounds and wraps its title and lets the back label wrap. The bilingual production-route test now includes 330 px. |
| Authentication validation text at accessibility sizes | A French email validation message was truncated on narrow screens at 2× text scaling. The app form field and recovery-code field now render validation messages as wrapping text. |
| Hosted eight-digit recovery acceptance | The checked-in bilingual template and native OTP implementation were verified locally. Hosted template configuration and live recovery remain open. |

## Language selector and responsive layout

- French remains the signed-out default. Choosing French or English updates the picker immediately and the underlying form uses the selection on return. The signed-out override lasts for the running app session. Signed-in users continue to use the saved profile preference. Registration continues to send the selected preference in account metadata.
- The routing test verifies that Sign In preserves both credential fields and Create Account preserves all four fields. The test verifies that the keyboard is visible while editing and dismissed in the picker, and that opening, selecting and returning keeps the user in the originating authentication flow.
- Returning without changing the language preserves the checked registration agreement. A different language clears it so the user can agree to the legal text displayed in that language. Consent still records document versions and the agreement language.
- The authenticated route smoke test also covers Home, Finance, Shopping, Calendar, Tasks, Workspace, Workspace Settings, Account Profile, and Articles at 330 and 390 px in both languages.

| Authentication layout variable | Coverage |
| --- | --- |
| Screens | Welcome, Sign In, Create Account, Forgot Password, Recovery Code Verification, Create New Password, Password Reset Success, Language Picker |
| Viewports | 320, 330, 360, 390 and 430 logical px wide, 640 logical px tall |
| Languages and accessibility | French and English, 1× and 2× text scaling, zero and 270 px simulated keyboard insets |
| Checks | Render exceptions, scroll reachability and hit testing of fields and actions, the agreement control, language pill and choices, and full rendering of email and recovery-code validation messages |
| Result | All 320 screen configurations passed. The keyboard-inset matrix uses Flutter widget tests. |

## Eight-digit recovery

- The native screen uses a single numeric editing buffer for eight visible boxes. Tests cover the highlighted position advancing, deletion through the native editing buffer, full paste with a separator, and incomplete-code validation.
- Tests cover incorrect code messaging, expired and reused code responses, the resend countdown and disabled action during cooldown, duplicate request prevention, and cancellation from code entry.
- Tests confirm the recovery session stays out of household routes and local session storage. A fresh repository after interruption requires verification again.
- Tests cover minimum length, password confirmation, the mocked password update, session cleanup, the success screen and return to Sign In. The repository still verifies via Supabase `verifyOTP` with `OtpType.recovery`.
- The authentication suite also covers signup, email-confirmation handoff and callbacks, legal document versions, login, restoration, logout, profile language, workspace onboarding and partner invitations. The new account-deletion widget test verifies cancellation, an empty password, a mocked wrong password, a successful response and local sign-out.

## Verification

| Command | Result |
| --- | --- |
| `flutter pub get` | Passed. Dependency versions were retained. |
| `flutter analyze --no-pub` | Passed. Zero findings. |
| `flutter test --no-pub --reporter expanded` | **102 passed, 0 failed.** |
| `git diff --check` | Passed. |
| `flutter build apk --debug --no-pub --dart-define-from-file=supabase.local.json` | Passed. Output at `build/app/outputs/flutter-apk/app-debug.apk`. |
| `adb -s emulator-5554 install -r` | Passed on the Pixel 7 emulator. |
| Android cold startup | Passed on the existing emulator profile. ADB reported `LaunchState: COLD`, SmartCouple held window focus, and its rendered screen exposed 29 accessibility nodes. |

Signed-out navigation in the temporary emulator profile could not be completed. Android initially timed out while switching profiles and later displayed a system-process “isn't responding” dialog. The emulator returned to the original profile, the temporary profile was removed, and the subsequent cold launch passed. Signed-out navigation through all eight screens passed in the Flutter suite.

## Hosted recovery template and release acceptance

The final [French and English email template](../supabase/templates/password_recovery_otp.html) uses `{{ .Token }}` and tells the recipient to enter eight digits. The checked-in file already matches the app.

If the hosted Reset Password template still describes six digits or sends a reset link, first make the OTP-enabled app available to the accounts affected by the change. Review the project's email OTP length, resend interval and password policy so they match the installed build. In the Supabase Dashboard, open **Authentication → Email Templates → Reset Password**, set the subject to **SmartCouple | Votre code de réinitialisation / Your password reset code**, and paste the linked HTML into the body. Keep the existing Brevo SMTP configuration and the registration confirmation template. The [recovery implementation report](PASSWORD_RECOVERY_IMPLEMENTATION_REPORT.md) records the app’s configuration keys and the detailed acceptance steps.

Before release, use dedicated hosted accounts to verify live registration confirmation and Brevo delivery, incorrect and expired codes, replay rejection, old-password rejection, new-password sign-in, and preservation of the account's profile and workspace. Approve and publish the legal documents, verify agreement activation, decide archive retention, then complete owner-signed physical-device testing and the two-account household and private-photo matrix. Production records, configuration and deployments were outside this local pass.

## Modified files

- [Shared form field](../lib/core/widgets/design_system.dart) and [authentication screens](../lib/features/authentication/presentation/auth_screens.dart)
- [Articles header](../lib/features/articles/presentation/article_cards.dart)
- [Welcome and auth form tests](../test/welcome_screen_test.dart), [Supabase authentication tests](../test/supabase_auth_test.dart), and [production route tests](../test/widget_test.dart)
- This report and [project status](STATUS.md)
