# MarketKeeper

Shares Blizzard Auction House favorites across characters using account-wide saved variables. The addon uses Blizzard's `C_AuctionHouse` favorite API and does not change Auctionator or any other addon.

## Use

- `/marketkeeper` or the minimap button opens the window. Doing it again, or Escape, closes it.
- The star tab at the edge of the Auction House opens a narrow list docked beside it.
- Turn on **Sync favorites** to apply shared favorites when the Auction House opens.
- **Sync now** applies the shared list immediately while the Auction House is open.
- Click an item to see it at the side. **Remove everywhere** marks it for removal on all synced characters.
- The switches at the side choose which characters get the star of that item. A character shows up there once you log in on it with MarketKeeper.
- The **Removed** tab lists what you removed. **Put back** shares it again.
- **Capture visible** remembers favorited items in the currently displayed Auction House results.
- **Remove all** in the options (the cog) asks for confirmation, then marks every tracked shared favorite for removal on synced characters.
- Use `/marketkeeper sync` or `/marketkeeper capture` for the same actions from chat. The old `/waf` still works.

Sync is additive: it applies shared favorites without removing other existing favorites. Un-favoriting a shared item while syncing is enabled records a global removal, which is applied to other characters the next time they open the Auction House.

The addon learns favorites when you star or unstar them through the native Auction House API. On first use, existing favorites can only be discovered when they appear in Auction House results. Open the Auction House's favorites view, wait for the results, then use **Capture visible**. Results are also captured automatically as they update.

**Remove all** only includes favorites already tracked in the shared list, plus favorites visible in current results at the time of confirmation. Since the Auction House does not expose a complete favorites list to addons, favorites the addon has not captured cannot be removed remotely.

With the LimoUI addon installed, MarketKeeper's settings are a page in its window. LimoUI is not needed.

MarketKeeper also has an entry for data broker bars, such as EllesmereUI DataBars.

## Price tracking

On the **Tracked** tab of `/marketkeeper`, follow the price of items you choose. Add one with **Track price** on its page at the Auction House, or drag it onto the tab. Set **Alert below** to get a message when it is cheaper. The narrow view at the Auction House has the list too; click an item there for its graph and alert. Prices update only while you are at the Auction House; **Check prices** looks up all tracked items at once. With Auctionator installed, **Make shopping list** puts them in its shopping list "MarketKeeper".

## Prices

MarketKeeper notes the lowest Auction House price of every item you see there: search results, the auctions of a single item, and full scans that another addon starts. Prices are kept per realm, and caged pets are left out.

Other addons can read them:

```lua
if MarketKeeper and MarketKeeper.GetPrice then
	local copper, seenAt = MarketKeeper.GetPrice(itemID) -- nil if the price is unknown
end
```

`seenAt` is the server time at which the price was seen. For gear with several item levels, it is the cheapest one.

## Look

With EllesmereUI installed, the windows use its look through its public skinning API. Turn off **Match EllesmereUI** in the options for the game's standard look, which is also used without EllesmereUI.

## Auctionator

This addon syncs Blizzard Auction House favorites (the native item-star favorites) and does not change Auctionator data. It records favorite changes made through `C_AuctionHouse.SetFavoriteItem`, regardless of which UI calls that API. Auctionator shopping lists are a separate feature; they remain managed by Auctionator and are not converted into native favorites.

## Scope and limits

Favorites are stored in account-wide `SavedVariables` and shared between characters on the same WoW account. This does not synchronize between separate WoW accounts or computers. Blizzard's maximum-favorites limit still applies; if the list exceeds it, the addon reports that some items could not be added.
