# SmartCouple Tasks Weekly tab analysis

**Reviewed 2 December 2026 (Asia/Colombo).** Scope is the original website's Mobile Test → Tasks → Weekly screen, the task and room controls reachable from it, and the handoff of the same task data to Calendar. The original Mobile Test opens directly at the deployed root. Choose the broom in the bottom navigation or the Tasks shortcut from Home. Weekly is selected automatically on entry. [Deployed reference](https://smart-couple-mobile-app-website.vercel.app/)

## 1. Source and verification

The website checkout is the sibling folder `../Smart-Couple-Mobile-App-Website`, at `3d63152a78b248c551c7d5e0d6af44954a9c5f1c`. The actual component is `MobileMenages.tsx`. `MobileAppTest.tsx:9,195–199` imports and mounts it directly. The checkout has no `MobileTasks.tsx`. The deployed JavaScript `index-cuRjelaZ.js` and CSS `index-BVlnGvJK.css` were byte-identical by SHA-256 to the corresponding files in the checkout's `dist-mobile/assets/`. Line references below are to the readable website checkout. The interaction checks used an isolated Chromium session. Date edge cases were checked with the original JavaScript operations in Node under the stated time zones.

Browser checks covered opening Weekly, both week arrows, room filtering and clearing, shared completion and reopening across weeks, create validation and confirmation, edit prefill and cancellation, immediate deletion, and fixture restoration on refresh. The edit-confirm payload and Calendar handoff were traced in source.

| Source file in website checkout | Relevant exact lines |
| --- | --- |
| `src/main-mobile.tsx` | 1–10, standalone Mobile Test entry |
| `src/App.tsx` | 15, 35, Mobile Test route in the full website |
| `src/pages/test/MobileHome.tsx` | 70, Tasks shortcut |
| `src/pages/test/MobileAppTest.tsx` | 15–30, language, active view and seed rows. 115–133, handset shell. 195–199, Tasks and Calendar consumers. 206–236, bottom navigation |
| `src/pages/test/MobileMenages.tsx` | 6–47, defaults and state. 49–116, date navigation and filtering. 118–189, mutations. 193–252, header and week picker. 255–322, room controls. 324–401, list. 404–504, editor. 506–529, options sheet |
| `src/pages/test/MobileTypes.ts` | 3–11, task interface |
| `src/pages/test/MobileCalendar.tsx` | 26, initial selection. 53–79, local grid dates. 84–127, shared task projection. 193–218, daily task dots. 260–279, daily task rows |
| `src/pages/test/translations.ts` | 28, 48, 126, 146, shell and cancel labels. 204–235, category and task-name translation helpers |
| `src/index.css` | 1–29, fonts, colors, shadows and base styles. 40–43, 55–57, inline category form entrance |

## 2. Weekly view

| Feature | Actual behavior | Source |
| --- | --- | --- |
| Weekly calendar layout | The only date control is a horizontal week-range bar, with left and right chevrons and a centered uppercase range. Rooms & Areas and a single scrollable list sit below it. | `MobileMenages.tsx:241–269,324–336` |
| Default week | The component initializes to Monday **6 April 2026** and renders through Sunday **12 April 2026**. This is a fixed demo week. Opening Tasks again after leaving it remounts the component and resets the week and room filter. | `MobileMenages.tsx:24–32,49–75`, `MobileAppTest.tsx:17–19,195–199,216–222` |
| Previous / Next | Each chevron changes the local date by seven calendar days. The active room filter remains applied across week changes. Tapping the Weekly button clears the room filter and keeps the current week. | `MobileMenages.tsx:77–81,216–224,241–251` |
| Day selection and highlighting | There are no day cells, individual day selection, today marker, selected-day styling or daily task dots in Weekly. A date printed on a card is a label. | `MobileMenages.tsx:241–252,356–375` |
| Counter | A single total counts the visible rows after week and room filtering. It includes pending and completed tasks and counts a shared task once. It uses the singular noun for both zero and one. There are no daily or pending/completed subtotals in Weekly. | `MobileMenages.tsx:96–116,324–336` |
| Room filter | Tap a tile to filter by the stored zone name case-insensitively. The tile stays selected if tapped again. Clear or Weekly removes the filter. The seven default rooms are Kitchen, Living Room, Bedroom, Bathroom, Garden, Laundry and Others in English. Custom rooms appear in the same grid. | `MobileMenages.tsx:6–14,111–113,217,257–295`, `translations.ts:204–222` |
| Partner filter | Weekly has no partner filter. Its tiles represent rooms. The assignee controls live in the editor, and cards carry assignee badges. | `MobileMenages.tsx:96–116,257–295,364–367,465–473` |
| Grouping and sorting | One flat list in the incoming array order. There are no date, zone, or partner sections and no sorting by date, status or priority. A new row appends, an edit keeps its position, and completion does not move it. | `MobileMenages.tsx:96–116,118–138,187–189,324–336` |
| Pending and completed | Both statuses are shown whenever the date/recurrence and room filters include the row. | `MobileMenages.tsx:96–116,336–388` |
| Empty | The same centered pale sparkles and tidy message appears for any zero-row result, including a room with no matches. No separate missing-data, loading or retry state is implemented for the synchronous task list. | `MobileMenages.tsx:324–399` |

