local Wow = dofile("tests/wow.lua")

local function LoggedIn(profile, profiles, extra)
    local game = Wow.Load({
        profiles = profiles,
        cvars = extra and extra.cvars,
        class = extra and extra.class,
        faction = extra and extra.faction,
        sets = { [3] = { name = "resto" }, [5] = { name = "Feral" }, [7] = { name = "PvP" } },
        layouts = { "Heal", "Cat" },
        profile = profile or {},
        global = { settingsVersion = 2 },
    })
    game.LogIn()
    return game
end

local function AutoPushCheckbox(game)
    return game.settings.SpecSwapForever_blockAutoPush
end

local function Reload(game)
    Wow.Unload()
    return LoggedIn(game.db.profile)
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
            "Interface",
            "Show minimap button", "Show in AddOns menu",
            "Action Bars", "Don't add spells to action bars",
            "Mount", "Wear riding gloves and boots", "Carrot on a Stick",
            "Zone Trinkets", "Argent Dawn trinket",
            "Primary Spec",
            "Equipment set", "Edit Mode layout", "Cooldown Manager", "Personal Resource Display",
            "Royal Seal of Eldre'Thalas", "Cleansed Vilebranch Icon",
            "Secondary Spec",
            "Equipment set", "Edit Mode layout", "Cooldown Manager", "Personal Resource Display",
            "Royal Seal of Eldre'Thalas", "Cleansed Vilebranch Icon",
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

    it("lists About, then Profiles, under the settings, which /ssf opens", function()
        local game = LoggedIn()

        SlashCmdList.SPECSWAPFOREVER("")

        assert.are.equal("SpecSwap: Forever", game.category.name)
        local subcategories = {}
        for _, subcategory in ipairs(game.subcategories) do
            assert.are.equal(game.category.GetID(), subcategory.parent)
            table.insert(subcategories, subcategory.name)
        end
        assert.are.same({ "About", "Profiles" }, subcategories)
        assert.are.equal(game.category.GetID(), game.openedCategory)
    end)
end)

