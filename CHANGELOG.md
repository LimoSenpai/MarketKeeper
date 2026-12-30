# Changelog

Changes since the last release go under Unreleased and become the release notes.

## Unreleased

## 1.1.1 (2026-12-30)

- Price tracking: follow the price of items you choose, with a price history. Add one with "Track price" on its Auction House page, or drag it onto the new Tracked tab. The list is shared by all your characters; history is kept per realm.
- Price alerts: set "Alert below" on a tracked item to get a chat message and a sound when it is cheaper. You can turn alerts off in the options.
- "Check prices" looks up your tracked items at the Auction House.
- "Make shopping list" puts your tracked items in an Auctionator list called "MarketKeeper" (needs Auctionator).
- The docked view at the Auction House has the Tracked tab too.
- Optional: also track your starred favorites.
- With LimoUI installed, MarketKeeper's settings are a page in the LimoUI window.
- MarketKeeper now shows in data broker bars, such as EllesmereUI DataBars.
- MarketKeeper remembers the lowest price of items you see at the Auction House, so other addons can use it.
- LimoUI is a separate addon. It's on Wago first, and the CurseForge version will follow later when the review process is done.

## 1.0.0 (2026-12-27)

- Stars are set only once the game has loaded the item, so syncing no longer depends on the window having been open.
- A "What's new" window shows the notes after an update. Open it again from the options.
- Switches have a dark knob on very light class colors, such as Priest, so it stays visible.
- Without EllesmereUI, the open tab stays lit with white text instead of getting an underline.
- New window: search, an item's details at the side, and a **Removed** tab to put favorites back.
- Each favorite has a switch per character at the side, so only the characters that need it get the star.
- New tab at the edge of the Auction House that opens your shared favorites docked beside it. It pushes the tabs of other addons out instead of covering them, and only one panel is open at a time, as with Profession Shopping List.
- New minimap button. Click it for the window, right-click it for the options, drag it to move it.
- New options window: turn the buttons on or off, match EllesmereUI, or remove all shared favorites.
- The window looks right with and without EllesmereUI, uses your class color, and closes with Escape.
- Warband Auction Favorites is now **MarketKeeper**. Open it with `/marketkeeper`; `/waf` still works.
- WoW names saved settings after the addon folder. To keep your settings, close WoW and copy `WarbandAuctionFavorites.lua` to `MarketKeeper.lua` in `WTF\Account\<account>\SavedVariables`.
- Fixed: a favorite you removed and then starred again while syncing was off no longer loses its star when you turn syncing back on.
