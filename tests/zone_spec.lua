local Wow = dofile("tests/wow.lua")

local PREFIX = "|cff33ff99SpecSwap:|r "

local function Gear(guid, id, equipLoc, extra)
    extra = extra or {}
    return Wow.Item({
        guid = guid,
        id = id,
        name = extra.name or guid,
        enchant = extra.enchant,
        equipLoc = equipLoc,
        bound = extra.bound,
        locked = extra.locked,
    })
end

local TRINKET, HAND, FEET = "INVTYPE_TRINKET", "INVTYPE_HAND", "INVTYPE_FEET"

local T1 = Gear("T1", 1001, TRINKET)
local T2 = Gear("T2", 1002, TRINKET)
local T3 = Gear("T3", 1003, TRINKET)
local T4 = Gear("T4", 1004, TRINKET)
local T5 = Gear("T5", 1005, TRINKET)
local C = Gear("C", 11122, TRINKET, { name = "Carrot on a Stick" })
local SD = Gear("SD", 13209, TRINKET, { name = "Seal of the Dawn" })
local RD = Gear("RD", 19812, TRINKET, { name = "Rune of the Dawn" })
local AC = Gear("AC", 12846, TRINKET, { name = "Argent Dawn Commission" })
local RSP = Gear("RSP", 18469, TRINKET, { name = "Royal Seal of Eldre'Thalas" })
local RSL = Gear("RSL", 18472, TRINKET, { name = "Royal Seal of Eldre'Thalas" })
local RSD = Gear("RSD", 18470, TRINKET, { name = "Royal Seal of Eldre'Thalas" })
local JG = Gear("JG", 270225, TRINKET, { name = "Jewel of the Guard Captain" })
local CI = Gear("CI", 270276, TRINKET, { name = "Cleansed Vilebranch Icon" })
local G0 = Gear("G0", 2000, HAND)
local G930 = Gear("G930", 2001, HAND, { enchant = 930, name = "Riding Gloves" })
local B0 = Gear("B0", 3000, FEET)
local B464 = Gear("B464", 3001, FEET, { enchant = 464, name = "Spurred Boots" })

local junk = {}
local function Junk(slot)
    junk[slot] = junk[slot] or Gear("J" .. slot, 9000 + slot, "INVTYPE_NECK")
    return junk[slot]
end

-- Overlays on the fake's default place, Durotar, which no kind names.
local DUROTAR = {}
local TIRISFAL = { uiMapID = 1420 }
local WESTERN = { uiMapID = 1422 }
local EASTERN = { uiMapID = 1423 }
local IRONFORGE = { uiMapID = 1455 }
local STRATHOLME = { instanceType = "party", instanceID = 329 }
local SCHOLOMANCE = { instanceType = "party", instanceID = 289 }
local HYJAL = { instanceType = "raid", instanceID = 2981 }
local BARROW = { instanceType = "raid", instanceID = 3052 }

local WORN = { [13] = T1, [14] = T2 }

local function Bags(...)
    local items = {}
    for slot, item in ipairs({ ... }) do
        items[slot] = item
    end
    return { [0] = { items = items } }
end

local function NewClient(options)
    options = options or {}
    return Wow.Load({
        profile = options.profile or {},
        worn = options.worn or WORN,
        bags = options.bags or Bags(SD, T3),
        sets = options.sets,
        char = options.char,
        mounted = options.mounted,
        dead = options.dead,
        deferSwaps = options.deferSwaps,
        lateSetSwaps = options.lateSetSwaps,
        bagsLoaded = options.bagsLoaded,
        class = options.class,
        faction = options.faction,
        place = options.place,
        areaNames = options.areaNames,
        global = { settingsVersion = 2 },
    })
end

local function LoggedIn(options)
    local game = NewClient(options)
    game.LogIn()
    return game
end

