-- The syncing. Skin.lua holds the look and Window.lua what the player sees.
local addonName, ns = ...
local db
local queue = {}
local queueIndex = 1
local ticker
local queuedAdds = 0
local queuedRemovals = 0
local syncScheduled = false
local refreshScheduled = false
local isApplying = false -- While the sync itself sets stars
local me -- The GUID of this character

local function Print(message)
	print("|cff40c7ebMarketKeeper|r: " .. message)
end

-- Changes and item data arrive one at a time; redraw once per burst.
local function UpdateStatus()
	if refreshScheduled or not ns.IsOpen() then
		return
	end
	refreshScheduled = true
	C_Timer.After(0.05, function()
		refreshScheduled = false
		ns.Refresh()
	end)
end

local function IsAuctionHouseOpen()
	return AuctionHouseFrame ~= nil and AuctionHouseFrame:IsShown()
end

local function ToKey(itemKey)
	if not itemKey or not itemKey.itemID then
		return nil
	end

	return format(
		"%d:%d:%d:%d",
		itemKey.itemID or 0,
		itemKey.itemLevel or 0,
		itemKey.itemSuffix or 0,
		itemKey.battlePetSpeciesID or 0
	)
end

local function FromKey(key)
	local itemID, itemLevel, itemSuffix, speciesID = string.match(key, "^(%-?%d+):(%-?%d+):(%-?%d+):(%-?%d+)$")
	if not itemID then
		return nil
	end

	return {
		itemID = tonumber(itemID) or 0,
		itemLevel = tonumber(itemLevel) or 0,
		itemSuffix = tonumber(itemSuffix) or 0,
		battlePetSpeciesID = tonumber(speciesID) or 0,
	}
end

-- Whether a character should have the star of a shared favorite
local function IsWantedBy(key, character)
	local excluded = db.excluded[key]
	return not (excluded and character and excluded[character])
end

local function SetWantedBy(key, character, isWanted)
	local excluded = db.excluded[key] or {}
	excluded[character] = not isWanted or nil
	db.excluded[key] = next(excluded) and excluded or nil
end

local function ApplyStar(itemKey, isFavorite)
	isApplying = true
	C_AuctionHouse.SetFavoriteItem(itemKey, isFavorite)
	isApplying = false
end

local function RememberFavorite(itemKey, isFavorite)
	local key = ToKey(itemKey)
	if not key then
		return
	end

	if isFavorite then
		db.favorites[key] = true
		db.removed[key] = nil
	else
		db.favorites[key] = nil
		db.removed[key] = true
	end
	UpdateStatus()
end

local function RecordVisibleFavorite(itemKey)
	local key = ToKey(itemKey)
	if key and not db.removed[key] and C_AuctionHouse.IsFavoriteItem(itemKey) then
		local isNew = not db.favorites[key]
		db.favorites[key] = true
		return isNew
	end
	return false
end

local function CaptureBrowseResults(results)
	if not db or not db.enabled or not C_AuctionHouse.FavoritesAreAvailable() then
		return 0
	end

	local captured = 0
	for _, result in ipairs(results or {}) do
		if RecordVisibleFavorite(result.itemKey) then
			captured = captured + 1
		end
	end
	UpdateStatus()
	return captured
end

local function CaptureCurrentResults()
	if not IsAuctionHouseOpen() then
		Print("Open the Auction House before capturing its visible favorites.")
		return
	end

	if not C_AuctionHouse.FavoritesAreAvailable() then
		Print("Favorites are still loading; try again in a moment.")
		return
	end

	local captured = CaptureBrowseResults(C_AuctionHouse.GetBrowseResults())
	if captured > 0 then
		Print(format("captured %d new favorite(s) from the displayed results.", captured))
	else
		Print("No new favorites found in the displayed results.")
	end
end

local function StopQueue()
	if ticker then
		ticker:Cancel()
		ticker = nil
	end
	queue = {}
	queueIndex = 1
end