**Reproducible baseline.** The first week has seven seeded tasks, of which two are completed. The following week, 13–19 April, shows the four recurring rows. Garden in that following week shows zero. [Seed rows, `MobileAppTest.tsx:22–30`](../Smart-Couple-Mobile-App-Website/src/pages/test/MobileAppTest.tsx) · [Filter and list, `MobileMenages.tsx:96–116,324–399`](../Smart-Couple-Mobile-App-Website/src/pages/test/MobileMenages.tsx)

## 3. Add Task form

Create is the plus button in the Weekly header. It opens a two-step bottom sheet over Weekly. Each open starts a fresh blank task, independently of the selected week and room. Weekly has no selected day to pass to the editor. The date is initialized from the current UTC calendar date even while the list views April 2026 or a different filtered week.

| Step and field | Input, defaults and options | Requirement, validation and saved value | Source |
| --- | --- | --- | --- |
| 1 · Household zone | Single-select tile grid of the seven built-in zones and current custom zones. Starts with nothing selected, even when Weekly is room-filtered. | A truthy selection is required for Continue. The stored zone-name string is saved in `category`. Create/edit handlers contain an `Autres` fallback for a falsy value, although Continue normally prevents reaching Confirm that way. | `MobileMenages.tsx:6–14,118–136,218–223,428–451` |
| 1 · Task name | Single-line text input, empty on create. | Continue checks whether the string is truthy. There is no trimming, length limit or duplicate check, so whitespace alone passes. The raw string is saved in `name`. | `MobileMenages.tsx:118–136,218–223,438–453` |
| 2 · Assignee | Three mutually exclusive buttons. Florian is the default. Options are Florian, Sophie, and Florian & Sophie. | A value is always present with the normal controls. There is no unassigned option and no membership validation. Saves the chosen literal in `assignedTo`. | `MobileMenages.tsx:118–136,218–223,465–473` |
| 2 · Date | Native date input, prefilled with the UTC ISO date when Create is opened. | There is no required, min/max, past-date or reference-week check. The user can clear the field and still Confirm. A normal choice saves the date-only `YYYY-MM-DD` string, and clearing can save an empty string in `date`. | `MobileMenages.tsx:118–143,218–223,475–478,489–495` |
| 2 · Recurrence | One repeat-icon toggle, initially Once. The other state is Weekly. | Always present on step 2. There are no schedule parameters. Saves a Boolean `isRecurrent`. | `MobileMenages.tsx:118–136,218–223,480–486` |

Those five controls are the entire task form. There are no description, time or priority fields, including on edit. Fields are conditionally displayed by step. The two recurrence states use the same fields and the same Confirm action. [Editor markup, `MobileMenages.tsx:418–501`](../Smart-Couple-Mobile-App-Website/src/pages/test/MobileMenages.tsx)

**Create workflow**

