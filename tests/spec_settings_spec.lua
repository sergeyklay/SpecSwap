local Wow = dofile("tests/wow.lua")

local SETS = {
    [3] = { name = "Resto" },
    [5] = { name = "Feral" },
}

local PROFILE = {
    equipmentSet = { primary = "Resto", secondary = "Feral" },
    layout = { primary = "Heal", secondary = "Cat" },
}

local CURRENT_FORMAT = { settingsVersion = 2 }

local function NewClient(options)
    options = options or {}
    return Wow.Load({
        sets = options.sets or {
            [3] = { name = SETS[3].name },
            [5] = { name = SETS[5].name },
        },
        layouts = { "Cat", "Heal" },
        profile = options.profile or PROFILE,
        profiles = options.profiles,
        global = options.global or CURRENT_FORMAT,
        char = options.char,
        cvars = options.cvars,
        cvarsLoaded = options.cvarsLoaded,
        group = options.group,
        numSpecGroups = options.numSpecGroups,
    })
end

local function LoggedIn(options)
    local game = NewClient(options)
    game.LogIn()
    return game
end
after_each(function()
    Wow.Unload()
end)

describe("a spec change", function()
    it("equips the set of the new spec", function()
        local game = LoggedIn()

        game.SwitchSpec(2)

        assert.are.same({ 5 }, game.usedSets)
    end)

    it("does not equip a set that is already worn", function()
        local game = LoggedIn()
        game.sets[5].equipped = true

        game.SwitchSpec(2)

        assert.are.same({}, game.usedSets)
    end)

    it("equips when the spec switch cast ends, not during it", function()
        local game = LoggedIn()
        game.casting = true

        game.SwitchSpec(2)
        assert.are.same({}, game.usedSets)
        game.casting = false
        game.Fire("UNIT_SPELLCAST_STOP", "player")

        assert.are.same({ 5 }, game.usedSets)
        assert.are.same({}, game.printed)
    end)

    it("does not equip when an unrelated cast ends", function()
        local game = LoggedIn()

        game.Fire("UNIT_SPELLCAST_STOP", "player")

        assert.are.same({}, game.usedSets)
    end)

    it("does not try to equip a set with locked items and says why", function()
        local game = LoggedIn()
        game.sets[5].locked = true

        game.SwitchSpec(2)

        assert.are.same({}, game.usedSets)
        assert.is_true(game.Printed([["Feral": You can't do that right now.]]))
    end)

    it("says so when the game refuses the set", function()
        local game = LoggedIn()
        game.useEquipmentSetResult = false

        game.SwitchSpec(2)

        assert.is_true(game.Printed([["Feral" could not be equipped.]]))
    end)

    it("says so when the swap does not complete", function()
        local game = LoggedIn()

        game.SwitchSpec(2)
        game.Fire("EQUIPMENT_SWAP_FINISHED", false, 5)

        assert.is_true(game.Printed([["Feral" could not be equipped completely.]]))
    end)

    it("stays quiet when the swap completes", function()
        local game = LoggedIn()

        game.SwitchSpec(2)
        game.Fire("EQUIPMENT_SWAP_FINISHED", true, 5)

        assert.are.same({}, game.printed)
    end)

    it("ignores a swap it did not ask for", function()
        local game = LoggedIn()

        game.Fire("EQUIPMENT_SWAP_FINISHED", false, 3)

        assert.are.same({}, game.printed)
    end)

    it("reports missing items once, not again as an incomplete swap", function()
        local game = LoggedIn()
        game.sets[5].lost = 2

        game.SwitchSpec(2)
        game.Fire("EQUIPMENT_SWAP_FINISHED", false, 5)

        assert.are.same({ 5 }, game.usedSets)
        assert.is_true(game.Printed([["Feral": 2 item(s) not in your bags.]]))
        assert.is_false(game.Printed("could not be equipped completely"))
    end)

    it("waits for the end of combat", function()
        local game = LoggedIn()
        game.inCombat = true

        game.SwitchSpec(2)
        assert.are.same({}, game.usedSets)
        game.inCombat = false
        game.Fire("PLAYER_REGEN_ENABLED")

        assert.are.same({ 5 }, game.usedSets)
    end)
end)

describe("logging in", function()
    it("does not equip gear when the game reports a talent group change during login", function()
        local game = Wow.Load({ sets = { [5] = { name = "Feral" } }, profile = PROFILE, global = CURRENT_FORMAT, group = 2 })

        game.Fire("ADDON_LOADED", "SpecSwapForever")
        game.Fire("ACTIVE_TALENT_GROUP_CHANGED", 2, 1)
        game.Fire("PLAYER_ENTERING_WORLD", true, false)

        assert.are.same({}, game.usedSets)
    end)

    it("does not equip gear when a reported change keeps the same group", function()
        local game = LoggedIn({ group = 2 })

        game.Fire("ACTIVE_TALENT_GROUP_CHANGED", 2, 1)

        assert.are.same({}, game.usedSets)
    end)

    it("ignores an invalid talent group and still follows the next real change", function()
        local game = LoggedIn()

        game.group = 0
        game.Fire("ACTIVE_TALENT_GROUP_CHANGED", 0, 1)
        game.SwitchSpec(2)

        assert.are.same({ 5 }, game.usedSets)
    end)

    it("does not equip gear after a UI reload", function()
        local game = Wow.Load({ sets = { [5] = { name = "Feral" } }, profile = PROFILE, global = CURRENT_FORMAT, group = 2 })

        game.Fire("ADDON_LOADED", "SpecSwapForever")
        game.Fire("PLAYER_ENTERING_WORLD", false, true)
        game.Fire("ACTIVE_TALENT_GROUP_CHANGED", 2, 1)

        assert.are.same({}, game.usedSets)
    end)
end)

describe("renaming", function()
    it("keeps a renamed equipment set assigned to its spec", function()
        local game = LoggedIn()

        game.sets[3].name = "Heal Gear"
        game.Fire("EQUIPMENT_SETS_CHANGED")

        assert.are.equal("Heal Gear", game.db.profile.equipmentSet.primary)
    end)

    it("does not take a new set that reuses a deleted set's ID for a rename", function()
        local game = LoggedIn()

        game.sets[5] = nil
        game.Fire("EQUIPMENT_SETS_CHANGED")
        game.sets[5] = { name = "PvP" }
        game.Fire("EQUIPMENT_SETS_CHANGED")

        assert.are.equal("Feral", game.db.profile.equipmentSet.secondary)
    end)

    it("does not let another character sharing the profile overwrite the name", function()
        local game = LoggedIn({
            sets = { [1] = { name = "Resto" }, [2] = { name = "Feral" } },
            profile = {
                equipmentSet = { primary = "Heal Gear", secondary = "Feral" },
                layout = PROFILE.layout,
            },
            char = { knownSets = { primary = { id = 1, name = "Resto" } } },
        })

        game.Fire("EQUIPMENT_SETS_CHANGED")

        assert.are.equal("Heal Gear", game.db.profile.equipmentSet.primary)
    end)

    it("keeps a renamed Edit Mode layout assigned to its spec", function()
        local game = LoggedIn()
        local index = game.LayoutIndex("Heal")

        EditModeManagerFrame:ShowRenameLayoutDialog(index, game.layouts[index])
        EditModeManagerFrame:RenameLayout(index, "Healing")

        assert.are.equal("Healing", game.db.profile.layout.primary)
    end)

    it("changes nothing when the game rejects the new layout name", function()
        local game = LoggedIn()
        local index = game.LayoutIndex("Cat")

        EditModeManagerFrame:ShowRenameLayoutDialog(index, game.layouts[index])
        EditModeManagerFrame:RenameLayout(index, "")

        assert.are.equal("Cat", game.db.profile.layout.secondary)
    end)
end)

describe("Edit Mode", function()
    it("switches the layout when Edit Mode closes after a spec change", function()
        local game = LoggedIn()
        game.editModeActive = true

        game.SwitchSpec(2)
        assert.are.equal(game.LayoutIndex("Heal"), game.activeLayout)
        game.editModeActive = false
        game.TriggerRegistry("EditMode.Exit")

        assert.are.equal(game.LayoutIndex("Cat"), game.activeLayout)
    end)

    it("leaves the layout alone when Edit Mode closes with nothing waiting", function()
        local game = LoggedIn()
        game.activatedLayouts = {}

        game.TriggerRegistry("EditMode.Exit")

        assert.are.same({}, game.activatedLayouts)
    end)

    it("does not switch to the layout the client already shows", function()
        local game = LoggedIn()
        game.activatedLayouts = {}

        game.Fire("PLAYER_ENTERING_WORLD", false, true)

        assert.are.same({}, game.activatedLayouts)
    end)
end)

describe("settings saved by 1.2.1 and earlier", function()
    local OLD = { global = {} }

    local function LoadedWith(profile, profiles)
        OLD.profile = profile
        OLD.profiles = profiles
        return LoggedIn(OLD)
    end

    it("keep the values of a feature that was turned on", function()
        local game = LoadedWith({ equipmentSet = { enabled = true, primary = "Resto", secondary = "Feral" } })

        game.SwitchSpec(2)

        assert.are.same({ primary = "Resto", secondary = "Feral" }, game.db.profile.equipmentSet)
        assert.are.same({ 5 }, game.usedSets)
    end)

    it("drop the values of a feature that was turned off", function()
        local game = LoadedWith({ equipmentSet = { primary = "Resto", secondary = "Feral" } })

        game.SwitchSpec(2)

        assert.are.same({}, game.db.profile.equipmentSet)
        assert.are.same({}, game.usedSets)
    end)

    it("are carried over in every profile, not only the active one", function()
        local game = LoadedWith({}, {
            Healer = { layout = { enabled = true, primary = "Heal" } },
            Tank = { layout = { primary = "Heal" } },
        })

        assert.are.same({ primary = "Heal" }, game.db.profiles.Healer.layout)
        assert.are.same({}, game.db.profiles.Tank.layout)
    end)

    it("are carried over only once", function()
        local game = LoadedWith({ equipmentSet = { enabled = true, primary = "Resto" } })
        local saved = game.db

        Wow.Unload()
        game = LoggedIn({ profile = saved.profiles.Default, global = saved.global })

        assert.are.same({ primary = "Resto" }, game.db.profile.equipmentSet)
    end)
end)

describe("/ssf status", function()
    it("marks a set that no longer exists as not found", function()
        local game = LoggedIn()
        game.sets[3] = nil

        SlashCmdList.SPECSWAPFOREVER("status")

        assert.is_true(game.Printed("Equipment set: Resto (not found)"))
        assert.is_true(game.Printed("Equipment set: Feral;"))
    end)
end)
