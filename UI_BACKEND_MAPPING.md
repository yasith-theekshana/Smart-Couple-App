# SmartCouple — UI to backend mapping

The registration language link opens the shared locale picker. Registration sends the selected locale through the authentication controller to Supabase Auth metadata as `preferred_language`, which the existing verified profile initialization reads. Expense and budget forms now source currency from the workspace for new rows and from the stored record when editing. The existing workspace-name settings call continues to send the workspace's stored currency.

Audit of commit `e91d82c` (branch `ui/original-restoration`), 1 December 2026. Every functional control in the production (Supabase) build is traced from UI → controller/mixin → Riverpod provider → repository → table or RPC. Demo-only screens reachable only in non-Supabase builds (`HomeScreen`, `FinanceScreen`, `ShoppingScreen`, `TasksScreen`, `CalendarScreen`, `WorkspaceScreen`, `SettingsScreen`, `NotificationsScreen`, `ArticleLibrary`) are listed in §12. No UI was changed.

## Legend

**Verification status**
- **Live** — verified on Android against production in an earlier session (STATUS.md).
- **Disp.** — verified on a disposable database by SQL/REST/concurrency suites (earlier session) or this audit's harness.
- **Test** — covered by the Flutter test suite.
- **Code** — traced in code only in this audit; never executed end to end through the restored UI.
- **Blocked** — needs a device, inbox, second account or full Supabase stack that was unavailable.
- **Local** — needs a migration or function that is not deployed to production.

**Shared plumbing.** All household writes go through `HouseholdActions` (`lib/features/household/household_actions.dart`) and `HouseholdRepository` (`lib/features/household/household_data.dart:88-191`):
- `openEditor` (line 261) opens `HouseholdRecordEditor` (`record_editor.dart`). On save the editor calls `repository.save` directly.
- `mutate` (line 313) serializes quick actions behind one `busy` flag and shows `householdSaveError` on failure.
- Reads use `householdRowsProvider(table, month)` (`household_data.dart:37`).
- Member names come from `workspacePeopleProvider`, which calls RPC `workspace_member_names`.
- Scope is `householdScopeProvider`: verified session plus a workspace the caller belongs to.

Every repository call re-checks that the Supabase user is unchanged and verified (`_verify`, line 92). Every table filters by `couple_id`. After a successful write the screen invalidates all `householdRowsProvider` instances. The database trigger `household_updates()` also broadcasts on `household:<workspace>`, and `householdRealtimeProvider` (line 60) invalidates all household queries on every event. No household write is optimistic: checkbox fills, strike-through, fades and the "Terminé" badge render only from refetched rows.

## 1. Startup, routing and session

| Screen | UI Action | Controller | Provider | Repository | Table/RPC | Expected Behavior | Actual Behavior | Verification Status | Issue ID |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Startup (`main.dart:36-127`) | Cold start | `_SupabaseStartup` | overrides for all repositories | `Supabase.initialize` (PKCE, custom session storage) | Supabase Auth | Validate config, init client, show localized error if invalid | As expected; 2 s brand splash (`LaunchSplash`) | Test, Live | — |
| Router (`app_router.dart:58-176`) | Every navigation | `GoRouter.redirect` | `authSessionProvider`, `supabaseAuthFlowProvider`, `supabaseProfileProvider`, `supabaseWorkspaceProvider`, `incomingInvitationsProvider` | — | — | Unauthenticated → login; unverified → verify; no workspace → workspace/join; member → household | As expected | Test, Live | — |
| Shell (`app_router.dart:299-345`) | App resume | `AppLifecycleListener.onResume` | invalidates workspace, invitations, partner name, `householdRowsProvider` | — | all reads | Refresh stale data on resume | As expected; `workspacePeopleProvider` not refreshed | Code | AUD-024 |
| Shell | Bottom navigation (5 tabs), Android Back | `_WorkspaceShell` | `StatefulShellRoute.indexedStack` | — | — | Switch module; Back returns to Home | As expected | Test, Live | — |
| Shell | Realtime subscription | `householdRealtimeProvider` | — | `client.channel('household:<id>', private)` | `realtime.messages` policy `household_broadcast_read` | Invalidate data on partner changes; clean up on logout | Subscribes per workspace; removed on dispose; invalidates **all** household queries per event | Disp. (backend), Blocked (Android two-partner) | AUD-025 |
| Session | Token expiry / refresh | `SupabaseAuthRepository.watchSession` (`supabase_auth_repository.dart:101-127`) | `authSessionProvider` | GoTrue | — | Keep user signed in while refreshable | Expired-but-refreshable token publishes `null` until refresh event | Code | AUD-027 |

