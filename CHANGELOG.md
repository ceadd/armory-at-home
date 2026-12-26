# Changelog

## 1.0.13

- **Fix: a restore no longer freezes the app.** A "Restoring your library…" screen shows while the slow work happens in the background.
- **Fix: a possible crash after a restore,** if a screen was still showing a record that had just been replaced.
- **Fix: on macOS 27, backups notice a missing photo or document again.** They had started saving a few bytes of junk in its place and calling the backup complete.
- **Fix: Settings no longer puts an old tax rate back** after a restore or Restore Defaults.
- Restoring waits until open forms are finished, instead of closing them and losing what you typed.
- The app now writes log messages around saving, deleting, backups, restores and updates, to help find problems. They never include names, serial numbers or file names.

## 1.0.12

- **Fix: backing up over an existing file is safe on a nearly full drive.** The old backup stays until the new one is complete.
- **Fix: restoring twice in a row keeps every safety copy.** The second used to replace the first.
- **Fix: a purchase keeps the tax it was charged,** even after its tax preset is edited or deleted.
- **Fix: correcting an ammo purchase's price or quantity updates the cost of past range trips** that used it. If you corrected one before this version, open it and press Save to update its trips.
- **Fix: range trips can be edited after the ammo they used was deleted.** The recorded ammo and cost are kept.
- **Fix: deleting a photo or document during a backup could crash the app.** So could typing an extremely long price.
- **Fix: "Start a New Library" keeps the old library's photos and documents with it,** and if switching to an older copy fails, your current library is put back.
- Backups tell you if a photo or document's file is missing, and older backups are then kept.
- Problems with automatic backups now show on the Overview.
- ⌘N and the other "new" shortcuts no longer replace a form you're filling in.
- Wishlist links work without typing https://.

## 1.0.11

- **Cost per round now shows a tenth of a cent** ($0.138 instead of $0.14) everywhere, so rounds × price lines up with the totals. The totals were always worked out from the exact price and haven't changed.
- Ammo list prices have a little more room, and caliber headings no longer cut off in a narrow window.

## 1.0.10

- **Fix: wishlist prices with tax included.** Ticking "The price I typed already includes tax" on a wishlist item, or saving a purchase to the wishlist that way, added the tax a second time. The before-tax price is now worked out first.
- **Fix: a possible crash deleting a custom tax preset** (or restoring a backup with Settings open).
- **Fix: range trips never half-save.** If saving a trip fails partway, every change is undone. A failed delete now tells you instead of failing silently.
- The caliber delete dialogs close properly, and a caliber's purchase list no longer says ammo is used oldest first (you pick the ammo on each trip).

## 1.0.9

- **Fix: crash on huge numbers.** Typing a very large count (boxes, rounds, quantity) could crash the app. Counts now top out at 10,000,000.
- **Fix: magazines "came with the firearm".** Turning it on and then changing the category away from Magazines hid the price and saved the item with no cost.
- **Fix: "Use the Newer Copy" now restarts the app.** The restart is handled by macOS, the same way updates are.
- **Fix: a failed purchase edit no longer leaves half-saved changes.**
- Editing gear or a range trip linked to a sold firearm still shows that firearm.
- The column divider uses the standard resize pointer, which can't get stuck.
- Big photos load faster, and old update and restart files are cleaned up.
- Two backups can no longer run at the same time.

## 1.0.8

- **Reorder photos by dragging.** The first photo is the cover. There's also a Make Cover button, and Move Left / Move Right in the right-click menu.
- **Remove photos** with the ✕ on each one or the Remove Photo button (it asks first). Receipts and documents have a delete button too.
- **Wishlist** items have visible edit and delete buttons.
- **Column dividers stay where you put them.** They have sensible limits and no longer jump back.
- **Fix: small windows.** The Overview no longer spills off the window, firearm pages rearrange to fit, and ammo names are no longer cut short.

## 1.0.7