1. Tap **Create**, choose a room and enter a task name.
2. Tap **Continue** to advance. This writes nothing to the task array.
3. Choose an assignee, enter or keep the date, and optionally switch Once to Weekly. **Back** returns to step 1 with the draft preserved.
4. Tap **Confirm** to append a new pending task with a string ID from `Date.now()`. The sheet closes and draft state resets. Weekly keeps its existing date range and room filter, so a newly saved one-time task can be outside the visible result. Confirm is also the edit-save action. The task editor has no separate Add or Save button.
5. **Cancel** or tap the backdrop to close without saving. Opening Create again resets the draft, and opening Edit reloads the stored values.

Source `MobileMenages.tsx:118–158,216–224,404–451,465–501`.

**Add Category workflow.** Tap **Add Category +** to reveal an inline, autofocus, single-line name field. **OK** adds a truthy name with a navy star tile and clears the input. **X** hides the input and keeps the draft until a later successful add or remount. The ID is lowercased and whitespace runs become hyphens. Names are stored verbatim with no trim, duplicate rejection or length check. Custom tiles have a red cross that immediately removes the tile and clears the filter if it was selected. Removing a tile does not modify tasks bearing the name. The seven built-ins have no remove control. Source `MobileMenages.tsx:27,33–34,164–185,269–319`.

## 4. Assignment

The prototype models three string values and shows exactly one gold badge per card. A shared assignment is the single literal `Florian & Sophie`, with one row, one checkbox and one contribution to the weekly total. There are no per-partner completion records, independent participation states or authenticated partner accounts in this view. Each partner name is hard-coded, and any available card can be edited, completed or deleted in the same demo session. Use the editor's assignee row to change who the task is for. Source `MobileTypes.ts:3–11`, `MobileMenages.tsx:118–138,187–189,330–350,364–367,465–473,506–525`.

## 5. Recurrence

- **In Weekly:** Once uses the date filter. Weekly sets `isRecurrent = true`, which immediately passes the week filter for every week, including weeks before the stored date. There is no occurrence calculation or date projection in this tab. The card and options refer to the series row and the card always prints the original date. The room filter still applies. Source `MobileMenages.tsx:96–116,336–374,480–486`.
- **Completion:** The checkbox toggles the one row's status. The same state appears in earlier and later weeks, with no new row, reset, per-week completion, or next date. Reopening acts on the same row. Source `MobileMenages.tsx:187–189,336–354`.
- **Edit / delete:** The options sheet edits or removes the whole row. Renaming, redating, changing the rule to Once, or deleting applies wherever that row previously appeared. There is no occurrence selection, skip, series end, or this-and-following option. Source `MobileMenages.tsx:118–162,517–525`.
- **Calendar consumer:** Calendar separately projects a recurring date on the same parsed weekday on or after the stored date, with a derived ID combining row ID and date. Once matches the exact date string. This is computed display data only. The projection omits status, so completing a recurring task in Weekly does not remove it from Calendar or mark a particular Calendar occurrence complete. Source `MobileCalendar.tsx:84–127,193–218,260–279`.

## 6. Task cards, completion and task options

| Interaction or display | Actual behavior | Source |
| --- | --- | --- |
| Card information | Translated name where a built-in mapping exists, a small gold repeat icon when recurring, one gold assignee badge, the translated zone label and the original date as day/month. The date line is string formatting, with no time, overdue treatment or occurrence date. | `MobileMenages.tsx:356–375`, `translations.ts:204–235` |
| Complete or reopen | Tap the checkbox to toggle pending ↔ completed. The button stops the card click, so the options sheet stays closed. A completed shared task is complete for the entire row. | `MobileMenages.tsx:187–189,337–354` |
| Counters and visibility | The weekly total is unchanged on a toggle because it counts both states. There are no daily counters. The completed task stays in the same position. | `MobileMenages.tsx:96–116,187–189,324–350` |
| Completion presentation | The left stripe and checkbox turn gold, a white check appears, and the name, assignee pill and metadata drop to 60% opacity. The card adds a faint gold background class and right padding for a gold Done badge with white double-check. Cards opt into Motion layout animation and have CSS transitions. The check icon and badge are conditionally inserted without a dedicated exit animation. | `MobileMenages.tsx:337–388` |
| Tap the card body | Opens **Task Options** with the translated task name and three actions: Edit Task, Delete Task and Close. The sheet provides an action menu with the title, rather than a separate read-only field overview. Close and the backdrop dismiss it. | `MobileMenages.tsx:341–344,506–529` |
| Edit | Tap Edit Task. The options sheet closes and the two-step editor opens at step 1 with the stored zone, name, assignee, date and recurrence. Continue, Back, Confirm and Cancel behave as in creation. Confirm replaces editable fields on that ID and retains status and array position. A removed custom room can remain in the draft and pass Continue even though the room tile is unavailable. | `MobileMenages.tsx:118–158,418–501,517–519` |
| Delete | Tap Delete Task to remove the row immediately and close the sheet. There is no confirmation, undo, or single-occurrence choice. Cancel deletion by closing the options sheet before tapping Delete. | `MobileMenages.tsx:160–162,520–525` |

