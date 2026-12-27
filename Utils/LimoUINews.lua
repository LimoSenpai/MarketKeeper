-- The "What's new" window that the LimoUI addons share. Every addon ships a copy of this
-- file, and the newest copy that loads is used. Alone, an addon shows its own notes. If
-- several have been updated, there is one window with the list of them at its left.
--
-- Raise VERSION with every change to this file.
--
--   LimoUINews:Register({
--       name = 'CraftWright',
--       version = 'v1.1.0',
--       releases = releases,  -- The newest first: { version = 'v1.1.0',
--                             --   { group = 'new', id = 'x', icon = path, color = color }, ... }
--       text = function(key),     -- 'news.title' (with %s for the version), 'news.title.all',
--                                 -- 'news.older', 'news.newer', 'news.<group>', 'news.<id>'
--                                 -- and 'news.<id>.text'
--       markSeen = function(),    -- The player has closed the window
--       skin = function(window),  -- Optional, called each time the window is laid out
--   })
--   LimoUINews:Announce(name)       -- At login, if the addon has news. Waits for the others.
--   LimoUINews:Show(name, version)  -- The player asks for the notes of one addon.

local VERSION = 2

if LimoUINews and LimoUINews.VERSION >= VERSION then
    return
end
LimoUINews = LimoUINews or { addons = {}, pending = {} }
local News = LimoUINews
News.VERSION = VERSION

local GROUPS = { 'craftscan', 'new', 'improved', 'fixed', 'more' }
local ICONS = 'Interface\\Icons\\'
local GROUP_ICONS = {
    craftscan = ICONS .. 'INV_Letter_15',
    new = ICONS .. 'INV_Letter_15',
    improved = ICONS .. 'INV_Misc_Gear_01',
    fixed = ICONS .. 'INV_Misc_Wrench_01',
    more = ICONS .. 'INV_Misc_Wrench_01',
}
local YELLOW_R, YELLOW_G, YELLOW_B = 1, 0.82, 0 -- What is new

local WIDTH = 580
local LIST_WIDTH = 140
local MARGIN = 16
local STAGE_TOP = 38
local TEXT_TOP = 40 -- Of the details, inside the stage
local MIN_TEXT = 56 -- Leaves room for the icon
local HEADER_HEIGHT, ROW_HEIGHT, GROUP_GAP = 18, 20, 12
local ADDON_HEIGHT = 36
local FOOTER_HEIGHT = 34
local DELAY = 2 -- Seconds to wait for the other addons at login

local window = nil

local function CreateRow(parent, height)
    local row = CreateFrame('Button', nil, parent)
    row:SetHeight(height)
    row:RegisterForClicks('LeftButtonUp')
    row.Selected = row:CreateTexture(nil, 'BACKGROUND')
    row.Selected:SetAllPoints()
    row.Selected:SetColorTexture(1, 0.82, 0, 0.15)
    row.Selected:Hide()
    local highlight = row:CreateTexture(nil, 'HIGHLIGHT')
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.08)
    row.Label = row:CreateFontString(nil, 'ARTWORK', 'GameFontHighlight')
    row.Label:SetJustifyH('LEFT')
    row.Label:SetWordWrap(false)
    return row
end

local function CreateButton(parent, width)
    local button = CreateFrame('Button', nil, parent, 'UIPanelButtonTemplate')
    button:SetSize(width, 22)
    return button
end

