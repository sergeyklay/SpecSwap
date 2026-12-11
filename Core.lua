-- SpecSwap: core logic.
-- Whenever the active spec changes (Primary or Secondary, from the Talents
-- window or anywhere else), the equipment set, Edit Mode layout, Cooldown
-- Manager and Personal Resource Display chosen for that spec are applied.

local addonName, ns = ...

-- Talent group index to the key used in the saved settings.
ns.SPEC_KEYS = { [1] = "primary", [2] = "secondary" }

ns.defaults = {
    profile = {
        equipmentSet = { enabled = false },
        layout = { enabled = false },
        cooldownManager = { enabled = false },
        resourceDisplay = { enabled = false },
    },
}

-- The CVars Blizzard's own Forever UI reads; changing them shows or hides
-- the frames immediately.
local CVAR_COOLDOWN_MANAGER = "cooldownViewerEnabled"
local CVAR_RESOURCE_DISPLAY = "nameplateShowSelf"

-- Work that arrived during combat and waits for PLAYER_REGEN_ENABLED.
local pending

function ns.Print(message)
    print("|cff33ff99SpecSwap:|r " .. message)
end

function ns.ActiveGroup()
    return C_SpecializationInfo.GetActiveSpecGroup()
end

function ns.GetEquipmentSetNames()
    local names = {}
    for _, setID in ipairs(C_EquipmentSet.GetEquipmentSetIDs() or {}) do
        local name = C_EquipmentSet.GetEquipmentSetInfo(setID)
        if name then
            names[name] = name
        end
    end
    return names
end

-- Edit Mode keeps the preset layouts first and the saved ones after them;
-- C_EditMode.SetActiveLayout takes an index into that combined list.
local function GetLayoutList()
    if EditModeManagerFrame and EditModeManagerFrame.layoutInfo then
        return EditModeManagerFrame:GetLayouts()
    end
end

function ns.GetLayoutNames()
    local names = {}
    for _, layout in ipairs(GetLayoutList() or {}) do
        if layout.layoutName then
            names[layout.layoutName] = layout.layoutName
        end
    end
    return names
end

local function SetCVarIfChanged(name, enabled)
    local current = C_CVar.GetCVar(name)
    if current == nil then
        ns.Print("unknown setting " .. name .. ", skipped.")
        return
    end
    local wanted = enabled and "1" or "0"
    if current ~= wanted then
        C_CVar.SetCVar(name, wanted)
    end
end

local function ActivateLayout(layoutName)
    local layouts = GetLayoutList()
    -- Leave the layout alone while the player is editing it.
    if not layouts or EditModeManagerFrame:IsEditModeActive() then
        return
    end
    for index, layout in ipairs(layouts) do
        if layout.layoutName == layoutName then
            if index ~= EditModeManagerFrame.layoutInfo.activeLayout then
                C_EditMode.SetActiveLayout(index)
            end
            return
        end
    end
    ns.Print(('Edit Mode layout "%s" not found.'):format(layoutName))
end

local function EquipSet(setName)
    local setID = C_EquipmentSet.GetEquipmentSetID(setName)
    if not setID then
        ns.Print(('equipment set "%s" not found.'):format(setName))
        return
    end
    local numLost = select(8, C_EquipmentSet.GetEquipmentSetInfo(setID))
    if numLost and numLost > 0 then
        ns.Print(('equipment set "%s": %d item(s) not in your bags.'):format(setName, numLost))
    end
    C_EquipmentSet.UseEquipmentSet(setID)
end

-- Applies the settings of a talent group. Gear is changed only on an actual
-- spec change, never on login or when an option changes.
function ns.Apply(group, withGear)
    local key = ns.SPEC_KEYS[group]
    if not key or not ns.db then
        return
    end
    if InCombatLockdown() then
        pending = { group = group, withGear = withGear or (pending and pending.withGear) }
        return
    end

    local settings = ns.db.profile
    if settings.cooldownManager.enabled and settings.cooldownManager[key] then
        SetCVarIfChanged(CVAR_COOLDOWN_MANAGER, settings.cooldownManager[key] == "shown")
    end
    if settings.resourceDisplay.enabled and settings.resourceDisplay[key] then
        SetCVarIfChanged(CVAR_RESOURCE_DISPLAY, settings.resourceDisplay[key] == "shown")
    end
    if settings.layout.enabled and settings.layout[key] then
        ActivateLayout(settings.layout[key])
    end
    if withGear and settings.equipmentSet.enabled and settings.equipmentSet[key] then
        EquipSet(settings.equipmentSet[key])
    end
end

function ns.ApplyCurrent()
    ns.Apply(ns.ActiveGroup(), false)
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
frame:RegisterEvent("PLAYER_REGEN_ENABLED")
frame:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" then
        if ... ~= addonName then
            return
        end
        self:UnregisterEvent("ADDON_LOADED")
        ns.db = LibStub("AceDB-3.0"):New("SpecSwapForeverDB", ns.defaults)
        ns.db.RegisterCallback(ns, "OnProfileChanged", ns.ApplyCurrent)
        ns.db.RegisterCallback(ns, "OnProfileCopied", ns.ApplyCurrent)
        ns.db.RegisterCallback(ns, "OnProfileReset", ns.ApplyCurrent)
        ns.SetupOptions()
        -- Edit Mode layouts arrive after login; apply once they are known.
        self:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
    elseif event == "PLAYER_ENTERING_WORLD" then
        local isInitialLogin, isReloadingUi = ...
        if isInitialLogin or isReloadingUi then
            C_Timer.After(0, ns.ApplyCurrent)
        end
    elseif event == "EDIT_MODE_LAYOUTS_UPDATED" then
        self:UnregisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
        -- Let Blizzard's own handler for this event finish first.
        C_Timer.After(0, ns.ApplyCurrent)
    elseif event == "ACTIVE_TALENT_GROUP_CHANGED" then
        local current, previous = ...
        ns.Apply(current, current ~= previous)
    elseif event == "PLAYER_REGEN_ENABLED" and pending then
        local work = pending
        pending = nil
        ns.Apply(work.group, work.withGear)
    end
end)

local STATUS_FEATURES = {
    { key = "equipmentSet", label = "Equipment set" },
    { key = "layout", label = "Edit Mode layout" },
    { key = "cooldownManager", label = "Cooldown Manager" },
    { key = "resourceDisplay", label = "Personal Resource Display" },
}

local function DescribeSpec(specKey)
    local parts = {}
    for _, feature in ipairs(STATUS_FEATURES) do
        local settings = ns.db.profile[feature.key]
        if settings.enabled then
            parts[#parts + 1] = ("%s: %s"):format(feature.label, settings[specKey] or "not set")
        end
    end
    return #parts > 0 and table.concat(parts, "; ") or "nothing to swap"
end

local function PrintStatus()
    local active = ns.ActiveGroup()
    for group, specKey in ipairs(ns.SPEC_KEYS) do
        local name = group == 1 and "Primary Spec" or "Secondary Spec"
        if group == active then
            name = name .. " (active)"
        end
        ns.Print(("%s: %s"):format(name, DescribeSpec(specKey)))
    end
end

SLASH_SPECSWAPFOREVER1 = "/ssf"
SLASH_SPECSWAPFOREVER2 = "/specswapforever"
SlashCmdList.SPECSWAPFOREVER = function(message)
    message = strtrim(message or ""):lower()
    if message == "apply" then
        ns.Apply(ns.ActiveGroup(), true)
    elseif message == "status" then
        PrintStatus()
    else
        ns.OpenOptions()
    end
end
