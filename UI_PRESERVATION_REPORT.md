# UI preservation report

The approved Flutter baseline is checkpoint `checkpoint/pre-finance-completion` at `ddb1b38`, which includes the restored design and its subsequent polish. The prior restoration history records reference comparisons and Android rendering. The reference website could not be fetched through the web tool in this pass. [Restoration history](STATUS.md)

The intentional development changes are removal of currency selectors from expense and budget editors and existing Supabase workspace settings, plus a registration link to the existing language picker. Initial workspace currency selection remains available. Finance Analysis selects the workspace currency for its primary display.

Finance Dashboard screenshots on Pixel 7 show the same card styling, typography, spacing, tab strip and bottom navigation. The screenshot files are `build/smartcouple-before.png` and `build/smartcouple-after-finance.png`. Full screen-by-screen and animation verification remain pending.

## Finance implementation — 1 December 2026

Visual evidence was captured on `emulator-5554` (Pixel 7 class, 1080 × 2400). The build is a debug APK connected to the disposable local Supabase stack. The screenshots are local artifacts in `build/finance-verification/` (`01`–`19`).

**Unchanged.**
- Colours (`AppColors`), Playfair Display and Inter typography, and Font Awesome icons.
- The Home dashboard, workspace card, shortcut cards and bottom navigation (`01-home-fr.png`).
- The Shopping, Tasks and Calendar layouts. The Calendar gains only the finance occurrences on their dates (`17`, `18`).
- The Finance tab strip style, month selects, transaction table, chart cards and bar animation, and the category grid and sheet styling.

**Approved additions, built only from existing components** (`AppCard`, `AppPill`, `AppChoiceChips`, `AppFieldLabel`, the editor field style, `showAppSheet`, `showAppDialog`, `AppButton`, `Pressable`):

| Addition | Reference match | Evidence |
| --- | --- | --- |
| Debts tab between Expenses and Analysis | Same tab style; all four labels fit at 1080 px. The strip scrolls only if labels overflow, like `overflow-x-auto`. | `02`, `09` |
| Target budget and two allocation cards | `border-2 border-gold rounded-2xl`, pencil control, gold Recurring pill, round user icon | `04` |
| Budget/allocation editor sheet | Existing sheet title, field, chips and gold button | `03` |
| Payer chips, per-payer amounts, recurrence toggle, responsibility chips and preview | Original step-2 controls (`Alex / Sam / Les deux`, the `Chaque mois` toggle) | `07`, `08` |
| Debts introduction card | `rounded-[40px]`, gold top stripe, pulsing heart, navy Continue button, gray "don't show again" link | `09` |
| Monthly ledger and checkmarks | Gold header, "{A} doit {B}" with gold "doit", navy settled checkbox | `10`, `11` |
| New Balance form | Outlined gold button and the inline `bg-bgGray border-2 border-gold` form | widget test |
| Month details sheet | Existing sheet, with rows styled like the Analysis breakdown rows | `12`–`14`, `19` |
| Savings chart | The reference's third chart restored with the existing chart card | `16` |

**Fixed during verification.**
- The ledger's settlement column was initially clipped at phone width. The columns were narrowed so all four fit.
- The French direction label had a double space ("doit  à"). A dedicated localized string replaces it.

**Not changed.** No colours, fonts, spacing tokens, shadows, animations or transitions were added or modified.
