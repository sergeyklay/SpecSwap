-- Load(options) runs the Lua files that SpecSwapForever.toc lists in a fresh
-- fake client and returns its state.

local Wow = {}

local ADDON_NAME = "SpecSwapForever"
local PRESET_LAYOUTS = { "Modern", "Classic", "Gamepad" }

local originalPrint = print

-- From Gethe/wow-ui-source 733304d.
local CLIENT_CONSTANTS = {
    INVSLOT_FEET = 8,
    INVSLOT_HAND = 10,
    INVSLOT_TRINKET1 = 13,
    INVSLOT_TRINKET2 = 14,
    BACKPACK_CONTAINER = 0,
    NUM_BAG_SLOTS = 4,
    CONTAINER_BAG_OFFSET = 30,
}
local BACKPACK_SIZE = 16

local EQUIP_LOCATION_SLOTS = {
    INVTYPE_TRINKET = { [13] = true, [14] = true },
    INVTYPE_HAND = { [10] = true },
    INVTYPE_FEET = { [8] = true },
}

-- The UiMap table of the wago.tools DB2 export for product wowf, build 1.60.1.71427, as mapID, name, parentMapID, and mapType. Dungeons have no UiMap in Forever, so a test that needs a child map adds one to game.uiMaps.
local UI_MAPS = {
    [947] = { mapID = 947, name = "Azeroth", parentMapID = 0, mapType = 1 },
    [1411] = { mapID = 1411, name = "Durotar", parentMapID = 1414, mapType = 3 },
    [1412] = { mapID = 1412, name = "Mulgore", parentMapID = 1414, mapType = 3 },
    [1413] = { mapID = 1413, name = "The Barrens", parentMapID = 1414, mapType = 3 },
    [1414] = { mapID = 1414, name = "Kalimdor", parentMapID = 947, mapType = 2 },
    [1415] = { mapID = 1415, name = "Eastern Kingdoms", parentMapID = 947, mapType = 2 },
    [1416] = { mapID = 1416, name = "Alterac Mountains", parentMapID = 1415, mapType = 3 },
    [1417] = { mapID = 1417, name = "Arathi Highlands", parentMapID = 1415, mapType = 3 },
    [1418] = { mapID = 1418, name = "Badlands", parentMapID = 1415, mapType = 3 },
    [1419] = { mapID = 1419, name = "Blasted Lands", parentMapID = 1415, mapType = 3 },
    [1420] = { mapID = 1420, name = "Tirisfal Glades", parentMapID = 1415, mapType = 3 },
    [1421] = { mapID = 1421, name = "Silverpine Forest", parentMapID = 1415, mapType = 3 },
    [1422] = { mapID = 1422, name = "Western Plaguelands", parentMapID = 1415, mapType = 3 },
    [1423] = { mapID = 1423, name = "Eastern Plaguelands", parentMapID = 1415, mapType = 3 },
    [1424] = { mapID = 1424, name = "Hillsbrad Foothills", parentMapID = 1415, mapType = 3 },
    [1425] = { mapID = 1425, name = "The Hinterlands", parentMapID = 1415, mapType = 3 },
    [1426] = { mapID = 1426, name = "Dun Morogh", parentMapID = 1415, mapType = 3 },
    [1427] = { mapID = 1427, name = "Searing Gorge", parentMapID = 1415, mapType = 3 },
    [1428] = { mapID = 1428, name = "Burning Steppes", parentMapID = 1415, mapType = 3 },
    [1429] = { mapID = 1429, name = "Elwynn Forest", parentMapID = 1415, mapType = 3 },
    [1430] = { mapID = 1430, name = "Deadwind Pass", parentMapID = 1415, mapType = 3 },
    [1431] = { mapID = 1431, name = "Duskwood", parentMapID = 1415, mapType = 3 },
    [1432] = { mapID = 1432, name = "Loch Modan", parentMapID = 1415, mapType = 3 },
    [1433] = { mapID = 1433, name = "Redridge Mountains", parentMapID = 1415, mapType = 3 },
    [1434] = { mapID = 1434, name = "Stranglethorn Vale", parentMapID = 1415, mapType = 3 },
    [1435] = { mapID = 1435, name = "Swamp of Sorrows", parentMapID = 1415, mapType = 3 },
    [1436] = { mapID = 1436, name = "Westfall", parentMapID = 1415, mapType = 3 },
    [1437] = { mapID = 1437, name = "Wetlands", parentMapID = 1415, mapType = 3 },
    [1438] = { mapID = 1438, name = "Teldrassil", parentMapID = 1414, mapType = 3 },
    [1439] = { mapID = 1439, name = "Darkshore", parentMapID = 1414, mapType = 3 },
    [1440] = { mapID = 1440, name = "Ashenvale", parentMapID = 1414, mapType = 3 },
    [1441] = { mapID = 1441, name = "Thousand Needles", parentMapID = 1414, mapType = 3 },
    [1442] = { mapID = 1442, name = "Stonetalon Mountains", parentMapID = 1414, mapType = 3 },
    [1443] = { mapID = 1443, name = "Desolace", parentMapID = 1414, mapType = 3 },
    [1444] = { mapID = 1444, name = "Feralas", parentMapID = 1414, mapType = 3 },
    [1445] = { mapID = 1445, name = "Dustwallow Marsh", parentMapID = 1414, mapType = 3 },
    [1446] = { mapID = 1446, name = "Tanaris", parentMapID = 1414, mapType = 3 },
    [1447] = { mapID = 1447, name = "Azshara", parentMapID = 1414, mapType = 3 },
    [1448] = { mapID = 1448, name = "Felwood", parentMapID = 1414, mapType = 3 },
    [1449] = { mapID = 1449, name = "Un'Goro Crater", parentMapID = 1414, mapType = 3 },
    [1450] = { mapID = 1450, name = "Moonglade", parentMapID = 1414, mapType = 3 },
    [1451] = { mapID = 1451, name = "Silithus", parentMapID = 1414, mapType = 3 },
    [1452] = { mapID = 1452, name = "Winterspring", parentMapID = 1414, mapType = 3 },
    [1453] = { mapID = 1453, name = "Stormwind City", parentMapID = 1415, mapType = 3 },
    [1454] = { mapID = 1454, name = "Orgrimmar", parentMapID = 1414, mapType = 3 },
    [1455] = { mapID = 1455, name = "Ironforge", parentMapID = 1415, mapType = 3 },
    [1456] = { mapID = 1456, name = "Thunder Bluff", parentMapID = 1414, mapType = 3 },
    [1457] = { mapID = 1457, name = "Darnassus", parentMapID = 1414, mapType = 3 },
    [1458] = { mapID = 1458, name = "Undercity", parentMapID = 1415, mapType = 3 },
    [1459] = { mapID = 1459, name = "Alterac Valley", parentMapID = 1424, mapType = 6 },
    [1460] = { mapID = 1460, name = "Warsong Gulch", parentMapID = 1413, mapType = 6 },
    [1461] = { mapID = 1461, name = "Arathi Basin", parentMapID = 1417, mapType = 6 },
    [1463] = { mapID = 1463, name = "Eastern Kingdoms", parentMapID = 0, mapType = 2 },
    [1464] = { mapID = 1464, name = "Kalimdor", parentMapID = 0, mapType = 2 },
    [2482] = { mapID = 2482, name = "Mount Hyjal", parentMapID = 1414, mapType = 3 },
    [2521] = { mapID = 2521, name = "Zephras Isle", parentMapID = 947, mapType = 3 },
    [2524] = { mapID = 2524, name = "Darkspear Islands", parentMapID = 1414, mapType = 6 },
    [2548] = { mapID = 2548, name = "Riverglades", parentMapID = 1415, mapType = 3 },
    [2652] = { mapID = 2652, name = "Shen'dralas", parentMapID = 1414, mapType = 3 },
    [2665] = { mapID = 2665, name = "Zephras Isle", parentMapID = 0, mapType = 3 },
}

