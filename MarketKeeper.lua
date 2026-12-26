local addonName = ...
local db
local queue = {}
local queueIndex = 1
local ticker
local queuedAdds = 0
local queuedRemovals = 0
local syncScheduled = false
local listRefreshScheduled = false
local optionsFrame
local statusText
local enabledCheckbox
local favoriteScrollChild
local favoriteScrollFrame
local favoriteScrollBar
local emptyListText
local favoriteRows = {}
local requestedItemData = {}
local RefreshFavoriteList

local WHITE_TEXTURE = "Interface\\Buttons\\WHITE8X8"
local ROUNDED_FILL_TEXTURE = "Interface\\AddOns\\MarketKeeper\\rounded_fill.tga"
local ROUNDED_BORDER_TEXTURE = "Interface\\AddOns\\MarketKeeper\\rounded_border.tga"
local ROUNDED_BUTTON_FILL_TEXTURE = "Interface\\AddOns\\MarketKeeper\\rounded_button_fill.tga"
local ROUNDED_BUTTON_BORDER_TEXTURE = "Interface\\AddOns\\MarketKeeper\\rounded_button_border.tga"
local PANEL_BACKDROP = {
	bgFile = WHITE_TEXTURE,
	edgeFile = WHITE_TEXTURE,
	edgeSize = 1,
	insets = { left = 1, right = 1, top = 1, bottom = 1 },
}

local function Print(message)
	print("|cff40c7ebMarketKeeper|r: " .. message)
end

local function StylePanel(frame, background, border)
	frame:SetBackdrop(PANEL_BACKDROP)
	frame:SetBackdropColor(background[1], background[2], background[3], background[4] or 1)
	frame:SetBackdropBorderColor(border[1], border[2], border[3], border[4] or 1)
end

local function StyleRoundedSurface(frame, background, border, fillTexture, borderTexture)
	local fill = frame:CreateTexture(nil, "BACKGROUND")
	fill:SetTexture(fillTexture or ROUNDED_FILL_TEXTURE)
	fill:SetAllPoints(frame)
	fill:SetVertexColor(background[1], background[2], background[3], background[4] or 1)

	local outline = frame:CreateTexture(nil, "BORDER", nil, 7)
	outline:SetTexture(borderTexture or ROUNDED_BORDER_TEXTURE)
	outline:SetAllPoints(frame)
	outline:SetVertexColor(border[1], border[2], border[3], border[4] or 1)

	frame.roundedFill = fill
	frame.roundedOutline = outline
end

local function CreateStyledButton(parent, text, width, height, onClick, isDanger)
	local button = CreateFrame("Button", nil, parent)
	button:SetSize(width, height)
	StyleRoundedSurface(button, { 0.095, 0.095, 0.095, 1 }, { 0.24, 0.24, 0.24, 1 }, ROUNDED_BUTTON_FILL_TEXTURE, ROUNDED_BUTTON_BORDER_TEXTURE)

	local label = button:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	label:SetPoint("CENTER")
	label:SetText(text)
	button.label = label

	local function SetStyle(hovered)
		if isDanger then
			button.roundedFill:SetVertexColor(hovered and 0.16 or 0.10, hovered and 0.075 or 0.065, hovered and 0.075 or 0.065, 1)
			button.roundedOutline:SetVertexColor(hovered and 0.44 or 0.30, hovered and 0.24 or 0.18, hovered and 0.24 or 0.18, 1)
			label:SetTextColor(hovered and 1 or 0.86, hovered and 0.82 or 0.70, hovered and 0.82 or 0.70)
		else
			button.roundedFill:SetVertexColor(hovered and 0.16 or 0.095, hovered and 0.16 or 0.095, hovered and 0.16 or 0.095, 1)
			button.roundedOutline:SetVertexColor(hovered and 0.38 or 0.24, hovered and 0.38 or 0.24, hovered and 0.38 or 0.24, 1)
			label:SetTextColor(hovered and 1 or 0.86, hovered and 1 or 0.86, hovered and 1 or 0.86)
		end
	end

	SetStyle(false)
	button:SetScript("OnEnter", function()
		SetStyle(true)
	end)
	button:SetScript("OnLeave", function()
		SetStyle(false)
	end)
	if onClick then
		button:SetScript("OnClick", onClick)
	end
	return button
