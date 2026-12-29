# The web UI's shared components

The pieces every panel is built from: the frame, the row menu, the dialog parts, the empty state, the
small buttons and tiles. A contributor building a panel starts here, picks the piece, and reads its
props below. [`README.md`](README.md) is the rest of the web half; the grammar for dialogs and row
actions is written there once, and this file links it rather than repeating it.

**This file is held to the code.** `src/shell/components.doc.test.ts` reads it with the TypeScript
compiler and fails when a shared export has no section below, when a section names something that is
not an export, or when a props table and its exported type disagree about a key in either direction.
Adding an export or a prop means adding its section or its row in the same commit.

## Three words

- **Panel** -- one framed box on a page, drawn by a kind such as `ListPanel` on `PanelFrame`: a header, a body, a foot. What a person
  sees on Home or on a module's page as "the Prompts card" or "the Reminders card" is a panel.
- **Card item** -- one entry inside a panel's list: a row with a title, a line or two, and its actions.
  The "Active Cards" panel shows each prompt file as a card item.
- **Prompt file** -- the Markdown file a work item keeps in the hub, which the CLI also calls a card.
  Where the two meet, this document says "prompt file" for the file and "card item" for its entry in
  the UI. The hub's side is [`docs/hub/cards.md`](../docs/hub/cards.md).

## The grammar these pieces enforce

