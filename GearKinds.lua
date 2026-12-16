local _, ns = ...

local SPEC_KEYS = ns.Specs.SPEC_KEYS
local ActiveGroup = ns.Specs.ActiveGroup
local Places = ns.Location.Places

local CARROT_ITEM_ID = 11122
local RIDING_SKILL_ENCHANT_ID = 930
local MITHRIL_SPURS_ENCHANT_ID = 464

local SLOT_LABELS = { first = "First trinket slot", second = "Second trinket slot" }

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
local PLACE_SEAL_ID = SEAL_IDS[select(2, UnitClass("player"))]
local FOREST_TRINKET_NAME = UnitFactionGroup("player") == "Horde" and "Jewel of the Guard Captain"
    or "Cleansed Vilebranch Icon"

local function TrinketSlot(choice)
    return choice == "second" and INVSLOT_TRINKET2 or INVSLOT_TRINKET1
end

local MOUNT_KINDS = {
    {
        name = "carrot",
        enabled = function() return ns.db.profile.carrotSlot ~= nil end,
        putOnSlot = function()
            return TrinketSlot(ns.db.profile.carrotSlot)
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

-- The seal and forest rows are stored per spec.
local function ActiveSpecChoice(rowKey)
    local specKey = SPEC_KEYS[ActiveGroup()]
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
        enabled = function() return PLACE_SEAL_ID ~= nil and ActiveSpecChoice("sealSlot") ~= nil end,
        putOnSlot = function() return TrinketSlot(ActiveSpecChoice("sealSlot")) end,
        slots = { INVSLOT_TRINKET1, INVSLOT_TRINKET2 },
        tiers = { { PLACE_SEAL_ID } },
        places = SEAL_PLACES[PLACE_SEAL_ID],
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

ns.GearKinds = {
    SLOT_LABELS = SLOT_LABELS,
    SEAL_IDS = SEAL_IDS,
    PLACE_SEAL_ID = PLACE_SEAL_ID,
    FOREST_TRINKET_NAME = FOREST_TRINKET_NAME,
    ZONE_KINDS = ZONE_KINDS,
    ALL_KINDS = ALL_KINDS,
}
