# SmartCouple — Finance Feature Completion, Backend Integration and Full Project Audit

## 1. Project objective

Continue development of the existing SmartCouple Flutter application.

The original SmartCouple UI has already been restored and approved. The existing visual design is final.

The objective is to complete the backend integration, implement the newly approved Finance features, improve application-wide currency and language management, and verify that the application works correctly with real Supabase data.

Do not recreate the project from scratch.

Do not replace the existing architecture unnecessarily.

Extend the existing implementation while preserving completed development work.

## 2. CRITICAL — Protect the original UI design

This is a mandatory requirement throughout the entire development process.

Original design reference:

https://smart-couple-mobile-app-website.vercel.app/

Reference Finance implementation:

Smart-Couple-Mobile-App-Website/src/pages/test/MobileFinances.tsx

The current restored Flutter application is the approved visual baseline.

Do not redesign, modernize, simplify or replace the existing UI.

Preserve all existing:

- Colors and color palette.
- Typography.
- Font families.
- Font sizes and weights.
- Icons and icon styles.
- Logos and branding.
- Images and assets.
- Screen layouts.
- Card designs.
- Button designs.
- Input field designs.
- Border radius.
- Shadows.
- Padding and spacing.
- Bottom navigation design.
- Tab navigation design.
- Bottom sheets.
- Dialogs.
- Page transitions.
- Entrance animations.
- Press animations.
- Chart animations.
- Loading indicators.
- Completion animations.
- Existing design system components.

Preserve the existing royal blue, gold, cream and neutral color palette.

Use the actual existing AppColors, AppTypography, AppTheme, AppShadows and shared design components as the source of truth.

Do not introduce another design system.

### Rules for adding new functionality

When adding a new tab, form, field, card, table, button, dialog or data display:

- Reuse the existing design system.
- Follow the original reference website.
- Match existing colors, fonts, spacing and component styling.
- Reuse existing animation patterns.
- Maintain the same visual hierarchy.
- Maintain French and English localization.
- Maintain the existing application appearance.

Only modify UI elements directly required by the approved feature changes.

Do not make unrelated visual changes.

The backend must support the approved UI. Do not remove or simplify the UI merely because backend functionality is missing.

## 3. Mandatory STATUS.md maintenance

STATUS.md is the permanent development history of this project.

Read the entire STATUS.md before starting any work.

Never delete, replace, truncate, summarize away or overwrite existing historical information.

Preserve all previous:

- Development milestones.
- Completed development steps.
- Architecture decisions.
- Database migration records.
- Deployment records.
- Test results.
- Git commits.
- Backup branches.
- Recovery checkpoints.
- Known issues.
- Feature implementation records.
- Previous developer notes.
- Outstanding requirements.

Maintain STATUS.md continuously throughout development.

Do not wait until the entire task is completed before updating it.

Append a new dated entry:

- Before beginning each major development phase.
- After completing each major development phase.
- After implementing important features.
- After creating database migrations.
- After running verification tests.
- After identifying blockers.
- After resolving important issues.
- After creating Git checkpoints.
- Before stopping work.

Every new status entry must include:

- Date and time.
- Current development phase.
- Task objective.
- Current Git branch.
- Relevant Git commit.
- Files created.
- Files modified.
- Database changes.
- Implemented functionality.
- Verification commands.
- Actual test results.
- Known issues.
- Outstanding work.
- Deployment status.
- Recommended next step.

Clearly distinguish:

- Completed and verified.
- Implemented but unverified.
- Partially implemented.
- Locally implemented.
- Deployed to production.
- Blocked.
- Pending.

Do not mark functionality as completed without supporting evidence.

Before finishing each phase, verify that all previous STATUS.md history remains intact.

## 4. Current project architecture

Inspect the actual repository and verify the existing architecture.

Known project configuration:

- Application: SmartCouple.
- Platform: Flutter Android.
- Application ID: com.smartcouple.app.
- Backend: Supabase.
- Database: PostgreSQL.
- Authentication: Supabase Auth.
- State management: Riverpod.
- Navigation: GoRouter.
- Synchronization: Supabase Realtime.
- Default language: French.
- Secondary language: English.
- Default currency: EUR.

Supabase project:

rcloiccaojcbohrfcjxx

Previously reported development branch:

ui/original-restoration

Previously reported UI restoration commits:

- 27f49e0
- 3c52097

Previously reported recovery checkpoint:

checkpoint/pre-ui-restoration

Verify these details against the current repository.

Preserve the existing Supabase architecture.

Do not migrate back to Firebase.

Do not introduce a separate backend server.

Do not introduce paid services.

