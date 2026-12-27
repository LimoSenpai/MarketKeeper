-- The release notes of CraftWright. LimoUINews.lua has the window, which the LimoUI addons
-- share. Nothing in it scrolls, so keep the titles to a few words.
local Craftwright = select(2, ...)

local function L(id)
    return Craftwright.LOCAL:GetText(id);
end

Craftwright.CONST.CURRENT_VERSION = 'v1.1.0';

-- Linked accounts only talk to each other if this is the same on both. Raise it when the
-- messages between them change, not with every release.
Craftwright.CONST.COMM_VERSION = 'v0.2.0';

local function CompareVersions(version1, version2)
    local function extractVersion(version)
        local numbers = {}
        for num in version:gmatch("%d+") do
            table.insert(numbers, tonumber(num))
        end
        return numbers
    end

    local v1 = extractVersion(version1);
    local v2 = extractVersion(version2);
    for i = 1, 3 do
        local n1, n2 = v1[i] or 0, v2[i] or 0;
        if n1 < n2 then return -1 end
        if n1 > n2 then return 1 end
    end
    return 0
end

-------------------------------------------------------------------------------
-- The notes
--   The newest version first. In each, put what matters most at the top: that is
--   what people see when the window opens.
--   group: 'craftscan', 'new', 'improved', 'fixed' or 'more'
--   id:    'news.<id>' is the title and 'news.<id>.text' the details, in Locales
--   icon:  a game icon, or a file in Media. Without one it gets that of its group.
--   color: tints the icon
-------------------------------------------------------------------------------

local MEDIA = 'Interface\\AddOns\\Craftwright\\Media\\';
local ICONS = 'Interface\\Icons\\';