## 2. Authentication

| Screen | UI Action | Controller | Provider | Repository | Table/RPC | Expected Behavior | Actual Behavior | Verification Status | Issue ID |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Welcome | Login / Register / Language buttons | — | — | — | — | Navigate | `context.push` | Test | — |
| Language (`/language`) | FR / EN | `_LanguageOptions` | `localeProvider` (in-memory) | — | — | Choose language before sign-in | Local state only (no profile yet) | Test | — |
| Register | Submit name, email, password ×2 | `RegistrationController.submit` | `registrationControllerProvider` | `SupabaseAuthRepository.register` (`:132`) | `auth.signUp` (metadata `display_name`, `preferred_language`; redirect `…://auth/confirm`) | Create account, require email confirmation | Password ≥ 8, match check; duplicate email is treated as success (no account enumeration); name > 50 chars falls back to "SmartCouple" in `initial_username` | Test (unit); Live: account creation reported | — |
| Verify email | "I verified" / auto on resume | `VerificationController.check` | — | `refreshVerification` | session claims | Proceed once confirmed | As expected | Test | — |
| Verify email | Resend (60 s cooldown) | `VerificationController.resend` | — | `sendVerification` | `auth.resend(signup)` | New email | STATUS: earlier resend showed success without delivery | Blocked (inbox) | AUD-001 |
| Verify email | Sign in with pending email | — | — | `signOut` | — | Go to login prefilled | As expected | Test | — |
| Deep link `…://auth/confirm` | Open confirmation link | `handleCallback` (`:211`) | `supabaseAuthFlowProvider` | `exchangeCodeForSession` | GoTrue PKCE | Return to app signed in | STATUS: first live link did not return to the app; fresh-inbox retest pending | Test (unit), Blocked (live) | AUD-001 |
| Login | Submit | `LoginController.submit` | `authSessionProvider` | `login` | `signInWithPassword` | Session; unconfirmed → verify screen | As expected; errors mapped (`_authError`, `auth_screens.dart:493`) | Test, Live | — |
| Forgot password | Submit email | `PasswordResetController.submit` | — | `resetPassword` | `resetPasswordForEmail` (redirect `…://auth/recovery`) | Recovery email | Implemented | Blocked (inbox) | — |
| Deep link `…://auth/recovery` → New password | Submit new password | `updateRecoveredPassword` (`:265`) | flow stage `recovery` | `updateUser` then `signOut` | GoTrue | Set password, sign out, show login | Recovery session not persisted (`pausePersistence`) | Test (unit), Blocked (live) | — |
| Auth link error | Retry | `dismissLinkError` | flow | — | — | Clear error | As expected | Test, Live | — |
| Any screen | Sign out | `LoginController.signOut` / `AccountSignOutButton` | `authSessionProvider` | `signOut` | GoTrue | Clear session; providers drop data; channel removed | As expected | Test, Live | — |

## 3. Dashboard (`HouseholdHome`, `household_home.dart`)