## 7. Date calculations and reproduced defects

**Week arithmetic.** The code copies the local anchor, interprets Sunday as weekday 7, and shifts any non-Monday anchor back with `setHours`. The filter explicitly normalizes start to Monday 00:00:00.000 and end to Sunday 23:59:59.999. The end uses `setDate(start.getDate() + 6)`. Both navigators use calendar-date arithmetic rather than elapsed milliseconds. Month and year rollovers are automatic. The long header formats both endpoints with localized month names and omits years, so 28 December 2026–3 January 2027 is correct but the year is implicit. Source `MobileMenages.tsx:49–94`.

**DST check.** Re-running the original date operations in Europe/Paris preserved the Monday/Sunday bounds for 23–29 March 2026 (spring change) and 19–25 October 2026 (fall change), and moved correctly to the following Monday. The source does not exhibit the elapsed-duration navigation drift recorded historically for Flutter in STATUS. The defect here is the separate UTC/date-only mismatch below.

| Finding | Reproduction or consequence | Source |
| --- | --- | --- |
| One-time Monday tasks can appear in the previous week west of UTC | `new Date("2026-04-06")` is UTC midnight. In America/Los_Angeles it's Sunday 5 April at 17:00 local. The task fails the 6–12 April test and passes the 30 March–5 April test. In Paris and Colombo it stays in the expected week. | `MobileMenages.tsx:83–103` |
| Create can default to the wrong local day | At 02:00 on 2 December in Colombo, `toISOString().slice(0, 10)` yields 1 December. The corresponding forward shift can happen late in the evening west of UTC. | `MobileMenages.tsx:41–46,140–143,218–223` |
| Recurring tasks appear before they begin and show a stale date | A recurring April seed appears when browsing the week before its date as well as every later week. The text remains the seed date. | `MobileMenages.tsx:99–103,372–374` |
| Blank date can be saved | Clearing the date and confirming creates an invalid date for the one-time filter, so the task disappears from Weekly. If Weekly recurrence is on, it bypasses the filter and appears with blank date text, while Calendar cannot project the invalid date. | `MobileMenages.tsx:99–103,129–138,372–374,475–495`, `MobileCalendar.tsx:95–120` |
| Calendar's own initial selection uses UTC | Calendar initializes its selected date from local midnight via ISO serialization, but grid day keys use local components. In Colombo this can initially select 5 April while the fixture anchor is 6 April. This is a related Calendar handoff discrepancy, independent of Weekly navigation. | `MobileCalendar.tsx:26,53–79,193–218` |
| Overdue | Weekly defines no overdue bucket, style or carry-forward rule. A past one-time task remains reachable in its own week, and a recurring past task follows the recurrence bypass. | `MobileMenages.tsx:96–116,336–388` |

## 8. Data and persistence

| Field | Stored representation |
| --- | --- |
| `id` | String. Seeded keys or timestamp in milliseconds converted to a string. |
| `name` | Task name string, unchanged by localization at write time. |
| `category` | Zone display name in the source data, generally a French built-in label or a custom string. |
| `assignedTo` | One of Florian, Sophie, Florian & Sophie. |
| `date` | String intended as a date-only `YYYY-MM-DD` value. |
| `status` | `À faire` or `Terminé`, with all new tasks pending. |
| `isRecurrent` | Optional Boolean in the interface, explicitly Boolean on create/edit. |

