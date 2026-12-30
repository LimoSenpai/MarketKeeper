-- The Auction House prices the player has seen, for other addons:
-- copper, seenAt = MarketKeeper.GetPrice(itemID)
local _, ns = ...

local PET_CAGE = 82800 -- Every caged pet shares this item, so it has no price of its own
local ANY = "0:0" -- Commodities and full scans know nothing about item levels
local FRESH = 24 * 60 * 60
local ROWS_PER_FRAME = 2000
local SCAN_PAUSE = 5 * 60 -- The game repeats its event for one full scan

local scan -- The full scan being read
local scannedAt

MarketKeeper = MarketKeeper or {}

-- Prices differ between realms.
local function RealmPrices()
	local db = WarbandAuctionFavoritesDB
	if not db then
		return nil
	end

	local realm = GetRealmName()
	db.prices = db.prices or {}
	db.prices[realm] = db.prices[realm] or {}
	return db.prices[realm]
end

local function Variant(itemKey)
	return format("%d:%d", itemKey.itemLevel or 0, itemKey.itemSuffix or 0)
end

local function IsPriced(itemID, price)
	return itemID and itemID ~= PET_CAGE and price and price > 0
end

-- onlyLower is for a part of the auctions, where the cheapest may still be missing.
local function Record(itemID, variant, price, onlyLower)
	local prices = RealmPrices()
	if not prices or not IsPriced(itemID, price) then
		return
	end

	local now = GetServerTime()
	local variants = prices[itemID] or {}
	local old = variants[variant]
	if onlyLower and old and old[1] < price and now - old[2] < FRESH then
		return
	end

	variants[variant] = { price, now }
	for other, seen in pairs(variants) do
		if now - seen[2] >= FRESH then
			variants[other] = nil
		end
	end
	prices[itemID] = variants
	ns.OnPrice(itemID)
end

-- The lowest price of an item in copper and when it was seen, or nil if unknown.
-- Item levels seen more than a day before the latest one no longer count.
function MarketKeeper.GetPrice(itemID)
	local prices = RealmPrices()
	local variants = prices and prices[itemID]
	if not variants then
		return nil
	end

	local newest = 0
	for _, seen in pairs(variants) do
		newest = math.max(newest, seen[2])
	end

	local price, seenAt
	for _, seen in pairs(variants) do
		if newest - seen[2] < FRESH and (not price or seen[1] < price) then
			price, seenAt = seen[1], seen[2]
		end
	end
	return price, seenAt
end

-- The result list of a search has one row per item and item level.
local function RecordBrowseResults(results)
	for _, result in ipairs(results or {}) do
		local itemKey = result.itemKey
		if itemKey and (itemKey.battlePetSpeciesID or 0) == 0 and (result.totalQuantity or 0) > 0 then
			Record(itemKey.itemID, Variant(itemKey), result.minPrice)
		end
	end
end

local function RecordCommodity(itemID)
	-- The game lists commodities from cheap to expensive.
	local result = C_AuctionHouse.GetCommoditySearchResultInfo(itemID, 1)
	if result then
		Record(itemID, ANY, result.unitPrice)
	end
end

local function RecordItemSearch(itemKey)
	if not itemKey or (itemKey.battlePetSpeciesID or 0) ~= 0 then
		return
	end

	local lowest
	for index = 1, C_AuctionHouse.GetNumItemSearchResults(itemKey) do
		local result = C_AuctionHouse.GetItemSearchResultInfo(itemKey, index)
		local buyout = result and result.buyoutAmount -- Missing on auctions that only take bids
		if buyout and (not lowest or buyout < lowest) then
			lowest = buyout
		end
	end
	Record(itemKey.itemID, Variant(itemKey), lowest, not C_AuctionHouse.HasFullItemSearchResults(itemKey))
end

local function FinishScan()
	local prices = RealmPrices()
	if prices then
		local now = GetServerTime()
		for itemID, price in pairs(scan.lowest) do
			-- A full scan covers every item level, so it replaces what was there.
			prices[itemID] = { [ANY] = { price, now } }
		end
		for itemID in pairs(ns.TrackedItems()) do
			if scan.lowest[itemID] then
				ns.OnPrice(itemID)
			end
		end
	end
	scannedAt = GetServerTime()
	scan = nil
end

-- A full scan has far too many rows to read in one frame.
local function ReadScan(current)
	if scan ~= current then
		return
	end

	local last = math.min(current.index + ROWS_PER_FRAME, current.count)
	for index = current.index, last - 1 do
		local _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID =
			C_AuctionHouse.GetReplicateItemInfo(index)
		local price = buyout and count and count > 0 and math.floor(buyout / count)
		if IsPriced(itemID, price) and (not current.lowest[itemID] or price < current.lowest[itemID]) then
			current.lowest[itemID] = price
		end
	end
	current.index = last

	if last < current.count then
		C_Timer.After(0, function()
			ReadScan(current)
		end)
	else
		FinishScan()
	end
end

-- Another addon asked the game for every auction.
local function StartScan()
	if scan or (scannedAt and GetServerTime() - scannedAt < SCAN_PAUSE) then
		return
	end

	local count = C_AuctionHouse.GetNumReplicateItems()
	if count > 0 then
		scan = { index = 0, count = count, lowest = {} }
		ReadScan(scan)
	end
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
eventFrame:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_ADDED")
eventFrame:RegisterEvent("COMMODITY_SEARCH_RESULTS_UPDATED")
eventFrame:RegisterEvent("ITEM_SEARCH_RESULTS_UPDATED")
eventFrame:RegisterEvent("ITEM_SEARCH_RESULTS_ADDED")
eventFrame:RegisterEvent("REPLICATE_ITEM_LIST_UPDATE")
eventFrame:RegisterEvent("AUCTION_HOUSE_CLOSED")
eventFrame:SetScript("OnEvent", function(_, event, ...)
	if event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
		RecordBrowseResults(C_AuctionHouse.GetBrowseResults())
	elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
		RecordBrowseResults(...)
	elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
		RecordCommodity(...)
	elseif event == "ITEM_SEARCH_RESULTS_UPDATED" or event == "ITEM_SEARCH_RESULTS_ADDED" then
		RecordItemSearch(...)
	elseif event == "REPLICATE_ITEM_LIST_UPDATE" then
		StartScan()
	elseif event == "AUCTION_HOUSE_CLOSED" then
		scan = nil -- Half a scan would miss the cheapest auctions
	end
end)
