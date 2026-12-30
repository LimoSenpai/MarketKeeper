-- The Tracked tab of the window: its columns, the place to drop items on, and the
-- panel at the side with the price graph and the alert.
local _, ns = ...

local RANGES = { 7, 14, 30 }
local GRAPH_HEIGHT = 90
local GRAY, WHITE = { 0.65, 0.65, 0.65 }, { 1, 1, 1 }
local GOLD, RED, GREEN = { 1, 0.82, 0 }, { 1, 0.54, 0.5 }, { 0.49, 0.88, 0.54 }

local ui -- The small parts of Window.lua
local panel, drop
local shown -- The item in the panel

local function Seen(seenAt)
	local days = math.floor(GetServerTime() / 86400) - math.floor(seenAt / 86400)
	if days <= 0 then
		return "today, " .. date("%H:%M", seenAt)
	end
	return days == 1 and "yesterday" or ("%d days ago"):format(days)
end

-- A label with its value at the right
local function Line(y, label)
	local name = ui.Text(panel, nil, GRAY)
	name:SetPoint("TOPLEFT", 12, y)
	name:SetText(label)
	local value = ui.Text(panel)
	value:SetPoint("TOPRIGHT", -12, y)
	value:SetJustifyH("RIGHT")
	return value, name
end

local function TakeCursorItem()
	local kind, itemID = GetCursorInfo()
	if kind == "item" then
		ClearCursor()
		ns.SetTracked(itemID, true)
	end
end

