-- The window. It has two shapes: a wide one with search, tabs and a side panel,
-- and a narrow one that is docked to the Auction House. Also the options.
local _, ns = ...

local SIDE = 8
local WIDE_WIDTH, WIDE_HEIGHT = 700, 500
local DOCKED_WIDTH = 290
local PANEL_WIDTH = 226 -- The side panel
local HEADER_HEIGHT, ROW_HEIGHT = 27, 27
local FOOTER = 38

local GRAY = { 0.65, 0.65, 0.65 }
local WHITE = { 1, 1, 1 }
local QUESTION_MARK = "Interface\\Icons\\INV_Misc_QuestionMark"

local window, options -- Made when they are first opened
local dockButton
local isDocked = false
local tab = "favorites" -- Or "removed" or "tracked", like the lists in the saved settings
local picked -- The key of the item in the side panel
local isDetail = false -- Docked: a tracked item's panel is open in place of the list
local rows = {}
local requested = {}

-------------------------------------------------------------------------------
-- Small parts
-------------------------------------------------------------------------------

local function Text(parent, font, color)
	local text = ns.Style("text", parent:CreateFontString(nil, "ARTWORK", font or "GameFontHighlightSmall"))
	text:SetJustifyH("LEFT")
	text:SetTextColor(unpack(color or WHITE))
	return text
end

local function Button(parent, label, width, onClick)
	local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	button:SetSize(width, 22)
	button:SetText(label)
	button:SetScript("OnClick", onClick)
	return ns.Style("buttons", button)
end

local function Pane(parent)
	local pane = CreateFrame("Frame", nil, parent, "InsetFrameTemplate")
	local fill = pane:CreateTexture(nil, "BACKGROUND", nil, 2)
	fill:SetColorTexture(0, 0, 0, 0.28)
	fill:SetAllPoints()
	return ns.Style("panes", pane)
end

local function Tooltip(frame, title, line)
	-- Hooked, because the buttons already have scripts for their look
	frame:HookScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(title, 1, 1, 1)
		if line then
			GameTooltip:AddLine(line, nil, nil, nil, true)
		end
		GameTooltip:Show()
	end)
	frame:HookScript("OnLeave", GameTooltip_Hide)
end

local function Icon(parent, size)
	local icon = parent:CreateTexture(nil, "ARTWORK")
	icon:SetSize(size, size)
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	return icon
end

-- An on/off switch: gray, or in the accent color when it is on
local function Switch(parent, IsOn, SetOn)
	local switch = CreateFrame("Button", nil, parent)
	switch:SetSize(32, 16)
	local track = switch:CreateTexture(nil, "ARTWORK")
	track:SetTexture(ns.MEDIA .. "switch-track.png")
	track:SetAllPoints()
	local knob = switch:CreateTexture(nil, "OVERLAY")
	knob:SetTexture(ns.MEDIA .. "switch-knob.png")
	knob:SetSize(12, 12)

	function switch.Paint()
		knob:ClearAllPoints()
		local shade = 1
		if IsOn() then
			knob:SetPoint("RIGHT", -2, 0)
			local r, g, b = ns.Accent()
			track:SetVertexColor(r, g, b)
			-- A white knob disappears on a very light color, such as Priest's
			-- or Rogue's
			if 0.2126 * r + 0.7152 * g + 0.0722 * b > 0.85 then
				shade = 0.15
			end
		else
			knob:SetPoint("LEFT", 2, 0)
			track:SetVertexColor(0.35, 0.35, 0.35)
		end
		knob:SetVertexColor(shade, shade, shade)
	end
	switch:SetScript("OnClick", function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		SetOn(not IsOn())
		switch.Paint()
	end)
	switch:SetScript("OnShow", switch.Paint)
	ns.WithAccent(switch.Paint)
	return switch
end