Source `MobileTypes.ts:3–11`, `MobileAppTest.tsx:22–30`, `MobileMenages.tsx:118–143,187–189`.

- **Tasks** live in the Mobile Test parent's React `useState` array. Create, edit, checkbox and delete update that array. Switching views inside Tasks or navigating away and back within Mobile Test keeps the tasks. The same array is the input to the other Tasks views, which are outside the scope of this report. Reloading or remounting the parent resets tasks to the fixture set. There is no task localStorage, API, Supabase or external sync in the traced path. Source `MobileAppTest.tsx:15–30,195–199`, `MobileMenages.tsx:16–24,96–116,118–162,187–189`.
- **Room catalog and selection** live in the Tasks child. They reset on leaving Tasks and returning, although tasks with those room names can remain in the parent array. Custom zones can therefore disappear from both grids while their label stays on an existing card. Source `MobileMenages.tsx:26–34,164–185,269–295,428–435`, `MobileAppTest.tsx:195–199`.
- **Calendar** receives the same parent array. Task markers and the day list are derived from that data by Calendar's own date logic. A completed task still supplies a chore marker. Weekly and Calendar can disagree on whether a recurring task should appear before its anchor. Source `MobileAppTest.tsx:195–199`, `MobileCalendar.tsx:95–127,193–218,260–279`.

## 9. UI to preserve in Flutter

| Area | Reference treatment | Source |
| --- | --- | --- |
| Color and type | Royal navy `#1F4E79`, gold `#D4AF37`, light gold `#F4E4BC`, background gray `#F8F9FA`, white content, cream status/navigation `#FFF9E5`, Tailwind gray secondary labels and red delete actions. Business text and controls inherit Inter. Main and sheet titles are bold Playfair Display. Styles use uppercase and tight or wide tracking according to context. | `src/index.css:1–29`, `MobileAppTest.tsx:115–128,206–232`, `MobileMenages.tsx:194–249,421–425,458–462,512–525` |
| Shell and header | The website demo handset is 375×812 CSS px with a navy frame. Within it, the white Tasks surface has a padded chevron/title row and four compact equal-width buttons with 8 px gaps, 12 px corners and 2 px borders. The selected Weekly tile is navy and white with a medium shadow, while the other header actions are white with gold outlines. Solid icons are calendar-week, plus, clock and double-check. The selected broom in the bottom bar is navy, scales to 110%, gains a tinted rounded tile, exposes its label and uses a sliding dot. | `MobileAppTest.tsx:115–133,206–236`, `MobileMenages.tsx:194–239` |
| Week range and rooms | Gray week bar, rounded 16 px corners, soft shadow, hairline-looking translucent gold 2 px outline, 16 px padding and muted navy chevrons. Its centered range is 10 px bold, tracked and uppercase. Room tiles form a four-column 12 px-gap grid with 16 px corners, 12 px padding and 32 px colored icon squares. Symbols/colors are utensils/orange, couch/blue, bed/indigo, sink/cyan, leaf/green, shirt/pink, ellipsis/gray, and custom star/navy. Active filter is raised and scaled to 105% with a navy background. Add Category uses a dashed gold outline. | `MobileMenages.tsx:6–14,164–171,241–321` |
| List and cards | Main scroll area has 24 px horizontal and 32 px bottom padding. The 11 px section label and 9 px count are tracked uppercase. Cards have a 12 px vertical gap, 16 px interior padding, 16 px radius, translucent gold border, soft shadow and 6 px stripe. The checkbox is 24 px square rounded to 8 px. The 12 px title truncates, and assignee, zone and date use distinct compact styles. A 16 px right inset anchors the completed badge. | `MobileMenages.tsx:255–256,324–399` |
| Editor and options | Both are white bottom sheets with 40 px top corners, a 4 px gold top rule, 32 px padding and a 48×6 px pale handle. The overlay is navy at 40% with a small backdrop blur. Sheet title is 20 px serif with uppercase tracking. Step 1 has four room columns, gold selected tiles and a gray input with slim gold border. Step 2 has three assignee columns with navy active state, a two-column date and repeat row, outlined Back and gold Confirm. Options uses a navy pencil button, red trash action and bordered Close. Global bottom navigation sits outside the sheet overlay. | `MobileMenages.tsx:404–529`, `MobileAppTest.tsx:131–133,204–236` |
| Shadows and motion | Soft shadow is `0 10px 20px rgba(0,0,0,.05)`. Premium sheet shadow is `0 20px 40px rgba(31,78,121,.1)`. The overlay fades, the editor slides vertically with spring stiffness 200/damping 25, and the options sheet uses the same translation with Motion defaults. Cards use layout motion and CSS transitions, room selection changes scale, and the inline category form fades up over 0.8 s. Preserve the existing states, spacing and motion feel when correcting behavior. | `src/index.css:14–15,40–43,55–57`, `MobileMenages.tsx:275–290,299–300,337–388,404–417,506–509` |

