-- The button at the edge of the minimap. It works like those of BiSmith and CraftWright.
local _, ns = ...

local BUTTON_SIZE = 31
local EDGE_GAP = 5 -- Between the edge of the minimap and the middle of the button

local button

-- EllesmereUI collects the buttons at the minimap and places them itself.
local function IsPlacedByEllesmereUI()
	return _EBS_ManagesAddonButton ~= nil and _EBS_ManagesAddonButton(button)
end

local function UpdatePosition()
	-- Other addons may also have moved the button into a window of their own.
	if button:GetParent() ~= Minimap or IsPlacedByEllesmereUI() then
		return
	end
	local angle = math.rad(ns.db.minimap.angle)
	local x, y = math.cos(angle), math.sin(angle)
	-- Addons that change the shape of the minimap provide this function.
	local shape = GetMinimapShape and GetMinimapShape() or "ROUND"
	if shape ~= "ROUND" then
		-- Push it out from the circle to the edge of the square.
		local scale = 1 / math.max(math.abs(x), math.abs(y))
		x, y = x * scale, y * scale
	end
	button:ClearAllPoints()
	button:SetPoint(
		"CENTER",
		Minimap,
		"CENTER",
		x * (Minimap:GetWidth() / 2 + EDGE_GAP),
		y * (Minimap:GetHeight() / 2 + EDGE_GAP)
	)
end

local function FollowCursor()
	local centerX, centerY = Minimap:GetCenter()
	local cursorX, cursorY = GetCursorPosition()
	local scale = Minimap:GetEffectiveScale()
	ns.db.minimap.angle = math.deg(math.atan2(cursorY / scale - centerY, cursorX / scale - centerX)) % 360
	UpdatePosition()
end

local function StopDragging(self)
	self:SetScript("OnUpdate", nil)
	self:UnlockHighlight()
end

local function OnDragStart(self)
	if IsPlacedByEllesmereUI() then
		return
	end
	GameTooltip:Hide()
	self:LockHighlight()
	self:SetScript("OnUpdate", FollowCursor)
end

-- A click on the minimap button, or on the entry in a data broker bar
function ns.LauncherClick(_, mouseButton)
	GameTooltip:Hide()
	if mouseButton == "RightButton" then
		ns.ToggleOptions()
	else
		ns.Toggle()
	end
end

function ns.AddLauncherTooltip(tooltip)
	tooltip:AddLine("Click: open or close the window")
	tooltip:AddLine("Right-click: open or close the options")
end

local function OnEnter(self)
	if self:GetScript("OnUpdate") then
		return -- Being dragged
	end
	GameTooltip:SetOwner(self, "ANCHOR_LEFT")
	GameTooltip:SetText("MarketKeeper", 1, 1, 1)
	ns.AddLauncherTooltip(GameTooltip)
	if not IsPlacedByEllesmereUI() then
		GameTooltip:AddLine("Drag: move this button")
	end
	GameTooltip:Show()
end

function ns.UpdateMinimapButton()
	local shown = ns.db.minimap.shown
	if shown then
		UpdatePosition()
	end
	button:SetShown(shown)
	if _EBS_RelayoutAddonButtons then
		_EBS_RelayoutAddonButtons()
	end
end

-- Also made while it is turned off, so that addons that look for minimap buttons
-- once after login already know it when it is turned on.
function ns.CreateMinimapButton()
	-- Those addons find it by its parent and name.
	button = CreateFrame("Button", "MarketKeeperMinimapButton", Minimap)
	button:Hide()
	button:SetSize(BUTTON_SIZE, BUTTON_SIZE)
	button:SetFrameStrata("MEDIUM")
	button:SetFrameLevel(8)
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button:RegisterForDrag("LeftButton")
	button:SetHighlightTexture(136477) -- UI-Minimap-ZoomButton-Highlight

	local background = button:CreateTexture(nil, "BACKGROUND")
	background:SetTexture(136467) -- UI-Minimap-Background
	background:SetSize(24, 24)
	background:SetPoint("CENTER")

	-- The star of icon.tga in a picture without the frame. Cropping it here is not
	-- enough, because EllesmereUI sets a crop of its own.
	button.icon = button:CreateTexture(nil, "ARTWORK")
	button.icon:SetTexture(ns.MEDIA .. "minimap.tga")
	button.icon:SetSize(18, 18)
	button.icon:SetPoint("CENTER")

	local border = button:CreateTexture(nil, "OVERLAY")
	border:SetTexture(136430) -- MiniMap-TrackingBorder
	border:SetSize(50, 50)
	border:SetPoint("TOPLEFT")

	button:SetScript("OnClick", ns.LauncherClick)
	button:SetScript("OnEnter", OnEnter)
	button:SetScript("OnLeave", GameTooltip_Hide)
	button:SetScript("OnDragStart", OnDragStart)
	button:SetScript("OnDragStop", StopDragging)
	button:SetScript("OnHide", StopDragging)
	Minimap:HookScript("OnSizeChanged", UpdatePosition)
	ns.UpdateMinimapButton()
end