local function CreateStage(parent)
    local stage = CreateFrame('Frame', nil, parent)
    stage:SetHeight(120)

    stage.Background = stage:CreateTexture(nil, 'BACKGROUND')
    stage.Background:SetAllPoints()
    stage.Background:SetColorTexture(0, 0, 0, 0.3)

    stage.NineSlice = CreateFrame('Frame', nil, stage, 'NineSlicePanelTemplate')
    stage.NineSlice:SetAllPoints()
    stage.NineSlice:SetFrameLevel(stage:GetFrameLevel())
    NineSliceUtil.ApplyLayoutByName(stage.NineSlice, 'InsetFrameTemplate')

    stage.Icon = stage:CreateTexture(nil, 'ARTWORK')
    stage.Icon:SetSize(64, 64)
    stage.Icon:SetPoint('LEFT', 16, 0)

    stage.Title = stage:CreateFontString(nil, 'ARTWORK', 'GameFontNormalLarge')
    stage.Title:SetPoint('TOPLEFT', 96, -14)
    stage.Title:SetPoint('RIGHT', stage, 'TOPRIGHT', -120, -22)
    stage.Title:SetJustifyH('LEFT')
    stage.Title:SetWordWrap(false)

    stage.Text = stage:CreateFontString(nil, 'ARTWORK', 'Number14FontWhite')
    stage.Text:SetPoint('TOPLEFT', 96, -40)
    stage.Text:SetWidth(436)
    stage.Text:SetJustifyH('LEFT')
    stage.Text:SetJustifyV('TOP')

    stage.Position = stage:CreateFontString(nil, 'ARTWORK', 'GameFontHighlightSmall')
    stage.Position:SetPoint('CENTER', stage, 'TOPRIGHT', -58, -21)
    stage.Position:SetWidth(44)

    stage.Back = CreateButton(stage, 24)
    stage.Back:SetPoint('TOPRIGHT', -84, -10)
    stage.Back:SetText('<')
    stage.Next = CreateButton(stage, 24)
    stage.Next:SetPoint('TOPRIGHT', -8, -10)
    stage.Next:SetText('>')
    return stage
end

local Window = {}

function Window:GetHeader(index)
    if not self.headers[index] then
        self.headers[index] = self:CreateFontString(nil, 'ARTWORK', 'GameFontNormal')
    end
    return self.headers[index]
end

function Window:GetRow(index)
    if not self.rows[index] then
        local row = CreateRow(self, ROW_HEIGHT)
        row.Label:SetPoint('LEFT', 8, 0)
        row.Label:SetPoint('RIGHT', -4, 0)
        row:SetScript('OnClick', function() self:Select(index) end)
        self.rows[index] = row
    end
    return self.rows[index]
end

function Window:GetAddonRow(index)
    if not self.addonRows[index] then
        local row = CreateRow(self, ADDON_HEIGHT)
        row.Label:SetPoint('TOPLEFT', 8, -5)
        row.Label:SetPoint('RIGHT', -4, 0)
        row.Version = row:CreateFontString(nil, 'ARTWORK', 'GameFontHighlightSmall')
        row.Version:SetPoint('TOPLEFT', row.Label, 'BOTTOMLEFT', 0, -2)
        row:SetScript('OnClick', function()
            PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
            self:ShowRelease(self.shown[index], 1)
        end)
        self.addonRows[index] = row
    end
    return self.addonRows[index]
end

-- A tinted box with a thin frame, behind the group that is new. Its textures are on a
-- frame of their own, since EllesmereUI clears the art of a window it has painted.
function Window:GetNewBox()
    if not self.NewBox then
        local box = CreateFrame('Frame', nil, self)
        box:SetFrameLevel(self:GetFrameLevel()) -- Below the rows
        local fill = box:CreateTexture(nil, 'BACKGROUND')
        fill:SetAllPoints()
        fill:SetColorTexture(YELLOW_R, YELLOW_G, YELLOW_B, 0.06)
        -- The frame is one screen pixel wide, whatever the scale, so it stays sharp.
        for _, side in ipairs({
            { 'TOPLEFT', 'TOPRIGHT' },
            { 'BOTTOMLEFT', 'BOTTOMRIGHT' },
            { 'TOPLEFT', 'BOTTOMLEFT', upright = true },
            { 'TOPRIGHT', 'BOTTOMRIGHT', upright = true },
        }) do
            local line = box:CreateTexture(nil, 'BORDER')
            line:SetColorTexture(YELLOW_R, YELLOW_G, YELLOW_B, 0.4)
            line:SetPoint(side[1])
            line:SetPoint(side[2])
            if side.upright then
                PixelUtil.SetWidth(line, 1, 1)
            else
                PixelUtil.SetHeight(line, 1, 1)
            end
        end
        self.NewBox = box
    end
    return self.NewBox
end

function Window:Select(index)
    -- Goes around, so 'Next' always does something.
    local count = #self.entries
    index = (index - 1) % count + 1
    self.selected = index

    local entry = self.entries[index]
    local text = self.addon.text
    local color = entry.color or HIGHLIGHT_FONT_COLOR
    local stage = self.Stage
    stage.Icon:SetTexture(entry.icon or GROUP_ICONS[entry.group])
    stage.Icon:SetVertexColor(color:GetRGB())
    stage.Title:SetText(text('news.' .. entry.id))
    stage.Text:SetText(text('news.' .. entry.id .. '.text'))
    stage.Position:SetText(string.format('%d / %d', index, count))

    for i = 1, count do
        self.rows[i].Selected:SetShown(i == index)
    end
