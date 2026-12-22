# FocusTrack design system

FocusTrack answers one question: **where did my time go?** Then it helps people
stop when they want to. It is a screen time app, not a focus timer.

Screens: Today, Trends, Apps, Health, Blocker, Settings.

## Principles

1. **The number is the loudest thing.** Each topic has one coloured card with one
   big number. Everything around it is quiet: soft cards, no outlines.
2. **Never show a number we can't stand behind.** Time away, asleep or locked is
   not usage. If something is unknown, say so instead of showing a zero.
3. **Compare like with like.** "Today so far" is compared with the same point in
   the earlier period, never with a finished one.
4. **Say it in words people use.** "Longest stretch", not "max session duration".
   Permissions explain what they unlock before asking.
5. **Quick and calm.** Motion only explains a change, stays under 250 ms, and
   respects the system's reduced-motion setting.
6. **One system, two shapes.** PC and phone share screens and components. Only
   navigation, density and the leading number differ.

## Colour (`lib/design/tokens.dart`)

Apps belong to five groups. A group keeps its colour on every screen.

| Group | Holds | Light | Dark |
|---|---|---|---|
| Work | work, development, design, productivity | `#3346C0` | `#516CE9` |
| Communication | chat, mail, calls | `#1F9BBA` | `#37ABCA` |
| Browsing | web browsers | `#BE7C1C` | `#D58800` |
| Leisure | video, music, social, games | `#9E174B` | `#CF386B` |
| Other | system and unsorted | grey | grey |

The four hues are checked against every pair, in both themes, for red-green
colour blindness and 3:1 contrast. Re-run the check before changing one. Groups
are always named next to their colour, so colour is never the only clue.

Work blue is also the brand accent. Good, warning and bad are separate colours,
used only for state and always with words.

### Topic colours (`TileTone`)

| Topic | Colour | Illustration |
|---|---|---|
| Screen time | blue | clock |
| Sleep | indigo | moon |
| Movement | green | footprints |
| Breaks | orange | mug |
| Body | magenta | heart |
| Blocker | purple | shield |
| Trends | teal | bars |

A topic keeps its colour and illustration on every screen. White text on both
ends of each gradient has at least 4.5:1; `test/art_sheet_test.dart` checks it.

## Illustrations (`lib/design/art.dart`)

Our own, drawn in code: rounded, glossy objects lit from the top left, on a
100 by 100 grid. They sit fully inside the top right corner of a coloured card, or
stand alone in onboarding. One per card, never behind text.

## Type

The system's own font: Segoe UI Variable on Windows, Roboto on Android.

| Style | Size / weight | For |
|---|---|---|
| `display` | 50 / 700 | The one number a screen leads with |
| `title` | 28 / 700 | Screen title |
| `figure` | 19 / 700 | Supporting numbers |
| `heading` | 15 / 600 | Section titles |
| `body` | 14 / 400 | Everything else |
| `caption` | 12.5 / 400 | Labels, axes, hints |

Durations use tabular figures so they don't jitter while counting.

## Space, shape, motion

- Spacing: 4, 8, 12, 16, 24, 32, 48.
- Radius: 26 for cards, 16 for controls, full for buttons, 5 for chart marks.
  Cards pad 20 and sit 12 apart.
- The page has a slow glow behind it (`Backdrop`). Cards are solid.
- Motion: 120 ms for hover and press, 220 ms for layout; ease-out.
- Touch targets: at least 44 px on phones.

## Layout

| Width | Navigation |
|---|---|
| under 640 | Floating pill bar, settings in the corner |
| 640 to 959 | Floating icon rail |
| 960 and up | Floating sidebar with live status |

Content is at most 1160 px wide.

## Icons

Phosphor, through `AppIcons` only. Outline by default, filled for the chosen
tab. An icon never stands without a word or a tooltip.

## Charts

- **Bars**: 24 px at most, 2 px gaps between segments, one axis from zero.
- **Heat grid**: one hue, light to dark, for "when".
- **Pill bars**: seven days to compare and tap, the chosen one in full colour.
- **Ring**: how much of the daily limit is used, only when there is a limit.
- **Goal rings**: goals inside each other, each named beside them with its number.
- **Donut**: categories, always with the named list under it.
- **Change chip**: arrow, percent and colour, hidden under 5%.
- Every chart has a text or table equivalent.

## Health

Say how a number is known. A night from a watch is "measured", a night worked
out from phone use is "estimated". Leave out what can't be read, such as stress,
rather than guessing it.

## Blocking

The lock is a promise: only the friend's password opens it. Say plainly what it
can't stop, and never offer a way around it inside the app.

## Logo (`brand/logo`)

A clock face that is also a focus ring; the orange quarter is the time you take
back. Change the shape in `make_logo.py`, then run `make_icons.py` to redraw
every icon in the project. Up to 48 px use `icon-small.svg`, which is larger in
its frame. Keep a quarter of the icon's width clear around it, and don't
recolour it: `mark-mono.svg` is there for one-colour use.
