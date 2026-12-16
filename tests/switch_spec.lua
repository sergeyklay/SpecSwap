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