local function FinishQueue()
	StopQueue()
	if queuedAdds > 0 or queuedRemovals > 0 then
		Print(format("sync complete: %d added, %d removed.", queuedAdds, queuedRemovals))
	end
	queuedAdds = 0
	queuedRemovals = 0
	UpdateStatus()
end

local function ProcessQueue()
	if not IsAuctionHouseOpen() then
		StopQueue()
		return
	end

	for _ = 1, 5 do
		local entry = queue[queueIndex]
		if not entry then
			FinishQueue()
			return
		end
		queueIndex = queueIndex + 1

		local itemKey = FromKey(entry.key)
		if itemKey then
			local isFavorite = C_AuctionHouse.IsFavoriteItem(itemKey)
			if entry.isFavorite and not isFavorite then
				if C_AuctionHouse.HasMaxFavorites and C_AuctionHouse.HasMaxFavorites() then
					Print("The Auction House favorite limit was reached; some items were not added.")
					FinishQueue()
					return
				end

				ApplyStar(itemKey, true)
				queuedAdds = queuedAdds + 1
			elseif not entry.isFavorite and isFavorite then
				ApplyStar(itemKey, false)
				queuedRemovals = queuedRemovals + 1
			end
		end
	end
end

-- True while the data of an item whose star has to change is still on its way
local function RequestMissingItemData()
	local isMissing = false
	for _, list in ipairs({ db.favorites, db.removed }) do
		for key in pairs(list) do
			local itemKey = FromKey(key)
			local isWanted = list == db.favorites and IsWantedBy(key, me)
			if itemKey and C_AuctionHouse.IsFavoriteItem(itemKey) ~= isWanted
				and not C_Item.IsItemDataCachedByID(itemKey.itemID) then
				C_Item.RequestLoadItemDataByID(itemKey.itemID)
				isMissing = true
			end
		end
	end
	return isMissing
end

-- isManual is set when the player asked for the sync and expects an answer.
local function SyncWhenReady(attempt, isManual)
	if not db.enabled then
		if isManual then
			Print("Syncing is turned off. Enable it in /marketkeeper first.")
		end
		return
	end

	if not IsAuctionHouseOpen() then
		if isManual then
			Print("Open the Auction House before syncing.")
		end
		return
	end

	if not C_AuctionHouse.FavoritesAreAvailable() then
		if attempt < 5 then
			C_Timer.After(1, function()
				SyncWhenReady(attempt + 1, isManual)
			end)
		else
			Print("Could not sync because Auction House favorites did not finish loading.")
		end
		return
	end

	-- The game may not take a star for an item it has no data for yet, so ask for
	-- the data first. After a few tries the sync goes on without it.
	if attempt < 5 and RequestMissingItemData() then
		C_Timer.After(1, function()
			SyncWhenReady(attempt + 1, isManual)
		end)
		return
	end

	CaptureBrowseResults(C_AuctionHouse.GetBrowseResults())
	StopQueue()
	queuedAdds = 0
	queuedRemovals = 0

	for key in pairs(db.removed) do
		local itemKey = FromKey(key)
		if itemKey and C_AuctionHouse.IsFavoriteItem(itemKey) then
			table.insert(queue, { key = key, isFavorite = false })
		end
	end

	for key in pairs(db.favorites) do
		local itemKey = FromKey(key)
		local isWanted = IsWantedBy(key, me)
		if itemKey and C_AuctionHouse.IsFavoriteItem(itemKey) ~= isWanted then
			table.insert(queue, { key = key, isFavorite = isWanted })
		end
	end

	if #queue > 0 then
		ticker = C_Timer.NewTicker(0.1, ProcessQueue)
	elseif isManual then
		Print("Already in sync.")
	end
	UpdateStatus()
end

local function SyncNow()
	SyncWhenReady(0)
end

local function SyncManually()
	SyncWhenReady(0, true)
end