The normal application must use the real Supabase backend. Disposable local databases may be used for development and verification only.

## 5. Phase 01 — Initial project inspection and backup

Before modifying any application files:

1. Read STATUS.md completely.
2. Read README.md.
3. Read ADMIN_PANEL_INTEGRATION.md.
4. Inspect existing audit reports.
5. Inspect the entire Flutter project.
6. Inspect all Supabase migrations.
7. Inspect existing database verification scripts.
8. Inspect existing Edge Functions.
9. Inspect Git history.
10. Inspect the current working tree.
11. Identify existing uncommitted changes.
12. Identify the current production migration status using authorized read-only access.

Create a recoverable Git checkpoint before beginning implementation.

Do not discard existing uncommitted work.

Do not use destructive Git commands.

Do not reset the project to an older version.

Capture the current approved UI baseline through available screenshots and existing reference assets.

Record the initial inspection and recovery checkpoint in STATUS.md.

## 6. Phase 02 — Full project audit

Perform a complete technical, functional, architectural and security audit.

Audit all existing modules:

- Authentication.
- Registration.
- Email verification.
- Password recovery.
- User profiles.
- Couple workspace.
- Partner invitations.
- Home dashboard.
- Finance.
- Shopping.
- Household tasks.
- Calendar.
- Relationship articles.
- Account settings.
- Workspace departure.
- Account deletion.
- Realtime synchronization.
- Localization.
- Database security.

Trace every functional UI operation through:

UI → Controller → Riverpod Provider → Repository → Supabase API/RPC → PostgreSQL → Response → UI state.

Identify:

- Missing backend connections.
- Broken callbacks.
- Incorrect database mappings.
- Missing database fields.
- Missing repository methods.
- Incorrect calculations.
- Missing CRUD functionality.
- Hardcoded data.
- Demo data in production.
- Missing validation.
- Incorrect filters.
- Missing Realtime synchronization.
- Security vulnerabilities.
- Undeployed features.
- Missing test coverage.

Classify issues as P0, P1, P2 or P3.

Create or update:

- FULL_PROJECT_AUDIT.md
- UI_BACKEND_MAPPING.md
- FEATURE_GAP_REPORT.md
- AUDIT_TEST_RESULTS.md
- BACKEND_COMPLETION_PLAN.md

The audit must include all newly approved requirements described below.

Do not automatically implement unrelated prototype features that have not been approved.

Document unrelated feature gaps separately.

## 7. Phase 03 — Global currency management

### Objective

Use one shared household currency throughout the application.

Remove all independent currency selectors from individual modules.

### Initial currency selection

During the first partner's initial account/workspace setup, ask the user to select the household currency.

The currency must be selected before financial records are created.

Use EUR as the default selection.

Reuse the existing supported currency configuration where appropriate.

Store the selected currency at workspace level.

### Second partner behavior

When the second partner accepts an invitation and joins the workspace:

- Automatically inherit the workspace currency.
- Do not request another currency selection.
- Do not overwrite the existing workspace currency.

### Application-wide behavior

Use the workspace currency for:

- Home dashboard financial summaries.
- Finance Dashboard.
- Household budget.
- Individual allocations.
- Expenses.
- Recurring expenses.
- Debts.
- Debt settlements.
- Finance Analysis.
- Shopping prices, where applicable.
- Calendar expense information.
- All other monetary displays.

### Remove existing selectors

Remove individual currency selectors from:

- Expense creation forms.
- Expense editing forms.
- Budget forms.
- Allocation forms.
- Debt forms.
- Settlement forms.
- Workspace settings after initial setup.
- Other screens containing independent currency selection.

Remove only the relevant currency controls.

Preserve all surrounding UI design and animations.

### Backend enforcement

Do not rely exclusively on frontend validation.

Ensure new financial records use the authorized workspace currency.

Prevent clients from creating records using an unauthorized currency.

Do not allow ordinary workspace operations to change the selected currency after setup.

### Existing records

Inspect existing production records before implementing migration logic.

Do not silently relabel existing monetary amounts.

Do not perform automatic currency conversion.

Do not delete historical financial records.

If historical records contain multiple currencies, preserve their original values and currency information.

Report any migration conflicts requiring explicit approval.

## 8. Phase 04 — Global language management

### Objective

Use one centralized language preference for each user throughout the application.

Supported languages:

- French.
- English.

French remains the default.

### Initial account setup

Allow each user to select their preferred language during initial account setup.

Store the selected language in the user's profile.

The preference must persist after:

- Application restart.
- Logout and login.
- Session refresh.
- Application reinstall followed by login.

### Individual language preferences

Language is an individual preference, not a shared workspace setting.

