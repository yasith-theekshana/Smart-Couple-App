# SmartCouple database foundation

The Step 04 foundation is deployed. Step 05 connects the Flutter profile to `profiles` and `ensure_my_profile()`. Step 06 loads memberships and workspaces, creates private workspaces through `create_couple()`, and edits owner settings through `update_couple_settings()`.

## Schema and API access

| Table | Identity and relationships | Authenticated access |
| --- | --- | --- |
| `profiles` | `id` is the UUID from `auth.users`. Stores username, preferred language, and timestamps. French is the default. | Verified users can read their own row and update its username and language. |
| `couples` | Generated UUID. `created_by` references a profile. Stores workspace name, currency, and timestamps. EUR is the default. | Verified members can read their workspace. Creation uses the RPC below. |
| `couple_members` | Composite key `(couple_id, user_id)` references a couple and a profile. Stores role and join time. | Verified members can read the roster of their own workspace. |

Usernames are 1–50 characters and workspace names are 1–60 characters. Both reject leading or trailing whitespace and control characters. Supported profile languages are `fr` and `en`. Supported currencies are `EUR`, `LKR`, `USD`, `GBP`, `CAD`, `AUD`, and `INR`.

`UNIQUE (user_id)` enforces one workspace per user. The only roles are `owner` and `partner`. `UNIQUE (couple_id, role)` gives each workspace one seat per role, and PostgreSQL enforces both unique constraints under concurrent writes. Database triggers maintain update timestamps. A workspace references the creator's profile with deletion restricted so deleting a creator account cannot silently erase a shared workspace. Account deletion and ownership changes will need a separate lifecycle.

- `ensure_my_profile()` creates or returns the verified caller's own profile. It accepts no user ID or role. It derives initial values from Auth metadata `display_name` and `preferred_language`, falls back to `SmartCouple` and French, and preserves profile edits on later calls. Email remains in Auth.
- `create_couple(workspace_name, workspace_currency)` creates a workspace and adds the verified caller as its owner in one transaction. The currency argument is optional. If the caller already has a membership, the unique constraint rejects the call and rolls back the workspace insert. The public API exposes no partner enrollment or membership editing in this step.
- `update_couple_settings(workspace_id, workspace_name, workspace_currency)` is an owner-only RPC. The caller must have a verified email and the owner membership for that workspace. The function updates only name and currency and uses the existing table constraints and timestamp trigger. Clients have no direct workspace or membership write grants.
- RLS is enabled on all three tables. Grants allow authenticated reads and column-level profile updates. Anonymous clients have no table or RPC access. The policy helpers read verification from the Auth account and membership from a private schema function, avoiding recursive RLS. The definer functions use empty search paths, qualified database objects, and explicit execution grants. Keep `smartcouple_private` out of the Data API's exposed schemas.

The migration backfills existing email-confirmed Supabase accounts without overwriting rows. When a confirmed user has no profile, Flutter calls `ensure_my_profile()` and reloads the row. The migration leaves Firestore data untouched. Firestore UIDs would require an explicit identity mapping before any later import. Legacy profile `coupleId` and workspace `memberIds` map to `couple_members`. Legacy currency values can be carried over explicitly.

## Partner invitations

The deployed Step 07 migration adds `invitations`.

- Invitation rows have RLS and no client table grants. The create, outgoing, and revoke RPCs require verified workspace ownership. The incoming, accept, and decline RPCs match the current verified email. Creating an invitation does not look up the recipient's account.
- PostgreSQL sets a 24-hour expiration. Reads report overdue pending invitations as expired, and accepting or declining checks the server clock. New creation retires overdue pending rows before inserting, and a partial unique index protects each workspace/email pair.
- Acceptance locks the workspace and invitation, claims the partner membership, records acceptance and revokes other live invitations in one transaction. The Step 04 membership constraints remain the final protection against simultaneous joins across workspaces.
- Members can retrieve only their connected partner's username through a separate membership-checked RPC. Flutter refreshes workspace and invitation state on resume and after explicit actions. Invitation rows are kept out of Realtime.

## Future tables

| Table | Proposed relationships and access |
| --- | --- |
| `expenses` | References a couple, creator, and payer. Store amount in minor units, currency, category, and expense date. Index by couple and date. Members read and write within their own workspace. |
| `shopping_items` | References a couple and creator. Store item name, quantity, and completion state. Index by couple and state. |
| `tasks` | References a couple, creator, and optional assignee. Store title, status, and due date. Scope the assignee to the same workspace and index by couple and due date. |
| `calendar_events` | References a couple and creator. Store start and end with time zone semantics and validate their order. Index by couple and start time. |
| `articles` | Store editorial content, locale, slug, and publication status. Use a unique locale/slug key. Allow reads of published content and restrict publishing to an editorial role. |