local function Window(name, title, strata, glowSize)
	local frame = CreateFrame("Frame", name, UIParent, "ButtonFrameTemplate")
	ButtonFrameTemplate_HidePortrait(frame)
	ButtonFrameTemplate_HideButtonBar(frame)
	frame.Inset:Hide()
	frame.glowSize = glowSize
	frame:SetTitle(title)
	frame:SetFrameStrata(strata)
	frame:SetToplevel(true)
	frame:SetClampedToScreen(true)
	frame:EnableMouse(true)
	frame:SetMovable(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
	table.insert(UISpecialFrames, name) -- Closes with Escape
	return ns.Style("windows", frame)
end

-------------------------------------------------------------------------------
-- Items
-------------------------------------------------------------------------------

-- The mark that tells the qualities of the same item apart, as an atlas
local function QualityAtlas(itemID)
	local api = C_TradeSkillUI
	if not api then
		return nil
	end
	for _, kind in ipairs({ "Reagent", "Crafted" }) do
		local GetInfo = api["GetItem" .. kind .. "QualityInfo"]
		local info = GetInfo and GetInfo(itemID)
		if info and info.iconSmall then
			return info.iconSmall
		end
		local GetQuality = api["GetItem" .. kind .. "QualityByItemInfo"]
		local quality = GetQuality and GetQuality(itemID)
		if quality then
			return ("Professions-ChatIcon-Quality-Tier%d"):format(quality)
		end
	end
end

local function ReadItems(list)
	local items = {}
	for key in pairs(list) do
		local itemKey = ns.FromKey(key)
		if itemKey then
			local itemID = itemKey.itemID
			local name, _, _, _, _, _, _, _, _, icon = C_Item.GetItemInfo(itemID)
			if not name and not requested[itemID] and C_Item.RequestLoadItemDataByID then
				requested[itemID] = true
				C_Item.RequestLoadItemDataByID(itemID)
			end
			table.insert(items, {
				key = key,
				itemID = itemID,
				name = name or ("Loading item %d..."):format(itemID),
				icon = icon or QUESTION_MARK,
				quality = QualityAtlas(itemID),
			})
		end
	end
	table.sort(items, function(left, right)
		local leftName, rightName = left.name:lower(), right.name:lower()
		if leftName ~= rightName then
			return leftName < rightName
		elseif left.itemID ~= right.itemID then
			return left.itemID < right.itemID
		end
		return left.key < right.key
	end)
	return items
end

-- Tracked items are saved by item ID, the favorites by their whole key.
local function TrackedList()
	local list = {}
	for itemID in pairs(ns.TrackedItems()) do
		list[("%d:0:0:0"):format(itemID)] = true
	end
	return list
end

local function ShowQuality(texture, atlas)
	texture:SetShown(atlas ~= nil)
	if atlas then
		texture:SetAtlas(atlas)
	end
end

-------------------------------------------------------------------------------
-- The list
-------------------------------------------------------------------------------

local function MakeRow(parent)
	local row = CreateFrame("Button", nil, parent)
	row.selected = row:CreateTexture(nil, "BACKGROUND")
	row.selected:SetAllPoints()
	ns.WithAccent(function(r, g, b)
		row.selected:SetColorTexture(r, g, b, 0.15)
	end)
	local hover = row:CreateTexture(nil, "HIGHLIGHT")
	hover:SetColorTexture(1, 1, 1, 0.08)
	hover:SetAllPoints()

	row.icon = Icon(row, 19)
	row.icon:SetPoint("LEFT", 8, 0)
	row.quality = row:CreateTexture(nil, "ARTWORK")
	row.quality:SetSize(16, 16)
	row.name = Text(row)
	row.name:SetPoint("LEFT", 35, 0)
	row.name:SetWordWrap(true) -- Names are never cut off

	-- Only in the docked view, while you point at the row
	row.remove = CreateFrame("Button", nil, row)
	row.remove:SetSize(20, 20)
	row.remove:SetPoint("RIGHT", -4, 0)
	local cross = row.remove:CreateTexture(nil, "ARTWORK")
	cross:SetAtlas("common-icon-redx")
	cross:SetSize(12, 12)
	cross:SetPoint("CENTER")
	row.remove:Hide()

	local function Leave()
		GameTooltip_Hide()
		if not row:IsMouseOver() then
			row.remove:Hide()
		end
	end
	row:SetScript("OnEnter", function(self)
		if isDocked then
			self.remove:SetShown(tab ~= "tracked")
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetItemByID(self.itemID)
			GameTooltip:Show()
		end
	end)
	row:SetScript("OnLeave", Leave)
	row:SetScript("OnClick", function(self)
		if not isDocked or tab == "tracked" then
			picked = self.favoriteKey
			isDetail = isDocked
			GameTooltip_Hide()
			ns.Refresh()
		end
	end)
	Tooltip(row.remove, "Remove everywhere", "Takes the star off on all your characters. To put it back, open /marketkeeper and look under Removed.")
	row.remove:SetScript("OnLeave", Leave)
	row.remove:SetScript("OnClick", function()
		ns.SetShared(row.favoriteKey, false)
	end)
	return row
end

local function PaintList(items)
	local width = isDocked and DOCKED_WIDTH - 2 * SIDE - 22 or WIDE_WIDTH - 3 * SIDE - PANEL_WIDTH - 22
	local columns = tab == "tracked" and (isDocked and 60 or 110)
	local nameWidth = width - 35 - 22 - (columns or isDocked and 24 or 6)
	window.content:SetWidth(width)

	local y = 0
	for i, item in ipairs(items) do
		local row = rows[i]
		if not row then
			row = MakeRow(window.content)
			rows[i] = row
		end
		row.favoriteKey, row.itemID = item.key, item.itemID
		row.icon:SetTexture(item.icon)
		row.name:SetWidth(nameWidth)
		row.name:SetText(item.name)
		-- Gray when this character doesn't get it
		row.name:SetTextColor(unpack((tab == "tracked" or ns.IsWantedBy(item.key)) and WHITE or GRAY))
		ns.PaintTrackRow(row, tab == "tracked" and item.itemID or nil, isDocked)
		row.quality:SetPoint("LEFT", row.name, "LEFT", math.min(row.name:GetStringWidth() or 0, nameWidth) + 5, 0)
		ShowQuality(row.quality, item.quality)
		row.selected:SetShown(not isDocked and item.key == picked)
		if not isDocked or not row:IsMouseOver() then
			row.remove:Hide()
		end
		local height = math.max(ROW_HEIGHT, (row.name:GetStringHeight() or 0) + 10)
		row:SetSize(width, height)
		row:SetPoint("TOPLEFT", 0, -y)
		row:Show()
		y = y + height
	end
	for i = #items + 1, #rows do
		rows[i].favoriteKey = nil
		rows[i]:Hide()
	end
	window.content:SetHeight(math.max(y, 1))
end

-------------------------------------------------------------------------------
-- The side panel
-------------------------------------------------------------------------------

local function BuildPanel()
	local panel = Pane(window)
	panel:SetWidth(PANEL_WIDTH)
	panel:SetPoint("TOPRIGHT", -SIDE, -66)
	panel:SetPoint("BOTTOMRIGHT", -SIDE, FOOTER)

	panel.icon = Icon(panel, 38)
	panel.icon:SetPoint("TOPLEFT", 12, -12)
	panel.name = Text(panel, "GameFontHighlight")
	panel.name:SetPoint("LEFT", panel.icon, "RIGHT", 10, 0)
	panel.name:SetWidth(PANEL_WIDTH - 72)
	panel.name:SetWordWrap(true)

	panel.qualityLabel = Text(panel, nil, GRAY)
	panel.qualityLabel:SetPoint("TOPLEFT", 12, -64)
	panel.qualityLabel:SetText("Quality")
	panel.quality = panel:CreateTexture(nil, "ARTWORK")
	panel.quality:SetSize(18, 18)
	panel.quality:SetPoint("RIGHT", panel, "TOPRIGHT", -12, -70)

	panel.charactersLabel = Text(panel, nil, GRAY)
	panel.charactersLabel:SetPoint("TOPLEFT", 12, -90)
	panel.charactersLabel:SetText("Favorite on")
	panel.scroll = CreateFrame("ScrollFrame", nil, panel, "ScrollFrameTemplate")
	panel.scroll:SetPoint("TOPLEFT", 1, -106)
	panel.scroll:SetPoint("BOTTOMRIGHT", -20, 42)
	if panel.scroll.ScrollBar then
		ns.Style("scrollBars", panel.scroll.ScrollBar)
	end
	panel.content = CreateFrame("Frame", nil, panel.scroll)
	panel.content:SetSize(PANEL_WIDTH - 21, 1)
	panel.scroll:SetScrollChild(panel.content)
	panel.characters = {}

	panel.note = Text(panel, nil, GRAY)
	panel.note:SetPoint("TOPLEFT", 12, -90)
	panel.note:SetWidth(PANEL_WIDTH - 24)
	panel.note:SetWordWrap(true)
	panel.note:SetSpacing(3)

	panel.action = Button(panel, "", PANEL_WIDTH - 24, function()
		if picked then
			ns.SetShared(picked, tab == "removed")
		end
	end)
	panel.action:SetPoint("BOTTOM", 0, 12)
	return panel
end

local function MakeCharacter(parent)
	local row = CreateFrame("Frame", nil, parent)
	row:EnableMouse(true)
	row.name = Text(row)
	row.name:SetPoint("TOPLEFT", 11, -5)
	row.realm = Text(row, nil, GRAY)
	row.realm:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -2)
	row.realm:SetWidth(PANEL_WIDTH - 21 - 11 - 42)
	row.realm:SetWordWrap(true)
	row.switch = Switch(row, function()
		return row.character ~= nil and picked ~= nil and ns.IsWantedBy(picked, row.character)
	end, function(on)
		ns.SetWantedBy(picked, row.character, on)
	end)
	row.switch:SetPoint("RIGHT", -4, 0)
	Tooltip(row, "Favorite on this character", "A change reaches the character when it next opens the Auction House. Characters show up here once you log in on them with MarketKeeper.")
	return row
