# Design: plain native

Both apps (web + Flutter) follow one look: what Apple's own apps do. System
font, white/black surfaces, one blue accent, grouped lists, almost no
decoration. Light and dark follow the device setting.

The test for every element: does it help someone get something done? If it's
only there to look designed (eyebrows, numerals, gradients, tag chips, maturity
badges, decorative serif headings, glow shadows), remove it.

## Color tokens

| Token        | Light                   | Dark                       | Use |
|--------------|-------------------------|----------------------------|-----|
| `bg`         | `#F2F2F7`               | `#000000`                  | Page background |
| `surface`    | `#FFFFFF`               | `#1C1C1E`                  | Cards / grouped list sections, sheets |
| `surface-2`  | `#E9E9EE`               | `#2C2C2E`                  | Inputs, segmented control track, hover |
| `separator`  | `rgba(60,60,67,0.18)`   | `rgba(84,84,88,0.65)`      | Hairlines between rows, card borders (web only) |
| `text`       | `#000000`               | `#FFFFFF`                  | Primary text |
| `text-2`     | `rgba(60,60,67,0.6)`    | `rgba(235,235,245,0.6)`    | Secondary text, section headers |
| `text-3`     | `rgba(60,60,67,0.3)`    | `rgba(235,235,245,0.3)`    | Placeholders, disabled |
| `accent`     | `#007AFF`               | `#0A84FF`                  | Links, primary buttons, selection |
| `green`      | `#248A3D`               | `#30D158`                  | "You're owed", success |
| `orange`     | `#C93400`               | `#FF9F0A`                  | "You owe", needs attention |
| `red`        | `#D70015`               | `#FF453A`                  | Errors, destructive |

Money: owed = green, owe = orange, settled/neutral = `text-2`. No other
accent hues in the expense flow. Category colors are allowed only as a small
dot or icon tint, never as a fill behind text.

## Type

System font only (`-apple-system, BlinkMacSystemFont, "Segoe UI", Roboto,
sans-serif` on web; platform default in Flutter → SF on iOS). No serif.
Tabular figures for amounts.

| Role          | Size / weight | Notes |
|---------------|---------------|-------|
| Large title   | 28–34 / 700   | One per page: the page's name |
| Title         | 20 / 600      | Card titles, sheet titles |
| Headline      | 17 / 600      | Row titles, key amounts |
| Body          | 17 (mobile) / 15 (web) / 400 | |
| Secondary     | 15 / 400 `text-2` | Row subtitles |
| Section head  | 13 / 600 `text-2` | Above a grouped section, sentence case, no letter-spacing |
| Footnote      | 13 / 400 `text-2` | Hints under fields |

No uppercase eyebrows, no letter-spaced labels.

## Shape and spacing

- Spacing scale: 4, 8, 12, 16, 20, 24, 32.
- Radius: 12 for grouped sections and cards, 10 for buttons and inputs,
  pill only for the segmented control and small status labels.
- Web cards: 1px `separator` border OR no border on `bg`, never both border
  and shadow. No shadows except menus/sheets/dialogs.
- Never nest a card inside a card.

## Components

- **Grouped list**: `surface` rounded section, rows 44px min (52 with
  subtitle), 16px inset, hairline separators inset to the text start.
  Trailing: value in `text-2` and/or chevron.
- **Primary button**: filled `accent`, white label, 10 radius, 44px tall
  (36 on web desktop). One per screen.
- **Secondary button**: `surface-2` fill, `accent` label. Destructive uses
  `red` label.
- **Segmented control**: `surface-2` track, selected segment `surface` (light)
  / `#636366` (dark). Use for 2–4 peer views (Expenses / Settle up).
- **Overflow menu (⋯)**: occasional actions (edit details, summary, archive,
  activity, people). Not a row of equal buttons.
- **Search + filter**: one search field; filters hidden behind a "Filter"
  button and shown as removable chips only while active.
- **Empty states**: one sentence plus one action. No illustrations or ∅.

## Layout

- Web: max content width ~720px for lists/forms (wider only for tables and
  the Atlas map). Top bar: app name left, avatar right. Tool switching
  happens from the home list; no long nav row on phones.
- Mobile: large-title app bar that collapses; content in grouped sections on
  `bg`. Primary action as a bottom-anchored button or FAB, not both.
- Show summary info once. If balances are on the Settle up view, don't repeat
  them under the expense list.
