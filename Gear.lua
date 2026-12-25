local _, ns = ...

local Print = ns.Addon.Print
local CurrentPlace = ns.Location.CurrentPlace
local InPlaces = ns.Location.InPlaces
local ZONE_KINDS = ns.GearKinds.ZONE_KINDS
local ALL_KINDS = ns.GearKinds.ALL_KINDS
local MatchesKind = ns.Inventory.MatchesKind
local WornGearSlot = ns.Inventory.WornGearSlot
local GUIDAtBag = ns.Inventory.GUIDAtBag
local GUIDAtEquipmentSlot = ns.Inventory.GUIDAtEquipmentSlot
local GUIDHeldSlot = ns.Inventory.GUIDHeldSlot
local FirstCandidate = ns.Inventory.FirstCandidate
local FindBagSlotByGUID = ns.Inventory.FindBagSlotByGUID
local FirstBagWithFreeSlot = ns.Inventory.FirstBagWithFreeSlot
local SwapInProgress = ns.Inventory.SwapInProgress
local ItemID = ns.Inventory.ItemID

local function RecordsOf(kind)
    return kind.zone and ns.db.char.zoneRecords or ns.db.char.mountRecords
end

local SET_SWAP_WAIT_SECONDS = 5

local putOnRequested = false
-- Set from the moment a set swap starts until a settle finds nothing in flight, so the gear the set takes off is not read as the player's own change.
local setSwapPending = false
-- Managed gear waits while a set swap the addon requested is unfinished, so no run sees the set's swap half done.
local awaitedSetSwap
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
    Print(record.link .. " could not be put back on.")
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
            Print(("no room in your bags, so %s stays on until you free up space."):format(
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
    if awaitedSetSwap ~= nil then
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

local function BeginSetSwap()
    ReleaseAllHolds()
    setSwapPending = true
end

local function AwaitSetSwap()
    local request = {}
    awaitedSetSwap = request
    -- The game may never report the swap's end, and managed gear must not wait forever.
    C_Timer.After(SET_SWAP_WAIT_SECONDS, function()
        if awaitedSetSwap == request then
            awaitedSetSwap = nil
            SettleGear()
        end
    end)
end

local function EndSetSwap()
    awaitedSetSwap = nil
    setSwapPending = true
    C_Timer.After(0, SettleGear)
end

local function SettleNextFrame()
    C_Timer.After(0, SettleGear)
end

local function OnEnteringWorld()
    -- Every loading screen can leave the player dismounted.
    C_Timer.After(0, SettleGear)
    -- The map can take a moment to be known after a loading screen, and a player who stands still crosses no zone event.
    if ns.db and AnyZoneKindEnabled() then
        C_Timer.After(1, SettleGear)
        C_Timer.After(4, SettleGear)
    end
end

local function OnMountChanged()
    putOnRequested = IsMountedForSwap()
    -- The game can report a cast that dismounted the player a frame later.
    C_Timer.After(0, SettleGear)
end

local function OnItemUnlocked()
    if retryOnItemUnlocked then
        C_Timer.After(0, SettleGear)
    end
end

local function OnBagsUpdated()
    bagsSeen = true
    if retryOnBagUpdate then
        C_Timer.After(0, SettleGear)
    end
end

ns.Gear = {
    SettleGear = SettleGear,
    SettleNextFrame = SettleNextFrame,
    ReleaseSlotsTakenBySet = ReleaseSlotsTakenBySet,
    BeginSetSwap = BeginSetSwap,
    AwaitSetSwap = AwaitSetSwap,
    EndSetSwap = EndSetSwap,
    OnEnteringWorld = OnEnteringWorld,
    OnMountChanged = OnMountChanged,
    OnItemUnlocked = OnItemUnlocked,
    OnBagsUpdated = OnBagsUpdated,
}
