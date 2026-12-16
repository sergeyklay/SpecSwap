local addonName, ns = ...

ns.SPEC_KEYS = { [1] = "primary", [2] = "secondary" }

ns.defaults = {
    profile = {
        equipmentSet = {},
        layout = {},
        cooldownManager = {},
        resourceDisplay = {},
        sealSlot = {},
        forestSlot = {},
        minimap = { hide = false, showInCompartment = true },
        blockAutoPush = false,
        ridingGear = false,
    },
    char = {
        knownSets = {},
        autoPushTurnedOff = false,
        mountRecords = {},
        zoneRecords = {},
        zoneHolds = {},
    },
}

-- Blizzard's own UI reads these, so changing one shows or hides its frame at once.
local CVAR_COOLDOWN_MANAGER = "cooldownViewerEnabled"
local CVAR_RESOURCE_DISPLAY = "nameplateShowSelf"
local CVAR_AUTO_PUSH = "AutoPushSpellToActionBar"

local applyAfterCombat

local layoutAfterEditMode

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
    if EditModeManagerFrame:IsEditModeActive() then
        layoutAfterEditMode = true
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

local CARROT_ITEM_ID = 11122
local RIDING_SKILL_ENCHANT_ID = 930
local MITHRIL_SPURS_ENCHANT_ID = 464

ns.SLOT_LABELS = { first = "First trinket slot", second = "Second trinket slot" }

local function Set(list)
    local set = {}
    for _, value in ipairs(list) do
        set[value] = true
    end
    return set
end

-- IDs, never names, so detection works in every client language. A subzone is an area inside an instance that has no map of its own.
local function Places(places)
    return { instances = Set(places.instances), uiMaps = Set(places.uiMaps), subzones = places.subzones or {} }
end

local DAWN_PLACES = Places({ instances = { 329, 289 }, uiMaps = { 1423, 1422 } })

-- The three area groups of the Royal Seals, from the AreaGroupMember table of build 1.60.1.71427 (groups 9324, 9202, 9161).
local CAVERNOUS = Places({
    instances = { 34, 36, 43, 70, 90, 229, 230, 249, 349, 389, 409, 469, 2974, 2994, 3052, 3065 },
    uiMaps = { 1455, 1458 },
    subzones = { { instance = 2981, area = 16805 } },
})
local HAUNTED = Places({
    instances = { 33, 109, 129, 189, 209, 289, 309, 329, 349, 429, 533, 2921, 2970, 2999, 3065, 3109 },
    uiMaps = { 1420, 1421, 1422, 1423, 1430, 1431, 1435, 1448, 1458, 2652 },
    subzones = { { instance = 2981, area = 16590 }, { instance = 2981, area = 16805 }, { instance = 3052, area = 17180 } },
})
local FOREST = Places({
    instances = { 30, 33, 309, 429, 489, 529, 2974, 2981, 2997, 2998, 3001, 3039, 3049 },
    uiMaps = { 1412, 1417, 1420, 1421, 1422, 1423, 1424, 1425, 1426, 1429, 1431, 1432, 1433, 1434, 1435, 1436, 1437,
        1438, 1439, 1440, 1442, 1444, 1445, 1447, 1448, 1449, 1450, 1452, 1453, 1457, 2482, 2521, 2548, 2652 },
    subzones = { { instance = 3052, area = 17183 }, { instance = 3052, area = 17185 }, { instance = 3052, area = 17188 } },
})

local SEAL_IDS = { PRIEST = 18469, PALADIN = 18472, DRUID = 18470 }
local SEAL_PLACES = { [18469] = CAVERNOUS, [18472] = HAUNTED, [18470] = FOREST }

-- Other classes' seals share the name but carry no place bonus. Class and faction never change, so both are read once.
ns.PLACE_SEAL_ID = SEAL_IDS[select(2, UnitClass("player"))]
ns.FOREST_TRINKET_NAME = UnitFactionGroup("player") == "Horde" and "Jewel of the Guard Captain"
    or "Cleansed Vilebranch Icon"

