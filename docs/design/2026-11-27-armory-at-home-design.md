# Armory At Home — Design

Date: 2026-11-27
Status: Waiting for approval

## 1. What this is and why

Armory At Home is a native Mac app (Apple silicon) for keeping records of the firearms and ammunition a person owns, and what they cost. It replaces a hand-built Numbers spreadsheet that drifted out of date: updating it was tedious, totals had to be maintained by hand, cost-per-round and tax had to be worked out in side "calculator" tables, and missing values (e.g. $0 estimates) quietly distorted the totals.

The app has to do two things well:

1. **A great overview**: what you own, what it is worth, what you paid, how much ammo you have of each caliber, and what needs attention.
2. **Comfortable to keep current**: logging a purchase or a range trip takes seconds, and everything else (stock, cost per round, totals) updates itself.

It is meant to be shared publicly on GitHub for other owners to use. Users start with an empty library; nothing from the original spreadsheet is pre-loaded.

## 2. Goals, non-goals, anti-goals

**Goals**
- Native macOS look and feel following the chosen mockup, "Concept A · Native Mac": light/dark, sidebar + list + detail.
- Firearm records with serial numbers, classification, purchase cost, estimated value, photos and receipts.
- Ammunition tracked per purchase ("lot") so cost per round stays exact, grouped by caliber, with a stock target per caliber.
- Purchase entry that does the tax and currency maths (GST/PST/HST/QST, USD → home currency).
- Range trips that subtract the rounds used from stock automatically.
- A wishlist that replaces the spreadsheet's "Purchase Planner".
- All data lives on the Mac. Backup and restore to a single file.
- An in-app update check linked to the project's GitHub releases.
- Published on GitHub with a README that has good screenshots.
- An About window that says "Made by CEADD".

**Non-goals (v1)**
- iCloud sync or an iPhone/iPad app. (The data model should not rule this out later; see §6.)
- Importing from CSV/Numbers/Excel (users start fresh).
- App lock with Touch ID / password.
- Market-price lookups, exchange-rate downloads, or any other network use besides the update check.
- Reloading/handloading tracking, maintenance schedules, multi-user.

**Anti-goals (would make it a failure even if it "works")**
- A spreadsheet in disguise: dense grids as the primary UI, manual totals.
- Totals that silently lie (e.g. a firearm with no estimate counting as $0 value).
- Losing someone's data: a restore that wipes data without a safety copy, or a backup that can't be restored by a later version.
- Any data leaving the Mac without the user's action.

## 3. Constraints

- macOS, Apple silicon only (arm64). Minimum macOS 15 Sequoia; built with the current Xcode (27.2) / SDK.
- Swift + SwiftUI, SwiftData for storage, Swift Charts where charts are needed. No third-party dependencies.
- No Apple Developer ID: the app ships ad-hoc signed and unnotarized (§8).
- GitHub account `ceadd` is logged in via `gh`; the repo will be created under it.
- Commits are authored by the developer only.

## 4. Approaches considered

| Approach | Trade-off | Verdict |
|---|---|---|
| **SwiftUI + SwiftData** (chosen) | Native look for free (sidebar, toolbar, sheets, dark mode, keyboard), least code, SwiftData can later add CloudKit sync. Some SwiftData rough edges on complex queries. | **Chosen** — matches the mockup's three-column layout directly. |
| AppKit + Core Data | Maximum control, mature. Much more code for the same result. | Rejected: cost without benefit for this app. |
| Mac Catalyst / web (Electron, Tauri) | Cross-platform. Doesn't feel like a Mac app, which is the core requirement. | Rejected. |

Design direction: three mockups were shown (A · Native Mac, B · Ledger, C · Vault). **A was chosen.**

## 5. The app

### 5.1 Window layout
`NavigationSplitView` with three columns, as in mockup A:

- **Sidebar** — Library: Overview, Firearms, Ammunition, Purchases, Range Trips, Wishlist. Below it, **Calibers**: one row per caliber with its colour dot and round count (count turns orange when below target). Settings is reached through the standard app menu (⌘,).
- **Content list** — the list for the selected section (hidden for Overview, which uses the full width).
- **Detail** — the selected item.

