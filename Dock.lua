-- The tab at the edge of the Auction House, and the place of the docked view.
--
-- Profession Shopping List and AllTheThings share a thin bar at that edge that
-- holds the tabs. Who opens a panel closes the one that is open, and moves the bar
-- to the outer edge of its own panel, so that all the tabs are pushed out.
-- MarketKeeper joins in. The names here are theirs.
local _, ns = ...

local TAB_X, TAB_TOP = -2, 52 -- Where the first tab of the bar goes
local TAB_GAP = 3
local MIN_SIZE = 8 -- Smaller frames only hold others
local DEPTH = 3 -- How deep other addons nest their tabs in the Auction House

-- The places in the bar that others always take
local TAKEN = { [1] = "AllTheThings", [2] = "ProfessionShoppingList" }

local tab
local index -- Our place in the bar

local function MoveBar(panel)
	local bar = AuctionHouseFrameTabSideBar
	bar:ClearAllPoints()
	bar:SetPoint("TOPLEFT", panel, "TOPRIGHT")
	bar:SetPoint("BOTTOMLEFT", panel, "BOTTOMRIGHT")
end

-- Whoever comes first makes the bar.
local function GetBar()
	if not AuctionHouseFrameTabSideBar then
		AuctionHouseFrameTabSideBar = CreateFrame("Frame", nil, AuctionHouseFrame)
		AuctionHouseFrameTabSideBar:SetWidth(1)
		AuctionHouseFrameTabSideBar.Tabs = {}
		AuctionHouseFrameTabSideBar.selTab = 0 -- The open one
		MoveBar(AuctionHouseFrame)
	end
	return AuctionHouseFrameTabSideBar
end

-- In screen pixels, because frames can have different scales
local function ReadRect(frame)
	local left, bottom, width, height = frame:GetRect()
	if left then
		local scale = frame:GetEffectiveScale()
		return {
			left = left * scale,
			right = (left + width) * scale,
			bottom = bottom * scale,
			top = (bottom + height) * scale,
		}
	end
end

-- What other addons show at the edge where our tab goes
local function FindTabs(found, parent, edge, width, depth)
	for _, child in ipairs({ parent:GetChildren() }) do
		if child ~= tab and child ~= ns.window and not child:IsForbidden() and child:IsVisible() then
			local rect = ReadRect(child)
			if
				rect
				and rect.right - rect.left >= MIN_SIZE
				and rect.top - rect.bottom >= MIN_SIZE
				and rect.right > edge.right + 1
				and rect.left > edge.right - 20
				and rect.left < edge.right + width
			then
				table.insert(found, rect)
			end
			if depth > 1 then
				FindTabs(found, child, edge, width, depth - 1)
			end
		end
	end
end

-- The highest free spot in the bar. Others add their tabs after ours, so this runs
-- again and again while the Auction House is open.
function ns.PlaceTab()
	local bar = GetBar()
	local edge = ReadRect(bar)
	if not edge then
		return
	end
	local scale = tab:GetEffectiveScale()
	local height = tab:GetHeight() * scale
	local found = {}
	FindTabs(found, AuctionHouseFrame, edge, tab:GetWidth() * scale, DEPTH)
	table.sort(found, function(a, b)
		return a.top > b.top
	end)
	local top = edge.top - TAB_TOP * scale
	for _, rect in ipairs(found) do
		if top > rect.bottom and top - height < rect.top then
			top = rect.bottom - TAB_GAP * scale
		end
	end
	if top - height < edge.bottom then
		top = edge.top - TAB_TOP * scale -- No room at all
	end
	local y = (top - edge.top) / scale
	if tab.y ~= y then
		tab.y = y
		tab:ClearAllPoints()
		tab:SetPoint("TOPLEFT", bar, "TOPRIGHT", TAB_X, y)
	end
end

function ns.AddTab(onToggle)
	local bar = GetBar()
	index = 1
	while bar.Tabs[index] or (TAKEN[index] and C_AddOns.IsAddOnLoaded(TAKEN[index])) do
		index = index + 1
	end
	-- The game's own side tab
	tab = CreateFrame("Frame", nil, bar, "LargeSideTabButtonTemplate")
	bar.Tabs[index] = tab
	tab.Icon:SetTexture(ns.MEDIA .. "star.png")
	tab.Icon:SetSize(24, 24)
	tab.tooltipText = "MarketKeeper"
	tab:SetChecked(false)
	tab:SetCustomOnMouseUpHandler(function(_, button, upInside)
		if button == nil then
			-- Another addon presses the open tab to close it.
			if bar.selTab == index then
				onToggle()
			end
		elseif button == "LeftButton" and upInside then
			onToggle()
		end
	end)
	ns.PlaceTab()
	return tab
end

-- Puts the window at the edge of the Auction House, and the tabs at its other side.
function ns.Dock(window)
	local bar = GetBar()
	local open = bar.selTab ~= index and bar.Tabs[bar.selTab]
	if open then
		open:GetScript("OnMouseUp")(open)
	end
	window:ClearAllPoints()
	window:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT")
	bar.selTab = index
	MoveBar(window)
	tab:SetChecked(true)
	ns.PlaceTab()
end

function ns.Undock()
	local bar = AuctionHouseFrameTabSideBar
	if index and bar and bar.selTab == index then
		bar.selTab = 0
		MoveBar(AuctionHouseFrame)
		tab:SetChecked(false)
		ns.PlaceTab()
	end
end
