# EzBiz app redesign — "Logo teal & amber" (design spec v2)

Put this folder at `ezbiz/docs/redesign/`. It holds:
- `design_spec.md` — this file: the audit, tokens, components, every screen, charts, the date filter, icons, motion, and the image and animation plan with generation prompts.
- `mockups/*.dc.html` — the source of the design canvas (one file per screen). Open any file in a text editor to read exact colours, sizes and spacing. They are design files, not app code.
- `assets_src/` (you create it) — where generated images and Grok clips go before processing (see §11–§12).

The canvas itself (to look at): https://claude.ai/artifact/4TXrz1Bo1MwS4ZwAfWp5uw

**v2 changes (owner feedback, 2026-12-04):** colours now come from the logo (lighter teal + amber instead of dark teal + amber); no orange corner glows and no background rings anywhere; Home redesigned (light, settings gear added); bottom nav is icons only — no labels, no expanding pill, no ＋ button; splash and login use the real logo on light backgrounds; §15 explains how the old UI is kept so it can be restored.

Scope: the `ezbiz` sales app. `whitelist_admin` keeps its look for now; it can reuse the tokens later.

---

## 1. Audit of the current UI (from 43 screenshots, Pixel-5-size emulator, 1080×2340 px, density 2.75)

### 1.1 What the current styles are
| Token | Current value | Where |
|---|---|---|
| Primary | `#6C63FF` (indigo-violet) | buttons, headers, avatars, add buttons |
| Header gradient | `#6D65FF → #7A72FF` + pale circles | login, welcome, home header |
| Customer card | `#7C74FF` solid, 150 dp tall | top of catalogue / cart / edit |
| Background | `#F8F9FE` (cool grey-white) | custom screens |
| Background (other screens) | `#FEF7FF` + app bar `#E8E1F0` | Settings, Bills, dialogs, payment sheet — **default Material 3 seed theme** |
| Accent | `#FFC947` amber | "Retail" / "R" badges |
| Tints | primary `#EEEDFF`, success `#E8F5E9`, danger `#FFEBEE`, pending `#FFF4E5` | icon tiles, chips |
| Font | Roboto (system), titles 18–20 sp bold, body 14–16 sp | everywhere |
| Buttons | filled 56–60 dp, radius ~16, full width | Generate Bill, Save Order |
| Square icon buttons | 52–56 dp, radius 16, tinted | edit / delete / add |
| Cards | white, radius ~20, soft shadow, 16–20 dp padding, 16 dp gap | customers, items |
| Search | 56 dp, white, radius 16 | home, catalogue |
| Screen margin | ~20 dp | |

### 1.2 Problems (what the redesign fixes)
1. **Two visual languages.** Custom violet screens sit next to default Material 3 lavender screens (Settings, Bills list, dialogs, payment sheet, bill saved). It feels unfinished.
2. **Home is only a customer directory.** No overview of today's sales, orders, bills or collections.
3. **"N/A" everywhere.** Address/phone rows print "N/A" and waste space; the big violet customer card repeats them on three screens.
4. **Item rows say little.** The same box icon on all 2,181 items; negative stock shown raw ("Stock: -35"); a lone "₹" with no value; prices as `22.5 / Nos` and `100.0`; "Wholesale: —" labels.
5. **Wrong words.** The order flow's button says "Generate Bill" though it saves an order. Labels truncate ("Wholes…", "Characters per line (…").
6. **Item editor is a 3×3 grid of outlined fields** (Stock, MRP, Wholesale, Tax, Discount, Quantity, Rate, Net Rate, Free) with `1.0`, `0.0` decimals and no breakdown of the line total.
7. **Payment sheet** is a default segmented button with a weak outlined "Save Bill" at the bottom, while a dimmed "Save Bill" shows behind it; the save warning is a separate dialog.
8. **History** is a bare list with two outlined "From"/"To" buttons: no presets, no totals, no status colours.
9. **Settings** is a long technical form (chunk size in bytes, pause in ms) with a cloud of outlined chips for test prints.
10. **Inconsistent number formats** (`₹85`, `₹200.01`, `100.0`, `1.0`).

---

## 2. Brand direction

Light, calm and premium, built from the logo: **teal `#0BAE98`** and **amber `#FCA309`** with the logo's grey for text accents. Teal carries trust and every main action (a deeper teal for buttons so white text stays readable); amber is the spark — the add button, the active-tab dot, warnings, the one number that matters in a chart. Cool off-white ground, white cards, soft mint tints, generous spacing, one typeface. No corner glows, no background rings, no dark green slabs.

