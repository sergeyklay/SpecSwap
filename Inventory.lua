local _, ns = ...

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

ns.Inventory = {
    MatchesKind = MatchesKind,
    WornGearSlot = WornGearSlot,
    GUIDAtBag = GUIDAtBag,
    GUIDAtEquipmentSlot = GUIDAtEquipmentSlot,
    GUIDHeldSlot = GUIDHeldSlot,
    FirstCandidate = FirstCandidate,
    FindBagSlotByGUID = FindBagSlotByGUID,
    FirstBagWithFreeSlot = FirstBagWithFreeSlot,
    SwapInProgress = SwapInProgress,
    ItemID = ItemID,
}