local function DrawGraph(itemID)
	local graph = panel.graph
	local days = ns.db.graphRange
	local points = ns.PriceHistory(itemID, days)
	local below = ns.db.alerts[itemID]
	local width = graph.width

	local low, high
	for _, point in ipairs(points) do
		low = math.min(low or point.price, point.price)
		high = math.max(high or point.price, point.price)
	end
	if low and below then
		low, high = math.min(low, below), math.max(high, below)
	end

	local first = math.floor(GetServerTime() / 86400) - days + 1
	local function Place(day, price)
		local x = 6 + (day - first) / (days - 1) * (width - 12)
		local share = high > low and (price - low) / (high - low) or 0.5
		return x, 8 + share * (GRAPH_HEIGHT - 16)
	end

	local r, g, b = ns.Accent()
	for i, point in ipairs(points) do
		local x, y = Place(point.day, point.price)
		local dot = graph.dots[i] or graph:CreateTexture(nil, "OVERLAY")
		graph.dots[i] = dot
		dot:SetColorTexture(1, 1, 1, 1)
		dot:SetSize(3, 3)
		dot:ClearAllPoints()
		dot:SetPoint("CENTER", graph, "BOTTOMLEFT", x, y)
		dot:Show()
		local before = points[i - 1]
		if before then
			local line = graph.lines[i - 1] or graph:CreateLine(nil, "ARTWORK")
			graph.lines[i - 1] = line
			local fromX, fromY = Place(before.day, before.price)
			line:SetThickness(2)
			line:SetColorTexture(r, g, b, 1)
			line:SetStartPoint("BOTTOMLEFT", graph, fromX, fromY)
			line:SetEndPoint("BOTTOMLEFT", graph, x, y)
			line:Show()
		end
	end
	for i = #points + 1, #graph.dots do
		graph.dots[i]:Hide()
	end
	for i = math.max(#points, 1), #graph.lines do
		graph.lines[i]:Hide()
	end

	graph.alert:SetShown(low ~= nil and below ~= nil)
	if low and below then
		local _, y = Place(first, below)
		graph.alert:ClearAllPoints()
		graph.alert:SetPoint("LEFT", graph, "BOTTOMLEFT", 1, y)
		graph.alert:SetPoint("RIGHT", graph, "BOTTOMRIGHT", -1, y)
	end
	graph.empty:SetShown(#points == 0)

	local lowest, sum = nil, 0
	for _, point in ipairs(points) do
		lowest = math.min(lowest or point.price, point.price)
		sum = sum + point.price
	end
	panel.lowest:SetText(lowest and ns.FormatMoney(lowest) or "-")
	panel.average:SetText(lowest and ns.FormatMoney(math.floor(sum / #points)) or "-")
end

local function PaintRanges()
	local hasLine = ns.HasEllesmereLook()
	for days, button in pairs(panel.ranges) do
		local isOpen = days == ns.db.graphRange
		button.line:SetShown(hasLine and isOpen)
		if not hasLine then
			if isOpen then
				button:LockHighlight()
				button:SetNormalFontObject("GameFontHighlightSmall")
			else
				button:UnlockHighlight()
				button:SetNormalFontObject("GameFontNormalSmall")
			end
		end
	end
end

function ns.BuildTrackPanel(window, parts, width)
	ui = parts
	panel = ui.Pane(window)
	panel:SetAllPoints(window.panel)
	window.trackPanel = panel

	panel.icon = ui.Icon(panel, 38)
	panel.icon:SetPoint("TOPLEFT", 12, -12)
	panel.name = ui.Text(panel, "GameFontHighlight")
	panel.name:SetPoint("LEFT", panel.icon, "RIGHT", 10, 0)
	panel.name:SetWidth(width - 72)
	panel.name:SetWordWrap(true)

	panel.price, panel.priceLabel = Line(-62, "Last price")
	panel.seen, panel.seenLabel = Line(-80, "Seen")

	panel.historyLabel = ui.Text(panel, nil, GRAY)
	panel.historyLabel:SetPoint("TOPLEFT", 12, -104)
	panel.historyLabel:SetText("History")
	panel.ranges = {}
	for i, days in ipairs(RANGES) do
		local button = ui.Button(panel, days .. "d", 40, function()
			ns.db.graphRange = days
			ns.Refresh()
		end)
		button:SetHeight(20)
		button:SetPoint("TOPRIGHT", -12 - (#RANGES - i) * 43, -100)
		local holder = CreateFrame("Frame", nil, button)
		holder:SetAllPoints()
		button.line = holder:CreateTexture(nil, "OVERLAY")
		button.line:SetPoint("BOTTOMLEFT", 1, 0)
		button.line:SetPoint("BOTTOMRIGHT", -1, 0)
		button.line:SetHeight(2)
		ns.WithAccent(function(r, g, b)
			button.line:SetColorTexture(r, g, b)
		end)
		panel.ranges[days] = button
	end

	local graph = CreateFrame("Frame", nil, panel)
	panel.wideWidth, panel.dockedWidth = width - 24, 250
	graph.width = panel.wideWidth
	graph:SetSize(graph.width, GRAPH_HEIGHT)
	graph:SetPoint("TOPLEFT", 12, -126)
	local back = graph:CreateTexture(nil, "BACKGROUND")
	back:SetColorTexture(0, 0, 0, 0.4)
	back:SetAllPoints()
	graph.alert = graph:CreateTexture(nil, "BORDER")
	graph.alert:SetColorTexture(GREEN[1], GREEN[2], GREEN[3], 0.8)
	graph.alert:SetHeight(1)
	graph.empty = ui.Text(graph, nil, GRAY)
	graph.empty:SetPoint("CENTER")
	graph.empty:SetText("No prices yet")
	graph.dots, graph.lines = {}, {}
	panel.graph = graph

	panel.lowest, panel.lowestLabel = Line(-224, "Lowest")
	panel.average, panel.averageLabel = Line(-240, "Average")

	panel.belowLabel = ui.Text(panel)
	panel.belowLabel:SetPoint("TOPLEFT", 12, -266)
	panel.belowLabel:SetText("Alert below")
	panel.below = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
	panel.below:SetSize(84, 20)
	panel.below:SetPoint("TOPRIGHT", -12, -261)
	panel.below:SetAutoFocus(false)
	panel.below:SetJustifyH("RIGHT")
	ns.Style("searches", panel.below)
	local function Save(box)
		local itemID = box.itemID
		if not itemID then
			return
		end
		local text = (box:GetText() or ""):trim()
		local copper = ns.ParseMoney(text)
		if (copper or text == "") and copper ~= ns.db.alerts[itemID] then
			ns.SetAlert(itemID, copper)
		end
	end
	panel.below:SetScript("OnEnterPressed", function(self)
		Save(self)
		self:ClearFocus()
		ns.Refresh()
	end)
	panel.below:SetScript("OnEscapePressed", function(self)
		self.itemID = nil -- Leaves the price as it was
		self:ClearFocus()
		ns.Refresh()
	end)
	panel.below:SetScript("OnEditFocusLost", function(self)
		Save(self)
	end)

	panel.note = ui.Text(panel, nil, GRAY)
	panel.note:SetPoint("TOPLEFT", 12, -290)
	panel.note:SetWidth(width - 24)
	panel.note:SetWordWrap(true)
	panel.note:SetSpacing(3)

	panel.action = ui.Button(panel, "Stop tracking", width - 24, function()
		if shown then
			ns.SetTracked(shown, false)
		end
	end)
	panel.action:SetPoint("BOTTOM", 0, 12)

	drop = CreateFrame("Button", nil, window.pane)
	drop:SetPoint("BOTTOMLEFT", 8, 8)
	drop:SetPoint("BOTTOMRIGHT", -8, 8)
	drop:SetHeight(32)
	local fill = drop:CreateTexture(nil, "BACKGROUND")
	fill:SetColorTexture(1, 1, 1, 0.05)
	fill:SetAllPoints()
	local hover = drop:CreateTexture(nil, "HIGHLIGHT")
	hover:SetColorTexture(1, 1, 1, 0.08)
	hover:SetAllPoints()
	local hint = ui.Text(drop, nil, GRAY)
	hint:SetPoint("CENTER")
	hint:SetText("Drag an item here to track it")
	drop:SetScript("OnReceiveDrag", TakeCursorItem)
	drop:SetScript("OnClick", TakeCursorItem)
	window.drop = drop

	window.priceHeader = ui.Text(window.pane, nil, GRAY)
	window.priceHeader:SetPoint("TOPRIGHT", -74, -8)
	window.priceHeader:SetText("Price")
	window.changeHeader = ui.Text(window.pane, nil, GRAY)
	window.changeHeader:SetPoint("TOPRIGHT", -26, -8)
	window.changeHeader:SetText("7 days")

	window.check = ui.Button(window, "Check prices", 110, ns.CheckPrices)
	window.check:SetPoint("BOTTOMRIGHT", -8, 8)

	window.export = ui.Button(window, "Make shopping list", 140, ns.MakeShoppingList)
	window.export:SetPoint("RIGHT", window.check, "LEFT", -6, 0)
	window.export:HookScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText("Make shopping list", 1, 1, 1)
		GameTooltip:AddLine("Puts all tracked items in the Auctionator shopping list \"MarketKeeper\". A list of that name is replaced.", nil, nil, nil, true)
		GameTooltip:Show()
	end)
	window.export:HookScript("OnLeave", GameTooltip_Hide)
end

-- The price, the change and the mark for an alert, on a row of the list
function ns.PaintTrackRow(row, itemID, isNarrow)
	if not row.price then
		row.change = ui.Text(row)
		row.change:SetPoint("RIGHT", -6, 0)
		row.change:SetJustifyH("RIGHT")
		row.price = ui.Text(row, nil, GOLD)
		row.price:SetPoint("RIGHT", -54, 0)
		row.price:SetJustifyH("RIGHT")
		row.hit = row:CreateTexture(nil, "BORDER")
		row.hit:SetPoint("TOPLEFT")
		row.hit:SetPoint("BOTTOMLEFT")
		row.hit:SetWidth(3)
	end
	row.price:SetShown(itemID ~= nil)
	row.change:SetShown(itemID ~= nil and not isNarrow)
	row.hit:SetShown(itemID ~= nil and ns.IsBelowAlert(itemID))
	if not itemID then
		return
	end

	row.price:ClearAllPoints()
	row.price:SetPoint("RIGHT", isNarrow and -6 or -54, 0)
	local r, g, b = ns.Accent()
	row.hit:SetColorTexture(r, g, b, 1)
	local price = MarketKeeper.GetPrice(itemID)
	row.price:SetText(price and ns.FormatMoney(price) or "-")
	local change = ns.PriceChange(itemID)
	row.change:SetText(change and ("%+d%%"):format(change) or "-")
	row.change:SetTextColor(unpack(change and (change > 0 and RED or change < 0 and GREEN) or GRAY))
end

-- isDocked: the panel takes the whole narrow window, with a way back to the list.
function ns.PaintTrackPanel(item, isDocked)
	panel.graph.width = isDocked and panel.dockedWidth or panel.wideWidth
	panel.graph:SetWidth(panel.graph.width)
	panel.back:SetShown(isDocked == true)
	panel.action:SetWidth(isDocked and 160 or panel.wideWidth)
	panel.action:ClearAllPoints()
	if isDocked then
		panel.action:SetPoint("BOTTOMRIGHT", -12, 12)
	else
		panel.action:SetPoint("BOTTOM", 0, 12)
	end
	local itemID = item and item.itemID
	shown = itemID
	if panel.below.itemID ~= itemID and panel.below:HasFocus() then
		panel.below:ClearFocus() -- Saves what was typed for the item before
	end
	for _, part in ipairs({ "icon", "name", "price", "priceLabel", "seen", "seenLabel", "historyLabel", "graph",
		"lowest", "lowestLabel", "average", "averageLabel", "belowLabel", "below", "note", "action" }) do
		panel[part]:SetShown(item ~= nil)
	end
	for _, button in pairs(panel.ranges) do
		button:SetShown(item ~= nil)
	end
	if not item then
		panel.below.itemID = nil
		return
	end

	panel.icon:SetTexture(item.icon)
	panel.name:SetText(item.name)
	local price, seenAt = MarketKeeper.GetPrice(itemID)
	panel.price:SetText(price and ns.FormatMoney(price) or "-")
	panel.price:SetTextColor(unpack(price and GOLD or WHITE))
	panel.seen:SetText(seenAt and Seen(seenAt) or "never")
	PaintRanges()
	DrawGraph(itemID)

	-- Not while the player types into it
	if panel.below.itemID ~= itemID or not panel.below:HasFocus() then
		panel.below.itemID = itemID
		local below = ns.db.alerts[itemID]
		panel.below:SetText(below and ns.FormatMoney(below) or "")
	end
	local isFavorite = ns.IsTrackedAsFavorite(itemID)
	panel.note:SetText(isFavorite and "Tracked because it is a starred favorite."
		or "A chat message and a sound when the price is under this.")
	panel.action:SetShown(not isFavorite)
end
