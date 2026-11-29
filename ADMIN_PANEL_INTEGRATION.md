# SmartCouple administrator website: backend integration

The SmartCouple administrator website is an independent project, **Smart-Couple-Admin-Panel**, in its own repository. This mobile repository contains no administrator website code. This document describes the shared Supabase backend that the website must connect to.

Source of truth: [`supabase/migrations/20261129000800_relationship_articles.sql`](supabase/migrations/20261129000800_relationship_articles.sql) and [`supabase/verification/relationship_articles.sql`](supabase/verification/relationship_articles.sql). If this document and the migration differ, the migration wins.

## 1. Deployment status

Migration `20261129000800` is committed and verified on a disposable local Supabase stack. **It is not yet deployed to production.** Until it is deployed, the website will fail against production: the table and `is_article_admin()` will be missing. Deployment needs project owner approval and follows the process in [supabase/README.md](supabase/README.md#deploy-only-after-approval).

## 2. Supabase connection

| Setting | Value |
| --- | --- |
| Project ref | `rcloiccaojcbohrfcjxx` |
| Project URL | `https://rcloiccaojcbohrfcjxx.supabase.co` |
| Client key | The project's **Publishable** key from the Supabase dashboard **Connect** panel |

Use `@supabase/supabase-js` v2 in the browser with the Project URL and Publishable key only. Suggested environment variables for a Vite build:

```sh
VITE_SUPABASE_URL=https://rcloiccaojcbohrfcjxx.supabase.co
VITE_SUPABASE_PUBLISHABLE_KEY=<publishable key>
```

**Never** put a service-role or secret key, a database password, or SMTP credentials in the website, its repository, or Vercel environment variables. All authorization is enforced by PostgreSQL row-level security on the caller's own session. The website needs no privileged key.

## 3. Administrator authentication

- Administrators sign in with an existing SmartCouple Supabase Auth account using email and password (`supabase.auth.signInWithPassword`). It is the same Auth project as the mobile app. Google Sign-In is not enabled.
- The account's email must be **confirmed**. Unverified accounts are never treated as administrators, even if listed in `admin_users`.
- After sign-in, call `supabase.rpc('is_article_admin')`. Show editorial tools only when it returns `true`. Otherwise show an "administrator access required" state and offer sign-out. This check is for the UI only. The database enforces every read and write independently.
- Sign-out: `supabase.auth.signOut({ scope: 'local' })` ends only the browser session and leaves the user's mobile sessions alone.
- Sign-up, password reset and account management are not part of the administrator website. They happen through the normal SmartCouple account flows.

### Granting and revoking administrator access

`public.admin_users` has RLS enabled and **no grants to `anon`, `authenticated` or `service_role`**. No API client can read it or write to it, so users cannot promote themselves. Access is granted only by a project owner through an authorized database administration session, such as the dashboard SQL editor, for an explicitly approved, verified account:

```sql
insert into public.admin_users (user_id)
select id from auth.users
where id = 'APPROVED_AUTH_UUID'::uuid and email_confirmed_at is not null
on conflict (user_id) do nothing;
```

Revoke with `delete from public.admin_users where user_id = 'APPROVED_AUTH_UUID'::uuid;`. Deleting the Auth user also removes the row (`on delete cascade`).

## 4. Schema

### `public.admin_users`

| Column | Type | Notes |
| --- | --- | --- |
| `user_id` | `uuid` primary key | References `auth.users(id)` `on delete cascade` |
| `granted_at` | `timestamptz` | Defaults to the statement timestamp |

### `public.relationship_articles`

| Column | Type | Constraint / default | Writable by admin client |
| --- | --- | --- | --- |
| `id` | `uuid` PK | `gen_random_uuid()` | No |
| `title_fr` | `text` not null | 1–160 chars after trim | Yes |
| `title_en` | `text` null | null, or 1–160 chars after trim | Yes |
| `summary_fr` | `text` not null | 1–500 chars after trim | Yes |
| `summary_en` | `text` null | null, or 1–500 chars after trim | Yes |
| `content_fr` | `text` not null | 1–50 000 chars after trim, Markdown | Yes |
| `content_en` | `text` null | null, or 1–50 000 chars after trim, Markdown | Yes |
| `category` | `text` not null | 1–60 chars after trim, free text | Yes |
| `cover_image_url` | `text` null | null, or `https://` URL ≤ 2048 chars, no whitespace | Yes |
| `status` | `text` not null | `'draft'` (default) or `'published'` | Yes |
| `author_id` | `uuid` null | Defaults to `auth.uid()`. Becomes null when the author is deleted | No (must equal the caller on insert) |
| `published_at` | `timestamptz` null | Set by trigger only | No |
| `created_at` | `timestamptz` | Statement timestamp | No |
| `updated_at` | `timestamptz` | Maintained by trigger on every update | No |

Table check: `(status = 'published') = (published_at is not null)`.

Indexes: `updated_at desc` (editorial list), and `published_at desc where status = 'published'` (mobile list).

Empty English fields must be sent as `null`, not `''`, because an empty or whitespace-only string violates the check constraints.

## 5. RPC functions

| Function | Access | Returns |
| --- | --- | --- |
| `public.is_article_admin()` | `authenticated` only | `true` when the caller's email is verified and their `auth.uid()` is in `admin_users` |

There are no article-specific write RPCs. CRUD uses the Data API directly on `relationship_articles`, and RLS governs it.

## 6. Row-level security and grants

Table grants to `authenticated`: `select`, `delete`, plus column-limited `insert` and `update` on the nine writable content columns (`title_fr`, `title_en`, `summary_fr`, `summary_en`, `content_fr`, `content_en`, `category`, `cover_image_url`, `status`). `anon` has no access.

| Policy | Operation | Rule |
| --- | --- | --- |
| `relationship_articles_read` | select | Administrator sees all rows. Any other **verified** user sees only `status = 'published'` |
| `relationship_articles_add` | insert | Caller is administrator **and** `author_id = auth.uid()` |
| `relationship_articles_edit` | update | Caller is administrator, both before and after the change |
| `relationship_articles_remove` | delete | Caller is administrator |

Consequences for the website:

- A non-administrator's insert fails with a permission error (`42501`). Their update or delete affects **zero rows** and does not raise an error. Always use `.select('id').single()` on mutations so an unaffected row surfaces as an error.
- Writing `id`, `author_id`, `published_at`, `created_at` or `updated_at` is rejected by the column grants. Leave them out of payloads.

## 7. Article CRUD

```ts
// Editorial list: drafts and published
await supabase.from('relationship_articles')
  .select('id,title_fr,title_en,category,status,updated_at')
  .order('updated_at', { ascending: false }).order('id')
  .range(start, start + 199);

// Load one article for editing
await supabase.from('relationship_articles')
  .select('id,title_fr,title_en,summary_fr,summary_en,content_fr,content_en,category,cover_image_url,status,updated_at')
  .eq('id', id).single();

// Create (author_id defaults to the caller)
await supabase.from('relationship_articles')
  .insert({ ...fields, status: 'draft' }).select('id').single();

// Update with optimistic concurrency on updated_at
await supabase.from('relationship_articles')
  .update({ ...fields, status })
  .eq('id', id).eq('updated_at', loadedUpdatedAt)
  .select('id').single();

// Delete (confirm in the UI first; there is no soft delete or undo)
await supabase.from('relationship_articles').delete()
  .eq('id', id).eq('updated_at', loadedUpdatedAt)
  .select('id').single();
```

Filtering on `updated_at` makes a stale edit or delete match zero rows instead of overwriting a newer version. Treat that as "changed elsewhere, reload".

## 8. Draft and publication behaviour

- New rows default to `draft`. Drafts are visible only to administrators.
- **Publish:** set `status = 'published'`. The trigger stamps `published_at` from the server clock on first publication or on re-publication from draft. Updating content of an already published article keeps its original `published_at`.
- **Unpublish:** set `status = 'draft'`. The trigger clears `published_at`, and the article disappears from the mobile app immediately.
- Client-supplied `published_at` is never accepted.
- Articles are global editorial content. They belong to no couple workspace.

## 9. How the mobile app reads articles

The mobile app (behind the `ENABLE_RELATIONSHIP_ARTICLES` build flag, off by default) only reads:

- **List:** `id,title_fr,title_en,summary_fr,summary_en,category` where `status = 'published'`, ordered by `published_at desc, id`.
- **Detail:** adds `content_fr,content_en,cover_image_url` for one published `id` (UUID).
- **Category filter:** built from the distinct `category` values of the loaded articles.
- **Content rendering:** Markdown.
- **Cover image:** displayed only when it is a valid `https://` URL.

The website must keep these columns and semantics intact.

## 10. Localization

- **French is required** for title, summary and content. The app's default language is French and the target audience is in France.
- English is optional, field by field. The mobile app shows `*_en` when the user's language is English and that field is non-null, and **falls back to French otherwise**.
- `category` is a single free-text value, not localized. Use a consistent controlled list in the website, for example Communication, Finances, Organisation, Responsabilités, so filters group correctly.

## 11. Security restrictions

- Use only the publishable key. No service-role key in browser code, the repository, or hosting settings.
- Do not create a client path that writes `admin_users`. Administrator assignment stays a manual, owner-approved database operation.
- Do not weaken or replace the RLS policies, grants or triggers above to simplify the website. Any schema change requires a **new** migration in this repository, never an edit to `20261129000800`.
- Sanitize rendered Markdown. Do not enable raw HTML.
- The website has no access to profiles, workspaces, invitations or household data, and must not request it.

## 12. Integration testing

Run tests only against a **disposable local Supabase stack**, never production.

1. From this repository: `supabase start`, then `supabase db reset --local` to apply all migrations including `0800`.
2. Database policy suite:
   `psql -X -h 127.0.0.1 -p 54322 -U postgres -d postgres -v ON_ERROR_STOP=1 -f supabase/verification/relationship_articles.sql`
   It checks: drafts are hidden from readers, verified readers see published rows, readers cannot create or modify articles, readers cannot promote themselves, unverified accounts are never administrators, and the server-side `published_at` lifecycle works.
3. Website end-to-end tests: point the website at the local URL and the local publishable key from `supabase status`. Create two confirmed fixture users with the local admin API, insert one into `admin_users` through `psql`, and run the website's browser tests. Cover at least: a reader is denied editorial tools, and an administrator can create a draft, publish, unpublish and delete. Delete fixture users and articles afterwards. The previous in-repo harness that did this is preserved in the backup listed in [STATUS.md](STATUS.md).
4. Cross-check with the mobile app: build with `--dart-define=ENABLE_RELATIONSHIP_ARTICLES=true` against the same disposable project. A published article appears, an unpublished one disappears, and English falls back to French.