describe("the About page", function()
    local STEPS = {
        "Getting started",
        "1. Save an equipment set for each spec in the Equipment Manager.",
        "2. Optional: save a second layout in Edit Mode.",
        "3. Optional: keep Carrot on a Stick, riding gloves and boots, and your zone trinkets in your bags.",
        "4. On the SpecSwap: Forever page, pick a set and a layout for each spec, and your mount gear.",
        "Then just change spec. Left-click the minimap button or type /ssf swap.",
    }

    local function SpecLines(lines)
        local rest = {}
        for index = #STEPS + 1, #lines do
            table.insert(rest, lines[index])
        end
        return rest
    end

    it("shows the steps, then what each spec changes, with the active spec marked", function()
        local game = LoggedIn({
            equipmentSet = { primary = "resto", secondary = "Feral" },
            layout = { secondary = "Cat" },
            cooldownManager = { secondary = "shown" },
        })
        game.SwitchSpec(2)

        local lines = game.ShowAbout()

        assert.are.same(STEPS, { unpack(lines, 1, #STEPS) })
        assert.are.same({
            "Primary Spec",
            "Equipment set: resto",
            "Secondary Spec (active)",
            "Equipment set: Feral",
            "Edit Mode layout: Cat",
            "Cooldown Manager: shown",
        }, SpecLines(lines))
    end)

    it("says when a spec changes nothing", function()
        local game = LoggedIn({ equipmentSet = { secondary = "Feral" } })

        local lines = game.ShowAbout()

        assert.are.same({
            "Primary Spec (active)",
            "Nothing to swap.",
            "Secondary Spec",
            "Equipment set: Feral",
        }, SpecLines(lines))
    end)

    it("marks a set that no longer exists as not found", function()
        local game = LoggedIn({ equipmentSet = { primary = "resto" } })
        game.sets[3] = nil

        local lines = game.ShowAbout()

        assert.are.equal("Equipment set: <red>resto (not found)</red>", SpecLines(lines)[2])
    end)

    it("shows a changed setting the next time it opens, with no stale lines", function()
        local game = LoggedIn({ equipmentSet = { primary = "resto" }, layout = { primary = "Heal" } })
        game.ShowAbout()

        game.Setting("primary", "layout").SetValue(nil, "")
        game.Setting("primary", "equipmentSet").SetValue(nil, "")
        local lines = game.ShowAbout()

        assert.are.same({ "Primary Spec (active)", "Nothing to swap.", "Secondary Spec", "Nothing to swap." },
            SpecLines(lines))
    end)

    it("keeps the credit line at the bottom, with the site in the link color", function()
        local game = LoggedIn()
        local _, page = game.ShowAbout()

        local credit
        for _, text in ipairs(page.fontStrings) do
            if text.text and text.text:find("Darq Side of the Moon", 1, true) then
                credit = text
            end
        end
        assert.are.equal(
            "Made with |A:delves-scenario-heart-icon:0:0|a for Darq Side of the Moon (<link>www.darqside.org</link>)",
            credit.text)
        assert.are.equal("BOTTOMLEFT", credit.points[1].point)
        assert.is_nil(credit.points[1].relative)
    end)
end)

describe("the launcher", function()
    local TITLE = "SpecSwap: Forever"
    local OFF = { hide = true, showInCompartment = false }
    local PROFILES = { Off = { minimap = OFF }, On = {} }

    local function Button(game)
        local button = game.MinimapButton()
        assert.is_not_nil(button, "no launcher was registered")
        return button
    end

    local function MinimapCheckbox(game)
        return game.settings.SpecSwapForever_minimapButton
    end

    local function MenuCheckbox(game)
        return game.settings.SpecSwapForever_addOnsMenu
    end

    local function LoggedInOff(profiles)
        local game = LoggedIn({ minimap = OFF }, profiles)
        assert.are.same(OFF, game.db.profile.minimap, "the saved Off table was replaced at login")
        return game
    end

    describe("with nothing saved", function()
        it("shows the minimap button", function()
            local game = LoggedIn()

            assert.is_true(Button(game).shown)
        end)

        it("lists the AddOns menu entry once", function()
            local game = LoggedIn()

            assert.are.equal(1, #game.compartmentEntries)
            assert.are.equal(Button(game).compartmentData, game.compartmentEntries[1])
            assert.are.equal(TITLE, game.compartmentEntries[1].text)
        end)

        it("registers one launcher with the TOC icon", function()
            local game = LoggedIn()
            local icon = C_AddOns.GetAddOnMetadata("SpecSwapForever", "IconTexture")
            local entry = game.compartmentEntries[1]
            assert.is_not_nil(entry, "no AddOns menu entry")

            assert.is_not_nil(icon)
            assert.are.equal("launcher", game.Launcher().type)
            assert.are.equal(icon, game.Launcher().icon)
            assert.are.equal(icon, entry.icon)
            assert.is_function(game.Launcher().OnClick)
            assert.is_function(game.Launcher().OnTooltipShow)
        end)

        it("registers the launcher with the profile's minimap table", function()
            local game = LoggedIn()

            assert.are.equal(game.db.profile.minimap, Button(game).db)
        end)

        local CHECKBOXES = {
            { name = "Show minimap button", checkbox = MinimapCheckbox },
            { name = "Show in AddOns menu", checkbox = MenuCheckbox },
        }
        for _, case in ipairs(CHECKBOXES) do
            it(("checks %s and defaults it to checked"):format(case.name), function()
                local game = LoggedIn()

                assert.is_true(case.checkbox(game):GetValue())
                assert.is_true(case.checkbox(game).default)
            end)
        end
    end)

    local TOC_FIELDS = { "AddonCompartmentFunc", "AddonCompartmentFuncOnEnter", "AddonCompartmentFuncOnLeave" }
    for _, field in ipairs(TOC_FIELDS) do
        it(("leaves %s out of the TOC"):format(field), function()
            LoggedIn()

            assert.is_nil(C_AddOns.GetAddOnMetadata("SpecSwapForever", field))
        end)
    end

    describe("with both options saved off", function()
        it("hides the minimap button", function()
            local game = LoggedInOff()

            assert.is_false(Button(game).shown)
        end)

        it("lists no AddOns menu entry", function()
            local game = LoggedInOff()

            assert.is_nil(Button(game).compartmentData)
            assert.are.same({}, game.compartmentEntries)
        end)

        it("clears the minimap checkbox", function()
            local game = LoggedInOff()

            assert.is_false(MinimapCheckbox(game):GetValue())
        end)

        it("clears the AddOns menu checkbox", function()
            local game = LoggedInOff()

            assert.is_false(MenuCheckbox(game):GetValue())
        end)
    end)

    describe("with only hide saved", function()
        it("hides the button and still lists the entry", function()
            local game = LoggedIn({ minimap = { hide = true } })
            assert.is_true(game.db.profile.minimap.hide)

            assert.is_false(Button(game).shown)
            assert.is_not_nil(Button(game).compartmentData)
            assert.is_true(MenuCheckbox(game):GetValue())
        end)
    end)

    describe("with only showInCompartment saved off", function()
        it("shows the button and lists no entry", function()
            local game = LoggedIn({ minimap = { showInCompartment = false } })
            assert.is_false(game.db.profile.minimap.showInCompartment)

            assert.is_true(Button(game).shown)
            assert.is_nil(Button(game).compartmentData)
            assert.is_true(MinimapCheckbox(game):GetValue())
        end)
    end)

    describe("the minimap checkbox", function()
        it("hides the button at once and stores hide", function()
            local game = LoggedIn()

            MinimapCheckbox(game):SetValue(false)

            assert.is_true(game.db.profile.minimap.hide)
            assert.is_false(Button(game).shown)
            assert.is_false(MinimapCheckbox(game):GetValue())
        end)

        it("leaves the AddOns menu entry listed when it hides the button", function()
            local game = LoggedIn()

            MinimapCheckbox(game):SetValue(false)

            assert.are.equal(1, #game.compartmentEntries)
            assert.is_true(game.db.profile.minimap.showInCompartment)
        end)

        it("shows the button at once and stores hide as false", function()
            local game = LoggedIn({ minimap = { hide = true } })

            MinimapCheckbox(game):SetValue(true)

            assert.is_false(game.db.profile.minimap.hide)
            assert.is_true(Button(game).shown)
            assert.is_true(MinimapCheckbox(game):GetValue())
        end)

        it("leaves the AddOns menu entry removed when it shows the button", function()
            local game = LoggedInOff()

            MinimapCheckbox(game):SetValue(true)

            assert.are.same({}, game.compartmentEntries)
            assert.is_false(game.db.profile.minimap.showInCompartment)
        end)

        it("keeps the button hidden after a reload", function()
            local game = LoggedIn()
            MinimapCheckbox(game):SetValue(false)

            local reloaded = Reload(game)

            assert.is_false(Button(reloaded).shown)
            assert.is_false(MinimapCheckbox(reloaded):GetValue())
        end)
    end)

    describe("the AddOns menu checkbox", function()
        it("removes the entry at once and stores false, not nil", function()
            local game = LoggedIn()

            MenuCheckbox(game):SetValue(false)

            assert.is_nil(Button(game).compartmentData)
            assert.are.same({}, game.compartmentEntries)
            assert.is_false(game.db.profile.minimap.showInCompartment)
            assert.is_false(MenuCheckbox(game):GetValue())
        end)

        it("leaves the minimap button shown when it removes the entry", function()
            local game = LoggedIn()

            MenuCheckbox(game):SetValue(false)

            assert.is_true(Button(game).shown)
            assert.is_false(game.db.profile.minimap.hide)
        end)

        it("keeps the entry removed after a reload", function()
            local game = LoggedIn()
            MenuCheckbox(game):SetValue(false)

            local reloaded = Reload(game)

            assert.are.same({}, reloaded.compartmentEntries)
            assert.is_false(MenuCheckbox(reloaded):GetValue())
        end)

        it("adds the entry at once and stores true", function()
            local game = LoggedInOff()

            MenuCheckbox(game):SetValue(true)

            assert.are.equal(1, #game.compartmentEntries)
            assert.are.equal(Button(game).compartmentData, game.compartmentEntries[1])
            assert.is_true(game.db.profile.minimap.showInCompartment)
            assert.is_true(MenuCheckbox(game):GetValue())
        end)

        it("leaves the minimap button hidden when it adds the entry", function()
            local game = LoggedInOff()

            MenuCheckbox(game):SetValue(true)

            assert.is_false(Button(game).shown)
            assert.is_true(game.db.profile.minimap.hide)
        end)

        it("lists the entry once when the box is cleared and checked again", function()
            local game = LoggedIn()

            MenuCheckbox(game):SetValue(false)
            MenuCheckbox(game):SetValue(true)

            assert.are.equal(1, #game.compartmentEntries)
            assert.is_true(game.db.profile.minimap.showInCompartment)
        end)
    end)

    describe("a profile change", function()
        local TO_OFF = {
            { change = "SetProfile Off", run = function(game) game.SetProfile("Off") end },
            { change = "CopyProfile Off", run = function(game) game.CopyProfile("Off") end },
        }
        for _, case in ipairs(TO_OFF) do
            it(("hides the button and removes the entry after %s from the default"):format(case.change),
                function()
                    local game = LoggedIn(nil, PROFILES)

                    case.run(game)

                    assert.is_false(Button(game).shown)
                    assert.is_nil(Button(game).compartmentData)
                    assert.are.same({}, game.compartmentEntries)
                    assert.is_false(game.db.profile.minimap.showInCompartment)
                    assert.are.equal(game.db.profile.minimap, Button(game).db)
                end)
        end

        local TO_ON = {
            { change = "SetProfile On", run = function(game) game.SetProfile("On") end },
            { change = "CopyProfile On", run = function(game) game.CopyProfile("On") end },
            { change = "ResetProfile", run = function(game) game.ResetProfile() end },
        }
        for _, case in ipairs(TO_ON) do
            it(("shows the button and lists the entry once after %s from Off"):format(case.change),
                function()
                    local game = LoggedInOff(PROFILES)

                    case.run(game)

                    assert.is_true(Button(game).shown)
                    assert.are.equal(1, #game.compartmentEntries)
                    assert.are.equal(Button(game).compartmentData, game.compartmentEntries[1])
                    assert.is_true(game.db.profile.minimap.showInCompartment)
                    assert.are.equal(game.db.profile.minimap, Button(game).db)
                end)
        end

        it("lists the entry once after ResetProfile from the default", function()
            local game = LoggedIn()

            game.ResetProfile()

            assert.are.equal(1, #game.compartmentEntries)
            assert.is_true(Button(game).shown)
        end)

        it("points the button at the replaced table after ResetProfile from the default", function()
            local game = LoggedIn()
            local before = game.db.profile.minimap

            game.ResetProfile()

            assert.are_not.equal(before, game.db.profile.minimap)
            assert.are.equal(game.db.profile.minimap, Button(game).db)
        end)

        it("leaves the table of the profile it left as it was after SetProfile from the default", function()
            local game = LoggedIn(nil, PROFILES)

            game.SetProfile("Off")

            assert.are.same({ hide = false, showInCompartment = true }, game.db.profiles.Default.minimap)
        end)

        it("leaves the table of the profile it left as it was after SetProfile from Off", function()
            local game = LoggedInOff(PROFILES)

            game.SetProfile("On")

            assert.are.same(OFF, game.db.profiles.Default.minimap)
        end)

        it("applies the new profile's settings for the active spec after SetProfile", function()
            local game = LoggedIn(nil, { Cat = { layout = { primary = "Cat" } } })

            game.SetProfile("Cat")

            assert.are.equal(game.LayoutIndex("Cat"), game.activeLayout)
        end)

        it("applies the new profile's settings for the active spec after CopyProfile", function()
            local game = LoggedIn(nil, { Cat = { layout = { primary = "Cat" } } })

            game.CopyProfile("Cat")

            assert.are.equal(game.LayoutIndex("Cat"), game.activeLayout)
        end)
    end)

    local ROWS = {
        { index = 2, name = "Show minimap button", checkbox = MinimapCheckbox,
          tooltip = "Toggles showing the minimap button.\n\nHidingBar overrides this unless Auto show/hide is on for this button in HidingBar." },
        { index = 3, name = "Show in AddOns menu", checkbox = MenuCheckbox,
          tooltip = "Toggles showing SpecSwap: Forever in the AddOns menu." },
        { index = 5, name = "Don't add spells to action bars", checkbox = AutoPushCheckbox,
          tooltip = "Stops the game from putting spells on your action bars when you change spec or learn a new spell. Your bars and macros stay as you set them up." },
    }
    for _, case in ipairs(ROWS) do
        it(("puts %s as row %d of the page, with its tooltip"):format(case.name, case.index), function()
            local game = LoggedIn()

            local row = game.optionsPage[case.index]

            assert.are.equal("checkbox", row.kind)
            assert.are.equal(case.name, row.name)
            assert.are.equal(case.checkbox(game), row.setting)
            assert.are.equal(case.tooltip, row.setting.tooltip)
        end)
    end

    it("puts the Action Bars header as row 4, above a checkbox that is cleared", function()
        local game = LoggedIn()

        assert.are.equal("header", game.optionsPage[4].kind)
        assert.are.equal("Action Bars", game.optionsPage[4].name)
        assert.is_false(AutoPushCheckbox(game):GetValue())
    end)
end)

describe("the Don't add spells to action bars checkbox", function()
    local CVAR_OFF = { cvars = { AutoPushSpellToActionBar = "0" } }

    describe("when checked", function()
        it("sets the CVar to 0, marks the character, and stores the choice", function()
            local game = LoggedIn()

            AutoPushCheckbox(game):SetValue(true)

            assert.are.equal("0", game.cvars.AutoPushSpellToActionBar)
            assert.is_true(game.db.char.autoPushTurnedOff)
            assert.is_true(game.db.profile.blockAutoPush)
            assert.is_true(AutoPushCheckbox(game):GetValue())
            assert.are.same({}, game.printed)
        end)

        it("leaves a CVar the player already set to 0 and marks the character", function()
            local game = LoggedIn(nil, nil, CVAR_OFF)

            AutoPushCheckbox(game):SetValue(true)

            assert.are.equal("0", game.cvars.AutoPushSpellToActionBar)
            assert.is_true(game.db.char.autoPushTurnedOff)
        end)
    end)

    describe("when cleared again", function()
        it("sets the CVar back to 1 and clears the mark", function()
            local game = LoggedIn()
            AutoPushCheckbox(game):SetValue(true)
            assert.are.equal("0", game.cvars.AutoPushSpellToActionBar)

            AutoPushCheckbox(game):SetValue(false)

            assert.are.equal("1", game.cvars.AutoPushSpellToActionBar)
            assert.is_false(game.db.char.autoPushTurnedOff)
            assert.is_false(AutoPushCheckbox(game):GetValue())
        end)

        it("turns a 0 the player set before checking into 1", function()
            local game = LoggedIn(nil, nil, CVAR_OFF)
            AutoPushCheckbox(game):SetValue(true)
            assert.is_true(game.db.char.autoPushTurnedOff)

            AutoPushCheckbox(game):SetValue(false)

            assert.are.equal("1", game.cvars.AutoPushSpellToActionBar)
            assert.is_false(game.db.char.autoPushTurnedOff)
        end)
    end)

    describe("with Defaults", function()
        it("is cleared by default", function()
            local game = LoggedIn()

            assert.is_false(AutoPushCheckbox(game).default)
        end)

        it("applies the cleared rule when a checked box is set to its default", function()
            local game = LoggedIn()
            local setting = AutoPushCheckbox(game)
            setting:SetValue(true)
            assert.are.equal("0", game.cvars.AutoPushSpellToActionBar)

            setting:SetValue(setting.default)

            assert.are.equal("1", game.cvars.AutoPushSpellToActionBar)
            assert.is_false(game.db.char.autoPushTurnedOff)
            assert.is_false(setting:GetValue())
        end)
    end)
end)

describe("the Mount section", function()
    local CARROT_TOOLTIP = "Automatically put on Carrot on a Stick from your bags while you ride, in place of the trinket in this slot. Your trinket goes back on when you dismount, unless a zone trinket takes this slot. In combat, the swap waits until the fight is over."
    local RIDING_TOOLTIP = "Automatically put on gloves with Riding Skill and boots with Mithril Spurs from your bags while you ride. Your own gloves and boots go back on when you dismount. In combat, the swap waits until the fight is over."

    local function CarrotDropdown(game)
        return game.settings.SpecSwapForever_carrotSlot
    end

    local function RidingCheckbox(game)
        return game.settings.SpecSwapForever_ridingGear
    end

    local function ClientWithPendingPutBack()
        local carrot = Wow.Item({ guid = "C", id = 11122, name = "Carrot on a Stick", equipLoc = "INVTYPE_TRINKET" })
        local trinket = Wow.Item({ guid = "T1", id = 1001, name = "Trinket", equipLoc = "INVTYPE_TRINKET" })
        local game = Wow.Load({
            worn = { [13] = carrot },
            bags = { [0] = { items = { [1] = trinket } } },
            char = { mountRecords = { carrot = { slot = 13, placed = "C", removed = "T1", link = trinket.link } } },
            profile = { carrotSlot = "first" },
            global = { settingsVersion = 2 },
        })
        game.Fire("ADDON_LOADED", "SpecSwapForever")
        return game
    end

    it("lists the carrot dropdown options in order", function()
        local game = LoggedIn()

        assert.are.same({ "Don't use", "First trinket slot", "Second trinket slot" },
            game.OptionLabels(CarrotDropdown(game)))
    end)

    it("names the controls and defaults them to Don't use and unchecked", function()
        local game = LoggedIn()

        assert.are.equal("Carrot on a Stick", CarrotDropdown(game).name)
        assert.are.equal("", CarrotDropdown(game).default)
        assert.are.equal("", CarrotDropdown(game):GetValue())
        assert.are.equal("Wear riding gloves and boots", RidingCheckbox(game).name)
        assert.is_false(RidingCheckbox(game).default)
        assert.is_false(RidingCheckbox(game):GetValue())
    end)

    it("shows the tooltips", function()
        local game = LoggedIn()

        assert.are.equal(CARROT_TOOLTIP, CarrotDropdown(game).tooltip)
        assert.are.equal(RIDING_TOOLTIP, RidingCheckbox(game).tooltip)
    end)

    it("stores the dropdown choice in the profile and forgets it for Don't use", function()
        local game = LoggedIn()

        CarrotDropdown(game):SetValue("second")
        assert.are.equal("second", game.db.profile.carrotSlot)
        assert.are.equal("second", CarrotDropdown(game):GetValue())
        CarrotDropdown(game):SetValue("")

        assert.is_nil(game.db.profile.carrotSlot)
    end)

    it("stores the checkbox in the profile", function()
        local game = LoggedIn()

        RidingCheckbox(game):SetValue(true)

        assert.is_true(game.db.profile.ridingGear)
        assert.is_true(RidingCheckbox(game):GetValue())
    end)

    it("changes no gear when the dropdown changes", function()
        local game = ClientWithPendingPutBack()

        CarrotDropdown(game):SetValue("second")

        assert.are.equal("C", game.Worn(13))
        assert.are.same({}, game.slotChanges)
    end)

    it("changes no gear when the checkbox changes", function()
        local game = ClientWithPendingPutBack()

        RidingCheckbox(game):SetValue(true)

        assert.are.equal("C", game.Worn(13))
        assert.are.same({}, game.slotChanges)
    end)
end)

describe("V-15 the Zone Trinkets section", function()
    local DAWN_TOOLTIP = "Automatically put on Seal of the Dawn, Rune of the Dawn or the Argent Dawn Commission from your bags in the Plaguelands, Stratholme and Scholomance, in place of the trinket in this slot. Your trinket goes back on when you leave, unless another zone trinket takes this slot. In combat, the swap waits until the fight is over."

    local function DawnDropdown(game)
        return game.settings.SpecSwapForever_dawnSlot
    end

    it("names the Argent Dawn row and defaults it to Don't use", function()
        local game = LoggedIn()

        assert.are.equal("Argent Dawn trinket", DawnDropdown(game).name)
        assert.are.equal("", DawnDropdown(game).default)
        assert.are.equal("", DawnDropdown(game):GetValue())
    end)

    it("lists the options in order", function()
        local game = LoggedIn()

        assert.are.same({ "Don't use", "First trinket slot", "Second trinket slot" },
            game.OptionLabels(DawnDropdown(game)))
    end)

    it("shows the tooltip", function()
        local game = LoggedIn()

        assert.are.equal(DAWN_TOOLTIP, DawnDropdown(game).tooltip)
    end)

    it("stores the choice in the profile and forgets it for Don't use", function()
        local game = LoggedIn()

        DawnDropdown(game):SetValue("second")
        assert.are.equal("second", game.db.profile.dawnSlot)
        assert.are.equal("second", DawnDropdown(game):GetValue())
        DawnDropdown(game):SetValue("")

        assert.is_nil(game.db.profile.dawnSlot)
    end)
end)

describe("V-15 the seal and forest rows", function()
    local function SealTooltip(place)
        return "Automatically put on your Royal Seal of Eldre'Thalas from your bags " .. place
            .. ", where its bonus works, in place of the trinket in this slot. Your trinket goes back on when you leave, unless another zone trinket takes this slot. In combat, the swap waits until the fight is over."
    end

    local function ForestTooltip(name)
        return "Automatically put on " .. name
            .. " from your bags in forests and grasslands, such as Hyjal Summit, where its bonus is tripled, in place of the trinket in this slot. Your trinket goes back on when you leave, unless another zone trinket takes this slot. In combat, the swap waits until the fight is over."
    end

    it("shows a Druid the Zone Trinkets rows and the two new rows of each spec", function()
        local game = LoggedIn(nil, nil, { class = "DRUID" })

        assert.are.same({
            "Interface",
            "Show minimap button", "Show in AddOns menu",
            "Action Bars", "Don't add spells to action bars",
            "Mount", "Wear riding gloves and boots", "Carrot on a Stick",
            "Zone Trinkets", "Argent Dawn trinket",
            "Primary Spec",
            "Equipment set", "Edit Mode layout", "Cooldown Manager", "Personal Resource Display",
            "Royal Seal of Eldre'Thalas", "Cleansed Vilebranch Icon",
            "Secondary Spec",
            "Equipment set", "Edit Mode layout", "Cooldown Manager", "Personal Resource Display",
            "Royal Seal of Eldre'Thalas", "Cleansed Vilebranch Icon",
            "Active spec",
        }, game.ShownRows())
    end)

    it("hides the seal row from a class whose seal has no place bonus", function()
        local game = LoggedIn(nil, nil, { class = "WARRIOR" })

        for _, name in ipairs(game.ShownRows()) do
            assert.are_not.equal("Royal Seal of Eldre'Thalas", name)
        end
        assert.is_nil(game.Setting("primary", "sealSlot").tooltip)
    end)

    it("labels the forest row with the item of the faction", function()
        local horde = LoggedIn(nil, nil, { faction = "Horde" })

        assert.are.equal("Jewel of the Guard Captain", horde.Setting("primary", "forestSlot").name)
        assert.are.equal(ForestTooltip("Jewel of the Guard Captain"), horde.Setting("primary", "forestSlot").tooltip)
        Wow.Unload()
        local alliance = LoggedIn(nil, nil, { faction = "Alliance" })

        assert.are.equal("Cleansed Vilebranch Icon", alliance.Setting("secondary", "forestSlot").name)
        assert.are.equal(ForestTooltip("Cleansed Vilebranch Icon"), alliance.Setting("secondary", "forestSlot").tooltip)
    end)

    for class, place in pairs({
        PRIEST = "in caves and underground, such as Onyxia's Lair, The Barrow Deeps and Blackrock Depths",
        PALADIN = "in haunted places, such as Stratholme, Scholomance and Dire Maul",
        DRUID = "in forests and grasslands, such as Hyjal Summit and most of the outdoors",
    }) do
        it("gives the " .. class .. " seal row its own place in the tooltip", function()
            local game = LoggedIn(nil, nil, { class = class })

            assert.are.equal(SealTooltip(place), game.Setting("primary", "sealSlot").tooltip)
        end)
    end

    it("stores each choice per spec and forgets it for Don't use", function()
        local game = LoggedIn(nil, nil, { class = "PRIEST" })

        game.Setting("primary", "sealSlot"):SetValue("second")
        game.Setting("secondary", "forestSlot"):SetValue("first")

        assert.are.same({ primary = "second" }, game.db.profile.sealSlot)
        assert.are.same({ secondary = "first" }, game.db.profile.forestSlot)
        game.Setting("primary", "sealSlot"):SetValue("")
        assert.are.same({}, game.db.profile.sealSlot)
        assert.are.equal("", game.Setting("primary", "sealSlot"):GetValue())
        assert.are.equal("first", game.Setting("secondary", "forestSlot"):GetValue())
    end)

    it("lists the options in order", function()
        local game = LoggedIn()

        assert.are.same({ "Don't use", "First trinket slot", "Second trinket slot" },
            game.OptionLabels(game.Setting("primary", "forestSlot")))
    end)
end)