end

local function CountFavorites()
	local count = 0
	for _ in pairs(db.favorites) do
		count = count + 1
	end
	return count
end

local function UpdateStatus()
	if statusText and db then
		statusText:SetText(format("%d shared favorites", CountFavorites()))
	end
	if enabledCheckbox and db then
		enabledCheckbox:SetChecked(db.enabled)
		if enabledCheckbox.checkMark then
			if db.enabled then
				enabledCheckbox.checkMark:Show()
			else
				enabledCheckbox.checkMark:Hide()
			end
		end
	end
	if RefreshFavoriteList then
		RefreshFavoriteList()
	end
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
	if not AuctionHouseFrame or not AuctionHouseFrame:IsShown() then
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
	if not AuctionHouseFrame or not AuctionHouseFrame:IsShown() then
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

				C_AuctionHouse.SetFavoriteItem(itemKey, true)
				queuedAdds = queuedAdds + 1
			elseif not entry.isFavorite and isFavorite then
				C_AuctionHouse.SetFavoriteItem(itemKey, false)
				queuedRemovals = queuedRemovals + 1
			end
		end
	end
end

-- isManual is set when the player asked for the sync and expects an answer.
local function SyncWhenReady(attempt, isManual)
	if not db.enabled then
		if isManual then
			Print("Syncing is turned off. Enable it in /marketkeeper first.")
		end
		return
	end

	if not AuctionHouseFrame or not AuctionHouseFrame:IsShown() then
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
		if itemKey and not C_AuctionHouse.IsFavoriteItem(itemKey) then
			table.insert(queue, { key = key, isFavorite = true })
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
	if db.enabled and AuctionHouseFrame and AuctionHouseFrame:IsShown()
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
	if db.enabled and AuctionHouseFrame and AuctionHouseFrame:IsShown() then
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

