# Design: plain native, round 2

Both apps (web + Flutter) follow one look: what Apple's own apps do, with the
grey grouped-list "Settings" feel taken out. Plain white (or black) ground,
system font, ink for actions, and colour only where it means something.
Light and dark follow the device setting.

The test for every element: does it help someone get something done? If it's
only there to look designed (eyebrows, numerals, gradients, tag chips, maturity
badges, decorative serif headings, glow shadows), remove it.

Round 2 mockup (light + dark, phone + desktop):
https://claude.ai/artifact/QX7PgRHZHMPxTWMmruwn2i

## Principles

1. **Colour means something.** Green = gets money back, orange = owes. Each
   person has an avatar colour. Everything else is ink and grey.
2. **Lists sit on the ground.** No rounded white boxes around lists. Rows are
   separated by a hairline that starts after the leading avatar or tile.
3. **One ink button per screen** for the main action (Add expense, Mark as
   paid). Everything else is a grey-fill button or a plain text button.
4. **Lead with the answer.** The trip screen opens with who owes whom (one big
   number plus a bar per person), not with a list.

## Colour tokens

| Token        | Light                   | Dark                       | Use |
|--------------|-------------------------|----------------------------|-----|
| `bg`         | `#FFFFFF`               | `#000000`                  | Page ground |
| `surface`    | `#F2F2F5`               | `#1C1C1E`                  | Fill: inputs, grey buttons, tool tiles, the payment card |
| `surface-2`  | `#E6E6EB`               | `#2C2C2E`                  | Hover / pressed fill |
| `elevated`   | `#FFFFFF`               | `#1C1C1E`                  | Sheets, side panels, menus |
| `separator`  | `rgba(60,60,67,0.16)`   | `rgba(120,120,128,0.42)`   | Hairlines under rows |
| `text`       | `#000000`               | `#FFFFFF`                  | Primary text, ink buttons, links |
| `text-2`     | `#6C6C72`               | `#9A9AA1`                  | Secondary text |
| `text-3`     | `rgba(60,60,67,0.3)`    | `rgba(235,235,245,0.3)`    | Placeholders, disabled |
| `accent`     | = `text`                | = `text`                   | Kept for old rules; there is no blue |
| `on-accent`  | `#FFFFFF`               | `#000000`                  | Label on an ink fill |
| `green`      | `#1A7F42`               | `#30D158`                  | Gets money back / owed to you |
| `orange`     | `#B4530A`               | `#FF9F0A`                  | Owes / you owe |
| `red`        | `#D70015`               | `#FF453A`                  | Errors, destructive |

Person colours (white initial, 4.5:1): you `#636366`; others in the order
they were added: `#5753D6`, `#C8326A`, `#1F7A70`, `#A15C00`, `#2F6FB5`,
`#8E44AD`, `#3D7A1F`, `#B03A2E`. Web: `lib/people.tsx` (`PeopleProvider`,
`PersonAvatar`).

## Type

System font (SF on Apple devices). Every amount of money uses the rounded
variant (`ui-rounded` / SF Pro Rounded) with tabular figures (`--rounded`,
`.money` on web).

| Role          | Size / line / weight | Notes |
|---------------|----------------------|-------|
| Large title   | 34 / 41 / 700, −0.4 tracking | One per page |
| Hero amount   | 48–56 / 600 rounded | Your position on a trip |
| Section title | 22 / 28 / 700 | "Expenses", "Balances", "Tools". Sentence case, not small grey caps |
| Body          | 17 / 22 (phone), 15 / 20 (desktop) | Row titles |
| Secondary     | 15 / 20 (phone), 13 / 18 (desktop) `text-2` | Row subtitles, day headers (semibold) |

No uppercase labels except the month on a calendar tile.

## Components

- **Row**: leading avatar / tile (36–40), title + subtitle, trailing value.
  The hairline runs under the text column only.
- **Ink button**: `text` fill, `bg` label, fully rounded; 50 tall on phone,
  40 on desktop.
- **Fill button**: `surface` fill, `text` label, fully rounded.
- **Plain button**: `text`, semibold, no fill (Filter, Record, Edit).
  Destructive is `red`.
- **Balance chart**: one row per person sorted by net; a hairline centre line;
  a rounded bar right (green) or left (orange), width ∝ |net| / max |net|;
  the amount signed and coloured on the right; "You" in bold.
- **Calendar tile**: 40×40 fill, month (10, bold, `text-2`) over day (18).
- **Tool tile**: `surface` fill, radius 16, icon top-left, name bottom-left.
- **Overflow menu (⋯)**: grey-fill circle; occasional actions only.

## Screens

- **Home**: large title, "Balances" (one row per trip you owe or are owed
  on), "Coming up" (next trips), "Tools" (3-column tiles), "Work"
  (restricted tools, 2-column).
- **Trip**: title + "Nov 20 – 23 with Jordan, Priya and Maya"; hero
  ("You owe Jordan" / big amount); balance chart; Settle up (fill button);
  then "Expenses" with the total and search, grouped by day, payer avatar on
  every row. Desktop puts balances in a right column; phone stacks them on
  top and pins an ink Add expense bar to the bottom.
- **Add expense**: amount first (large, centred), "What was it for?", payer
  as a row of avatars (selected has an ink ring), split rows with check
  circles and each person's share.
- **Settle up**: "Three payments clear every balance."; your payment as a
  fill card with an ink "Mark as paid"; "Everyone else"; "Paid" history.

## Layout

- Web: home and lists in a ~720px column; the trip page uses the width
  (ledger + 340px balance column). Top bar: app name, tools as plain words
  (current one in ink, semibold), avatar.
- Mobile: plain ground, large titles, primary action pinned to the bottom.
- Show summary info once per view.
