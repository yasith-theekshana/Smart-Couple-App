# SmartCouple password recovery fix

6 December 2026

SmartCouple now requests a password recovery code through the existing Supabase Auth project. The native code screen uses the original branding and supports French and English. It displays a masked address, a numeric field with native paste and caret movement, and a 60-second resend countdown. The server can enforce stricter limits. Registration continues to use its existing PKCE email confirmation link.

The app uses `resetPasswordForEmail(email)` without a redirect and `verifyOTP(email: email, token: code, type: OtpType.recovery)`. Both APIs are available in the locked Supabase Flutter 2.18.3 and GoTrue 2.27.3 dependencies. A verified recovery session is kept in memory and excluded from the app's sign-in state. The new-password route requires that session. The app calls `updateUser`, signs out the recovery session, and displays confirmation on Sign In. Restarting the app requires starting recovery again.

## Supabase email template

In the existing Supabase project, open **Authentication → Emails → Reset Password** and paste the subject and entire HTML below. Keep Brevo as the existing SMTP sender. Check that the project's email OTP length is eight digits. Leave the **Confirm signup** template in place.

**Subject**

```text
SmartCouple | Votre code de réinitialisation / Your password reset code
```

**HTML**

```html
<!doctype html>
<html lang="fr">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>SmartCouple | Code de réinitialisation</title>
</head>
<body style="margin:0;padding:0;background:#FFF9E5;color:#1F4E79;font-family:Arial,Helvetica,sans-serif;">
  <table role="presentation" width="100%" cellspacing="0" cellpadding="0" style="background:#FFF9E5;">
    <tr>
      <td align="center" style="padding:32px 16px;">
        <table role="presentation" width="100%" cellspacing="0" cellpadding="0" style="max-width:560px;background:#FFFFFF;border:1px solid #D4AF37;border-radius:16px;">
          <tr>
            <td style="padding:32px 28px 24px;">
              <p style="margin:0 0 20px;font-family:Georgia,serif;font-size:26px;font-weight:bold;color:#1F4E79;">SmartCouple</p>
              <h1 style="margin:0 0 14px;font-family:Georgia,serif;font-size:25px;line-height:1.25;color:#1F4E79;">Réinitialisez votre mot de passe</h1>
              <p style="margin:0 0 20px;font-size:16px;line-height:1.55;">Saisissez ce code à huit chiffres dans l’application SmartCouple pour choisir un nouveau mot de passe.</p>
              <p style="margin:0 0 20px;padding:18px 8px;text-align:center;background:#FFF9E5;border:1px solid #D4AF37;border-radius:8px;color:#1F4E79;font-family:Consolas,monospace;font-weight:bold;font-size:34px;letter-spacing:0.14em;">{{ .Token }}</p>
              <p style="margin:0 0 24px;font-size:14px;line-height:1.55;">Ce code expire et ne peut être utilisé qu’une fois. Gardez-le pour vous. Si vous n’avez pas demandé de réinitialisation, ignorez ce courriel.</p>
              <div lang="en" style="padding-top:20px;border-top:1px solid #D4AF37;">
                <h2 style="margin:0 0 10px;font-family:Georgia,serif;font-size:20px;color:#1F4E79;">Reset your password</h2>
                <p style="margin:0 0 12px;font-size:15px;line-height:1.55;">Enter the eight-digit code above in the SmartCouple app to choose a new password.</p>
                <p style="margin:0;font-size:14px;line-height:1.55;">The code expires and can only be used once. Keep it private. If you didn’t request a reset, ignore this email.</p>
              </div>
            </td>
          </tr>
          <tr>
            <td align="center" style="padding:16px 24px;border-top:1px solid #D4AF37;font-size:13px;color:#1F4E79;">SmartCouple &middot; Sécurité du compte / Account security</td>
          </tr>
        </table>
      </td>
    </tr>
  </table>
</body>
</html>
```

## Verification

- Flutter analysis reported no issues. All 89 Flutter tests passed. The recovery tests use mocked Supabase HTTP responses and cover generic requests, code paste, incorrect, expired and reused code responses, resend cooldown, guarded routes, mismatched passwords, and local session cleanup. Existing registration confirmation tests also passed.
- The production-configured Android debug APK built, installed in place and resumed on Pixel 7. Android resolves the registration confirmation URI to SmartCouple and reports no activity for the retired recovery URI.
- Brevo delivery and password change on a dedicated hosted account remain pending. The APK smoke check used the existing emulator session and made no recovery request.

### Live acceptance

The hosted template must be saved by the project owner before a Brevo email can contain the code. This change did not update the hosted template or any account. Once the template is saved, use an authorized dedicated account and test mailbox.

1. Record the test profile and workspace so they can be compared after recovery.
2. Request a code in Forgot Password. Confirm that the Brevo email contains the eight digits and that the app stays in the native code flow.
3. Try a wrong code, then test an expired code and a previously consumed code. Check that each attempt stays on the verification screen. Request a fresh code when needed.
4. Verify a fresh code, confirm that only the new-password form opens, and set a new password. Check that the app returns to Sign In with confirmation.
5. Confirm that the old password fails, the new password works, and the original profile and workspace remain available.
6. Repeat verification and close the app before saving a new password. Reopen it and check that the recovery session did not survive the restart.
