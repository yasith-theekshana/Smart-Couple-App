# SmartCouple OTP password recovery implementation

6 December 2026

Brevo was delivering the reset email, but its recovery link opened an untitled browser tab on Android. SmartCouple now keeps recovery in the app. Registration continues to use the existing Supabase confirmation link.

## Screens and security

1. **Forgot Password** includes email validation, instructions, a Send Verification Code action, and a link back to Sign In. It calls `resetPasswordForEmail` without a callback URL. The pending request disables repeated taps, and the response stays generic for unknown addresses.
2. **Verify Recovery Code** shows the masked address and eight digit boxes. One native Android editing buffer drives all eight boxes, so the active box advances as the user types and backspace, whole-code paste, and OTP autofill work across the code. Users can resend, change their address, or cancel. Supabase checks the code with `verifyOTP(email: …, token: …, type: OtpType.recovery)`.
3. **New Password** opens only after Supabase returns a verified recovery session. It includes password confirmation, visibility controls, and minimum-length validation. Supabase enforces the project password policy and updates the password through `updateUser`.
4. **Password Reset Successful** shows a success icon, confirmation, and a Back to Sign In button. The recovery session ends before this screen opens.

The repository keeps recovery state in memory and suppresses household navigation while recovery is active. An app restart during recovery requires starting again. Supabase controls OTP expiration, one-time use, and server-side rate limits. The Android app keeps its registration confirmation handler. The existing hosted redirect allowlist was left in place for older builds.

The locked versions are Supabase Flutter 2.18.3 and GoTrue 2.27.3. No project credentials or verification codes are needed in the implementation or test fixtures beyond synthetic values.

## Configure the existing Supabase project

1. In project `rcloiccaojcbohrfcjxx`, review the email OTP length, the Auth resend interval and the password policy. Confirm eight-digit email codes. The app uses 60 seconds and eight characters by default, based on the existing app settings. If the hosted values differ, set `SUPABASE_RECOVERY_RESEND_SECONDS` and `SUPABASE_RECOVERY_PASSWORD_MIN_LENGTH` in `supabase.local.json` and rebuild. The app does not set a code expiration time. Supabase still enforces any additional password rules and rate limits.
2. Make the OTP-enabled Android APK available to users before switching the email. Older link-only builds need the updated APK once Reset Password sends a code. Keep the existing redirect allowlist and registration confirmation template during the rollout.
3. In **Authentication → Email Templates → Reset Password**, set the subject to **SmartCouple | Votre code de réinitialisation / Your password reset code**.
4. Paste the entire [HTML template](../supabase/templates/password_recovery_otp.html) into the email body and save it. It uses `{{ .Token }}`, with French first and English second. Keep the configured Brevo SMTP sender.

## Verification

- `flutter pub get`, `flutter analyze --no-pub`, `flutter test --no-pub`, and `git diff --check` passed. All 90 Flutter tests passed.
- Widget tests rendered the recovery screens with mocked Supabase responses and verified email and code validation, whole-code paste, blocked direct reset and Home navigation, password mismatch, successful update, the success screen, Back to Sign In, and cancellation. Repository tests covered generic requests, duplicate requests, cooldown, invalid or expired responses, consumed codes, and recovery-session cleanup.
- The production-configured debug APK built and installed in place on Pixel 7. The first launch after install reported an unresponsive activity while the Android update overlay was present. A cold app relaunch succeeded and SmartCouple resumed in the foreground. The device smoke check left its existing account intact.
- The hosted resend interval and password policy were not independently verified. The test suite used isolated responses and did not change production user records.

### Dedicated hosted acceptance

The hosted template and actual Brevo delivery remain unverified in this implementation pass. Save the template, then use a dedicated account with an accessible test inbox. Enter its codes and passwords directly in the emulator.

1. Record the test profile, workspace, and partner membership before changing the password.
2. Request a code from Forgot Password. Confirm the received Brevo email shows the branded eight-digit code.
3. Try an incorrect code, an expired code after the configured lifetime, and a previously consumed code. Confirm each attempt stays on the verification screen.
4. Verify a fresh code, enter and confirm the new password, and reach the success screen. Select Back to Sign In.
5. Confirm the previous password is rejected, the new password works, and the test profile, workspace, partner membership, and household records remain available.
6. Repeat with a fresh code and restart before saving a password. Check that the recovery session did not survive.

## Files updated

- Authentication routing in `lib/app/router/app_router.dart`
- Supabase recovery state and screen implementation in `lib/features/authentication/`
- French and English translations in `lib/l10n/`
- Recovery regressions in `test/supabase_auth_test.dart`
- Email template in `supabase/templates/password_recovery_otp.html`
- This report and the project status in `md files/`