end

-- A switch for each character, for the item in the side panel
local function PaintCharacters()
	local panel = window.panel
	local characters = ns.Characters()
	local y = 0
	for i, character in ipairs(characters) do
		local row = panel.characters[i]
		if not row then
			row = MakeCharacter(panel.content)
			panel.characters[i] = row
		end
		row.character = character.guid
		row.name:SetText(character.name)
		local color = C_ClassColor.GetClassColor(character.class)
		if color then
			row.name:SetTextColor(color:GetRGB())
		end
		row.realm:SetText(character.realm)
		row.switch.Paint()
		local height = 24 + (row.realm:GetStringHeight() or 12)
		row:SetSize(PANEL_WIDTH - 21, height)
		row:SetPoint("TOPLEFT", 0, -y)
		row:Show()
		y = y + height
	end
	for i = #characters + 1, #panel.characters do
		panel.characters[i]:Hide()
	end
	panel.content:SetHeight(math.max(y, 1))
end

local function PaintPanel(item)
	local panel = window.panel
	for _, part in ipairs({ "icon", "name", "action" }) do
		panel[part]:SetShown(item ~= nil)
	end
	panel.qualityLabel:SetShown(item ~= nil and item.quality ~= nil)
	ShowQuality(panel.quality, item and item.quality)
	panel.note:SetShown(item ~= nil and tab == "removed")
	panel.charactersLabel:SetShown(item ~= nil and tab == "favorites")
	panel.scroll:SetShown(item ~= nil and tab == "favorites")
	if not item then
		return
	end

	panel.icon:SetTexture(item.icon)
	panel.name:SetText(item.name)
	if tab == "removed" then
		panel.note:SetText("Your characters lose this star when they next open the Auction House. Put it back to share it again.")
		panel.action:SetText("Put back")
	else
		PaintCharacters()
		panel.action:SetText("Remove everywhere")
	end
