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
local T1_COPY = Gear("T1b", 1001, TRINKET)
local T2 = Gear("T2", 1002, TRINKET)
local T3 = Gear("T3", 1003, TRINKET)
local T5 = Gear("T5", 1005, TRINKET)
local C = Gear("C", 11122, TRINKET, { name = "Carrot on a Stick" })
local G0 = Gear("G0", 2000, HAND)
local G930 = Gear("G930", 2001, HAND, { enchant = 930, name = "Riding Gloves" })
local B0 = Gear("B0", 3000, FEET)
local B464 = Gear("B464", 3001, FEET, { enchant = 464, name = "Spurred Boots" })

local junk = {}
local function Junk(slot)
    junk[slot] = junk[slot] or Gear("J" .. slot, 9000 + slot, "INVTYPE_NECK")
    return junk[slot]
end

local ON = { carrotSlot = "first", ridingGear = true }
local ON_WITH_SET = { carrotSlot = "first", ridingGear = true, equipmentSet = { secondary = "B" } }
local OFF_WITH_SET = { equipmentSet = { secondary = "B" } }

local WORN = { [13] = T1, [14] = T2, [10] = G0, [8] = B0 }
local BAGS = { [0] = { items = { [1] = C, [2] = G930, [3] = B464, [4] = T3 } } }

local ORIGINAL_WORN = "8=B0 10=G0 13=T1 14=T2"
local ORIGINAL_BAG = "1=C 2=G930 3=B464 4=T3"
local MOUNTED_WORN = "8=B464 10=G930 13=C 14=T2"
local MOUNTED_BAG = "1=T1 2=G0 3=B0 4=T3"

local SAVED_MOUNTED_WORN = { [13] = C, [14] = T2, [10] = G930, [8] = B464 }
local SAVED_MOUNTED_BAGS = { [0] = { items = { [1] = T1, [2] = G0, [3] = B0, [4] = T3 } } }

local function SavedRecords()
    return {
        mountRecords = {
            carrot = { slot = 13, placed = "C", removed = "T1", link = T1.link },
            gloves = { slot = 10, placed = "G930", removed = "G0", link = G0.link },
            boots = { slot = 8, placed = "B464", removed = "B0", link = B0.link },
        },
    }
end

local function NewClient(options)
    options = options or {}
    return Wow.Load({
        profile = options.profile or ON,
        worn = options.worn or WORN,
        bags = options.bags or BAGS,
        sets = options.sets,
        char = options.char,
        mounted = options.mounted,
        dead = options.dead,
        deferSwaps = options.deferSwaps,
        bagsLoaded = options.bagsLoaded,
        global = { settingsVersion = 2 },
    })
end

local function LoggedIn(options)
    local game = NewClient(options)
    game.LogIn()
    return game
end