local RELEASES = {
    {
        version = 'v1.1.0',
        { group = 'new', id = 'concentration', icon = ICONS .. 'Trade_Engineering' },
        { group = 'new', id = 'worth_learning', icon = ICONS .. 'INV_Scroll_03' },
        { group = 'new', id = 'multi_item', icon = ICONS .. 'INV_Letter_15' },
        { group = 'new', id = 'patron_updated', icon = ICONS .. 'INV_Misc_Note_01' },
        { group = 'fixed', id = 'button_orders' },
        { group = 'fixed', id = 'concentration_window' },
        { group = 'more', id = 'chat_functions' },
        { group = 'more', id = 'red_anvil', icon = MEDIA .. 'minimap.tga' },
    },
    {
        version = 'v1.0.0',
        { group = 'craftscan', id = 'cs_import', icon = ICONS .. 'INV_Misc_GroupNeedMore' },
        { group = 'craftscan', id = 'cs_new' },
        { group = 'craftscan', id = 'cs_changed', icon = ICONS .. 'INV_Misc_Gear_01' },
        { group = 'new', id = 'recipe_popup', icon = ICONS .. 'INV_Scroll_03' },
        { group = 'new', id = 'auto_tips', icon = ICONS .. 'INV_Misc_Coin_01' },
        { group = 'new', id = 'sound_all', icon = ICONS .. 'INV_Misc_Bell_01' },
        { group = 'improved', id = 'customers_stay' },
        { group = 'fixed', id = 'default_sound' },
        { group = 'fixed', id = 'search_words' },
    },
    {
        version = 'v0.5.0',
        { group = 'new', id = 'crafters', icon = ICONS .. 'INV_Misc_GroupNeedMore' },
        { group = 'new', id = 'graph', icon = ICONS .. 'INV_Misc_Spyglass_03' },
        { group = 'improved', id = 'full_width' },
        { group = 'improved', id = 'headers' },
        { group = 'fixed', id = 'graph_zoom' },
        { group = 'fixed', id = 'statistics_menu' },
        { group = 'more', id = 'addon_list', icon = 'Interface\\AddOns\\Craftwright\\icon.tga' },
    },
    {
        version = 'v0.4.0',
        { group = 'new', id = 'options', icon = ICONS .. 'INV_Misc_Gear_01' },
    },
    {
        version = 'v0.3.1',
        { group = 'new',      id = 'login_reminder', icon = ICONS .. 'INV_Misc_Note_01' },
        { group = 'new',      id = 'clicks',         icon = ICONS .. 'INV_Misc_Gear_01' },
        { group = 'new',      id = 'tip_text',       icon = ICONS .. 'INV_Misc_Coin_01' },
        { group = 'improved', id = 'look_plain' },
        { group = 'fixed',    id = 'all_items' },
    },
    {
        version = 'v0.3.0',
        { group = 'new',      id = 'patron',      icon = ICONS .. 'INV_Misc_Note_01' },
        { group = 'new',      id = 'patron_open', icon = ICONS .. 'INV_Scroll_03' },
        { group = 'new',      id = 'button_show', icon = ICONS .. 'INV_Misc_Spyglass_03' },
        { group = 'new',      id = 'minimap',     icon = MEDIA .. 'minimap.tga' },
        { group = 'improved', id = 'button_size' },
        { group = 'improved', id = 'attach' },
        { group = 'more',     id = 'game_12_1_7' },
    },
    {
        version = 'v0.2.0',
        { group = 'new',  id = 'orders',      icon = ICONS .. 'INV_Letter_15' },
        { group = 'new',  id = 'config',      icon = ICONS .. 'INV_Misc_Gear_01' },
        { group = 'new',  id = 'spark',       icon = MEDIA .. 'spark.png', color = Craftwright.CONST.SPARK_COLOR },
        { group = 'new',  id = 'history',     icon = ICONS .. 'INV_Misc_Coin_01' },
        { group = 'new',  id = 'professions', icon = ICONS .. 'Trade_Engineering' },
        { group = 'new',  id = 'analytics',   icon = ICONS .. 'INV_Misc_Spyglass_03' },
        { group = 'new',  id = 'accounts',    icon = ICONS .. 'INV_Misc_GroupNeedMore' },
        { group = 'more', id = 'learned',     icon = ICONS .. 'INV_Scroll_03' },
        { group = 'more', id = 'look' },
        { group = 'more', id = 'credits',     icon = ICONS .. 'INV_Misc_Note_01' },
    },
};
Craftwright.CONST.RELEASES = RELEASES;

LimoUINews:Register({
    name = 'CraftWright',
    version = Craftwright.CONST.CURRENT_VERSION,
    releases = RELEASES,
    text = function(key)
        return L(key);
    end,
    markSeen = function()
        Craftwright.DB.settings.last_loaded_version = Craftwright.CONST.CURRENT_VERSION;
    end,
    skin = function(window)
        Craftwright.Events:Emit("SKIN_FRAME", "ReleaseNotes", window);
    end,
});

-- CraftWright compared to CraftScan, for people who come from there.
function Craftwright.ShowCraftScanNotes()
    LimoUINews:Show('CraftWright', 'v1.0.0');
end

function Craftwright.NotifyRecentChanges()
    local lastLoadedVersion = Craftwright.Utils.GetSetting('last_loaded_version');
    if type(lastLoadedVersion) ~= 'string' then
        -- Nothing is news to someone who is new. They get the first steps instead.
        Craftwright.ToggleGettingStarted();
    elseif CompareVersions(RELEASES[1].version, lastLoadedVersion) > 0 then
        LimoUINews:Announce('CraftWright');
    end
end

Craftwright_ReleaseNotesButtonMixin = {};

function Craftwright_ReleaseNotesButtonMixin:OnLoad()
    self:SetText(L("Release Notes"))
    self:FitToText();
end

function Craftwright_ReleaseNotesButtonMixin:OnClick()
    if LimoUINews:IsShowing('CraftWright') then
        LimoUINews:Hide();
    else
        LimoUINews:Show('CraftWright');
    end
end
