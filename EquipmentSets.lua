local _, ns = ...

local Print = ns.Addon.Print
local SPEC_KEYS = ns.Specs.SPEC_KEYS
local ReleaseSlotsTakenBySet = ns.Gear.ReleaseSlotsTakenBySet
local AwaitSetSwap = ns.Gear.AwaitSetSwap
local EndSetSwap = ns.Gear.EndSetSwap

local requestedSet

-- Switching spec is itself a cast, and the game reports the new spec
-- before that cast has ended.
local gearAfterCast

local function GetEquipmentSetNames()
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

local function EquipSet(setName)
    local setID = C_EquipmentSet.GetEquipmentSetID(setName)
    if not setID then
        Print(('equipment set "%s" not found.'):format(setName))
        return
    end
    local _, _, _, isEquipped, _, _, _, numLost = C_EquipmentSet.GetEquipmentSetInfo(setID)
    if isEquipped then
        ReleaseSlotsTakenBySet(setID)
        return
    end
    local itemsMissing = numLost and numLost > 0
    if itemsMissing then
        Print(('equipment set "%s": %d item(s) not in your bags.'):format(setName, numLost))
    end
    -- Equipping during a cast would interrupt it.
    if UnitCastingInfo("player") then
        gearAfterCast = true
        return
    end
    if C_EquipmentSet.EquipmentSetContainsLockedItems(setID) then
        Print(('equipment set "%s": %s'):format(setName, ERR_CLIENT_LOCKED_OUT))
        return
    end
    ReleaseSlotsTakenBySet(setID)
    -- EQUIPMENT_SWAP_FINISHED can fire inside UseEquipmentSet.
    requestedSet = { id = setID, name = setName, itemsMissing = itemsMissing }
    AwaitSetSwap()
    if not C_EquipmentSet.UseEquipmentSet(setID) then
        requestedSet = nil
        Print(('equipment set "%s" could not be equipped.'):format(setName))
        EndSetSwap()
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
        Print(('equipment set "%s" could not be equipped completely.'):format(request.name))
    end
    EndSetSwap()
end

-- The profile keeps set names so it can be shared between characters. Each
-- character also remembers the ID behind each name: a rename keeps the ID.
local function FollowEquipmentSetRenames()
    local names = ns.db.profile.equipmentSet
    local known = ns.db.char.knownSets
    for _, specKey in ipairs(SPEC_KEYS) do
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

local function TakeGearAfterCast()
    local pending = gearAfterCast
    gearAfterCast = nil
    return pending
end

ns.EquipmentSets = {
    GetEquipmentSetNames = GetEquipmentSetNames,
    EquipSet = EquipSet,
    OnEquipmentSwapFinished = OnEquipmentSwapFinished,
    FollowEquipmentSetRenames = FollowEquipmentSetRenames,
    TakeGearAfterCast = TakeGearAfterCast,
}
