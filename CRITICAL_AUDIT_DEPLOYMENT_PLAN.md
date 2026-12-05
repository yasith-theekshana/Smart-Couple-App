# SmartCouple critical audit deployment plan

Target the existing production project `rcloiccaojcbohrfcjxx`. On 3 December 2026 its migration history included `20261203000000`. The anonymous `current_app_legal` RPC returned HTTP 200 with no effective version for either document type. The remote Edge Function list was empty.

## Production inventory on 6 December 2026

The linked migration ledger contains `20261129000000` through `20261129000800` inclusive, `20261201000000` through `20261201000200` inclusive, `20261202000000`, `20261202000100`, `20261202000300`, `20261202000400`, and `20261203000000`. The local-only files are:

| File | Dependency and effect |
| --- | --- |
| `20261129000900_workspace_departure.sql` | Uses the existing workspace and invitation schema. Adds membership departure, ownership transfer, archival, and Auth deletion preparation. Verify departure before deploying the deletion function. |
| `20261202000200_workspace_photos.sql` | Uses workspace membership and household broadcasts. Adds the legacy workspace Base64 table and RPCs. Evaluate it with the forward Storage migration as a single photo rollout. |
| `20261203000100_registration_agreements.sql` | Uses the administration legal revisions. Adds signup-time validation and acceptance records. Both legal documents must be published and effective before this migration is applied. |

The read-only catalog query returned no `public.profile_photos` table, `public.workspace_photos` table, or `public.leave_workspace(uuid)` function. The remote Edge Function inventory was empty. The legal details and publication are awaiting owner confirmation. The exact Storage migration and recovery procedure still require disposable verification before the consolidated rollout can be submitted for approval.

## Approval and rollout

1. Confirm the outstanding facts in [the bilingual drafts](LEGAL_PUBLICATION_DRAFTS.md), review both languages, and obtain owner approval for publication. Use the operations-admin account and Privacy & Legal in the Admin Panel. If the deployed panel cannot sign in, verify the existing local Admin Panel against the same Supabase project and use its normal operations-admin session. Save two drafts, review Markdown, confirm distinct versions and the effective date, publish, then verify both anonymous RPC responses contain the expected versions and translations.
2. Verify the agreement migration against disposable Supabase Auth with confirmation enabled, a preexisting account, and a change in the current legal version. Take a recoverable production backup. Stage only `20261203000100_registration_agreements.sql` as the new migration in a temporary Supabase workdir alongside the exact already-applied migration files. Keep the other pending files out of that workdir. Run the dry run below and confirm the one proposed migration against the approved file hash. Obtain explicit approval for that change, run the same command without `--dry-run`, and verify the history and both acceptance records with a dedicated signup.
3. Prepare and validate the private Storage migration and client integration before approving a photo migration. The pending `20261202000200_workspace_photos.sql` provisions a base64 table and workspace RPCs. It has no profile image support or private Storage objects. If compatibility requires both the old workspace-photo version and a forward-only Storage migration, stage and approve precisely those files. Verify authenticated upload, replacement and removal, restart persistence, the partner’s access, and rejection for unrelated accounts.
4. Stage `20261129000900_workspace_departure.sql` in isolation after testing departure and actual concurrent membership operations. It predates deployed migrations, so a dry run may require `--include-all` in the isolated workdir. Confirm the plan contains exactly the approved version. Verify owner transfer, last-member archival, invitation revocation and protection of shared records before moving to account deletion.
5. After the departure migration is verified and the account deletion HTTP suite passes against disposable Auth, obtain explicit approval for deployment and destructive testing on dedicated test accounts. Verify JWT enforcement, callable behavior with the APK's actual credential format, project prerequisites and reserved environment configuration. Deploy the named function only with `npx.cmd --no-install supabase functions deploy delete-account --remote=rcloiccaojcbohrfcjxx --use-api`. Verify function metadata and user-facing behavior, including wrong-password rejection and loss of private access after deletion.
6. Run the dedicated two-partner end-to-end workflow from registration through photo synchronization, departure and account deletion. Verify emulator startup and a signed release APK on a physical device before distribution.

```powershell
npx.cmd --no-install supabase --workdir <isolated-directory> db push --remote=rcloiccaojcbohrfcjxx --skip-vault --dry-run
npx.cmd --no-install supabase migration list --remote=rcloiccaojcbohrfcjxx
```

Repeat the history check before each stage. If the dry run shows an extra version, stop and correct the staged migration set. Verify the migration ledger and catalog after each approved change. Later functionality can remain disabled until its approved dependencies are verified. Existing accounts are not backfilled or required to reaccept legal documents.

Treat photo ownership as an account deletion dependency. A user-owned Storage object can prevent hard deletion of its Auth owner. Choose and test a workspace photo ownership model that preserves the remaining partner’s image when a user leaves or deletes their account. Remove personal image objects through the Storage API and verify the remaining workspace owner can still read, replace and remove the shared photo. [Supabase Auth user deletion](https://supabase.com/docs/guides/auth/managing-user-data), [Supabase Storage ownership](https://supabase.com/docs/guides/storage/security/ownership), [Supabase Storage object deletion](https://supabase.com/docs/guides/storage/management/delete-objects).

## Authorized rollout on 6 December 2026

The owner authorized the listed implementation, migrations, functions, and dedicated test fixtures. Legal publication and agreement enforcement still require approved and effective bilingual documents.

- `20261129000900_workspace_departure.sql` applied after a schema and data backup, an ownership preflight, and an isolated dry run. The hosted Auth and REST test verified partner departure, owner transfer, and archival when the last member left.
- `delete-account` deployed after hosted departure verified. Dedicated confirmed Auth fixtures verified the hosted JWT gateway, password and target validation, successful deletion, loss of access, and rejection of subsequent login.
- The isolated photo dry run lists `20261202000200_workspace_photos.sql` followed by `20261206000100_private_photos.sql`. The latter adds private profile and workspace buckets with a 512 KiB limit, personal object access restricted to the verified account, and workspace access restricted to current verified members. The workspace photo function validates the caller and writes the shared object using server credentials so it survives the uploader's departure and deletion. Stable paths avoid accumulating replacement objects. Legacy Base64 remains readable until a successful replacement or explicit removal. The photo-aware deletion revision removes personal Storage through its API before hard Auth deletion.
- Recovery uses the pre-rollout dumps and additive corrective migrations. Once clients use the photo buckets, leave their objects and legacy compatibility data in place during recovery. Storage objects are removed through the Storage API.
- A repeated authenticated Storage URL returned cached bytes after workspace departure. `20261206000200_workspace_photo_download_gate.sql` therefore closes direct app-role Storage access to both private photo buckets. The updated `workspace-photo` function rechecks the verified account or workspace membership on each download and sends `Cache-Control: private, no-store`. It addresses personal photos by the authenticated user's ID only. The Flutter client uses that function for both photo scopes.