| Screen | UI Action | Controller | Provider | Repository | Table/RPC | Expected Behavior | Actual Behavior | Verification Status | Issue ID |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Dashboard | Greeting "own & partner" | — | `supabaseProfileProvider`, `connectedPartnerNameProvider` | `PostgrestProfileRepository.load`, invitation repo | `profiles`, RPC `load_workspace_partner_name` | Real names | Real names; falls back to workspace name | Live | — |
| Dashboard | Avatar → profile sheet | `showProfileSheet` | — | — | — | Couple photo | Always shows bundled `assets/images/couple.jpg` (demo provider default) | Code | AUD-023 |
| Dashboard | Workspace card (name, partner, `n / 2`) → `/workspace` | — | `supabaseWorkspaceProvider` | `PostgrestWorkspaceRepository.load` | `couple_members`, `couples` (+roster) | Live roster | Correct; not pushed when partner joins/leaves | Live; Code (sync) | AUD-005 |
| Dashboard | "Invite partner" (owner, empty seat) | `context.go('/workspace/invite')` | — | — | — | Visible only for owner with free seat | As expected; stays visible after partner joins until resume | Code | AUD-005 |
| Dashboard | Finance caption (month total per currency) | — | `householdRowsProvider(expenses, month)` | `load` | `expenses` | Separate totals per currency | Correct (`currencyTotals`) | Test (helper), Live | — |
| Dashboard | Tasks / Shopping caption (pending count) | — | `householdRowsProvider(tasks/shopping)` | `load` | `household_tasks`, `shopping_items` | Pending count | Correct | Live | — |
| Dashboard | Calendar caption (upcoming this month) | — | `householdRowsProvider(calendar, month)` | `load` | `calendar_events` | Upcoming events in the month | Counts events of the current month that have not ended | Live | — |
| Dashboard | 4 shortcut cards | `context.go(path)` | — | — | — | Open module | As expected | Test, Live | — |
| Dashboard | Featured article + "Voir tout" (flag) | — | `publishedArticlesProvider(null)` | direct Postgrest | `relationship_articles` | Newest published article | Hidden unless `ENABLE_RELATIONSHIP_ARTICLES`; table not in production | Local | AUD-009 |

## 4. Profile sheet, profile and account

| Screen | UI Action | Controller | Provider | Repository | Table/RPC | Expected Behavior | Actual Behavior | Verification Status | Issue ID |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Profile sheet | FR / EN switch | `_ProfileSheetState._language` → `SupabaseProfileController.save` | `supabaseProfileProvider` → app `locale` | `PostgrestProfileRepository.update` | `profiles.preferred_language` (column grant) | Persist preference and switch app language | Implemented; saves only when changed; error snackbar | Code (restored sheet); Live (old profile form) | — |
| Profile sheet | Profile / Workspace buttons | `Navigator.pop(path)` → `context.go` | — | — | — | Navigate | As expected | Test | — |
| `/account/profile` | Edit username + language, Save | `_ProfileDetailsState._save` | `supabaseProfileProvider.notifier.save` | `update` | `profiles` (`username`, `preferred_language`) | Validate 1–50 chars, no control chars; persist | As expected; DB check mirrors client | Live, Test | — |
| `/account/profile` | Retry / missing profile | `invalidate` | `supabaseProfileProvider` | `load` → `ensure_my_profile` | RPC `ensure_my_profile` | Create missing profile | As expected | Test, Disp. | — |
| `/account/profile` | Change password | `_sendRecovery` | `passwordResetControllerProvider` | `resetPassword` | GoTrue | Send recovery to own verified email | Implemented | Blocked (inbox) | — |
| `/account/profile` | Privacy / Terms / Support links | `_open` | — | — | — | Open official HTTPS pages | Hidden: no `PRIVACY_POLICY_URL`, `TERMS_URL`, `SUPPORT_URL` defines supplied | Code | AUD-006 |
| `/account/profile` | App version | — | — | — | — | Show build version | `FLUTTER_BUILD_NAME` define, default `1.0.0` | Code | AUD-035 |
| `/account/profile` | Delete account (flag) | `_AccountRemovalDialogState._delete` | — | `client.functions.invoke('delete-account')` | Edge Function; trigger `before_account_delete` | Re-auth with password, delete, preserve shared records | Hidden unless `ENABLE_ACCOUNT_DELETION`; function not deployed (404) | Disp. (earlier HTTP suite), Local | AUD-009, AUD-032, AUD-033 |
| `/account/profile` | Sign out | `AccountSignOutButton` | — | `signOut` | GoTrue | Sign out | As expected | Live | — |

## 5. Workspace and invitations

