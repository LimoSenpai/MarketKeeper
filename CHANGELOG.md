# Changelog

Changes since the last release go under the next version number and become the release notes.

## 1.1.0 (not released yet)

- New **Tracked** tab: follow the Auction House price of items you choose, with a graph of the last 7, 14 or 30 days. Add an item with **Track price** on its page at the Auction House, or drag it onto the tab. An option also tracks your starred favorites.
- Price alerts: set a price for a tracked item and get a chat message and a sound when it is cheaper. The options can turn the alerts off.
- **Check prices** looks up all tracked items at once while you are at the Auction House.
- MarketKeeper now shows in data broker bars, such as EllesmereUI DataBars. Click it for the window, right-click it for the options.
- With LimoUI installed, MarketKeeper's settings are a page in the LimoUI window, and the cog and the minimap button's right click open it. Without LimoUI nothing changes.
- MarketKeeper now remembers the lowest Auction House price of the items you see there, so that other addons can value your loot. It keeps them per realm.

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