end

-------------------------------------------------------------------------------
-- The options
-------------------------------------------------------------------------------

local function OptionRow(pane, index, label, explanation)
	local row = CreateFrame("Frame", nil, pane)
	row:SetPoint("TOPLEFT", 1, -6 - (index - 1) * 32)
	row:SetPoint("RIGHT", -1, 0)
	row:SetHeight(32)
	row:EnableMouse(true)
	local name = Text(row)
	name:SetPoint("LEFT", 10, 0)
	name:SetText(label)
	Tooltip(row, label, explanation)
	return row
end

-- What the options are, for our own window and for the page in LimoUI
local DOCK = {
	type = "switch",
	name = "Button on the Auction House",
	tooltip = "A button at the right edge of the Auction House that opens your shared favorites beside it.",
	get = function()
		return ns.db.dockButton
	end,
	set = function(on)
		ns.db.dockButton = on
		if dockButton then
			dockButton:SetShown(on)
		end
	end,
}
local MINIMAP = {
	type = "switch",
	name = "Minimap button",
	tooltip = "Click it to open MarketKeeper, right-click it for these options, and drag it to move it.",
	get = function()
		return ns.db.minimap.shown
	end,
	set = function(on)
		ns.db.minimap.shown = on
		ns.UpdateMinimapButton()
	end,
}
local MATCH = {
	type = "switch",
	name = "Match EllesmereUI",
	tooltip = "Turn this off for the game's standard look. Needs a reload.",
	reload = true, -- LimoUI then offers the reload
	get = function()
		return ns.db.matchEllesmereUI
	end,
	set = function(on)
		ns.db.matchEllesmereUI = on
	end,
}
local PURGE = {
	type = "button",
	name = "Remove all shared favorites",
	tooltip = "Takes the stars off on all your characters. Asks you first.",
	text = "Remove all",
	width = 90,
	onClick = function()
		StaticPopup_Show("MARKETKEEPER_PURGE")
	end,
}
local NEWS = {
	type = "button",
	name = "What's new",
	tooltip = "The release notes.",
	text = "Release notes",
	width = 110,
	onClick = function()
		ns.ToggleNews()
	end,
}

