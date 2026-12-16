local _, ns = ...

local Print = ns.Addon.Print
local CVAR_AUTO_PUSH = ns.CVars.CVAR_AUTO_PUSH
local SPEC_KEYS = ns.Specs.SPEC_KEYS
local SPEC_NAMES = ns.Specs.SPEC_NAMES
local ActiveGroup = ns.Specs.ActiveGroup
local LayoutExists = ns.Layouts.LayoutExists
local SLOT_LABELS = ns.GearKinds.SLOT_LABELS
local PLACE_SEAL_ID = ns.GearKinds.PLACE_SEAL_ID
local FOREST_TRINKET_NAME = ns.GearKinds.FOREST_TRINKET_NAME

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
    {
        key = "sealSlot",
        label = "Royal Seal of Eldre'Thalas",
        listed = function() return PLACE_SEAL_ID ~= nil end,
        valueLabels = SLOT_LABELS,
    },
    { key = "forestSlot", label = FOREST_TRINKET_NAME, valueLabels = SLOT_LABELS },
}

--- Returns what the spec changes, in display order.
local function SpecChanges(specKey)
    local changes = {}
    for _, feature in ipairs(STATUS_FEATURES) do
        local value = ns.db.profile[feature.key][specKey]
        if value and (not feature.listed or feature.listed()) then
            changes[#changes + 1] = {
                label = feature.label,
                value = feature.valueLabels and feature.valueLabels[value] or value,
                missing = feature.exists ~= nil and not feature.exists(value),
            }
        end
    end
    return changes
end

local function DescribeSpec(specKey)
    local parts = {}
    for _, change in ipairs(SpecChanges(specKey)) do
        local text = change.missing and change.value .. " (not found)" or change.value
        parts[#parts + 1] = ("%s: %s"):format(change.label, text)
    end
    return #parts > 0 and table.concat(parts, "; ") or "nothing to swap"
end

local function DescribeMount()
    local profile = ns.db.profile
    local parts = {}
    if profile.carrotSlot then
        parts[#parts + 1] = "Carrot on a Stick: " .. SLOT_LABELS[profile.carrotSlot]
    end
    if profile.ridingGear then
        parts[#parts + 1] = "Wear riding gloves and boots: on"
    end
    return "Mount: " .. (#parts > 0 and table.concat(parts, "; ") or "nothing to swap")
end

local function DescribeZoneTrinkets()
    local slot = ns.db.profile.dawnSlot
    if not slot then
        return "Zone Trinkets: nothing to swap"
    end
    return "Zone Trinkets: Argent Dawn trinket: " .. SLOT_LABELS[slot]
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
    local active = ActiveGroup()
    for group, specKey in ipairs(SPEC_KEYS) do
        local name = SPEC_NAMES[group]
        if group == active then
            name = name .. " (active)"
        end
        Print(("%s: %s"):format(name, DescribeSpec(specKey)))
    end
    Print(DescribeMount())
    Print(DescribeZoneTrinkets())
    Print(DescribeAutoPush())
end

ns.Status = { SpecChanges = SpecChanges, PrintStatus = PrintStatus }
