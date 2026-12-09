# SmartCouple direct APK release test report

6 December 2026 · Branch `new/uii` · Application `com.smartcouple.app` · Version `1.0.0+1`

**Status: release preparation.** The current app and disposable database checks passed. The release APK, physical-device acceptance, and public distribution verification are pending.

## Verified

| Check | Evidence |
| --- | --- |
| Flutter dependencies, analysis and tests | `flutter pub get` succeeded, `flutter analyze` reported zero findings, and all 102 tests passed. `git diff --check` passed. |
| French and English layout | The [local audit](../md%20files/FINAL_LOCAL_AUDIT_FIX_REPORT.md) verified 320 authentication screen configurations. The same test matrix passed again. |
| Disposable database | PostgreSQL 17.12 on loopback applied all 22 migrations, passed all 10 SQL suites, and passed both concurrency scripts. The harness supplied local Auth, Storage and Realtime schema fixtures. |
| Disposable Auth and mail | Native Supabase and Mailpit passed signup email delivery, link confirmation and PKCE exchange. The checked-in recovery template delivered an eight-digit code. A wrong code and reuse were rejected, the new password worked, and the old password was rejected. The agreement REST suite rejected missing, unchecked and stale consent and accepted current fixture revisions. |
| Disposable household services | Finance REST passed 44 checks. Partner invitation REST and race tests passed. Household REST passed authenticated CRUD, outsider and anonymous isolation, assignment validation, two-member private Broadcast and concurrent budget uniqueness. |
| Disposable Edge Functions and Storage | The actual deletion handler passed password and identity checks, owner transfer, final-member archival, cleanup and retry rejection. The actual photo handler passed profile upload, owner read, shared workspace read, removal, direct Storage denial and former-partner revocation. Both handlers ran on direct loopback Edge Runtime ports because the disposable CLI gateway did not expose the function route. |
| Production client | Local build configuration points to `https://rcloiccaojcbohrfcjxx.supabase.co` with a Supabase publishable key. The build define file contains the URL and publishable-key fields. A source scan found no Firebase or service-role key markers in runtime app source and assets. |
| Hosted Auth | Public settings returned email authentication and signup enabled, with email confirmation required. This verifies settings only. |
| Hosted legal and app administration API | Privacy Policy and Terms returned no effective document. The registration-agreement RPC returned HTTP 404. The APK release settings endpoint responded, and the announcements endpoint required authentication. |
| Production access checks | The anonymous workspace request and unauthenticated photo function request returned HTTP 401. The deletion function rejected GET with HTTP 405. These checks do not establish deployed function versions or authenticated Storage behavior. |

## Pending acceptance

| Area | Remaining evidence |
| --- | --- |
| Hosted signup, login, recovery and restore | Fresh dedicated accounts, live confirmation and eight-digit OTP delivery, old-password rejection, new-password sign-in, session restoration and logout. |
| Account and household | Verify both partners on the signed build through workspace creation and invitation, profile and workspace photos, Finance, Shopping, Tasks, Calendar, sync, workspace departure and deletion. Verify articles, announcements, language and settings. |
| Legal and retention | The owner deferred legal publication, agreement enforcement and destructive archive retention. |
| Hosted catalog and Admin Panel | Authorized read-only migration history, bucket privacy and policies, Edge Function inventory and versions, plus authenticated Admin Panel acceptance. |
| Release artifact | Confirm existing signing identity or owner custody for a new key, build the universal release APK, verify signing certificate and manifest, record minimum Android version, supported ABIs, size and SHA-256, then check the packaged artifact for privileged credentials. |
| Physical handset and download | Perform a fresh install from the approved public HTTPS URL on a physical Android device. Verify the download without an account and compare its checksum. Exercise startup, authentication, recovery, gallery, shared features and restart. |

## Signing key custody

The maintainer should use the existing release key for updates. If this is the first release, the owner should retain the new keystore outside the repository and keep an encrypted backup in at least one separately controlled location. Store the passwords in the owner’s password manager, separate from the keystore backup. Record the alias and public certificate SHA-256 separately and verify the backup can be opened. The application uses the repository’s ignored `android/key.properties` configuration. The delivery folder only receives the signed APK and its verification material. [Android app signing](https://developer.android.com/studio/publish/app-signing) · [APK signature verification](https://developer.android.com/tools/apksigner)