local TRACK = {
	type = "switch",
	name = "Also track starred favorites",
	tooltip = "Tracks the price of every shared favorite. Off: only the items you choose are tracked.",
	get = function()
		return ns.db.trackFavorites
	end,
	set = function(on)
		ns.SetTrackFavorites(on)
	end,
}

local ALERTS = {
	type = "switch",
	name = "Price alerts",
	tooltip = "A chat message and a sound when a tracked item is cheaper than the price you set.",
	get = function()
		return ns.db.priceAlerts
	end,
	set = function(on)
		ns.db.priceAlerts = on
	end,
}

local pageOptions = { DOCK, MINIMAP, TRACK, ALERTS, PURGE, NEWS }
if EllesmereUI then
	table.insert(pageOptions, 5, MATCH)
end

-- LimoUI reads this when it opens the page. It needs nothing from LimoUI itself.
LimoUIPages = LimoUIPages or {}
LimoUIPages.MarketKeeper = {
	open = function()
		ns.Toggle()
	end,
	groups = { { title = "Options", options = pageOptions } },
}

local function BuildOptions()
	options = Window("MarketKeeperOptions", "MarketKeeper options", "DIALOG", 100)
	options:SetPoint("CENTER")
	local pane = Pane(options)
	pane:SetPoint("TOPLEFT", SIDE, -34)
	pane:SetPoint("BOTTOMRIGHT", -SIDE, 10)

	local count = 0
	local function Add(option, set)
		count = count + 1
		local row = OptionRow(pane, count, option.name, option.tooltip)
		local control
		if option.type == "switch" then
			control = Switch(row, option.get, set or option.set)
		else
			control = Button(row, option.text, option.width, option.onClick)
		end
		control:SetPoint("RIGHT", -10, 0)
		return control
	end

	options.dock = Add(DOCK)
	options.minimap = Add(MINIMAP)
	options.track = Add(TRACK)
	options.alerts = Add(ALERTS)
	if ns.hasEllesmereUI then
		options.match = Add(MATCH, ns.SetMatchEllesmereUI)
	end
	options.purge = Add(PURGE)
	options.news = Add(NEWS)

	options:SetSize(340, 56 + count * 32)
end

-- With LimoUI installed, the options are a page in its window.
function ns.ToggleOptions()
	if LimoUI_TogglePage then
		LimoUI_TogglePage("MarketKeeper") -- Also closes it again
		return
	end
	if options then
		options:SetShown(not options:IsShown())
	else
		BuildOptions()
	end
	if options:IsShown() then
		options:Raise()
	end
end

-------------------------------------------------------------------------------
-- The window
-------------------------------------------------------------------------------

local function PlaceWide()
	window:ClearAllPoints()
	if ns.db.left and ns.db.top then
		window:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", ns.db.left, ns.db.top)
	else
		window:SetPoint("CENTER")
	end
end