| Screen | UI Action | Controller | Provider | Repository | Table/RPC | Expected Behavior | Actual Behavior | Verification Status | Issue ID |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `/workspace` (no workspace) | Create workspace (name, currency, default EUR) | `_WorkspaceFormState._submit` → `SupabaseWorkspaceController.save` | `supabaseWorkspaceProvider` | `create` | RPC `create_couple` | Atomic workspace + owner seat; duplicates prevented | As expected; `23505` reloads existing | Live, Disp. (race) | — |
| `/workspace` | View name, currency, members, partner | — | `supabaseWorkspaceProvider`, `connectedPartnerNameProvider` | `load`, `partnerName` | `couples`, `couple_members`, RPC `load_workspace_partner_name` | Accurate | As expected | Live | — |
| `/workspace` | Refresh | `invalidate` | workspace, partner name | — | — | Reload | As expected | Code | — |
| `/workspace/settings` | Edit name / currency (owner) | `SupabaseWorkspaceController.save` | — | `update` | RPC `update_couple_settings` | Owner only | As expected; partner sees read-only | Live, Disp. | — |
| `/workspace/settings` | Leave workspace (flag) | `_LeaveWorkspaceButtonState._leave` | invalidates workspace + invitations | `client.rpc` | RPC `leave_workspace` → `depart_workspace` | Leave; transfer ownership; archive if empty | Hidden unless `ENABLE_WORKSPACE_DEPARTURE`; migration `0900` not in production | Disp., Local | AUD-009 |
| `/workspace/invite` | Send invitation (email) | `PartnerInvitationScreen` action | `outgoingInvitationsProvider` | `PostgrestInvitationRepository.create` | RPC `create_partner_invitation` | Owner only; one pending per email; workspace not full | As expected; errors mapped (`22023`, `P0701`, `P0702`, `23505`) | Disp., Live (one acceptance) | — |
| `/workspace/invite` | Outgoing list + Revoke | — | `outgoingInvitationsProvider` | `outgoing`, `revoke` | RPCs `load_outgoing_partner_invitations`, `revoke_partner_invitation` | Status list incl. expired | As expected | Disp. | — |
| `/workspace/join` | Incoming list | — | `incomingInvitationsProvider` | `incoming` | RPC `load_incoming_partner_invitations` | Pending, unexpired, recipient without workspace | As expected | Disp., Live | — |
| `/workspace/join` | Accept | — | invalidates workspace | `accept` | RPC `accept_partner_invitation` | Join as partner; revoke other pending; race-safe | As expected | Disp. (race), Live (one) | — |
| `/workspace/join` | Decline | — | — | `decline` | RPC `decline_partner_invitation` | Decline | As expected | Disp. | — |
| `/workspace/join` | Create own workspace instead | `context.go` | — | — | — | Navigate | As expected | Test | — |
| Owner's session | Partner accepts elsewhere | — | none (no subscription) | — | no trigger on `couple_members` | Owner sees partner promptly | Only after app resume or manual refresh | Code, Disp. (probe P7) | AUD-005 |

## 6. Finance (`FinanceView`, `finance_view.dart`)

