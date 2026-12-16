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

local function Reloaded(options)
    local game = NewClient(options)
    game.Fire("ADDON_LOADED", "SpecSwapForever")
    game.Fire("PLAYER_ENTERING_WORLD", false, true)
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

local NO_SECONDARY = "you don't have a Secondary Spec."
local IN_COMBAT = "can't switch spec in combat."
local PRIMARY_ACTIVE = "Primary Spec is already active."
local SECONDARY_ACTIVE = "Secondary Spec is already active."

local function Ssf(input)
    SlashCmdList.SPECSWAPFOREVER(input)
end

local function LeftClick(game)
    game.Launcher().OnClick({}, "LeftButton")
end

local function AssertRefused(game, text)
    assert.are.equal(1, #game.printed)
    assert.is_true(game.Printed(text), "expected a line containing: " .. text)
    assert.are.same({}, game.requestedGroups)
end

local function Copy(list)
    local copy = {}
    for key, value in pairs(list) do
        copy[key] = value
    end
    return copy
end

describe("/ssf swap", function()
    it("requests the Secondary Spec from the Primary Spec", function()
        local game = LoggedIn()

        Ssf("swap")

        assert.are.same({ 2 }, game.requestedGroups)
        assert.are.same({}, game.printed)
    end)

    it("requests the Primary Spec from the Secondary Spec", function()
        local game = LoggedIn({ group = 2 })

        Ssf("swap")

        assert.are.same({ 1 }, game.requestedGroups)
        assert.are.same({}, game.printed)
    end)
end)

describe("a request for the other spec by name", function()
    local ACCEPTED = {
        { input = "secondary", group = 1, requested = 2 },
        { input = "2", group = 1, requested = 2 },
        { input = "primary", group = 2, requested = 1 },
        { input = "1", group = 2, requested = 1 },
    }
    for _, case in ipairs(ACCEPTED) do
        it(("/ssf %s requests group %d from group %d"):format(case.input, case.requested, case.group),
            function()
                local game = LoggedIn({ group = case.group })

                Ssf(case.input)

                assert.are.same({ case.requested }, game.requestedGroups)
                assert.are.same({}, game.printed)
            end)
    end
end)

describe("a request for the spec that is already active", function()
    local REFUSED = {
        { input = "primary", group = 1, text = PRIMARY_ACTIVE },
        { input = "1", group = 1, text = PRIMARY_ACTIVE },
        { input = "secondary", group = 2, text = SECONDARY_ACTIVE },
        { input = "2", group = 2, text = SECONDARY_ACTIVE },
    }
    for _, case in ipairs(REFUSED) do
        it(("/ssf %s is refused in group %d"):format(case.input, case.group), function()
            local game = LoggedIn({ group = case.group })

            Ssf(case.input)

            AssertRefused(game, case.text)
        end)
    end
end)

describe("a request without a Secondary Spec", function()
    local LOCKED = { "swap", "secondary", "2" }
    for _, input in ipairs(LOCKED) do
        it(("/ssf %s says there is no Secondary Spec"):format(input), function()
            local game = LoggedIn({ numSpecGroups = 1 })

            Ssf(input)

            AssertRefused(game, NO_SECONDARY)
        end)
    end

    it("a launcher left-click says there is no Secondary Spec", function()
        local game = LoggedIn({ numSpecGroups = 1 })

        LeftClick(game)

        AssertRefused(game, NO_SECONDARY)
    end)

    for _, input in ipairs({ "primary", "1" }) do
        it(("/ssf %s says Primary Spec is active, not that there is no Secondary Spec"):format(input),
            function()
                local game = LoggedIn({ numSpecGroups = 1 })

                Ssf(input)

                AssertRefused(game, PRIMARY_ACTIVE)
            end)
    end
end)

describe("a request in combat", function()
    local function InCombat(options)
        local game = LoggedIn(options)
        game.inCombat = true
        return game
    end

    for _, input in ipairs({ "swap", "secondary", "2" }) do
        it(("/ssf %s is refused from the Primary Spec"):format(input), function()
            local game = InCombat()

            Ssf(input)

            AssertRefused(game, IN_COMBAT)
        end)
    end

    for _, input in ipairs({ "primary", "1" }) do
        it(("/ssf %s is refused from the Secondary Spec"):format(input), function()
            local game = InCombat({ group = 2 })

            Ssf(input)

            AssertRefused(game, IN_COMBAT)
        end)

        it(("/ssf %s says Primary Spec is active, not that you are in combat"):format(input),
            function()
                local game = InCombat()

                Ssf(input)

                AssertRefused(game, PRIMARY_ACTIVE)
            end)
    end

    it("a launcher left-click is refused", function()
        local game = InCombat()

        LeftClick(game)

        AssertRefused(game, IN_COMBAT)
    end)

    it("is not queued for the end of combat", function()
        local game = InCombat()
        Ssf("swap")

        game.inCombat = false
        game.Fire("PLAYER_REGEN_ENABLED")

        assert.are.same({}, game.requestedGroups)
    end)
end)

describe("the launcher", function()
    local function Click(game, buttonName)
        return game.Launcher().OnClick({}, buttonName)
    end

    local SWITCHING_BUTTONS = {
        { name = "LeftButton", button = "LeftButton" },
        { name = "MiddleButton", button = "MiddleButton" },
        { name = "Button4", button = "Button4" },
        { name = "nil-button", button = nil },
    }
    for _, case in ipairs(SWITCHING_BUTTONS) do
        it(("switches to the Secondary Spec on a %s click and prints nothing"):format(case.name), function()
            local game = LoggedIn()

            local result = Click(game, case.button)

            assert.is_nil(result)
            assert.are.same({ 2 }, game.requestedGroups)
            assert.are.same({}, game.printed)
        end)
    end

    it("switches to the Primary Spec on a left-click from the Secondary Spec", function()
        local game = LoggedIn({ group = 2 })

        Click(game, "LeftButton")

        assert.are.same({ 1 }, game.requestedGroups)
        assert.are.same({}, game.printed)
    end)

    it("opens the options on a right-click and does not switch", function()
        local game = LoggedIn()
        assert.is_nil(game.openedCategory)

        local result = Click(game, "RightButton")

        assert.is_nil(result)
        assert.are.equal(game.category.GetID(), game.openedCategory)
        assert.are.same({}, game.requestedGroups)
        assert.are.same({}, game.printed)
    end)

    local TOOLTIPS = {
        { group = 1, active = "Primary Spec", other = "Secondary Spec" },
        { group = 2, active = "Secondary Spec", other = "Primary Spec" },
    }
    for _, case in ipairs(TOOLTIPS) do
        it(("shows the tooltip lines in group %d"):format(case.group), function()
            local game = LoggedIn({ group = case.group })
            local tooltip = game.NewTooltip()

            game.Launcher().OnTooltipShow(tooltip)

            assert.are.same({
                "SpecSwap: Forever",
                "Active spec: " .. case.active,
                "Left-click: switch to " .. case.other,
                "Right-click: open options",
            }, tooltip.lines)
        end)
    end
end)

describe("after a switch request", function()
    local REQUESTS = {
        { via = "/ssf swap", request = function() Ssf("swap") end },
        { via = "a launcher left-click", request = function(game) LeftClick(game) end },
    }
    for _, case in ipairs(REQUESTS) do
        it("applies the new spec through the talent group event, after " .. case.via, function()
            local game = LoggedIn()
            local usedSets = Copy(game.usedSets)
            local activatedLayouts = Copy(game.activatedLayouts)
            local cvars = Copy(game.cvars)
            local catLayout = game.LayoutIndex("Cat")
            assert.are_not.equal(catLayout, game.activeLayout)

            case.request(game)

            assert.are.same({ 2 }, game.requestedGroups)
            assert.are.same(usedSets, game.usedSets)
            assert.are.same(activatedLayouts, game.activatedLayouts)
            assert.are.same(cvars, game.cvars)

            game.casting = true
            game.SwitchSpec(2)
            game.casting = false
            assert.are.same({}, game.usedSets)
            game.Fire("UNIT_SPELLCAST_STOP", "player")

            assert.are.same({ 5 }, game.usedSets)
            assert.are.equal(catLayout, game.activeLayout)
            assert.are.same({}, game.printed)
        end)
    end
end)

describe("the AutoPushSpellToActionBar CVar", function()
    local CVAR = "AutoPushSpellToActionBar"
    local CHECKED = { blockAutoPush = true }
    local ENTRIES = { { how = "logging in", enter = LoggedIn }, { how = "reloading", enter = Reloaded } }

    local function Start(checked, marked, cvar)
        return {
            profile = checked and CHECKED or {},
            char = { autoPushTurnedOff = marked },
            cvars = { [CVAR] = cvar },
        }
    end

    describe("while the checkbox is checked", function()
        for _, entry in ipairs(ENTRIES) do
            for _, marked in ipairs({ false, true }) do
                it(("sets 0 and marks the character when %s on a %s character"):format(entry.how,
                    marked and "marked" or "new"), function()
                    local game = entry.enter(Start(true, marked, "1"))

                    assert.are.equal("0", game.cvars[CVAR])
                    assert.is_true(game.db.char.autoPushTurnedOff)
                end)
            end
        end

        it("prints nothing when logging in", function()
            local game = LoggedIn(Start(true, false, "1"))

            assert.are.same({}, game.printed)
        end)

        it("waits for the CVars to load before writing", function()
            local options = Start(true, false, "1")
            options.cvarsLoaded = false
            local game = LoggedIn(options)

            assert.are.equal("1", game.cvars[CVAR])
            assert.is_false(game.db.char.autoPushTurnedOff)

            game.LoadCVars()

            assert.are.equal("0", game.cvars[CVAR])
            assert.is_true(game.db.char.autoPushTurnedOff)
        end)
    end)

    describe("while the checkbox is cleared", function()
        for _, entry in ipairs(ENTRIES) do
            it(("restores 1 and clears the mark of a marked character when %s"):format(entry.how), function()
                local game = entry.enter(Start(false, true, "0"))

                assert.are.equal("1", game.cvars[CVAR])
                assert.is_false(game.db.char.autoPushTurnedOff)
            end)

            for _, cvar in ipairs({ "0", "1" }) do
                it(("leaves %s alone on a character that is not marked when %s"):format(cvar, entry.how),
                    function()
                        local game = entry.enter(Start(false, false, cvar))

                        assert.are.equal(cvar, game.cvars[CVAR])
                        assert.is_false(game.db.char.autoPushTurnedOff)
                    end)
            end
        end
    end)

    describe("after a profile event", function()
        local PROFILES = { On = { blockAutoPush = true }, Off = {} }

        local function Options(checked, marked, cvar)
            local options = Start(checked, marked, cvar)
            options.profiles = PROFILES
            return options
        end

        it("sets 0 and marks the character after SetProfile to a checked profile", function()
            local game = LoggedIn(Options(false, false, "1"))
            assert.are.equal("1", game.cvars[CVAR])

            game.SetProfile("On")

            assert.are.equal("0", game.cvars[CVAR])
            assert.is_true(game.db.char.autoPushTurnedOff)
        end)

        it("sets 0 and marks the character after CopyProfile from a checked profile", function()
            local game = LoggedIn(Options(false, false, "1"))
            assert.are.equal("1", game.cvars[CVAR])

            game.CopyProfile("On")

            assert.are.equal("0", game.cvars[CVAR])
            assert.is_true(game.db.char.autoPushTurnedOff)
        end)

        it("restores 1 and clears the mark after SetProfile to a cleared profile", function()
            local game = LoggedIn(Options(true, false, "1"))
            assert.are.equal("0", game.cvars[CVAR])
            assert.is_true(game.db.char.autoPushTurnedOff)

            game.SetProfile("Off")

            assert.are.equal("1", game.cvars[CVAR])
            assert.is_false(game.db.char.autoPushTurnedOff)
        end)

        it("restores 1 and clears the mark after ResetProfile of a checked profile", function()
            local game = LoggedIn(Options(true, false, "1"))
            assert.are.equal("0", game.cvars[CVAR])
            assert.is_true(game.db.char.autoPushTurnedOff)

            game.ResetProfile()

            assert.are.equal("1", game.cvars[CVAR])
            assert.is_false(game.db.char.autoPushTurnedOff)
        end)

        it("leaves a 0 set by console alone after SetProfile to a cleared profile", function()
            local game = LoggedIn(Options(false, false, "0"))

            game.SetProfile("Off")

            assert.are.equal("0", game.cvars[CVAR])
            assert.is_false(game.db.char.autoPushTurnedOff)
        end)
    end)
end)

describe("/ssf status on the Action Bars line", function()
    local CVAR = "AutoPushSpellToActionBar"
    local PREFIX = "|cff33ff99SpecSwap:|r "
    local OFF_TEXT = PREFIX .. "Action Bars: the game does not add spells to your action bars."
    local ON_TEXT = PREFIX .. "Action Bars: the game adds spells to your action bars."
    local UNKNOWN_TEXT = PREFIX .. "Action Bars: unknown setting AutoPushSpellToActionBar."

    local function ActionBarsLines(game)
        local lines = {}
        for _, message in ipairs(game.printed) do
            if message:find("Action Bars:", 1, true) then
                table.insert(lines, message)
            end
        end
        return lines
    end

    local function AssertLastLine(game, text)
        assert.are.same({ text }, ActionBarsLines(game))
        assert.are.equal(text, game.printed[#game.printed])
    end

    it("says the game does not add spells while the CVar is 0", function()
        local game = LoggedIn({ profile = {}, cvars = { [CVAR] = "0" } })

        SlashCmdList.SPECSWAPFOREVER("status")

        AssertLastLine(game, OFF_TEXT)
    end)

    it("says the game adds spells while the CVar is 1", function()
        local game = LoggedIn()

        SlashCmdList.SPECSWAPFOREVER("status")

        AssertLastLine(game, ON_TEXT)
    end)

    it("names the unknown setting when the CVar does not exist", function()
        local game = LoggedIn()
        game.cvars[CVAR] = nil

        SlashCmdList.SPECSWAPFOREVER("status")

        AssertLastLine(game, UNKNOWN_TEXT)
    end)

    it("follows the CVar when the checkbox is cleared and the CVar is 0", function()
        local game = LoggedIn({ profile = {}, char = { autoPushTurnedOff = false }, cvars = { [CVAR] = "0" } })
        assert.is_false(game.db.profile.blockAutoPush)

        SlashCmdList.SPECSWAPFOREVER("status")

        AssertLastLine(game, OFF_TEXT)
    end)

    it("follows the CVar when the checkbox is checked and the CVar became 1", function()
        local game = LoggedIn({ profile = { blockAutoPush = true } })
        assert.are.equal("0", game.cvars[CVAR])
        game.cvars[CVAR] = "1"

        SlashCmdList.SPECSWAPFOREVER("status")

        AssertLastLine(game, ON_TEXT)
    end)
end)

describe("the source of Core.lua", function()
    local function MatchesWithOwner(source, pattern)
        local owner, found = nil, {}
        for line in (source .. "\n"):gmatch("(.-)\n") do
            if line:find("^%S") and not line:find("^end") and not line:find("^%-%-") and not line:find("^[})]") then
                owner = line:match("^local function ([%w_]+)") or line:match("^function ([%w_.]+)")
                    or line:match("^(frame):SetScript") or line
            end
            for _ in line:gmatch(pattern) do
                table.insert(found, { owner = owner, line = line })
            end
        end
        return found
    end

    local function Owners(matches)
        local owners = {}
        for _, match in ipairs(matches) do
            table.insert(owners, match.owner)
        end
        return owners
    end

    local function ReadCore()
        local file = assert(io.open("Core.lua", "r"))
        local source = file:read("*a")
        file:close()
        return source
    end

    it("names ApplyAutoPush only at its definition and at the places that may call it", function()
        local matches = MatchesWithOwner(ReadCore(), "%f[%w_]ApplyAutoPush%f[^%w_]")

        assert.are.same({ "ApplyAutoPush", "ns.SetAutoPushBlocked", "OnProfileChanged", "frame" }, Owners(matches))
        assert.is_truthy(matches[4].line:find("EventUtil.ContinueOnVariablesLoaded(ApplyAutoPush)", 1, true))
    end)

    it("calls C_CVar.SetCVar only inside SetCVarIfChanged", function()
        local matches = MatchesWithOwner(ReadCore(), "C_CVar%.SetCVar%f[^%w_]")

        assert.are.same({ "SetCVarIfChanged" }, Owners(matches))
    end)

    local function Callers(name)
        local callers = {}
        for _, owner in ipairs(Owners(MatchesWithOwner(ReadCore(), "%f[%w_]" .. name .. "%f[^%w_]"))) do
            local isOwnDefinition = owner == name
            if not isOwnDefinition then
                callers[#callers + 1] = owner
            end
        end
        return callers
    end

    local function OnlyIn(allowed, callers)
        assert.is_true(#callers > 0)
        for _, caller in ipairs(callers) do
            assert.is_truthy(allowed[caller], "called from " .. tostring(caller))
        end
    end

    for _, name in ipairs({ "PickupInventoryItem", "C_Container%.PickupContainerItem", "PutItemInBackpack",
        "PutItemInBag" }) do
        it("calls " .. name:gsub("%%", "") .. " only inside Equip and TakeOff", function()
            OnlyIn({ Equip = true, TakeOff = true }, Callers(name))
        end)
    end

    it("calls Equip and TakeOff only inside PutOn and PutBack", function()
        OnlyIn({ PutOn = true, PutBack = true }, Callers("Equip"))
        OnlyIn({ PutBack = true }, Callers("TakeOff"))
    end)

    it("calls PutOn and PutBack only inside SettleGear", function()
        OnlyIn({ SettleGear = true }, Callers("PutOn"))
        OnlyIn({ SettleGear = true }, Callers("PutBack"))
    end)

    it("registers UNIT_SPELLCAST_CHANNEL_STOP for the player only", function()
        local call = 'RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player")'

        assert.is_truthy(ReadCore():find(call, 1, true), call .. " is missing from Core.lua")
    end)

    it("V-20 registers the three zone events", function()
        local source = ReadCore()

        for _, event in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA" }) do
            local call = 'frame:RegisterEvent("' .. event .. '")'
            assert.is_truthy(source:find(call, 1, true), call .. " is missing from Core.lua")
        end
    end)

    it("V-20 reads no zone name from the game", function()
        local source = ReadCore()

        for _, name in ipairs({ "GetZoneText", "GetRealZoneText", "GetMinimapZoneText" }) do
            assert.is_nil(source:find(name, 1, true), name .. " appears in Core.lua")
        end
    end)

    it("V-20 holds no place name to compare a text with", function()
        local source = ReadCore()

        for _, name in ipairs({ "Plaguelands", "Stratholme", "Scholomance", "Ironforge", "Undercity", "Tirisfal",
            "Hyjal", "Barrow Deeps", "Verdant Labyrinth", "Undergrove" }) do
            assert.is_nil(source:find(name, 1, true), name .. " appears in Core.lua")
        end
    end)

    it("V-20 keeps zoneRecords and zoneHolds in the character table", function()
        for _, name in ipairs({ "zoneRecords", "zoneHolds" }) do
            local matches = MatchesWithOwner(ReadCore(), "%f[%w_]" .. name .. "%f[^%w_]")
            assert.is_true(#matches > 0)
            for _, match in ipairs(matches) do
                local inCharTable = match.line:find("ns.db.char." .. name, 1, true)
                local isDefault = match.line:find("^%s+" .. name .. " = {},$")
                assert.is_truthy(inCharTable or isDefault, match.line)
            end
        end
    end)

    it("never writes an equipment set or calls C_Item.EquipItemByName", function()
        local source = ReadCore()

        for _, name in ipairs({ "SaveEquipmentSet", "ModifyEquipmentSet", "CreateEquipmentSet",
            "DeleteEquipmentSet", "IgnoreSlotForSave", "UnignoreSlotForSave", "ClearIgnoredSlotsForSave",
            "AssignSpecToEquipmentSet", "UnassignEquipmentSetSpec", "EquipItemByName" }) do
            assert.is_nil(source:find(name, 1, true), name .. " appears in Core.lua")
        end
    end)
end)