local function SetTab(key)
	tab = key
	isDetail = false
	window.scroll:SetVerticalScroll(0)
	ns.Refresh()
end

local function Build()
	window = Window("MarketKeeperWindow", "MarketKeeper", "HIGH", 200)
	window:SetScript("OnDragStart", function(self)
		if not isDocked then
			self:StartMoving()
		end
	end)
	window:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		if not isDocked and self:GetLeft() then
			ns.db.left, ns.db.top = self:GetLeft(), self:GetTop()
			PlaceWide()
		end
	end)
	window:SetScript("OnHide", ns.Undock)
	ns.window = window

	-- Tabs. The line under the open one is for the EllesmereUI look.
	window.tabs = {}
	for i, key in ipairs({ "favorites", "removed", "tracked" }) do
		local button = Button(window, "", 104, function()
			SetTab(key)
		end)
		button:SetHeight(24)
		button:SetPoint("TOPLEFT", SIDE + (i - 1) * 108, -34)
		local holder = CreateFrame("Frame", nil, button)
		holder:SetAllPoints()
		button.line = holder:CreateTexture(nil, "OVERLAY")
		button.line:SetPoint("BOTTOMLEFT", 1, 0)
		button.line:SetPoint("BOTTOMRIGHT", -1, 0)
		button.line:SetHeight(2)
		ns.WithAccent(function(r, g, b)
			button.line:SetColorTexture(r, g, b)
		end)
		window.tabs[key] = button
	end

	window.search = CreateFrame("EditBox", nil, window, "SearchBoxTemplate")
	window.search:SetSize(140, 22)
	window.search:SetPoint("TOPLEFT", SIDE + 334, -35)
	window.search:SetAutoFocus(false)
	window.search:HookScript("OnTextChanged", function()
		window.scroll:SetVerticalScroll(0)
		ns.Refresh()
	end)
	ns.Style("searches", window.search)

	local cog = CreateFrame("Button", nil, window)
	cog:SetSize(16, 16)
	cog:SetPoint("TOPRIGHT", -SIDE - 4, -38)
	local picture = cog:CreateTexture(nil, "ARTWORK")
	picture:SetTexture(ns.MEDIA .. "options.png")
	picture:SetAllPoints()
	cog:SetScript("OnClick", ns.ToggleOptions)
	window.cog = cog
	Tooltip(cog, "Options")

	window.sync = Switch(window, function()
		return ns.db.enabled
	end, ns.SetEnabled)
	window.syncLabel = Text(window)
	window.syncLabel:SetText("Sync favorites")

	window.pane = Pane(window)
	window.count = Text(window.pane, nil, GRAY)
	window.count:SetPoint("TOPLEFT", 10, -8)
	local line = window.pane:CreateTexture(nil, "ARTWORK")
	line:SetColorTexture(1, 1, 1, 0.12)
	line:SetPoint("TOPLEFT", 1, -HEADER_HEIGHT)
	line:SetPoint("TOPRIGHT", -1, -HEADER_HEIGHT)
	line:SetHeight(1)
	window.empty = Text(window.pane, nil, GRAY)
	window.empty:SetPoint("TOPLEFT", 10, -HEADER_HEIGHT - 10)
	window.empty:SetPoint("RIGHT", -10, 0)
	window.empty:SetWordWrap(true)

	window.scroll = CreateFrame("ScrollFrame", nil, window.pane, "ScrollFrameTemplate")
	window.scroll:SetPoint("TOPLEFT", 1, -HEADER_HEIGHT - 2)
	window.scroll:SetPoint("BOTTOMRIGHT", -20, 3)
	if window.scroll.ScrollBar then
		ns.Style("scrollBars", window.scroll.ScrollBar)
	end
	window.content = CreateFrame("Frame", nil, window.scroll)
	window.content:SetSize(1, 1)
	window.scroll:SetScrollChild(window.content)

	window.panel = BuildPanel()

	window.syncNow = Button(window, "Sync now", 90, ns.SyncManually)
	window.syncNow:SetPoint("BOTTOMRIGHT", -SIDE, 8)
	window.capture = Button(window, "Capture visible", 120, ns.CaptureCurrentResults)
	window.capture:SetPoint("RIGHT", window.syncNow, "LEFT", -6, 0)
	Tooltip(window.capture, "Capture visible", "Shares the favorites in the results that the Auction House shows now.")
	window.state = Text(window, nil, GRAY)
	window.state:SetPoint("BOTTOMLEFT", 12, 13)
	ns.BuildTrackPanel(window, { Text = Text, Button = Button, Pane = Pane, Icon = Icon }, PANEL_WIDTH)
	local back = Button(window.trackPanel, "Back", 80, function()
		isDetail = false
		ns.Refresh()
	end)
	back:SetPoint("BOTTOMLEFT", 12, 12)
	window.trackPanel.back = back
	window:Hide()