| Screen | UI Action | Controller | Provider | Repository | Table/RPC | Expected Behavior | Actual Behavior | Verification Status | Issue ID |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Finance | Tabs Dashboard / Expenses / Analysis | `_FinanceViewState._tab` | — | — | — | Switch tab | As expected | Test (render) | — |
| Dashboard tab | Month select (past 24 months + next) | `_MonthSelect` | `householdRowsProvider(expenses/budgets, month)` | `load` (`spent_on` / `month` in range) | `expenses`, `household_budgets` | Reload month | As expected; older months unreachable | Code | — |
| Dashboard tab | Budget amount(s) | — | budgets query | `load` | `household_budgets` | Show monthly budget per currency | As expected | Code | — |
| Dashboard tab | Tap budget amount → edit | `openEditor(budgets, row)` | — | `save` (update) | `household_budgets` | Edit amount/currency | As expected | Code | — |
| Dashboard tab | Pencil icon | `openEditor(budgets, row: first)` | — | `save` | `household_budgets` | Add or edit budget | Edits the **first** budget when one exists; cannot add a 2nd currency; no delete | Code | AUD-010 |
| Dashboard tab | Allocation cards per member | — | expenses + `workspacePeopleProvider` | `load`, RPC | `expenses`, `workspace_member_names` | Spend per member | Per-currency totals by `paid_by`; unknown-payer rows excluded | Code | AUD-014 |
| Expenses tab | "+" → two-step transaction sheet | `openEditor(expenses)` | — | `save` (insert) | `expenses` (title, description, category, amount_minor, currency, spent_on, paid_by, split_minor) | Validate and insert | Payload identical to pre-restoration editor (`d5ca3bf`) | Code (no production save test) | AUD-008 |
| Transaction sheet | Category grid + custom category dialog | `_categoryGrid`, `_customCategory` | categories from current month's rows | — | `expenses.category` (free text ≤ 60) | Preset and custom categories | Custom categories not stored; only those used this month reappear | Code | AUD-007 |
| Transaction sheet | Amount, currency chips, date picker, payer chips, split (none / equal / custom) | `_payload` (`record_editor.dart:335-368`) | — | — | `amount_minor` 1–999 999 999, `split_minor` 0…amount, payer must be member (trigger) | Exact minor units; validation | Correct conversion (`amountInMinorUnits`); errors generic | Test (helper), Code | AUD-011 |
| Expenses tab | Month select, Sort (date / name) | local state | expenses query | — | — | Filter and sort | Date sort ascending; ties unordered | Code | — |
| Expenses tab | Row tap → edit | `openEditor(expenses, row)` | — | `save` (update `.eq(id).eq(couple_id).select.single`) | `expenses` | Update | As expected | Code | — |
| Expenses tab | Trash → confirm → delete | `deleteRecord` → `mutate` | — | `remove` | `expenses` | Delete; error if not deleted | Zero-row delete reports success | Code, Disp. (probe P5) | AUD-020 |
| Analysis tab | Budget vs expenses bars, savings, status %, month | `_analysis` | expenses + budgets | — | — | Correct, bounded chart | Bars overflow when spent > ~1.2× budget; "primary" currency from first budget row; status % sign hidden | Code; reproduced | AUD-003, AUD-012, AUD-013 |
| Analysis tab | Member share bars + breakdown | `_analysis` | + people | — | — | Shares of month spend | First two members, primary currency, known payers only | Code | AUD-014 |
| Analysis tab | Category breakdown | `_analysis` | — | — | — | Per category, % of spend | Correct for primary currency; other currencies listed below | Code | — |
| Analysis tab | "Budget" button when none | `openEditor(budgets)` | — | `save` | `household_budgets` | Create budget | As expected; duplicate → generic error | Code, Disp. (P1) | AUD-011 |

## 7. Shopping (`ShoppingView`, `shopping_view.dart`)

| Screen | UI Action | Controller | Provider | Repository | Table/RPC | Expected Behavior | Actual Behavior | Verification Status | Issue ID |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Shopping | Counter band (total / to buy / bought) | — | `householdRowsProvider(shopping)` | `load` | `shopping_items` | Live counts | Correct | Code | — |
| Shopping | Quick add (name, qty, unit, category, +) | `_add` → `mutate` | — | `save` (insert) | `shopping_items` | Insert; keep input on failure | Inserts; **clears input even when the save failed** | Code; reproduced | AUD-004 |
| Shopping | Unit dropdown (`u, kg, g, L, ml, paq`) | local | — | — | `unit` text ≤ 30 | Localized units | Fixed list, French abbreviations in EN | Code | AUD-030 |
| Shopping | Checkbox (bought / pending) | `setCompleted` → `mutate` | — | `save({completed})` | `shopping_items.completed`; trigger sets `completed_at/by` | Animate only after success | Not optimistic: animation follows refetch | Code, Disp. | AUD-021 |
| Shopping | Tap item / pen → edit sheet | `openEditor(shopping, row)` | — | `save` (update) | title, quantity, unit, category, notes | Validate and update | Quantity > 3 decimals rounded by DB | Code, Disp. (P2) | AUD-022 |
| Shopping | Trash → confirm → delete | `deleteRecord` | — | `remove` | `shopping_items` | Delete | Zero-row delete reports success | Code | AUD-020 |
| Shopping | "Clear" bought items → confirm | `mutate(clearPurchased)` | — | `clearPurchased` | delete where `completed` | Remove bought items | As expected; enabled only when bought > 0 | Code | — |
| Shopping | "Main list" subtitle | — | — | — | — | (reference: multiple lists) | Static label; single list | Code | see gap report |

## 8. Household tasks (`TasksView`, `tasks_view.dart`)

