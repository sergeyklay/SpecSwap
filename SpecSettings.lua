local _, ns = ...

local SPEC_KEYS = ns.Specs.SPEC_KEYS
local ActiveGroup = ns.Specs.ActiveGroup
local CVAR_COOLDOWN_MANAGER = ns.CVars.CVAR_COOLDOWN_MANAGER
local CVAR_RESOURCE_DISPLAY = ns.CVars.CVAR_RESOURCE_DISPLAY
local SetCVarIfChanged = ns.CVars.SetCVarIfChanged
local ActivateLayout = ns.Layouts.ActivateLayout
local TakeLayoutAfterEditMode = ns.Layouts.TakeLayoutAfterEditMode
local SettleGear = ns.Gear.SettleGear
local BeginSetSwap = ns.Gear.BeginSetSwap
local EquipSet = ns.EquipmentSets.EquipSet
local FollowEquipmentSetRenames = ns.EquipmentSets.FollowEquipmentSetRenames
local TakeGearAfterCast = ns.EquipmentSets.TakeGearAfterCast

local applyAfterCombat

-- The game can report a talent group change while logging in, so gear
-- follows this group rather than the event.
local lastGroup

local function Apply(group, withGear)
    local key = SPEC_KEYS[group]
    if not key or not ns.db then
        return
    end
    FollowEquipmentSetRenames()
    if InCombatLockdown() then
        applyAfterCombat = { group = group, withGear = withGear or (applyAfterCombat and applyAfterCombat.withGear) }
        return
    end
    if withGear then
        BeginSetSwap()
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

local function ApplyCurrent()
    Apply(ActiveGroup(), false)
end

-- The set goes on first, then the managed gear is settled against it.
local function ApplyNow()
    Apply(ActiveGroup(), true)
    SettleGear()
end

local function OnTalentGroupChanged()
    local group = ActiveGroup()
    if not SPEC_KEYS[group] then
        return
    end
    local changed = lastGroup ~= nil and group ~= lastGroup
    lastGroup = group
    Apply(group, changed)
end

local function OnLoginOrReload()
    local group = ActiveGroup()
    if SPEC_KEYS[group] then
        lastGroup = group
    end
    C_Timer.After(0, ApplyCurrent)
end

local function OnCombatEnded()
    if applyAfterCombat then
        local work = applyAfterCombat
        applyAfterCombat = nil
        Apply(work.group, work.withGear)
    end
    SettleGear()
end

local function OnCastStopped()
    local applyGear = TakeGearAfterCast()
    -- The cast is still reported until this event has been handled. The new spec's set goes on before mount gear is settled against it.
    C_Timer.After(0, function()
        if applyGear then
            Apply(ActiveGroup(), true)
        end
        SettleGear()
    end)
end

local function OnEditModeExit()
    if TakeLayoutAfterEditMode() then
        -- Let Blizzard finish closing Edit Mode first.
        C_Timer.After(0, ApplyCurrent)
    end
end

ns.SpecSettings = {
    ApplyCurrent = ApplyCurrent,
    ApplyNow = ApplyNow,
    OnTalentGroupChanged = OnTalentGroupChanged,
    OnLoginOrReload = OnLoginOrReload,
    OnCombatEnded = OnCombatEnded,
    OnCastStopped = OnCastStopped,
    OnEditModeExit = OnEditModeExit,
}