end

-- The list of the addons, only when there is more than one. Returns the room it takes.
function Window:LayoutAddons()
    local many = #self.shown > 1
    for i, addon in ipairs(many and self.shown or {}) do
        local row = self:GetAddonRow(i)
        row:SetPoint('TOPLEFT', MARGIN, -(STAGE_TOP + (i - 1) * (ADDON_HEIGHT + 2)))
        row:SetWidth(LIST_WIDTH - 8)
        row.Label:SetText(addon.name)
        row.Version:SetText((addon.version:gsub('^v', '')))
        row.Selected:SetShown(addon == self.addon)
        row:Show()
    end
    for i = (many and #self.shown or 0) + 1, #self.addonRows do
        self.addonRows[i]:Hide()
    end
    return many and LIST_WIDTH or 0
end

function Window:ShowRelease(addon, index)
    self.addon = addon
    self.release = index
    local release = addon.releases[index]
    local text = addon.text

    local offset = self:LayoutAddons()
    self:SetWidth(WIDTH + offset)
    self:SetTitle(offset > 0 and text('news.title.all')
        or string.format(text('news.title'), (release.version:gsub('^v', ''))))

    local stage = self.Stage
    stage:ClearAllPoints()
    stage:SetPoint('TOPLEFT', MARGIN + offset, -STAGE_TOP)
    stage:SetPoint('TOPRIGHT', -MARGIN, -STAGE_TOP)

    self.Older:ClearAllPoints()
    self.Older:SetPoint('BOTTOMLEFT', MARGIN + offset, 12)
    self.Older:SetText(text('news.older'))
    self.Older:SetShown(addon.releases[index + 1] ~= nil)
    self.Newer:SetText(text('news.newer'))
    self.Newer:SetShown(addon.releases[index - 1] ~= nil)

    -- Sorted by group, so 'Next' follows the list from top to bottom.
    self.entries = {}
    local groups = {}
    for _, group in ipairs(GROUPS) do
        local first = #self.entries + 1
        for _, entry in ipairs(release) do
            if entry.group == group then
                table.insert(self.entries, entry)
            end
        end
        if #self.entries >= first then
            table.insert(groups, { name = group, first = first, last = #self.entries })
        end
    end

    -- The stage fits the longest text, so nothing moves when you pick another one.
    local textHeight = MIN_TEXT
    for _, entry in ipairs(self.entries) do
        stage.Text:SetText(text('news.' .. entry.id .. '.text'))
        textHeight = math.max(textHeight, stage.Text:GetStringHeight())
    end
    stage:SetHeight(TEXT_TOP + textHeight + 12)

    -- Two columns. Each group goes where there is more room.
    local top = STAGE_TOP + stage:GetHeight() + 14
    local width = (WIDTH - 3 * MARGIN) / 2
    local heights = { 0, 0 }
    local newBox = self:GetNewBox()
    newBox:Hide()
    for i, group in ipairs(groups) do
        local column = heights[1] <= heights[2] and 1 or 2
        local x = offset + MARGIN + (column - 1) * (width + MARGIN)
        local y = heights[column]

        local header = self:GetHeader(i)
        header.isNew = group.name == 'new'
        local inset = header.isNew and 4 or 0 -- Keeps the rows off the frame of the box
        header:ClearAllPoints()
        header:SetPoint('TOPLEFT', x + 8 + inset, -(top + y))
        header:SetText(text('news.' .. group.name))
        header:SetTextColor(YELLOW_R, YELLOW_G, YELLOW_B)
        header:Show()
        if header.isNew then
            newBox:ClearAllPoints()
            newBox:SetPoint('TOPLEFT', x, -(top + y - 7))
            newBox:SetSize(width, HEADER_HEIGHT + (group.last - group.first + 1) * ROW_HEIGHT + 12)
            newBox:Show()
        end
        y = y + HEADER_HEIGHT

        for entry = group.first, group.last do
            local row = self:GetRow(entry)
            row:ClearAllPoints()
            row:SetPoint('TOPLEFT', x + inset, -(top + y))
            row:SetWidth(width - 2 * inset)
            row.Label:SetText(text('news.' .. self.entries[entry].id))
            row:Show()
            y = y + ROW_HEIGHT
        end
        heights[column] = y + GROUP_GAP
    end
    for i = #groups + 1, #self.headers do
        self.headers[i]:Hide()
    end
    for i = #self.entries + 1, #self.rows do
        self.rows[i]:Hide()
    end

    local footer = #addon.releases > 1 and FOOTER_HEIGHT or 6
    local height = top + math.max(heights[1], heights[2]) + footer
    if offset > 0 then
        height = math.max(height, STAGE_TOP + #self.shown * (ADDON_HEIGHT + 2) + MARGIN)
    end
    self:SetHeight(height)
    self:Select(1)

    -- One addon paints the window, whoever is shown in it, for as long as the game runs.
    -- A second one would paint over it.
    for _, other in ipairs(self.shown) do
        self.painter = self.painter or other.skin
    end
    if self.painter then
        self.painter(self)
    end
end

local function GetWindow()
    if window then
        return window
    end
    window = CreateFrame('Frame', 'LimoUI_ReleaseNotes', UIParent, 'DefaultPanelFlatTemplate')
    Mixin(window, Window)
    window.headers, window.rows, window.addonRows, window.shown = {}, {}, {}, {}
    window:Hide()
    window:SetSize(WIDTH, 400)
    window:SetPoint('CENTER')
    window:SetFrameStrata('DIALOG')
    window:SetToplevel(true)
    window:SetClampedToScreen(true)
    window:EnableMouse(true)
    window:SetMovable(true)
    window:RegisterForDrag('LeftButton')
    window:SetScript('OnDragStart', window.StartMoving)
    window:SetScript('OnDragStop', window.StopMovingOrSizing)
    table.insert(UISpecialFrames, 'LimoUI_ReleaseNotes') -- Make 'esc' close the window

    window.ClosePanelButton = CreateFrame('Button', nil, window, 'UIPanelCloseButtonDefaultAnchors')
    window.Stage = CreateStage(window)
    window.Stage.Back:SetScript('OnClick', function() window:Select(window.selected - 1) end)
    window.Stage.Next:SetScript('OnClick', function() window:Select(window.selected + 1) end)
    window.Older = CreateButton(window, 130)
    window.Older:SetScript('OnClick', function() window:ShowRelease(window.addon, window.release + 1) end)
    window.Newer = CreateButton(window, 130)
    window.Newer:SetPoint('BOTTOMRIGHT', -MARGIN, 12)
    window.Newer:SetScript('OnClick', function() window:ShowRelease(window.addon, window.release - 1) end)

    window:SetScript('OnShow', window.Raise) -- In front of our other windows
    window:SetScript('OnHide', function(self)
        -- Everything that was listed counts as seen.
        for _, addon in ipairs(self.shown) do
            addon.markSeen()
        end
        self.shown = {}
    end)
    return window
end

local function Contains(list, value)
    for _, item in ipairs(list) do
        if item == value then
            return true
        end
    end
    return false
end

local function ReleaseIndex(addon, version)
    for i, release in ipairs(addon.releases) do
        if release.version == version then
            return i
        end
    end
    return 1
end

function News:Register(addon)
    self.addons[addon.name] = addon
end

-- Opens one window for every addon that has announced itself, in the order of their names.
function News:Flush()
    self.waiting = false
    if not next(self.pending) then
        return
    end
    local frame = GetWindow()
    local open = frame:IsShown()
    for name in pairs(self.pending) do
        if not Contains(frame.shown, self.addons[name]) then
            table.insert(frame.shown, self.addons[name])
        end
    end
    self.pending = {}
    table.sort(frame.shown, function(a, b) return a.name < b.name end)

    if open then
        frame:ShowRelease(frame.addon, frame.release) -- A late one joins the list
    else
        frame:ShowRelease(frame.shown[1], 1)
        frame:Show()
    end
end

function News:Announce(name)
    self.pending[name] = true
    if not self.waiting then
        self.waiting = true
        C_Timer.After(DELAY, function() News:Flush() end)
    end
end

function News:Show(name, version)
    local addon = self.addons[name]
    local frame = GetWindow()
    if not (frame:IsShown() and Contains(frame.shown, addon)) then
        frame:Hide() -- Marks what was listed as seen
        frame.shown = { addon }
    end
    frame:ShowRelease(addon, ReleaseIndex(addon, version))
    frame:Show()
    frame:Raise()
end

function News:IsShowing(name)
    return window ~= nil and window:IsShown() and window.addon.name == name
end

function News:Hide()
    if window then
        window:Hide()
    end
end