The first partner may use French while the second partner uses English.

Both partners must continue sharing the same household data.

### Centralized localization

All screens must use the centralized application language provider.

Apply the selected language to:

- Navigation labels.
- Buttons.
- Forms.
- Validation messages.
- Error messages.
- Month names.
- Date formatting.
- Number formatting.
- Financial labels.
- Dialogs.
- Bottom sheets.
- Notifications generated by the application.
- Article content where available.

Remove redundant module-specific language selectors.

Retain one centralized language preference in the existing account/profile settings.

Do not translate user-created transaction names, task names, category names or other user-entered content automatically.

Preserve the existing visual design.

## 9. Phase 05 — Finance module structure

The Finance module must contain four sub-tabs in this order:

1. Dashboard.
2. Expenses.
3. Debts.
4. Analysis.

Add the Debts tab using the original reference website design.

Reuse the existing tab navigation component and animations.

Do not redesign the Finance screen.

All four tabs must:

- Use real Supabase data.
- Use the workspace currency.
- Use actual partner profile names.
- Support French and English.
- Synchronize between both partners.
- Persist data after application restart.
- Handle loading, empty and error states.
- Use the existing approved design system.

Remove hardcoded demo names such as Florian, Sophie, Jean and Monique from production functionality.

Use actual workspace member identities and profile names.

## 10. Phase 06 — Finance Dashboard and budget allocations

### Required Dashboard structure

Restore and complete the original three-card budget allocation system:

- Target household budget.
- First partner's monthly allocation.
- Second partner's monthly allocation.

Use the existing original card designs.

Preserve the original pencil editing control, recurring badges, typography, colors and animations.

### Target household budget

Allow authorized workspace members to:

- View the monthly target budget.
- Edit the target budget.
- Save the target budget.
- View the applicable budget for a selected month and year.

### Individual allocations

Allow both partners to view and manage their planned household contributions.

Use actual partner names.

Store allocations using stable member identifiers rather than display names.

Support independent allocation amounts for each partner.

The household target and combined allocations are independent values.

Do not automatically force their totals to match.

Calculate the allocation difference.

If the amounts do not match, provide a subtle indication using the existing design system.

### Recurring budget behavior

Support recurring monthly budget and allocation defaults.

Allow values to carry forward into future months.

Preserve historical monthly budget information.

Changing the current or future monthly budget must not silently modify previous months.

Use effective periods or another reliable approach consistent with the existing database architecture.

Avoid generating unnecessary duplicate records.

### Validation

- Budget amounts must be nonnegative.
- Allocation amounts must be nonnegative.
- Reject invalid numeric input.
- Use precise monetary arithmetic.
- Respect the selected currency's supported decimal precision.
- Prevent duplicate monthly budget records.
- Handle concurrent partner updates safely.

Do not initialize production accounts with the prototype's €5,800, €3,000 or €2,800 demo values.

Use an appropriate empty or zero state until real values are entered.

### Single-member workspace

The first partner must be able to configure the household budget before inviting a second partner.

Do not create a fake second member.

When the second partner joins, enable their allocation using their actual member identity.

## 11. Phase 07 — Finance Expenses

Complete the original Expenses tab functionality.

Preserve the existing two-step transaction form and original expense list design.

### Expense list

Display:

- Transaction name.
- Category.
- First partner's payment amount.
- Second partner's payment amount.
- Recurring indicator where applicable.
- Existing transaction actions.

Use actual partner names as column labels.

Support:

- Month-and-year filtering.
- Current month as the default.
- Date sorting.
- Alphabetical sorting.
- Empty-month state.
- Existing loading and error states.

Do not group unrelated transactions merely because their names, dates and categories match.

Each expense must have a stable unique identifier.

### Expense creation — Step 1

Preserve the existing category selection grid.

Support the original built-in categories:

- Rent.
- Groceries.
- Subscriptions.
- Fuel.
- Leisure.
- Other.

Allow custom category creation.

Custom categories must:

- Persist in Supabase.
- Belong to the workspace.
- Be available to both partners.
- Appear in the existing category grid.
- Prevent invalid or duplicate category names.

Allow the user to enter a transaction name.

Validate required fields before continuing.

### Expense creation — Step 2

Allow the user to select:

- Transaction date.
- First partner.
- Second partner.
- Both partners.

If the first partner is selected, display their payment amount field.

If the second partner is selected, display their payment amount field.

If Both is selected, display separate payment amount fields.

Use actual partner names.

Example:

Partner A paid 60.

Partner B paid 40.

The household expense total is 100.

Store this as one logical transaction with separate partner payment allocations.

The transaction must not be counted twice.