-- AreaTable names of build 1.60.1.71427 for the subzones of the area groups, and the one a test reads in another zone.
local AREA_NAMES = {
    [35] = "Booty Bay",
    [16590] = "Verdant Labyrinth",
    [16805] = "The Undergrove",
    [17180] = "The Barrow Deeps",
    [17183] = "Blackmaw Den",
    [17185] = "Fungi Forest",
    [17188] = "Lair of the Seer",
}

local DEFAULT_PLACE = { instanceType = "none", instanceID = 1, uiMapID = 1411, subzone = "" }

-- Compiled once per run: a client loads the same .toc files again and again.
local chunks = {}

local function Chunk(file)
    chunks[file] = chunks[file] or assert(loadfile(file))
    return chunks[file]
end

-- By item ID, for C_Item.GetItemInfoInstant. Never cleared, so items made
-- when a spec file loads outlive Wow.Unload.
local knownItems = {}

-- guid tells two copies of one item apart; id and enchant make up the link.
function Wow.Item(fields)
    assert(fields.guid and fields.id and fields.name, "Wow.Item needs guid, id, and name")
    local item = {
        guid = fields.guid,
        id = fields.id,
        enchant = fields.enchant,
        equipLoc = fields.equipLoc,
        bound = fields.bound ~= false,
        locked = fields.locked or false,
        name = fields.name,
    }
    item.link = ("|cffffffff|Hitem:%d:%s::::::::|h[%s]|h|r"):format(
        item.id, item.enchant and tostring(item.enchant) or "", item.name)
    knownItems[item.id] = item
    return item
end

local function CopyFlat(values)
    local copy = {}
    for key, value in pairs(values) do
        copy[key] = value
    end
    return copy
end

local function NewBags(given)
    local bags = {}
    for bag = CLIENT_CONSTANTS.BACKPACK_CONTAINER, CLIENT_CONSTANTS.NUM_BAG_SLOTS do
        local options = given[bag] or {}
        bags[bag] = {
            size = options.size or (bag == CLIENT_CONSTANTS.BACKPACK_CONTAINER and BACKPACK_SIZE or 0),
            family = options.family or 0,
            items = CopyFlat(options.items or {}),
        }
    end
    return bags
end

local function DeepCopy(value)
    if type(value) ~= "table" then
        return value
    end
    local copy = {}
    for key, inner in pairs(value) do
        copy[key] = DeepCopy(inner)
    end
    return copy
end

-- Like AceDB's copyDefaults, a default fills only a nil value, so a saved
-- false stays false, and a default table fills the saved table beside it.
local function FillDefaults(profile, defaults)
    for key, value in pairs(defaults) do
        if type(value) == "table" then
            if type(profile[key]) ~= "table" then
                profile[key] = {}
            end
            FillDefaults(profile[key], value)
        elseif profile[key] == nil then
            profile[key] = value
        end
    end