| Screen | UI Action | Controller | Provider | Repository | Table/RPC | Expected Behavior | Actual Behavior | Verification Status | Issue ID |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Tasks | View button "Semaine" | `_view = week` | `householdRowsProvider(tasks)` | `load` (all tasks) | `household_tasks` | Tasks due in the week | Due in week **plus every undated task**; overdue tasks from earlier weeks hidden | Code | AUD-015 |
| Tasks | View button "Créer" | `openEditor(tasks)` | — | `save` (insert) | title, description, assigned_to, due_on, priority | Create task | As expected | Code | AUD-008 |
| Tasks | View button "À faire" | `_view = upcoming` | — | — | — | Pending tasks | All pending tasks (any date) | Code | AUD-016 |
| Tasks | View button "Terminé" | `_view = completed` | — | — | — | Completed tasks | As expected | Code | AUD-016 |
| Tasks | Week ◀ ▶ | `_weekStart ± 7 days` | — | — | — | Monday–Sunday weeks | Drifts to Sunday–Saturday after crossing DST (Europe/Paris); chevrons announce "month" | Reproduced (simulation) | AUD-002, AUD-019 |
| Tasks | Member filter tiles / clear | `_person` | `workspacePeopleProvider` | RPC | `workspace_member_names` | Filter by assignee | Week view only; reset on view switch | Code | AUD-016 |
| Tasks | Checkbox complete / reopen | `setCompleted` | — | `save({completed})` | `household_tasks.completed` + trigger | Persist; animate after success | Not optimistic | Code, Disp. | — |
| Tasks | Card tap → details sheet → Edit / Delete | `_details` → `openEditor` / `deleteRecord` | — | `save` / `remove` | `household_tasks` | Edit or delete | As expected; delete zero-row silent | Code | AUD-020 |
| Task editor | Assignee chips | `_peopleOptions` | people | — | trigger `validate_household_member('assigned_to')` | Only workspace members | Enforced by DB; former member kept when unchanged | Disp. | — |
| Task card | Overdue indicator | `dayKey(now)` compare | — | — | `due_on` | Overdue when pending and past due | Correct (local date) | Code | — |

## 9. Calendar (`CalendarView`, `calendar_view.dart`)

| Screen | UI Action | Controller | Provider | Repository | Table/RPC | Expected Behavior | Actual Behavior | Verification Status | Issue ID |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Calendar | Month ◀ ▶ | `_month` | events, expenses (month), tasks (all) | `load` (calendar `or()` overlap filter) | `calendar_events`, `expenses`, `household_tasks` | Load month | As expected (UTC conversion of local bounds) | Test (helpers), Code | — |
| Calendar | Grid activity dots (finance, chore, event) | `_activities` | same | — | `spent_on`, `due_on`, `eventOnDay` | Dots for any visible day | Adjacent-month days lack dots (data not loaded) | Code | AUD-017 |
| Calendar | Tap day → spring day sheet | `_sheet(true)` | — | — | — | Show day's activities | Expenses + due tasks + events merged | Code | — |
| Day sheet | Tap activity → editor (expense / task / event) | `openEditor(kind, row)` | — | `save` | relevant table | Edit | As expected | Code | — |
| Day sheet | Delete event | `deleteRecord(calendar)` | — | `remove` | `calendar_events` | Delete event only | As expected | Code | AUD-020 |
| Calendar | "+" new event | `openEditor(calendar, day)` | — | `save` (insert) | title, description, category, all_day, starts_at/ends_at or start_date/end_date | Validate range; all-day inclusive | Client checks end ≥ start (all-day) / end > start (timed); DB check mirrors | Code, Disp. | — |
| Calendar | Load failures | — | — | — | — | Show retry | Only event failures shown; expense/task failures silent | Code | AUD-018 |

## 10. Relationship articles (flag `ENABLE_RELATIONSHIP_ARTICLES`, default off)

| Screen | UI Action | Controller | Provider | Repository | Table/RPC | Expected Behavior | Actual Behavior | Verification Status | Issue ID |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Library `/articles` | Load, refresh, pull-to-refresh | — | `publishedArticlesProvider(null)` | direct Postgrest, pages of 100 | `relationship_articles` (`status = published`) | Published only | As expected; RLS also hides drafts | Disp. (SQL suite), Local | AUD-009 |
| Library | Category chips | local `_category` | — | — | `category` | Filter | As expected (shown when > 1 category) | Code | — |
| Reader `/articles/:id` | Open article | — | `publishedArticlesProvider(id)` | Postgrest | same | FR fallback for missing EN; https cover only | As expected; Markdown links inert, images suppressed | Code | AUD-031 |

