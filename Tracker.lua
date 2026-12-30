-- Price tracking: the items the player chose, a price per day for each, alerts
-- and the "Track price" button on the item pages of the Auction House.
-- TrackPanel.lua shows it in the window.
local _, ns = ...

local PET_CAGE = 82800
local DAY = 24 * 60 * 60
local KEEP_DAYS = 30
local PER_SEARCH = 100 -- The game may disconnect you on a search for more

local alerted = {} -- itemID -> the price of the last alert
local nextBatch = 1
local isChecking = false
local current -- The item whose page is open at the Auction House
local buttons = {}

local function Print(message)
	print("|cff40c7ebMarketKeeper|r: " .. message)
end

function ns.FormatMoney(copper)
	local gold = math.floor(copper / 10000)
	local silver = math.floor(copper / 100) % 100
	if gold > 0 then
		return ("%dg %02ds"):format(gold, silver)
	elseif silver > 0 then
		return ("%ds %02dc"):format(silver, copper % 100)
	end
	return ("%dc"):format(copper)
end

-- "14", "14.5" (gold) or "14g 40s 5c", in copper. nil if it is none of these.
function ns.ParseMoney(text)
	text = (text or ""):lower():gsub(",", "."):gsub("%s", "")
	local number = tonumber(text)
	if not number then
		local rest = text
		number = 0
		for _, unit in ipairs({ { "g", 10000 }, { "s", 100 }, { "c", 1 } }) do
			local amount, after = rest:match("^(%d+)" .. unit[1] .. "(.*)$")
			if amount then
				number, rest = number + tonumber(amount) * unit[2], after
			end
		end
		if rest ~= "" then
			return nil
		end
	else
		number = math.floor(number * 10000 + 0.5)
	end
	return number > 0 and number or nil
end

local function Today()
	return math.floor(GetServerTime() / DAY)
end

local function History()
	local realm = GetRealmName()
	ns.db.history[realm] = ns.db.history[realm] or {}
	return ns.db.history[realm]
end

local function FavoriteItems()
	local items = {}
	if ns.db.trackFavorites then
		for key in pairs(ns.db.favorites) do
			local itemKey = ns.FromKey(key)
			if itemKey and itemKey.battlePetSpeciesID == 0 and itemKey.itemID ~= PET_CAGE then
				items[itemKey.itemID] = true
			end
		end
	end
	return items
end

-- A set of item IDs: the chosen ones, and the favorites if the option is on
function ns.TrackedItems()
	local items = FavoriteItems()
	for itemID in pairs(ns.db.tracked) do
		items[itemID] = true
	end
	return items
end

function ns.IsTracked(itemID)
	return ns.db.tracked[itemID] or FavoriteItems()[itemID] or false
end

-- Whether it is tracked only because it is a favorite
function ns.IsTrackedAsFavorite(itemID)
	return not ns.db.tracked[itemID] and FavoriteItems()[itemID] or false
end

-- The prices of the last so many days, oldest first: { { day, price }, ... }
function ns.PriceHistory(itemID, days)
	local points = {}
	local first = Today() - days + 1
	for day, price in pairs(History()[itemID] or {}) do
		if day >= first then
			table.insert(points, { day = day, price = price })
		end
	end
	table.sort(points, function(left, right)
		return left.day < right.day
	end)
	return points
end

