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