## 10. Limitations and recommended requirements

**Implemented in the reference.** Seven-day navigation by range, room filters, custom room add/remove for the current Tasks mount, one combined result count, ordered cards and a shared checkbox, a two-step create/edit flow, immediate row removal, and Calendar display based on the shared in-memory data.

**Incomplete prototype behavior.** The default date is fixture-driven, the two UTC/local mismatches affect date semantics, and the repeat marker has no independent Weekly occurrences. Missing validation accepts blank dates, whitespace-only titles and duplicate rooms. Timestamp IDs can collide if multiple creations share the same millisecond. Category removal or remount leaves names on tasks without a corresponding tile. The zero counter uses singular grammar. Day cells, indicators, date selection, partner filters, overdue signals, an occurrence menu and delete confirmation are absent from the reference and need a product decision before any addition. Source `MobileMenages.tsx:26–32,41–47,83–116,118–185,241–322,324–399,438–495,506–525`.

**Missing backend functionality.** There is no durable task/category record, identity or workspace authorization, multi-client synchronization, recurrence exception or completion history. There is no storage-level uniqueness, audit data, concurrency control or save/retry contract in the web prototype.

**Recommended Flutter requirements**

1. Keep the original week-range bar, room grid, flat cards, options and two-step form. Use real local today on entry and validate task name, zone and date. Define the Create default explicitly as local today, or as an intentional in-week date when browsing another week. Do not present a selected-day default unless day selection is approved.
2. Evaluate date-only values as calendar days using the agreed workspace time zone for today. Use Monday-inclusive and next-Monday-exclusive bounds with calendar-day arithmetic. Test DST, Sunday and Monday boundaries, month/year rollovers and time zones east and west of UTC. Define how a save outside the current filters is acknowledged.
3. Resolve assignees from the workspace roster and keep Both as one task and one visible occurrence. Decide whether to keep shared completion at the occurrence level. If recurring rows become true occurrences, show their occurrence dates, and use the same recurrence semantics in Weekly and Calendar.
4. Decide edit and delete scope before introducing occurrence actions. If approved, explicitly support this occurrence, following occurrences or the entire series as applicable. Keep loading, empty and failed-save states distinct, preserve drafts on failure, and keep the reference visual treatment.

**Recommended Supabase requirements**

1. Review the existing task implementation against the verified contract. Store date-only values as SQL `date`, use UUID record IDs and workspace-scoped categories with stable IDs, and resolve assignees through workspace membership with member-only read/write policies. Enforce trimmed-name, category and date rules in the write path.
2. If true weekly recurrence is approved, give each occurrence a stable key consisting of series ID and occurrence date. Represent completion and any exceptions per occurrence and validate assignment and completion changes transactionally. Make retries idempotent and ensure two partner sessions see one shared outcome.
3. Have Weekly and Calendar read a common date-range projection. Test one-time and shared CRUD, both partners' synchronization, outsider isolation, recurrence anchoring and independent completion, deletion scope, persistence on reload, and behavior across daylight-saving boundaries before approving rollout.

**Recommended next step.** Review parity decisions for local-date defaults, per-occurrence recurrence and shared completion. Turn the accepted behavior into cross-view acceptance cases before changing the app or database.