## Verify locally

Use the Supabase CLI, Docker, and `psql`. Run these commands from the repository root against a disposable development stack. The second command recreates the local database.

```powershell
supabase start
supabase db reset --local
psql -X -h 127.0.0.1 -p 54322 -U postgres -d postgres -v ON_ERROR_STOP=1 -f supabase/verification/database_foundation.sql
psql -X -h 127.0.0.1 -p 54322 -U postgres -d postgres -v ON_ERROR_STOP=1 -f supabase/verification/workspace_settings.sql
```

Use the local database password from `supabase status` if prompted. The assertions create synthetic Auth fixtures inside a transaction and roll them back. They use SQL exceptions to signal failure and run directly through `psql`.

Run the separate concurrency check with Python 3 and `psql`. Set `PGHOST`, `PGPORT`, `PGUSER`, and `PGDATABASE` for the disposable local database. Use a local password file so that the independent `psql` processes can connect without prompting. The script verifies that competing transactions actually block, expects the appropriate unique constraint violation, and removes its synthetic accounts and workspace.

```powershell
python supabase/verification/concurrent_memberships.py
```

For the invitation REST and acceptance race suite, set `SUPABASE_LOCAL_URL`, `SUPABASE_LOCAL_PUBLIC_KEY`, and `SUPABASE_LOCAL_ADMIN_KEY` from the disposable stack in the test process environment, alongside the same local PostgreSQL connection settings. The admin key is used only to create synthetic Auth fixtures on localhost. The test signs those accounts in and calls the application RPCs with their normal sessions.

```powershell
python supabase/verification/partner_invitations.py
```

The Supabase CLI also supports an experimental native stack on Linux when Docker is unavailable. For Windows with Ubuntu on WSL, use the Linux CLI and a disposable copy of the project configuration with the native stack option enabled. [Supabase runtime documentation](https://supabase.com/docs/guides/local-development/docker-and-native-runtimes)

## Deploy only after approval

Run the local verification first. Then, from the repository root, authenticate the Supabase CLI, link the existing project, and review the remote migration list and dry run.

```powershell
supabase login
supabase link --project-ref rcloiccaojcbohrfcjxx
supabase migration list --linked
supabase db push --linked --dry-run
```

Production records `20261129000000_database_foundation.sql` and `20261129000100_owner_workspace_settings.sql`. A dry run for a future change should list only the migration approved for that phase. Resolve unexpected migrations or a history mismatch before applying anything. Verify the recorded version after deployment.

```powershell
supabase db push --linked
supabase migration list --linked
```

Use CLI prompts for credentials. Keep access tokens and database passwords outside the repository. Apply through the CLI so the deployment is recorded in Supabase's migration history. [Supabase migration guide](https://supabase.com/docs/guides/deployment/database-migrations)

## Household modules

Apply the household migrations `20261129000300` through `20261129000700` before connecting an app build to a development project. The release and debug builds use the same Supabase routes and require no household feature flag.

Use the disposable stack and the environment variables from the verification setup above. Run `household_modules.sql` with PostgreSQL and `household_rest.py` with Python 3 and `websockets==15.0.1`. The Python suite creates local fixture accounts and checks each table with two partners and an unrelated account, verifies the private Database Broadcast over WebSockets, and races two budget inserts. It refuses non-loopback targets.

## Local article and account management previews

Migration `20261129000800` defines articles and editorial access. Run `verification/relationship_articles.sql` on a disposable stack. The administrator website is an independent project. Its connection, authorization and administrator setup are documented in [ADMIN_PANEL_INTEGRATION.md](../ADMIN_PANEL_INTEGRATION.md).

Migration `20261129000900` serializes departure with invitation acceptance using the workspace row lock. An owner transfers ownership to the remaining partner. When the last member leaves, the workspace is archived and loses its owner reference. No household records are deleted. Pending workspace invitations are revoked. The departing user immediately loses row-level access.

The `delete-account` Edge Function verifies the caller's Auth token and confirms the current password before requesting deletion of that same ID. In the Auth delete transaction the database trigger removes the membership, transfers ownership or archives the workspace, and revokes pending invitations for the deleted email. Auth cascades remove the profile. Household audit references to the deleted account become null, while amounts, dates, and shared records remain. A failed database cleanup aborts deletion atomically. Retry with the same account if it still exists.

Run `verification/workspace_departure.sql` on disposable Supabase. Exercise the Edge Function with disposable Auth users before any hosted deployment. Apply the workspace migration before serving the function. Enable the account deletion build option only after approving and deploying the privileged function.