end

local function Shape()
	window:SetSize(isDocked and DOCKED_WIDTH or WIDE_WIDTH, isDocked and AuctionHouseFrame:GetHeight() or WIDE_HEIGHT)
	-- Docked, there is no room for the Removed tab.
	local x = SIDE
	for _, key in ipairs({ "favorites", "removed", "tracked" }) do
		local button = window.tabs[key]
		local width = isDocked and (DOCKED_WIDTH - 2 * SIDE - 4) / 2 or 104
		button:SetShown(not isDocked or key ~= "removed")
		if button:IsShown() then
			button:SetWidth(width)
			button:ClearAllPoints()
			button:SetPoint("TOPLEFT", x, -34)
			x = x + width + 4
		end
	end
	window.trackPanel:ClearAllPoints()
	if isDocked then
		window.trackPanel:SetPoint("TOPLEFT", SIDE, -92)
		window.trackPanel:SetPoint("BOTTOMRIGHT", -SIDE, FOOTER)
	else
		window.trackPanel:SetAllPoints(window.panel)
	end
	window.search:SetShown(not isDocked)
	window.panel:SetShown(not isDocked)
	window.state:SetShown(not isDocked)

	window.sync:ClearAllPoints()
	window.syncLabel:ClearAllPoints()
	window.pane:ClearAllPoints()
	window.cog:ClearAllPoints()
	window.cog:SetPoint("TOPRIGHT", -SIDE - 4, isDocked and -66 or -38)
	window.pane:SetPoint("TOPLEFT", SIDE, isDocked and -92 or -66)
	if isDocked then
		window.sync:SetPoint("TOPLEFT", 12, -66)
		window.syncLabel:SetPoint("LEFT", window.sync, "RIGHT", 8, 0)
		window.pane:SetPoint("BOTTOMRIGHT", -SIDE, FOOTER)
	else
		window.syncLabel:SetPoint("TOPRIGHT", -36, -40)
		window.sync:SetPoint("RIGHT", window.syncLabel, "LEFT", -8, 0)
		window.pane:SetPoint("BOTTOMRIGHT", window.panel, "BOTTOMLEFT", -SIDE, 0)
	end
end

local function Open(docked)
	if not window then
		Build()
	end
	isDocked = docked
	isDetail = false
	if docked and tab == "removed" then
		tab = "favorites"
	end
	Shape()
	if docked then
		ns.Dock(window)
	else
		ns.Undock()
		PlaceWide()
	end
	window.scroll:SetVerticalScroll(0)
	window:Show()
	window:Raise()
	ns.Refresh()
end

function ns.IsOpen()
	return window ~= nil and window:IsShown()
end