local function PurgeSharedFavorites()
	if db.enabled and IsAuctionHouseOpen()
		and C_AuctionHouse.FavoritesAreAvailable() then
		CaptureBrowseResults(C_AuctionHouse.GetBrowseResults())
	end

	local purged = 0
	for key in pairs(db.favorites) do
		db.favorites[key] = nil
		db.removed[key] = true
		purged = purged + 1
	end

	UpdateStatus()
	if purged == 0 then
		Print("There are no tracked shared favorites to purge.")
		return
	end

	Print(format("%d tracked favorite(s) marked for global removal.", purged))
	if db.enabled and IsAuctionHouseOpen() then
		SyncNow()
	end
end

local function ScheduleSync()
	if syncScheduled then
		return
	end
	syncScheduled = true
	C_Timer.After(0.7, function()
		syncScheduled = false
		if db and db.enabled then
			SyncNow()
		end
	end)
end

-- What the window needs

ns.FromKey = FromKey
ns.UpdateStatus = UpdateStatus
ns.IsAuctionHouseOpen = IsAuctionHouseOpen
ns.SyncManually = SyncManually
ns.CaptureCurrentResults = CaptureCurrentResults

function ns.SetEnabled(enabled)
	db.enabled = enabled
	if not enabled then
		StopQueue()
	elseif IsAuctionHouseOpen() then
		SyncNow()
	end
	UpdateStatus()
end

-- Shares a favorite with all characters, or removes it from all of them.
function ns.SetShared(key, isShared)
	local itemKey = FromKey(key)
	if itemKey then
		RememberFavorite(itemKey, isShared)
		if db.enabled and IsAuctionHouseOpen() then
			SyncNow()
		end
	end
end

-- This character comes first.
function ns.Characters()
	local characters = {}
	for guid, character in pairs(db.characters) do
		table.insert(characters, { guid = guid, name = character.name, realm = character.realm, class = character.class })
	end
	table.sort(characters, function(left, right)
		if (left.guid == me) ~= (right.guid == me) then
			return left.guid == me
		elseif left.name ~= right.name then
			return left.name < right.name
		end
		return left.guid < right.guid
	end)
	return characters
end

-- Without a character: this one
function ns.IsWantedBy(key, character)
	return IsWantedBy(key, character or me)
end

function ns.SetWantedBy(key, character, isWanted)
	SetWantedBy(key, character, isWanted)
	if character == me and db.enabled and IsAuctionHouseOpen() then
		SyncNow()
	end
	UpdateStatus()
end

-- Whether this character has the star, or nil when the game can't tell.
local function HasStar(key)
	local itemKey = FromKey(key)
	if itemKey and IsAuctionHouseOpen() and C_AuctionHouse.FavoritesAreAvailable() then
		return C_AuctionHouse.IsFavoriteItem(itemKey)
	end
end

function ns.SyncState()
	if not db.enabled then
		return "Syncing is off"
	elseif not IsAuctionHouseOpen() then
		return "Syncs when you open the Auction House"
	elseif ticker then
		return "Syncing..."
	elseif not C_AuctionHouse.FavoritesAreAvailable() then
		return "Favorites are loading..."
	end
	for key in pairs(db.favorites) do
		local hasStar = HasStar(key)
		if hasStar ~= nil and hasStar ~= IsWantedBy(key, me) then
			return "Not in sync"
		end
	end
	for key in pairs(db.removed) do
		if HasStar(key) then
			return "Not in sync"
		end
	end
	return "In sync"
end

StaticPopupDialogs.MARKETKEEPER_PURGE = {
	text = "Purge all tracked shared Auction House favorites?\n\nThey will be removed from synced characters the next time each character opens the Auction House. Favorites not yet captured by this addon are not included.",
	button1 = YES,
	button2 = NO,
	OnAccept = PurgeSharedFavorites,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	preferredIndex = 3,
}

SLASH_MARKETKEEPER1 = "/marketkeeper"
SLASH_MARKETKEEPER2 = "/waf"
SlashCmdList.MARKETKEEPER = function(message)
	if not db then
		Print("Still initializing; try again in a moment.")
		return
	end

	local command = string.lower(message or "")
	if command == "sync" then
		SyncManually()
	elseif command == "capture" then
		CaptureCurrentResults()
	else
		ns.Toggle()
	end