local MOUNT_KINDS = {
    {
        name = "carrot",
        enabled = function() return ns.db.profile.carrotSlot ~= nil end,
        putOnSlot = function()
            return ns.db.profile.carrotSlot == "second" and INVSLOT_TRINKET2 or INVSLOT_TRINKET1
        end,
        slots = { INVSLOT_TRINKET1, INVSLOT_TRINKET2 },
        itemID = CARROT_ITEM_ID,
    },
    {
        name = "gloves",
        enabled = function() return ns.db.profile.ridingGear end,
        putOnSlot = function() return INVSLOT_HAND end,
        slots = { INVSLOT_HAND },
        enchantID = RIDING_SKILL_ENCHANT_ID,
        equipLoc = "INVTYPE_HAND",
    },
    {
        name = "boots",
        enabled = function() return ns.db.profile.ridingGear end,
        putOnSlot = function() return INVSLOT_FEET end,
        slots = { INVSLOT_FEET },
        enchantID = MITHRIL_SPURS_ENCHANT_ID,
        equipLoc = "INVTYPE_FEET",
    },
}

local FOREST_TRINKET_IDS = { 270225, 270276 }

local function TrinketSlot(choice)
    return choice == "second" and INVSLOT_TRINKET2 or INVSLOT_TRINKET1
end

-- The seal and forest rows are stored per spec.
local function ActiveSpecChoice(rowKey)
    local specKey = ns.SPEC_KEYS[ns.ActiveGroup()]
    return specKey and ns.db.profile[rowKey][specKey]
end

local ZONE_KINDS = {
    {
        name = "dawn",
        zone = true,
        enabled = function() return ns.db.profile.dawnSlot ~= nil end,
        putOnSlot = function() return TrinketSlot(ns.db.profile.dawnSlot) end,
        slots = { INVSLOT_TRINKET1, INVSLOT_TRINKET2 },
        tiers = { { 13209, 19812 }, { 12846 } },
        places = DAWN_PLACES,
    },
    {
        name = "seal",
        zone = true,
        enabled = function() return ns.PLACE_SEAL_ID ~= nil and ActiveSpecChoice("sealSlot") ~= nil end,
        putOnSlot = function() return TrinketSlot(ActiveSpecChoice("sealSlot")) end,
        slots = { INVSLOT_TRINKET1, INVSLOT_TRINKET2 },
        tiers = { { ns.PLACE_SEAL_ID } },
        places = SEAL_PLACES[ns.PLACE_SEAL_ID],
    },
    {
        name = "forest",
        zone = true,
        enabled = function() return ActiveSpecChoice("forestSlot") ~= nil end,
        putOnSlot = function() return TrinketSlot(ActiveSpecChoice("forestSlot")) end,
        slots = { INVSLOT_TRINKET1, INVSLOT_TRINKET2 },
        tiers = { FOREST_TRINKET_IDS },
        places = FOREST,
    },
}