end

local function ResetInPlace(profile, defaults)
    for key in pairs(profile) do
        profile[key] = nil
    end
    FillDefaults(profile, defaults)
end

local function ReadTocField(field)
    local pattern = "^##%s*" .. field:gsub("%p", "%%%0") .. ":%s*(.-)%s*$"
    for line in io.lines("SpecSwapForever.toc") do
        local value = line:match(pattern)
        if value then
            return value
        end
    end
end

function Wow.AddonFiles()
    local files = {}
    for line in io.lines("SpecSwapForever.toc") do
        local file = line:match("^%s*([^#%s].-)%s*$")
        if file and file:match("%.lua$") then
            files[#files + 1] = file
        end
    end
    return files
end

function Wow.Load(options)
    options = options or {}
    local game = {
        sets = options.sets or {},
        layouts = {},
        activeLayout = 1,
        group = options.group or 1,
        inCombat = false,
        casting = false,
        channeling = false,
        editModeActive = false,
        useEquipmentSetResult = true,
        cvars = {
            cooldownViewerEnabled = "0",
            nameplateShowSelf = "0",
            AutoPushSpellToActionBar = "1",
        },
        cvarsLoaded = options.cvarsLoaded ~= false,
        pendingCVarCallbacks = {},
        printed = {},
        usedSets = {},
        activatedLayouts = {},
        registered = {},
        registeredUnits = {},
        registryCallbacks = {},
        optionsPage = {},
        subcategories = {},
        settings = {},
        requestedGroups = {},
        numSpecGroups = options.numSpecGroups or 2,
        dataObjects = {},
        minimapButtons = {},
        compartmentEntries = {},
        dbCallbacks = {},
        worn = CopyFlat(options.worn or {}),
        bags = NewBags(options.bags or {}),
        bagsLoaded = options.bagsLoaded ~= false,
        mounted = options.mounted or false,
        onTaxi = false,
        dead = options.dead or false,
        deferSwaps = options.deferSwaps or false,
        lateSetSwaps = options.lateSetSwaps or false,
        queuedSetSwaps = {},
        cursor = nil,
        locks = {},
        pendingSwaps = {},
        slotChanges = {},
        refusedSwaps = 0,
        castsInterrupted = 0,
        class = options.class or "WARRIOR",
        faction = options.faction or "Alliance",
        uiMaps = DeepCopy(UI_MAPS),
        areaNames = options.areaNames or CopyFlat(AREA_NAMES),
        now = 0,
        timers = {},
        timerCount = 0,
    }
    -- A false uiMapID stands for the nil the game returns before it knows the map.
    game.place = CopyFlat(DEFAULT_PLACE)
    for key, value in pairs(options.place or {}) do
        game.place[key] = value
    end
    for name, value in pairs(CLIENT_CONSTANTS) do
        _G[name] = value
    end
    for name, value in pairs(options.cvars or {}) do
        game.cvars[name] = value
    end
    for _, name in ipairs(PRESET_LAYOUTS) do
        table.insert(game.layouts, { layoutName = name, layoutType = 0 })
    end
    for _, name in ipairs(options.layouts or {}) do
        table.insert(game.layouts, { layoutName = name, layoutType = 1 })
    end

    print = function(message)
        table.insert(game.printed, message)
    end
    strtrim = function(text)
        return (text:gsub("^%s+", ""):gsub("%s+$", ""))
    end
    SlashCmdList = {}
    ERR_CLIENT_LOCKED_OUT = "You can't do that right now."
    InCombatLockdown = function() return game.inCombat end
    UnitCastingInfo = function()
        if game.casting then
            return "Hearthstone"
        end
    end
    UnitChannelInfo = function()
        if game.channeling then
            return "Fishing"
        end
    end
    C_Timer = {
        After = function(delay, callback)
            if delay <= 0 then
                callback()
                return
            end
            game.timerCount = game.timerCount + 1
            table.insert(game.timers, { due = game.now + delay, order = game.timerCount, callback = callback })
        end,
    }
    C_CVar = {
        GetCVar = function(name) return game.cvars[name] end,
        SetCVar = function(name, value) game.cvars[name] = value end,
    }
    EventUtil = {
        ContinueOnVariablesLoaded = function(callback)
            if game.cvarsLoaded then
                callback()
            else
                table.insert(game.pendingCVarCallbacks, callback)
            end
        end,
    }
    C_SpecializationInfo = {
        GetActiveSpecGroup = function() return game.group end,
        SetActiveSpecGroup = function(groupIndex)
            table.insert(game.requestedGroups, groupIndex)
        end,
    }
    GetNumSpecGroups = function() return game.numSpecGroups end

    -- Like the game, every change of gear exchanges what two locations hold.
    local function Key(location)
        return location.worn and ("worn:" .. location.worn) or (location.bag .. ":" .. location.slot)
    end

    local function ItemAt(location)
        if location.worn then
            return game.worn[location.worn]
        end
        local bag = game.bags[location.bag]
        return game.bagsLoaded and bag and bag.items[location.slot] or nil
    end

    local function SetItemAt(location, item)
        if location.worn then
            game.worn[location.worn] = item
        else
            game.bags[location.bag].items[location.slot] = item
        end
    end

    local function IsWornLocked(slot)
        return game.locks[Key({ worn = slot })] or (game.cursor and game.cursor.from.worn == slot) or false
    end

    local function IsBagLocked(bag, slot)
        local item = ItemAt({ bag = bag, slot = slot })
        return item ~= nil and (item.locked or game.locks[Key({ bag = bag, slot = slot })] or false)
    end

    local function FitsSlot(item, slot)
        local slots = EQUIP_LOCATION_SLOTS[item.equipLoc]
        return slots ~= nil and slots[slot] == true
    end

    -- Armor changes are refused in combat and during a channel (the game answers the put-back in a channel with "You can't do that right now."), and a change during a cast ends the cast. A bag move touches none of these.
    local function Complete(change)
        local wornSlots = {}
        for _, location in ipairs({ change.a, change.b }) do
            if location.worn then
                table.insert(wornSlots, location.worn)
            end
        end
        if #wornSlots > 0 and game.inCombat then
            game.refusedSwaps = game.refusedSwaps + 1
            return {}
        end
        if #wornSlots > 0 and game.channeling then
            game.refusedSwaps = game.refusedSwaps + 1
            return {}
        end
        if #wornSlots > 0 and game.casting then
            game.casting = false
            game.castsInterrupted = game.castsInterrupted + 1
        end
        local first, second = ItemAt(change.a), ItemAt(change.b)
        SetItemAt(change.a, second)
        SetItemAt(change.b, first)
        for _, slot in ipairs(wornSlots) do
            local item = game.worn[slot]
            table.insert(game.slotChanges, { slot = slot, guid = item and item.guid })
        end
        return wornSlots
    end

    local function Request(a, b, swap)
        local change = { a = a, b = b, swap = swap }
        if game.deferSwaps then
            if swap then
                swap.waiting = swap.waiting + 1
            end
            game.locks[Key(a)] = true
            game.locks[Key(b)] = true
            table.insert(game.pendingSwaps, change)
        else
            Complete(change)
        end
    end

    local function FirstUnclaimedEmptySlot(bag)
        local entry = game.bags[bag]
        if not (game.bagsLoaded and entry) then
            return nil
        end
        for slot = 1, entry.size do
            if not entry.items[slot] and not game.locks[Key({ bag = bag, slot = slot })] then
                return slot
            end
        end
    end

    IsMounted = function() return game.mounted end
    UnitOnTaxi = function() return game.onTaxi end
    UnitAffectingCombat = function() return game.inCombat end
    UnitIsDeadOrGhost = function() return game.dead end

    UnitClass = function(unit)
        assert(unit == "player", "the fake knows only the player")
        return game.class, game.class, 1
    end
    UnitFactionGroup = function(unit)
        assert(unit == "player", "the fake knows only the player")
        return game.faction, game.faction
    end
    GetInstanceInfo = function()
        return "Place", game.place.instanceType, 0, "", 0, 0, false, game.place.instanceID, 0, 0, false
    end
    C_Map = {
        GetBestMapForUnit = function(unit)
            assert(unit == "player", "the fake knows only the player")
            return game.place.uiMapID or nil
        end,
        GetMapInfo = function(mapID) return game.uiMaps[mapID] end,
        GetAreaInfo = function(areaID) return game.areaNames[areaID] end,
    }
    GetSubZoneText = function() return game.place.subzone end

    GetInventoryItemID = function(unit, slot)
        assert(unit == "player", "the fake knows only the player")
        local item = game.worn[slot]
        return item and item.id
    end
    GetInventoryItemLink = function(unit, slot)
        assert(unit == "player", "the fake knows only the player")
        local item = game.worn[slot]
        return item and item.link
    end
    -- The game function takes the slot alone; a unit argument would read as a slot.
    IsInventoryItemLocked = function(slot)
        assert(type(slot) == "number", "IsInventoryItemLocked takes the slot only")
        return IsWornLocked(slot)
    end

    C_Container = {
        GetContainerNumSlots = function(bag)
            local entry = game.bags[bag]
            return game.bagsLoaded and entry and entry.size or 0
        end,
        GetContainerItemInfo = function(bag, slot)
            local item = ItemAt({ bag = bag, slot = slot })
            if not item then
                return nil
            end
            return {
                iconFileID = 134400,
                stackCount = 1,
                isLocked = IsBagLocked(bag, slot),
                quality = 1,
                isReadable = false,
                hasLoot = false,
                hyperlink = item.link,
                isFiltered = false,
                hasNoValue = false,
                itemID = item.id,
                isBound = item.bound,
                itemName = item.name,
            }
        end,
        GetContainerNumFreeSlots = function(bag)
            local entry = game.bags[bag]
            if not (game.bagsLoaded and entry) then
                return 0, 0
            end
            local free = 0
            for slot = 1, entry.size do
                if not entry.items[slot] and not game.locks[Key({ bag = bag, slot = slot })] then
                    free = free + 1
                end
            end
            return free, entry.family
        end,
        PickupContainerItem = function(bag, slot)
            assert(not game.cursor, "the fake does not model a bag pickup with an item on the cursor")
            if ItemAt({ bag = bag, slot = slot }) and not IsBagLocked(bag, slot) then
                game.cursor = { item = ItemAt({ bag = bag, slot = slot }), from = { bag = bag, slot = slot } }
            end
        end,
    }

    ItemLocation = {
        CreateFromBagAndSlot = function(_, bag, slot) return { bag = bag, slot = slot } end,
        CreateFromEquipmentSlot = function(_, slot) return { worn = slot } end,
    }
    C_Item = {
        DoesItemExist = function(location) return ItemAt(location) ~= nil end,
        GetItemGUID = function(location)
            local item = ItemAt(location)
            return item and item.guid
        end,
        GetItemInfoInstant = function(itemID)
            local item = knownItems[itemID]
            if item then
                return item.id, "Armor", "Miscellaneous", item.equipLoc, 134400, 4, 0
            end
        end,
    }

    ClearCursor = function() game.cursor = nil end
    CursorHasItem = function() return game.cursor ~= nil end
    C_PaperDollInfo = {
        CursorCanGoInSlot = function(slot)
            return game.cursor ~= nil and FitsSlot(game.cursor.item, slot)
        end,
    }

    PickupInventoryItem = function(slot)
        local cursor = game.cursor
        if not cursor then
            local item = game.worn[slot]
            if item and not IsWornLocked(slot) then
                game.cursor = { item = item, from = { worn = slot } }
            end
            return
        end
        game.cursor = nil
        local displaced = game.worn[slot]
        if cursor.from.worn == slot or IsWornLocked(slot) or not FitsSlot(cursor.item, slot) then
            return
        end
        if cursor.from.worn and displaced and not FitsSlot(displaced, cursor.from.worn) then
            return
        end
        Request(cursor.from, { worn = slot })
    end

    local function PutCursorInBag(bag)
        local cursor = game.cursor
        local slot = cursor and cursor.from.worn and FirstUnclaimedEmptySlot(bag)
        if slot then
            game.cursor = nil
            Request(cursor.from, { bag = bag, slot = slot })
        end
    end
    PutItemInBackpack = function() PutCursorInBag(BACKPACK_CONTAINER) end
    PutItemInBag = function(containerID) PutCursorInBag(containerID - CONTAINER_BAG_OFFSET) end

    local function FindItem(item)
        for slot, worn in pairs(game.worn) do
            if worn.guid == item.guid then
                return { worn = slot }
            end
        end
        for bag = BACKPACK_CONTAINER, NUM_BAG_SLOTS do
            local entry = game.bags[bag]
            for slot = 1, entry.size do
                if entry.items[slot] and entry.items[slot].guid == item.guid then
                    return { bag = bag, slot = slot }
                end
            end
        end
    end

    local function WearSetItems(set, swap)
        local slots = {}
        for slot in pairs(set.items) do
            table.insert(slots, slot)
        end
        table.sort(slots)
        for _, slot in ipairs(slots) do
            local item = set.items[slot]
            local worn = game.worn[slot]
            local from = not (worn and worn.guid == item.guid) and FindItem(item)
            if from and not game.locks[Key(from)] and not IsWornLocked(slot) then
                Request(from, { worn = slot }, swap)
            end
        end
    end

    local function SetIsEquipped(set)
        if not set.items then
            return set.equipped or false
        end
        for slot, item in pairs(set.items) do
            local worn = game.worn[slot]
            if not (set.ignored and set.ignored[slot]) and not (worn and worn.guid == item.guid) then
                return false
            end
        end
        return true
    end

    local function ReportSwapEnd(swap)
        game.Fire("EQUIPMENT_SWAP_FINISHED", SetIsEquipped(swap.set), swap.setID)
    end

    local function StartSetSwap(setID)
        local swap = { setID = setID, set = game.sets[setID], waiting = 0 }
        WearSetItems(swap.set, swap)
        if swap.waiting == 0 then
            ReportSwapEnd(swap)
        end
    end

    C_AddOns = {
        GetAddOnMetadata = function(_, field) return ReadTocField(field) end,
    }

    hooksecurefunc = function(object, method, hook)
        local original = object[method]
        object[method] = function(...)
            local result = original(...)
            hook(...)
            return result
        end
    end
    EventRegistry = {
        RegisterCallback = function(_, event, callback, owner)
            game.registryCallbacks[event] = function(...) callback(owner, ...) end
        end,
    }

    local function NewRegion()
        local region = { shown = true, points = {} }
        function region:Show() self.shown = true end
        function region:Hide() self.shown = false end
        function region:IsShown() return self.shown end
        function region:ClearAllPoints() self.points = {} end
        function region:SetPoint(point, relative, ...)
            if type(relative) ~= "table" then
                relative = nil
            end
            table.insert(self.points, { point = point, relative = relative })
        end
        return region
    end

    -- Events.lua creates the event frame first; later frames are option pages.
    local frame
    CreateFrame = function()
        if frame then
            local page = NewRegion()
            page.scripts = {}
            page.fontStrings = {}
            function page:SetScript(script, handler) self.scripts[script] = handler end
            function page:CreateFontString(_, _, font)
                local text = NewRegion()
                text.font = font
                function text:SetJustifyH() end
                function text:SetFontObject(fontObject) self.font = fontObject end
                function text:SetText(value) self.text = value end
                function text:GetText() return self.text end
                table.insert(self.fontStrings, text)
                return text
            end
            function page:CreateTexture()
                local texture = NewRegion()
                function texture:SetAtlas(atlas) self.atlas = atlas end
                return texture
            end
            return page
        end
        frame = {
            RegisterEvent = function(_, event) game.registered[event] = true end,
            RegisterUnitEvent = function(_, event, unit)
                game.registered[event] = true
                game.registeredUnits[event] = unit
            end,
            UnregisterEvent = function(_, event)
                game.registered[event] = nil
                game.registeredUnits[event] = nil
            end,
            SetScript = function(self, _, script) self.script = script end,
        }
        return frame
    end
    GameFontHighlight = "GameFontHighlight"
    GameFontDisable = "GameFontDisable"
    -- Readable stand-ins for the game's color escape codes.
    NORMAL_FONT_COLOR = { WrapTextInColorCode = function(_, text) return text end }
    RED_FONT_COLOR = { WrapTextInColorCode = function(_, text) return "<red>" .. text .. "</red>" end }
    LINK_FONT_COLOR = { WrapTextInColorCode = function(_, text) return "<link>" .. text .. "</link>" end }

    C_EquipmentSet = {
        GetEquipmentSetIDs = function()
            local ids = {}
            for setID in pairs(game.sets) do
                table.insert(ids, setID)
            end
            return ids
        end,
        GetEquipmentSetID = function(name)
            for setID, set in pairs(game.sets) do
                if set.name == name then
                    return setID
                end
            end
        end,
        GetEquipmentSetInfo = function(setID)
            local set = game.sets[setID]
            if set then
                return set.name, 0, setID, SetIsEquipped(set), 0, 0, 0, set.lost or 0, 0
            end
        end,
        EquipmentSetContainsLockedItems = function(setID)
            return game.sets[setID].locked or false
        end,
        UseEquipmentSet = function(setID)
            table.insert(game.usedSets, setID)
            local set = game.sets[setID]
            if game.useEquipmentSetResult and set and set.items then
                if game.lateSetSwaps then
                    table.insert(game.queuedSetSwaps, setID)
                else
                    StartSetSwap(setID)
                end
            end
            return game.useEquipmentSetResult
        end,
        GetIgnoredSlots = function(setID)
            return CopyFlat(game.sets[setID].ignored or {})
        end,
        GetItemIDs = function(setID)
            local itemIDs = {}
            for slot, item in pairs(game.sets[setID].items or {}) do
                itemIDs[slot] = item.id
            end
            return itemIDs
        end,
    }

    C_EditMode = {
        GetLayouts = function() return { activeLayout = game.activeLayout } end,
        SetActiveLayout = function(index)
            game.activeLayout = index
            table.insert(game.activatedLayouts, index)
        end,
    }
    EditModeManagerFrame = {
        layoutInfo = {},
        GetLayouts = function() return game.layouts end,
        IsEditModeActive = function() return game.editModeActive end,
        ShowRenameLayoutDialog = function() end,
        RenameLayout = function(_, index, name)
            if name ~= "" then
                game.layouts[index].layoutName = name
            end
        end,
    }

    -- Like AceDB, fills in the active profile's defaults on first access.
    local function NewDatabase(defaults)
        local profiles = DeepCopy(options.profiles or {})
        profiles.Default = DeepCopy(options.profile or {})
        local char = options.char or {}
        FillDefaults(char, defaults.char)
        local db = {
            profiles = profiles,
            global = DeepCopy(options.global or {}),
            char = char,
            defaults = defaults,
            RegisterCallback = function(_, event, method)
                game.dbCallbacks[event] = game.dbCallbacks[event] or {}
                table.insert(game.dbCallbacks[event], method)
            end,
        }
        return setmetatable(db, {
            __index = function(_, key)
                if key ~= "profile" then
                    return nil
                end
                local profile = profiles.Default
                FillDefaults(profile, defaults.profile)
                rawset(db, "profile", profile)
                return profile
            end,
        })
    end

    -- LibDataBroker-1.1: NewDataObject refuses a name taken before.
    local brokerLibrary = {
        NewDataObject = function(_, name, object)
            if game.dataObjects[name] then
                return
            end
            game.dataObjects[name] = object
            return object
        end,
    }

    -- LibDBIcon-1.0, from its source: Show and Hide leave db.hide to the
    -- caller, Refresh rebinds the db and applies hide but not the
    -- compartment, and the compartment calls write db.showInCompartment.
    -- game.compartmentEntries stands for the game's list of AddOns menu
    -- entries, which the library appends to and removes from.
    local iconLibrary = {}

    function iconLibrary:IsRegistered(name)
        return game.minimapButtons[name] ~= nil
    end

    function iconLibrary:Register(name, object, db)
        assert(object.icon, "Can't register LDB objects without icons set!")
        assert(not game.minimapButtons[name], "Object '" .. name .. "' is already registered.")
        game.minimapButtons[name] = { dataObject = object, db = db, shown = not (db and db.hide) }
        if db and db.showInCompartment then
            self:AddButtonToCompartment(name)
        end
    end

    function iconLibrary:Show(name)
        local button = game.minimapButtons[name]
        if button then
            button.shown = true
        end
    end

    function iconLibrary:Hide(name)
        local button = game.minimapButtons[name]
        if button then
            button.shown = false
        end
    end

    function iconLibrary:Refresh(name, db)
        local button = game.minimapButtons[name]
        if button then
            button.db = db or button.db
            button.shown = not (button.db and button.db.hide)
        end
    end

    function iconLibrary:AddButtonToCompartment(name)
        local button = game.minimapButtons[name]
        if button and not button.compartmentData then
            if button.db then
                button.db.showInCompartment = true
            end
            button.compartmentData = { text = name, icon = button.dataObject.icon }
            table.insert(game.compartmentEntries, button.compartmentData)
        end
    end

    function iconLibrary:RemoveButtonFromCompartment(name)
        local button = game.minimapButtons[name]
        if button and button.compartmentData then
            for index, entry in ipairs(game.compartmentEntries) do
                if entry == button.compartmentData then
                    table.remove(game.compartmentEntries, index)
                    break
                end
            end
            button.compartmentData = nil
            if button.db then
                button.db.showInCompartment = nil
            end
        end
    end

    local aceLibrary = {
        New = function(_, _, defaults)
            game.db = NewDatabase(defaults)
            return game.db
        end,
        GetOptionsTable = function() return {} end,
        RegisterOptionsTable = function() end,
        AddToBlizOptions = function(_, _, name, parent)
            table.insert(game.subcategories, { name = name, parent = parent })
        end,
    }

    local libraries = { ["LibDataBroker-1.1"] = brokerLibrary, ["LibDBIcon-1.0"] = iconLibrary }
    LibStub = function(name)
        return libraries[name] or aceLibrary
    end

    local CATEGORY_ID = 42
    local page = game.optionsPage

    -- Like the game's initializers, a row can carry predicates that decide whether the list shows it.
    local function NewRow(kind, setting)
        local row = { kind = kind, name = setting.name, setting = setting, predicates = {} }
        function row:AddShownPredicate(predicate)
            table.insert(self.predicates, predicate)
        end
        table.insert(page, row)
        return row
    end
    Settings = {
        VarType = { String = "string", Boolean = "boolean" },
        RegisterVerticalLayoutCategory = function(name)
            local category = { name = name, GetID = function() return CATEGORY_ID end }
            local layout = {
                AddInitializer = function(_, initializer) table.insert(page, initializer) end,
            }
            return category, layout
        end,
        RegisterProxySetting = function(_, variable, _, name, default, getValue, setValue)
            local setting = {
                name = name,
                default = default,
                GetValue = function() return getValue() end,
                SetValue = function(_, value) setValue(value) end,
            }
            game.settings[variable] = setting
            return setting
        end,
        CreateDropdown = function(_, setting, getOptions, tooltip)
            setting.getOptions = getOptions
            setting.tooltip = tooltip
            return NewRow("dropdown", setting)
        end,
        CreateCheckbox = function(_, setting, tooltip)
            setting.tooltip = tooltip
            return NewRow("checkbox", setting)
        end,
        CreateControlTextContainer = function()
            local data = {}
            return {
                Add = function(_, value, label)
                    table.insert(data, { value = value, label = label })
                end,
                GetData = function() return data end,
            }
        end,
        RegisterAddOnCategory = function(category) game.category = category end,
        RegisterCanvasLayoutSubcategory = function(parent, page, name)
            local subcategory = { GetID = function() return CATEGORY_ID + 1 + #game.subcategories end }
            table.insert(game.subcategories, { name = name, parent = parent:GetID(), page = page, id = subcategory.GetID() })
            return subcategory
        end,
        OpenToCategory = function(categoryID) game.openedCategory = categoryID end,
    }
    CreateSettingsListSectionHeaderInitializer = function(name)
        return { kind = "header", name = name }
    end
    CreateSettingsButtonInitializer = function(name, buttonText, onClick)
        return { kind = "button", name = name, buttonText = buttonText, onClick = onClick }
    end

    game.ns = {}
    for _, file in ipairs(Wow.AddonFiles()) do
        Chunk(file)(ADDON_NAME, game.ns)
    end

    function game.Fire(event, ...)
        if game.registered[event] then
            frame.script(frame, event, ...)
        end
    end

    -- An open-world move fires the zone event alone; a move into, out of, or between instances goes through a loading screen first.
    function game.GoTo(place)
        local previous = game.place
        game.place = CopyFlat(DEFAULT_PLACE)
        for key, value in pairs(place) do
            game.place[key] = value
        end
        if previous.instanceType ~= "none" or game.place.instanceType ~= "none" then
            game.Fire("PLAYER_ENTERING_WORLD", false, false)
        end
        game.Fire("ZONE_CHANGED_NEW_AREA")
    end

    function game.Subzone(text, indoors)
        game.place.subzone = text
        game.Fire(indoors and "ZONE_CHANGED_INDOORS" or "ZONE_CHANGED")
    end

    -- Runs the delayed callbacks that fall due, earliest first, including those they queue.
    function game.Wait(seconds)
        local deadline = game.now + seconds
        while true do
            local soonest
            for index, timer in ipairs(game.timers) do
                local earlier = soonest == nil or timer.due < game.timers[soonest].due
                    or (timer.due == game.timers[soonest].due and timer.order < game.timers[soonest].order)
                if timer.due <= deadline and earlier then
                    soonest = index
                end
            end
            if not soonest then
                break
            end
            local timer = table.remove(game.timers, soonest)
            game.now = math.max(game.now, timer.due)
            timer.callback()
        end
        game.now = deadline
    end

    function game.Worn(slot)
        local item = game.worn[slot]
        return item and item.guid
    end

    function game.BagGUID(bag, slot)
        local item = game.bags[bag].items[slot]
        return item and item.guid
    end

    function game.Mount()
        game.mounted = true
        game.Fire("PLAYER_MOUNT_DISPLAY_CHANGED")
    end

    function game.Dismount()
        game.mounted = false
        game.Fire("PLAYER_MOUNT_DISPLAY_CHANGED")
    end

    function game.TakeTaxi()
        game.onTaxi = true
        game.Fire("PLAYER_CONTROL_LOST")
    end

    function game.Land()
        game.onTaxi = false
        game.Fire("PLAYER_CONTROL_GAINED")
    end

    function game.LoadBags()
        game.bagsLoaded = true
        game.Fire("BAG_UPDATE_DELAYED")
    end

    function game.StartSetSwaps()
        local queue = game.queuedSetSwaps
        game.queuedSetSwaps = {}
        for _, setID in ipairs(queue) do
            StartSetSwap(setID)
        end
    end

    -- Completes the changes pending now, or with refuse leaves everything in
    -- place. The locks hold while the equipment events fire.
    function game.CompleteSwaps(refuse)
        local batch = game.pendingSwaps
        game.pendingSwaps = {}
        local changedSlots = {}
        if not refuse then
            for _, change in ipairs(batch) do
                for _, slot in ipairs(Complete(change)) do
                    table.insert(changedSlots, slot)
                end
            end
        end
        for _, slot in ipairs(changedSlots) do
            game.Fire("PLAYER_EQUIPMENT_CHANGED", slot, false)
        end
        for _, change in ipairs(batch) do
            game.locks[Key(change.a)] = nil
            game.locks[Key(change.b)] = nil
        end
        for _ in ipairs(batch) do
            game.Fire("ITEM_UNLOCKED")
        end
        for _, change in ipairs(batch) do
            local swap = change.swap
            if swap then
                swap.waiting = swap.waiting - 1
                if swap.waiting == 0 then
                    ReportSwapEnd(swap)
                end
            end
        end
    end

    function game.Launcher()
        return game.dataObjects["SpecSwap: Forever"]
    end

    function game.MinimapButton()
        return game.minimapButtons["SpecSwap: Forever"]
    end

    function game.NewTooltip()
        local tooltip = { lines = {} }
        function tooltip:SetText(text) self.lines = { text } end
        function tooltip:AddLine(text) table.insert(self.lines, text) end
        return tooltip
    end

    function game.TriggerRegistry(event, ...)
        local callback = game.registryCallbacks[event]
        if callback then
            callback(...)
        end
    end

    function game.LayoutIndex(name)
        for index, layout in ipairs(game.layouts) do
            if layout.layoutName == name then
                return index
            end
        end
    end

    function game.Printed(fragment)
        for _, message in ipairs(game.printed) do
            if message:find(fragment, 1, true) then
                return true
            end
        end
        return false
    end

    -- Shows the About page and returns its lines in the order the anchor
    -- chain places them, so a hidden line left in the chain cuts it short.
    function game.ShowAbout()
        local page = game.subcategories[1].page
        page:Show()
        page.scripts.OnShow(page)
        local lines, current = {}, nil
        for _, text in ipairs(page.fontStrings) do
            if text.text == "Getting started" then
                current = text
            end
        end
        while current do
            table.insert(lines, current.text)
            local nextLine
            for _, text in ipairs(page.fontStrings) do
                if text.shown and text.points[1] and text.points[1].relative == current then
                    nextLine = text
                end
            end
            current = nextLine
        end
        return lines, page
    end

    function game.ShownRows()
        local names = {}
        for _, row in ipairs(page) do
            local shown = true
            for _, predicate in ipairs(row.predicates or {}) do
                shown = shown and predicate()
            end
            if shown then
                table.insert(names, row.name)
            end
        end
        return names
    end

    function game.Setting(specKey, featureKey)
        return game.settings[("%s_%s_%s"):format(ADDON_NAME, specKey, featureKey)]
    end

    function game.OptionLabels(setting)
        local labels = {}
        for _, option in ipairs(setting.getOptions()) do
            table.insert(labels, option.label)
        end
        return labels
    end

    function game.LoadCVars()
        game.cvarsLoaded = true
        local callbacks = game.pendingCVarCallbacks
        game.pendingCVarCallbacks = {}
        for _, callback in ipairs(callbacks) do
            callback()
        end
    end

    function game.LogIn()
        game.Fire("ADDON_LOADED", ADDON_NAME)
        game.Fire("PLAYER_ENTERING_WORLD", true, false)
        game.Fire("EDIT_MODE_LAYOUTS_UPDATED")
    end

    function game.SwitchSpec(group)
        local previous = game.group
        game.group = group
        game.Fire("ACTIVE_TALENT_GROUP_CHANGED", group, previous)
    end

    local function FireProfileEvent(event, ...)
        for _, method in ipairs(game.dbCallbacks[event] or {}) do
            method(event, game.db, ...)
        end
    end

    function game.SetProfile(name)
        local db = game.db
        db.profiles[name] = db.profiles[name] or {}
        FillDefaults(db.profiles[name], db.defaults.profile)
        rawset(db, "profile", db.profiles[name])
        FireProfileEvent("OnProfileChanged", name)
    end

    function game.CopyProfile(name)
        local db = game.db
        ResetInPlace(db.profile, db.defaults.profile)
        for key, value in pairs(db.profiles[name]) do
            db.profile[key] = DeepCopy(value)
        end
        FireProfileEvent("OnProfileCopied", name)
    end

    function game.ResetProfile()
        local db = game.db
        ResetInPlace(db.profile, db.defaults.profile)
        FireProfileEvent("OnProfileReset")
    end

    return game
end

function Wow.Unload()
    print = originalPrint
end

return Wow