Use an atomic database operation when saving the expense and its related payment information.

### Expense validation

- Transaction name is required.
- Category is required.
- Transaction date must be valid.
- Selected payer must be a valid workspace member.
- Selected payment amounts must be positive.
- Total payment amount must be positive.
- Negative amounts are not permitted.
- Hidden payment fields must not affect validation.
- Switching payer must clear or exclude irrelevant values.
- Prevent duplicate submissions.
- Clear the form after successful submission.
- Do not indicate success before backend confirmation.

### Recurring expenses

Support:

- One-time expenses.
- Monthly recurring expenses.

Recurring expenses must continue correctly across calendar years.

Example:

An expense beginning in April 2026 must appear in applicable future months, including January 2027.

Do not reproduce the prototype's month-number-only recurrence logic.

Handle:

- Month-end dates.
- February.
- Leap years.
- Recurrence start dates.
- Recurrence termination.
- Individual occurrence changes.
- Future occurrence changes.

For dates that do not exist in a particular month, use the last valid day of that month.

Avoid duplicate recurring occurrences.

Use an efficient recurrence architecture suitable for Supabase Free.

Do not introduce unnecessary scheduled jobs.

### Expense editing

Allow authorized workspace members to edit existing expenses.

Support changes to:

- Name.
- Category.
- Date.
- Payer.
- Payment amounts.
- Recurrence.
- Expense responsibility split.

For recurring expenses, distinguish between editing one occurrence and editing future occurrences.

Preserve historical financial information.

### Expense deletion

Allow deletion of the selected expense.

Use a confirmation dialog matching the existing design system.

Do not delete unrelated transactions with matching names or dates.

For recurring expenses, distinguish:

- Delete this occurrence.
- Stop future occurrences.

Preserve historical occurrences unless explicitly selected for deletion.

### Calendar integration

The Calendar must display applicable expenses on their actual transaction or recurring occurrence dates.

Recurring expenses must appear in future calendar months correctly.

Do not generate duplicate Calendar entries.

### Analysis integration

All applicable expenses must contribute correctly to:

- Monthly household spending.
- Individual partner spending.
- Category spending.
- Remaining household budget.
- Individual remaining allocations.
- Existing Finance charts.

## 12. Phase 08 — Expense responsibility and automatic debt calculation

Payment amounts and financial responsibility are separate concepts.

The amount a partner paid does not necessarily represent their agreed share of an expense.

Add support for explicit expense responsibility rules.

Support:

- No automatic debt calculation.
- Equal split.
- Custom percentage split.
- Custom amount split.
- Full responsibility assigned to one partner.

Reuse the existing form controls, choice chips and bottom-sheet design.

Do not redesign the expense creation flow.

### Example 1

Partner A pays 100.

Partner B pays 0.

Responsibility is split equally.

Partner A is responsible for 50.

Partner B is responsible for 50.

Partner B owes Partner A 50.

### Example 2

Partner A pays 60.

Partner B pays 40.

Responsibility is split equally.

Partner B owes Partner A 10.

### Example 3

Partner A pays 60.

Partner B pays 40.

Responsibility is 60% and 40%.

No reimbursement is required.

### Calculation

Calculate:

Total expense = Partner A payment + Partner B payment.

Partner A reimbursement balance = Partner A payment − Partner A responsibility.

A positive balance means Partner B owes Partner A.

A negative balance means Partner A owes Partner B.

A zero balance means no reimbursement is required.

### Important requirements

- Responsibility totals must equal the expense total.
- Percentage splits must total 100%.
- Monetary rounding must be deterministic.
- Do not automatically assume all expenses are split equally.
- Do not generate debt for an expense without an approved responsibility rule.
- Do not generate duplicate debt records.
- Link automatic debts to their originating expense or recurring occurrence.
- Recalculate affected debt balances when an expense changes.
- Preserve settlement history.
- Do not silently erase completed settlements when an expense is edited.
- Handle adjustments explicitly when a previously settled expense changes.

## 13. Phase 09 — Finance Debts tab

Add the original Debts tab between Expenses and Analysis.

Use the original reference implementation in MobileFinances.tsx as the visual reference.

Preserve:

- Introductory card.
- Horizontal debt ledger.
- Month column.
- Two directional debt columns.
- Settlement checkmark.
- New Balance button.
- Inline balance form.
- Existing colors.
- Existing fonts.
- Existing animations.

Extend functionality using matching original design components.

### Introductory message

Support:

- Continue.
- Don't show this message again.

Continue dismisses the message for the current Finance visit.

Don't show this message again permanently saves the preference for the current user.

Store the preference reliably.

