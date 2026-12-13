-- SpecSwap: core logic.
-- Whenever the active spec changes (Primary or Secondary, from the Talents
-- window or anywhere else), the equipment set, Edit Mode layout, Cooldown
-- Manager and Personal Resource Display chosen for that spec are applied.

local addonName, ns = ...

-- Talent group index to the key used in the saved settings.
ns.SPEC_KEYS = { [1] = "primary", [2] = "secondary" }

ns.defaults = {
    profile = {
        equipmentSet = {},
        layout = {},
        cooldownManager = {},
        resourceDisplay = {},
        minimap = { hide = false, showInCompartment = true },
        blockAutoPush = false,
    },
    char = {
        knownSets = {},
        autoPushTurnedOff = false,
    },
}

-- The CVars Blizzard's own Forever UI reads; changing them shows or hides
-- the frames immediately.
local CVAR_COOLDOWN_MANAGER = "cooldownViewerEnabled"
local CVAR_RESOURCE_DISPLAY = "nameplateShowSelf"
local CVAR_AUTO_PUSH = "AutoPushSpellToActionBar"

-- Work that arrived during combat and waits for PLAYER_REGEN_ENABLED.
local pending

-- A layout change that arrived while Edit Mode was open.
local layoutDeferred

-- The game can report a talent group change while logging in, so gear
-- follows this group rather than the event.
local lastGroup

local requestedSet

