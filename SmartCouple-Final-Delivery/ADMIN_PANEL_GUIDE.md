# SmartCouple Admin Panel guide

The Admin Panel is a separate website for authorized administrators. The instructor’s Android app uses its own SmartCouple account.

1. Open the production Admin Panel URL supplied by the project owner and sign in with your authorized administrator account.
2. For editorial work, prepare the French and English versions of the article and review the preview before publication.
3. For announcements, review the target content, translated text, start and expiry times, and publication status. Verify what a standard mobile account can see.
4. Publish legal revisions only after the owner approves the precise text, revision and effective date. Check both languages on Android before enabling agreement enforcement.
5. When publishing APK release information, use the verified HTTPS link, actual version and verified SHA-256 for the signed file. Check the download in a signed-out browser.

Production verification requires an authorized panel URL and delegated account. The deployment uses the same Supabase project with the public client key. Database roles govern editorial and operational permissions. Keep administrator access separate from instructor or fixture accounts.
