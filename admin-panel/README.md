# SmartCouple Editorial

The Vite panel uses the same Supabase Auth project as the Android app. Copy `.env.example` to `.env.local` and set the Supabase publishable key. Use a disposable Supabase project for local article testing. Never configure a service-role key in Vite or Vercel.

```sh
npm ci
npm run dev
npm run typecheck
npm run build
```

The article migration must be applied to the configured database before signing in. An authorized database administrator can grant access by inserting the UUID of an explicitly approved, verified account into `public.admin_users`. The database checks access on reads and writes. A regular account cannot grant itself privileges or read drafts.

After approval, use the existing account's Auth UUID from the project dashboard.

```sql
insert into public.admin_users (user_id)
select id from auth.users
where id = 'APPROVED_AUTH_UUID'::uuid and email_confirmed_at is not null
on conflict (user_id) do nothing;
```

Run the statement through an authorized database administration session. The account can then sign in with its existing email and password. Remove its single row from `public.admin_users` to revoke editorial permissions.

For Vercel, select `admin-panel` as the root directory, the Vite framework preset, `npm run build` as the build command and `dist` as the output directory. Configure only the two public Vite variables. Administrator assignment and publication require project owner approval.