RefreshFavoriteList = function()
	-- OnShow refreshes the list, so a closed window never needs it.
	if not db or not optionsFrame or not optionsFrame:IsShown() then
		return
	end

	local entries = {}
	for key in pairs(db.favorites) do
		local itemKey = FromKey(key)
		if itemKey then
			local itemName, _, _, _, _, _, _, _, _, itemIcon = C_Item.GetItemInfo(itemKey.itemID)
			if not itemName then
				itemName = format("Loading item %d...", itemKey.itemID)
				if not requestedItemData[itemKey.itemID] and C_Item.RequestLoadItemDataByID then
					requestedItemData[itemKey.itemID] = true
					C_Item.RequestLoadItemDataByID(itemKey.itemID)
				end
			end
			table.insert(entries, {
				key = key,
				name = itemName,
				icon = itemIcon,
			})
		end
	end

	table.sort(entries, function(left, right)
		local leftName = string.lower(left.name)
		local rightName = string.lower(right.name)
		if leftName == rightName then
			return left.key < right.key
		end
		return leftName < rightName
	end)

	local rowHeight = 32
	for index, entry in ipairs(entries) do
		local row = favoriteRows[index]
		if not row then
			row = CreateFrame("Button", nil, favoriteScrollChild)
			row:SetSize(340, rowHeight)
			row.highlight = row:CreateTexture(nil, "BACKGROUND")
			row.highlight:SetAllPoints()
			row.highlight:SetColorTexture(0.20, 0.20, 0.20, 0.55)
			row.highlight:Hide()
			row:SetScript("OnEnter", function(self)
				self.highlight:Show()
			end)
			row:SetScript("OnLeave", function(self)
				self.highlight:Hide()
			end)

			row.icon = row:CreateTexture(nil, "ARTWORK")
			row.icon:SetSize(20, 20)
			row.icon:SetPoint("LEFT", row, "LEFT", 4, 0)
			row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
			row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
			row.name:SetWidth(240)
			row.name:SetJustifyH("LEFT")

			row.removeButton = CreateStyledButton(row, "Remove", 58, 22, function(button)
				local itemKey = FromKey(button:GetParent().favoriteKey)
				if itemKey then
					RememberFavorite(itemKey, false)
					if db.enabled and AuctionHouseFrame and AuctionHouseFrame:IsShown() then
						SyncNow()
					end
				end
			end, true)
			row.removeButton:SetPoint("RIGHT", row, "RIGHT", -2, 0)

			row.divider = row:CreateTexture(nil, "BORDER")
			row.divider:SetColorTexture(1, 1, 1, 0.045)
			row.divider:SetHeight(1)
			row.divider:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 4, 0)
			row.divider:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -4, 0)
			favoriteRows[index] = row
		end

		row.favoriteKey = entry.key
		row.name:SetText(entry.name)
		row.icon:SetTexture(entry.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", favoriteScrollChild, "TOPLEFT", 0, -(index - 1) * rowHeight)
		row:Show()
	end

	for index = #entries + 1, #favoriteRows do
		favoriteRows[index]:Hide()
	end

	local contentHeight = math.max(rowHeight, #entries * rowHeight)
	favoriteScrollChild:SetHeight(contentHeight)
	if favoriteScrollFrame and favoriteScrollBar then
		local maxScroll = math.max(0, contentHeight - favoriteScrollFrame:GetHeight())
		favoriteScrollBar:SetMinMaxValues(0, maxScroll)
		favoriteScrollBar:SetValue(math.min(favoriteScrollBar:GetValue(), maxScroll))
		if maxScroll > 0 then
			favoriteScrollBar:Show()
		else
			favoriteScrollBar:Hide()
			favoriteScrollFrame:SetVerticalScroll(0)
		end
	end

	if #entries == 0 then
		emptyListText:Show()
	else
		emptyListText:Hide()
	end
end

-- Item data arrives one item at a time; redraw once per burst.
local function ScheduleListRefresh()
	if listRefreshScheduled or not optionsFrame or not optionsFrame:IsShown() then
		return
	end
	listRefreshScheduled = true
	C_Timer.After(0.1, function()
		listRefreshScheduled = false
		RefreshFavoriteList()
	end)
end

local function CreateOptions()
	if optionsFrame then
		return
	end

	local frame = CreateFrame("Frame", "MarketKeeperOptions", UIParent, "BackdropTemplate")
	frame:SetSize(430, 470)
	frame:SetPoint("CENTER")
	frame:SetFrameStrata("DIALOG")
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
	StyleRoundedSurface(frame, { 0.045, 0.045, 0.045, 0.98 }, { 0.22, 0.22, 0.22, 1 })

	local header = frame:CreateTexture(nil, "BACKGROUND")
	header:SetColorTexture(0.025, 0.025, 0.025, 1)
	header:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -2)
	header:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -10, -2)
	header:SetHeight(36)

	local title = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	title:SetPoint("CENTER", header, "CENTER", 0, 0)
	title:SetText("MarketKeeper")
	title:SetTextColor(0.94, 0.94, 0.94)

	local closeButton = CreateFrame("Button", nil, frame)
	closeButton:SetSize(26, 26)
	closeButton:SetPoint("RIGHT", header, "RIGHT", -4, 0)
	StyleRoundedSurface(closeButton, { 0.095, 0.095, 0.095, 1 }, { 0.24, 0.24, 0.24, 1 }, ROUNDED_BUTTON_FILL_TEXTURE, ROUNDED_BUTTON_BORDER_TEXTURE)
	local closeLabel = closeButton:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	closeLabel:SetPoint("CENTER")
	closeLabel:SetText("X")
	closeLabel:SetTextColor(0.62, 0.62, 0.62)
	closeButton:SetScript("OnEnter", function()
		closeButton.roundedFill:SetVertexColor(0.16, 0.075, 0.075, 1)
		closeButton.roundedOutline:SetVertexColor(0.44, 0.24, 0.24, 1)
		closeLabel:SetTextColor(1, 0.55, 0.55)
	end)
	closeButton:SetScript("OnLeave", function()
		closeButton.roundedFill:SetVertexColor(0.095, 0.095, 0.095, 1)
		closeButton.roundedOutline:SetVertexColor(0.24, 0.24, 0.24, 1)
		closeLabel:SetTextColor(0.62, 0.62, 0.62)
	end)
	closeButton:SetScript("OnClick", function()
		frame:Hide()
	end)

	local checkbox = CreateFrame("CheckButton", nil, frame, "BackdropTemplate")
	checkbox:SetSize(18, 18)
	checkbox:SetPoint("TOPLEFT", frame, "TOPLEFT", 22, -52)
	StylePanel(checkbox, { 0.075, 0.075, 0.075, 1 }, { 0.30, 0.30, 0.30, 1 })
	checkbox.checkMark = checkbox:CreateTexture(nil, "OVERLAY")
	checkbox.checkMark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
	checkbox.checkMark:SetPoint("CENTER")
	checkbox.checkMark:SetSize(16, 16)
	checkbox.checkMark:SetVertexColor(0.38, 0.78, 0.92)
	checkbox:SetScript("OnClick", function(self)
		db.enabled = self:GetChecked()
		if not db.enabled then
			StopQueue()
		end
		UpdateStatus()
		if db.enabled and AuctionHouseFrame and AuctionHouseFrame:IsShown() then
			SyncNow()
		end
	end)

	local checkboxLabel = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	checkboxLabel:SetPoint("LEFT", checkbox, "RIGHT", 8, 0)
	checkboxLabel:SetText("Enable cross-character syncing")
	checkboxLabel:SetTextColor(0.90, 0.90, 0.90)

	local status = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	status:SetPoint("TOPLEFT", frame, "TOPLEFT", 22, -88)
	statusText = status
	status:SetTextColor(0.52, 0.78, 0.90)

	local hint = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	hint:SetPoint("TOPLEFT", status, "BOTTOMLEFT", 0, -6)
	hint:SetWidth(382)
	hint:SetWordWrap(true)
	hint:SetJustifyH("LEFT")
	hint:SetText("Removing a shared favorite here removes it for all synced characters.")

	local listPanel = CreateFrame("Frame", nil, frame, "BackdropTemplate")
	listPanel:SetPoint("TOPLEFT", hint, "BOTTOMLEFT", -8, -12)
	listPanel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -18, 100)
	StyleRoundedSurface(listPanel, { 0.028, 0.028, 0.028, 0.96 }, { 0.15, 0.15, 0.15, 1 })

	favoriteScrollFrame = CreateFrame("ScrollFrame", nil, listPanel)
	favoriteScrollFrame:SetPoint("TOPLEFT", listPanel, "TOPLEFT", 10, -8)
	favoriteScrollFrame:SetPoint("BOTTOMRIGHT", listPanel, "BOTTOMRIGHT", -22, 8)
	favoriteScrollFrame:SetClipsChildren(true)
	favoriteScrollFrame:EnableMouseWheel(true)
	favoriteScrollFrame:SetScript("OnMouseWheel", function(_, delta)
		favoriteScrollBar:SetValue(favoriteScrollBar:GetValue() - delta * 48)
	end)

	local scrollChild = CreateFrame("Frame", nil, favoriteScrollFrame)
	scrollChild:SetSize(340, 1)
	favoriteScrollFrame:SetScrollChild(scrollChild)
	favoriteScrollChild = scrollChild

	favoriteScrollBar = CreateFrame("Slider", nil, listPanel, "BackdropTemplate")
	favoriteScrollBar:SetOrientation("VERTICAL")
	favoriteScrollBar:SetWidth(6)
	favoriteScrollBar:SetPoint("TOPRIGHT", listPanel, "TOPRIGHT", -8, -8)
	favoriteScrollBar:SetPoint("BOTTOMRIGHT", listPanel, "BOTTOMRIGHT", -8, 8)
	StylePanel(favoriteScrollBar, { 0.055, 0.055, 0.055, 1 }, { 0.14, 0.14, 0.14, 1 })
	favoriteScrollBar:SetThumbTexture(WHITE_TEXTURE)
	local thumb = favoriteScrollBar:GetThumbTexture()
	thumb:SetSize(4, 28)
	thumb:SetColorTexture(0.55, 0.55, 0.55, 0.72)
	favoriteScrollBar:SetMinMaxValues(0, 0)
	favoriteScrollBar:SetValue(0)
	favoriteScrollBar:SetValueStep(32)
	favoriteScrollBar:SetObeyStepOnDrag(true)
	favoriteScrollBar:SetScript("OnValueChanged", function(_, value)
		favoriteScrollFrame:SetVerticalScroll(value)
	end)
	favoriteScrollBar:Hide()

	emptyListText = scrollChild:CreateFontString(nil, "ARTWORK", "GameFontDisable")
	emptyListText:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 2, -4)
	emptyListText:SetText("No shared favorites yet.")
	emptyListText:SetTextColor(0.58, 0.58, 0.58)

	local syncButton = CreateStyledButton(frame, "Sync now", 145, 30, SyncManually)
	syncButton:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 55, 54)

	local captureButton = CreateStyledButton(frame, "Capture visible", 155, 30, CaptureCurrentResults)
	captureButton:SetPoint("LEFT", syncButton, "RIGHT", 10, 0)

	local purgeButton = CreateStyledButton(frame, "Purge shared favorites", 310, 28, function()
		StaticPopup_Show("MARKETKEEPER_PURGE")
	end, true)
	purgeButton:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 55, 14)

	optionsFrame = frame
	enabledCheckbox = checkbox
	UpdateStatus()
	frame:SetScript("OnShow", function()
		C_Timer.After(0, RefreshFavoriteList)
	end)
	frame:Hide()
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