Toolbar: search (searches makes, models, serials, products, notes), a **Log Range Trip** button, and an **Add** menu (Firearm, Ammo Purchase, Gear Purchase, Range Trip, Wishlist Item). Keyboard shortcuts: ⌘N add (context-sensitive), ⌘⇧R log range trip, ⌘F search, ⌘⌫ delete (with confirmation).

### 5.2 Overview
Top row of four cards: **Collection value** (with paid total and difference), **Firearms** (count, split by classification), **Rounds on hand** (and number of calibers), **Ammo value** (and average cost per round).

Below, left: **Ammunition by caliber** — per caliber: name, which firearms use it, a bar of on-hand vs. target, status (Stocked / OK / Low), rounds, average cost per round, value. Right: **Needs attention** (caliber below target; firearm with no estimated value; value not updated in 12 months; firearm with no receipt attached) and **Recent activity** (last purchases, trips, additions). Each item is clickable and navigates to the thing.

Empty state (new user): a friendly welcome with three big buttons — Add a Firearm, Log Ammo, Set Up Calibers — and a line about Backup.

### 5.3 Firearms
List rows: thumbnail (first photo or a generic glyph), name, caliber · action, estimated value. Sort by name / value / date acquired; smart filters in the sidebar list header: Restricted, Missing receipt, Value is stale.

Detail (mockup A screen 2): photo area (drop images in, multiple photos, first is the cover), name, chips for caliber / action / classification, acquired date and source. Cards:
- **Details**: serial number (masked `•••• 4821` until revealed with the eye button; copy button), make, model, type, action, barrel length, classification, condition, storage location, notes.
- **Cost & value**: paid (total incl. tax, with breakdown on hover/expand), estimated value, "updated N weeks ago", **Update value** button.
- **Ammo that fits**: rounds on hand for the firearm's caliber(s), bar vs. target, average cost per round, link to that caliber.
- **Round count**: rounds fired (sum of range-trip entries), last trip, ammo cost of shooting it.
- **Receipts & documents**: attached PDFs/images, drag-in to add, Quick Look on click.

Status: Owned / Sold. Selling records date and price; sold firearms leave the totals and appear under a "Sold" filter.

### 5.4 Ammunition
List grouped by caliber (section headers show rounds, value, average cost per round, and a "Below target" badge). Rows are lots: product, date bought, quantity bought, remaining, total paid (tax in), cost per round, remaining value. Lots with 0 remaining are hidden by default (toggle to show).

Lot detail: product, caliber, bullet weight, type (FMJ, SP, HP, slug, buckshot, birdshot, other), quantity (entered as boxes × rounds per box or a plain number), remaining, cost breakdown (shelf price, each tax line, total, currency/exchange rate if not home currency), cost per round, store, date, receipt, notes. Actions: **Buy Again** (pre-fills a new purchase), **Adjust Count** (manual correction with a reason, recorded as activity).

Caliber detail (from the sidebar): all lots of that caliber, firearms that use it, the stock **target** (editable), colour.

### 5.5 Purchases
One chronological list of everything bought: firearm acquisitions, ammo lots and gear (scopes, cases, mags, etc.). Filter by kind and year; totals for the filter shown in the header (spent, of which tax). This is the cost-tracking view.