local function WornLine(game, slots)
    local parts = {}
    for _, slot in ipairs(slots or { 13, 14 }) do
        parts[#parts + 1] = slot .. "=" .. (game.Worn(slot) or "-")
    end
    return table.concat(parts, " ")
end

local function SortedKeys(values)
    local keys = {}
    for key in pairs(values) do
        keys[#keys + 1] = key
    end
    table.sort(keys)
    return table.concat(keys, ", ")
end

local function RecordKinds(game)
    return SortedKeys(game.db.char.zoneRecords)
end

local function MountRecordKinds(game)
    return SortedKeys(game.db.char.mountRecords)
end

local function HoldKinds(game)
    return SortedKeys(game.db.char.zoneHolds)
end

local function Changes(game, slot)
    local count = 0
    for _, change in ipairs(game.slotChanges) do
        if change.slot == slot then
            count = count + 1
        end
    end
    return count
end

local function SettleAgain(game)
    game.Fire("PLAYER_ALIVE")
end

local function AssertQuiet(game)
    assert.are.same({}, game.printed)
    assert.are.equal(0, game.refusedSwaps)
    assert.are.equal(0, game.castsInterrupted)
end

local TRIGGERS = { "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA", "PLAYER_ALIVE", "PLAYER_UNGHOST",
    "PLAYER_CONTROL_LOST", "PLAYER_CONTROL_GAINED", "ITEM_UNLOCKED", "BAG_UPDATE_DELAYED", "PLAYER_REGEN_ENABLED",
    "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_CHANNEL_STOP" }

local function FireEveryTrigger(game)
    for _, event in ipairs(TRIGGERS) do
        game.Fire(event, "player")
    end
    game.Fire("PLAYER_ENTERING_WORLD", false, false)
    game.Wait(5)
end

local function PutByHand(slot, bagSlot)
    ClearCursor()
    C_Container.PickupContainerItem(0, bagSlot)
    PickupInventoryItem(slot)
end

local function CastSwitch(game)
    game.casting = true
    game.SwitchSpec(2)
    game.casting = false
    game.slotChanges = {}
    game.Fire("UNIT_SPELLCAST_STOP", "player")
end

local function Reloaded(game)
    local reloaded = NewClient({
        profile = game.db.profile,
        char = game.db.char,
        worn = game.worn,
        bags = game.bags,
        place = game.place,
        class = game.class,
        faction = game.faction,
        mounted = game.mounted,
    })
    reloaded.Fire("ADDON_LOADED", "SpecSwapForever")
    reloaded.Fire("PLAYER_ENTERING_WORLD", false, true)
    return reloaded
end

local function StatusLines(game)
    game.printed = {}
    SlashCmdList.SPECSWAPFOREVER("status")
    return game.printed
end

after_each(function()
    Wow.Unload()
end)

describe("V-1 entering and leaving", function()
    local function Enters(slot, enter)
        local game = LoggedIn({ profile = { dawnSlot = slot } })
        enter(game)
        return game
    end

    local function EntersEastern(game)
        game.GoTo(EASTERN)
    end

    local function LeavesEastern(game)
        game.GoTo(DUROTAR)
    end

    it("puts SD on in 13, sends T1 to the bag slot SD left, and records the swap", function()
        local game = Enters("first", EntersEastern)

        assert.are.equal("SD", game.Worn(13))
        assert.are.equal("T1", game.BagGUID(0, 1))
        local record = game.db.char.zoneRecords.dawn
        assert.are.equal(13, record.slot)
        assert.are.equal("SD", record.placed)
        assert.are.equal("T1", record.removed)
        AssertQuiet(game)
    end)

    it("puts T1 back at leaving, and the next trigger leaves no zone record and no hold", function()
        local game = Enters("first", EntersEastern)

        LeavesEastern(game)
        assert.are.equal("T1", game.Worn(13))
        assert.are.equal("SD", game.BagGUID(0, 1))
        SettleAgain(game)

        assert.are.equal("", RecordKinds(game))
        assert.are.equal("", HoldKinds(game))
        AssertQuiet(game)
    end)

    it("uses slot 14 for the second trinket slot", function()
        local game = Enters("second", EntersEastern)

        assert.are.equal("T1", game.Worn(13))
        assert.are.equal("SD", game.Worn(14))
        assert.are.equal("T2", game.BagGUID(0, 1))
        assert.are.equal(14, game.db.char.zoneRecords.dawn.slot)
        LeavesEastern(game)
        assert.are.equal("T2", game.Worn(14))
        AssertQuiet(game)
    end)

    it("does the same for Stratholme, reached by a loading screen alone", function()
        local game = LoggedIn({ profile = { dawnSlot = "first" } })

        game.place.instanceType, game.place.instanceID = "party", 329
        game.Fire("PLAYER_ENTERING_WORLD", false, false)
        assert.are.equal("SD", game.Worn(13))
        game.place.instanceType, game.place.instanceID = "none", 1
        game.Fire("PLAYER_ENTERING_WORLD", false, false)
        assert.are.equal("T1", game.Worn(13))
        SettleAgain(game)

        assert.are.equal("", RecordKinds(game))
        assert.are.equal("", HoldKinds(game))
        AssertQuiet(game)
    end)

    it("does the same for Stratholme when the move fires every event", function()
        local game = Enters("first", function(client) client.GoTo(STRATHOLME) end)

        assert.are.equal("SD", game.Worn(13))
        game.GoTo(DUROTAR)
        assert.are.equal("T1", game.Worn(13))
        AssertQuiet(game)
    end)
end)

describe("V-2 which item", function()
    local function WearsAtLogin(bags, options)
        options = options or {}
        local game = LoggedIn({
            profile = options.profile or { dawnSlot = "first" },
            bags = bags,
            place = options.place or EASTERN,
            class = options.class,
            faction = options.faction,
        })
        return game
    end

    local dawn = {
        { name = "SD over AC, whatever the bag order", bags = Bags(AC, SD), worn = "SD" },
        { name = "AC alone", bags = Bags(AC), worn = "AC" },
        { name = "RD in bag slot 2 before SD in slot 5", bags = { [0] = { items = { [2] = RD, [5] = SD } } }, worn = "RD" },
        { name = "SD in bag slot 2 before RD in slot 5", bags = { [0] = { items = { [2] = SD, [5] = RD } } }, worn = "SD" },
        { name = "RD over AC", bags = Bags(AC, RD), worn = "RD" },
        { name = "AC when SD is unbound", bags = Bags(Gear("SDu", 13209, TRINKET, { bound = false }), AC), worn = "AC" },
        { name = "AC when SD is locked", bags = Bags(Gear("SDl", 13209, TRINKET, { locked = true }), AC), worn = "AC" },
        { name = "nothing when SD is unbound", bags = Bags(Gear("SDu", 13209, TRINKET, { bound = false })), worn = "T1" },
        { name = "nothing when SD is locked", bags = Bags(Gear("SDl", 13209, TRINKET, { locked = true })), worn = "T1" },
        { name = "nothing when no item is in the bags", bags = Bags(T3), worn = "T1" },
    }

    for _, case in ipairs(dawn) do
        it("puts " .. case.name, function()
            local game = WearsAtLogin(case.bags)

            assert.are.equal(case.worn, game.Worn(13))
            if case.worn == "T1" then
                assert.are.same({}, game.slotChanges)
            end
            AssertQuiet(game)
        end)
    end

    it("gives a Priest with only the Druid's seal nothing", function()
        local game = WearsAtLogin(Bags(RSD), { class = "PRIEST", profile = { sealSlot = { primary = "first" } },
            place = IRONFORGE })

        assert.are.equal("T1", game.Worn(13))
        assert.are.same({}, game.slotChanges)
        AssertQuiet(game)
    end)

    it("puts the Priest's own seal on in Ironforge", function()
        local game = WearsAtLogin(Bags(RSD, RSP), { class = "PRIEST", profile = { sealSlot = { primary = "first" } },
            place = IRONFORGE })

        assert.are.equal("RSP", game.Worn(13))
    end)

    for _, case in ipairs({
        { name = "an Alliance character's forest row puts JG on", faction = "Alliance", bag = JG, worn = "JG" },
        { name = "an Alliance character's forest row puts CI on", faction = "Alliance", bag = CI, worn = "CI" },
        { name = "a Horde character's forest row puts JG on", faction = "Horde", bag = JG, worn = "JG" },
        { name = "a Horde character's forest row puts CI on", faction = "Horde", bag = CI, worn = "CI" },
    }) do
        it(case.name, function()
            local game = WearsAtLogin(Bags(case.bag), { faction = case.faction,
                profile = { forestSlot = { primary = "first" } }, place = TIRISFAL })

            assert.are.equal(case.worn, game.Worn(13))
            AssertQuiet(game)
        end)
    end

    it("changes nothing when no item is in the bags, for every row", function()
        local game = WearsAtLogin(Bags(T3), { class = "DRUID", place = EASTERN, profile = {
            dawnSlot = "first", sealSlot = { primary = "first" }, forestSlot = { primary = "second" } } })
        game.GoTo(WESTERN)
        game.GoTo(DUROTAR)

        assert.are.same({}, game.slotChanges)
        AssertQuiet(game)
    end)
end)

describe("V-3 worn before", function()
    it("changes no slot when AC is worn in 14 and the row says the first slot", function()
        local game = LoggedIn({ profile = { dawnSlot = "first" }, worn = { [13] = T1, [14] = AC }, bags = Bags(SD) })

        game.GoTo(EASTERN)
        game.GoTo(DUROTAR)
        SettleAgain(game)

        assert.are.same({}, game.slotChanges)
        assert.are.equal("", RecordKinds(game))
        AssertQuiet(game)
    end)

    it("changes no slot when JG is worn in 13 with the forest row", function()
        local game = LoggedIn({ profile = { forestSlot = { primary = "first" } }, worn = { [13] = JG, [14] = T2 },
            bags = Bags(CI) })

        game.GoTo(TIRISFAL)
        game.GoTo(DUROTAR)
        SettleAgain(game)

        assert.are.same({}, game.slotChanges)
        assert.are.equal("", RecordKinds(game))
        AssertQuiet(game)
    end)

    describe("with SD worn in 13 and the carrot and the dawn row on the first slot", function()
        local function MountedInEastern()
            local game = LoggedIn({ profile = { carrotSlot = "first", dawnSlot = "first" },
                worn = { [13] = SD, [14] = T2 }, bags = Bags(C, T1) })
            game.Fire("BAG_UPDATE_DELAYED")
            game.GoTo(EASTERN)
            game.Mount()
            return game
        end

        it("puts the carrot in 13 when mounting", function()
            local game = MountedInEastern()

            assert.are.equal("C", game.Worn(13))
            assert.are.equal("SD", game.BagGUID(0, 1))
        end)

        it("puts SD back at the dismount with one change of 13, and leaves no zone record", function()
            local game = MountedInEastern()
            game.slotChanges = {}

            game.Dismount()
            SettleAgain(game)

            assert.are.equal("SD", game.Worn(13))
            assert.are.equal(1, Changes(game, 13))
            assert.are.equal("", RecordKinds(game))
            assert.are.equal("", MountRecordKinds(game))
            AssertQuiet(game)
        end)

        it("changes no slot in Durotar afterwards", function()
            local game = MountedInEastern()
            game.Dismount()
            game.slotChanges = {}

            game.GoTo(DUROTAR)
            SettleAgain(game)

            assert.are.same({}, game.slotChanges)
            assert.are.equal("SD", game.Worn(13))
            assert.are.equal("", RecordKinds(game))
            AssertQuiet(game)
        end)
    end)

    describe("with JG worn in 13, the dawn and forest rows on the first slot, and SD in the bags", function()
        local function InWestern()
            local game = LoggedIn({ profile = { dawnSlot = "first", forestSlot = { primary = "first" } },
                worn = { [13] = JG, [14] = T2 }, bags = Bags(SD) })
            game.Fire("BAG_UPDATE_DELAYED")
            game.GoTo(WESTERN)
            return game
        end

        it("puts SD in 13 in Western Plaguelands", function()
            local game = InWestern()

            assert.are.equal("SD", game.Worn(13))
            assert.are.equal("JG", game.db.char.zoneRecords.dawn.removed)
        end)

        it("puts JG back in Tirisfal Glades with one change, and leaves no zone record", function()
            local game = InWestern()
            game.slotChanges = {}

            game.GoTo(TIRISFAL)
            SettleAgain(game)

            assert.are.equal("JG", game.Worn(13))
            assert.are.equal(1, Changes(game, 13))
            assert.are.equal("", RecordKinds(game))
            AssertQuiet(game)
        end)

        it("changes no slot in Durotar afterwards", function()
            local game = InWestern()
            game.GoTo(TIRISFAL)
            game.slotChanges = {}

            game.GoTo(DUROTAR)
            SettleAgain(game)

            assert.are.same({}, game.slotChanges)
            assert.are.equal("JG", game.Worn(13))
            assert.are.equal("", RecordKinds(game))
            AssertQuiet(game)
        end)
    end)
end)

local PLACES = {
    dawn = {
        instances = { 329, 289 },
        uiMaps = { 1423, 1422 },
        subzones = {},
    },
    cavernous = {
        instances = { 34, 36, 43, 70, 90, 229, 230, 249, 349, 389, 409, 469, 2974, 2994, 3052, 3065 },
        uiMaps = { 1455, 1458 },
        subzones = { { instance = 2981, area = 16805 } },
    },
    haunted = {
        instances = { 33, 109, 129, 189, 209, 289, 309, 329, 349, 429, 533, 2921, 2970, 2999, 3065, 3109 },
        uiMaps = { 1420, 1421, 1422, 1423, 1430, 1431, 1435, 1448, 1458, 2652 },
        subzones = { { instance = 2981, area = 16590 }, { instance = 2981, area = 16805 },
            { instance = 3052, area = 17180 } },
    },
    forest = {
        instances = { 30, 33, 309, 429, 489, 529, 2974, 2981, 2997, 2998, 3001, 3039, 3049 },
        uiMaps = { 1412, 1417, 1420, 1421, 1422, 1423, 1424, 1425, 1426, 1429, 1431, 1432, 1433, 1434, 1435, 1436, 1437,
            1438, 1439, 1440, 1442, 1444, 1445, 1447, 1448, 1449, 1450, 1452, 1453, 1457, 2482, 2521, 2548, 2652 },
        subzones = { { instance = 3052, area = 17183 }, { instance = 3052, area = 17185 },
            { instance = 3052, area = 17188 } },
    },
}

local ENGLISH_NAMES = {
    [16590] = "Verdant Labyrinth",
    [16805] = "The Undergrove",
    [17180] = "The Barrow Deeps",
    [17183] = "Blackmaw Den",
    [17185] = "Fungi Forest",
    [17188] = "Lair of the Seer",
}

-- A client in another language answers both calls with the same other text.
local GERMAN_NAMES = {
    [16590] = "Gruener Irrgarten",
    [16805] = "Der Unterhain",
    [17180] = "Die Grabtiefen",
    [17183] = "Schwarzbauchhoehle",
    [17185] = "Pilzwald",
    [17188] = "Bau der Seherin",
}

local PLACE_CASES = {
    { name = "the dawn row", class = "WARRIOR", profile = { dawnSlot = "first" }, item = SD, places = PLACES.dawn },
    { name = "the Priest's seal", class = "PRIEST", profile = { sealSlot = { primary = "first" } }, item = RSP,
        places = PLACES.cavernous },
    { name = "the Paladin's seal", class = "PALADIN", profile = { sealSlot = { primary = "first" } }, item = RSL,
        places = PLACES.haunted },
    { name = "the Druid's seal", class = "DRUID", profile = { sealSlot = { primary = "first" } }, item = RSD,
        places = PLACES.forest },
    { name = "the forest row", class = "WARRIOR", profile = { forestSlot = { primary = "first" } }, item = JG,
        places = PLACES.forest },
}

local function Contains(list, value)
    for _, entry in ipairs(list) do
        if entry == value then
            return true
        end
    end
    return false
end

local function Wears(case, place, areaNames)
    local game = LoggedIn({ profile = case.profile, class = case.class, bags = Bags(case.item), place = place,
        areaNames = areaNames })
    return game.Worn(13) == case.item.guid
end

local function InstancePlace(id)
    return { instanceType = "party", instanceID = id }
end

local function SubzonePlace(subzone, names)
    return { instanceType = "raid", instanceID = subzone.instance, subzone = names[subzone.area] }
end

describe("V-4 places", function()
    for _, case in ipairs(PLACE_CASES) do
        it(case.name .. " applies in every instance and every map its places list", function()
            local missed = {}
            for _, id in ipairs(case.places.instances) do
                if not Wears(case, InstancePlace(id)) then
                    missed[#missed + 1] = "instance " .. id
                end
            end
            for _, id in ipairs(case.places.uiMaps) do
                if not Wears(case, { uiMapID = id }) then
                    missed[#missed + 1] = "map " .. id
                end
            end
            assert.are.same({}, missed)
        end)

        it(case.name .. " applies in every subzone its places list, in English and in another language", function()
            local missed = {}
            for _, names in ipairs({ ENGLISH_NAMES, GERMAN_NAMES }) do
                for _, subzone in ipairs(case.places.subzones) do
                    if not Wears(case, SubzonePlace(subzone, names), names) then
                        missed[#missed + 1] = "subzone " .. subzone.area .. " of " .. subzone.instance
                    end
                end
            end
            assert.are.same({}, missed)
        end)

        it(case.name .. " applies nowhere else that any other place table lists", function()
            local own = { instances = {}, uiMaps = {}, subzones = {} }
            for _, subzone in ipairs(case.places.subzones) do
                own.subzones[subzone.instance .. ":" .. subzone.area] = true
            end
            for _, id in ipairs(case.places.instances) do
                own.instances[id] = true
            end
            for _, id in ipairs(case.places.uiMaps) do
                own.uiMaps[id] = true
            end
            local wrong = {}
            for _, places in pairs(PLACES) do
                for _, id in ipairs(places.instances) do
                    if not own.instances[id] and Wears(case, InstancePlace(id)) then
                        wrong[#wrong + 1] = "instance " .. id
                    end
                end
                for _, id in ipairs(places.uiMaps) do
                    if not own.uiMaps[id] and Wears(case, { uiMapID = id }) then
                        wrong[#wrong + 1] = "map " .. id
                    end
                end
                for _, subzone in ipairs(places.subzones) do
                    if not own.instances[subzone.instance] and not own.subzones[subzone.instance .. ":" .. subzone.area]
                        and Wears(case, SubzonePlace(subzone, ENGLISH_NAMES), ENGLISH_NAMES) then
                        wrong[#wrong + 1] = "subzone " .. subzone.area .. " of " .. subzone.instance
                    end
                end
            end
            table.sort(wrong)
            assert.are.same({}, wrong)
        end)
    end

    it("counts a child UiMap of type 5 under Eastern Plaguelands as Eastern Plaguelands", function()
        local game = NewClient({ profile = { dawnSlot = "first" } })
        game.uiMaps[90001] = { mapID = 90001, parentMapID = 1423, mapType = 5 }
        game.uiMaps[90002] = { mapID = 90002, parentMapID = 90001, mapType = 5 }
        game.place.uiMapID = 90002

        game.LogIn()

        assert.are.equal("SD", game.Worn(13))
    end)

    it("does not apply the dawn row inside instance 33 when the map is Eastern Plaguelands", function()
        local game = LoggedIn({ profile = { dawnSlot = "first" },
            place = { instanceType = "party", instanceID = 33, uiMapID = 1423 } })

        assert.are.equal("T1", game.Worn(13))
        assert.are.same({}, game.slotChanges)
    end)

    it("applies nothing for Verdant Labyrinth in Durotar", function()
        local game = LoggedIn({ class = "PALADIN", profile = { sealSlot = { primary = "first" } }, bags = Bags(RSL),
            place = { subzone = "Verdant Labyrinth" } })

        assert.are.equal("T1", game.Worn(13))
        assert.are.same({}, game.slotChanges)
    end)

    it("applies nothing for a subzone name inside the wrong instance", function()
        local game = LoggedIn({ class = "PALADIN", profile = { sealSlot = { primary = "first" } }, bags = Bags(RSL),
            place = { instanceType = "raid", instanceID = 3052, subzone = "Verdant Labyrinth" } })

        assert.are.equal("T1", game.Worn(13))
    end)

    it("applies nothing for an empty subzone in an instance that lists subzones only", function()
        local game = LoggedIn({ class = "PALADIN", profile = { sealSlot = { primary = "first" } }, bags = Bags(RSL),
            place = HYJAL })

        assert.are.equal("T1", game.Worn(13))
    end)

    it("changes no slot while the open world has no UiMap yet", function()
        local game = LoggedIn({ profile = { dawnSlot = "first" }, place = { uiMapID = false } })

        FireEveryTrigger(game)

        assert.are.equal("T1", game.Worn(13))
        assert.are.same({}, game.slotChanges)
        AssertQuiet(game)
    end)
end)

describe("V-5 subzones add up", function()
    it("puts the Paladin's seal on in Verdant Labyrinth and The Undergrove, and T1 back in the zone between", function()
        local game = LoggedIn({ class = "PALADIN", profile = { sealSlot = { primary = "first" } }, bags = Bags(RSL),
            place = HYJAL })
        assert.are.equal("T1", game.Worn(13))

        game.Subzone("Verdant Labyrinth")
        assert.are.equal("RSL", game.Worn(13))
        game.Subzone("")
        assert.are.equal("T1", game.Worn(13))
        game.Subzone("The Undergrove")
        assert.are.equal("RSL", game.Worn(13))
        game.Subzone("", true)
        assert.are.equal("T1", game.Worn(13))
        AssertQuiet(game)
    end)

    it("puts the Paladin's seal on in the Barrow Deeps subzone of The Barrow Deeps only", function()
        local game = LoggedIn({ class = "PALADIN", profile = { sealSlot = { primary = "first" } }, bags = Bags(RSL),
            place = BARROW })
        assert.are.equal("T1", game.Worn(13))

        game.Subzone("The Barrow Deeps")

        assert.are.equal("RSL", game.Worn(13))
    end)

    it("keeps a Druid's forest item on in each Hyjal Summit subzone", function()
        local game = LoggedIn({ profile = { forestSlot = { primary = "first" } }, bags = Bags(JG), place = HYJAL })
        assert.are.equal("JG", game.Worn(13))
        game.slotChanges = {}

        game.Subzone("Verdant Labyrinth")
        game.Subzone("")
        game.Subzone("The Undergrove")

        assert.are.equal("JG", game.Worn(13))
        assert.are.same({}, game.slotChanges)
        AssertQuiet(game)
    end)

    it("keeps a Priest's seal on in The Barrow Deeps, in its empty subzone and in Fungi Forest", function()
        local game = LoggedIn({ class = "PRIEST", profile = { sealSlot = { primary = "first" } }, bags = Bags(RSP),
            place = BARROW })
        assert.are.equal("RSP", game.Worn(13))
        game.slotChanges = {}

        game.Subzone("")
        game.Subzone("Fungi Forest")

        assert.are.equal("RSP", game.Worn(13))
        assert.are.same({}, game.slotChanges)
        AssertQuiet(game)
    end)

    it("puts the forest item on in Fungi Forest inside The Barrow Deeps and takes it off in the empty subzone", function()
        local game = LoggedIn({ profile = { forestSlot = { primary = "first" } }, bags = Bags(JG), place = BARROW })
        assert.are.equal("T1", game.Worn(13))

        game.Subzone("Fungi Forest")
        assert.are.equal("JG", game.Worn(13))
        game.Subzone("")
        assert.are.equal("T1", game.Worn(13))
    end)
end)

describe("V-6 no place seal", function()
    local OTHER_SEALS = {
        WARRIOR = Gear("S18466", 18466, TRINKET, { name = "Royal Seal of Eldre'Thalas" }),
        ROGUE = Gear("S18465", 18465, TRINKET, { name = "Royal Seal of Eldre'Thalas" }),
        WARLOCK = Gear("S18467", 18467, TRINKET, { name = "Royal Seal of Eldre'Thalas" }),
        MAGE = Gear("S18468", 18468, TRINKET, { name = "Royal Seal of Eldre'Thalas" }),
        SHAMAN = Gear("S18471", 18471, TRINKET, { name = "Royal Seal of Eldre'Thalas" }),
        HUNTER = Gear("S18473", 18473, TRINKET, { name = "Royal Seal of Eldre'Thalas" }),
    }
    local SEAL_TEXT = "Royal Seal of Eldre'Thalas"

    for class, seal in pairs(OTHER_SEALS) do
        describe("for a " .. class, function()
            local profile = { sealSlot = { primary = "first", secondary = "first" } }

            it("hides the seal row", function()
                local game = LoggedIn({ class = class, profile = profile })

                assert.is_false(Contains(game.ShownRows(), SEAL_TEXT))
                assert.is_true(Contains(game.ShownRows(), "Cleansed Vilebranch Icon"))
            end)

            it("changes no slot with its own seal and every seal in the bags", function()
                local game = LoggedIn({ class = class, profile = profile,
                    bags = Bags(seal, RSP, RSL, RSD), place = IRONFORGE })

                game.GoTo(TIRISFAL)
                game.GoTo(HYJAL)
                game.GoTo(BARROW)
                game.GoTo(STRATHOLME)

                assert.are.same({}, game.slotChanges)
                AssertQuiet(game)
            end)

            it("lists no seal in the status", function()
                local game = LoggedIn({ class = class, profile = profile })

                for _, line in ipairs(StatusLines(game)) do
                    assert.is_nil(line:find(SEAL_TEXT, 1, true), line)
                end
            end)
        end)
    end

    for class, phrase in pairs({
        PRIEST = "in caves and underground, such as Onyxia's Lair, The Barrow Deeps and Blackrock Depths",
        PALADIN = "in haunted places, such as Stratholme, Scholomance and Dire Maul",
        DRUID = "in forests and grasslands, such as Hyjal Summit and most of the outdoors",
    }) do
        it("shows a " .. class .. " the seal row with that class's tooltip", function()
            local game = LoggedIn({ class = class })

            assert.is_true(Contains(game.ShownRows(), SEAL_TEXT))
            assert.is_truthy(game.Setting("primary", "sealSlot").tooltip:find(phrase, 1, true))
        end)
    end
end)

describe("V-7 priority", function()
    describe("between the dawn row and the forest row on the first slot", function()
        local function Client()
            return LoggedIn({ profile = { dawnSlot = "first", forestSlot = { primary = "first" } },
                bags = Bags(SD, JG) })
        end

        it("puts JG in 13 in Tirisfal Glades", function()
            local game = Client()

            game.GoTo(TIRISFAL)

            assert.are.equal("JG", game.Worn(13))
        end)

        it("puts SD there in Western Plaguelands with one change of 13, remembering T1", function()
            local game = Client()
            game.GoTo(TIRISFAL)
            game.slotChanges = {}

            game.GoTo(WESTERN)

            assert.are.equal("SD", game.Worn(13))
            assert.are.equal(1, Changes(game, 13))
            assert.are.equal("T1", game.db.char.zoneRecords.dawn.removed)
        end)

        it("puts JG back in Tirisfal Glades with one change, and T1 back in Durotar", function()
            local game = Client()
            game.GoTo(TIRISFAL)
            game.GoTo(WESTERN)
            game.slotChanges = {}

            game.GoTo(TIRISFAL)
            assert.are.equal("JG", game.Worn(13))
            assert.are.equal(1, Changes(game, 13))
            game.GoTo(DUROTAR)

            assert.are.equal("T1", game.Worn(13))
            AssertQuiet(game)
        end)

        it("ends with T1 in 13 and nothing recorded after Durotar and one more trigger", function()
            local game = Client()
            game.GoTo(TIRISFAL)
            game.GoTo(WESTERN)
            game.GoTo(TIRISFAL)
            game.GoTo(DUROTAR)

            SettleAgain(game)

            assert.are.equal("", RecordKinds(game))
            assert.are.equal("", HoldKinds(game))
        end)
    end)

    describe("between the carrot and the dawn row on the first slot", function()
        local profile = { carrotSlot = "first", dawnSlot = "first" }

        it("puts the carrot in 13 while riding into Eastern Plaguelands, SD at the dismount with one change, T1 in Durotar", function()
            local game = LoggedIn({ profile = profile, bags = Bags(SD, C) })
            game.Mount()
            game.GoTo(EASTERN)
            assert.are.equal("C", game.Worn(13))
            game.slotChanges = {}

            game.Dismount()
            assert.are.equal("SD", game.Worn(13))
            assert.are.equal(1, Changes(game, 13))
            game.GoTo(DUROTAR)

            assert.are.equal("T1", game.Worn(13))
            AssertQuiet(game)
        end)

        it("puts the carrot over SD when mounting inside Eastern Plaguelands, and SD back with one change", function()
            local game = LoggedIn({ profile = profile, bags = Bags(SD, C), place = EASTERN })
            assert.are.equal("SD", game.Worn(13))

            game.Mount()
            assert.are.equal("C", game.Worn(13))
            game.slotChanges = {}
            game.Dismount()
            assert.are.equal("SD", game.Worn(13))
            assert.are.equal(1, Changes(game, 13))
            game.GoTo(DUROTAR)

            assert.are.equal("T1", game.Worn(13))
            AssertQuiet(game)
        end)

        it("leaves the dawn row's item in the bags while the carrot holds the slot", function()
            local game = LoggedIn({ profile = profile, bags = Bags(SD, C) })
            game.Mount()
            game.GoTo(EASTERN)

            game.GoTo(WESTERN)
            game.Subzone("somewhere")

            assert.are.equal("C", game.Worn(13))
            assert.is_nil(game.db.char.zoneRecords.dawn)
        end)
    end)

    it("wears both when the dawn row is on the first slot and the forest row on the second, in Western Plaguelands", function()
        local game = LoggedIn({ profile = { dawnSlot = "first", forestSlot = { primary = "second" } },
            bags = Bags(SD, JG) })

        game.GoTo(WESTERN)

        assert.are.equal("SD", game.Worn(13))
        assert.are.equal("JG", game.Worn(14))
        game.GoTo(DUROTAR)
        assert.are.equal("T1", game.Worn(13))
        assert.are.equal("T2", game.Worn(14))
        AssertQuiet(game)
    end)

    it("gives the Druid's seal the slot when the seal and forest rows share it", function()
        local game = LoggedIn({ class = "DRUID",
            profile = { sealSlot = { primary = "first" }, forestSlot = { primary = "first" } }, bags = Bags(JG, RSD) })

        game.GoTo(TIRISFAL)

        assert.are.equal("RSD", game.Worn(13))
        assert.are.equal("T1", game.db.char.zoneRecords.seal.removed)
        game.GoTo(DUROTAR)
        assert.are.equal("T1", game.Worn(13))
        AssertQuiet(game)
    end)

    it("hands the slot from the seal to the forest item with one change and back", function()
        local game = LoggedIn({ class = "PRIEST",
            profile = { sealSlot = { primary = "first" }, forestSlot = { primary = "first" } }, bags = Bags(JG, RSP) })

        game.GoTo(IRONFORGE)
        assert.are.equal("RSP", game.Worn(13))
        game.slotChanges = {}

        game.GoTo(TIRISFAL)
        assert.are.equal("JG", game.Worn(13))
        assert.are.equal(1, Changes(game, 13))
        game.GoTo(IRONFORGE)
        assert.are.equal("RSP", game.Worn(13))
        game.GoTo(DUROTAR)
        assert.are.equal("T1", game.Worn(13))
        AssertQuiet(game)
    end)
end)

describe("V-8 waits", function()
    local STATES = {
        {
            name = "combat",
            begin = function(game) game.inCombat = true end,
            finish = function(game)
                game.inCombat = false
                game.Fire("PLAYER_REGEN_ENABLED")
            end,
        },
        {
            name = "a cast",
            begin = function(game) game.casting = true end,
            finish = function(game)
                game.casting = false
                game.Fire("UNIT_SPELLCAST_STOP", "player")
            end,
        },
        {
            name = "a channel",
            begin = function(game) game.channeling = true end,
            finish = function(game)
                game.channeling = false
                game.Fire("UNIT_SPELLCAST_CHANNEL_STOP", "player")
            end,
        },
        {
            name = "death",
            begin = function(game) game.dead = true end,
            finish = function(game)
                game.dead = false
                game.Fire("PLAYER_UNGHOST")
            end,
        },
    }

    for _, state in ipairs(STATES) do
        it("changes no slot when entering during " .. state.name .. ", and applies the place when it ends", function()
            local game = LoggedIn({ profile = { dawnSlot = "first" } })
            state.begin(game)

            game.GoTo(EASTERN)
            assert.are.equal("T1", game.Worn(13))
            assert.are.same({}, game.slotChanges)
            state.finish(game)

            assert.are.equal("SD", game.Worn(13))
            AssertQuiet(game)
        end)

        it("changes no slot when leaving during " .. state.name .. ", and applies the place when it ends", function()
            local game = LoggedIn({ profile = { dawnSlot = "first" }, place = EASTERN })
            assert.are.equal("SD", game.Worn(13))
            game.slotChanges = {}
            state.begin(game)

            game.GoTo(DUROTAR)
            assert.are.equal("SD", game.Worn(13))
            assert.are.same({}, game.slotChanges)
            state.finish(game)

            assert.are.equal("T1", game.Worn(13))
            AssertQuiet(game)
        end)
    end

    for _, event in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA" }) do
        it(event .. " alone applies the place", function()
            local game = LoggedIn({ profile = { dawnSlot = "first" } })

            game.place.uiMapID = 1423
            game.Fire(event)

            assert.are.equal("SD", game.Worn(13))
        end)
    end

    it("applies the place from the events game.GoTo and game.Subzone fire", function()
        local game = LoggedIn({ profile = { dawnSlot = "first", forestSlot = { primary = "second" } },
            bags = Bags(SD, JG) })

        game.GoTo(EASTERN)
        assert.are.equal("SD", game.Worn(13))
        game.GoTo(DUROTAR)
        game.GoTo({ instanceType = "raid", instanceID = 2981 })
        assert.are.equal("JG", game.Worn(14))
        game.Subzone("somewhere", true)
        game.GoTo(DUROTAR)
        assert.are.equal("T2", game.Worn(14))
    end)
end)

describe("V-9 a spec switch inside a place", function()
    local SET_B = { [7] = { name = "B", items = { [13] = T3 } } }

    local function SwitchesWithCast(game)
        game.casting = true
        game.SwitchSpec(2)
        game.casting = false
        game.slotChanges = {}
        game.Fire("UNIT_SPELLCAST_STOP", "player")
    end

    local function InTirisfal(forest)
        return LoggedIn({
            profile = { forestSlot = forest, equipmentSet = { secondary = "B" } },
            sets = SET_B,
            bags = Bags(JG, T3),
            place = TIRISFAL,
        })
    end

    it("ends with T3 in 13 and JG in 14, each changed at most once after the cast end", function()
        local game = InTirisfal({ primary = "first", secondary = "second" })
        assert.are.equal("JG", game.Worn(13))

        SwitchesWithCast(game)

        assert.are.equal("T3", game.Worn(13))
        assert.are.equal("JG", game.Worn(14))
        assert.is_true(Changes(game, 13) <= 1, "slot 13 changed " .. Changes(game, 13) .. " times")
        assert.is_true(Changes(game, 14) <= 1, "slot 14 changed " .. Changes(game, 14) .. " times")
        AssertQuiet(game)
    end)

    it("leaves T3 in 13 and T2 in 14 in Durotar afterwards", function()
        local game = InTirisfal({ primary = "first", secondary = "second" })
        SwitchesWithCast(game)

        game.GoTo(DUROTAR)

        assert.are.equal("T3", game.Worn(13))
        assert.are.equal("T2", game.Worn(14))
        AssertQuiet(game)
    end)

    it("leaves T3 in 13, T2 in 14, and no zone record or hold when spec 2's forest row is unset", function()
        local game = InTirisfal({ primary = "first" })

        SwitchesWithCast(game)
        SettleAgain(game)

        assert.are.equal("T3", game.Worn(13))
        assert.are.equal("T2", game.Worn(14))
        assert.are.equal("", RecordKinds(game))
        assert.are.equal("", HoldKinds(game))
        AssertQuiet(game)
    end)

    it("does the same when the switch has no cast to wait for", function()
        local game = InTirisfal({ primary = "first", secondary = "second" })

        game.SwitchSpec(2)
        SettleAgain(game)

        assert.are.equal("T3", game.Worn(13))
        assert.are.equal("JG", game.Worn(14))
    end)

    describe("with the dawn row only", function()
        it("ends with SD in 13 over the set's T3 in Eastern Plaguelands, and T3 back in Durotar", function()
            local game = LoggedIn({
                profile = { dawnSlot = "first", equipmentSet = { secondary = "B" } },
                sets = SET_B,
                bags = Bags(SD, T3),
                place = EASTERN,
            })

            SwitchesWithCast(game)
            assert.are.equal("SD", game.Worn(13))
            assert.are.equal("T2", game.Worn(14))
            assert.are.equal(0, Changes(game, 14))
            game.GoTo(DUROTAR)

            assert.are.equal("T3", game.Worn(13))
            AssertQuiet(game)
        end)
    end)
end)

describe("V-10 the player's change", function()
    local function InEasternWithT5(profile, bags)
        local game = LoggedIn({ profile = profile or { dawnSlot = "first" }, bags = bags or Bags(SD, T3, T5),
            place = EASTERN })
        assert.are.equal("SD", game.Worn(13))
        PutByHand(13, 3)
        assert.are.equal("T5", game.Worn(13))
        return game
    end

    it("survives every trigger", function()
        local game = InEasternWithT5()

        FireEveryTrigger(game)

        assert.are.equal("T5", game.Worn(13))
        assert.are.equal("SD", game.BagGUID(0, 3))
        AssertQuiet(game)
    end)

    it("survives a reload", function()
        local game = InEasternWithT5()
        FireEveryTrigger(game)

        local reloaded = Reloaded(game)
        FireEveryTrigger(reloaded)

        assert.are.equal("T5", reloaded.Worn(13))
        assert.are.equal("dawn", HoldKinds(reloaded))
    end)

    it("survives Western Plaguelands", function()
        local game = InEasternWithT5()
        FireEveryTrigger(game)

        game.GoTo(WESTERN)

        assert.are.equal("T5", game.Worn(13))
    end)

    it("stays through Durotar, then SD goes on over T5 at the second entry, and T5 comes back after it", function()
        local game = InEasternWithT5()
        FireEveryTrigger(game)
        game.GoTo(WESTERN)

        game.GoTo(DUROTAR)
        assert.are.equal("T5", game.Worn(13))
        assert.are.equal("", HoldKinds(game))
        game.GoTo(EASTERN)
        assert.are.equal("SD", game.Worn(13))
        game.GoTo(DUROTAR)

        assert.are.equal("T5", game.Worn(13))
        AssertQuiet(game)
    end)

    describe("with the forest row also on the first slot and JG in the bags", function()
        local profile = { dawnSlot = "first", forestSlot = { primary = "first" } }

        local function Client()
            local game = LoggedIn({ profile = profile, bags = Bags(SD, JG, T5), place = EASTERN })
            assert.are.equal("SD", game.Worn(13))
            PutByHand(13, 3)
            return game
        end

        it("keeps T5 in Western Plaguelands and Tirisfal Glades", function()
            local game = Client()

            game.GoTo(WESTERN)
            assert.are.equal("T5", game.Worn(13))
            game.GoTo(TIRISFAL)

            assert.are.equal("T5", game.Worn(13))
            assert.are.equal("forest", HoldKinds(game))
        end)

        it("puts JG on at Tirisfal Glades after Durotar", function()
            local game = Client()
            game.GoTo(WESTERN)
            game.GoTo(TIRISFAL)

            game.GoTo(DUROTAR)
            assert.are.equal("T5", game.Worn(13))
            game.GoTo(TIRISFAL)

            assert.are.equal("JG", game.Worn(13))
            AssertQuiet(game)
        end)
    end)

    it("keeps T5 after the dismount until Durotar when the carrot was on and the dawn row waited", function()
        local game = LoggedIn({ profile = { carrotSlot = "first", dawnSlot = "first" }, bags = Bags(SD, C, T5) })
        game.Mount()
        game.GoTo(EASTERN)
        assert.are.equal("C", game.Worn(13))

        PutByHand(13, 3)
        game.Dismount()
        FireEveryTrigger(game)

        assert.are.equal("T5", game.Worn(13))
        assert.are.equal("SD", game.BagGUID(0, 1))
        game.GoTo(DUROTAR)
        assert.are.equal("T5", game.Worn(13))
        assert.are.equal("", HoldKinds(game))
        game.GoTo(EASTERN)
        assert.are.equal("SD", game.Worn(13))
    end)
end)

describe("V-11 apply with gear", function()
    local function Held()
        local game = LoggedIn({ profile = { dawnSlot = "first" }, bags = Bags(SD, T3, T5), place = EASTERN })
        PutByHand(13, 3)
        FireEveryTrigger(game)
        assert.are.equal("T5", game.Worn(13))
        return game
    end

    it("puts SD on again after a spec switch", function()
        local game = Held()

        game.casting = true
        game.SwitchSpec(2)
        game.casting = false
        game.Fire("UNIT_SPELLCAST_STOP", "player")

        assert.are.equal("SD", game.Worn(13))
    end)

    it("puts SD on again after /ssf apply", function()
        local game = Held()

        SlashCmdList.SPECSWAPFOREVER("apply")

        assert.are.equal("SD", game.Worn(13))
    end)

    it("puts SD on again after Apply Now", function()
        local game = Held()
        local button
        for _, row in ipairs(game.optionsPage) do
            if row.buttonText == "Apply Now" then
                button = row
            end
        end

        button.onClick()

        assert.are.equal("SD", game.Worn(13))
    end)

    it("puts SD on after the set when /ssf apply equips a set that takes 13", function()
        local game = LoggedIn({
            profile = { dawnSlot = "first", equipmentSet = { primary = "B" } },
            sets = { [7] = { name = "B", items = { [13] = T3 } } },
            bags = Bags(SD, T3, T5),
            place = EASTERN,
        })

        SlashCmdList.SPECSWAPFOREVER("apply")

        assert.are.equal("SD", game.Worn(13))
        game.GoTo(DUROTAR)
        assert.are.equal("T3", game.Worn(13))
    end)
end)

describe("V-12 persistence", function()
    local function SavedDawn()
        return { zoneRecords = { dawn = { slot = 13, placed = "SD", removed = "T1", link = T1.link } } }
    end

    local function Relaunched(options)
        options = options or {}
        return NewClient({
            profile = options.profile or { dawnSlot = "first" },
            worn = { [13] = SD, [14] = T2 },
            bags = Bags(T1, T3),
            char = options.char or SavedDawn(),
            place = options.place,
            bagsLoaded = options.bagsLoaded,
        })
    end

    it("puts T1 back at login in Durotar", function()
        local game = Relaunched()

        game.LogIn()

        assert.are.equal("T1", game.Worn(13))
        AssertQuiet(game)
        SettleAgain(game)
        assert.are.equal("", RecordKinds(game))
    end)

    it("changes nothing at login in Eastern Plaguelands", function()
        local game = Relaunched({ place = EASTERN })

        game.LogIn()

        assert.are.equal("SD", game.Worn(13))
        assert.are.same({}, game.slotChanges)
        assert.are.equal("dawn", RecordKinds(game))
    end)

    it("puts T1 back after a reload in Durotar", function()
        local game = Relaunched()

        game.Fire("ADDON_LOADED", "SpecSwapForever")
        game.Fire("PLAYER_ENTERING_WORLD", false, true)

        assert.are.equal("T1", game.Worn(13))
    end)

    it("changes and prints nothing until the bags are loaded", function()
        local game = Relaunched({ bagsLoaded = false })

        game.LogIn()
        for _, event in ipairs({ "ZONE_CHANGED", "PLAYER_ALIVE", "ITEM_UNLOCKED", "PLAYER_REGEN_ENABLED" }) do
            game.Fire(event, "player")
        end
        game.Wait(5)
        assert.are.equal("SD", game.Worn(13))
        assert.are.same({}, game.slotChanges)
        assert.are.same({}, game.printed)
        game.LoadBags()

        assert.are.equal("T1", game.Worn(13))
        AssertQuiet(game)
    end)

    it("keeps SD in the bags in Eastern Plaguelands while the hold is saved", function()
        local game = NewClient({ profile = { dawnSlot = "first" }, char = { zoneHolds = { dawn = true } },
            place = EASTERN })

        game.LogIn()
        FireEveryTrigger(game)

        assert.are.equal("T1", game.Worn(13))
        assert.are.same({}, game.slotChanges)
        game.GoTo(DUROTAR)
        game.GoTo(EASTERN)
        assert.are.equal("SD", game.Worn(13))
    end)

    it("changes nothing in Durotar for a character with no records on the same profile", function()
        local game = NewClient({ profile = { dawnSlot = "first" }, worn = { [13] = SD, [14] = T2 },
            bags = Bags(T1), char = {} })

        game.LogIn()
        SettleAgain(game)

        assert.are.equal("SD", game.Worn(13))
        assert.are.same({}, game.slotChanges)
    end)

    it("puts SD on at login in Eastern Plaguelands", function()
        local game = LoggedIn({ profile = { dawnSlot = "first" }, place = EASTERN })

        assert.are.equal("SD", game.Worn(13))
    end)

    it("puts SD on at the 4-second run when the map becomes known before it, with no zone event", function()
        local game = LoggedIn({ profile = { dawnSlot = "first" }, place = { uiMapID = false } })
        game.Wait(1)
        assert.are.equal("T1", game.Worn(13))

        game.place.uiMapID = 1423
        assert.are.equal("T1", game.Worn(13))
        game.Wait(3)

        assert.are.equal("SD", game.Worn(13))
    end)

    it("puts SD on at the 1-second run when the map is known by then", function()
        local game = LoggedIn({ profile = { dawnSlot = "first" }, place = { uiMapID = false } })

        game.place.uiMapID = 1423
        game.Wait(1)

        assert.are.equal("SD", game.Worn(13))
    end)

    it("puts SD on at the first zone event that finds the map when it stays unknown past the 4-second run", function()
        local game = LoggedIn({ profile = { dawnSlot = "first" }, place = { uiMapID = false } })
        game.Wait(10)
        assert.are.equal("T1", game.Worn(13))

        game.place.uiMapID = 1423
        game.Wait(10)
        assert.are.equal("T1", game.Worn(13))
        game.Fire("ZONE_CHANGED")

        assert.are.equal("SD", game.Worn(13))
    end)

    it("queues no timed run while no zone row is set", function()
        local game = LoggedIn()

        assert.are.same({}, game.timers)
    end)
end)

describe("V-13 taxi", function()
    it("changes no zone slot until landing for a flight from Eastern Plaguelands to Durotar, then puts T1 back", function()
        local game = LoggedIn({ profile = { dawnSlot = "first" }, place = EASTERN })
        game.slotChanges = {}

        game.TakeTaxi()
        game.GoTo(DUROTAR)
        FireEveryTrigger(game)
        assert.are.equal("SD", game.Worn(13))
        assert.are.same({}, game.slotChanges)
        game.Land()

        assert.are.equal("T1", game.Worn(13))
        AssertQuiet(game)
    end)

    it("puts nothing on during a flight into a place, and SD on at landing", function()
        local game = LoggedIn({ profile = { dawnSlot = "first" } })

        game.TakeTaxi()
        game.GoTo(EASTERN)
        FireEveryTrigger(game)
        assert.are.equal("T1", game.Worn(13))
        assert.are.same({}, game.slotChanges)
        game.Land()

        assert.are.equal("SD", game.Worn(13))
        AssertQuiet(game)
    end)
end)

describe("V-14 setters", function()
    local function InEastern(profile)
        return LoggedIn({ profile = profile or { dawnSlot = "first" }, bags = Bags(SD, T3), place = EASTERN })
    end

    it("changes no slot when the dawn row is set to Don't use, and puts T1 back at the next ZONE_CHANGED", function()
        local game = InEastern()
        game.slotChanges = {}

        game.settings.SpecSwapForever_dawnSlot:SetValue("")
        assert.are.equal("SD", game.Worn(13))
        assert.are.same({}, game.slotChanges)
        game.Fire("ZONE_CHANGED")

        assert.are.equal("T1", game.Worn(13))
        AssertQuiet(game)
    end)

    it("moves SD to 14 at the triggers after the dawn row is set to the second slot", function()
        local game = InEastern()
        game.slotChanges = {}

        game.settings.SpecSwapForever_dawnSlot:SetValue("second")
        assert.are.equal("SD", game.Worn(13))
        assert.are.same({}, game.slotChanges)
        game.Fire("ZONE_CHANGED")
        game.Fire("ZONE_CHANGED")

        assert.are.equal("T1", game.Worn(13))
        assert.are.equal("SD", game.Worn(14))
        AssertQuiet(game)
    end)

    it("finishes the move to 14 within one trigger once the put-back completes", function()
        local game = LoggedIn({ profile = { dawnSlot = "first" }, deferSwaps = true })
        game.GoTo(EASTERN)
        game.CompleteSwaps()
        assert.are.equal("SD", game.Worn(13))

        game.settings.SpecSwapForever_dawnSlot:SetValue("second")
        game.Fire("ZONE_CHANGED")
        game.CompleteSwaps()
        game.CompleteSwaps()

        assert.are.equal("T1", game.Worn(13))
        assert.are.equal("SD", game.Worn(14))
        assert.are.equal(0, #game.pendingSwaps)
        AssertQuiet(game)
    end)

    it("puts the item on at the next trigger when a row is set inside the place", function()
        local game = LoggedIn({ bags = Bags(SD, T3), place = EASTERN })

        game.settings.SpecSwapForever_dawnSlot:SetValue("first")
        assert.are.equal("T1", game.Worn(13))
        assert.are.same({}, game.slotChanges)
        game.Fire("ZONE_CHANGED")

        assert.are.equal("SD", game.Worn(13))
    end)

    it("changes no slot for Defaults, and applies at the next trigger", function()
        local game = InEastern()
        game.slotChanges = {}

        game.ResetProfile()
        assert.are.equal("SD", game.Worn(13))
        assert.are.same({}, game.slotChanges)
        game.Fire("ZONE_CHANGED")

        assert.are.equal("T1", game.Worn(13))
        AssertQuiet(game)
    end)

    it("changes no slot when the profile changes, and applies the other profile at the next trigger", function()
        local game = InEastern()
        game.slotChanges = {}

        game.SetProfile("Other")
        assert.are.equal("SD", game.Worn(13))
        assert.are.same({}, game.slotChanges)
        game.Fire("ZONE_CHANGED")

        assert.are.equal("T1", game.Worn(13))
        AssertQuiet(game)
    end)

    it("changes no slot when the seal or forest row is set or cleared", function()
        local game = LoggedIn({ class = "DRUID", bags = Bags(RSD, JG, T3), place = TIRISFAL })
        assert.are.equal("T1", game.Worn(13))

        game.Setting("primary", "sealSlot"):SetValue("first")
        game.Setting("primary", "forestSlot"):SetValue("second")
        assert.are.equal("T1", game.Worn(13))
        assert.are.equal("T2", game.Worn(14))
        assert.are.same({}, game.slotChanges)
        game.Fire("ZONE_CHANGED")
        assert.are.equal("RSD", game.Worn(13))
        assert.are.equal("JG", game.Worn(14))
        game.slotChanges = {}

        game.Setting("primary", "sealSlot"):SetValue("")
        game.Setting("primary", "forestSlot"):SetValue("")
        assert.are.equal("RSD", game.Worn(13))
        assert.are.equal("JG", game.Worn(14))
        assert.are.same({}, game.slotChanges)
        game.Fire("ZONE_CHANGED")
        game.Fire("ZONE_CHANGED")
        assert.are.equal("T1", game.Worn(13))
        assert.are.equal("T2", game.Worn(14))
        AssertQuiet(game)
    end)
end)

describe("V-16 status", function()
    local function LastLines(game)
        local lines = StatusLines(game)
        return lines[#lines - 2], lines[#lines - 1], lines[#lines]
    end

    for _, row in ipairs({
        { profile = {}, text = "Zone Trinkets: nothing to swap" },
        { profile = { dawnSlot = "first" }, text = "Zone Trinkets: Argent Dawn trinket: First trinket slot" },
        { profile = { dawnSlot = "second" }, text = "Zone Trinkets: Argent Dawn trinket: Second trinket slot" },
    }) do
        it("prints '" .. row.text .. "' between the Mount line and the Action Bars line", function()
            local game = LoggedIn({ profile = row.profile })

            local mount, zone, actionBars = LastLines(game)

            assert.are.equal(PREFIX .. "Mount: nothing to swap", mount)
            assert.are.equal(PREFIX .. row.text, zone)
            assert.is_truthy(actionBars:find("Action Bars:", 1, true))
        end)
    end

    it("prints the spec lines first, for a Priest on the Alliance side", function()
        local game = LoggedIn({
            class = "PRIEST",
            profile = {
                equipmentSet = { primary = "Resto" },
                sealSlot = { primary = "second" },
                forestSlot = { primary = "first" },
            },
            sets = { [3] = { name = "Resto" } },
        })

        local lines = StatusLines(game)

        assert.are.equal(PREFIX .. "Primary Spec (active): Equipment set: Resto; Royal Seal of Eldre'Thalas: "
            .. "Second trinket slot; Cleansed Vilebranch Icon: First trinket slot", lines[1])
        assert.are.equal(PREFIX .. "Secondary Spec: nothing to swap", lines[2])
    end)

    it("lists no seal in a Warrior's spec line", function()
        local game = LoggedIn({ profile = { sealSlot = { primary = "second" }, forestSlot = { primary = "first" } } })

        local lines = StatusLines(game)

        assert.are.equal(PREFIX .. "Primary Spec (active): Cleansed Vilebranch Icon: First trinket slot", lines[1])
    end)

    it("names the Horde item in a Horde character's spec line", function()
        local game = LoggedIn({ faction = "Horde", profile = { forestSlot = { primary = "second" } } })

        local lines = StatusLines(game)

        assert.are.equal(PREFIX .. "Primary Spec (active): Jewel of the Guard Captain: Second trinket slot", lines[1])
    end)

    it("lists the new rows in the About page's spec blocks through SpecChanges", function()
        local game = LoggedIn({
            class = "DRUID",
            profile = { sealSlot = { secondary = "first" }, forestSlot = { primary = "second", secondary = "first" } },
        })

        local lines = game.ShowAbout()

        assert.is_true(Contains(lines, "Cleansed Vilebranch Icon: Second trinket slot"))
        assert.is_true(Contains(lines, "Royal Seal of Eldre'Thalas: First trinket slot"))
        assert.is_true(Contains(lines, "Cleansed Vilebranch Icon: First trinket slot"))
    end)
end)

describe("V-17 chat", function()
    local LEFT_BAGS = { "PLAYER_ALIVE", "PLAYER_CONTROL_GAINED", "ITEM_UNLOCKED", "BAG_UPDATE_DELAYED",
        "PLAYER_REGEN_ENABLED", "UNIT_SPELLCAST_STOP" }

    it("prints one put-back line at leaving when T1 left the bags, and leaves SD on", function()
        local game = LoggedIn({ profile = { dawnSlot = "first" }, place = EASTERN })
        game.Fire("BAG_UPDATE_DELAYED")
        game.bags[0].items[1] = nil

        game.GoTo(DUROTAR)
        for _, event in ipairs(LEFT_BAGS) do
            game.Fire(event, "player")
        end

        assert.are.same({ PREFIX .. T1.link .. " could not be put back on." }, game.printed)
        assert.are.equal("SD", game.Worn(13))
        assert.are.equal("", RecordKinds(game))
    end)

    local function FullBags()
        local items = { [1] = SD }
        for slot = 2, 16 do
            items[slot] = Junk(slot)
        end
        return { [0] = { items = items } }
    end

    local function NoRoomLine(link)
        return PREFIX .. ("no room in your bags, so %s stays on until you free up space."):format(link)
    end

    local function LeavesWithFullBags(game)
        game.GoTo(EASTERN)
        game.bags[0].items[1] = Junk(1)
        game.GoTo(DUROTAR)
    end

    it("prints one no-room line per leaving, whatever triggers follow", function()
        local game = LoggedIn({ profile = { dawnSlot = "first" }, worn = { [14] = T2 }, bags = FullBags() })

        LeavesWithFullBags(game)
        for _, event in ipairs(LEFT_BAGS) do
            game.Fire(event, "player")
        end

        assert.are.equal("SD", game.Worn(13))
        assert.are.same({ NoRoomLine(SD.link) }, game.printed)
    end)

    it("takes SD off when a slot is freed, and prints the line again at the next leaving", function()
        local game = LoggedIn({ profile = { dawnSlot = "first" }, worn = { [14] = T2 }, bags = FullBags() })
        LeavesWithFullBags(game)

        game.bags[0].items[5] = nil
        game.Fire("BAG_UPDATE_DELAYED")
        assert.is_nil(game.Worn(13))
        assert.are.equal("SD", game.BagGUID(0, 5))
        game.GoTo(EASTERN)
        assert.are.equal("SD", game.Worn(13))
        game.bags[0].items[5] = Junk(5)
        game.GoTo(DUROTAR)

        assert.are.same({ NoRoomLine(SD.link), NoRoomLine(SD.link) }, game.printed)
    end)
end)

describe("V-18 requests in flight", function()
    it("sends no second request at leaving while the put-on is pending, then puts T1 back", function()
        local game = LoggedIn({ profile = { dawnSlot = "first" }, deferSwaps = true })
        game.GoTo(EASTERN)
        assert.are.equal(1, #game.pendingSwaps)

        game.GoTo(DUROTAR)
        assert.are.equal(1, #game.pendingSwaps)
        assert.are.equal("T1", game.Worn(13))

        game.CompleteSwaps()
        assert.are.equal("SD", game.Worn(13))
        assert.are.equal(1, #game.pendingSwaps)
        game.CompleteSwaps()

        assert.are.equal("T1", game.Worn(13))
        assert.are.equal("SD", game.BagGUID(0, 1))
        assert.are.equal(0, #game.pendingSwaps)
        SettleAgain(game)
        assert.are.equal("", RecordKinds(game))
        AssertQuiet(game)
    end)

    it("leaves T1 and no record after a refused put-on, and holds the dawn row until Durotar", function()
        local game = LoggedIn({ profile = { dawnSlot = "first" }, deferSwaps = true })
        game.GoTo(EASTERN)

        game.CompleteSwaps(true)
        SettleAgain(game)
        FireEveryTrigger(game)

        assert.are.equal("T1", game.Worn(13))
        assert.are.equal("", RecordKinds(game))
        assert.are.equal("dawn", HoldKinds(game))
        assert.are.equal(0, #game.pendingSwaps)
        game.GoTo(DUROTAR)
        assert.are.equal("", HoldKinds(game))
        game.GoTo(EASTERN)
        assert.are.equal(1, #game.pendingSwaps)
    end)
end)

describe("V-19 the invariant", function()
    local SET_B_CASES = {
        { name = "T3 for 13", items = { [13] = T3 }, ignored = { [10] = true, [8] = true } },
    }
    local SLOTS = { 8, 10, 13, 14 }

    local function Permutations(events)
        if #events <= 1 then
            return { events }
        end
        local result = {}
        for index, event in ipairs(events) do
            local rest = {}
            for other, value in ipairs(events) do
                if other ~= index then
                    rest[#rest + 1] = value
                end
            end
            for _, tail in ipairs(Permutations(rest)) do
                table.insert(tail, 1, event)
                result[#result + 1] = tail
            end
        end
        return result
    end

    local function Subsets(events, allowed)
        local result = {}
        for mask = 0, 2 ^ #events - 1 do
            local chosen, present = {}, {}
            for index, event in ipairs(events) do
                if math.floor(mask / 2 ^ (index - 1)) % 2 == 1 then
                    chosen[#chosen + 1] = event
                    present[event] = true
                end
            end
            if allowed(present) then
                result[#result + 1] = chosen
            end
        end
        return result
    end

    local function Position(order)
        local position = {}
        for index, event in ipairs(order) do
            position[event] = index
        end
        return position
    end

    local function Before(position, first, second)
        return position[first] and position[second] and position[first] < position[second]
    end

    local function PossibleOrder(order, dismounts)
        local at = Position(order)
        for _, pair in ipairs({ { "mount", "dismount" }, { "combatStart", "combatEnd" },
            { "switchBegin", "switchEnd" }, { "enter", "leave" } }) do
            if at[pair[1]] and at[pair[2]] and not Before(at, pair[1], pair[2]) then
                return false
            end
        end
        if dismounts and at.switchBegin and not Before(at, "mount", "switchBegin") then
            return false
        end
        local switchStartedInCombat = at.switchBegin and at.combatStart and at.combatStart < at.switchBegin
            and not (at.combatEnd and at.combatEnd < at.switchBegin)
        local mountedDuringSwitch = at.switchBegin and at.mount and at.switchBegin < at.mount
            and not (at.switchEnd and at.switchEnd < at.mount)
        if switchStartedInCombat or mountedDuringSwitch then
            return false
        end
        return true
    end

    local function OrdersOf(variant)
        local events = { "mount", "combatStart", "combatEnd", "enter", "leave" }
        if variant ~= "dismounting" then
            events[#events + 1] = "dismount"
        end
        if variant ~= "none" then
            events[#events + 1] = "switchBegin"
            events[#events + 1] = "switchEnd"
        end
        local subsets = Subsets(events, function(present)
            return (not present.combatEnd or present.combatStart)
                and (not present.switchEnd or present.switchBegin)
                and (not present.dismount or present.mount)
                and (not present.leave or present.enter)
                and (variant ~= "dismounting" or not present.switchBegin or present.mount)
        end)
        local orders = {}
        for _, subset in ipairs(subsets) do
            for _, order in ipairs(Permutations(subset)) do
                if PossibleOrder(order, variant == "dismounting") then
                    orders[#orders + 1] = order
                end
            end
        end
        return orders
    end

    local function Play(game, order, variant, place)
        local steps = {
            mount = function() game.Mount() end,
            dismount = function() game.Dismount() end,
            enter = function() game.GoTo(place) end,
            leave = function() game.GoTo(DUROTAR) end,
            combatStart = function()
                game.inCombat = true
                game.Fire("PLAYER_REGEN_DISABLED")
            end,
            combatEnd = function()
                game.inCombat = false
                game.Fire("PLAYER_REGEN_ENABLED")
            end,
            switchBegin = function()
                game.casting = true
                if variant == "dismounting" then
                    game.Dismount()
                end
                game.SwitchSpec(2)
            end,
            switchEnd = function()
                game.casting = false
                game.Fire("UNIT_SPELLCAST_STOP", "player")
            end,
        }
        local function FinishLikeAPlayer()
            if game.casting then
                steps.switchEnd()
            end
            if game.inCombat then
                steps.combatEnd()
            end
            if game.mounted then
                steps.dismount()
            end
        end

        local entered, left = false, false
        for _, event in ipairs(order) do
            steps[event]()
            entered = entered or event == "enter"
            left = left or event == "leave"
        end
        FinishLikeAPlayer()
        if game.lateSetSwaps then
            game.StartSetSwaps()
        end
        return entered and not left
    end

    local function Run(setup, profile, case, order, variant, timing)
        local game = LoggedIn({
            profile = profile,
            class = setup.class,
            bags = setup.bags,
            sets = { [7] = { name = "B", items = case.items, ignored = case.ignored } },
            lateSetSwaps = timing == "late",
        })
        game.Fire("BAG_UPDATE_DELAYED")
        local stays = Play(game, order, variant, setup.place)
        local wornAtEnd = game.Worn(13)
        if stays then
            game.GoTo(DUROTAR)
        end
        return game, stays, wornAtEnd
    end

    local MOUNT_ROWS = { carrotSlot = "first", ridingGear = true }
    local WITH_SET = { equipmentSet = { secondary = "B" } }

    local function ProfileOf(rows)
        local profile = {}
        for key, value in pairs(rows) do
            profile[key] = value
        end
        for key, value in pairs(WITH_SET) do
            profile[key] = value
        end
        return profile
    end

    local function BagsOf(...)
        local items = { [1] = C, [2] = G930, [3] = B464, [4] = T3 }
        for index, item in ipairs({ ... }) do
            items[4 + index] = item
        end
        return { [0] = { items = items } }
    end

    -- With every row off, the worn gear depends on the order and the set alone, so the many setups share one answer.
    local offLines = {}

    local function OffLine(setup, off, case, order, variant, label, timing)
        local key = case.name .. "|" .. variant .. "|" .. timing .. "|" .. label
        if not offLines[key] then
            offLines[key] = WornLine((Run(setup, off, case, order, variant, timing)), SLOTS)
        end
        return offLines[key]
    end

    local SETUPS = {
        {
            name = "the dawn row in Eastern Plaguelands",
            class = "WARRIOR",
            rows = { dawnSlot = "first" },
            bags = BagsOf(SD),
            place = EASTERN,
            expected = "SD",
        },
        {
            name = "the dawn and forest rows in Eastern Plaguelands",
            class = "WARRIOR",
            rows = { dawnSlot = "first", forestSlot = { primary = "first", secondary = "first" } },
            bags = BagsOf(SD, JG),
            place = EASTERN,
            expected = "SD",
        },
        {
            name = "the forest row in Tirisfal Glades",
            class = "WARRIOR",
            rows = { forestSlot = { primary = "first", secondary = "first" } },
            bags = BagsOf(SD, JG),
            place = TIRISFAL,
            expected = "JG",
        },
        {
            name = "a Druid's dawn, seal and forest rows in Eastern Plaguelands",
            class = "DRUID",
            rows = { dawnSlot = "first", sealSlot = { primary = "first", secondary = "first" },
                forestSlot = { primary = "first", secondary = "first" } },
            bags = BagsOf(SD, JG, RSD),
            place = EASTERN,
            expected = "SD",
        },
        {
            name = "a Druid's seal and forest rows in Tirisfal Glades",
            class = "DRUID",
            rows = { sealSlot = { primary = "first", secondary = "first" },
                forestSlot = { primary = "first", secondary = "first" } },
            bags = BagsOf(SD, JG, RSD),
            place = TIRISFAL,
            expected = "RSD",
        },
    }

    -- A run without a switch has no set swap to wait for.
    local VARIANT_TIMINGS = {
        { "none", "default" },
        { "staying", "default" },
        { "staying", "late" },
        { "dismounting", "default" },
        { "dismounting", "late" },
    }

    for _, setup in ipairs(SETUPS) do
        for _, case in ipairs(SET_B_CASES) do
            for _, run in ipairs(VARIANT_TIMINGS) do
                local variant, timing = run[1], run[2]
                it(("wears what it would with every row off, for every order, with %s, set B listing %s, "
                    .. "switch: %s, timing: %s"):format(setup.name, case.name, variant, timing), function()
                    local orders = OrdersOf(variant)
                    assert.is_true(#orders > 0)
                    local on = ProfileOf(MOUNT_ROWS)
                    for key, value in pairs(setup.rows) do
                        on[key] = value
                    end
                    local off = ProfileOf({})
                    local broken, stayed = {}, 0
                    for _, order in ipairs(orders) do
                        local label = table.concat(order, " > ")
                        local onGame, stays, wornAtEnd = Run(setup, on, case, order, variant, timing)
                        stayed = stayed + (stays and 1 or 0)
                        local offLine = OffLine(setup, off, case, order, variant, label, timing)
                        if WornLine(onGame, SLOTS) ~= offLine then
                            broken[#broken + 1] = ("%s: on %s, off %s"):format(label, WornLine(onGame, SLOTS), offLine)
                        elseif stays and wornAtEnd ~= setup.expected then
                            broken[#broken + 1] = ("%s: wore %s before leaving, not %s"):format(label,
                                tostring(wornAtEnd), setup.expected)
                        elseif onGame.refusedSwaps ~= 0 or onGame.castsInterrupted ~= 0 then
                            broken[#broken + 1] = ("%s: %d refused, %d interrupted"):format(label,
                                onGame.refusedSwaps, onGame.castsInterrupted)
                        elseif #onGame.printed ~= 0 then
                            broken[#broken + 1] = label .. ": printed " .. onGame.printed[1]
                        end
                    end
                    assert.are.same({}, broken)
                    assert.is_true(stayed > 0, "no order entered without leaving")
                end)
            end
        end
    end
end)

describe("V-22 a spec switch whose set swap starts after the call", function()
    local SET_B = { [7] = { name = "B", items = { [13] = T3, [14] = T5 } } }

    local function InScholomanceWithAC()
        local game = LoggedIn({
            profile = { dawnSlot = "first", equipmentSet = { secondary = "B" } },
            sets = SET_B,
            bags = Bags(AC, T3, T5),
            lateSetSwaps = true,
        })
        game.GoTo(WESTERN)
        game.GoTo(SCHOLOMANCE)
        return game
    end

    it("keeps AC on over the set's trinket when AC was worn", function()
        local game = InScholomanceWithAC()
        assert.are.equal("AC", game.Worn(13))

        CastSwitch(game)

        assert.are.equal("AC", game.Worn(13))
        assert.are.same({ 7 }, game.queuedSetSwaps)

        game.StartSetSwaps()
        FireEveryTrigger(game)

        assert.are.equal("AC", game.Worn(13))
        assert.are.equal("T5", game.Worn(14))
        assert.are.equal("", HoldKinds(game))

        game.GoTo(DUROTAR)
        assert.are.equal("T3", game.Worn(13))
        AssertQuiet(game)
    end)

    it("puts AC on over the set's trinket when AC was held", function()
        local game = InScholomanceWithAC()
        PutByHand(13, 2)
        FireEveryTrigger(game)
        assert.are.equal("dawn", HoldKinds(game))

        CastSwitch(game)

        assert.are.same({ 7 }, game.queuedSetSwaps)

        game.StartSetSwaps()
        FireEveryTrigger(game)

        assert.are.equal("AC", game.Worn(13))
        assert.are.equal("T5", game.Worn(14))
        assert.are.equal("", HoldKinds(game))

        game.GoTo(DUROTAR)
        assert.are.equal("T3", game.Worn(13))
        AssertQuiet(game)
    end)
end)

local MATRIX_ROWS = {
    { kind = "dawn", item = AC, class = "WARRIOR", key = "dawnSlot" },
    { kind = "seal", item = RSL, class = "PALADIN", key = "sealSlot", perSpec = true },
    { kind = "forest", item = JG, class = "WARRIOR", key = "forestSlot", perSpec = true },
}

local MATRIX_STATES = { "worn", "in the bags", "held" }

local MATRIX_SHAPES = {
    { name = "both slots", items = { [13] = T3, [14] = T5 } },
    { name = "the row slot", items = { [13] = T3 } },
    { name = "13 ignored", items = { [14] = T5 }, ignored = { [13] = true } },
}

local MATRIX_PATHS = { "switch", "/ssf apply", "Apply Now" }

local MATRIX_TIMINGS = { "default", "late" }

local function RowSetting(game, row, specKey)
    if row.perSpec then
        return game.Setting(specKey, row.key)
    end
    return game.settings["SpecSwapForever_" .. row.key]
end

local function RowProfile(row)
    return { [row.key] = row.perSpec and { primary = "first", secondary = "first" } or "first" }
end

local function ApplyNowButton(game)
    for _, row in ipairs(game.optionsPage) do
        if row.buttonText == "Apply Now" then
            return row
        end
    end
end

-- Builds the state before the path runs, in Western Plaguelands where every row applies. The set of the spec being applied is B: spec 2's on a switch, spec 1's on the apply paths.
local function Scenario(row, state, shape, timing, path, deferSwaps)
    local specKey = path == "switch" and "secondary" or "primary"
    local profile = { equipmentSet = { [specKey] = "B" } }
    if state ~= "in the bags" then
        for key, value in pairs(RowProfile(row)) do
            profile[key] = value
        end
    end
    local game = LoggedIn({
        profile = profile,
        sets = { [7] = { name = "B", items = shape.items, ignored = shape.ignored } },
        bags = Bags(row.item, T3, T5, T4),
        class = row.class,
        deferSwaps = deferSwaps,
        lateSetSwaps = timing == "late",
    })
    game.GoTo(WESTERN)
    if deferSwaps then
        game.CompleteSwaps()
    end
    if state == "held" then
        PutByHand(13, 4)
        game.Fire("ZONE_CHANGED")
        assert.are.equal("T4", game.Worn(13))
        assert.are.equal(row.kind, HoldKinds(game))
    elseif state == "in the bags" then
        RowSetting(game, row, specKey):SetValue("first")
        assert.are.equal("T1", game.Worn(13))
        assert.are.equal("", RecordKinds(game))
    else
        assert.are.equal(row.item.guid, game.Worn(13))
    end
    return game
end

local function RunPath(game, path)
    if path == "switch" then
        CastSwitch(game)
        return
    end
    game.slotChanges = {}
    if path == "/ssf apply" then
        SlashCmdList.SPECSWAPFOREVER("apply")
    else
        ApplyNowButton(game).onClick()
    end
end

local function EndSwap(game, timing)
    if timing == "late" then
        game.StartSetSwaps()
    end
end

local function TrinketOf(shape, slot, otherwise)
    local item = shape.items[slot]
    return item and item.guid or otherwise
end

local function CaseName(row, state, shape, timing, path)
    return ("%s row, %s, set listing %s, %s timing, %s"):format(row.kind, state, shape.name, timing, path)
end

local function ForEachCase(paths, body, timings)
    for _, row in ipairs(MATRIX_ROWS) do
        for _, state in ipairs(MATRIX_STATES) do
            for _, shape in ipairs(MATRIX_SHAPES) do
                for _, timing in ipairs(timings or MATRIX_TIMINGS) do
                    for _, path in ipairs(paths) do
                        body(row, state, shape, timing, path)
                    end
                end
            end
        end
    end
end

local function AssertEnded(game, row, shape)
    local line = WornLine(game)
    assert.are.equal(row.item.guid, game.Worn(13), line)
    assert.are.equal(TrinketOf(shape, 14, "T2"), game.Worn(14), line)
    assert.are.equal("", HoldKinds(game))
end

local function BackAfterLeaving(state, shape)
    return TrinketOf(shape, 13, state == "held" and "T4" or "T1")
end

describe("V-23 matrix", function()
    ForEachCase(MATRIX_PATHS, function(row, state, shape, timing, path)
        it("(a) and (b) end with the zone item over the set, each slot changed within bounds: "
            .. CaseName(row, state, shape, timing, path), function()
            local game = Scenario(row, state, shape, timing, path)

            RunPath(game, path)
            EndSwap(game, timing)

            AssertEnded(game, row, shape)
            assert.is_true(Changes(game, 13) <= 2, "slot 13 changed " .. Changes(game, 13) .. " times")
            assert.is_true(Changes(game, 14) <= 1, "slot 14 changed " .. Changes(game, 14) .. " times")
            AssertQuiet(game)
        end)

        it("(c) changes no slot and holds nothing at any trigger afterwards: "
            .. CaseName(row, state, shape, timing, path), function()
            local game = Scenario(row, state, shape, timing, path)
            RunPath(game, path)
            EndSwap(game, timing)
            local ended = WornLine(game)
            game.slotChanges = {}

            FireEveryTrigger(game)

            assert.are.same({}, game.slotChanges)
            assert.are.equal(ended, WornLine(game))
            assert.are.equal("", HoldKinds(game))
            AssertQuiet(game)
        end)

        it("(d) puts the trinket the zone item replaced back in 13 in Durotar and leaves 14: "
            .. CaseName(row, state, shape, timing, path), function()
            local game = Scenario(row, state, shape, timing, path)
            RunPath(game, path)
            EndSwap(game, timing)
            local in14 = game.Worn(14)

            game.GoTo(DUROTAR)

            assert.are.equal(BackAfterLeaving(state, shape), game.Worn(13), WornLine(game))
            assert.are.equal(in14, game.Worn(14))
            AssertQuiet(game)
        end)
    end)
end)

local LATE_ONLY = { "late" }

describe("V-24 waiting for a late set swap", function()
    local function FireEveryTriggerNow(game)
        for _, event in ipairs(TRIGGERS) do
            game.Fire(event, "player")
        end
        game.Fire("PLAYER_ENTERING_WORLD", false, false)
    end

    ForEachCase({ "switch", "/ssf apply" }, function(row, state, shape, timing, path)
        it("changes no slot at any trigger before the swap starts: " .. CaseName(row, state, shape, timing, path),
            function()
            local game = Scenario(row, state, shape, timing, path)
            RunPath(game, path)
            local waiting = WornLine(game)
            assert.are.same({ 7 }, game.queuedSetSwaps)

            FireEveryTriggerNow(game)

            assert.are.same({}, game.slotChanges)
            assert.are.equal(waiting, WornLine(game))
            AssertQuiet(game)
        end)

        it("leaves what V-23 (d) names when Durotar comes before the start: "
            .. CaseName(row, state, shape, timing, path), function()
            local game = Scenario(row, state, shape, timing, path)
            RunPath(game, path)
            local waiting = WornLine(game)

            game.GoTo(DUROTAR)
            assert.are.same({}, game.slotChanges)
            assert.are.equal(waiting, WornLine(game))
            game.StartSetSwaps()

            assert.are.equal(BackAfterLeaving(state, shape), game.Worn(13), WornLine(game))
            assert.are.equal(TrinketOf(shape, 14, "T2"), game.Worn(14), WornLine(game))
            assert.are.equal("", HoldKinds(game))
            game.Fire("ZONE_CHANGED")
            assert.are.equal("", RecordKinds(game))
            AssertQuiet(game)
        end)
    end, LATE_ONLY)
end)

describe("V-25 the fallback after a swap that never starts", function()
    local function WaitsOutTheFallback(row, state, shape)
        local game = Scenario(row, state, shape, "late", "switch")
        RunPath(game, "switch")
        local waiting = WornLine(game)

        game.Wait(4)
        assert.are.same({}, game.slotChanges)
        assert.are.equal(waiting, WornLine(game))
        game.Wait(1)

        assert.are.equal(row.item.guid, game.Worn(13), WornLine(game))
        if state == "worn" then
            assert.are.same({}, game.slotChanges)
        end
        assert.are.equal("", HoldKinds(game))
        return game
    end

    ForEachCase({ "switch" }, function(row, state, shape, timing, path)
        it("waits out the fallback, then ends as V-23 (a) and (c): "
            .. CaseName(row, state, shape, timing, path), function()
            local game = WaitsOutTheFallback(row, state, shape)

            game.StartSetSwaps()
            AssertEnded(game, row, shape)
            game.slotChanges = {}
            FireEveryTrigger(game)

            assert.are.same({}, game.slotChanges)
            AssertEnded(game, row, shape)
            AssertQuiet(game)
        end)

        it("then ends as V-23 (a) and (d): " .. CaseName(row, state, shape, timing, path), function()
            local game = WaitsOutTheFallback(row, state, shape)

            game.StartSetSwaps()
            AssertEnded(game, row, shape)
            local in14 = game.Worn(14)
            game.GoTo(DUROTAR)

            assert.are.equal(BackAfterLeaving(state, shape), game.Worn(13), WornLine(game))
            assert.are.equal(in14, game.Worn(14))
            AssertQuiet(game)
        end)
    end, LATE_ONLY)
end)

local function InScholomance(options)
    local game = LoggedIn({
        profile = { dawnSlot = "first", equipmentSet = { secondary = "B" } },
        sets = { [7] = { name = "B", items = { [13] = T3, [14] = T5 } } },
        bags = Bags(AC, T3, T5, T4),
        deferSwaps = options.deferSwaps,
        lateSetSwaps = options.lateSetSwaps,
    })
    for _, place in ipairs({ WESTERN, SCHOLOMANCE }) do
        game.GoTo(place)
        game.CompleteSwaps()
    end
    assert.are.equal("AC", game.Worn(13))
    return game
end

local function RecordEvents(game)
    local fired = {}
    local fire = game.Fire
    game.Fire = function(event, ...)
        fired[#fired + 1] = event
        return fire(event, ...)
    end
    return fired
end

local function LastIndexOf(events, wanted)
    local last
    for index, event in ipairs(events) do
        if event == wanted then
            last = index
        end
    end
    return last
end

describe("V-26 a set swap whose moves wait", function()
    for _, timing in ipairs(MATRIX_TIMINGS) do
        it(("puts AC back over the set's trinket once the moves complete, %s timing"):format(timing), function()
            local game = InScholomance({ deferSwaps = true, lateSetSwaps = timing == "late" })

            CastSwitch(game)
            if timing == "late" then
                assert.are.same({}, game.pendingSwaps)
                game.StartSetSwaps()
            end

            assert.is_true(#game.pendingSwaps > 0, "the set's moves should wait")
            assert.are.equal("AC", game.Worn(13))
            local fired = RecordEvents(game)
            game.CompleteSwaps()
            assert.are.equal("T3", game.Worn(13))
            assert.are.equal(1, #game.pendingSwaps, "the run after the report puts AC on")
            assert.is_true(LastIndexOf(fired, "ITEM_UNLOCKED") < LastIndexOf(fired, "EQUIPMENT_SWAP_FINISHED"))
            game.CompleteSwaps()

            assert.are.equal("AC", game.Worn(13))
            assert.are.equal("T5", game.Worn(14))
            assert.are.equal("", HoldKinds(game))
            assert.are.same({}, game.pendingSwaps)
            AssertQuiet(game)
        end)
    end
end)

describe("V-27 the player's change after the set swap", function()
    it("keeps T4 in 13 and holds dawn, and Durotar leaves T4", function()
        local game = InScholomance({ lateSetSwaps = true })
        CastSwitch(game)
        game.StartSetSwaps()
        assert.are.equal("AC", game.Worn(13))
        assert.are.equal("T4", game.BagGUID(0, 4))

        PutByHand(13, 4)
        FireEveryTrigger(game)

        assert.are.equal("T4", game.Worn(13))
        assert.are.equal("dawn", HoldKinds(game))
        game.GoTo(DUROTAR)
        assert.are.equal("T4", game.Worn(13))
        AssertQuiet(game)
    end)
end)

describe("V-29 a report that comes while the set's moves wait", function()
    local function EarlyReport(game)
        CastSwitch(game)
        assert.is_true(#game.pendingSwaps > 0, "the set's moves should wait")
        game.Fire("EQUIPMENT_SWAP_FINISHED", true, 7)
    end

    local function AssertAtEnd(game)
        game.CompleteSwaps()
        game.CompleteSwaps()
        assert.are.equal("AC", game.Worn(13), WornLine(game))
        assert.are.equal("T5", game.Worn(14), WornLine(game))
        assert.are.equal("", HoldKinds(game))
        assert.are.same({}, game.pendingSwaps)
        AssertQuiet(game)
    end

    it("puts AC back when AC was worn", function()
        local game = InScholomance({ deferSwaps = true })

        EarlyReport(game)

        AssertAtEnd(game)
    end)

    it("puts AC on when AC was in the bags", function()
        local both = MATRIX_SHAPES[1]
        local game = Scenario(MATRIX_ROWS[1], "in the bags", both, "default", "switch", true)

        EarlyReport(game)

        AssertAtEnd(game)
    end)
end)
