-- The release notes of MarketKeeper. LimoUINews.lua has the window, which the LimoUI
-- addons share. Nothing in it scrolls, so keep the titles to a few words.
local _, ns = ...

local CURRENT_VERSION = "v1.1.1"
local ICONS = "Interface\\Icons\\"

-- The newest version first. In each, put what matters most at the top.
--   group: "new", "improved", "fixed" or "more"
--   id:    "news.<id>" is the title and "news.<id>.text" the details, below
local RELEASES = {
	{
		version = "v1.1.1",
		{ group = "new", id = "tracking", icon = ICONS .. "INV_Misc_Spyglass_03" },
		{ group = "new", id = "alerts", icon = ICONS .. "INV_Misc_Bell_01" },
		{ group = "new", id = "check_prices", icon = ICONS .. "INV_Misc_Coin_01" },
		{ group = "new", id = "shopping", icon = ICONS .. "INV_Scroll_03" },
		{ group = "new", id = "docked_tracked", icon = ICONS .. "INV_Misc_Note_01" },
		{ group = "new", id = "track_stars", icon = ICONS .. "INV_Misc_Gear_01" },
		{ group = "new", id = "limoui", icon = ICONS .. "INV_Misc_Gear_01" },
		{ group = "new", id = "broker", icon = ns.MEDIA .. "minimap.tga" },
		{ group = "more", id = "saved_prices" },
		{ group = "more", id = "separate" },
	},
	{
		version = "v1.0.0",
		{ group = "new", id = "window", icon = ICONS .. "INV_Misc_Spyglass_03" },
		{ group = "new", id = "characters", icon = ICONS .. "INV_Misc_GroupNeedMore" },
		{ group = "new", id = "ah_tab", icon = ICONS .. "INV_Misc_Coin_01" },
		{ group = "new", id = "minimap", icon = ns.MEDIA .. "minimap.tga" },
		{ group = "new", id = "options", icon = ICONS .. "INV_Misc_Gear_01" },
		{ group = "improved", id = "looks" },
		{ group = "fixed", id = "restar" },
		{ group = "more", id = "rename", icon = ICONS .. "INV_Misc_Note_01" },
	},
}

local TEXTS = {
	["news.title"] = "What's new in MarketKeeper %s",
	["news.title.all"] = "What's new",
	["news.older"] = "Older notes",
	["news.newer"] = "Newer notes",
	["news.new"] = "New",
	["news.improved"] = "Improved",
	["news.fixed"] = "Fixed",
	["news.more"] = "Also",
	["news.tracking"] = "Price tracking",
	["news.tracking.text"] = "Follow the price of items you choose, with a history. Use Track price on an item's Auction House page, or drag it onto the Tracked tab. All characters share the list; history is per realm.",
	["news.alerts"] = "Price alerts",
	["news.alerts.text"] = "Set Alert below on a tracked item to get a chat message and a sound when it is cheaper. You can turn alerts off in the options.",
	["news.check_prices"] = "Check prices",
	["news.check_prices.text"] = "Looks up your tracked items at the Auction House.",
	["news.shopping"] = "Shopping list",
	["news.shopping.text"] = "Make shopping list puts your tracked items in an Auctionator list called MarketKeeper. Needs Auctionator.",
	["news.docked_tracked"] = "Tracked, docked",
	["news.docked_tracked.text"] = "The docked view at the Auction House has the Tracked tab too.",
	["news.track_stars"] = "Track your stars",
	["news.track_stars.text"] = "If you like, your starred favorites are tracked too.",
	["news.limoui"] = "Settings in LimoUI",
	["news.limoui.text"] = "With LimoUI installed, MarketKeeper's settings are a page in the LimoUI window.",
	["news.broker"] = "Data broker bars",
	["news.broker.text"] = "MarketKeeper shows in data broker bars, such as EllesmereUI DataBars.",
	["news.saved_prices"] = "Prices for other addons",
	["news.saved_prices.text"] = "MarketKeeper remembers the lowest price of items you see at the Auction House, so other addons can use it.",
	["news.separate"] = "About LimoUI",
	["news.separate.text"] = "LimoUI is a separate addon. It's on Wago first, and the CurseForge version will follow later when the review process is done.",
	["news.window"] = "A new window",
	["news.window.text"] = "Type /marketkeeper to see your shared favorites. Search them, click one for its details, and put removed ones back on the Removed tab.",
	["news.characters"] = "Choose per character",
	["news.characters.text"] = "Each favorite has a switch per character, so only the characters that need it get the star.",
	["news.ah_tab"] = "Auction House tab",
	["news.ah_tab.text"] = "A tab at the edge of the Auction House opens your shared favorites docked beside it. It makes room for the tabs of other addons.",
	["news.minimap"] = "Minimap button",
	["news.minimap.text"] = "Click it for the window, right-click it for the options, and drag it to move it.",
	["news.options"] = "Options",
	["news.options.text"] = "Turn the buttons on or off, match EllesmereUI, or remove all shared favorites.",
	["news.looks"] = "With or without EllesmereUI",
	["news.looks.text"] = "The window uses your class color, looks right with and without EllesmereUI, and closes with Escape.",
	["news.restar"] = "Stars stay",
	["news.restar.text"] = "A favorite you removed and starred again while syncing was off no longer loses its star when you turn syncing back on.",
	["news.rename"] = "Now MarketKeeper",
	["news.rename.text"] = "Warband Auction Favorites is now MarketKeeper. /waf still works.",
}

local function IsNewer(version, than)
	local a, b = version:gmatch("%d+"), than:gmatch("%d+")
	for _ = 1, 3 do
		local x, y = tonumber(a()) or 0, tonumber(b()) or 0
		if x ~= y then
			return x > y
		end
	end
	return false
end

local function MarkSeen()
	ns.db.seenVersion = CURRENT_VERSION
end

LimoUINews:Register({
	name = "MarketKeeper",
	version = CURRENT_VERSION,
	releases = RELEASES,
	text = function(key)
		return TEXTS[key] or key
	end,
	markSeen = MarkSeen,
	skin = function(window)
		ns.SkinNews(window)
	end,
})

-- Nothing is news to someone who is new to the addon
ns.SkipNews = MarkSeen

function ns.AnnounceNews()
	if not ns.db.seenVersion or IsNewer(RELEASES[1].version, ns.db.seenVersion) then
		LimoUINews:Announce("MarketKeeper")
	end
end

function ns.ToggleNews()
	if LimoUINews:IsShowing("MarketKeeper") then
		LimoUINews:Hide()
	else
		LimoUINews:Show("MarketKeeper")
	end
end