-- The change in percent over the last seven days, or nil with less than two days
function ns.PriceChange(itemID)
	local points = ns.PriceHistory(itemID, 7)
	if #points < 2 then
		return nil
	end
	local first, last = points[1].price, points[#points].price
	return math.floor((last - first) / first * 100 + 0.5)
end

function ns.IsBelowAlert(itemID)
	local below = ns.db.alerts[itemID]
	local price = MarketKeeper.GetPrice(itemID)
	return below ~= nil and price ~= nil and price < below
end

-- Once per price: again only when it gets cheaper, or went back up in between
local function Alert(itemID, price)
	local below = ns.db.alerts[itemID]
	if not ns.db.priceAlerts or not below or price >= below then
		alerted[itemID] = nil
		return
	end
	if alerted[itemID] and price >= alerted[itemID] then
		return
	end
	alerted[itemID] = price

	local name, link = C_Item.GetItemInfo(itemID)
	Print(("%s is at %s, below your %s."):format(link or name or ("Item " .. itemID), ns.FormatMoney(price), ns.FormatMoney(below)))
	if SOUNDKIT.TELL_MESSAGE then
		PlaySound(SOUNDKIT.TELL_MESSAGE)
	end
end

local function Keep(itemID)
	local price, seenAt = MarketKeeper.GetPrice(itemID)
	if not price then
		return
	end

	local history = History()
	local days = history[itemID] or {}
	days[math.floor(seenAt / DAY)] = price
	for day in pairs(days) do
		if day <= Today() - KEEP_DAYS then
			days[day] = nil
		end
	end
	history[itemID] = days
	return price
end

-- Prices.lua calls this for every price it saves.
function ns.OnPrice(itemID)
	if ns.db and ns.IsTracked(itemID) then
		local price = Keep(itemID)
		if price then
			Alert(itemID, price)
		end
		ns.UpdateStatus()
	end
end

function ns.PaintTrackButtons()
	for _, button in ipairs(buttons) do
		button:SetShown(current ~= nil)
		if current then
			button:SetText(ns.IsTracked(current) and "Tracked" or "Track price")
		end
	end
end

function ns.SetTracked(itemID, isTracked)
	if isTracked then
		if not itemID or itemID == PET_CAGE then
			Print("Battle pets can't be tracked yet.")
			return
		end
		ns.db.tracked[itemID] = true
		Keep(itemID)
	else
		ns.db.tracked[itemID] = nil
		if not FavoriteItems()[itemID] then
			ns.db.alerts[itemID] = nil
			for _, history in pairs(ns.db.history) do
				history[itemID] = nil
			end
		end
	end
	ns.PaintTrackButtons()
	ns.UpdateStatus()
end

function ns.SetAlert(itemID, copper)
	ns.db.alerts[itemID] = copper
	alerted[itemID] = nil
	local price = MarketKeeper.GetPrice(itemID)
	if price then
		Alert(itemID, price)
	end
	ns.UpdateStatus()
end

function ns.SetTrackFavorites(on)
	ns.db.trackFavorites = on
	if on then
		for itemID in pairs(FavoriteItems()) do
			Keep(itemID)
		end
	end
	ns.PaintTrackButtons()
	ns.UpdateStatus()
end

-- One search for all tracked items. Prices.lua reads the results like any other.
function ns.CheckPrices()
	if not ns.IsAuctionHouseOpen() then
		Print("Open the Auction House to check prices.")
		return
	end
	if C_AuctionHouse.IsThrottledMessageSystemReady and not C_AuctionHouse.IsThrottledMessageSystemReady() then
		Print("The Auction House is busy. Try again in a moment.")
		return
	end

	local ids = {}
	for itemID in pairs(ns.TrackedItems()) do
		table.insert(ids, itemID)
	end
	table.sort(ids)
	if #ids == 0 then
		return
	end
	if nextBatch > #ids then
		nextBatch = 1
	end

	local itemKeys = {}
	for i = nextBatch, math.min(nextBatch + PER_SEARCH - 1, #ids) do
		table.insert(itemKeys, C_AuctionHouse.MakeItemKey(ids[i]))
	end
	nextBatch = nextBatch + #itemKeys
	if #ids > PER_SEARCH then
		Print(("checked %d of %d items. Click again for the rest."):format(nextBatch - 1, #ids))
	end

	isChecking = true
	C_AuctionHouse.SearchForItemKeys(itemKeys, { { sortOrder = Enum.AuctionHouseSortOrder.Name, reverseSort = false } })
end

function ns.CanMakeShoppingList()
	local api = Auctionator and Auctionator.API and Auctionator.API.v1
	return api ~= nil and api.CreateShoppingList ~= nil and api.ConvertToSearchString ~= nil
end

-- The quality that tells two items of the same name apart, or nil
local function Tier(itemID)
	local api = C_TradeSkillUI
	return api and api.GetItemReagentQualityByItemInfo and api.GetItemReagentQualityByItemInfo(itemID)
end

-- All tracked items as exact searches in an Auctionator shopping list
function ns.MakeShoppingList()
	if not ns.CanMakeShoppingList() then
		return
	end
	local api = Auctionator.API.v1

	local items, missing = {}, 0
	for itemID in pairs(ns.TrackedItems()) do
		local name = C_Item.GetItemInfo(itemID)
		if name then
			table.insert(items, { name = name, tier = Tier(itemID) })
		else
			missing = missing + 1 -- The window asks for it, so a second click has it
		end
	end
	table.sort(items, function(left, right)
		if left.name ~= right.name then
			return left.name < right.name
		end
		return (left.tier or 0) < (right.tier or 0)
	end)
	if #items == 0 then
		Print("No tracked items to put in a list yet.")
		return
	end

	local searches = {}
	for _, item in ipairs(items) do
		table.insert(searches, api.ConvertToSearchString("MarketKeeper", {
			searchString = item.name,
			isExact = true,
			tier = item.tier,
		}))
	end
	api.CreateShoppingList("MarketKeeper", "MarketKeeper", searches)

	Print(("Auctionator list \"MarketKeeper\" now has %d items."):format(#searches))
	if missing > 0 then
		Print(("%d items are still loading. Click again to add them."):format(missing))
	end
end

local function TrackButton(page)
	local anchor = page.ItemDisplay or (page.BuyDisplay and page.BuyDisplay.ItemDisplay) or page
	local button = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
	button:SetSize(100, 22)
	button:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", -8, -8)
	button:SetFrameLevel(anchor:GetFrameLevel() + 10)
	button:SetScript("OnClick", function()
		if current and not ns.IsTrackedAsFavorite(current) then
			ns.SetTracked(current, not ns.db.tracked[current])
		end
	end)
	table.insert(buttons, ns.Style("buttons", button))
end

-- Once the Auction House exists
function ns.AddTrackButtons()
	for _, name in ipairs({ "CommoditiesBuyFrame", "ItemBuyFrame" }) do
		local page = AuctionHouseFrame[name]
		if page then
			TrackButton(page)
		end
	end

	-- The game asks for the auctions of an item when its page opens.
	if C_AuctionHouse.SendSearchQuery then
		hooksecurefunc(C_AuctionHouse, "SendSearchQuery", function(itemKey)
			local isPet = (itemKey.battlePetSpeciesID or 0) ~= 0
			current = not isPet and itemKey.itemID or nil
			ns.PaintTrackButtons()
		end)
	end
	ns.PaintTrackButtons()
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
eventFrame:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_ADDED")
eventFrame:RegisterEvent("AUCTION_HOUSE_CLOSED")
eventFrame:SetScript("OnEvent", function(_, event)
	if event == "AUCTION_HOUSE_CLOSED" then
		isChecking, current, nextBatch = false, nil, 1
	elseif isChecking then
		if C_AuctionHouse.HasFullBrowseResults() then
			isChecking = false
		else
			C_AuctionHouse.RequestMoreBrowseResults()
		end
	end
end)