- Dialogs and row actions: [One grammar for dialogs and row actions](README.md#one-grammar-for-dialogs-and-row-actions).
- The words, icons and tooltips of a row's menu: [One vocabulary for row actions](README.md#one-vocabulary-for-row-actions).

## Where a shared piece lives

Shared pieces are in `src/shared/`, with `lazyPart` in `src/shell/` and the panel kinds in `src/shell/kinds/`. A module imports from them; they
import from no module. Props are always an exported, named type, never an inline literal, never `any`,
never an index signature, and never `ComponentProps<typeof X>` standing in for a real type. A lint
rule (`@typescript-eslint/no-explicit-any` as an error under `src/shell/` and `src/shared/`) holds
the first of those.

## Colours

A shared piece, like a page, draws with Fluent's `tokens`, a filter chip's appearance, or a surface
role (`roleTokens` in `src/shell/themeRoles.ts`): never a hex value or a ramp step, and a check fails
on a new hex in a component. The roles, what each is for and how to read one are in
[the web README, "Themes"](README.md#themes).

## `PanelFrame`

**What it is for:** the frame every panel is drawn in, and the private base of the panel kinds. It is
the outline box (Fluent's `Card`, imported here and nowhere else), the header with its rule, the body,
the toast and the foot.

**Use it** only from a kind in `src/shell/kinds/`: a feature module fills a kind (`ListPanel`), never
the frame. A page that is not a panel (a detail or document page, the Docs reader, the Actions forms,
the Connect, Standup and Triage pages) keeps the frame and is exempt by name, with its reason, in
`src/shell/kinds/panelStructure.test.ts`. A panel that has not moved onto its kind yet is on a named
list in the same test, which is held exact: a file that moves comes off it, and a new file cannot join
it quietly. **Do not use it** for a list entry inside a panel (that is a card item), and do not set a
height or a margin on it from outside.

Props:

| Prop               | Type        | Notes                                                                                                                                                                                                  |
| ------------------ | ----------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `headerLeft`       | `ReactNode` | Title side of the header; a rule follows when either side is set.                                                                                                                                      |
| `headerRight`      | `ReactNode` | Actions side: pickers, search, refresh, the count chip.                                                                                                                                                |
| `body`             | `ReactNode` | The body slot: what the panel holds, named like every other slot.                                                                                                                                      |
| `children`         | `ReactNode` | The default slot: it fills `body`. Pass `body` or children, never both: the types refuse both, and the frame throws when drawn with both.                                                              |
| `toast`            | `ReactNode` | A `StatusMessage` under the body; hidden while loading.                                                                                                                                                |
| `footer`           | `ReactNode` | A single foot cell, used only when no foot slot is set.                                                                                                                                                |
| `footerLeft`       | `ReactNode` | Foot, left: usually a sentence.                                                                                                                                                                        |
| `footerCenter`     | `ReactNode` | Foot, middle: the pager. Keeps its width on one line; the two sides share what is left.                                                                                                                |
| `footerRight`      | `ReactNode` | Foot, right: usually a `CreateButton`.                                                                                                                                                                 |
| `footNote`         | `ReactNode` | One line under the foot row, the width of the panel.                                                                                                                                                   |
| `scrollable`       | `boolean`   | The body in the frame's thin-scrollbar scroll area, the header and foot fixed. The one sanctioned scroll form, for a panel whose body is a single block; a list panel never uses it, because it pages. |
| `loading`          | `boolean`   | Draws the spinner instead of the body, toast and foot.                                                                                                                                                 |
| `loadingLabel`     | `string`    | The spinner's label; default `Loading...`.                                                                                                                                                             |
| `loadingHeight`    | `number`    | The height in px the loading body keeps: a body that gives way to the spinner and comes back holds its box.                                                                                            |
| `loadingAnnounced` | `boolean`   | Makes the loading body a polite live region (`role="status"`), for a reload a person started.                                                                                                          |
| `empty`            | `ReactNode` | Replaces the body; hand it an `EmptyState`. The header and foot stay, so a filter that hid everything stays reachable.                                                                                 |
| `className`        | `string`    | Merged onto the box.                                                                                                                                                                                   |

**The foot holds the bottom.** The frame is a column and its body grows (`flex-grow: 1`, one rule in
the frame's styles), so the foot sits at the frame's bottom edge however short the content is, with the
empty room between the body and the foot. No divider is drawn above the foot. The body's children are
wrapped in one element (`data-panel-frame-body`) that keeps the frame's 12 px gap between them.

### Slots

A panel reads as named slots. `PANEL_SLOTS` (`src/shell/panelHeight.ts`) names them once, in this
order; the last column is the `PanelFrame` prop that fills each today.

| Slot      | What fills it                                                                                             | Optional                                                         | `PanelFrame` prop today                                   |
| --------- | --------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------- | --------------------------------------------------------- |
| `header`  | the panel's icon and title                                                                                | no for a kind (`title` is required); optional on the frame       | `headerLeft`                                              |
| `info`    | one sentence about what the panel holds, behind the info icon after the title                             | yes                                                              | `headerLeft` (an `InfoTip` after the title)               |
| `actions` | the header's controls: pickers, search, the panel's one action, refresh, the count chip                   | yes                                                              | `headerRight`                                             |
| `filters` | rows of filter chips, each chip with its count                                                            | yes                                                              | the top of `body` (a list panel draws them over its list) |
| `body`    | what the panel holds: a list panel's card list, paged; a block kind's content, scrolled when it overflows | no (a kind always has one; `empty` or `loading` stand in for it) | `body`, or children as the default slot                   |
| `foot`    | the foot row (words at the left, the pager in the centre, the **+** at the right) and one line under it   | yes                                                              | `footerLeft`, `footerCenter`, `footerRight`, `footNote`   |

A panel with a maximum height holds what does not fit in one of two forms, chosen by its kind and named
in `PANEL_BODY` (`src/shell/panelHeight.ts`): `paged` (card items, the pager at the foot) or `scroll`
(the `scrollable` prop). No panel sets an overflow of its own.

**Used by:** the kinds, the exempt pages and the panels on the migration's list. **Pattern:** a
slot-based frame that sets no height and has no margin; a panel is spaced by the wrapper that holds it.
**Test:** [`PanelFrame.footer.test.tsx`](src/shared/PanelFrame.footer.test.tsx) (the foot's slots and
that the foot holds the bottom), and `panelStructure.test.ts` for who may import it.

## `DetailHeader`

**What it is for:** the header of every page that shows one record, and of every markdown viewer: back,
the title (the page's one `h1`), a description line, a meta line, an extra slot under it, the File line, and the controls
on the right in the house order. A page that draws its own cannot keep the others' order; this is the
one that does. Its slots show whatever a page passes; a page that shows a markdown document passes only the
title, the File line (`path` or `url`) and its controls (`actions`, `refresh`, `external`) -- see "A markdown
page's header is its title and its actions", below.

**Use it** as `PanelFrame`'s `headerLeft` on a record page (a card, an issue, a document, a session, a
reference file) and pass no `headerRight`: it draws its own right side. **Do not use it** on a list, a
form or a ritual view that is not one record; `src/shell/detailHeader.test.ts` names those pages and
fails on a module page that owns an `h1` without it.

Props:

| Prop          | Type                               | Notes                                                                                               |
| ------------- | ---------------------------------- | --------------------------------------------------------------------------------------------------- |
| `title`       | `ReactNode`                        | The `h1`. Leave it out while there is no record; the back button then stands alone.                 |
| `description` | `ReactNode`                        | One line of prose directly under the title, above the meta (a prompt's `description`).              |
| `tags`        | `string[]`                         | The record's tags (`frontMatterTags`): small chips in a named list under the description.           |
| `meta`        | `ReactNode`                        | Badges and captions beside each other under the title.                                              |
| `metaLead`    | `ReactNode`                        | The record's kind, first in the meta row. Given, the File line moves into the meta row after it.    |
| `extra`       | `ReactNode`                        | Anything custom under the meta line.                                                                |
| `fileTrail`   | `ReactNode`                        | Beside the File line, on its line (a card's Shipped in); its own separator; wraps when narrow.      |
| `path`        | `string`                           | The record's absolute path on this machine, when it is a local file.                                |
| `url`         | `string`                           | Its address when it is not; read only when there is no `path`. With neither, there is no File line. |
| `actions`     | `ReactNode`                        | Controls before refresh.                                                                            |
| `refresh`     | `{ onClick, isFetching?, title? }` | The house refresh button, after `actions`.                                                          |
| `external`    | `ReactNode`                        | The link out, always the last control.                                                              |

**Where the File line sits.** On its own line under the meta, by default. A page whose header should read
"kind, then the copy control, then the rest" passes the kind as `metaLead` (a badge, or what stands for one) and the
rest as `meta`: the line is drawn in the meta row between them, and nowhere else. It is the same `FilePath` either way,
so a change to the control reaches every page; a page never draws a `FilePath` of its own beside the header. A PR's
review round uses `metaLead`, and its File line takes the place of the relative path it used to show. A markdown page
passes no `metaLead` (below): its File line is on its own under the title, and where it has none the relative path is
a `path` row of the table at the top of the body. The copied moment takes no width: "Copied!" replaces the label inside the button, which is always as wide as
the longer of the two, and a live region no wider than nothing says the copy to a screen reader -- so a row the control
sits in never moves when it is clicked.

**Used by:** every record page under `src/modules/`. **Pattern:** `FilePath` for the line (a fixed label with the copy icon and the address in its tooltip), `BackButton`
and `RefreshButton` for the controls. **Test:** `DetailHeader.test.tsx`.

**A markdown page's header is its title and its actions.** The Studio prompt page, the design note page, the
card page, a repo's design document, the docs viewer and the Docs tab, a review and a reference pass `DetailHeader`
the back arrow (always there), the `title`, the File line and their controls -- no `description`, `tags`,
`meta`, `metaLead` or `extra`. What the header used to carry is the first rows of the table at the top of the body,
in the same words, each only where the page has a value (`factRows` in `shared/frontMatter.ts` drops an empty
one): on the prompt page the `description`, the `tags`, `whose` it is, the `category`, `sent by`, the `add-on`
(not `core`), the `ways of working`, what it `drives`, when it `changed` (a link to its history where there is
one) and `on this machine` when a copy of yours runs instead of ToolKit's; on the other pages their
description, their tags and their kind (the design note's `kind`, a design document's `folder`, a review's
`kind`, a reference's `kind`), then the rest the header said -- a design document's `closed`, `outcome`, `id` and
`repository`, a design note's hub `path` (only where there is no File line), its `id` and who it is `for`, a
doc's `repository` and its `path` (only where there is no address), a review's `generated` date, a reference's
`valid` and `source`, and on a card its `checklist`, `status`, `sprint` and `design`. An issue is read through the
same viewer and keeps its state, labels and who opened it in the header: the tracker's state is the issue's
record, not its text. A page that shows no document -- a goal, a 1:1 session, a review still pending -- uses the
slots as before.

**A file's front matter feeds the table.** A page whose file can open with front matter lifts it off with
`frontMatterOf` (`shared/prepareMarkdown.ts`) and reads it with `shared/frontMatter.ts`. The keys a page names
itself are left out of the rows that follow, and which keys those are is the page's own list:

| Page                     | Front matter keys left out of the rows        | Drawn as                                                                                |
| ------------------------ | --------------------------------------------- | --------------------------------------------------------------------------------------- |
| The Studio prompt page   | `title`, `description`, `category`, `tags`    | the title in the header; the rest as lead rows                                          |
| The design note page     | `title`, `description`, `space`, `id`, `tags` | the title in the header; the rest as lead rows (`space` as `for`)                       |
| A repo's design document | `title`, `id`, `description`, `tags`          | the title in the header; the rest as lead rows                                          |
| A review                 | `title`, `period`, `generated`, `tags`        | the title in the header, the period above the body, `tags` and `generated` as lead rows |
| The docs viewer          | `tags`                                        | a lead row                                                                              |

So a role's `title:` is never a row under the header that already says it. A review's `description`, and a doc's
`title` and `description`, are ordinary rows after the lead rows: those two pages take their title from the
document, not its front matter. The tags are read by `frontMatterTags` (a list or one comma-separated string,
trimmed, without empties or duplicates) and joined with a comma. Every other key goes to `MarkdownViewer`'s `frontMatter` prop (`leftoverFrontMatter`). The viewer draws one
two-column table named "Front matter" at the top of the body, in its own table styles: the page's `leadRows`
first, then the front matter's keys in file order, a list joined with a comma and a space, no table when nothing
is left. A viewer given `frontMatter` draws those rows and leaves the body as it is, and one given none lifts the
front matter off its own `content` and draws every key. The table is not a heading, so "On this page" never lists
it.

**One `h1` per page, and the document keeps its own.** A page that passes `pageTitled` to `MarkdownViewer` owns the
`h1` (its header's title). The body's opening `# Title` is kept -- it is the first thing a reader, person or model,
scans a document for -- and it and any other body top-level heading are drawn as an H1 and read as a level-2
heading. The title in the header and again as the document's first heading is intended. The Docs tab's own title
is its `h1` for the same reason.

**"On this page"** is `MarkdownViewer`'s, so every page that renders its body through it has it: a list of
the h2/h3 headings (drawn at three or more), the zoom above it, a fold above the text under 1100px. A page
does not draw its own. **Test:** `MarkdownViewer.test.tsx`.

## `ListPanel`

**What it is for:** the kind for records you act on. A panel fills its slots and nothing else; a slot
the kind does not have is a compile error.

**Use it** for any panel whose body is a list of card items: Active Cards, My Work, the Log, Decks, the
Studio's lists, Growth's Reviews and Goals, Reminders, Meetings. A file under `src/modules/` that draws
rows without it fails `src/shell/kinds/modulePanels.test.ts`, unless it is named there with its reason. Hand it data, not JSX: `item` turns one entry into the card item's data, and the kind
draws it. **Do not use it** for a body that is one block (a set of checks, a chart alone).

```tsx
<ListPanel
  title="Reminders"
  items={reminders}
  item={toItem} // (entry) => CardItemData: data, not JSX
  empty={{ icon, title: "No reminders yet" }}
  create={{ label: "New Reminder", onClick: add }}
/>
```

Props:

| Prop             | Type                            | Notes                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                  |
| ---------------- | ------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `title`          | `string`                        | Required. The header's title.                                                                                                                                                                                                                                                                                                                                                                                                                                                                          |
| `icon`           | `ReactElement`                  | Before the title.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                      |
| `info`           | `ReactNode`                     | What the panel holds, behind the info icon after the title.                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| `infoLabel`      | `string`                        | The info icon's accessible name; default `About <title>`.                                                                                                                                                                                                                                                                                                                                                                                                                                              |
| `items`          | `T[]`                           | Required. Every item, after the panel's own filtering; the kind pages them.                                                                                                                                                                                                                                                                                                                                                                                                                            |
| `item`           | `(entry: T) => CardItemData`    | Required. One entry as data. With `density="compact"` it returns `CompactItemData` (no `description`); with `density="line"`, `LineItemData`.                                                                                                                                                                                                                                                                                                                                                          |
| `density`        | `"full" \| "compact" \| "line"` | The item size for every item of the panel: three bands (default), the title and meta bands, or one band. An item never chooses it, and it never changes the panel's height.                                                                                                                                                                                                                                                                                                                            |
| `empty`          | `EmptyMessage`                  | Required. Shown when there are no items: nothing yet, or nothing could be read (`tone: "unanswered"` or `"unread"`).                                                                                                                                                                                                                                                                                                                                                                                   |
| `filteredEmpty`  | `EmptyMessage`                  | Shown instead when a filter or a search hid every item.                                                                                                                                                                                                                                                                                                                                                                                                                                                |
| `filters`        | `FilterRow[]`                   | Rows of chips: `{ label, chips: [{ id, label, count?, active, onSelect }] }`. The rows sit in one wrapper (`data-panel-filters`), a column spaced by `filterRowGap` (Fluent's XS, 4 px, `src/shell/layoutTokens.ts`); a row has no margin and no tint of its own. The wrapper owns the space below the rows, `filtersSpaceBelow` (`controlRowsSpace`, Fluent's M, 12 px), and the list under it drops its own top padding, so the chips sit 12 px under the header rule and 12 px over the first item. |
| `pickers`        | `SelectSlot[]`                  | Small selects, in the header unless `controlsInBody` is set: `{ label, value, options, onChange, disabled? }`.                                                                                                                                                                                                                                                                                                                                                                                         |
| `search`         | `SearchSlot`                    | The header's search box: `{ label, placeholder?, value, onChange }`. What a deeper search finds is handed to the kind as `items`, never drawn as a block over the list.                                                                                                                                                                                                                                                                                                                                |
| `controlsInBody` | `boolean`                       | Set, `pickers` and `search` sit in a row at the top of the body, above the lead and under the `filtersSpaceBelow` rule, and the header runs the action, refresh and count alone. Unset, they stay in the header. The Log card sets it.                                                                                                                                                                                                                                                                 |
| `action`         | `ActionSlot`                    | One header button for a thing the whole panel does: `{ label, glyph, onClick, disabled?, title? }`.                                                                                                                                                                                                                                                                                                                                                                                                    |
| `refresh`        | `RefreshSlot`                   | `{ onClick, isFetching?, disabled? }`.                                                                                                                                                                                                                                                                                                                                                                                                                                                                 |
| `count`          | `number \| string`              | The count chip. A string is a count that needs a word: `latest 500`.                                                                                                                                                                                                                                                                                                                                                                                                                                   |
| `countLabel`     | `string`                        | The count chip's accessible name: `12 prompts`.                                                                                                                                                                                                                                                                                                                                                                                                                                                        |
| `lead`           | `ListLead`                      | What sits above the items, either or both: rows of figures, `stats: [{ label, stats: [{ id, count, label, tone?, detail? }] }]`, drawn as `StatTile`s with `detail` as the native title, then a chart, `chart: { label, chart }`. Also, opt-in: `tag`, a centred featured line under the header, and `chips: [{ id, label, value?, failures?, tone?, detail? }]`, a row of `StatChip`s above the figures. A line item's data takes `badgeFirst` to put its badges before its meta.                     |
| `status`         | `PanelStatus`                   | What a write came to (`success` or `error`, dismissable) or what the panel is doing (`busy`).                                                                                                                                                                                                                                                                                                                                                                                                          |
| `create`         | `CreateSlot`                    | The foot's **+**: `{ label, onClick, labelled? }`; the label is the title of the dialog it opens, drawn beside the + when `labelled`.                                                                                                                                                                                                                                                                                                                                                                  |
| `footLeft`       | `string`                        | Words at the foot's left.                                                                                                                                                                                                                                                                                                                                                                                                                                                                              |
| `footNote`       | `ReactElement`                  | One line under the foot.                                                                                                                                                                                                                                                                                                                                                                                                                                                                               |
| `loading`        | `LoadingSlot`                   | `{ label }`, present while the panel is reading.                                                                                                                                                                                                                                                                                                                                                                                                                                                       |

There is no `className`, `style`, `height`, `children`, `pageSize` or pager slot.

**Paging is the kind's, and the page size is measured.** Once the list is laid out the kind reads the
room it really has, from the list's top under its padding down to where the foot begins
(`measureListRoom`, `src/shell/kinds/listRoom.ts`), and the page is
`max(1, floor((room + gap) / (item + gap)))` (`pageSizeForRoom`, `src/shell/pageSize.ts`), with the
density's item height and `cardListGap`. Whatever sits above the list takes its real height, so the
last item always ends above the foot: nothing scrolls and nothing is cut off. A `ResizeObserver` on the
panel and on what sits above the list measures again when any of them changes size; the foot row's
room is kept free while no foot is drawn, so a pager appearing never changes the page.

The same answer from the tokens, `listPageSize(chrome)` (`LIST_CHROME_PX`: frame 117, a chip row 26
with `filterRowGap` between two, a lead 153, a foot note 32, a status line 48), is the first paint's
page and the page where there is no layout to measure (a narrow page, the tests). Under a chip row
the list drops its own top padding, so the sum takes that padding off the chrome there. From
`listPageSize`, at the one panel height (`PANEL_HEIGHT_PX`, 600 px, chosen to hold four full items
under one chip row): four full items with no chip row or under one; three under two chip rows, or
where a foot note or a status line takes room as well; five compact; seventeen lines, eleven under a
lead. The sum counts a foot note whenever the panel passes one; the measured page follows the room
the note really takes.

The page is held as the index of its first item, so a resize that changes the page size keeps that
item in view. The pager (`ListPager`, private to the kind) is in the foot's centre, drawn only past one
page: Previous, `Page 2 of 5`, Next, and the arrow keys while it has focus. The page returns to the
first when an active chip, a picker's value or the search changes, and is clamped when the list
shrinks.

**The list.** The items are drawn in one wrapper, `<ul role="list" class="cardList" data-card-list>`
(`CARD_LIST_CLASS`), each alone in an `<li>`. The list owns the space between its items and over the
first, `cardListGap` (Fluent's S 8 px for full and compact, one value for every item that is a card;
0 for line, a log's rows) and
`cardListPaddingTop` in `src/shell/layoutTokens.ts`, each with a px twin for the sums; an item has no
margin. The list is handed to `PanelFrame` through its `body` slot.

**Height.** The root wears `data-panel-kind="list"` and both bounds, `PANEL_MIN_HEIGHT_PX.list` and
`PANEL_MAX_HEIGHT_PX.list` (`PANEL_HEIGHT_PX`, 600 px), above `PANEL_GRID_MIN_WIDTH_PX` (900 px), whatever the item size,
through `usePanelMinHeightClass(kind)` (`src/shell/kinds/panelMinHeight.ts`): a minimum for every kind,
and for `list` the same figure as its maximum. A panel not yet on its kind may wear that class
meanwhile, as the Environment panel does for `status`. The body is the paged form
(`data-panel-body="paged"`). Below 900 px the panel stacks and is as tall as its items.

### Card items

A card item is one entry inside a list panel, drawn by `ListPanel` from `CardItemData`
(`src/shell/CardItem.tsx`). A panel never renders one itself. It is a plain element styled with Fluent
tokens, not a Fluent `Card`.

| Field of `CardItemData` | Type            | Notes                                                                                     |
| ----------------------- | --------------- | ----------------------------------------------------------------------------------------- |
| `id`                    | `string`        | Stable among the panel's items; the position on the page when left out.                   |
| `title`                 | `string`        | Required. One line, clamped, plain text: never a link.                                    |
| `description`           | `string`        | Two lines, clamped; the band stays, empty, when there is none.                            |
| `badges`                | `BadgeSpec[]`   | Status badges beside the title: `{ label, color?, appearance?, shape?, glyph?, title? }`. |
| `meta`                  | `MetaItem[]`    | The meta band: `{ badge: BadgeSpec }` or `{ text, title?, shrink?, tone?, mono? }`.       |
| `thumb`                 | `ThumbSpec`     | A small picture at the start of the meta band: `{ url, label }`.                          |
| `progress`              | `ProgressSpec`  | A bar and `done/total` in the meta band; nothing when `total` is 0. See below.            |
| `primary`               | `PrimaryAction` | Required. The one exposed action, Open, built from `ROW.open.action()`.                   |
| `menu`                  | `MenuAction[]`  | Every other action, in the `...` menu; an external link is drawn last.                    |
| `name`                  | `string`        | The menu's accessible name is `Actions for <name>`; the title when left out.              |
| `busy`                  | `boolean`       | A write on this item is running: the menu trigger spins.                                  |

`ProgressSpec` is `{ done, total, label?, tone? }`. `label` says what the bar counts in words
(`5 of 8 closed`): the bar's native title, and its accessible name after the item's title; left out, a
checklist's words. `tone: "release"` draws progress toward a release in the theme roles `progressTrack`
and `progressFill` (`src/shell/themeRoles.ts`) and counts it in words beside the bar, `5 of 8`; left out,
a checklist's brand, then success once done, counted `5/8`.

`CompactItemData` (`density="compact"`) is `CardItemData` without `description`: the title band and the
meta band. My Work, GitHub Issues and the GitHub milestones panel use it. `LineItemData` (`density="line"`) is one band (`meta`
texts, `badges`, then the title in bold and the description on one clamped line), and its `primary` is
optional: a line that opens nothing, such as a log entry, has no action.

A line list draws no divider under its last row (one rule on the list, so every `density="line"` panel
has it, the Log and the Test Health suite list included). A line row whose text is cut off -- measured on the text element, `scrollWidth` over
`clientWidth`, kept current as the panel resizes -- is a button with `aria-expanded`: a click, Enter or
Space opens it in place, with a muted chevron at its end (`ChevronRightRegular`, `colorNeutralForeground3`,
aria-hidden, turned down when open) and the card bodies' hover (`colorNeutralBackground1Hover`) -- both on a
cut-off row alone, neither changing its height -- with the whole text wrapped and selectable and the time and badge on its first
line, and a click or Escape closes it. A row that fits is not a button. `ListPanel` holds which row is
open, so only one is, and none is open once the rows on the page change. An open row never changes the
panel's height or its pages, at any width: the list's height is pinned at the moment a row opens and
released when it closes, and the list scrolls (the thin scrollbar) inside it.

Every length inside an item is a token in `src/shell/cardItemTokens.ts`, and each size's height is
their sum, so a change to a padding or a band changes the height with it:

| Token                           | Value | What it is                                                                                                       |
| ------------------------------- | ----- | ---------------------------------------------------------------------------------------------------------------- |
| `CARD_ITEM_BORDER_PX`           | 1     | The outline, each edge.                                                                                          |
| `CARD_ITEM_PADDING_Y_PX`        | 12    | The one vertical padding, top and bottom; Fluent's `tokens.spacingVerticalM`.                                    |
| `CARD_ITEM_TITLE_BAND_PX`       | 24    | The title band: the title's line height and the controls' height.                                                |
| `CARD_ITEM_DESCRIPTION_LINE_PX` | 15    | One description line; `CARD_ITEM_DESCRIPTION_LINES` (2) of them make the band.                                   |
| `CARD_ITEM_META_BAND_PX`        | 16    | The meta band: a small badge's height.                                                                           |
| `CARD_ITEM_META_GAP_PX`         | 8     | Between a full item's description band and its meta band, a track of the item's grid; `tokens.spacingVerticalS`. |
| `CARD_ITEM_COMPACT_BAND_GAP_PX` | 8     | Between a compact item's two bands; `tokens.spacingVerticalS`.                                                   |
| `CARD_ITEM_LINE_BAND_PX`        | 28    | A line item's one band.                                                                                          |
| `CARD_ITEM_HEIGHT_PX`           | 104   | Full, derived: 1 + 12 + 24 + 30 + 8 + 16 + 12 + 1.                                                               |
| `CARD_ITEM_COMPACT_HEIGHT_PX`   | 74    | Compact, derived: 1 + 12 + 24 + 8 + 16 + 12 + 1.                                                                 |
| `CARD_ITEM_LINE_HEIGHT_PX`      | 28    | Line: its band.                                                                                                  |

Every spacing value in the panel layer is a Fluent spacing token on the 4 px grid; the bands (24, 15, 16) are content sizes and are not held to it. Text is clamped with an ellipsis and stays whole in the
DOM, with no tooltip on it; a badge or a short word in the meta band may carry a native `title`.

**Used by:** Active Cards, My Work, GitHub Issues, the Log, Decks and the Studio's lists. **Pattern:** a
template over data: the panel says what it holds and the kind decides how it is drawn, paged and
measured. **Test:** [`ListPanel.test.tsx`](src/shell/kinds/ListPanel.test.tsx) and
[`listRoom.test.ts`](src/shell/kinds/listRoom.test.ts); in a panel's own test, call
`expectListPanelShape(panel, { titles, total?, chips? })` from `src/shell/kinds/panelShapeAssert.ts`
on the drawn panel.

## `CARD_LIST_CLASS`

**What it is for:** the class name of a list panel's one `<ul>`, `cardList`, so a test or a style can
find the list without retyping it. Exported by `src/shell/kinds/ListPanel.tsx`. **Used by:** the kind
and its shape assertions. **Test:** `panelStructure.test.ts`.

## `CardActions`

**What it is for:** a card item's actions: one exposed button and a `...` menu for the rest.

**Use it** for every row of every list. The exposed action is the one thing a person most likely wants
(Open); everything else goes in the menu, even when there is only one. **Do not use it** for a form's
buttons or a dialog's footer, and do not type a `CardAction` by hand: build it from `ROW`.

Props:

| Prop               | Type           | Notes                                                                  |
| ------------------ | -------------- | ---------------------------------------------------------------------- |
| `primaryAction`    | `CardAction`   | The one exposed action, drawn as a flat button.                        |
| `secondaryActions` | `CardAction[]` | The menu's items; the external link is drawn last, behind a divider.   |
| `forceOverflow`    | `boolean`      | Draw the menu even with no secondary action.                           |
| `menuLabel`        | `string`       | The trigger's accessible name: `Actions for <the row's title>`.        |
| `busy`             | `boolean`      | A write is running: the trigger spins and cannot be opened.            |
| `disabled`         | `boolean`      | The trigger cannot be opened, with no spinner: a write runs elsewhere. |

**Used by:** the row menus of My Work, My PRs, the board and the card attachments.

**Pattern:** a flat button plus an overflow menu, always in the same places. **Test:**
[`CardActions.test.tsx`](src/shared/CardActions.test.tsx), and
[`rowVocabulary.test.ts`](src/shared/rowVocabulary.test.ts), which reads every row menu in the source.

## `CardAction`

**What it is for:** the shape of one action in a row (a type, not a component).

**Use it** only as the result of `ROW.<move>.action()` or a `defineRowMoves` table; `move` is required,
so an action typed by hand with a word of its own does not compile.

Props:

| Prop            | Type           | Notes                                                                             |
| --------------- | -------------- | --------------------------------------------------------------------------------- |
| `move`          | `string`       | The vocabulary key (`archive`, `external`) or a module's own (`reminder.snooze`). |
| `icon`          | `ReactElement` | Drawn in the button and the menu item.                                            |
| `label`         | `string`       | The word, then its detail.                                                        |
| `tooltip`       | `string`       | The move's tooltip, from the vocabulary.                                          |
| `external`      | `boolean`      | The link out: drawn last in the menu, behind a divider.                           |
| `onClick`       | `() => void`   | What the action does.                                                             |
| `href`          | `string`       | A link instead of a handler.                                                      |
| `disabled`      | `boolean`      | Shown and explained, not removed.                                                 |
| `whyNot`        | `string`       | Why a disabled action cannot be taken yet.                                        |
| `dividerBefore` | `boolean`      | A divider above this item in the menu.                                            |
| `subject`       | `string`       | What it acts on, after the label in its accessible name: `Open on GitHub: M2`.    |

**Used by:** every file that builds a row menu (see `ROW`). **Pattern:** a record built by a
vocabulary function. **Test:** [`CardActions.test.tsx`](src/shared/CardActions.test.tsx).

## `ROW`

**What it is for:** the standard moves (`open`, `archive`, `complete`, `delete`, `move`, `copy`,
`external`), each defined once with its word, icon and tooltip.

**Use it** for every standard move: `ROW.archive.action({ onClick })`. **Do not use it** for a move
that exists on one kind of record only; declare that with `defineRowMoves`. It is a constant, not a
component, so it has no props; each entry's `action()` takes `RowActionOptions`. The table of words is
[One vocabulary for row actions](README.md#one-vocabulary-for-row-actions).

**Used by:** every row menu, among them My Work, My PRs and the board. **Pattern:** one vocabulary, read by every menu. **Test:**
[`rowVocabulary.test.ts`](src/shared/rowVocabulary.test.ts).

## `ROW_SYNONYMS`

**What it is for:** the words a module's own move may not use because a vocabulary move already owns
them.

**Use it** when you add a standard move to `ROW`: add its synonym list here. It is read only by
`rowVocabulary.test.ts`; it is not for rendering.

**Used by:** the vocabulary test. **Pattern:** a deny-list beside the vocabulary. **Test:**
[`rowVocabulary.test.ts`](src/shared/rowVocabulary.test.ts).

## `defineRowMoves`

**What it is for:** declaring a module's own row moves beside the row that draws them.

**Use it** for a move that exists on one kind of record only (snooze a reminder) or that is a
different thing from a vocabulary move (`differentMove` says why). Write the table as a literal: the
static test reads it from the source.

Props (its parameters):

| Prop     | Type                    | Notes                                                             |
| -------- | ----------------------- | ----------------------------------------------------------------- |
| `record` | `string`                | The record's name; keys are listed in the README as `record.key`. |
| `table`  | `Record<K, RowMoveDef>` | Each move's word, icon, tooltip and optional `differentMove`.     |

**Used by:** the modules that declare their own moves, such as reminders and designs. **Pattern:** a registry table, checked by a source-reading test. **Test:**
[`rowVocabulary.test.ts`](src/shared/rowVocabulary.test.ts).

## `DialogDismiss`

**What it is for:** the one close (X) control in a dialog's title.

**Use it** as `<DialogTitle action={<DialogDismiss />}>` in every dialog. **Do not use it** outside a
dialog title, and do not draw a close button of your own.

Props:

| Prop       | Type      | Notes                                                                             |
| ---------- | --------- | --------------------------------------------------------------------------------- |
| `disabled` | `boolean` | Default `false`. The dialog's act is running, so closing it waits (UseOrgDialog). |

**Used by:** every dialog that draws a title. **Pattern:** a fixed control in a named slot.
**Test:** none of its own; it is exercised through
[`ConfirmDialog.test.tsx`](src/shared/ConfirmDialog.test.tsx).

## `ConfirmDialog`

**What it is for:** "Are you sure?" -- the one step before an act worth a second thought.

**Use it** for archive, close, delete and retire. Every confirm reads the same way: the title **Are
you sure?** (fixed, not a prop), the act as a question naming the thing in `what` --
`Archive card "<title>"?` -- then **Cancel** and the act's own verb, which repeats the question's
(**Archive**, **Delete**, **Close**; never Submit, OK, Yes or Confirm). One sentence follows the
question only when the act reaches outside the thing named, or cannot be undone and that is not
obvious: `Promote note "Search bar"? It opens an issue in Toolkit.` The dialog is named by the
question and described by `what` (`aria-describedby`), so a screen reader announces the act. Afterwards the caller's result
line says what happened, in the same words: `Archived "<title>".` **Do not use it** as a form
dialog; the act itself stays with the caller, this only asks.

Props:

| Prop              | Type                         | Notes                                                                            |
| ----------------- | ---------------------------- | -------------------------------------------------------------------------------- |
| `open`            | `boolean`                    | Whether the dialog is showing.                                                   |
| `what`            | `ReactNode`                  | The act as a question naming the thing, with at most one sentence after it.      |
| `onConfirm`       | `() => void`                 | Runs on the act's button only.                                                   |
| `onCancel`        | `() => void`                 | Cancel, the dismiss, Escape and the scrim.                                       |
| `confirmLabel`    | `string`                     | Required, no default: the act's verb. A confirm without one does not compile.    |
| `confirmName`     | `string`                     | The act button's accessible name where the verb is also the dismiss's ("Close"). |
| `busy`            | `boolean`                    | The act is running: its button spins, both buttons are held.                     |
| `confirmDisabled` | `boolean`                    | The act's button cannot be pressed; nothing spins.                               |
| `message`         | `ReactNode \| ConfirmNotice` | What came of the act, under the question; see below.                             |

`message` is a string, a failure drawn in the error colour and announced as an alert, or a `ConfirmNotice`
(`shared/refusal.ts`: `{ text, refused }`, built from the bridge answer by `noticeFor`). A stated refusal -- exit
code `bridge.refusalExitCode` -- is drawn plainly, in the dialog's secondary text colour, in a polite `role="status"` region;
an agent that did not answer, or a command that failed without saying why, keeps the error colour.

**Used by:** archive, close, delete and retire flows: a card's Archive in Active Cards and the
board's drop on Done, a card's cover, a design note's Promote, a Space's Retire and Remove, a goal's Complete
and Archive, a review's Delete, a meeting's Close, and the item dialog's close. **Pattern:** a controlled dialog; the caller owns `open`. **Test:**
[`ConfirmDialog.test.tsx`](src/shared/ConfirmDialog.test.tsx).

## `lazyPart`

**What it is for:** a module's page, card or header item, fetched when first drawn.

**Use it** for every component a module contributes to the registry, so a module that is off ships no
bytes. **Do not use it** for a descriptor (`index.tsx`), which imports no component; a static import of
a module component is refused by `lazyModules.test.ts`.

Props (its parameters):

| Prop       | Type                         | Notes                                                      |
| ---------- | ---------------------------- | ---------------------------------------------------------- |
| `load`     | `() => Promise<M>`           | The dynamic `import()`.                                    |
| `pick`     | `(m: M) => ComponentType<P>` | Names the export, because components are exported by name. |
| `fallback` | `ReactElement \| null`       | What shows while loading; default `lazyFallback`.          |

**Used by:** the registry and the modules' descriptors. **Pattern:** a Suspense boundary per
part, so a loading card shows its own spinner in its own place. **Test:**
[`lazy.test.tsx`](src/shell/lazy.test.tsx), and
[`lazyModules.test.ts`](src/shell/lazyModules.test.ts).

## `lazyFallback`

**What it is for:** the house's "still loading" for a module part.

**Use it** only as `lazyPart`'s default. It is a constant element, so it has no props: a small spinner
that reads `Loading...`, the word the smoke test waits to clear.

**Used by:** `lazyPart`. **Pattern:** one shared constant. **Test:**
[`lazy.test.tsx`](src/shell/lazy.test.tsx).

## `PageLoading`

**What it is for:** the "still loading" of a whole-page route, where `lazyFallback` is card-sized.

**Use it** as the Suspense fallback of a route's page, so the page's code arriving does not look like a
card loading: a medium spinner, its label after it, centred on the ground the page will draw on.
**Do not use it** for a card or a header item; that is `lazyFallback`.

Props (`PageLoadingProps`):

| Prop     | Type                | Notes                                                                                                                                                                                               |
| -------- | ------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `label`  | `string`            | What is loading, ending in `...`; default `Loading...`.                                                                                                                                             |
| `ground` | `"panel" \| "room"` | `panel`: the shell's page panel, one panel tall from 900 px wide and a short panel (292 px) below it, where panels stack. `room`: a chromeless page's dark ground, in every theme. Default `panel`. |

**Used by:** the deck module's four routes and the played standup. **Pattern:** a `role="status"` wrapper, tokens only.
**Test:** [`lazy.test.tsx`](src/shell/lazy.test.tsx), and
[`loading.test.tsx`](src/modules/deck/loading.test.tsx).

## `pageFallback`

**What it is for:** `PageLoading` as an element, for a Suspense `fallback`.

**Use it** as `pageFallback("Loading the deck...")`, or with a ground as the second argument.

Props (its parameters):

| Prop     | Type                | Notes                                 |
| -------- | ------------------- | ------------------------------------- |
| `label`  | `string`            | As `PageLoading`'s; default as there. |
| `ground` | `"panel" \| "room"` | As `PageLoading`'s; default as there. |

**Used by:** the deck module's descriptor, and Team Agile's for its played standup. **Pattern:** a
function returning one element. **Tests:** [`loading.test.tsx`](src/modules/deck/loading.test.tsx),
[`loading.test.tsx`](src/modules/solitaireAgile/loading.test.tsx).

## `EmptyState`

**What it is for:** how a panel says it has nothing to show. Its props are the exported
`EmptyMessage` type.

**Use it** as `PanelFrame`'s `empty` slot or `ListPanel`'s `empty` and `filteredEmpty`, or on its own where there is no panel. Five tones that
must not look alike: `empty` (nothing, and that is fine), `filtered` (something is hidden by a
filter), `unanswered` (the tracker was asked and answered nothing), `unread` (nothing was read -- never dressed as empty) and `error` (a write failed, an act was
refused, or work was lost). **Do not use it** for plain text.

**A failed read is not red.** When the agent or the tracker did not answer -- "Could not load ...",
"... did not answer. Nothing was read." -- nothing was lost: the files are still on disk and the next
read will most likely work. So `unanswered` and `unread` keep the title and detail in the root's neutral
colour (`colorNeutralForeground3`, as `empty` does), and only `error` is `colorPaletteRedForeground1`. The
danger colour stays rare enough to mean something: a save, an archive or a run that failed, or data lost.
`unanswered` draws a cloud-off icon and is `role="status"`, announced politely: My Work's, My Pull
Requests' and the Build panel's tracker read that came back with nothing. `unread` draws the error icon
and is `role="alert"`. Choosing: a tracker the agent asked, which answered nothing, is `unanswered` on
those three panels; any other fetch that failed, or an answer that says nothing could be read (a 404
page, no repository to read), is `unread`; a setting that is merely missing on My Work or My Pull
Requests (no address to ask) is the plain `empty`; an act through the bridge that failed is `error`. A
status line under a panel (`ListPanel`'s `status`, `StatusMessage`) is a different component and reports
acts.

Props:

| Prop     | Type                                                           | Notes                                                                                                   |
| -------- | -------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------- |
| `icon`   | `ReactElement`                                                 | The card's own icon, for the plain empty case.                                                          |
| `title`  | `ReactNode`                                                    | What is true.                                                                                           |
| `detail` | `ReactNode`                                                    | A reason, or what to do next.                                                                           |
| `tone`   | `"empty" \| "filtered" \| "unanswered" \| "unread" \| "error"` | Default `empty`; `unanswered` is a polite status, `unread` and `error` are alerts, only `error` is red. |
| `action` | `ReactNode`                                                    | A button or link under the text.                                                                        |
| `note`   | `ReactNode`                                                    | A quiet fact under the action, its own paragraph: L above it, base200, Foreground3 -- never a warning.  |

**Used by:** nearly every panel, among them Prompts, the Dashboard and Configuration. **Pattern:** one component, five tones. **Test:** [`EmptyState.test.tsx`](src/shared/EmptyState.test.tsx) (a table: each tone's icon, colour and role), and `RemindersCard.test.tsx`, "a failure's tone" (a load that failed is not red, an Archive refused is).

## `CodeSpans`

**What it is for:** a sentence from the agent or the CLI that names a command in backticks, drawn
with each backtick span as inline code -- monospace, the backticks gone, and kept on one line so a
command is never broken at its own hyphen. The sentence itself is not changed, so the log and the
terminal keep reading the same words.

**Use it** for a `reason` the agent sends, in an `EmptyState`'s `detail` or a status line: My Work's
and My Pull Requests' failed read. **Do not use it** for a document, which is markdown
(`MarkdownViewer`, `MarkdownBlock`): only a backtick pair is read here, and a stray backtick stays.

Props:

| Prop   | Type     | Notes                                       |
| ------ | -------- | ------------------------------------------- |
| `text` | `string` | The sentence as it came, backticks and all. |

**Used by:** My Work, My Pull Requests. **Pattern:** one function over `splitCodeSpans`. **Test:**
[`CodeSpans.test.tsx`](src/shared/CodeSpans.test.tsx).

## `splitCodeSpans`

**What it is for:** the pieces of a sentence -- plain runs and code spans, in order -- which
`CodeSpans` draws.

**Use it** where the pieces are needed as data. **Do not use it** to parse markdown.

Props (its parameters):

| Prop   | Type     | Notes                  |
| ------ | -------- | ---------------------- |
| `text` | `string` | The sentence to split. |

**Used by:** `CodeSpans`. **Pattern:** one regex, a backtick pair with something in it. **Test:**
[`CodeSpans.test.tsx`](src/shared/CodeSpans.test.tsx).

## `RefreshButton`

**What it is for:** the header's refresh control.

**Use it** in `headerRight` of any panel that reads from the agent. **Do not use it** for a form's
reset or any action that is not a re-read.

Props:

| Prop         | Type         | Notes                                    |
| ------------ | ------------ | ---------------------------------------- |
| `onClick`    | `() => void` | Re-reads.                                |
| `isFetching` | `boolean`    | Shows a spinner and disables the button. |
| `disabled`   | `boolean`    | Disabled without spinning.               |
| `title`      | `string`     | Tooltip; default `Refresh`.              |

**Used by:** most data panels: Prompts, the Dashboard, Milestones and PR Comments. **Pattern:** a subtle small icon button. **Test:** none of its own yet.

## `CreateButton`

**What it is for:** a panel's footer **+**, how every panel that makes something says so.

**Use it** in `footerRight`, with `label` set to the title of the dialog it opens, word for word -- or,
for a `labelled` button, the same words in sentence case. **Do not use it** for an action that does not
open a creating dialog.

Props:

| Prop       | Type         | Notes                                                                                                                                               |
| ---------- | ------------ | --------------------------------------------------------------------------------------------------------------------------------------------------- |
| `label`    | `string`     | The dialog's own title. Icon-only, it is the tooltip and the accessible name, word for word; `labelled`, the same words are shown in sentence case. |
| `onClick`  | `() => void` | Opens the dialog.                                                                                                                                   |
| `disabled` | `boolean`    | Disabled.                                                                                                                                           |
| `labelled` | `boolean`    | Draws `label` beside the +, in the subtle button's neutral colour, never truncated. For a + that makes something other than a card.                 |

**Used by:** the panels that make something: Prompts, My Work and the Studio cards. My Work's is
`labelled` -- "New ADO item", or "New GitHub issue" on a GitHub Space, opening "New ADO Item" or "New
GitHub Issue" -- because it makes an item on the tracker, and Active Cards' bare + beside it opens the
card dialog. A `ListPanel` asks for it with `create.labelled`. **Pattern:** the label promises exactly
what appears. **Test:** `MyWork.test.tsx` holds the labelled one and its pairing with the dialog's
title.

## `FilterBadge`

**What it is for:** one chip in a filter row.

**Use it** for a single-select row (radios) or, with `multi`, a multi-select row (checkboxes). **Do
not use it** for a status label: it is a control.

**Selected is filled, one colour on every row:** the theme's `toolkitChipTabColorOne` (`chips` in
`shell/themeList.ts`, slot one, the theme's brand foreground) with `colorNeutralBackground1` text in
semibold. There are no per-row colours: a per-row fill turned pink-red in the dark themes, and that
tone is kept for real failures. **A chip is one width, selected or not:** the label reserves its
semibold width with a hidden, zero-height `::after` copy (`data-text`), generated content that is
neither text nor part of the name, so choosing a chip never moves the row (`smoke:studio` holds it). **A zero count is dimmed, not disabled:** the label is
`colorNeutralForeground3`, and the chip stays clickable and focusable, so a choice that shows nothing
can still be undone. A row of radios is drawn in a `FilterBadgeGroup`, which owns the keyboard.

Props:

| Prop       | Type                           | Notes                                                                                                                             |
| ---------- | ------------------------------ | --------------------------------------------------------------------------------------------------------------------------------- |
| `label`    | `string`                       | The chip's text.                                                                                                                  |
| `count`    | `number \| null`               | Required: the count beside the label, zero drawn too. `null` says no count on purpose, for a chip that is a tab and not a filter. |
| `active`   | `boolean`                      | Selected.                                                                                                                         |
| `onClick`  | `(choice: ChipChoice) => void` | Toggle; Space and Enter work too. In a `FilterBadgeGroup` an arrow key chooses too, and `choice` says which (`FilterBadgeGroup`). |
| `children` | `ReactNode`                    | Extra content after the label.                                                                                                    |
| `multi`    | `boolean`                      | Checkbox semantics instead of radio.                                                                                              |

**Used by:** the filter frame's panel and axes (the Design and Docs tabs' among them), a GitHub
Board's card rows, Create Prompt, the Dashboard and the design groups. **Pattern:** an ARIA radio or checkbox on a div. **Test:**
[`FilterBadge.test.tsx`](src/shared/FilterBadge.test.tsx), and `themeList.test.ts` for the colours.

## `FilterBadgeGroup`

**What it is for:** a row of single-select `FilterBadge` chips, as one radio group to the keyboard
(the WAI-ARIA radio group pattern, with a roving tab index).

**Use it** for every row of `FilterBadge` radios. **Do not use it** for a `multi` row of checkboxes,
which keep a tab stop each.

- **One tab stop per group**, on its selected chip, or the first when none is: Tab walks a panel group
  by group, never chip by chip. The group gives each chip its tab index after every render, so a chip
  in a group renders none of its own; a chip outside one keeps `tabIndex={0}`.
- **The arrow keys** -- Right and Down forward, Left and Up back -- move along the row, wrapping at
  either end, and **select the chip they land on**, as a native radio does. A chip already selected is
  not clicked again, so a chip whose click toggles back to All never fires from an arrow. An arrow
  with Alt, Ctrl or Meta is left to the browser.
- **Space and Enter** select the chip focused (`FilterBadge`'s own keys).
- **Each chip says how it was chosen** (`ChipChoice`, the argument of `onClick`): `via` is `"press"`
  (a click, Space or Enter) or `"arrow"`, and an arrow `continues` when the arrow before it chose too,
  in the same group, with no press between and the focus never leaving the group. A row backed by the
  address writes a continuing arrow in place of the current history entry (`FilterBar`); a row held in
  state (a list panel's `filters`, the Archived outcome row) ignores it and just selects.
- The focus moves with a plain `focus()`, so the ring is `:focus-visible`'s as Fluent draws it. Not
  Fluent's `useArrowNavigationGroup`: a tabster mover moves the focus without selecting and leaves
  every chip a tab stop to the browser, and the radio pattern needs both.

Props:

| Prop              | Type                      | Notes                                                                            |
| ----------------- | ------------------------- | -------------------------------------------------------------------------------- |
| `children`        | `ReactNode`               | The chips.                                                                       |
| `className`       | `string`                  | The row's layout.                                                                |
| `role`            | `"radiogroup" \| "group"` | `radiogroup` by default; a list panel's rows keep the `group` they are named by. |
| `aria-label`      | `string`                  | The group's name, where no label is drawn.                                       |
| `aria-labelledby` | `string`                  | The group's name, from a drawn label.                                            |

**Used by:** the filter frame's axes (the Design tab's Kind and the Docs tab's Folder among them), a
list panel's `filters` rows, and the design groups' Archived outcome row. Create Prompt's and the
Dashboard's chip rows are tab bars, not radio groups, and keep a tab stop per chip. **Pattern:** WAI-ARIA radio group, roving tab index. **Test:**
[`FilterBadge.test.tsx`](src/shared/FilterBadge.test.tsx), through the keyboard helper
`keyboardPath.testHelper.ts`; `FilterBar.test.tsx`, `ListPanel.test.tsx` and `DesignList.test.tsx`
for the rows that use it.

## `FilterBar`

**What it is for:** the search-and-filters frame a collection page leads with. A `SearchBox` (360 px),
a secondary **Filters** button (funnel, the word, a round count while n > 0 choices are in force, a
chevron down when closed and up when open), the active choices as dismissible chips with **Clear
all**, and, opened by the button, a card holding each axis as a labelled radio group.

**Use it** above a page's tab strip, left-aligned to the content's edge. A page passes its filters as
**axes**, data rather than markup: each a `key`, a `label`, its `choices`, a `default` and a `count`
function or none (`FilterAxis` in `src/shared/filterAxes.ts`). The frame draws each axis as a radio
group named by its label (a `FilterBadgeGroup`: one tab stop, the arrow keys within), works out the chips and the count from the values, and leaves defaults out.
Anything that is not an axis goes in the panel's one slot, `children`. **Do not** keep the chips or the
count as state: they are derived. Hold the choices in the address with `useUrlFilters`
(`src/shared/useUrlFilters.ts`): an axis change pushes a history entry, the search replaces one, and
**a run of arrow keys in one group is one entry** -- its first choice pushes, each arrow after it
passes `{ replace: true }` to `set` and takes that entry's place -- so Back from a run returns to where
it started, while Space, Enter and a click push as any choice does; and
whether the panel is open is the frame's own state, never the address's. Each write starts from the
address as the last write left it, so two choices made before the page renders again both land --
and that address is the router's, shared by every `useUrlFilters` on the page, so a choice through
the bar and one through a page's own filters land together too.

The pieces, as drawn:

- **The chips** sit on the toolbar after the button and wrap as a group to their own row when the
  width runs out, never moving or resizing the search or the button. Each is a `Tag` in a dismissible
  `TagGroup`, so Backspace and Delete remove one and focus moves to the next: `colorBrandBackground2`
  fill, `colorBrandForeground2` text, a 1 px `toolkitChipTabColorOne` edge, fully rounded, 24 px,
  base200. × resets that axis; Clear all (`colorBrandForeground2`) resets every axis and empties the
  search, and is offered while only the search holds words.
- **The panel** is a card with the list card's surface and edge (`cardSurface`,
  `borderRadiusMedium`), `spacingVerticalM` under the toolbar, padded L / L, pushing what follows
  down. Opened from Filters (a click, or Enter or Space on it), it moves the focus to its first filter
  -- the first group's tab stop (its selected chip), else the first control in a page's slot, else Close -- found with Fluent's
  `useFocusFinders`; on every open, with no key gate, and the ring is `:focus-visible`'s, so a mouse
  open draws none and a keyboard open does. Close (a subtle
  `DismissRegular` button, top right) and Escape both close it and return focus to Filters, and
  closing it from Filters leaves the focus there. Inside, an 80 px label column (`colorNeutralForeground3`, base200), then the chips,
  wrapping under the first chip, with 48 px kept clear on the right.
- **With no axes and no slot** the button stays, disabled but focusable, with the "No filters on
  this tab" tooltip.
- **The count** is the choices off their default, one per chip. The search is never counted: it sits
  on the toolbar and shows its own words, and it is no chip. A page whose panel is its slot passes
  `activeCount`, from the one rule (`activeFilterCount` with `searchOnToolbar`), which leaves the
  search out the same way. A
  list narrowed in the browser says so with `narrowedCount`: "11 of 154".

Props:

| Prop           | Type                                          | Notes                                                                                                                                                                                      |
| -------------- | --------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `search`       | `{ value, onChange, placeholder, disabled? }` | The search box: its text, its change and its placeholder. `disabled` keeps the box in its place, empty, with `No filters on this tab` as its placeholder and its name, and takes no words. |
| `axes`         | `readonly FilterAxis[]`                       | The page's filters as data; each a radio group and, off its default, a chip.                                                                                                               |
| `values`       | `Readonly<Record<string, string>>`            | Each axis's value by key; a missing one is at its default.                                                                                                                                 |
| `onAxisChange` | `(key: string, value: string) => void`        | A radio in the panel, or a chip's ×, which passes the default.                                                                                                                             |
| `onClearAll`   | `() => void`                                  | Every axis to its default and the search emptied. Without it, no Clear all.                                                                                                                |
| `chips`        | `boolean`                                     | Whether a choice off its default is a chip on the toolbar; default true. `false` keeps the axes in the panel alone, for a page whose chips are not built yet.                              |
| `activeCount`  | `number`                                      | The count on Filters, for a page whose filters are its slot.                                                                                                                               |
| `children`     | `ReactNode`                                   | The panel's one slot, for anything that is not an axis.                                                                                                                                    |

**Used by:** a GitHub Space's page (`modules/ado/PageFilterBar.tsx`): Issues passes its axes, the
Board is `CardFilterBar`'s, and Design and Docs each pass one axis, Kind and Folder (`docFilterAxes.ts`), with `chips={false}`; an Azure DevOps Space's Focus tab
(`modules/ado/FocusFilterBar.tsx`), whose axes are `focusFilterAxes.ts`'s; and its other tabs, a
local Space's Board and a GitHub Space's Board (`modules/ado/CardFilterBar.tsx`), whose axes are the card filters among those. **Pattern:** a toolbar, a dismissible
`TagGroup` and a region the button controls. **Test:**
[`FilterBar.test.tsx`](src/shared/FilterBar.test.tsx), and `filterAxes.test.ts` and
`useUrlFilters.test.tsx` for the rules.

## `focusFilterButton`

**What it is for:** moving the focus to the page's Filters button, on the next frame, for a control
that sets a choice and then goes -- an empty state's **Show all roles** or **Show all states** -- so
the focus is never lost to the page. A page with no bar leaves the focus where it is.

**Use it** right after the choice is set, through the same setter the bar uses. The button carries
`data-filter-button`, inside `[data-filter-bar]`.

**Used by:** My Pull Requests and My Work. **Pattern:** a function, no props. **Test:**
[`FilterBar.test.tsx`](src/shared/FilterBar.test.tsx).

## `FiltersLabel`

**What it is for:** the words inside a Filters button: "Filters", then, while n > 0, the round count
and a word only a screen reader hears, so the button is named "Filters 2 active".

**Use it** inside any Filters button, so every one reads the same.

Props:

| Prop    | Type     | Notes                                             |
| ------- | -------- | ------------------------------------------------- |
| `count` | `number` | The choices in force; at 0 the word stands alone. |

**Used by:** `FilterBar`. **Pattern:** inline text. **Test:**
[`FilterBar.test.tsx`](src/shared/FilterBar.test.tsx).

## `StatTiles`

**What it is for:** the row a panel's `StatTile`s sit in.

**Use it** around two or more tiles so they wrap, centre and space the same way everywhere.

Props:

| Prop        | Type        | Notes                                        |
| ----------- | ----------- | -------------------------------------------- |
| `children`  | `ReactNode` | The tiles, or a tile wrapped in a `Tooltip`. |
| `className` | `string`    | Merged onto the row.                         |

**Used by:** Milestones and the engagement summary. **Pattern:** a layout wrapper. **Test:**
[`StatTile.test.tsx`](src/shared/StatTile.test.tsx).

## `StatTile`

**What it is for:** one boxed count: the number beside its caption.

**Use it** for a figure a person scans (items closed, tests passing). **Do not use it** for prose, or
for a count that belongs in a row's meta. It forwards its ref and spreads the rest of its props onto
the box, so a `Tooltip` can wrap one; those are plain `div` attributes and are not listed.

Props:

| Prop    | Type        | Notes                                                        |
| ------- | ----------- | ------------------------------------------------------------ |
| `count` | `ReactNode` | The number (or `3/5`, `42%`), already formatted.             |
| `label` | `ReactNode` | What it counts.                                              |
| `color` | `string`    | A health colour for the number, when the count is a verdict. |

**Used by:** Milestones, Burn, the issue report, and `ListPanel`'s lead (a card's figures). **Pattern:** a ref-forwarding presentational box. **Test:**
[`StatTile.test.tsx`](src/shared/StatTile.test.tsx).

## `StatChips`

**What it is for:** the row a panel's `StatChip`s sit in.

**Use it** around the chips so they wrap and centre the same way everywhere.

Props:

| Prop        | Type        | Notes                |
| ----------- | ----------- | -------------------- |
| `children`  | `ReactNode` | The chips.           |
| `className` | `string`    | Merged onto the row. |

**Used by:** `ListPanel`'s lead (Test Health's verdicts). **Pattern:** a layout wrapper. **Test:**
[`StatChip.test.tsx`](src/shared/StatChip.test.tsx).

## `StatChip`

**What it is for:** one verdict as a chip: `Passed 100%`, or `Web UI · 2 failures` in the failure colour.

**Use it** for a row of verdicts a person reads at a glance. **Do not use it** for a count that is
scanned (that is a `StatTile`). The chip is text, so its accessible name is its visible text. It
spreads the rest of its props onto the badge.

Props:

| Prop       | Type               | Notes                                                                           |
| ---------- | ------------------ | ------------------------------------------------------------------------------- |
| `label`    | `string`           | What it is a verdict on: `Passed`, `Agent`.                                     |
| `value`    | `string`           | The figure, already formatted: `100%`.                                          |
| `failures` | `number`           | Above zero the chip is red and says `<n> failures` in place of the value.       |
| `tone`     | `"pass" \| "warn"` | The colour of a chip with no failures: green, orange, or neutral when left out. |

**Used by:** `ListPanel`'s lead (Test Health's verdicts). **Pattern:** a ref-forwarding badge. **Test:**
[`StatChip.test.tsx`](src/shared/StatChip.test.tsx).

## `StatusMessage`

**What it is for:** the result of an act: a success or a stated refusal, in the verb's own words.

**Use it** as a `PanelFrame` `toast`, or under a form. Success hides itself after 30 seconds; an error
stays until dismissed. **Do not use it** for a state of the page (use `EmptyState`).

Props:

| Prop         | Type                   | Notes                                                   |
| ------------ | ---------------------- | ------------------------------------------------------- |
| `status`     | `"success" \| "error"` | Colours the box; `error` is announced as an alert.      |
| `children`   | `ReactNode`            | The message.                                            |
| `onDismiss`  | `() => void`           | Called when the person dismisses it or it hides itself. |
| `autoHideMs` | `number`               | Overrides the 30 s success default; `0` never hides.    |

**Used by:** Prompts, Configuration, the plan dialog and Create Prompt. **Pattern:** a dismissible live region. **Test:**
[`StatusMessage.test.tsx`](src/shared/StatusMessage.test.tsx).

## `InfoTip`

**What it is for:** a small info icon whose tooltip describes the thing beside it.

**Use it** beside a panel's title or a form section's title, in place of a helper sentence in the
body. **Do not use it** for the only copy of something a person must read.

Props:

| Prop      | Type        | Notes                                             |
| --------- | ----------- | ------------------------------------------------- |
| `content` | `ReactNode` | What the tooltip says.                            |
| `label`   | `string`    | The icon's accessible name; default `About this`. |

**Used by:** Create Prompt and the Prompts panel. **Pattern:** a keyboard-reachable description tooltip. **Test:** none of its own
yet.

## `TabRows`

**What it is for:** the one wrapper a page's in-page tab rows sit in. It owns their space, the way a
panel row owns the space around its panels.

**Use it** around every Fluent `TabList` that switches a page's views or a panel's sub-views: Home's
Focus, Board, Sprint and Actions strip, Team Agile's Standup, Triage and Releases strip, and the
Standup panel's Agenda and grain tabs. Two rows that stack go in one `TabRows`. **Do not** give the
`TabList` a className, a style or a margin: the wrapper's padding and gap are the only space.

Props:

| Prop       | Type        | Notes                        |
| ---------- | ----------- | ---------------------------- |
| `children` | `ReactNode` | One tab row, or two stacked. |

What is drawn:

```html
<div class="tabRows" data-tab-rows>
  <!-- column; padding-block: tabRowsPadding; row-gap: tabRowGap -->
  <!-- TabList -->
  <!-- TabList -->
</div>
```

| Token (`src/shell/layoutTokens.ts`) | Value                                                | What it is                                                                                                                             |
| ----------------------------------- | ---------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------- |
| `tabRowsPadding`                    | `controlRowsSpace`: `tokens.spacingVerticalM`, 12 px | Above and below the rows. The same value as the space under a list panel's filter chips, so tab rows and chip rows read as one family. |
| `tabRowGap`                         | `tokens.spacingVerticalS`, 8 px                      | Between two rows stacked in one wrapper.                                                                                               |

**Used by:** Home's strip (`src/modules/ado/routes.tsx`), `RitualTabs`
(`src/modules/solitaireAgile/RitualPage.tsx`) and the Standup panel. **Pattern:** a wrapper that owns
its children's spacing, so nothing inside has a margin. **Test:**
[`TabRows.test.tsx`](src/shared/TabRows.test.tsx), which also reads every source file and fails on a
`TabList` outside a `TabRows`, or one with a className or a style.

## `TAB_ROWS_CLASS`

**What it is for:** the wrapper's class name, `tabRows`, so a test or a style can find it without
retyping it. `data-tab-rows` marks the same element. **Used by:** `TabRows` and its test. **Test:**
`TabRows.test.tsx`.

## `HairlineDivider`

**What it is for:** the one-pixel rule between a panel's header and its body.

**Use it** where `PanelFrame` does not already draw one. **Do not use it** as spacing.

Props:

| Prop    | Type            | Notes                             |
| ------- | --------------- | --------------------------------- |
| `style` | `CSSProperties` | Merged over the rule's own style. |

**Used by:** the Dashboard, Test Health, Configuration and `PanelFrame`. **Pattern:** a styled `hr`. **Test:** none of its own yet.

## `ImageDropZone`

**What it is for:** one picture in, by drop, paste or a file picker; it hands the caller a `File` and writes nothing.

**Use it** where a person attaches one image. **Do not use it** for several files.

Props:

| Prop          | Type                                   | Notes                                                                                                                                                                            |
| ------------- | -------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `label`       | `string`                               | What the zone is for; also its accessible name.                                                                                                                                  |
| `hint`        | `ReactNode`                            | A line under the picker, while the zone is empty.                                                                                                                                |
| `file`        | `File \| null`                         | The image it holds. The caller owns it.                                                                                                                                          |
| `onFile`      | `(file: File \| null) => void`         | Called with the image, or `null` on Remove.                                                                                                                                      |
| `disabled`    | `boolean`                              | Takes nothing.                                                                                                                                                                   |
| `compact`     | `boolean`                              | A shorter 16:6 box, for a dialog.                                                                                                                                                |
| `emptyHeight` | `string`                               | A fixed CSS height while the zone holds no picture, such as `"180px"`. Holding one, the zone is its 16:10 box, and stays so until the caller empties it. Ignored when `compact`. |
| `next`        | `RefObject<HTMLButtonElement \| null>` | The button that acts on the file; the zone reads what to press from its label and hands it focus once a file is in.                                                              |

**Used by:** the card page's cover (`AttachCover`, with `EMPTY_COVER_ZONE_HEIGHT`, 180 px) and the create dialog (`compact`). **Test:** `ImageDropZone.test.tsx`, `AttachCover.test.tsx`.

## `imageProblem`

**What it is for:** the sentence the Cover verb would say about a file, or `null` when it takes it. **Used by:** `ImageDropZone`. **Test:** `ImageDropZone.test.tsx`.

Props:

| Prop   | Type                           | Notes                                   |
| ------ | ------------------------------ | --------------------------------------- |
| `file` | `Pick<File, "name" \| "size">` | The file to check by its name and size. |

## `imageFrom`

**What it is for:** the one image among what was dropped or pasted, or `null`. **Used by:** `ImageDropZone`. **Test:** `ImageDropZone.test.tsx`.

Props:

| Prop    | Type                                | Notes                              |
| ------- | ----------------------------------- | ---------------------------------- |
| `items` | `DataTransfer \| null \| undefined` | The drop's or the paste's payload. |

## `namedFile`

**What it is for:** a pasted snap has no name; this gives it one the verb can take, from its type. **Used by:** `ImageDropZone`. **Test:** `ImageDropZone.test.tsx`.

Props:

| Prop   | Type   | Notes             |
| ------ | ------ | ----------------- |
| `file` | `File` | The file to name. |

## `useDropTarget`

**What it is for:** the drop behaviour of a target for a dragged item: whether a drag of its own type
is over it, and the four handlers that know. It counts `dragenter` against `dragleave`, so passing over
a child never flickers the highlight, and a `dragend` or `drop` anywhere in the window resets it.

**Use it** when the target is drawn by something else, such as a button. **Do not use it** for a
file drop; `ImageDropZone` is that. Returns `{ over, dropProps }`; spread `dropProps` on the element,
which sets `data-over` while a drag is over it.

Props:

| Prop         | Type                                  | Notes                                                          |
| ------------ | ------------------------------------- | -------------------------------------------------------------- |
| `accepts`    | `string`                              | The drag type it takes; any other drag passes over unlit.      |
| `onDrop`     | `(e: DragEvent<HTMLElement>) => void` | Called for a drop of its own type only.                        |
| `disabled`   | `boolean`                             | Refuses the drop (`dropEffect` `none`) and draws no highlight. |
| `dropEffect` | `DataTransfer["dropEffect"]`          | What the pointer says over it; the browser's default if unset. |

**Used by:** `DropTarget`, and Triage's seats, pool, Skip and Close. **Test:**
[`DropTarget.test.tsx`](src/shared/DropTarget.test.tsx).

## `DropTarget`

**What it is for:** a `div` that takes a drop, in the drop zone's look: `useDropTarget` plus its
styles. Any other prop of a `div` passes through.

Props:

| Prop         | Type                                  | Notes                                   |
| ------------ | ------------------------------------- | --------------------------------------- |
| `accepts`    | `string`                              | As `useDropTarget`.                     |
| `onDrop`     | `(e: DragEvent<HTMLElement>) => void` | As `useDropTarget`.                     |
| `disabled`   | `boolean`                             | As `useDropTarget`.                     |
| `dropEffect` | `DataTransfer["dropEffect"]`          | As `useDropTarget`.                     |
| `outlined`   | `boolean`                             | Draws the dashed brand outline at rest. |
| `children`   | `ReactNode`                           | What the target holds.                  |

**Used by:** the Board's lanes. **Test:** [`DropTarget.test.tsx`](src/shared/DropTarget.test.tsx),
`Board.done.test.tsx`.

## `useDropTargetStyles`

**What it is for:** the drop zone's two looks, `outlined` (1px dashed brand) and `over` (the brand
tint and a 2px solid brand edge), for a target that draws its own element. **Used by:** `DropTarget`.

## `HOLD_MS`

**What it is for:** how long a held write waits before it is sent: 5000 ms. **Used by:**
`useHeldSends`, `HoldLine`.

## `useHeldSends`

**What it is for:** a write that waits before it goes, with an Undo -- a mail client's undo-send --
for a verb with no reverse. `hold(item)` queues an item; after `HOLD_MS` its `send` runs. `undo()`
takes the newest back and calls its `restore("undone")`; with nothing held it returns `null`, and is a
`late` event when the newest has only just gone. Leaving sends what is held: on unmount, and on
`pagehide` or `visibilitychange` to hidden with `keepalive: true`, once each. A refused send calls
`restore("refused")` and `onRefused`; one refused after the page has gone calls `onRefusedAway`. It has
no markup: `HoldLine` draws it.

Props:

| Prop            | Type                                | Notes                                                               |
| --------------- | ----------------------------------- | ------------------------------------------------------------------- |
| `onSent`        | `(item: T) => void`                 | After a send was done.                                              |
| `onRefused`     | `(item: T, reason: string) => void` | After a send was refused, with its stated reason.                   |
| `onRefusedAway` | `(item: T, reason: string) => void` | A refusal after the page unmounted, for something that outlives it. |

**Used by:** Triage. **Test:** [`useHeldSends.test.ts`](src/shared/useHeldSends.test.ts).

## `secondsLeft`

**What it is for:** the whole seconds left on a hold, as a countdown says them; never below 1.
**Used by:** `HoldLine`. **Test:** [`useHeldSends.test.ts`](src/shared/useHeldSends.test.ts).

Props:

| Prop    | Type     | Notes                  |
| ------- | -------- | ---------------------- |
| `until` | `number` | When the item is sent. |
| `now`   | `number` | The countdown's clock. |

## `HoldLine`

**What it is for:** the line a held write is said on: the pending pill (the newest held item, its
countdown in the `holdCountdown` role and how many more, on the `holdSurface` role, drawn only while
something is held), its refused form (the error icon and
the stated sentence in the danger colour, with Dismiss), a polite live region that speaks at the hold's
start and end only, and Undo, a full-size outlined button (32 high, 13px words after a 14px icon),
always drawn and disabled but focusable while nothing is held. What an
item is called is the page's: the pill knows no page's nouns.

Two forms. The header form, the default, is the above. The strip form (`variant="strip"`) is one
rounded strip the width of its slot -- 13px, gap 6, radius 999, padding 4 4 4 14, on the same
`holdSurface` with the `paperLine` edge -- with Undo inside its round end as a pill of its own (26 high,
radius 999, padding 0 12, no icon) and no undo key. It is drawn from the first hold on, and keeps its
last words after the hold ends (`saving`, then `sent`, or the undone or too-late words) until the next
event. Its live region is drawn before the strip and outside it, so the first hold is heard.

Props:

| Prop                | Type                                   | Notes                                                                  |
| ------------------- | -------------------------------------- | ---------------------------------------------------------------------- |
| `holds`             | `HeldSends<T>`                         | What `useHeldSends` returned.                                          |
| `onUndo`            | `() => void`                           | Undo pressed.                                                          |
| `spoken`            | `(item: T) => string`                  | Heard as a hold starts, before ", sends in 5 seconds."                 |
| `undone`            | `(item: T, pending: number) => string` | Heard after an undo; `pending` is how many writes are still held.      |
| `undoTip`           | `string`                               | Undo's tooltip.                                                        |
| `goneTip`           | `(item: T) => string`                  | Undo's tooltip once the newest was sent and nothing is held.           |
| `refused`           | `(item: T, reason: string) => string`  | The refused pill's words, also heard once.                             |
| `late`              | `(item: T) => string`                  | Heard for an undo a moment too late.                                   |
| `focusAfterDismiss` | `() => void`                           | Where the focus goes after Dismiss when Undo has nothing to take back. |
| `after`             | `ReactNode`                            | What sits after Undo, such as the page's Refresh.                      |
| `variant`           | `"header" \| "strip"`                  | The form: the pill then Undo (default), or the strip with Undo inside. |
| `countdown`         | `(seconds: number) => string`          | The countdown's words for the eye; "sends in 4s" by default.           |
| `heldSpoken`        | `(item: T, seconds: number) => string` | Heard as a hold starts, in place of the default sentence.              |
| `sent`              | `(item: T) => string`                  | Heard once a send is done, and shown by the strip; "Sent." by default. |
| `saving`            | `(item: T) => string`                  | The strip's words while a send is on its way.                          |

**Used by:** Triage (the header form), the Backlog list (the strip form). **Test:** [`HoldLine.test.tsx`](src/shared/HoldLine.test.tsx).

## `holdLineText`

**What it is for:** the pill's words from the state alone. **Used by:** `HoldLine`. **Test:**
[`HoldLine.test.tsx`](src/shared/HoldLine.test.tsx).

Props:

| Prop        | Type                                  | Notes                                            |
| ----------- | ------------------------------------- | ------------------------------------------------ |
| `holds`     | `Pick<HeldSends<T>, "held" \| "now">` | What is held, and when.                          |
| `countdown` | `(seconds: number) => string`         | The countdown's words; "sends in 4s" by default. |

## `holdLineParts`

**What it is for:** the pill's words in their three parts -- what is held, its countdown and how many
more -- so the pill can draw the countdown in `holdCountdown`; `null` when nothing is held. **Used
by:** `HoldLine`, `holdLineText`. **Test:** [`HoldLine.test.tsx`](src/shared/HoldLine.test.tsx).

Props:

| Prop        | Type                                  | Notes                                            |
| ----------- | ------------------------------------- | ------------------------------------------------ |
| `holds`     | `Pick<HeldSends<T>, "held" \| "now">` | What is held, and when.                          |
| `countdown` | `(seconds: number) => string`         | The countdown's words; "sends in 4s" by default. |

## `holdAnnouncement`

**What it is for:** what the live region says for the last event. **Used by:** `HoldLine`.

Props:

| Prop         | Type                                   | Notes                                            |
| ------------ | -------------------------------------- | ------------------------------------------------ |
| `event`      | `HoldEvent<T> \| null`                 | The last thing that happened.                    |
| `spoken`     | `(item: T) => string`                  | As `HoldLine`.                                   |
| `undone`     | `(item: T, pending: number) => string` | As `HoldLine`.                                   |
| `keySpoken`  | `string`                               | The undo key as a sentence says it.              |
| `refused`    | `(item: T, reason: string) => string`  | As `HoldLine`.                                   |
| `late`       | `(item: T) => string`                  | As `HoldLine`.                                   |
| `heldSpoken` | `(item: T, seconds: number) => string` | As `HoldLine`; the default sentence when absent. |
| `sent`       | `(item: T) => string`                  | As `HoldLine`; "Sent." when absent.              |

## `undoKeys`

**What it is for:** the undo key as a cap draws it, a sentence says it and `aria-keyshortcuts` names
it: Command on a Mac, Ctrl elsewhere. **Used by:** `HoldLine`, Triage's keys line. **Test:**
[`HoldLine.test.tsx`](src/shared/HoldLine.test.tsx).

Props:

| Prop  | Type      | Notes                          |
| ----- | --------- | ------------------------------ |
| `mac` | `boolean` | Defaults to `isMacPlatform()`. |

## `isMacPlatform`

**What it is for:** whether the undo key is Command rather than Control. **Used by:** `undoKeys`.
