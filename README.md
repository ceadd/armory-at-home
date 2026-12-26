<p align="center">
  <img src="docs/icon.png" width="128" alt="Armory At Home icon">
</p>

<h1 align="center">Armory At Home</h1>

<p align="center">
  Keep records of your firearms and ammunition, and what they cost.<br>
  A native Mac app for Apple silicon. Your data never leaves your Mac.
</p>

<p align="center">
  <a href="https://github.com/ceadd/armory-at-home/releases/latest"><b>⬇︎ Download for Mac</b></a>
  &nbsp;·&nbsp; Apple silicon · macOS 15+
  &nbsp;·&nbsp; Made by CEADD
  &nbsp;·&nbsp; <a href="#-support-armory-at-home">☕ Donate</a>
</p>

## ☕ Support Armory At Home

> **Armory At Home is free, with no ads, no tracking, and no subscription. It's built and maintained by one person in their spare time.**
>
> If it's helped you finally get your collection, ammo and gear out of a spreadsheet, consider sending a few bucks in Bitcoin. Every donation, however small, keeps updates coming: new fixes, features people ask for, and an Apple developer membership so macOS stops warning on first launch.
>
> **Bitcoin:** `bc1qcz9j8l67glnq72xmxn82gctz2pc2wapq05cnyw`
>
> <details><summary>Show QR code</summary><br><img src="docs/images/bitcoin-qr.png" width="200" alt="Bitcoin QR code for bc1qcz9j8l67glnq72xmxn82gctz2pc2wapq05cnyw"></details>
>
> Not into crypto? A ⭐ on this repo helps more people find it, and that's free.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/overview-dark.png">
  <img src="docs/screenshots/overview-light.png" alt="The Overview: collection value, rounds on hand, ammo by caliber and what needs attention">
</picture>

## Why

Spreadsheets for a collection start out fine and slowly fall behind: totals have to be kept by hand, tax and cost per round get worked out in side tables, and a missing value quietly throws everything off. Armory At Home keeps the records for you. Log a purchase or a range trip in a few seconds and the totals, stock levels and costs update themselves.

## Features

| | |
|---|---|
| <img src="docs/screenshots/firearm-light.png" alt="A firearm's details"> | <img src="docs/screenshots/ammo-light.png" alt="Ammunition grouped by caliber"> |
| **Firearms** — serial numbers (hidden until you click), year made, classification, what you paid vs. what it's worth, photos you can drag into order and open full size, receipts, magazines, round count. | **Ammunition** — every purchase tracked on its own, grouped by caliber, with exact cost per round and a stock target for each caliber. |
| <img src="docs/screenshots/purchaseSheet-light.png" alt="Logging a purchase with taxes worked out"> | <img src="docs/screenshots/rangeTripSheet-dark.png" alt="Logging a range trip"> |
| **Purchases** — GST, PST, HST and QST worked out for you, plus US-dollar purchases converted to your currency. See how a price compares to what you usually pay. | **Range trips** — pick the exact ammo you shot (the Russian surplus one day, the Chinese surplus the next) and that box goes down, so the cost of every trip is exact. |
| <img src="docs/screenshots/gear-light.png" alt="Gear grouped by category"> | |
| **Gear** — scopes, red dots, magazines, grips, stocks and more, with what you paid, what it's worth, and which firearm it's on. Track every magazine per firearm, its capacity and price each, including the ones that came in the box. | |

Also included:

- **Overview** with total value (guns, ammo and gear together), gun collection value, gear value, ammo value, rounds on hand and a *Needs attention* list (low stock, missing receipts, values that are out of date).
- **Purchases** history of everything you've bought, with totals by year and kind.
- **Wishlist** to plan what to buy next with after-tax totals. Mark an item as bought and it becomes a purchase.
- **Calibers** with their own stock targets, colours and history.
- **Ammo already partly used?** When you log an older box, enter how many rounds are left; cost per round still counts everything you paid for.
- **Light and dark mode**, keyboard shortcuts and VoiceOver support.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/purchases-dark.png">
  <img src="docs/screenshots/purchases-light.png" alt="Purchases history with totals">
</picture>

## Privacy

Everything is stored on your Mac. There is no account and no tracking. The only time the app goes online is a once-a-day check for a new version on GitHub, which you can turn off in **Settings › Updates**. Nothing about you or your library is sent.

## Backups

If you have a lot of records, keep a backup.

- **File › Back Up…** saves your whole library, photos and receipts included, as one `.armorybackup` file.
- **File › Restore from Backup…** shows what's in a backup before replacing anything, and saves a copy of your current data first.
- Backup files are **not encrypted** and include serial numbers, so store them somewhere private.
- **Settings › Backups** can back up automatically every day or week into a folder you choose (an external drive or a synced folder is a good idea). The last 10 backups are kept.

## Install

1. Download `ArmoryAtHome-<version>.dmg` from the [latest release](https://github.com/ceadd/armory-at-home/releases/latest).
2. Open it and drag **Armory At Home** into **Applications**.
3. **First launch only:** macOS will say the app is from an unidentified developer, because it isn't signed with a paid Apple developer certificate. Do **one** of these, once:
   - **Approve it in Settings:** try to open the app, then go to **System Settings › Privacy & Security**, scroll down and click **Open Anyway**.
   - **Or run this in Terminal**, which removes the download warning flag:

     ```bash
     xattr -cr "/Applications/Armory At Home.app"
     ```

After that it opens normally.

**Updates:** the app checks GitHub once a day (you can turn this off in Settings › Updates). When a new version is out, click **Install and Relaunch**. It downloads the update, checks it's genuine, replaces itself, clears the warning flag, and reopens. Your library is kept. If you have 1.0.6 or earlier, install 1.0.7 by hand once (drag it into Applications). From then on, updates install themselves.

**Requirements:** macOS 15 Sequoia or later on a Mac with Apple silicon.

## Build from source

You need Xcode 16 or later.

```bash
git clone https://github.com/ceadd/armory-at-home.git
cd armory-at-home
open ArmoryAtHome.xcodeproj
```

Run the tests for the app's core logic:

```bash
swift test --package-path Packages/ArmoryKit
```

The Xcode project is generated from `project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen). Install it with `brew install xcodegen` and run `xcodegen generate` only if you change `project.yml` or add files.

Run the app with sample data (nothing is saved, and your own library isn't touched): set the scheme's Run build configuration to **Debug Demo**. `scripts/screenshots.sh` regenerates the screenshots above from that sample data.

## License

[MIT](LICENSE)

---

<p align="center">Made by CEADD</p>