Support French and English.

### Monthly debt ledger

Display:

- Month and year.
- Amount Partner A owes Partner B.
- Amount Partner B owes Partner A.
- Settlement status.

Use actual partner profile names.

Use the workspace currency.

Display the latest period first.

Preserve original debt amounts after settlement.

Do not replace settled amounts with zero.

Do not create fake demo debt rows.

### Manual debt creation

The New Balance action must allow:

- Month-and-year selection.
- Amount owed in the first direction.
- Amount owed in the second direction.
- Add.
- Cancel.

Support multiple legitimate manual debt entries within a period while presenting an accurate monthly aggregate.

Do not create accidental duplicates.

### Validation

- Valid month and year.
- Nonnegative amounts.
- At least one positive debt amount.
- Valid workspace members.
- Correct workspace currency.
- No duplicate submissions.
- Clear form values after saving or canceling.

### Debt editing and deletion

Allow authorized partners to correct manual debt entries.

Use existing dialog and form designs.

Automatically generated debt entries must be corrected through their source expense or an explicit adjustment mechanism.

Do not allow manual editing to corrupt the relationship between an expense and its generated debt.

Preserve existing settlement history.

Prevent deletion from silently removing previously recorded payments.

### Net settlement

Calculate the net amount owed between partners.

Example:

Partner A owes Partner B 60.

Partner B owes Partner A 20.

Net settlement:

Partner A pays Partner B 40.

Keep both original directional amounts visible.

Display the net payment using the existing design system.

### Settlement functionality

Allow partners to:

- Mark a balance as settled.
- Record full settlement.
- Record partial settlement.
- View settlement history.
- View payment dates.
- View remaining outstanding balance.
- Reopen or correct a settlement.

A settlement records an actual reimbursement made outside the application.

Do not integrate payment gateways.

Do not initiate real money transfers.

### Partial settlement example

Partner A owes Partner B 100.

Partner A records a payment of 30.

Remaining debt is 70.

Partner A records another payment of 70.

Remaining debt is zero.

The balance becomes settled.

### Settlement security and consistency

- Validate settlement amount.
- Reject negative or zero payments.
- Prevent overpayment against the applicable outstanding balance.
- Validate payment direction.
- Record who created the settlement.
- Record settlement date and creation timestamp.
- Prevent duplicate settlement submissions.
- Handle concurrent partner settlement operations atomically.
- Preserve settlement history.
- Use explicit reversal or correction records when reopening a completed settlement.
- Do not silently delete financial history.

When the net balance is zero because opposing debts cancel each other, no payment is required.

Do not create a fake payment record.

### Manual and automatic debts

The ledger must support:

- Manually entered debts.
- Automatically calculated expense debts.

Clearly distinguish their sources.

Do not double-count the same debt through manual and automatic records.

Provide an understandable monthly aggregation of outstanding and settled amounts.

## 14. Phase 10 — Finance Analysis

Preserve the original Analysis tab design, charts, cards, colors and animations.

Replace incomplete or hardcoded calculations with real Supabase-backed financial data.

Use the same selected month and year across applicable Finance views.

### Household calculations

Household total expenses = Sum of applicable expense payments.

Household remaining = Target household budget − Household total expenses.

Budget utilization = Household total expenses / Target household budget × 100.

Handle a zero target budget safely.

Do not produce division-by-zero errors.

### Individual calculations

Partner A remaining allocation = Partner A planned allocation − Partner A expense payments.

Partner B remaining allocation = Partner B planned allocation − Partner B expense payments.

These values represent the original contribution-versus-payment calculation.

Do not silently replace this calculation with a debt-adjusted balance.

If a separate settlement-adjusted figure is introduced, label it clearly and calculate it separately.

### Allocation calculations

Combined allocations = Partner A allocation + Partner B allocation.

Allocation difference = Target budget − Combined allocations.

### Category analysis

Calculate category totals using actual expense data.

Support built-in and custom categories.

Preserve the existing chart design.

### Debt integration

Display applicable debt information where supported by the approved Finance design.

Do not count debt settlements as new household expenses.

Do not count manual debt declarations as household spending.

Do not double-count recurring expenses.

Do not double-count shared expenses.

### Historical accuracy

Use the budget and allocations applicable to the selected month and year.

Do not use the current month's budget for every historical month.

Handle negative remaining balances correctly.

Do not clamp overspending to zero.

Do not combine incompatible historical currencies.

## 15. Phase 11 — Database architecture and migrations

Inspect all existing database migrations before designing new tables.

Reuse and extend existing tables wherever appropriate.

Do not create duplicate database structures unnecessarily.

The required logical entities include:

- Workspace currency.
- User language preference.
- Household budget.
- Monthly budget allocations.
- Expense transactions.
- Expense payment allocations.
- Expense categories.
- Recurrence rules and occurrence exceptions.
- Expense responsibility splits.
- Manual debts.
- Automatically generated debts.
- Debt settlement records.
- Debt settlement corrections.
- User introductory-message preferences.

These are logical requirements, not mandatory table names.

Choose the actual schema after auditing the existing database.

### Database requirements

- Stable UUID identifiers.
- Appropriate foreign keys.
- Workspace ownership relationships.
- Unique constraints.
- Check constraints.
- Appropriate indexes.
- Exact monetary data types.
- Currency validation.
- Created timestamps.
- Updated timestamps.
- Audit fields.
- Atomic financial operations.
- Safe concurrency handling.
- Idempotent recurrence processing.
- Referential integrity.

Do not use floating-point arithmetic as the authoritative financial storage or calculation mechanism.

Use PostgreSQL numeric values or integer minor units as appropriate.

### Migration requirements

Create new forward-only migrations.

Do not rewrite previously deployed migrations.

Do not reset the production database.

Do not drop existing financial tables without an approved migration and preservation plan.

Preserve existing user accounts, workspace memberships, invitations and financial records.

Test all migrations against a disposable environment first.

Document every new migration in STATUS.md.

Do not deploy new migrations to production until I explicitly approve the migration plan and verification results.

## 16. Phase 12 — Security and authorization

All shared financial records must be protected by workspace membership.

Verify that:

- Anonymous users cannot access household data.
- Unverified users cannot access protected records.
- Users cannot access another workspace's records.
- Only authorized workspace members can read and modify shared financial records.
- Users cannot assign payments to unrelated accounts.
- Users cannot create debts involving unrelated accounts.
- Users cannot manipulate protected audit fields.
- Users cannot change the workspace currency through unauthorized requests.
- Users cannot bypass financial validation through direct API requests.
- Users cannot create duplicate recurring occurrences.
- Users cannot settle the same debt twice through concurrent requests.
- Users cannot access another workspace's Realtime channels.

Use appropriate RLS policies, database constraints and secure RPC functions.

Use least-privilege database grants.

Do not expose service-role keys or privileged credentials in the Flutter application.

Do not log sensitive credentials.

Do not weaken existing security policies to make new features work.

## 17. Phase 13 — Realtime synchronization

Both partners must share the same household financial information.

Extend the existing private workspace Realtime architecture.

Synchronize:

- Household budget changes.
- Individual allocation changes.
- Expense creation.
- Expense editing.
- Expense deletion.
- Custom category creation.
- Recurring expense changes.
- Manual debt creation.
- Automatic debt updates.
- Full settlements.
- Partial settlements.
- Settlement corrections.
- Finance Analysis calculations.
- Home dashboard financial summaries.
- Calendar expense information.

Verify:

- Subscription initialization.
- Correct workspace authorization.
- Provider invalidation.
- Reconnection.
- Application resume.
- Logout cleanup.
- Subscription disposal.
- Concurrent updates.
- Duplicate event handling.
- Stale data prevention.

Do not create unnecessary subscriptions for every individual UI component.

Reuse the existing synchronization architecture where possible.

Keep Supabase Free resource consumption reasonable.

## 18. Phase 14 — Existing module compatibility

After implementing the approved Finance changes, verify that existing modules remain functional.

### Authentication

Preserve:

- Email/password registration.
- Username.
- Email verification.
- Login.
- Password recovery.
- Session persistence.
- Logout.
- Authentication guards.

Do not introduce Google Sign-In.

### Couple workspace

Preserve:

- Workspace creation.
- Partner invitations.
- Invitation acceptance.
- Maximum two-member enforcement.
- Owner and partner roles.
- Existing workspace security.

### Home dashboard

Ensure financial summaries use the updated budget and expense calculations.

Preserve the original Home dashboard design.

### Shopping

Preserve existing shopping functionality.

Apply the shared workspace currency wherever monetary values are displayed.

Do not implement unrelated Shopping features without approval.

### Household tasks

Preserve existing task creation, assignment, completion, filtering and synchronization.

Do not redesign the Tasks screen.

### Calendar

Integrate the updated expense and recurrence data.

Preserve existing event and household task functionality.

### Relationship articles

Preserve the existing mobile article implementation and administrator integration contract.

The administrator website will be developed separately.

Do not recreate the administrator panel in the mobile application repository.

### Account management

Preserve existing workspace departure and account deletion implementations.

Do not enable undeployed production features without approval.

## 19. Phase 15 — Testing and verification