## 11. Database objects referenced by the client

| Object | Client use |
| --- | --- |
| `profiles` | select own, update `username` / `preferred_language` |
| `couples` | select (with embedded `couple_members(user_id)`) |
| `couple_members` | select own membership |
| `expenses`, `household_budgets`, `shopping_items`, `household_tasks`, `calendar_events` | select / insert / update / delete through `HouseholdRepository` |
| `relationship_articles` | select published (flag) |
| `realtime.messages` (Broadcast) | private channel `household:<id>` |
| RPCs | `ensure_my_profile`, `create_couple`, `update_couple_settings`, `create_partner_invitation`, `load_incoming_partner_invitations`, `load_outgoing_partner_invitations`, `accept_partner_invitation`, `decline_partner_invitation`, `revoke_partner_invitation`, `load_workspace_partner_name`, `workspace_member_names`, `leave_workspace` (flag) |
| Edge Function | `delete-account` (flag) |
| Not used by the mobile app | `invitations` (direct), `admin_users`, `is_article_admin()` (website only) |

## 12. Demo and legacy surfaces (not reachable in the production build)

`createAppRouter` mounts demo screens only when `activeSupabaseAuthProvider` is null (tests and legacy builds). In the production build the Supabase branch is always taken, so the demo data in `features/*/data/demo_*.dart` is not used by any production route.

The one production dependency on demo code is `profilePhotoProvider` (`core/services/demo_state.dart:90`). It drives `CoupleAvatar` in the dashboard and profile sheet (AUD-023). `localeProvider` (same file) is legitimately used for the pre-login language choice. Firebase repositories (`auth_repository.dart`, `user_profile_repository.dart`, `couple_workspace_repository.dart`) remain for the legacy integration tests only (AUD-029).

## Finance mapping after implementation — 1 December 2026 (local)

| UI control | Controller / provider | Repository call | Supabase |
| --- | --- | --- | --- |
| Finance tabs Dashboard, Expenses, Debts, Analysis | `FinanceView` | — | — |
| Month select (all tabs) | `financeOverviewProvider(month)` | `FinanceRepository.overview` | `rpc finance_overview` |
| Target card pencil and allocation card pencils | `_PlanEditor` | `setPlan` | `rpc set_budget_plan` |
| Expenses "+" / row tap | `openExpenseEditor`, `ExpenseEditor` | `saveExpense` (all, occurrence or following) | `rpc save_expense` |
| Category "Ajouter" tile | `ExpenseEditor._addCategory` | `addCategory` / `categories` | `expense_categories` insert and select |
| Expense trash | `deleteExpenseOccurrence` | `deleteExpense` | `rpc delete_expense` |
| Debts introduction "Ne plus afficher" | `DebtsTab._hideIntro`, `debtsIntroHiddenProvider` | `hideIntro` / `introHidden` | `profiles.finance_debts_intro_hidden` |
| Ledger rows | `financeLedgerProvider` | `ledger` | `rpc finance_debt_ledger` |
| Ledger checkmark | `DebtsTab._toggle` | `settle` / `reverse` | `rpc record_settlement` / `reverse_settlement` |
| New Balance form | `DebtsTab._addBalance` | `addBalance` | `rpc add_debt_balance` |
| Month sheet: edit or delete a manual balance | `DebtMonthSheet` | `updateDebt` / `deleteDebt` | `finance_debts` update and delete |
| Month sheet: payment form and reverse | `DebtMonthSheet` | `settle` / `reverse` | settlement RPCs |
| Analysis charts | `FinanceSummary` (pure) | `overview` | `rpc finance_overview` |
| Home Finance caption | `HouseholdHome` | `overview` | `rpc finance_overview` |
| Calendar finance activities | `CalendarView` | `occurrences` | `rpc finance_occurrences` |
| Live refresh | `householdRealtimeProvider` | — | Broadcast on `household:<id>`: finance table events, `membership`, `workspace` |