end

local function InstallAuctionHouseHooks()
	if AuctionHouseFrame and not AuctionHouseFrame.MarketKeeperHooked then
		AuctionHouseFrame.MarketKeeperHooked = true
		AuctionHouseFrame:HookScript("OnShow", function()
			if db.enabled then
				ScheduleSync()
			end
			UpdateStatus()
		end)
		AuctionHouseFrame:HookScript("OnHide", ns.OnAuctionHouseClosed)
		ns.AddDockButton()
		ns.AddTrackButtons()
	end
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("AUCTION_HOUSE_SHOW")
eventFrame:RegisterEvent("AUCTION_HOUSE_CLOSED")
eventFrame:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
eventFrame:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_ADDED")
eventFrame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
eventFrame:SetScript("OnEvent", function(_, event, ...)
	if event == "ADDON_LOADED" then
		local loadedAddon = ...
		if loadedAddon == addonName then
			local isNewUser = not WarbandAuctionFavoritesDB
			WarbandAuctionFavoritesDB = WarbandAuctionFavoritesDB or {}
			db = WarbandAuctionFavoritesDB
			db.favorites = db.favorites or {}
			db.removed = db.removed or {}
			db.characters = db.characters or {} -- Everyone who logged in with MarketKeeper
			db.excluded = db.excluded or {} -- Per favorite, the characters that don't get it
			if db.enabled == nil then
				db.enabled = true
			end

			db.tracked = db.tracked or {} -- Item IDs whose price is tracked
			db.alerts = db.alerts or {} -- Per item ID, the price to be told about, in copper
			db.history = db.history or {} -- Per realm and item ID, a price for each day
			db.graphRange = db.graphRange or 14
			if db.priceAlerts == nil then
				db.priceAlerts = true
			end
			if db.dockButton == nil then
				db.dockButton = true
			end
			if db.matchEllesmereUI == nil then
				db.matchEllesmereUI = true
			end
			-- The angle is in degrees, counterclockwise from the right
			db.minimap = db.minimap or { shown = true, angle = 200 }
			ns.db = db
			if isNewUser then
				ns.SkipNews()
			end
			ns.StartSkin()
			ns.CreateMinimapButton()
			ns.CreateBroker()

			hooksecurefunc(C_AuctionHouse, "SetFavoriteItem", function(itemKey, isFavorite)
				if isApplying then
					return
				end
				if isFavorite and me and ToKey(itemKey) then
					SetWantedBy(ToKey(itemKey), me, true)
				end
				if db.enabled then
					RememberFavorite(itemKey, isFavorite)
				elseif isFavorite then
					-- Starring again takes back an earlier removal, or the next sync would undo it.
					local key = ToKey(itemKey)
					if key then
						db.removed[key] = nil
					end
				end
			end)

			UpdateStatus()
			if C_AddOns and C_AddOns.IsAddOnLoaded
				and C_AddOns.IsAddOnLoaded("Blizzard_AuctionHouseUI") then
				InstallAuctionHouseHooks()
			end
		elseif loadedAddon == "Blizzard_AuctionHouseUI" then
			InstallAuctionHouseHooks()
		end
	elseif event == "PLAYER_LOGIN" then
		me = UnitGUID("player")
		db.characters[me] = {
			name = UnitName("player"),
			realm = GetRealmName(),
			class = select(2, UnitClass("player")),
		}
		ns.AnnounceNews()
	elseif event == "AUCTION_HOUSE_SHOW" then
		InstallAuctionHouseHooks()
		if db and db.enabled then
			ScheduleSync()
		end
	elseif event == "AUCTION_HOUSE_CLOSED" then
		StopQueue()
	elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
		CaptureBrowseResults(C_AuctionHouse.GetBrowseResults())
	elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
		CaptureBrowseResults(...)
	elseif event == "GET_ITEM_INFO_RECEIVED" then
		UpdateStatus()
	end
end)