Run existing verification commands before and after each major implementation phase.

Required checks:

- flutter analyze
- flutter test
- Existing SQL verification suites.
- Existing REST verification suites.
- Existing Realtime verification suites.
- Existing concurrency verification suites.
- Android debug build.
- Android emulator verification.

Add meaningful automated tests for newly implemented functionality.

Do not modify tests merely to hide application failures.

### Currency tests

Verify:

- First partner selects currency.
- Second partner inherits currency.
- All monetary modules use the same currency.
- Unauthorized currency changes are rejected.
- Existing historical monetary records are preserved.

### Language tests

Verify:

- French selection.
- English selection.
- Individual partner preferences.
- Preference persistence.
- Correct month and date formatting.
- Correct localized validation messages.

### Budget tests

Verify:

- Target budget creation.
- Target budget editing.
- Individual allocations.
- Allocation difference.
- Recurring monthly defaults.
- Historical budget preservation.
- Zero-budget handling.
- Concurrent updates.

### Expense tests

Verify:

- First-partner expense.
- Second-partner expense.
- Shared expense.
- Custom category creation.
- Expense editing.
- Expense deletion.
- Monthly filtering.
- Year filtering.
- Recurrence across years.
- Month-end recurrence.
- Leap-year recurrence.
- Duplicate occurrence prevention.
- Hidden amount validation.
- Atomic payment storage.
- Calendar integration.

### Debt tests

Verify:

- Manual debt creation.
- Both directional debt amounts.
- Equal expense split.
- Custom percentage split.
- Custom amount split.
- No automatic debt option.
- Net settlement.
- Full settlement.
- Partial settlement.
- Settlement reversal.
- Overpayment rejection.
- Duplicate settlement prevention.
- Concurrent settlement operations.
- Expense edits affecting generated debts.
- Preservation of historical settlement records.

### Analysis tests

Verify:

- Household spending.
- Individual spending.
- Remaining budget.
- Remaining allocations.
- Category totals.
- Historical budget calculations.
- Recurring expense totals.
- Shared expense totals.
- Overspending.
- Zero-budget behavior.
- Exclusion of debt settlements from household expenses.

### Security tests

Use at least:

- First authorized partner.
- Second authorized partner.
- Unrelated authenticated user.
- Anonymous user.

Verify all access boundaries and financial integrity rules.

### Android functional testing

Use the existing Android emulator where available.

Verify actual user interactions, not only repository methods.

Test:

- Initial setup.
- Finance tab navigation.
- Budget editing.
- Expense creation.
- Expense editing.
- Expense deletion.
- Recurring expense selection.
- Debt creation.
- Partial settlement.
- Full settlement.
- Analysis updates.
- Application restart.
- Partner synchronization.

Use a disposable Supabase environment for write tests until production testing is explicitly approved.

Do not modify existing production SCQA1129 fixtures.

Record all actual results in AUDIT_TEST_RESULTS.md and STATUS.md.

Do not claim production verification when only local testing was performed.

## 20. Phase 16 — UI preservation verification

Compare the completed application with the approved original UI baseline.

Verify that existing screens retain:

- Original colors.
- Original typography.
- Original card styling.
- Original button styling.
- Original icon styling.
- Original layouts.
- Original navigation.
- Original animations.
- Original transitions.
- Original spacing.
- Original branding.

Capture before-and-after screenshots where possible.

Document every intentional UI change.

Permitted UI changes are limited to:

- Initial currency selection.
- Initial language selection.
- Removal of redundant currency selectors.
- Centralized language management.
- Restored budget allocation functionality.
- Shared expense payment fields.
- Recurring expense controls.
- Expense responsibility split controls.
- New Debts tab.
- Debt settlement controls.
- Required financial data displays.
- Necessary validation and error states.

All permitted changes must follow the existing approved design.

If unrelated visual changes are discovered, correct them before completing the phase.

Do not redesign any unrelated screen.

## 21. Phase 17 — Documentation

Create or maintain the following documentation:

### PROJECT_REQUIREMENTS.md

Document all approved requirements from this prompt.

### FULL_PROJECT_AUDIT.md

Document the initial project audit, findings and resolution status.

### UI_BACKEND_MAPPING.md

Map every supported UI action to its actual backend implementation.

### FEATURE_GAP_REPORT.md

Document missing features, completed integrations and remaining unapproved feature ideas.

### BACKEND_COMPLETION_PLAN.md

Document the implementation phases, dependencies and completion status.

### FINANCE_ARCHITECTURE.md

Document:

- Budget architecture.
- Individual allocations.
- Expense architecture.
- Shared payments.
- Recurrence.
- Expense responsibility.
- Debt calculation.
- Settlements.
- Financial analysis.
- Currency enforcement.
- Realtime synchronization.
- Database security.

### DATABASE_MIGRATION_PLAN.md

Document:

- Existing schema.
- New schema changes.
- Data preservation strategy.
- Migration dependencies.
- Local verification.
- Production deployment requirements.
- Recovery strategy.

### AUDIT_TEST_RESULTS.md

Document actual commands, test results, failures, skipped tests and blockers.

### UI_PRESERVATION_REPORT.md

Document the approved UI baseline and all intentional changes.

### STATUS.md

Continuously append dated development updates.

Never remove existing historical information.

## 22. Git and development workflow

Work in clearly defined phases.

Create a recoverable checkpoint before major changes.

Use focused Git commits for completed and verified phases.

Suggested implementation order:

1. Initial inspection and backup.
2. Full project audit.
3. Global currency management.
4. Global language management.
5. Finance database foundation.
6. Dashboard budget allocations.
7. Expense payment architecture.
8. Recurring expenses.
9. Expense responsibility splits.
10. Manual and automatic debts.
11. Debt settlements.
12. Finance Analysis.
13. Realtime synchronization.
14. Existing module compatibility.
15. Full automated and Android verification.
16. UI preservation verification.
17. Production migration preparation.

Update STATUS.md after every phase.

Do not combine all implementation work into one uncontrolled change.

Do not merge branches or push to GitHub without approval.

## 23. Development restrictions

- Do not redesign the application.
- Do not change the existing color palette.
- Do not replace existing fonts.
- Do not replace existing icons.
- Do not change unrelated screen layouts.
- Do not remove existing animations.
- Do not introduce another design system.
- Do not recreate the Flutter project.
- Do not replace Supabase.
- Do not migrate back to Firebase.
- Do not introduce paid services.
- Do not introduce a separate backend server.
- Do not introduce payment gateways.
- Do not recreate the administrator website.
- Do not expose privileged credentials.
- Do not reset production data.
- Do not delete existing user records.
- Do not silently convert historical currency amounts.
- Do not rewrite deployed migrations.
- Do not deploy new production migrations without approval.
- Do not deploy Edge Functions without approval.
- Do not enable undeployed feature flags without approval.
- Do not modify unrelated production records.
- Do not remove previous STATUS.md information.
- Do not claim unverified functionality is completed.
- Do not perform Android release signing.
- Do not submit the application to Google Play yet.

## 24. Execution instructions

Begin by inspecting the actual project and reading the complete STATUS.md.

Create a recoverable checkpoint.

Perform the full project audit before implementing changes.

Use the approved requirements in this prompt as the final scope for the current development phase.

After the audit, proceed with the approved implementation phases in the correct dependency order.

You are authorized to implement the approved features and necessary integration corrections in the development branch and disposable verification environment.

You are not authorized to perform production deployments, destructive migrations, unrelated feature development or unrelated UI changes.

If an implementation decision risks existing financial records, changes the approved visual design beyond the specified features, or requires destructive database operations, stop that specific operation and report the issue.

Continue independent development tasks where possible.

Do not stop unnecessarily after every small task.

Continuously maintain STATUS.md.

## 25. Final completion report

After completing the authorized development phases, provide:

- Initial audit findings.
- Resolved issues.
- Remaining issues.
- Completed Finance features.
- Global currency implementation status.
- Global language implementation status.
- Dashboard budget allocation status.
- Shared expense implementation status.
- Recurring expense implementation status.
- Automatic debt calculation status.
- Manual debt implementation status.
- Partial and full settlement status.
- Finance Analysis status.
- Realtime synchronization status.
- Database migration status.
- Security verification results.
- Automated test results.
- Android functional test results.
- UI preservation verification.
- Git commits and checkpoints.
- Documentation locations.
- Remaining production deployment requirements.
- Remaining release blockers.
- Recommended next development step.

Clearly identify what is verified locally and what is verified in production.

Confirm that all previous STATUS.md historical information remains intact.

Confirm that the original approved UI design, colors, typography, components and animations remain unchanged except for the explicitly approved feature additions and removals.

The final application must look like the original SmartCouple design while supporting complete, persistent and secure financial functionality.

Begin development now.

---

## Implementation status note — 1 December 2026

The requirements above are unchanged. For the implementation and its verification status, see the latest STATUS.md entries, [FEATURE_GAP_REPORT.md](FEATURE_GAP_REPORT.md) ("Finance status after implementation") and [FINANCE_ARCHITECTURE.md](FINANCE_ARCHITECTURE.md) ("Implemented design").