-- Draws everything again. Does nothing while the window is closed.
function ns.Refresh()
	if not ns.IsOpen() then
		return
	end
	window.sync.Paint()
	local isTracked = tab == "tracked"
	local tracked = TrackedList()
	window.panel:SetShown(not isDocked and not isTracked)
	window.drop:SetShown(isTracked)
	window.priceHeader:SetShown(isTracked)
	window.priceHeader:ClearAllPoints()
	window.priceHeader:SetPoint("TOPRIGHT", isDocked and -26 or -74, -8)
	window.changeHeader:SetShown(isTracked and not isDocked)
	window.check:SetShown(isTracked)
	window.export:SetShown(isTracked and ns.CanMakeShoppingList())
	window.check:SetEnabled(ns.IsAuctionHouseOpen())
	window.syncNow:SetShown(not isTracked)
	window.capture:SetShown(not isTracked)
	window.scroll:SetPoint("BOTTOMRIGHT", -20, isTracked and 44 or 3)

	local all = ReadItems(isTracked and tracked or ns.db[tab])
	local search = isDocked and "" or (window.search:GetText() or ""):trim():lower()
	local items, chosen = {}, nil
	for _, item in ipairs(all) do
		if search == "" or item.name:lower():find(search, 1, true) then
			table.insert(items, item)
			if item.key == picked then
				chosen = item
			end
		end
	end
	-- The panel of the docked view closes when its item is no longer tracked.
	isDetail = isDetail and isDocked and isTracked and chosen ~= nil
	window.trackPanel:SetShown(isTracked and (not isDocked or isDetail))
	window.pane:SetShown(not isDetail)
	if isDetail then
		ns.PaintTrackPanel(chosen, true)
	elseif not isDocked then
		chosen = chosen or items[1]
		picked = chosen and chosen.key
		if isTracked then
			ns.PaintTrackPanel(chosen)
		else
			PaintPanel(chosen)
		end
	end
	PaintList(items)

	local shared, removed = 0, 0
	for _ in pairs(ns.db.favorites) do
		shared = shared + 1
	end
	for _ in pairs(ns.db.removed) do
		removed = removed + 1
	end
	window.tabs.favorites:SetText(("Shared (%d)"):format(shared))
	window.tabs.removed:SetText(("Removed (%d)"):format(removed))
	local trackedCount, below = 0, 0
	for itemID in pairs(ns.TrackedItems()) do
		trackedCount = trackedCount + 1
		below = below + (ns.IsBelowAlert(itemID) and 1 or 0)
	end
	window.tabs.tracked:SetText(("Tracked (%d)"):format(trackedCount))
	if not isTracked then
		window.state:SetText(ns.SyncState())
	elseif below > 0 then
		window.state:SetText(below == 1 and "1 item is below your price" or ("%d items are below your price"):format(below))
	else
		window.state:SetText("Prices update at the Auction House")
	end
	-- The open tab has a line with EllesmereUI. In the standard look it stays
	-- lit, with white text.
	local hasLine = ns.HasEllesmereLook()
	for key, button in pairs(window.tabs) do
		local isOpen = key == tab
		button.line:SetShown(hasLine and isOpen)
		if not hasLine and isOpen then
			button:LockHighlight()
			button:SetNormalFontObject("GameFontHighlight")
		else
			button:UnlockHighlight()
			if not hasLine then
				button:SetNormalFontObject("GameFontNormal")
			end
		end
	end
	if not isDocked or isTracked then
		window.count:SetText("Item")
	else
		window.count:SetText(("%d shared favorites"):format(shared))
	end

	window.empty:SetShown(#items == 0)
	if #all > 0 then
		window.empty:SetText("Nothing matches your search.")
	elseif isTracked then
		window.empty:SetText("Nothing tracked yet. Drag an item onto the box below, or use Track price on its page at the Auction House.")
	elseif tab == "removed" then
		window.empty:SetText("Nothing removed.")
	else
		window.empty:SetText("No shared favorites yet. Star items in the Auction House, or show your favorites there and use Capture visible.")
	end
end

-- Clicking again on what opened a view closes it.
function ns.Toggle()
	if ns.IsOpen() and not isDocked then
		window:Hide()
	else
		Open(false)
	end
end

function ns.ToggleDocked()
	if ns.IsOpen() and isDocked then
		window:Hide()
	else
		Open(true)
	end
end

-------------------------------------------------------------------------------
-- At the Auction House
-------------------------------------------------------------------------------

function ns.AddDockButton()
	dockButton = ns.AddTab(ns.ToggleDocked)
	Tooltip(dockButton, "MarketKeeper", "Shows your shared favorites beside the Auction House.")
	-- Other addons add their tabs after this one.
	local wait = 0
	dockButton:HookScript("OnUpdate", function(_, elapsed)
		wait = wait - elapsed
		if wait <= 0 then
			wait = 0.25
			ns.PlaceTab()
		end
	end)
	dockButton:SetShown(ns.db.dockButton)
	ns.dockButton = dockButton
end

function ns.OnAuctionHouseClosed()
	if ns.IsOpen() and isDocked then
		window:Hide()
	end
	ns.Refresh()
end