- **Fix: Install and Relaunch now actually installs.** It used to stop at "Installing and relaunching…" because macOS stopped the installer when the app quit. The installer now runs on its own and the app closes its windows before quitting.
- If you're on 1.0.4 to 1.0.6, install 1.0.7 by hand once (drag it into Applications). Updates install themselves after that.

## 1.0.6

- **Safeguard after updating:** if an older copy of Armory At Home is used after your library moved (in 1.0.4), its changes, like new photos, used to be left behind. The app now notices and offers to switch to that newer copy. Your current library is kept in a "Set aside" folder, never deleted.

## 1.0.5

- **Edit what you paid** for a firearm right from its Cost & value card (Edit Price Paid…). Price fields now have "The price I typed already includes tax": type exactly what you paid and the tax is worked out backwards, to the cent.
- The firearm form shows Purchase and Value near the top, so the price is easy to find.
- **Magazines**: record magazines per firearm, how many, their capacity, and the price per magazine. Mark the ones that came with the firearm (no extra cost). Each firearm has a Magazines card.
- **Year made** field for firearms.
- The **serial number is fully hidden** until you click the eye.
- **Receipts** have a drop zone like photos, and **clicking a photo opens it full size** (zoom, arrow keys between photos).
- Fix: photos and receipts added in older versions now show their size and thumbnails.

## 1.0.4

- **Updates install themselves.** Click Install and Relaunch: the app downloads the update, checks it, replaces itself, clears the macOS download warning (`xattr -cr`), and reopens.
- The app no longer runs in the App Sandbox (needed to replace itself). Your library and settings are copied to `~/Library/Application Support/Armory At Home` the first time 1.0.4 opens. The old copy is left where it was.
- Note: going from 1.0.3 to 1.0.4 is the last update you install by hand.

## 1.0.3

- **Correct what's left in a box** from the purchase form or Adjust Count: choose "Used some" or "Miscounted". Cost per round never changes. It's always what you paid ÷ what you bought. (Fixes Adjust Count changing the cost per round when the count went above the quantity bought.)
- **Stability:**
  - If the library can't be opened, the app shows a recovery screen instead of quitting.
  - Save problems are reported instead of being silently ignored.
  - Restoring a backup closes open screens first.
  - A range trip that fails to save leaves nothing half-done.
- **Fixes:**
  - Calibers used by range trips can't be deleted.
  - A deleted default tax no longer sticks to new purchases.
  - Duplicate tax labels display correctly.
  - Old safety backups and temporary preview files are cleaned up.
  - Cheap ammo shows cost per round to a tenth of a cent.

## 1.0.2

- **Gear** has its own section in the sidebar: scopes, red dots, magazines, grips, stocks and more, with paid and estimated value. Each firearm shows the gear on it.
- **Overview** now shows Total value (guns, ammo and gear), Gun collection value, Gear value, Ammo value and Rounds on hand.
- **Range trips**: pick exactly which ammo you shot on each row. The app no longer assumes the oldest box.
- **Ammo types**: added Lead, Copper plated and Polymer tip. New purchases start with the type and bullet weight you used last for that caliber.

## 1.0.1

- When logging ammo, you can now say some of it was already used before you started tracking. Enter how many rounds are left; cost per round still counts everything you paid for.

## 1.0.0

First release.

- Overview with collection value, rounds on hand, ammo value, stock by caliber and a Needs attention list.
- Firearms with serial numbers, classification, cost and estimated value, photos, receipts and round counts.
- Ammunition tracked per purchase with exact cost per round, grouped by caliber with stock targets.
- Purchase entry that works out GST, PST, HST and QST and converts US-dollar prices.
- Range trips that take rounds from the oldest boxes first and record the cost of each trip.
- Purchases history with totals by year and kind.
- Wishlist with after-tax totals.
- Backup and restore to a single file, plus optional automatic backups.
- Update check against GitHub releases.