local function ToggleOptions()
	CreateOptions()
	if optionsFrame:IsShown() then
		optionsFrame:Hide()
	else
		optionsFrame:Show()
	end
end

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
		ToggleOptions()
	end
end

local function InstallAuctionHouseHooks()
	if AuctionHouseFrame and not AuctionHouseFrame.MarketKeeperHooked then
		AuctionHouseFrame.MarketKeeperHooked = true
		AuctionHouseFrame:HookScript("OnShow", function()
			if db.enabled then
				ScheduleSync()
			end
		end)
	end
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("AUCTION_HOUSE_SHOW")
eventFrame:RegisterEvent("AUCTION_HOUSE_CLOSED")
eventFrame:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
eventFrame:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_ADDED")
eventFrame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
eventFrame:SetScript("OnEvent", function(_, event, ...)
	if event == "ADDON_LOADED" then
		local loadedAddon = ...
		if loadedAddon == addonName then
			WarbandAuctionFavoritesDB = WarbandAuctionFavoritesDB or {}
			db = WarbandAuctionFavoritesDB
			db.favorites = db.favorites or {}
			db.removed = db.removed or {}
			if db.enabled == nil then
				db.enabled = true
			end

			hooksecurefunc(C_AuctionHouse, "SetFavoriteItem", function(itemKey, isFavorite)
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
		ScheduleListRefresh()
	end
end)
