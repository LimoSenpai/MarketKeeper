-- Where the button and the docked view go beside the Auction House. Other addons
-- attach tabs and panels there too, and move them around, so this looks for a free
-- spot instead of using a fixed one. It never touches the frames of others.
local _, ns = ...

local GAP = 3
local TAB_GAP = -1 -- The button is a tab that sticks to the edge
local TAB_TOP = 52 -- How far below the top of the Auction House the first tab is
local MIN_SIZE = 8 -- Smaller frames only hold others
local DEPTH = 3 -- How deep other addons nest their tabs in the Auction House

-- Frames that float above windows for a moment don't take up space.
local FLOATING = { DIALOG = true, FULLSCREEN = true, FULLSCREEN_DIALOG = true, TOOLTIP = true }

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

local function IsUsable(frame, own)
	return not own[frame] and not frame:IsForbidden() and frame:IsVisible() and not FLOATING[frame:GetFrameStrata()]
end

local function AddIfBeside(blockers, frame, house)
	if frame:GetEffectiveAlpha() < 0.05 then
		return
	end
	local rect = ReadRect(frame)
	if
		rect
		and rect.right - rect.left >= MIN_SIZE
		and rect.top - rect.bottom >= MIN_SIZE
		and rect.right > house.right + 1
		and rect.left > house.right - 20
		and rect.top > house.bottom
		and rect.bottom < house.top
	then
		table.insert(blockers, rect)
	end
end

local function AddChildren(blockers, parent, house, own, depth)
	for _, child in ipairs({ parent:GetChildren() }) do
		if IsUsable(child, own) then
			AddIfBeside(blockers, child, house)
			if depth > 1 then
				AddChildren(blockers, child, house, own, depth - 1)
			end
		end
	end
end

local function IsAnchoredTo(frame, target)
	for i = 1, frame:GetNumPoints() do
		local _, relativeTo = frame:GetPoint(i)
		if relativeTo == target then
			return true
		end
	end
	return false
end

-- What others show at the right of the Auction House: tabs inside its frame, and
-- windows of their own that are anchored to it.
local function FindBlockers(house, own)
	local blockers = {}
	AddChildren(blockers, AuctionHouseFrame, house, own, DEPTH)
	for _, frame in ipairs({ UIParent:GetChildren() }) do
		-- The game keeps the position of some frames secret.
		pcall(function()
			if frame ~= AuctionHouseFrame and IsUsable(frame, own) and IsAnchoredTo(frame, AuctionHouseFrame) then
				AddIfBeside(blockers, frame, house)
				AddChildren(blockers, frame, house, own, 1)
			end
		end)
	end
	return blockers
end

local function IsFree(blockers, left, top, width, height)
	for _, rect in ipairs(blockers) do
		if left < rect.right - 2 and left + width > rect.left and top > rect.bottom and top - height < rect.top then
			return false
		end
	end
	return true
end

-- The free spot closest to the Auction House, and the highest one there
local function FindSpot(blockers, house, gap, width, height, firstTop, screenRight)
	local lefts, tops = { house.right + gap }, { firstTop }
	for _, rect in ipairs(blockers) do
		table.insert(lefts, rect.right + gap)
		table.insert(tops, rect.bottom - GAP)
	end
	table.sort(lefts)
	table.sort(tops, function(a, b)
		return a > b
	end)
	for _, left in ipairs(lefts) do
		if left >= house.right + gap and left + width <= screenRight then
			for _, top in ipairs(tops) do
				-- Half a pixel of rounding is fine
				if top <= firstTop and top - height >= house.bottom - 0.5 and IsFree(blockers, left, top, width, height) then
					return left, top
				end
			end
		end
	end
end

-- Anchored to the Auction House, so it follows when that is moved
local function Place(frame, house, left, top)
	local scale = frame:GetEffectiveScale()
	local x, y = (left - house.right) / scale, (top - house.top) / scale
	if frame.dockX ~= x or frame.dockY ~= y then
		frame.dockX, frame.dockY = x, y
		frame:ClearAllPoints()
		frame:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT", x, y)
	end
end

-- window is nil while the docked view is closed.
function ns.PlaceAtAuctionHouse(button, window)
	local house = ReadRect(AuctionHouseFrame)
	if not house then
		return
	end
	local own = { [button] = true }
	if ns.window then
		own[ns.window] = true
	end
	local screenRight = UIParent:GetRight() * UIParent:GetEffectiveScale()
	local blockers = FindBlockers(house, own)

	if window then
		local scale = window:GetEffectiveScale()
		local width, height = window:GetWidth() * scale, window:GetHeight() * scale
		local left = FindSpot(blockers, house, GAP, width, height, house.top, screenRight)
		if not left then
			-- No room at the right: at the left, or else over what is there
			left = house.left - GAP - width
			if left < 0 then
				left = math.max(house.right + GAP, 0)
				left = math.min(left, screenRight - width)
			end
		end
		Place(window, house, left, house.top)
		table.insert(blockers, { left = left, right = left + width, top = house.top, bottom = house.top - height })
	end

	local scale = button:GetEffectiveScale()
	local width, height = button:GetWidth() * scale, button:GetHeight() * scale
	local first = house.top - TAB_TOP * scale
	local left, top = FindSpot(blockers, house, TAB_GAP * scale, width, height, first, screenRight)
	Place(button, house, left or house.right + TAB_GAP * scale, top or first)
end