**Log a purchase** sheet (from mockup B's purchase sheet, restyled to A): tabs Ammunition / Firearm / Gear. Fields adapt to the tab. Price entry: shelf price, currency (home or USD, with an exchange rate defaulting from Settings and editable per purchase), tax preset (defaults from Settings). A live summary panel shows subtotal, each tax line, total, and for ammo: cost per round, comparison to the caliber's average, and the caliber's stock after this purchase vs. target. Receipt can be dropped in. Gear can optionally be linked to a firearm.

### 5.6 Range Trips
List of trips (date, location, rounds fired, ammo cost). **Log Range Trip** sheet: date, location (remembers previous locations), then one row per firearm shot with a rounds stepper (± box size, typeable). For each row the app shows rounds left after and the cost; a warning appears if a caliber will drop below target, with "Add to Wishlist".

Each row says **which ammo purchase was used** (picked from the boxes logged for that caliber; chosen automatically only when there is just one). The trip stores exactly which lots were drawn from, so editing or deleting a trip puts the rounds back into the same lots. A trip can't use more rounds than are on hand (stepper caps; message explains).

### 5.7 Wishlist
Items with name, kind (ammo/firearm/gear), price, currency, tax preset, quantity, optional link and notes. Shows after-tax total per item and a grand total (replaces the Purchase Planner). **Mark as Bought** opens the Log a Purchase sheet pre-filled and removes the wishlist item on save.

### 5.8 Settings
- **General**: home currency (defaults from the Mac's region), default USD exchange rate, default tax preset.
- **Taxes**: editable tax presets. Built in: Canadian provinces/territories (GST, PST, RST, QST, HST combinations), "No tax", and a custom-rate option for anywhere else. Rates must be verified at build time (e.g. Nova Scotia HST changed to 14% in 2025).
- **Backups**: automatic backups on/off, frequency (daily/weekly), folder, how many to keep; "Back Up Now"; last backup time.
- **Updates**: automatically check for updates (on by default); "Check Now".

### 5.9 About
Standard About window: app icon, "Armory At Home", version and build, **"Made by CEADD"**, link to the GitHub repository.

## 6. Data model (SwiftData)

All models are written to stay CloudKit-compatible later (optional or defaulted properties, no unique constraints, optional relationships with inverses) so iCloud sync can be added without a migration rewrite.

- **Caliber**: name, colourIndex, targetRounds, createdAt. ↔ firearms (many-to-many), ↔ lots.
- **Firearm**: make, model, nickname?, type (rifle/shotgun/handgun/other), action (bolt/semi-auto/pump/lever/break/revolver/single-shot/other), calibers, serialNumber, classification (non-restricted/restricted/prohibited/not applicable), barrelLength?, condition, storageLocation, acquiredDate, acquiredFrom, cost (embedded Money breakdown), estimatedValue?, valueUpdatedAt?, status (owned/sold), soldDate?, soldPrice?, notes, photos, documents.
- **AmmoLot**: caliber, product, bulletWeight?, ammoType, quantityPurchased, quantityRemaining, purchaseDate, store, cost (Money breakdown), notes, receipt. Derived: costPerRound = total / quantityPurchased; remainingValue = remaining × costPerRound.
- **GearItem**: name, category, firearm?, purchaseDate, store, cost, notes, receipt.
- **RangeTrip**: date, location, notes, entries.
- **RangeTripEntry**: firearm, caliber, rounds, draws.
- **LotDraw**: lot, rounds, costPerRoundAtTime. (Lets trips be edited/deleted and restore exact counts.)
- **StockAdjustment**: lot, delta, reason, date.
- **WishlistItem**: name, kind, price, currency, taxPreset, quantity, url?, notes.
- **TaxPreset**: name, components [(label, rate)], isBuiltIn, sortOrder.
- **Attachment**: kind (photo/document), filename, data (`@Attribute(.externalStorage)`), addedAt.
- **Money breakdown** (Codable struct): shelfPrice, currency, exchangeRate, taxLines [(label, rate, amount)], total (in home currency). Stored at purchase time so later setting changes never rewrite history.

Money is `Decimal`, rounded to cents per tax line (half-up), matching receipts.

## 7. Backup and restore

- **File → Back Up…** writes one `.armorybackup` file: a compressed archive (Apple Archive, LZFSE; built into macOS, no extra dependency) containing `manifest.json` (format version, app version, created date, record counts), `data.json` (all records, IDs preserved), and `attachments/` (original files).
- **File → Restore from Backup…**: reads the manifest, shows a summary (date, app version, counts), warns that it replaces everything, then **automatically saves a safety backup of the current data first**, then replaces. Restore runs in a transaction; on any failure the current data is kept untouched.
- Format is versioned; newer app versions must read every older format. Restoring a backup from a newer app version shows a clear "update the app first" message.
- **Automatic backups** (Settings): daily or weekly while the app is open, into a folder the user picks when turning the feature on (the sandbox requires an explicit choice), keeping the last N (default 10).
- Backups are not encrypted in v1; the docs say to store them somewhere private. (Builder's call: noted as a later option.)

## 8. Updates and releases

The app checks `https://api.github.com/repos/ceadd/armory-at-home/releases/latest` on launch (at most once a day, can be turned off) and from **Armory At Home → Check for Updates…**. Version compare is semantic (`MAJOR.MINOR.PATCH`). If newer, a sheet shows the version and the release notes.

**Decided — no Apple Developer ID for now.** Built-in checker, no third-party dependency: the sheet's **Download** button fetches the release DMG to Downloads and opens it; the user drags the new version into Applications (the sheet says so). The app is ad-hoc signed, so first launch shows macOS's "unidentified developer" prompt; the README explains how to open it. Switching to a Developer ID + Sparkle later is possible without changing the data.

**Releases**: a `scripts/release.sh` builds a Release archive, packages `ArmoryAtHome-<version>.dmg`, and creates the GitHub release with `gh release create` (notes from `CHANGELOG.md`). A GitHub Actions workflow builds and runs tests on every push/PR (no secrets needed).

## 9. GitHub repository and README

- Public repo `ceadd/armory-at-home`, MIT license (copyright CEADD).
- README: what it is, a hero screenshot, a screenshot gallery (Overview, Firearm detail, Ammunition, Log a Purchase, Range Trip, light and dark), features, download/install (incl. Gatekeeper note if unsigned), privacy ("your data never leaves your Mac"), backup instructions, building from source, license. Footer: "Made by CEADD".
- **Screenshots** are taken from the real app running with a built-in **demo library** loaded only when launched with `-demo` (in-memory store, made-up data, never touches the user's real library). Saved to `docs/screenshots/` at 2× resolution, consistent window size.
- Commits authored as the developer only.

## 10. Quality

- Unit tests: money/tax rounding, cost per round, FIFO draws and trip edit/delete restoring counts, overview totals (incl. no-estimate fallback), backup round-trip (export → restore → identical), backup version handling, version comparison.
- Overview totals: a firearm with no estimated value counts at its paid price and is flagged in Needs attention (never as $0).
- Accessibility: VoiceOver labels on all icon buttons and charts, full keyboard navigation, Dynamic Type-friendly layouts, colour never the only signal (status text alongside bars).

## 11. Calls made during design (check these)

- Minimum macOS 15, Apple silicon only. App Sandbox was on until 1.0.3 and removed in 1.0.4 so updates can install themselves.
- Bundle ID `com.ceadd.ArmoryAtHome`; first public version `1.0.0`.
- Range trips name the exact ammo used (changed in 1.0.2 from oldest-first, at the owner's request).
- A firearm without an estimate counts at its paid price in totals and is flagged.
- Gear purchases are included so the Purchases view shows total spending.
- Sold status kept (instead of deleting) so history and totals stay honest.
- Backups unencrypted in v1; automatic backups only run while the app is open.
- Demo library for screenshots is only reachable with the `-demo` launch argument.

## 12. Left to the builder

App icon design (simple, original, no weapon imagery beyond a generic mark); exact colours per caliber; sample data for the demo library; layout details not shown in the mockups; empty states; error message wording.

## 13. Changes after 1.0.0

- **1.0.1** — New ammo purchases can record rounds already used before tracking; cost per round still divides by everything bought.
- **1.0.2** — Gear is its own sidebar section (scopes, red dots, magazines, grips, stocks…) with paid and estimated value, and a "Gear on this firearm" card. The Overview shows Total value (guns + ammo + gear), Gun collection value, Gear value, Ammo value and Rounds on hand. Range trips pick the exact ammo used per row. Ammo types add Lead, Copper plated and Polymer tip.
- **1.0.3** — Correcting rounds left never changes cost per round; stability fixes (recovery screen, reported save errors, safe restore).
- **1.0.4** — In-place updates (download, verify bundle ID/version/signature, swap, `xattr -cr`, relaunch). App Sandbox removed so the app can replace itself; library and settings copied once from the old container to `~/Library/Application Support/Armory At Home`.