-- Order is priority: for the trinket slots the mount kinds win, then the zone kinds in the order of the options page.
local ALL_KINDS = {}
for _, kinds in ipairs({ MOUNT_KINDS, ZONE_KINDS }) do
    for _, kind in ipairs(kinds) do
        ALL_KINDS[#ALL_KINDS + 1] = kind
    end
end

local function RecordsOf(kind)
    return kind.zone and ns.db.char.zoneRecords or ns.db.char.mountRecords
end

local putOnRequested = false
-- Set from the moment a set swap starts until a settle finds nothing in flight, so the gear the set takes off is not read as the player's own change.
local setSwapPending = false
local retryOnItemUnlocked = false
local retryOnBagUpdate = false
-- Bag contents are not reliable before the first BAG_UPDATE_DELAYED.
local bagsSeen = false

-- Armor and trinkets cannot change in combat. A change waits for a cast or a channel to end, so it never lands on a spell in progress.
local function IsBlocked()
    return (InCombatLockdown() or UnitAffectingCombat("player") or UnitCastingInfo("player")
        or UnitChannelInfo("player") or UnitIsDeadOrGhost("player")) and true or false
end

-- A taxi flight counts as not mounted, so the player's own gear is back on during it.
local function IsMountedForSwap()
    return IsMounted() and not UnitOnTaxi("player")
end

-- nil means the game cannot say where the player is yet.
local function CurrentPlace()
    local _, instanceType, _, _, _, _, _, instanceID = GetInstanceInfo()
    local subzone = GetSubZoneText()
    if instanceType ~= "none" then
        return { instance = instanceID, subzone = subzone }
    end
    local map = C_Map.GetBestMapForUnit("player")
    if not map then
        return nil
    end
    local maps = {}
    while map and map ~= 0 do
        maps[#maps + 1] = map
        local info = C_Map.GetMapInfo(map)
        map = info and info.parentMapID
    end
    return { maps = maps, subzone = subzone }
end

local function InPlaces(places, place)
    if places.instances[place.instance] then
        return true
    end
    for _, map in ipairs(place.maps or {}) do
        if places.uiMaps[map] then
            return true
        end
    end
    -- Both sides come from the game in the client's language, so the comparison holds in every language.
    for _, subzone in ipairs(places.subzones) do
        if subzone.instance == place.instance and place.subzone ~= ""
            and C_Map.GetAreaInfo(subzone.area) == place.subzone then
            return true
        end
    end
    return false
end

local function EnchantID(link)
    return tonumber(link and link:match("|Hitem:%d*:(%d*)"))
end

local function InTier(tier, itemID)
    for _, id in ipairs(tier) do
        if id == itemID then
            return true
        end
    end
    return false
end

local function MatchesKind(kind, itemID, link)
    if not itemID then
        return false
    end
    if kind.tiers then
        for _, tier in ipairs(kind.tiers) do
            if InTier(tier, itemID) then
                return true
            end
        end
        return false
    end
    if kind.itemID then
        return itemID == kind.itemID
    end
    return EnchantID(link) == kind.enchantID
        and select(4, C_Item.GetItemInfoInstant(itemID)) == kind.equipLoc
end

local function WornGearSlot(kind)
    for _, slot in ipairs(kind.slots) do
        if MatchesKind(kind, GetInventoryItemID("player", slot), GetInventoryItemLink("player", slot)) then
            return slot
        end
    end
end

local function GUIDAtLocation(location)
    if C_Item.DoesItemExist(location) then
        return C_Item.GetItemGUID(location)
    end
end

local function GUIDAtBag(bag, slot)
    return GUIDAtLocation(ItemLocation:CreateFromBagAndSlot(bag, slot))
end

local function GUIDAtEquipmentSlot(slot)
    return GUIDAtLocation(ItemLocation:CreateFromEquipmentSlot(slot))
end

local function GUIDHeldSlot(kind, guid)
    for _, slot in ipairs(kind.slots) do
        if GUIDAtEquipmentSlot(slot) == guid then
            return slot
        end
    end
end

local function BagSlots()
    local bag, slot = BACKPACK_CONTAINER, 0
    local size = C_Container.GetContainerNumSlots(bag)
    return function()
        while true do
            slot = slot + 1
            if slot <= size then
                return bag, slot
            end
            bag = bag + 1
            if bag > NUM_BAG_SLOTS then
                return nil
            end
            slot, size = 0, C_Container.GetContainerNumSlots(bag)
        end
    end
end

-- An unbound item would open the bind confirmation, and a locked one is already part of another request.
local function FirstCandidateWhere(matches)
    for bag, slot in BagSlots() do
        local info = C_Container.GetContainerItemInfo(bag, slot)
        if info and info.isBound and not info.isLocked and matches(info) then
            return bag, slot
        end
    end
end

-- A kind with tiers takes the first item of its best tier that is in the bags.
local function FirstCandidate(kind)
    if not kind.tiers then
        return FirstCandidateWhere(function(info) return MatchesKind(kind, info.itemID, info.hyperlink) end)
    end
    for _, tier in ipairs(kind.tiers) do
        local bag, slot = FirstCandidateWhere(function(info) return InTier(tier, info.itemID) end)
        if bag then
            return bag, slot
        end
    end
end

local function FindBagSlotByGUID(guid)
    for bag, slot in BagSlots() do
        if GUIDAtBag(bag, slot) == guid then
            return bag, slot
        end
    end
end

local GENERAL_BAG_FAMILY = 0

local function FirstBagWithFreeSlot()
    for bag = BACKPACK_CONTAINER, NUM_BAG_SLOTS do
        local freeSlots, bagFamily = C_Container.GetContainerNumFreeSlots(bag)
        if freeSlots > 0 and bagFamily == GENERAL_BAG_FAMILY then
            return bag
        end
    end
end

-- The same cursor calls as Blizzard's EquipmentManager, which is how the game itself swaps an item from the bags into a slot.
local function Equip(bag, bagSlot, invSlot)
    ClearCursor()
    C_Container.PickupContainerItem(bag, bagSlot)
    if not CursorHasItem() then
        return false
    end
    if not C_PaperDollInfo.CursorCanGoInSlot(invSlot) then
        ClearCursor()
        return false
    end
    PickupInventoryItem(invSlot)
    return true
end

local function TakeOff(invSlot, bag)
    ClearCursor()
    PickupInventoryItem(invSlot)
    if bag == BACKPACK_CONTAINER then
        PutItemInBackpack()
    else
        PutItemInBag(bag + CONTAINER_BAG_OFFSET)
    end
end

local function SwapInProgress(kind, record)
    for _, slot in ipairs(kind.slots) do
        if IsInventoryItemLocked(slot) then
            return true
        end
    end
    if record.placed then
        local bag, bagSlot = FindBagSlotByGUID(record.placed)
        local info = bag and C_Container.GetContainerItemInfo(bag, bagSlot)
        return info and info.isLocked or false
    end
    return false
end

local function ItemID(link)
    return tonumber(link and link:match("|Hitem:(%d+)"))
end

local function RecordPlacedAt(guid)
    if not guid then
        return nil
    end
    for _, kind in ipairs(ALL_KINDS) do
        local record = RecordsOf(kind)[kind.name]
        if record and record.placed == guid then
            return record
        end
    end
end

local function PutOn(kind)
    if WornGearSlot(kind) then
        return false
    end
    local target = kind.putOnSlot()
    if IsInventoryItemLocked(target) then
        if kind.zone then
            retryOnItemUnlocked = true
        end
        return false
    end
    local bag, bagSlot = FirstCandidate(kind)
    if not bag then
        if kind.zone and not bagsSeen then
            retryOnBagUpdate = true
        end
        return false
    end
    local atTarget = GUIDAtEquipmentSlot(target)
    -- Another kind's item is about to leave this slot, so what to put back is what that kind took out.
    local under = RecordPlacedAt(atTarget)
    local record = { slot = target, placed = GUIDAtBag(bag, bagSlot) }
    if under then
        record.removed, record.link = under.removed, under.link
    else
        record.removed, record.link = atTarget, GetInventoryItemLink("player", target)
    end
    if not Equip(bag, bagSlot, target) then
        return false
    end
    RecordsOf(kind)[kind.name] = record
    if under then
        under.back = true
    end
    return true
end

local function GiveUpOnPutBack(kind, record)
    ns.Print(record.link .. " could not be put back on.")
    RecordsOf(kind)[kind.name] = nil
end

local function PutBack(kind, record, slot)
    if record.removed then
        local bag, bagSlot = FindBagSlotByGUID(record.removed)
        if not bag then
            if bagsSeen then
                GiveUpOnPutBack(kind, record)
            else
                retryOnBagUpdate = true
            end
            return
        end
        if C_Container.GetContainerItemInfo(bag, bagSlot).isLocked then
            retryOnItemUnlocked = true
        else
            record.back = true
            if not Equip(bag, bagSlot, slot) then
                GiveUpOnPutBack(kind, record)
            end
        end
        return
    end
    local bag = FirstBagWithFreeSlot()
    if not bag then
        if not record.noRoomShown then
            ns.Print(("no room in your bags, so %s stays on until you free up space."):format(
                GetInventoryItemLink("player", slot)))
            record.noRoomShown = true
        end
        retryOnBagUpdate = true
        return
    end
    record.back = true
    TakeOff(slot, bag)
end

local function HoldKind(kind)
    ns.db.char.zoneHolds[kind.name] = true
end

-- An item that left its slots on its own was taken by the player, who then owns the slot until leaving the place.
local function DropRecord(kind, record)
    RecordsOf(kind)[kind.name] = nil
    if record.placed and not record.back and not setSwapPending then
        if kind.zone then
            HoldKind(kind)
        end
        for _, zoneKind in ipairs(ZONE_KINDS) do
            if zoneKind.enabled() and zoneKind.putOnSlot() == record.slot then
                HoldKind(zoneKind)
            end
        end
    end
end

local function ZoneKindActive(kind, place)
    return kind.enabled() and place ~= nil and InPlaces(kind.places, place)
        and not ns.db.char.zoneHolds[kind.name] and not UnitOnTaxi("player")
end

local function AnyZoneKindEnabled()
    for _, kind in ipairs(ZONE_KINDS) do
        if kind.enabled() then
            return true
        end
    end
    return false
end

local function AnyZoneKindActive(place)
    for _, kind in ipairs(ZONE_KINDS) do
        if ZoneKindActive(kind, place) then
            return true
        end
    end
    return false
end

local function Keeps(kind, slot, mounted, place)
    if not kind.zone then
        return mounted
    end
    return place == nil or UnitOnTaxi("player") or (ZoneKindActive(kind, place) and slot == kind.putOnSlot())
end

local function ReleaseHolds(place)
    local holds = ns.db.char.zoneHolds
    for _, kind in ipairs(ZONE_KINDS) do
        if holds[kind.name] and not InPlaces(kind.places, place) then
            holds[kind.name] = nil
        end
    end
end

local function ReleaseAllHolds()
    local holds = ns.db.char.zoneHolds
    for name in pairs(holds) do
        holds[name] = nil
    end
end

-- A record outlives its put-back until the next trigger, and the set may put that same gear on again, which the record would then undo.
local function DropRecordsOfRemovedGear()
    for _, kind in ipairs(ALL_KINDS) do
        local record = RecordsOf(kind)[kind.name]
        if record and record.placed and not GUIDHeldSlot(kind, record.placed) and not SwapInProgress(kind, record) then
            DropRecord(kind, record)
        end
    end
end

local function SetClaimsWornGear(kind, wornSlot, ignored, itemIDs)
    local wornID = GetInventoryItemID("player", wornSlot)
    for _, slot in ipairs(kind.slots) do
        if not ignored[slot] and itemIDs[slot] == wornID then
            return true
        end
    end
    return false
end

-- A set that ignores the slot the managed gear replaced still lets the removed item go back there.
local function YieldToSet(kind, record, ignored)
    if ignored[record.slot] then
        record.placed = nil
    else
        RecordsOf(kind)[kind.name] = nil
    end
end

local function HasRecords()
    return next(ns.db.char.mountRecords) ~= nil or next(ns.db.char.zoneRecords) ~= nil
end

local function ReleaseSlotsTakenBySet(setID)
    if not HasRecords() then
        return
    end
    DropRecordsOfRemovedGear()
    local ignored = C_EquipmentSet.GetIgnoredSlots(setID) or {}
    local itemIDs = C_EquipmentSet.GetItemIDs(setID) or {}
    for _, kind in ipairs(ALL_KINDS) do
        local record = RecordsOf(kind)[kind.name]
        local wornSlot = record and record.placed and GUIDHeldSlot(kind, record.placed)
        if wornSlot and SetClaimsWornGear(kind, wornSlot, ignored, itemIDs) then
            YieldToSet(kind, record, ignored)
        end
    end
end

-- The slot a put-back works on, or nil once the record has nothing left to undo.
local function PutBackSlot(kind, record)
    if record.placed then
        return GUIDHeldSlot(kind, record.placed)
    end
    if GUIDAtEquipmentSlot(record.slot) ~= record.removed then
        return record.slot
    end
end

-- The zone kind that takes over a slot a record gives up, in one swap. It stays out when the item to put back is one of its own, because the plain put-back returns that item and the kind then finds it worn.
local function HeirOf(record, slot, place)
    if not record.placed then
        return nil
    end
    for _, kind in ipairs(ZONE_KINDS) do
        if ZoneKindActive(kind, place) and kind.putOnSlot() == slot
            and not RecordsOf(kind)[kind.name] and not WornGearSlot(kind) and FirstCandidate(kind)
            and not MatchesKind(kind, ItemID(record.link), record.link) then
            return kind
        end
    end
end

local function NeedsPlace()
    return AnyZoneKindEnabled() or next(ns.db.char.zoneRecords) ~= nil or next(ns.db.char.zoneHolds) ~= nil
end

local function HasWork(place)
    return HasRecords() or putOnRequested or AnyZoneKindActive(place)
end

-- A mount kind takes part only while mounted, a zone kind only while active.
local function TakesPart(kind, record, mounted, place)
    if kind.zone then
        return ZoneKindActive(kind, place)
    end
    return mounted and (record ~= nil or kind.enabled())
end

-- The only place managed gear changes.
local function SettleGear()
    if not ns.db then
        return
    end
    local place = NeedsPlace() and CurrentPlace() or nil
    if place then
        ReleaseHolds(place)
    end
    if not HasWork(place) then
        retryOnItemUnlocked, retryOnBagUpdate, setSwapPending = false, false, false
        return
    end
    if IsBlocked() then
        return
    end
    retryOnItemUnlocked, retryOnBagUpdate = false, false
    local mounted = IsMountedForSwap()
    local inFlight = false
    local inProgress = {}
    -- Finished records go first, so a kind whose put-back is done can take over its slot in this same run.
    for _, kind in ipairs(ALL_KINDS) do
        local record = RecordsOf(kind)[kind.name]
        if record and SwapInProgress(kind, record) then
            retryOnItemUnlocked = true
            inFlight = true
            inProgress[kind] = true
        elseif record and not PutBackSlot(kind, record) then
            DropRecord(kind, record)
        end
    end
    for _, kind in ipairs(ALL_KINDS) do
        local record = RecordsOf(kind)[kind.name]
        local slot = record and not inProgress[kind] and PutBackSlot(kind, record)
        if slot then
            if Keeps(kind, slot, mounted, place) then
                record.back = nil
                record.noRoomShown = nil
            else
                local heir = HeirOf(record, slot, place)
                if not (heir and PutOn(heir)) then
                    PutBack(kind, record, slot)
                    -- A zone item put back from a slot its row no longer names may belong in another slot here, which only a run after the swap can see.
                    if kind.zone then
                        retryOnItemUnlocked = true
                    end
                end
            end
        end
    end
    local claimed = {}
    for _, kind in ipairs(ALL_KINDS) do
        local record = RecordsOf(kind)[kind.name]
        if TakesPart(kind, record, mounted, place) then
            local worn = WornGearSlot(kind)
            if worn then
                claimed[worn] = true
            elseif not record and (kind.zone or putOnRequested) then
                local target = kind.putOnSlot()
                if not claimed[target] and PutOn(kind) then
                    claimed[target] = true
                end
            end
        end
    end
    putOnRequested = false
    if not inFlight then
        setSwapPending = false
    end
end

local function EquipSet(setName)
    local setID = C_EquipmentSet.GetEquipmentSetID(setName)
    if not setID then
        ns.Print(('equipment set "%s" not found.'):format(setName))
        return
    end
    local _, _, _, isEquipped, _, _, _, numLost = C_EquipmentSet.GetEquipmentSetInfo(setID)
    if isEquipped then
        ReleaseSlotsTakenBySet(setID)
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
    ReleaseSlotsTakenBySet(setID)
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
    if layoutAfterEditMode then
        layoutAfterEditMode = nil
        -- Let Blizzard finish closing Edit Mode first.
        C_Timer.After(0, ns.ApplyCurrent)
    end
end

function ns.Apply(group, withGear)
    local key = ns.SPEC_KEYS[group]
    if not key or not ns.db then
        return
    end
    FollowEquipmentSetRenames()
    if InCombatLockdown() then
        applyAfterCombat = { group = group, withGear = withGear or (applyAfterCombat and applyAfterCombat.withGear) }
        return
    end
    if withGear then
        ReleaseAllHolds()
        setSwapPending = true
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

-- The set goes on first, then the managed gear is settled against it.
function ns.ApplyNow()
    ns.Apply(ns.ActiveGroup(), true)
    SettleGear()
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
frame:RegisterEvent("PLAYER_MOUNT_DISPLAY_CHANGED")
frame:RegisterEvent("PLAYER_ALIVE")
frame:RegisterEvent("ZONE_CHANGED")
frame:RegisterEvent("ZONE_CHANGED_INDOORS")
frame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
frame:RegisterEvent("PLAYER_UNGHOST")
frame:RegisterEvent("PLAYER_CONTROL_LOST")
frame:RegisterEvent("PLAYER_CONTROL_GAINED")
frame:RegisterEvent("ITEM_UNLOCKED")
frame:RegisterEvent("BAG_UPDATE_DELAYED")
frame:RegisterUnitEvent("UNIT_SPELLCAST_STOP", "player")
frame:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player")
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
        -- Every loading screen can leave the player dismounted.
        C_Timer.After(0, SettleGear)
        -- The map can take a moment to be known after a loading screen, and a player who stands still crosses no zone event.
        if ns.db and AnyZoneKindEnabled() then
            C_Timer.After(1, SettleGear)
            C_Timer.After(4, SettleGear)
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
    elseif event == "UNIT_SPELLCAST_STOP" then
        local applyGear = gearAfterCast
        gearAfterCast = nil
        -- The cast is still reported until this event has been handled. The new spec's set goes on before mount gear is settled against it.
        C_Timer.After(0, function()
            if applyGear then
                ns.Apply(ns.ActiveGroup(), true)
            end
            SettleGear()
        end)
    elseif event == "PLAYER_REGEN_ENABLED" then
        if applyAfterCombat then
            local work = applyAfterCombat
            applyAfterCombat = nil
            ns.Apply(work.group, work.withGear)
        end
        SettleGear()
    elseif event == "PLAYER_MOUNT_DISPLAY_CHANGED" then
        putOnRequested = IsMountedForSwap()
        -- The game can report a cast that dismounted the player a frame later.
        C_Timer.After(0, SettleGear)
    elseif event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST"
        or event == "PLAYER_CONTROL_LOST" or event == "PLAYER_CONTROL_GAINED"
        or event == "UNIT_SPELLCAST_CHANNEL_STOP" or event == "ZONE_CHANGED"
        or event == "ZONE_CHANGED_INDOORS" or event == "ZONE_CHANGED_NEW_AREA" then
        C_Timer.After(0, SettleGear)
    elseif event == "ITEM_UNLOCKED" then
        if retryOnItemUnlocked then
            C_Timer.After(0, SettleGear)
        end
    elseif event == "BAG_UPDATE_DELAYED" then
        bagsSeen = true
        if retryOnBagUpdate then
            C_Timer.After(0, SettleGear)
        end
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
    {
        key = "sealSlot",
        label = "Royal Seal of Eldre'Thalas",
        listed = function() return ns.PLACE_SEAL_ID ~= nil end,
        valueLabels = ns.SLOT_LABELS,
    },
    { key = "forestSlot", label = ns.FOREST_TRINKET_NAME, valueLabels = ns.SLOT_LABELS },
}

--- Returns what the spec changes, in display order.
function ns.SpecChanges(specKey)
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
    for _, change in ipairs(ns.SpecChanges(specKey)) do
        local text = change.missing and change.value .. " (not found)" or change.value
        parts[#parts + 1] = ("%s: %s"):format(change.label, text)
    end
    return #parts > 0 and table.concat(parts, "; ") or "nothing to swap"
end

local function DescribeMount()
    local profile = ns.db.profile
    local parts = {}
    if profile.carrotSlot then
        parts[#parts + 1] = "Carrot on a Stick: " .. ns.SLOT_LABELS[profile.carrotSlot]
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
    return "Zone Trinkets: Argent Dawn trinket: " .. ns.SLOT_LABELS[slot]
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
    ns.Print(DescribeMount())
    ns.Print(DescribeZoneTrinkets())
    ns.Print(DescribeAutoPush())
end

SLASH_SPECSWAPFOREVER1 = "/ssf"
SlashCmdList.SPECSWAPFOREVER = function(message)
    message = strtrim(message or ""):lower()
    if message == "apply" then
        ns.ApplyNow()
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