local function WornLine(game)
    local parts = {}
    for _, slot in ipairs({ 8, 10, 13, 14 }) do
        parts[#parts + 1] = slot .. "=" .. (game.Worn(slot) or "-")
    end
    return table.concat(parts, " ")
end

local function BagLine(game, bag)
    bag = bag or 0
    local parts = {}
    for slot = 1, game.bags[bag].size do
        local guid = game.BagGUID(bag, slot)
        if guid then
            parts[#parts + 1] = slot .. "=" .. guid
        end
    end
    return table.concat(parts, " ")
end

local function RecordKinds(game)
    local kinds = {}
    for kind in pairs(game.db.char.mountRecords) do
        kinds[#kinds + 1] = kind
    end
    table.sort(kinds)
    return table.concat(kinds, ", ")
end

local function SettleMountGearAgain(game)
    game.Fire("PLAYER_ALIVE")
end

local function NoRoomLine(link)
    return PREFIX .. ("no room in your bags, so %s stays on until you free up space."):format(link)
end

after_each(function()
    Wow.Unload()
end)

describe("mounting", function()
    local combinations = {
        {
            name = "both options on",
            profile = ON,
            worn = MOUNTED_WORN,
            bag = MOUNTED_BAG,
            kinds = "boots, carrot, gloves",
        },
        {
            name = "the second trinket slot",
            profile = { carrotSlot = "second", ridingGear = true },
            worn = "8=B464 10=G930 13=T1 14=C",
            bag = "1=T2 2=G0 3=B0 4=T3",
            kinds = "boots, carrot, gloves",
        },
        {
            name = "only the dropdown",
            profile = { carrotSlot = "first" },
            worn = "8=B0 10=G0 13=C 14=T2",
            bag = "1=T1 2=G930 3=B464 4=T3",
            kinds = "carrot",
        },
        {
            name = "only the checkbox",
            profile = { ridingGear = true },
            worn = "8=B464 10=G930 13=T1 14=T2",
            bag = "1=C 2=G0 3=B0 4=T3",
            kinds = "boots, gloves",
        },
    }

    for _, case in ipairs(combinations) do
        it("puts the chosen gear on from the bags with " .. case.name, function()
            local game = LoggedIn({ profile = case.profile })

            game.Mount()

            assert.are.equal(case.worn, WornLine(game))
            assert.are.equal(case.bag, BagLine(game))
            assert.are.equal(case.kinds, RecordKinds(game))
            assert.are.same({}, game.printed)
        end)
    end

    it("records the GUIDs of what went on and of what came off", function()
        local game = LoggedIn()

        game.Mount()

        assert.are.same(SavedRecords().mountRecords, game.db.char.mountRecords)
    end)

    it("puts nothing on at login or at a loading screen while already mounted", function()
        local game = NewClient({ mounted = true })

        game.LogIn()
        game.Fire("PLAYER_ENTERING_WORLD", false, false)

        assert.are.equal(ORIGINAL_WORN, WornLine(game))
    end)
end)

describe("recognition", function()
    local decoys = {
        { name = "gloves with enchant 931", item = Gear("G931", 2003, HAND, { enchant = 931 }) },
        { name = "gloves with enchant 464", item = Gear("G464", 2005, HAND, { enchant = 464 }) },
        { name = "gloves without an enchant", item = Gear("G0b", 2004, HAND) },
        { name = "boots with enchant 930", item = Gear("B930", 3002, FEET, { enchant = 930 }) },
        { name = "boots with enchant 931", item = Gear("B931", 3003, FEET, { enchant = 931 }) },
        {
            name = "gloves named like riding gloves but without the enchant",
            item = Gear("G930named", 2002, HAND, { name = "Riding Gloves" }),
        },
        { name = "a carrot by name only", item = Gear("Cname", 11123, TRINKET, { name = "Carrot on a Stick" }) },
        { name = "unbound riding gloves", item = Gear("G930u", 2001, HAND, { enchant = 930, bound = false }) },
        { name = "locked riding gloves", item = Gear("G930l", 2001, HAND, { enchant = 930, locked = true }) },
        { name = "unbound boots", item = Gear("B464u", 3001, FEET, { enchant = 464, bound = false }) },
    }

    for _, case in ipairs(decoys) do
        it("puts nothing on for " .. case.name, function()
            local game = LoggedIn({ bags = { [0] = { items = { [1] = case.item } } } })

            game.Mount()
            game.Dismount()

            assert.are.equal(ORIGINAL_WORN, WornLine(game))
            assert.are.same({}, game.slotChanges)
            assert.are.equal("", RecordKinds(game))
        end)
    end

    local G930b = Gear("G930b", 2001, HAND, { enchant = 930, name = "Riding Gloves" })
    local G930c = Gear("G930c", 2001, HAND, { enchant = 930, name = "Riding Gloves" })
    local G930u = Gear("G930u2", 2001, HAND, { enchant = 930, bound = false })
    local G930l = Gear("G930l2", 2001, HAND, { enchant = 930, locked = true })
    local picks = {
        {
            name = "the earlier slot of the backpack",
            bags = { [0] = { items = { [2] = G930, [5] = G930b } }, [1] = { size = 4, items = { [1] = G930c } } },
            worn = "G930",
        },
        {
            name = "the backpack before another bag",
            bags = { [0] = { items = { [9] = G930b } }, [1] = { size = 4, items = { [1] = G930c } } },
            worn = "G930b",
        },
        {
            name = "a bound copy after an unbound one",
            bags = { [0] = { items = { [2] = G930u, [5] = G930 } } },
            worn = "G930",
        },
        {
            name = "an unlocked copy after a locked one",
            bags = { [0] = { items = { [2] = G930l, [5] = G930 } } },
            worn = "G930",
        },
    }

    for _, case in ipairs(picks) do
        it("picks " .. case.name, function()
            local game = LoggedIn({ profile = { ridingGear = true }, bags = case.bags })

            game.Mount()

            assert.are.equal(case.worn, game.Worn(10))
        end)
    end
end)

describe("gear that is missing or already worn", function()
    it("leaves the trinkets alone without a carrot in the bags", function()
        local game = LoggedIn({ bags = { [0] = { items = { [2] = G930, [3] = B464 } } } })

        game.Mount()
        game.Dismount()

        assert.are.equal(ORIGINAL_WORN, WornLine(game))
        assert.are.same({}, game.printed)
    end)

    it("leaves the trinkets alone with the carrot worn in the other slot", function()
        local game = LoggedIn({
            worn = { [13] = T1, [14] = C, [10] = G0, [8] = B0 },
            bags = { [0] = { items = { [2] = G930, [3] = B464 } } },
        })

        game.Mount()
        game.Dismount()

        assert.are.equal("T1", game.Worn(13))
        assert.are.equal("C", game.Worn(14))
    end)

    it("leaves riding gloves that are worn already, though another pair is in the bags", function()
        local game = LoggedIn({
            worn = { [13] = T1, [14] = T2, [10] = G930, [8] = B0 },
            bags = { [0] = { items = { [1] = C, [2] = Gear("G930w", 2001, HAND, { enchant = 930 }) } } },
        })

        game.Mount()
        game.Dismount()

        assert.are.equal("G930", game.Worn(10))
        assert.are.equal("G930w", game.BagGUID(0, 2))
    end)
end)

describe("dismounting", function()
    it("puts the items back and the mount gear in the bags", function()
        local game = LoggedIn()
        game.Mount()

        game.Dismount()

        assert.are.equal(ORIGINAL_WORN, WornLine(game))
        assert.are.equal(ORIGINAL_BAG, BagLine(game))
        assert.are.same({}, game.printed)
    end)

    it("leaves no record at the next trigger", function()
        local game = LoggedIn()
        game.Mount()
        game.Dismount()

        SettleMountGearAgain(game)

        assert.are.equal("", RecordKinds(game))
    end)
end)

describe("two copies of one item", function()
    it("puts back the copy it took off, not an earlier one in the bags", function()
        local game = LoggedIn({ bags = { [0] = { items = { [1] = T1_COPY, [2] = C, [3] = G930, [4] = B464 } } } })

        game.Mount()
        assert.are.equal("T1b", game.BagGUID(0, 1))
        game.Dismount()

        assert.are.equal("T1", game.Worn(13))
        assert.are.equal("T1b", game.BagGUID(0, 1))
    end)

    it("never moves a copy worn in the other trinket slot", function()
        local game = LoggedIn({ worn = { [13] = T1, [14] = T1_COPY, [10] = G0, [8] = B0 } })

        game.Mount()
        game.Dismount()

        assert.are.equal("T1", game.Worn(13))
        assert.are.equal("T1b", game.Worn(14))
        for _, change in ipairs(game.slotChanges) do
            assert.are_not.equal(14, change.slot)
        end
    end)
end)

describe("an empty slot", function()
    local CARROT_ONLY = { carrotSlot = "first" }

    local function FullBagsWithNoRoom()
        local items = { [1] = C }
        for slot = 2, 16 do
            items[slot] = Junk(slot)
        end
        local game = LoggedIn({ profile = CARROT_ONLY, worn = {}, bags = { [0] = { items = items } } })
        game.Mount()
        local slotFreedByCarrot = 1
        game.bags[0].items[slotFreedByCarrot] = Junk(slotFreedByCarrot)
        game.Dismount()
        return game
    end

    it("takes the mount gear and is left empty at the dismount", function()
        local game = LoggedIn({ profile = CARROT_ONLY, worn = {} })

        game.Mount()
        assert.are.equal("C", game.Worn(13))
        game.Dismount()

        assert.is_nil(game.Worn(13))
        assert.are.equal("C", game.BagGUID(0, 1))
        assert.are.same({}, game.printed)
    end)

    it("says once that the bags are full and keeps the gear on, whatever triggers follow", function()
        local game = FullBagsWithNoRoom()

        for _, event in ipairs({ "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_CONTROL_GAINED", "ITEM_UNLOCKED",
            "BAG_UPDATE_DELAYED", "PLAYER_REGEN_ENABLED", "UNIT_SPELLCAST_STOP" }) do
            game.Fire(event, "player")
        end
        game.Fire("PLAYER_ENTERING_WORLD", false, false)

        assert.are.equal("C", game.Worn(13))
        assert.are.same({ NoRoomLine(C.link) }, game.printed)
    end)

    it("takes the gear off when a slot is freed", function()
        local game = FullBagsWithNoRoom()

        game.bags[0].items[5] = nil
        game.Fire("BAG_UPDATE_DELAYED")

        assert.is_nil(game.Worn(13))
        assert.are.equal("C", game.BagGUID(0, 5))
        assert.are.same({ NoRoomLine(C.link) }, game.printed)
    end)

    it("says it again after a second dismount that gets stuck", function()
        local game = FullBagsWithNoRoom()

        game.Mount()
        game.Dismount()

        assert.are.same({ NoRoomLine(C.link), NoRoomLine(C.link) }, game.printed)
    end)
end)

describe("combat", function()
    it("holds a dismount until combat ends", function()
        local game = LoggedIn()
        game.Mount()
        game.inCombat = true
        local changes = #game.slotChanges

        game.Dismount()

        assert.are.equal(MOUNTED_WORN, WornLine(game))
        assert.are.equal(changes, #game.slotChanges)
        assert.are.equal(0, game.refusedSwaps)

        game.inCombat = false
        game.Fire("PLAYER_REGEN_ENABLED")

        assert.are.equal(ORIGINAL_WORN, WornLine(game))
        assert.are.equal(0, game.refusedSwaps)
    end)

    it("puts gear on at combat end for a mount reported in combat, while still mounted", function()
        local game = LoggedIn()
        game.inCombat = true

        game.Mount()
        assert.are.equal(ORIGINAL_WORN, WornLine(game))
        game.inCombat = false
        game.Fire("PLAYER_REGEN_ENABLED")

        assert.are.equal(MOUNTED_WORN, WornLine(game))
        assert.are.equal(0, game.refusedSwaps)
    end)

    it("puts nothing on at combat end after a dismount in combat", function()
        local game = LoggedIn()
        game.inCombat = true

        game.Mount()
        game.Dismount()
        game.inCombat = false
        game.Fire("PLAYER_REGEN_ENABLED")

        assert.are.equal(ORIGINAL_WORN, WornLine(game))
        assert.are.same({}, game.slotChanges)
    end)

    it("refuses a swap made through the cursor in combat", function()
        local game = LoggedIn()
        game.inCombat = true

        ClearCursor()
        C_Container.PickupContainerItem(0, 1)
        PickupInventoryItem(13)

        assert.are.equal("T1", game.Worn(13))
        assert.are.equal("C", game.BagGUID(0, 1))
        assert.are.equal(1, game.refusedSwaps)
        assert.are.same({}, game.slotChanges)
    end)
end)

describe("the fake client during a channel", function()
    it("refuses a swap made through the cursor and moves nothing", function()
        local game = LoggedIn()
        game.channeling = true

        ClearCursor()
        C_Container.PickupContainerItem(0, 1)
        PickupInventoryItem(13)

        assert.are.equal("T1", game.Worn(13))
        assert.are.equal("C", game.BagGUID(0, 1))
        assert.are.equal(1, game.refusedSwaps)
        assert.are.same({}, game.slotChanges)
    end)
end)

describe("a cast", function()
    it("holds the put-back until the cast ends", function()
        local game = LoggedIn()
        game.Mount()
        game.casting = true

        game.Dismount()
        assert.are.equal(MOUNTED_WORN, WornLine(game))
        game.casting = false
        game.Fire("UNIT_SPELLCAST_STOP", "player")

        assert.are.equal(ORIGINAL_WORN, WornLine(game))
        assert.are.equal(0, game.castsInterrupted)
    end)
end)

describe("a channel", function()
    local CHANNEL_STOP = "UNIT_SPELLCAST_CHANNEL_STOP"
    local CAST_STOP = "UNIT_SPELLCAST_STOP"
    local PUT_BACKS = 3

    local function DismountedInChannel(options)
        local game = LoggedIn(options)
        game.Mount()
        game.CompleteSwaps()
        local changes = #game.slotChanges
        game.channeling = true
        game.Dismount()
        return game, changes
    end

    local function EndChannel(game)
        game.channeling = false
        game.Fire(CHANNEL_STOP, "player")
    end

    -- The fake runs timers at once and the channel is set before the dismount, so this tests the gate with the channel already reported, not the order of the game's events.
    it("holds the put-back until the channel ends", function()
        local game, changes = DismountedInChannel()

        assert.are.equal(MOUNTED_WORN, WornLine(game))
        assert.are.equal(changes, #game.slotChanges)
        assert.are.equal(0, game.refusedSwaps)
        assert.are.same({}, game.printed)
        EndChannel(game)

        assert.are.equal(ORIGINAL_WORN, WornLine(game))
        assert.are.equal(ORIGINAL_BAG, BagLine(game))
        SettleMountGearAgain(game)
        assert.are.equal("", RecordKinds(game))
        assert.are.equal(0, game.refusedSwaps)
        assert.are.same({}, game.printed)
    end)

    it("changes no slot on triggers inside the channel, and restores when it ends", function()
        local game, changes = DismountedInChannel()

        game.Fire(CHANNEL_STOP, "player")
        game.Fire("PLAYER_ALIVE")

        assert.are.equal(MOUNTED_WORN, WornLine(game))
        assert.are.equal(changes, #game.slotChanges)
        assert.are.equal(0, game.refusedSwaps)
        EndChannel(game)

        assert.are.equal(ORIGINAL_WORN, WornLine(game))
    end)

    -- The first case, with the channel's end as the only event, fixes the number of requests; the other orders must send no more.
    local END_EVENTS = {
        { name = CHANNEL_STOP .. " alone", events = { CHANNEL_STOP } },
        { name = CAST_STOP .. " then " .. CHANNEL_STOP, events = { CAST_STOP, CHANNEL_STOP } },
        { name = CHANNEL_STOP .. " then " .. CAST_STOP, events = { CHANNEL_STOP, CAST_STOP } },
    }

    for _, case in ipairs(END_EVENTS) do
        it("sends each put-back once when the channel ends with " .. case.name, function()
            local game = DismountedInChannel({ deferSwaps = true })
            assert.are.equal(0, #game.pendingSwaps)
            game.channeling = false

            for _, event in ipairs(case.events) do
                game.Fire(event, "player")
            end
            assert.are.equal(PUT_BACKS, #game.pendingSwaps)
            game.CompleteSwaps()

            assert.are.equal(ORIGINAL_WORN, WornLine(game))
            SettleMountGearAgain(game)
            assert.are.equal("", RecordKinds(game))
            assert.are.same({}, game.printed)
        end)
    end
end)

describe("death", function()
    for _, event in ipairs({ "PLAYER_UNGHOST", "PLAYER_ALIVE" }) do
        it("holds the put-back while dead until " .. event, function()
            local game = LoggedIn()
            game.Mount()
            game.dead = true

            game.Dismount()
            assert.are.equal(MOUNTED_WORN, WornLine(game))
            game.dead = false
            game.Fire(event)

            assert.are.equal(ORIGINAL_WORN, WornLine(game))
        end)
    end
end)

describe("a spec switch while mounted", function()
    local function SetB(items, ignored)
        return { [7] = { name = "B", items = items, ignored = ignored } }
    end

    local sets = {
        {
            name = "lists T3 for 13 and ignores 10 and 8",
            set = function() return SetB({ [13] = T3 }, { [10] = true, [8] = true }) end,
            worn = "8=B0 10=G0 13=T3 14=T2",
            most13 = 1,
        },
        {
            name = "lists the carrot for 13",
            set = function() return SetB({ [13] = C }, { [10] = true, [8] = true }) end,
            worn = "8=B0 10=G0 13=C 14=T2",
            most13 = 1,
        },
        {
            name = "lists the carrot for 14 and ignores 13, so the put-back refills 13",
            set = function() return SetB({ [14] = C }, { [13] = true, [10] = true, [8] = true }) end,
            worn = "8=B0 10=G0 13=T1 14=C",
            most13 = 2,
        },
    }

    local function MountedOnWithSet(set)
        local game = LoggedIn({ profile = ON_WITH_SET, sets = set() })
        game.Mount()
        return game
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

    for _, case in ipairs(sets) do
        it("ends as the invariant says when its cast dismounts and set B " .. case.name, function()
            local game = MountedOnWithSet(case.set)

            game.casting = true
            game.Dismount()
            game.SwitchSpec(2)
            game.casting = false
            game.slotChanges = {}
            game.Fire("UNIT_SPELLCAST_STOP", "player")

            assert.are.equal(case.worn, WornLine(game))
            assert.is_true(Changes(game, 13) <= case.most13, "slot 13 changed " .. Changes(game, 13) .. " times")
            assert.is_true(Changes(game, 10) <= 1)
            assert.is_true(Changes(game, 8) <= 1)
            assert.are.equal(0, game.castsInterrupted)
        end)

        it("ends the same when its cast does not dismount and set B " .. case.name, function()
            local game = MountedOnWithSet(case.set)

            game.casting = true
            game.SwitchSpec(2)
            game.casting = false
            game.slotChanges = {}
            game.Fire("UNIT_SPELLCAST_STOP", "player")
            game.Dismount()

            assert.are.equal(case.worn, WornLine(game))
            assert.is_true(Changes(game, 13) <= case.most13, "slot 13 changed " .. Changes(game, 13) .. " times")
            assert.is_true(Changes(game, 10) <= 1)
            assert.is_true(Changes(game, 8) <= 1)
            assert.are.equal(0, game.castsInterrupted)
        end)
    end

    it("leaves T1 in the bags while the set holds 13", function()
        local game = MountedOnWithSet(sets[1].set)

        game.SwitchSpec(2)

        assert.are.equal("T3", game.Worn(13))
        assert.are.equal("C", game.BagGUID(0, 4))
    end)

    it("prints nothing", function()
        local game = MountedOnWithSet(sets[3].set)

        game.casting = true
        game.Dismount()
        game.SwitchSpec(2)
        game.casting = false
        game.Fire("UNIT_SPELLCAST_STOP", "player")

        assert.are.same({}, game.printed)
    end)
end)

describe("a change the player makes while mounted", function()
    it("stays as the player left it, and the other slots are restored", function()
        local game = LoggedIn({ bags = { [0] = { items = { [1] = C, [2] = G930, [3] = B464, [5] = T5 } } } })
        game.Mount()

        ClearCursor()
        C_Container.PickupContainerItem(0, 5)
        PickupInventoryItem(13)
        game.Dismount()

        assert.are.equal("T5", game.Worn(13))
        assert.are.equal("G0", game.Worn(10))
        assert.are.equal("B0", game.Worn(8))
        assert.are.equal("C", game.BagGUID(0, 5))
    end)
end)

describe("persistence", function()
    local function Relaunched(options)
        options = options or {}
        return NewClient({
            worn = SAVED_MOUNTED_WORN,
            bags = SAVED_MOUNTED_BAGS,
            char = options.char or SavedRecords(),
            profile = options.profile,
            mounted = options.mounted,
            bagsLoaded = options.bagsLoaded,
        })
    end

    it("restores the items at login when unmounted", function()
        local game = Relaunched()

        game.LogIn()

        assert.are.equal(ORIGINAL_WORN, WornLine(game))
        assert.are.same({}, game.printed)
        SettleMountGearAgain(game)
        assert.are.equal("", RecordKinds(game))
    end)

    it("restores the items after a reload when unmounted", function()
        local game = Relaunched()

        game.Fire("ADDON_LOADED", "SpecSwapForever")
        game.Fire("PLAYER_ENTERING_WORLD", false, true)

        assert.are.equal(ORIGINAL_WORN, WornLine(game))
    end)

    it("changes nothing at login while mounted, and restores at the dismount", function()
        local game = Relaunched({ mounted = true })

        game.LogIn()
        assert.are.equal(MOUNTED_WORN, WornLine(game))
        assert.are.same({}, game.slotChanges)
        game.Dismount()

        assert.are.equal(ORIGINAL_WORN, WornLine(game))
    end)

    it("restores at the end of combat when it logs in during combat", function()
        local game = Relaunched()
        game.inCombat = true

        game.LogIn()
        assert.are.equal(MOUNTED_WORN, WornLine(game))
        assert.are.equal(0, game.refusedSwaps)
        game.inCombat = false
        game.Fire("PLAYER_REGEN_ENABLED")

        assert.are.equal(ORIGINAL_WORN, WornLine(game))
    end)

    it("changes nothing for a character with no records that shares the profile", function()
        local first = LoggedIn()
        first.Mount()
        local sharedProfile = first.db.profile
        Wow.Unload()

        local second = NewClient({ worn = SAVED_MOUNTED_WORN, bags = SAVED_MOUNTED_BAGS, char = {}, profile = sharedProfile })
        second.LogIn()
        SettleMountGearAgain(second)
        second.Mount()
        second.Dismount()

        assert.are.equal("8=B464 10=G930 13=C 14=T2", WornLine(second))
        assert.are.equal("T1", second.BagGUID(0, 1))
    end)
end)

describe("bags at login", function()
    it("waits for the bags before it decides an item is gone", function()
        local game = NewClient({
            worn = SAVED_MOUNTED_WORN,
            bags = SAVED_MOUNTED_BAGS,
            char = SavedRecords(),
            bagsLoaded = false,
        })

        game.LogIn()
        assert.are.same({}, game.printed)
        assert.are.equal(MOUNTED_WORN, WornLine(game))
        assert.are.same({}, game.slotChanges)
        game.LoadBags()

        assert.are.equal(ORIGINAL_WORN, WornLine(game))
        assert.are.same({}, game.printed)
    end)
end)

describe("the put-back line", function()
    it("is printed once for an item that left the bags, and the mount gear stays", function()
        local game = LoggedIn({ profile = { carrotSlot = "first" } })
        game.Mount()
        game.Fire("BAG_UPDATE_DELAYED")
        game.bags[0].items[1] = nil

        game.Dismount()
        for _, event in ipairs({ "PLAYER_ALIVE", "PLAYER_CONTROL_GAINED", "ITEM_UNLOCKED", "BAG_UPDATE_DELAYED",
            "PLAYER_REGEN_ENABLED" }) do
            game.Fire(event)
        end

        assert.are.same({ PREFIX .. T1.link .. " could not be put back on." }, game.printed)
        assert.are.equal("C", game.Worn(13))
        assert.are.equal("", RecordKinds(game))
    end)
end)

describe("/ssf status", function()
    local rows = {
        { profile = {}, text = "Mount: nothing to swap" },
        { profile = { carrotSlot = "first" }, text = "Mount: Carrot on a Stick: First trinket slot" },
        {
            profile = { carrotSlot = "second", ridingGear = true },
            text = "Mount: Carrot on a Stick: Second trinket slot; Wear riding gloves and boots: on",
        },
        { profile = { ridingGear = true }, text = "Mount: Wear riding gloves and boots: on" },
    }

    for _, row in ipairs(rows) do
        it("prints '" .. row.text .. "' right before the Zone Trinkets line", function()
            local game = LoggedIn({ profile = row.profile })

            SlashCmdList.SPECSWAPFOREVER("status")

            local printed = game.printed
            assert.are.equal(PREFIX .. row.text, printed[#printed - 2])
            assert.is_truthy(printed[#printed - 1]:find("Zone Trinkets", 1, true))
            assert.is_truthy(printed[#printed]:find("Action Bars", 1, true))
        end)
    end
end)

describe("requests in flight", function()
    local function MountedInFlight()
        local game = LoggedIn({ deferSwaps = true })
        game.Mount()
        return game
    end

    it("changes nothing on a dismount while the put-on is pending, then sends the put-back", function()
        local game = MountedInFlight()
        assert.are.equal(3, #game.pendingSwaps)

        game.Dismount()
        assert.are.equal(3, #game.pendingSwaps)
        assert.are.equal(ORIGINAL_WORN, WornLine(game))

        game.CompleteSwaps()
        assert.are.equal(MOUNTED_WORN, WornLine(game))
        assert.are.equal(3, #game.pendingSwaps)

        game.CompleteSwaps()
        assert.are.equal(ORIGINAL_WORN, WornLine(game))
        assert.are.equal(ORIGINAL_BAG, BagLine(game))
        assert.are.equal(0, #game.pendingSwaps)
        SettleMountGearAgain(game)
        assert.are.equal("", RecordKinds(game))
        assert.are.same({}, game.printed)
    end)

    it("does not loop on a refused put-back, and sends it again after the next cast", function()
        local game = MountedInFlight()
        game.Dismount()
        game.CompleteSwaps()
        assert.are.equal(3, #game.pendingSwaps)

        game.CompleteSwaps(true)
        assert.are.equal(0, #game.pendingSwaps)
        assert.are.equal(MOUNTED_WORN, WornLine(game))

        game.Fire("UNIT_SPELLCAST_STOP", "player")
        assert.are.equal(3, #game.pendingSwaps)

        game.CompleteSwaps()
        assert.are.equal(ORIGINAL_WORN, WornLine(game))
    end)

    it("keeps the record of a pending put-on when a spec switch applies its set", function()
        local game = LoggedIn({
            profile = ON_WITH_SET,
            sets = { [7] = { name = "B", items = { [13] = T3 }, ignored = { [10] = true, [8] = true } } },
            deferSwaps = true,
        })
        game.Mount()

        game.SwitchSpec(2)
        game.Dismount()
        game.CompleteSwaps()
        game.CompleteSwaps()

        assert.are.equal(ORIGINAL_WORN, WornLine(game))
    end)

    it("leaves 13 with T1 and no record after a refused put-on and the next trigger", function()
        local game = MountedInFlight()

        game.CompleteSwaps(true)
        SettleMountGearAgain(game)

        assert.are.equal(ORIGINAL_WORN, WornLine(game))
        assert.are.equal("", RecordKinds(game))
        assert.are.equal(0, #game.pendingSwaps)
    end)
end)

describe("a taxi flight", function()
    local function MountedOn()
        local game = LoggedIn()
        game.Mount()
        return game
    end

    it("puts the items back when it starts while mounted", function()
        local game = MountedOn()

        game.TakeTaxi()

        assert.are.equal(ORIGINAL_WORN, WornLine(game))
    end)

    it("puts the items back on a dismount followed by a flight", function()
        local game = MountedOn()

        game.Dismount()
        game.TakeTaxi()

        assert.are.equal(ORIGINAL_WORN, WornLine(game))
    end)

    it("puts nothing on for a mount during the flight or after landing, and puts gear on at a later mount", function()
        local game = MountedOn()
        game.TakeTaxi()

        game.Mount()
        assert.are.equal(ORIGINAL_WORN, WornLine(game))
        game.Land()
        assert.are.equal(ORIGINAL_WORN, WornLine(game))
        game.Mount()

        assert.are.equal(MOUNTED_WORN, WornLine(game))
    end)
end)

describe("the invariant", function()
    local ITEMS_OF_SET_B = {
        { name = "T3 for 13", items = { [13] = T3 }, ignored = { [10] = true, [8] = true } },
        { name = "the carrot for 13", items = { [13] = C }, ignored = { [10] = true, [8] = true } },
        { name = "the carrot for 14", items = { [14] = C }, ignored = { [13] = true, [10] = true, [8] = true } },
    }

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
        if at.mount and at.dismount and not Before(at, "mount", "dismount") then
            return false
        end
        if at.combatStart and at.combatEnd and not Before(at, "combatStart", "combatEnd") then
            return false
        end
        if at.switchBegin and at.switchEnd and not Before(at, "switchBegin", "switchEnd") then
            return false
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
        local events = { "mount", "combatStart", "combatEnd" }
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

    local function Play(game, order, variant)
        local steps = {
            mount = function() game.Mount() end,
            dismount = function() game.Dismount() end,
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
        for _, event in ipairs(order) do
            steps[event]()
        end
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

    local function Run(profile, case, order, variant)
        local game = LoggedIn({
            profile = profile,
            sets = { [7] = { name = "B", items = case.items, ignored = case.ignored } },
        })
        game.Fire("BAG_UPDATE_DELAYED")
        Play(game, order, variant)
        return game
    end

    for _, case in ipairs(ITEMS_OF_SET_B) do
        for _, variant in ipairs({ "none", "staying", "dismounting" }) do
            it(("wears what it would with the section off, for every order, set B listing %s, switch: %s")
                :format(case.name, variant), function()
                local orders = OrdersOf(variant)
                assert.is_true(#orders > 0)
                local broken = {}
                for _, order in ipairs(orders) do
                    local on = Run(ON_WITH_SET, case, order, variant)
                    local off = Run(OFF_WITH_SET, case, order, variant)
                    local label = table.concat(order, " > ")
                    if WornLine(on) ~= WornLine(off) then
                        broken[#broken + 1] = ("%s: on %s, off %s"):format(label, WornLine(on), WornLine(off))
                    elseif on.refusedSwaps ~= 0 or on.castsInterrupted ~= 0 then
                        broken[#broken + 1] = ("%s: %d refused, %d interrupted"):format(
                            label, on.refusedSwaps, on.castsInterrupted)
                    elseif #on.printed ~= 0 then
                        broken[#broken + 1] = label .. ": printed " .. on.printed[1]
                    end
                end
                assert.are.same({}, broken)
            end)
        end
    end
end)
