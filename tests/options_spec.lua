local Wow = dofile("tests/wow.lua")

local function LoggedIn(profile)
    local game = Wow.Load({
        sets = { [3] = { name = "resto" }, [5] = { name = "Feral" }, [7] = { name = "PvP" } },
        layouts = { "Heal", "Cat" },
        profile = profile or {},
        global = { settingsVersion = 2 },
    })
    game.LogIn()
    return game
end

after_each(function()
    Wow.Unload()
end)

describe("the options page", function()
    it("groups the settings by spec", function()
        local game = LoggedIn()
        local rows = {}
        for _, element in ipairs(game.optionsPage) do
            table.insert(rows, element.name)
        end

        assert.are.same({
            "Primary Spec",
            "Equipment set", "Edit Mode layout", "Cooldown Manager", "Personal Resource Display",
            "Secondary Spec",
            "Equipment set", "Edit Mode layout", "Cooldown Manager", "Personal Resource Display",
            "Active spec",
        }, rows)
    end)

    it("lists equipment sets alphabetically after Don't change", function()
        local game = LoggedIn()

        assert.are.same({ "Don't change", "Feral", "PvP", "resto" },
            game.OptionLabels(game.Setting("primary", "equipmentSet")))
    end)

    it("lists layouts in Edit Mode order", function()
        local game = LoggedIn()

        assert.are.same({ "Don't change", "Modern", "Classic", "Gamepad", "Heal", "Cat" },
            game.OptionLabels(game.Setting("secondary", "layout")))
    end)

    it("keeps a deleted set in the list and marks it", function()
        local game = LoggedIn({ equipmentSet = { primary = "Old" } })

        local labels = game.OptionLabels(game.Setting("primary", "equipmentSet"))

        assert.are.equal("Old (not found)", labels[#labels])
        assert.are.equal("Old", game.Setting("primary", "equipmentSet"):GetValue())
    end)

    it("shows Don't change for a spec with nothing chosen", function()
        local game = LoggedIn()

        assert.are.equal("", game.Setting("primary", "cooldownManager"):GetValue())
        assert.are.equal("", game.Setting("primary", "cooldownManager").default)
    end)

    it("forgets the value when Don't change is chosen", function()
        local game = LoggedIn({ cooldownManager = { primary = "shown" } })

        game.Setting("primary", "cooldownManager"):SetValue("")

        assert.are.same({}, game.db.profile.cooldownManager)
    end)

    it("applies a change to the active spec at once, except gear", function()
        local game = LoggedIn()

        game.Setting("primary", "layout"):SetValue("Heal")
        game.Setting("primary", "resourceDisplay"):SetValue("shown")
        game.Setting("primary", "equipmentSet"):SetValue("Feral")

        assert.are.equal(game.LayoutIndex("Heal"), game.activeLayout)
        assert.are.equal("1", game.cvars.nameplateShowSelf)
        assert.are.same({}, game.usedSets)
    end)

    it("equips the active spec's set with Apply Now", function()
        local game = LoggedIn({ equipmentSet = { primary = "Feral" } })

        game.optionsPage[#game.optionsPage].onClick()

        assert.are.same({ 5 }, game.usedSets)
    end)

    it("puts Profiles under its own category, which /ssf opens", function()
        local game = LoggedIn()

        SlashCmdList.SPECSWAPFOREVER("")

        assert.are.equal("SpecSwap: Forever", game.category.name)
        assert.are.same({ name = "Profiles", parent = game.category.GetID() }, game.subcategory)
        assert.are.equal(game.category.GetID(), game.openedCategory)
    end)
end)