Logo: `ezbiz/assets/brand/logo.png` (the owner's launcher icon: white circle, "Ez Biz", tagline "Makes your trade easy"). Ask the owner for a large PNG or SVG for the splash; the 192 px icon is only good up to ~96 dp.

---

## 3. Tokens (implement as `lib/theme/tokens.dart` + a `ThemeExtension`)

### 3.1 Colour
| Name | Hex | Use |
|---|---|---|
| teal900 | `#065A4C` | rare: darkest text on mint |
| teal800 | `#08705F` | text on mint chips, stepper, filter button, panel gradient end |
| **teal700** | `#0A8371` | **primary**: links, selected chips, active nav icon, focus text (4.7:1 on white) |
| primary button | `#0A8A77 → #097A68` | button gradient (white text ≥ 4.5:1 across it) |
| teal600 | `#0B9A85` | secondary fills, illustration |
| **teal500** | `#0BAE98` | **logo teal**: focus border, chart lines, success check, brand fills (never under white text) |
| teal400 | `#3CC4B0` | chart series 2, online dot |
| teal300 | `#7FD8CA` | chart bars |
| teal200 | `#B6EAE1` | borders on selected rows, chart bars |
| teal100 | `#DDF5F0` | success/pending chip bg, range band |
| teal50 | `#EFFAF8` | icon tiles, row highlight `#F2FBF9`, light hero top `#E4F7F3` |
| amber700 | `#9A5A00` | text on amber tints, "due" amounts, today label |
| amber600 | `#E08D00` | gradient end |
| **amber500** | `#FCA309` | **logo amber**: badges, dots, highlights (never as text on white) |
| amber400 | `#FDB943` | gradient start |
| amber200 | `#FEDFA0` | soft fills |
| amber100 | `#FFF0D1` | "Retail"/"Credit" chip bg |
| amber50 | `#FFF8EA` | notes, warnings bg |
| ink900 | `#16201D` | main text (also text on amber fills) |
| ink700 | `#3A4643` | secondary text |
| ink500 | `#5E6B67` | meta text (passes 4.5:1 on the ground) |
| ink400 | `#8A9592` | placeholders, disabled icons only |
| logo grey | `#606060` | wordmark-style accents only |
| line | `#E2E8E5` | input/chip borders |
| lineSoft | `#EAEFED` | card borders, dividers |
| ground | `#F4F6F5` | app background |
| surface | `#FFFFFF` | cards, sheets |
| surfaceAlt | `#F8FAF9` | input fill |
| danger | `#A8352F` text / `#C2413A` border / `#FBEAE8` bg | negative stock, cancelled, errors |
| info | `#24578A` text / `#E6F0FA` bg | UPI chip |
| warning | `#8A5A0C` text / `#FDF1DC` bg | soft warnings |

Rules: white text only on the primary button gradient, teal700 and darker; **never white text on logo teal or on amber** (use ink900 on amber). Status is never shown by colour alone — always a word. If the owner sends exact brand values, change `teal500`/`amber500` and re-derive the ramps with the same lightness steps.

### 3.2 Gradients (soft only — no radial corner glows, no rings)
- `lightHero`: linear top→bottom `#E4F7F3 → #F4F6F5` (login, bill saved headers); splash `#FFFFFF → #F7FCFB → #EAF8F5`.
- `todayCard`: 155° `#0A8A77 → #0A8371 → #08705F` (Home "Today" card).
- `primaryButton`: `#0A8A77 → #097A68`, inner top highlight `rgba(255,255,255,0.18)` 1 px.
- `tealPanel`: linear 160° `#0A8371 → #08705F` (cart bar, selected payment tile, swipe track, History summary, printer card) — small text on it is white at ≥ 90 % opacity.
- `amberCta`: linear 150° `#FDB943 → #E08D00` (add button, New bill tile icon, best-month column).
- Quick tiles: teal `#E6F8F4 → #D3F1EA`, amber `#FFF6E0 → #FFEBC2`.
- Chart fill: teal500 at 25 % → 0 %. Progress bar: `#0BAE98 → #FCA309`.

### 3.3 Typography — Plus Jakarta Sans (bundle the TTF, OFL) + `NotoSansMalayalam` fallback
Use `FontFeature.tabularFigures()` on every amount, quantity, date and bill number.

| Style | Size/line | Weight | Tracking |
|---|---|---|---|
| moneyHero | 40/46 | 800 | −1.0 |
| h1 (screen title) | 26/32 | 800 | −0.6 |
| h2 (sheet title) | 20/26 | 800 | −0.3 |
| h3 (section) | 17/22 | 700 | 0 |
| title (row) | 15/20 | 700 | 0 |
| body | 14/21 | 500 | 0 |
| meta | 12/16 | 600 | 0 |
| label (field) | 12/16 | 700 | 0 |
| overline | 11/14 | 700 | +1.0, uppercase |
| button | 16/20 (lg), 14/18 (md) | 700 | 0 |

Amount widget (`AmountText`): `₹` at ~55% size and 70% opacity, whole rupees full size, `.paise` at ~55% size and 55% opacity. Indian grouping (`2,14,890`). Compact form for KPIs (`₹4.82L`, `₹31.4k`). Always 2 decimals for paise amounts except compact KPIs. Item names are shown exactly as stored (often capitals); never re-case them.

### 3.4 Spacing, radius, elevation
- Spacing scale: 4, 8, 12, 16, 20, 24, 32, 40. Screen gutter **20**. Card padding 14–16 (rows), 18–20 (summary cards). Gap between cards 10. Section gap 22–24.
- Radius: chip-inner 8, input 14, button 16, card 20, hero/large card 22–24, sheet top 28, pill 999. Icon tiles 14–16.
- Elevation: (1) flat = 1 px `lineSoft` border, no shadow — default for list rows (cheap to draw); (2) raised = `0 2 6 rgba(22,32,29,.04), 0 14 32 rgba(22,32,29,.07)` — quick-action card, nav bar; (3) glow = `0 10 24 rgba(10,131,113,.28)` under primary buttons, `rgba(224,141,0,.28)` under amber buttons; sheets `0 -12 40 rgba(16,28,25,.18)`. Scrim `rgba(16,28,25,.5)`.
- Touch targets ≥ 44 dp. Top safe area: content starts at status-bar inset + 8 dp.

### 3.5 Motion tokens
| Token | Value |
|---|---|
| press | 120 ms, scale 0.97 |
| standard | 220 ms, `easeOutCubic` |
| emphasized (sheets, pages) | 320 ms, `Cubic(0.2, 0, 0, 1)` |
| addToCart | 260 ms, `easeOutBack` |
| listStagger | 30 ms per item, first 8 items only, fade + 12 dp slide |
| chartDraw | 650 ms, `easeOutQuart` |
| countUp | 600 ms, `easeOutCubic` |
| reduceMotion | when `MediaQuery.disableAnimations` is true: fades only, no stagger, no count-up, show poster frames instead of clips |

---

## 4. Components (`lib/ui/…`), each with a widget test

| Component | Spec |
|---|---|
| `AppButton` | variants primary (teal gradient, white), accent (amber gradient, ink900), secondary (white, 1 px line, teal text), destructive (danger bg, danger text), ghost. Sizes lg 56/58, md 46–50. Optional leading icon, trailing amount pill (`rgba(255,255,255,.14)`, radius 13). Loading state keeps width, shows a 20 dp spinner. Press scale + light haptic. |
| `SwipeToConfirm` | 64 dp track, tealPanel gradient, radius 22, 52 dp amber thumb with arrow, label centred, `›››` hint. Drag past 85 % = confirm (medium haptic), else spring back. On confirm: thumb → check, track fills, then callback. Screen readers: semantic action "Save bill" opens a confirm dialog instead of dragging. |
| `AppCard` | white, radius 20, 1 px lineSoft; `raised` flag for elevation 2. |
| `TodayCard` | teal card (`#0A8A77 → #0A8371 → #08705F`, 155°), radius 24, 1 px `rgba(255,255,255,.14)` border, teal glow shadow; all text white (small text at 100 %); ₹ in amber400, paise white 72 %; date and trend chips `rgba(255,255,255,.16)`; white hairlines; three stats (Collected marked with an amber dot). No glows, no rings. |
| `QuickTile` | radius 22, tinted gradient (teal or amber), 44 dp icon tile, title 15/800 + one-line hint, ↗ arrow top-right. |
| `AppSearchField` | 52 dp, white, radius 16, 1 px line, leading search icon, clear button when text present, placeholder shows count ("Search 2,181 items"). |
| `AppTextField` | label above (12/700), 50–52 dp field, surfaceAlt fill + line border; focused: white fill, 2 px teal600 border + 4 px `rgba(35,144,108,.12)` ring; error: 2 px danger border + message below; prefix `₹` / suffix `%` in ink400/teal. |
| `AppChip` | 34–36 dp pill; selected = teal700/800 fill, white text (+ amber check icon for presets); unselected = white + line border. Count badge = amber circle with ink text. |
| `StatusBadge` | 22–24 dp pill, 11/700: Pending/Billed/Cash = teal100/teal800, Credit/Retail = amber100/amber700, UPI = info, Cancelled = danger (+ strike-through on the row's number). |
| `SegmentedTabs` | track `#EAE6DC` radius 14, 4 dp inset, white thumb with soft shadow sliding (220 ms). Dark variant on teal cards: track `rgba(0,0,0,.18)`. |
| `QtyStepper` | 36–40 dp, teal800 pill, white minus, amber plus, number rolls up/down on change. Big variant in item sheet: 48 dp buttons, 28 sp number. |
| `AddButton` | 40×36 amber gradient, radius 12, plus icon in ink900, glow; morphs into `QtyStepper` when the item is in the cart. |
| `MonogramTile` | 46–48 dp, radius 14–16, two letters from the name (skip leading digits only if no letters), tint picked by a stable hash: teal gradient, amber tint, sand (`#EFECE4→#E1DCCF`), mint (`#DCF1E6→#B8E3CF`). Never random per build. |
| `StockPill` | negative → danger tint "Stock −35"; zero → "Out of stock"; positive → teal tint "120 in stock". |
| `CartBar` | floating 72 dp, tealPanel, radius 24, bottom 20, cart icon tile with amber count badge, units + total, amber "Review" button. Slides up the first time an item is added. |
| `BottomNav` | floating white bar 64 dp, radius 22, 1 px lineSoft border, soft shadow; **4 icons only, no labels, no expanding pill, no ＋ button**. Active = teal700 icon (2 px stroke, faint teal fill) + 5 dp amber dot under it; inactive = ink500 outline. Same width for every item; tap feedback is the ripple + icon swap only. Each item has a tooltip (long-press) and a semantic label. |
| `AppBottomSheet` | radius 28 top, 40×5 grabber, 20 dp side padding, 24–26 dp bottom padding, scrim as above. |
| `SectionHeader` | h3 title + trailing link (13/700 teal, chevron). |
| `EmptyState` | image or clip (IMG/ANIM) 160 dp, title (h3), one-line body (ink500), optional button. |
| `SkeletonList` | light grey/white shimmer blocks matching the real row shapes. |
| `AppSnackbar` | floating ink900 pill, radius 16, icon + text, 16 dp from bottom (above nav/cart bar). |
| `DateRangePill` + `DateRangeSheet` | see §8. |
| Charts | see §7. |

Add a debug-only route "Design gallery" that shows every component in every state.

---

## 5. Navigation

- **Splash → (Login | Device approval) → Home.**
- Bottom nav (icons only): **Home · Customers · History · Insights**. No ＋ button.
- Settings: **gear icon** at the top right of Home (next to the bell). Sign out lives in Settings.
- New order / New bill: the two quick tiles on Home, or tap a customer (the card expands with New order / New bill). Only the modules the company has are shown; with one module, one tile fills the row.
- Catalogue → item sheet → cart review → (order) place order → order placed; (bill) payment sheet → swipe → Bill saved.
- History: segmented Orders | Bills, date filter, tap a row → order detail / bill detail.
- Back behaviour, deep state and module gating stay as today.

---

## 6. Screens

Sizes refer to the mockups (390×844). Every screen uses the ground colour (`#F4F6F5`) and 20 dp gutters unless stated.

1. **Splash** — light background (`#FFFFFF → #F7FCFB → #EAF8F5`), the real logo centred at 176 dp, one line "Orders and billing for your business" (ink500), a 148 dp progress bar (teal → amber) bound to real startup work, status text, version. No rings, no glows. Native splash first (flutter_native_splash: white + logo), then this route. Leaves after ≥ 900 ms and as soon as the session check is done; never waits for a long sync (Home shows a sync banner instead).
2. **Login** — light hero 380 dp (`#E4F7F3 → #F4F6F5`) with the logo (64 dp, top-left) and IMG-02; white card overlapping by 36 dp (radius 28, raised): "Welcome back", "Sign in to start selling", Username, Password (eye toggle), primary "Sign in →". Below: "Show my device ID", "Trouble signing in? Ask your admin." Keyboard: the card scrolls up; the hero shrinks (not covered).
3. **Device approval** (full screen, replaces the dialog) — back, IMG-03 (+ ANIM-09 pulse), "Waiting for approval", explanation, device ID card (mono, copy button), 3-step progress (Share ID → Admin approves → Sign in), primary "Send ID to admin" (share sheet), secondary "I'm approved, try again".
4. **Home dashboard** (new, light) — top bar: logo (48 dp), "Good evening," + rep name, bell (amber dot when there is news) and **settings gear**. teal `TodayCard`: "TODAY'S SALES" + date chip, amount, trend chip vs yesterday, Orders / Bills / Collected. Two `QuickTile`s: New order (teal) and New bill (amber) → customer picker. "This week" card (white, 1 px `#CDEFE8` teal border): 7 rounded columns (teal tints, today amber with value pill) + week total and trend, link to Insights. "Recent activity" (last 5 orders/bills). Bottom nav.
5. **Customers** — company name + h1 "Customers" + count pill; search (name, area, phone) + filter button (sort: name, balance due; area); area chips; customer cards: MonogramTile, name, "area · phone" (hide missing parts, never "N/A"), price-level badge only when not the default, right side "₹2,450 due" (amber700) or "No dues" (teal). Selected card expands with New order / New bill.
6. **Catalogue** (new order / new bill) — back, overline "NEW ORDER"/"NEW BILL", customer name, price-level badge; search; chips All / In stock / In cart (count); item rows (MonogramTile, name up to 2 lines, rate big + "MRP ₹250" + "WS ₹21.00" or "WS —", StockPill, AddButton/QtyStepper). Rows in the cart get `#F4FAF7` bg + teal200 border. Tapping the row opens the item sheet. CartBar at the bottom.
7. **Item sheet** — bottom sheet: tile + name + "MRP · GST · WS"; quantity block with big stepper and stock; Rate (before tax, ₹) / Discount (%) / Free qty; helper "Rate before tax. With 18% GST: ₹100.01 each."; Offer remark; live breakdown card (qty × rate, discount, line total); delete (square, danger) + "Add to cart"/"Update item". Uses the existing money functions only — the design adds no new money logic.
8. **Cart review** — "REVIEW ORDER"/"REVIEW BILL", customer; "2 items · 3 units" + "Add items"; line list (tile, name, "2 × ₹100.01", "15% OFF" chip, line total, chevron to edit); Summary card (Gross, Discount, GST included, dashed rule, Net amount big); soft warning for below-zero stock; bottom bar with primary button: orders "Place order · ₹…", bills "Continue to payment · ₹…". Edit mode shows a banner "Editing order #14" and the button reads "Save changes".
9. **Payment sheet** (bills) — overline with customer, "Payment" + total; three method tiles (Cash, UPI, Credit; selected = tealPanel + amber check); "Amount received now" big field with quick chips (Full ₹…, ₹100, ₹50, Nothing); balance card (Old balance, This bill, Received, New balance in amber700); **SwipeToConfirm "Swipe to save bill"** + lock note "Bills can't be edited after saving" (replaces the "Save bill?" dialog).
10. **Bill saved** — light header (`#E4F7F3 → #F4F6F5`) with ANIM-02 (teal check circle), "Bill saved", "number · amount · method"; receipt preview card (mono, dashed rules, zigzag bottom) overlapping the header; bottom bar: primary "Print bill" with the printer name and paper size as a second line, secondary "Share PDF", "Done". Bill detail (re-opened) = the same receipt card + actions, title "Bill TEST-028/26-27" + status chip.
11. **History** — h1 "History" + search; SegmentedTabs Orders | Bills; DateRangePill; summary card (tealPanel): count + total, stacked payment-mix bar (Cash teal400, UPI teal200, Credit amber400) with legend and amounts (bills) or status mix (orders: Pending/Billed/Cancelled); list grouped by day with day total ("TODAY · FRI 4 DEC ₹8,420"); rows: number, "customer · time", amount, status/payment badge; cancelled rows struck through.
12. **Date filter** — §8.
13. **Insights** — §7. h1 + DateRangePill ("Last 30 days"); KPI tiles (Sales with amber trend on teal, Orders, Avg bill); Sales trend line chart; Monthly column chart; Top items bars. Empty state uses IMG-07.
14. **Settings** — back + h1; profile card (avatar, name, company · username, "Sign out" danger-tint button); PRINTER: dark card with printer tile (IMG-08), name, connection dot + type, "Change", segmented 58 mm/80 mm and Text/Image; "Logo on bills" row with thumbnail + Change; TEST PRINTS grid 3×2 (Width ruler, Text styles, Logo, Cut, Sample bill, Tax invoice); "Advanced" row opening the technical fields (chars per line, printable dots, chunk size, pause, logo command) on their own screen with plain-language help under each.
15. **Other states** — Order saved (ANIM-03 / IMG-09 + "Order #14 placed", View order / New order); empty cart (ANIM-04 / IMG-04); no search results (ANIM-06 / IMG-05); offline/server unreachable full-screen and banner (ANIM-08 / IMG-06, "Try again"); printing in progress overlay (ANIM-05); catalogue syncing banner (ANIM-07, small); empty customers (IMG-11).
16. **Order detail** — header "Order #14" + status chip; customer card (no "N/A" rows); items list as in cart review; totals card; actions Edit (only Pending), Share PDF, Print.

---

## 7. Charts (`fl_chart`, plus two custom widgets)

Common: card = AppCard radius 22, 16 dp padding, title h3 15/800 + subtitle meta; dashed gridlines `lineSoft` (3/4 dash); axis labels 9–10/600 ink400; tooltips = ink900 rounded rect (radius 10) with date (9/600, 70 % white) and value (11/800 white); `RepaintBoundary` around each chart; draw-in 650 ms; implicit animation when the range changes; no chart draws with zero data (show the empty state instead).

- **Mini trend (Home)**: 7 points, curved (smoothness 0.35), teal700 2.5 px line, teal fill gradient, no axes; today's point = white dot with 3 px amber ring, dashed amber drop line, value pill above; a dotted ink400 stub continues to "end of week" only when the week isn't finished.
- **Sales trend (Insights)**: daily series for the range; current period teal700 2.6 px + fill; previous period amber 2 px dashed (4/4) at 85 %; legend chips; touch shows vertical dashed teal line, white dot with teal ring, tooltip; left labels compact (`30k`, `20k`); 4 bottom labels.
- **Monthly sales column chart**: last 6 months, rod width 34, radius 10 (top corners), teal200 for normal months, teal gradient for the previous month, **amber gradient + value bubble for the best month**, current month in teal100 with a "MTD" value label; month labels 10/700, best month label amber700.
- **Top items bars** (custom): 4–5 rows, name + value above a 10 dp track (ground colour); first bar teal gradient, then teal400, 300, 200; widths animate from 0.
- **Payment mix bar** (custom, History summary): stacked 8 dp bar with legend.

Data: add one endpoint, `GET /insights?from=YYYY-MM-DD&to=YYYY-MM-DD` (rep-auth, same visibility as the existing order list — never wider), returning paise integers: totals (orders value, bills value, collected, count of orders and bills, average bill), the same totals for the previous period of equal length, a daily series, the last 6 months, top 5 items by value, payment mix. IST day boundaries. Cancelled orders/bills excluded. Uses stored amounts — no recomputation. Make sure nothing is counted twice (if a bill can be made from an order, count it once). Index for the query; response < 300 ms on the restored data. New endpoint only; existing endpoints unchanged.

---

## 8. Date filter (`DateRangePill` + `DateRangeSheet`)

- **Pill** (headers of History and Insights): 48 dp white card, amber calendar tile, range text "1 Dec – 4 Dec 2026" + preset name below ("This month"), "Change" chip. Insights uses the compact 40 dp version.
- **Sheet**: title "Choose dates" + Reset; preset chips: Today, Yesterday, Last 7 days, This month, Last month, FY 26-27 (Apr–Mar IST, label from the same FY helper the bills use) — selected chip teal800 with amber check; From → To summary boxes (teal50 bg, teal200 border); month header with prev/next (next disabled past the current month), swipe between months; Monday-first grid, 40 dp day cells; range band teal100 with half-band on the start/end cells; start/end = teal700 circles with white numbers; today = 2 px amber ring (white gap); future days disabled (ink400); tapping a preset updates the calendar and vice versa; first tap sets start, second sets end (swap if earlier), a third starts over.
- **Apply** button: "Show 42 bills · 4 days" when a count is cheap to get; otherwise "Apply · 4 days".
- Maximum range 1 year (message if longer). The chosen range is remembered per screen for the session.

---

## 9. Icons — `phosphor_flutter`

Regular weight (1.5–1.8 stroke look) by default, **fill** for the active nav item, 20–24 dp. Never emoji.

| Use | Phosphor icon |
|---|---|
| Home / Customers / History / Insights | `house`, `users`, `receipt`, `chartBar` |
| New (FAB) / add / minus | `plus`, `plus`, `minus` |
| Order / bill | `shoppingCartSimple`, `receipt` |
| Search / filter / calendar | `magnifyingGlass`, `slidersHorizontal`, `calendarBlank` |
| Print / share / copy | `printer`, `shareNetwork`, `copy` |
| Back / next / down / close / check | `caretLeft`, `caretRight`, `caretDown`, `x`, `check` |
| Cash / UPI / Credit | `money`, `qrCode`, `clockCountdown` |
| Bell / user / sign out / lock / eye | `bell`, `user`, `signOut`, `lockSimple`, `eye` / `eyeSlash` |
| Phone / area / device | `phone`, `mapPin`, `deviceMobile` |
| Stock / edit / delete | `package`, `pencilSimple`, `trash` |
| Trend up / down / sync / warning | `trendUp`, `trendDown`, `arrowsClockwise`, `warningCircle` |
| Bluetooth / Wi-Fi / ruler / text / image / cut | `bluetooth`, `wifiHigh`, `ruler`, `textAa`, `image`, `scissors` |

---

## 10. Motion — what is done in code (Flutter)

| Where | Animation |
|---|---|
| App start | native splash → splash route: logo tile scales 0.86→1 with fade (420 ms), amber shine sweeps across the tile (600 ms, once), wordmark fades up 8 dp (staggered 120 ms), progress bar follows real work. Fade-through to the next route (320 ms). |
| Pages | push/pop: shared-axis horizontal (`animations` package); tab switches: fade-through; sheets: emphasized 320 ms with scrim fade. |
| Buttons, tiles, rows | press scale 0.97 (120 ms), light haptic on primary actions. |
| Lists | first 8 rows fade + slide 12 dp, 30 ms stagger, only on first load (not on scroll). Skeleton shimmer while loading. |
| Add to cart | AddButton morphs into QtyStepper (260 ms, easeOutBack); CartBar slides up the first time; cart badge bumps 1→1.25→1; totals count to the new value (300 ms); quantity numbers roll up/down. |
| Hero numbers | count-up on first show (600 ms). |
| Segmented / nav | thumb slides (220 ms); active nav pill grows to show its label (AnimatedSize). |
| Swipe to confirm | thumb follows the finger, haptic at 50 % and on confirm, spring back on release before 85 %. |
| Bill saved / order placed | ANIM-02 / ANIM-03 plays once; receipt card slides up 24 dp with fade (320 ms, 150 ms delay); a few amber sparkles (custom painter, 600 ms). |
| Charts | draw-in 650 ms; range changes animate between values; tooltip scale-in 150 ms. |
| Date sheet | range band animates between cells; month swipe with PageView. |
| Errors | invalid field shakes 3 × 6 dp (300 ms) + error text fades in. |

All of these drop to plain fades when reduce motion is on.

---

## 11. Images — placement plan and generation prompts

Generate with any image model (Grok Imagine works too). Because the brand is **green and orange, use a blue screen, never a green screen** (a green key would eat the teal parts). If your tool can export a transparent PNG directly, use that instead of the blue background.

**Shared style (paste at the start of every prompt):**
> Premium 3D illustration for a high-end business app. Soft studio lighting, smooth glossy ceramic and frosted glass materials, fresh teal (#0BAE98, #0A8371) with warm amber (#FCA309) accents and soft white highlights, subtle warm rim light, minimal and elegant, three-quarter isometric view, crisp clean edges, generous empty space around the subject. No text, no letters, no numbers, no logos, no people, no hands.

**Blue-screen ending (paste at the end of every cut-out prompt):**
> The subject is centred and fills about 60% of the frame. Perfectly flat solid pure blue background (#0047BB), evenly lit, no gradient, no texture, no floor, no shadow on the background, no blue reflections on the subject.

**Avoid (negative prompt, if the tool has one):** text, watermark, logo, letters, numbers, people, hands, purple, neon, cluttered scene, gradient background, floor, drop shadow, blur, low resolution.

| ID | Where it goes | Format / size | Subject prompt (between the shared style and the ending) |
|---|---|---|---|
| IMG-01 (optional) | Behind light headers (Login, Bill saved) at 30–50 % opacity | full-bleed, 4:5, 1440×1800, **no blue screen** | Very light abstract flowing ribbons of pale teal glass and white silk on an off-white background, soft and airy, gentle amber reflections, mostly white so dark text stays readable. (Optional — the light design works without it.) |
| IMG-02 | Login hero | cut-out, 1:1, 1536 | A premium shopping bag in glossy amber-orange ceramic with a teal handle, standing beside a tilted frosted-glass receipt card with blank lines, three plain gold-orange coins floating around them. |
| IMG-03 | Device approval | cut-out, 1:1, 1536 | A sleek deep-teal smartphone standing upright with a softly glowing blank screen, an amber-orange shield with a small white padlock floating in front of its lower right corner, a thin dotted ring orbiting them. |
| IMG-04 | Empty cart (static fallback of ANIM-04) | cut-out, 1:1, 1024 | An empty premium shopping basket in glossy teal ceramic with a small amber-orange tag hanging from the handle, floating slightly. |
| IMG-05 | No search results / empty history | cut-out, 1:1, 1024 | A loosely curled roll of off-white thermal receipt paper with faint blank lines, a magnifying glass with a teal rim and an amber handle resting over it. |
| IMG-06 | Offline / server unreachable | cut-out, 1:1, 1024 | A soft frosted-glass cloud with a teal power plug and an amber socket hanging below it, slightly apart with a small gap between them. |
| IMG-07 | Insights empty state / first day | cut-out, 1:1, 1024 | Four rising frosted-glass columns on a thin off-white base, the tallest in amber-orange glass and the others in teal glass, a small upward arrow in teal ceramic beside them. |
| IMG-08 | Printer card in Settings, printer setup, "no printer" state | cut-out, 1:1, 1024 | A compact modern thermal receipt printer in matte teal with a small amber-orange button, a strip of off-white receipt paper curling out of the top with faint blank lines. |
| IMG-09 | Order placed (static fallback of ANIM-03) | cut-out, 1:1, 1024 | A sealed premium parcel box in off-white card tied with an amber-orange ribbon, a round teal badge with a white check mark on its front. |
| IMG-10 | Bill saved (static fallback of ANIM-02) | cut-out, 1:1, 1024 | An off-white paper receipt standing upright with a zigzag bottom edge and faint blank lines, a round amber-orange badge with a white check mark overlapping its top right corner. |
| IMG-11 | Empty customers list | cut-out, 1:1, 1024 | A small premium corner shop front, teal awning with off-white stripes, amber-orange door, a potted plant beside it. |

Generate 3–4 options per prompt and keep the set that looks like one family (same lighting and angle). Save them with these exact names in `ezbiz/assets_src/images/`: `IMG-01_hero_texture.png`, `IMG-02_login.png`, `IMG-03_device_approval.png`, `IMG-04_empty_cart.png`, `IMG-05_no_results.png`, `IMG-06_offline.png`, `IMG-07_insights_empty.png`, `IMG-08_printer.png`, `IMG-09_order_placed.png`, `IMG-10_bill_saved.png`, `IMG-11_no_customers.png`. Ready-to-paste prompts: `generation_prompts.md`.

**Processing (Claude Code does this, script `tool/assets/process_generated.py`):** key out the blue (sample the colour from a background pixel, not a fixed hex), despill blue from the edges, feather 1 px, trim, pad to a square with 6 % margin, export lossy WebP with alpha at 1×/2×/3× (empty states 160/320/480 px; login hero 280/560/840 px) into `assets/images/` with Flutter's `2.0x/` and `3.0x/` folders. IMG-01 is exported as a plain WebP (1080 px wide, quality 70). Budget: all images together ≤ 1.2 MB.

---

## 12. Animations made with Grok — prompts and pipeline

Rules for every clip (paste at the end of each prompt):
> Camera completely static: no zoom, no pan, no rotation of the camera. The subject stays in the centre and inside the middle 70% of the frame for the whole clip; nothing touches the edges or corners. Perfectly flat solid pure blue background (#0047BB) for the entire clip, no gradient, no floor, no shadows on the background, no particles or sparks near the edges. Smooth, slow, premium motion.

Start each prompt with the shared style from §11 (it keeps the clips in the same family as the images). Use a square frame. For loops add: *"The clip must start and end on exactly the same pose so it loops seamlessly."* For one-shot clips add: *"After the motion, hold perfectly still for the last second."* Where Grok accepts an image, upload the matching IMG still as the first frame so the clip matches the image exactly.

| ID | Where | Type | Motion prompt (between the shared style and the rules) |
|---|---|---|---|
| ANIM-01 (optional) | Splash, on the logo | once, ~2 s | Image-to-video from `logo_on_blue.png` (supplied in this folder: the real logo centred on #0047BB; replace it with a larger logo file if you have one). The logo appears from soft depth with a gentle scale-up, a thin band of warm amber light sweeps across it from left to right, then it settles with a faint glow. Keep the logo's exact shape and colours. *If Grok changes any letter of the logo, don't use the clip — the code animation in §10 is built anyway as the fallback.* |
| ANIM-02 | Bill saved | once, ~2.5 s | An off-white paper receipt slides up out of a slim teal glass slot, its blank lines appearing, then a round amber-orange badge with a white check mark pops onto its top right corner with a small bounce. |
| ANIM-03 | Order placed | once, ~2.5 s | An open off-white parcel box closes its flaps, an amber-orange ribbon ties itself around it, then a round teal badge with a white check mark pops onto the front with a small bounce. |
| ANIM-04 | Empty cart | loop, ~3 s | An empty glossy teal shopping basket floats gently up and down while the small amber tag on its handle sways slowly. |
| ANIM-05 | Printing in progress | loop, ~2.5 s | A compact matte teal thermal printer feeds a strip of off-white receipt paper out of its top; its small amber button glows softly on and off. |
| ANIM-06 | Searching / no results | loop, ~3 s | A magnifying glass with a teal rim and an amber handle glides slowly left and right over a curled off-white receipt roll, its lens glinting. |
| ANIM-07 | Catalogue syncing (small, 48–64 dp) | loop, ~2 s | A thick glossy teal coin with an amber-orange rim spins slowly on its vertical axis while two tiny off-white sparkles twinkle beside it. |
| ANIM-08 | Offline | loop, ~3 s | A frosted-glass cloud bobs gently; below it a teal plug drifts towards an amber socket, almost connects with a tiny spark, then drifts apart again. |
| ANIM-09 | Waiting for device approval | loop, ~2.5 s | A amber-orange shield with a white padlock floats in front of a deep-teal phone; a soft ring of warm light pulses outward from the shield and fades. |

Save each clip as MP4 in `ezbiz/assets_src/anim/` with these exact names: `ANIM-01_splash.mp4`, `ANIM-02_bill_saved.mp4`, `ANIM-03_order_placed.mp4`, `ANIM-04_empty_cart.mp4`, `ANIM-05_printing.mp4`, `ANIM-06_searching.mp4`, `ANIM-07_syncing.mp4`, `ANIM-08_offline.mp4`, `ANIM-09_waiting_approval.mp4`. The still for ANIM-01 is `logo_on_blue.png` (in this folder). Check that your Grok plan allows using generated clips in a commercial app.

**Pipeline (Claude Code, `tool/assets/process_anim.py`, uses ffmpeg):**
1. Read the clip size; sample the key colour from a background pixel in the top-left area (away from the watermark corner).
2. Crop a centred square at ~80 % of the shorter side — this removes the corners, where the Grok watermark sits, so the subject must stay in the middle (the prompts ask for that).
3. `chromakey` with the sampled colour (similarity ~0.16, blend ~0.06), `despill=type=blue`, `scale=480:-1:flags=lanczos`, `fps=24`, `format=yuva420p`.
4. Loops: find the best loop point (frame most similar to frame 0 after ≥ 1.5 s) and cut there. One-shots: keep to the end of the motion + 0.5 s hold.
5. Encode animated WebP with alpha (`-c:v libwebp_anim -q:v 70`, `-loop 0` for loops, `-loop 1` for one-shots) to `assets/anim/<name>.webp`, plus a poster PNG (first frame for loops, last frame for one-shots) for reduce motion.
6. Budget: ≤ 400 KB per clip at 480 px (ANIM-07 at 192 px ≤ 120 KB); the script fails loudly when over.

Example for one clip:
```
ffmpeg -i assets_src/anim/ANIM-02_bill_saved.mp4 -vf "crop=ih*0.8:ih*0.8:(iw-ih*0.8)/2:ih*0.1,chromakey=0x0047BB:0.16:0.06,despill=type=blue:mix=0.6,scale=480:-1:flags=lanczos,fps=24,format=yuva420p" -c:v libwebp_anim -q:v 70 -loop 1 -an assets/anim/bill_saved.webp
```

In Flutter: `Image.asset('assets/anim/bill_saved.webp', gaplessPlayback: true)`; show the poster when reduce motion is on; never play clips inside list rows; pause looping clips when off screen.

---

## 13. Performance and accessibility rules

- The catalogue has 2,000+ rows: `ListView.builder`, rows without shadows (border only), no `BackdropFilter`/blur in lists, const widgets, precomputed monogram tints, `RepaintBoundary` on charts and the cart bar. Scrolling must not get slower as the list fills (the E2E timing check stays).
- Keep the APK growth under ~3 MB (fonts + images + clips). Consider shipping per-ABI APKs (`--split-per-abi`, arm64 for most reps) — the current universal APK is 68.8 MB.
- Contrast: body text ≥ 4.5:1, large text ≥ 3:1 (all tokens above pass on their intended backgrounds). Every icon-only button has a tooltip/semantic label. Text scales to 130 % without clipping (test at 1.3).
- Small screens: test 360×640 dp with 260/328/400 dp keyboards (existing tests) — the collapsed customer bar rule stays.

---

## 14. Must not change

- Money logic (`money.dart`, cart formulas, rounding, two-decimal printed rates), request/response handling, API calls, module gating, `device_id_v1`, app id, signing, printing byte output (ESC/POS) and receipt layout.
- The E2E suite stays green: add stable `Key`s to the new widgets the tests use, update finders for renamed labels ("Generate Bill" → "Review"/"Place order", the bill save dialog → swipe), and never weaken an assertion.

---

## 15. Keeping the old UI (so the owner can ask for it back)

1. **Before the first redesign commit**, on the current `main` (the tested 1.2.0 code): create tag `ui-legacy-v1.2.0` and branch `ui/legacy`. Never commit redesign work to them.
2. All redesign work happens on `feat/redesign`, and those commits change **UI only**. Any bug fix goes to `main` first and is then merged into `feat/redesign`, so undoing the redesign never undoes a fix. Money code, API code and printing code are not touched by the redesign.
3. When the redesign is approved, merge it into `main` with **one merge commit** (`git merge --no-ff feat/redesign`) and write its hash in `ezbiz/docs/redesign/ROLLBACK_UI.md`.
4. To bring the old UI back later while keeping every newer fix: on `main`, `git revert -m 1 <merge-hash>`, run the tests and E2E, build the APK. To bring the redesign back again: revert that revert commit.
5. `ui/legacy` stays as the frozen reference of the old UI; a fix that an old-UI build needs can be cherry-picked onto it.
6. The backend `/insights` endpoint is new and additive, so it stays harmlessly in place if the old UI returns.
