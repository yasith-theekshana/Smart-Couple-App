# UI preservation report

The approved Flutter baseline is checkpoint `checkpoint/pre-finance-completion` at `ddb1b38`, which includes the restored design and its subsequent polish. The prior restoration history records reference comparisons and Android rendering. The reference website could not be fetched through the web tool in this pass. [Restoration history](STATUS.md)

The intentional development changes are removal of currency selectors from expense and budget editors and existing Supabase workspace settings, plus a registration link to the existing language picker. Initial workspace currency selection remains available. Finance Analysis selects the workspace currency for its primary display.

Finance Dashboard screenshots on Pixel 7 show the same card styling, typography, spacing, tab strip and bottom navigation. The screenshot files are `build/smartcouple-before.png` and `build/smartcouple-after-finance.png`. Full screen-by-screen and animation verification remain pending.