-- Switching spec is itself a cast, and the game reports the new spec
-- before that cast has ended.
local gearAfterCast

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
            names[#names + 1] = name
        end
    end
    table.sort(names, function(a, b) return a:lower() < b:lower() end)
    return names
end

-- Edit Mode keeps the preset layouts first and the saved ones after them;
-- C_EditMode.SetActiveLayout takes an index into that combined list.
local function GetLayoutList()
    if EditModeManagerFrame and EditModeManagerFrame.layoutInfo then
        return EditModeManagerFrame:GetLayouts()
    end
end

-- In the order Edit Mode lists them.
function ns.GetLayoutNames()
    local names = {}
    for _, layout in ipairs(GetLayoutList() or {}) do
        if layout.layoutName then
            names[#names + 1] = layout.layoutName
        end
    end
    return names
end

local function LayoutExists(layoutName)
    for _, name in ipairs(ns.GetLayoutNames()) do
        if name == layoutName then
            return true
        end
    end
    return false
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
    if not layouts then
        return
    end
    -- Leave the layout alone while the player is editing it.
    if EditModeManagerFrame:IsEditModeActive() then
        layoutDeferred = true
        return
    end
    for index, layout in ipairs(layouts) do
        if layout.layoutName == layoutName then
            -- Ask the client: the frame's copy lags behind it during a spec change.
            if index ~= C_EditMode.GetLayouts().activeLayout then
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
    local _, _, _, isEquipped, _, _, _, numLost = C_EquipmentSet.GetEquipmentSetInfo(setID)
    if isEquipped then
        return
    end
    local itemsMissing = numLost and numLost > 0
    if itemsMissing then
        ns.Print(('equipment set "%s": %d item(s) not in your bags.'):format(setName, numLost))
    end
    -- Equipping during a cast would interrupt it.
    if UnitCastingInfo("player") then
        gearAfterCast = true
        return
    end
    if C_EquipmentSet.EquipmentSetContainsLockedItems(setID) then
        ns.Print(('equipment set "%s": %s'):format(setName, ERR_CLIENT_LOCKED_OUT))
        return
    end
    -- EQUIPMENT_SWAP_FINISHED can fire inside UseEquipmentSet.
    requestedSet = { id = setID, name = setName, itemsMissing = itemsMissing }
    if not C_EquipmentSet.UseEquipmentSet(setID) then
        requestedSet = nil
        ns.Print(('equipment set "%s" could not be equipped.'):format(setName))
    end
end

local function OnEquipmentSwapFinished(completed, setID)
    local request = requestedSet
    if not request or request.id ~= setID then
        return
    end
    requestedSet = nil
    -- Missing items were already reported and always leave the set incomplete.
    if not completed and not request.itemsMissing then
        ns.Print(('equipment set "%s" could not be equipped completely.'):format(request.name))
    end
end

-- Up to 1.2.1 each feature had an on/off switch. AceDB does not save a
-- value equal to its default, so a feature that was off has no "enabled"
-- key and cannot be told apart from the current format without this mark.
local SETTINGS_VERSION = 2
local SWITCHED_FEATURES = { "equipmentSet", "layout", "cooldownManager", "resourceDisplay" }

local function MigrateSettings(db)
    if (db.global.settingsVersion or 1) >= SETTINGS_VERSION then
        return
    end
    for _, profile in pairs(db.profiles) do
        for _, featureKey in ipairs(SWITCHED_FEATURES) do
            local feature = profile[featureKey]
            if feature then
                if feature.enabled ~= true then
                    for _, specKey in ipairs(ns.SPEC_KEYS) do
                        feature[specKey] = nil
                    end
                end
                feature.enabled = nil
            end
        end
    end
    db.global.settingsVersion = SETTINGS_VERSION
end

local function OnTalentGroupChanged()
    local group = ns.ActiveGroup()
    if not ns.SPEC_KEYS[group] then
        return
    end
    local changed = lastGroup ~= nil and group ~= lastGroup
    lastGroup = group
    ns.Apply(group, changed)
end

-- The profile keeps set names so it can be shared between characters. Each
-- character also remembers the ID behind each name: a rename keeps the ID.
local function FollowEquipmentSetRenames()
    local names = ns.db.profile.equipmentSet
    local known = ns.db.char.knownSets
    for _, specKey in ipairs(ns.SPEC_KEYS) do
        local name = names[specKey]
        local entry = known[specKey]
        if entry and entry.name == name then
            local currentName = C_EquipmentSet.GetEquipmentSetInfo(entry.id)
            if not currentName then
                known[specKey] = nil
            elseif currentName ~= name then
                names[specKey] = currentName
                entry.name = currentName
            end
        else
            local setID = name and C_EquipmentSet.GetEquipmentSetID(name)
            known[specKey] = setID and { id = setID, name = name } or nil
        end
    end
end

local function ReplaceLayoutName(oldName, newName)
    local names = ns.db.profile.layout
    for _, specKey in ipairs(ns.SPEC_KEYS) do
        if names[specKey] == oldName then
            names[specKey] = newName
        end
    end
end

-- Blizzard renames a layout only through its rename dialog, which is opened
-- with the old name.
local function FollowLayoutRenames()
    local renaming
    hooksecurefunc(EditModeManagerFrame, "ShowRenameLayoutDialog", function(_, _, layoutInfo)
        renaming = layoutInfo and layoutInfo.layoutName
    end)
    hooksecurefunc(EditModeManagerFrame, "RenameLayout", function(_, layoutIndex, newName)
        local layout = EditModeManagerFrame:GetLayouts()[layoutIndex]
        if renaming and layout and layout.layoutName == newName then
            ReplaceLayoutName(renaming, newName)
        end
        renaming = nil
    end)
end

local function OnEditModeExit()
    if layoutDeferred then
        layoutDeferred = nil
        -- Let Blizzard finish closing Edit Mode first.
        C_Timer.After(0, ns.ApplyCurrent)
    end
end

-- Applies the settings of a talent group. Gear is changed only on an actual
-- spec change, never on login or when an option changes.
function ns.Apply(group, withGear)
    local key = ns.SPEC_KEYS[group]
    if not key or not ns.db then
        return
    end
    FollowEquipmentSetRenames()
    if InCombatLockdown() then
        pending = { group = group, withGear = withGear or (pending and pending.withGear) }
        return
    end

    local settings = ns.db.profile
    if settings.cooldownManager[key] then
        SetCVarIfChanged(CVAR_COOLDOWN_MANAGER, settings.cooldownManager[key] == "shown")
    end
    if settings.resourceDisplay[key] then
        SetCVarIfChanged(CVAR_RESOURCE_DISPLAY, settings.resourceDisplay[key] == "shown")
    end
    if settings.layout[key] then
        ActivateLayout(settings.layout[key])
    end
    if withGear and settings.equipmentSet[key] then
        EquipSet(settings.equipmentSet[key])
    end
end

function ns.ApplyCurrent()
    ns.Apply(ns.ActiveGroup(), false)
end

local SPEC_NAMES = { [1] = "Primary Spec", [2] = "Secondary Spec" }
local TITLE = "SpecSwap: Forever"

local function OtherGroup()
    return 3 - ns.ActiveGroup()
end

local function SwitchRefusal(group)
    if group == 2 and not (GetNumSpecGroups() > 1) then
        return "you don't have a Secondary Spec."
    end
    if group == ns.ActiveGroup() then
        return SPEC_NAMES[group] .. " is already active."
    end
    if InCombatLockdown() then
        return "can't switch spec in combat."
    end
end

local function RequestSwitch(group)
    local refusal = SwitchRefusal(group)
    if refusal then
        ns.Print(refusal)
        return
    end
    C_SpecializationInfo.SetActiveSpecGroup(group)
end

local function OnLauncherClick(_, buttonName)
    if buttonName == "RightButton" then
        ns.OpenOptions()
    else
        RequestSwitch(OtherGroup())
    end
end

local function OnLauncherTooltip(tooltip)
    tooltip:SetText(TITLE)
    tooltip:AddLine("Active spec: " .. SPEC_NAMES[ns.ActiveGroup()])
    tooltip:AddLine("Left-click: switch to " .. SPEC_NAMES[OtherGroup()])
    tooltip:AddLine("Right-click: open options")
end

-- LibDBIcon reads and writes the table it is given: hide, minimapPos and
-- showInCompartment. The minimap button and the AddOns menu entry both come
-- from this one registration.
local function RegisterLauncher()
    local launcher = LibStub("LibDataBroker-1.1"):NewDataObject(TITLE, {
        type = "launcher",
        icon = C_AddOns.GetAddOnMetadata(addonName, "IconTexture"),
        OnClick = OnLauncherClick,
        OnTooltipShow = OnLauncherTooltip,
    })
    LibStub("LibDBIcon-1.0"):Register(TITLE, launcher, ns.db.profile.minimap)
end

-- LibDBIcon's Show and Hide leave the saved value to the caller.
function ns.SetMinimapButtonShown(shown)
    ns.db.profile.minimap.hide = not shown
    local icon = LibStub("LibDBIcon-1.0")
    if shown then
        icon:Show(TITLE)
    else
        icon:Hide(TITLE)
    end
end

-- Removing the entry makes LibDBIcon store nil, which AceDB fills with the
-- default true at the next load, so the value is written back as false.
function ns.SetInAddOnsMenu(shown)
    local icon = LibStub("LibDBIcon-1.0")
    if shown then
        icon:AddButtonToCompartment(TITLE)
    else
        icon:RemoveButtonFromCompartment(TITLE)
    end
    ns.db.profile.minimap.showInCompartment = shown
end

-- The mark records that SpecSwap wrote the 0, so a cleared checkbox restores
-- only what it changed and leaves a 0 the player set by console alone.
local function ApplyAutoPush()
    if ns.db.profile.blockAutoPush then
        SetCVarIfChanged(CVAR_AUTO_PUSH, false)
        ns.db.char.autoPushTurnedOff = true
    elseif ns.db.char.autoPushTurnedOff then
        SetCVarIfChanged(CVAR_AUTO_PUSH, true)
        ns.db.char.autoPushTurnedOff = false
    end
end

function ns.SetAutoPushBlocked(blocked)
    ns.db.profile.blockAutoPush = blocked
    ApplyAutoPush()
end

-- Another profile means another table, which the button must be pointed at
-- first so that its later writes land in the active profile. Refresh leaves
-- the AddOns menu entry alone.
local function OnProfileChanged()
    local settings = ns.db.profile.minimap
    LibStub("LibDBIcon-1.0"):Refresh(TITLE, settings)
    ns.SetInAddOnsMenu(settings.showInCompartment)
    ns.ApplyCurrent()
    ApplyAutoPush()
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
frame:RegisterEvent("PLAYER_REGEN_ENABLED")
frame:RegisterEvent("EQUIPMENT_SETS_CHANGED")
frame:RegisterEvent("EQUIPMENT_SWAP_FINISHED")
frame:RegisterUnitEvent("UNIT_SPELLCAST_STOP", "player")
frame:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" then
        if ... ~= addonName then
            return
        end
        self:UnregisterEvent("ADDON_LOADED")
        ns.db = LibStub("AceDB-3.0"):New("SpecSwapForeverDB", ns.defaults)
        MigrateSettings(ns.db)
        ns.db.RegisterCallback(ns, "OnProfileChanged", OnProfileChanged)
        ns.db.RegisterCallback(ns, "OnProfileCopied", OnProfileChanged)
        ns.db.RegisterCallback(ns, "OnProfileReset", OnProfileChanged)
        ns.SetupOptions()
        if EditModeManagerFrame then
            FollowLayoutRenames()
            EventRegistry:RegisterCallback("EditMode.Exit", OnEditModeExit, ns)
        end
        -- Edit Mode layouts arrive after login; apply once they are known.
        self:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
        RegisterLauncher()
    elseif event == "PLAYER_ENTERING_WORLD" then
        local isInitialLogin, isReloadingUi = ...
        if isInitialLogin or isReloadingUi then
            local group = ns.ActiveGroup()
            if ns.SPEC_KEYS[group] then
                lastGroup = group
            end
            C_Timer.After(0, ns.ApplyCurrent)
            -- A CVar written before the game has loaded them is overwritten by
            -- the loaded value.
            EventUtil.ContinueOnVariablesLoaded(ApplyAutoPush)
        end
    elseif event == "EDIT_MODE_LAYOUTS_UPDATED" then
        self:UnregisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
        -- Let Blizzard's own handler for this event finish first.
        C_Timer.After(0, ns.ApplyCurrent)
    elseif event == "ACTIVE_TALENT_GROUP_CHANGED" then
        OnTalentGroupChanged()
    elseif event == "EQUIPMENT_SWAP_FINISHED" then
        OnEquipmentSwapFinished(...)
    elseif event == "EQUIPMENT_SETS_CHANGED" then
        if ns.db then
            FollowEquipmentSetRenames()
        end
    elseif event == "UNIT_SPELLCAST_STOP" and gearAfterCast then
        gearAfterCast = nil
        -- The cast is still reported until this event has been handled.
        C_Timer.After(0, function() ns.Apply(ns.ActiveGroup(), true) end)
    elseif event == "PLAYER_REGEN_ENABLED" and pending then
        local work = pending
        pending = nil
        ns.Apply(work.group, work.withGear)
    end
end)

local STATUS_FEATURES = {
    {
        key = "equipmentSet",
        label = "Equipment set",
        exists = function(name) return C_EquipmentSet.GetEquipmentSetID(name) ~= nil end,
    },
    {
        key = "layout",
        label = "Edit Mode layout",
        exists = LayoutExists,
    },
    { key = "cooldownManager", label = "Cooldown Manager" },
    { key = "resourceDisplay", label = "Personal Resource Display" },
}

local function DescribeSpec(specKey)
    local parts = {}
    for _, feature in ipairs(STATUS_FEATURES) do
        local value = ns.db.profile[feature.key][specKey]
        if value then
            local text = value
            if feature.exists and not feature.exists(value) then
                text = value .. " (not found)"
            end
            parts[#parts + 1] = ("%s: %s"):format(feature.label, text)
        end
    end
    return #parts > 0 and table.concat(parts, "; ") or "nothing to swap"
end

local function DescribeAutoPush()
    local value = C_CVar.GetCVar(CVAR_AUTO_PUSH)
    if value == nil then
        return "Action Bars: unknown setting " .. CVAR_AUTO_PUSH .. "."
    elseif value == "0" then
        return "Action Bars: the game does not add spells to your action bars."
    end
    return "Action Bars: the game adds spells to your action bars."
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
    ns.Print(DescribeAutoPush())
end

SLASH_SPECSWAPFOREVER1 = "/ssf"
SlashCmdList.SPECSWAPFOREVER = function(message)
    message = strtrim(message or ""):lower()
    if message == "apply" then
        ns.Apply(ns.ActiveGroup(), true)
    elseif message == "status" then
        PrintStatus()
    elseif message == "swap" then
        RequestSwitch(OtherGroup())
    elseif message == "primary" or message == "1" then
        RequestSwitch(1)
    elseif message == "secondary" or message == "2" then
        RequestSwitch(2)
    else
        ns.OpenOptions()
    end
end
