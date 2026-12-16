-- The settings page uses Blizzard's own controls so it matches the game's
-- pages and shows up in search.

local addonName, ns = ...

local TITLE = "SpecSwap: Forever"

local DONT_CHANGE = ""

local CARROT_TOOLTIP = "Automatically put on Carrot on a Stick from your bags while you ride, in place of the trinket in this slot. Your trinket goes back on when you dismount, unless a zone trinket takes this slot. In combat, the swap waits until the fight is over."
local RIDING_TOOLTIP = "Automatically put on gloves with Riding Skill and boots with Mithril Spurs from your bags while you ride. Your own gloves and boots go back on when you dismount. In combat, the swap waits until the fight is over."
local DAWN_TOOLTIP = "Automatically put on Seal of the Dawn, Rune of the Dawn or the Argent Dawn Commission from your bags in the Plaguelands, Stratholme and Scholomance, in place of the trinket in this slot. Your trinket goes back on when you leave, unless another zone trinket takes this slot. In combat, the swap waits until the fight is over."

local SEAL_PLACES = {
    [18469] = "in caves and underground, such as Onyxia's Lair, The Barrow Deeps and Blackrock Depths",
    [18472] = "in haunted places, such as Stratholme, Scholomance and Dire Maul",
    [18470] = "in forests and grasslands, such as Hyjal Summit and most of the outdoors",
}
-- No tooltip for a class whose seal carries no place bonus: the row is hidden for it.
local SEAL_TOOLTIP = ns.PLACE_SEAL_ID and ("Automatically put on your Royal Seal of Eldre'Thalas from your bags %s, where its bonus works, in place of the trinket in this slot. Your trinket goes back on when you leave, unless another zone trinket takes this slot. In combat, the swap waits until the fight is over."):format(SEAL_PLACES[ns.PLACE_SEAL_ID])
local FOREST_TOOLTIP = ("Automatically put on %s from your bags in forests and grasslands, such as Hyjal Summit, where its bonus is tripled, in place of the trinket in this slot. Your trinket goes back on when you leave, unless another zone trinket takes this slot. In combat, the swap waits until the fight is over."):format(ns.FOREST_TRINKET_NAME)

local SPECS = {
    { key = "primary", name = "Primary Spec" },
    { key = "secondary", name = "Secondary Spec" },
}

local function VisibilityOptions(container)
    container:Add("shown", "Show")
    container:Add("hidden", "Hide")
end

local function NameOptions(listNames)
    return function(container, current)
        local found = false
        for _, name in ipairs(listNames()) do
            container:Add(name, name)
            found = found or name == current
        end
        -- Keep a deleted set or layout visible so the dropdown does not go blank.
        if current and not found then
            container:Add(current, current .. " (not found)")
        end
    end
end

local FEATURES = {
    {
        key = "equipmentSet",
        name = "Equipment set",
        tooltip = "Equipped when you switch to this spec. Never equipped at login.",
        addOptions = NameOptions(ns.GetEquipmentSetNames),
    },
    {
        key = "layout",
        name = "Edit Mode layout",
        tooltip = "Activated when you switch to this spec and at login.",
        addOptions = NameOptions(ns.GetLayoutNames),
    },
    {
        key = "cooldownManager",
        name = "Cooldown Manager",
        tooltip = "Shown or hidden when you switch to this spec and at login.",
        addOptions = VisibilityOptions,
    },
    {
        key = "resourceDisplay",
        name = "Personal Resource Display",
        tooltip = "Shown or hidden when you switch to this spec and at login.",
        addOptions = VisibilityOptions,
    },
}

local function AddDropdown(category, spec, feature)
    local function GetValue()
        return ns.db.profile[feature.key][spec.key] or DONT_CHANGE
    end

    local function SetValue(value)
        ns.db.profile[feature.key][spec.key] = value ~= DONT_CHANGE and value or nil
        ns.ApplyCurrent()
    end

    local function GetOptions()
        local container = Settings.CreateControlTextContainer()
        container:Add(DONT_CHANGE, "Don't change")
        feature.addOptions(container, ns.db.profile[feature.key][spec.key])
        return container:GetData()
    end

    local variable = ("%s_%s_%s"):format(addonName, spec.key, feature.key)
    local setting = Settings.RegisterProxySetting(category, variable, Settings.VarType.String,
        feature.name, DONT_CHANGE, GetValue, SetValue)
    Settings.CreateDropdown(category, setting, GetOptions, feature.tooltip)
end

local function AddCheckbox(category, key, name, tooltip, default, GetValue, SetValue)
    local setting = Settings.RegisterProxySetting(category, addonName .. "_" .. key,
        Settings.VarType.Boolean, name, default, GetValue, SetValue)
    Settings.CreateCheckbox(category, setting, tooltip)
end

-- The setter stores the choice and changes no gear: the next trigger uses it.
local function AddSlotDropdown(category, variable, name, tooltip, getStored, store)
    local function GetValue()
        return getStored() or DONT_CHANGE
    end

    local function SetValue(value)
        store(value ~= DONT_CHANGE and value or nil)
    end

    local function GetOptions()
        local container = Settings.CreateControlTextContainer()
        container:Add(DONT_CHANGE, "Don't use")
        container:Add("first", ns.SLOT_LABELS.first)
        container:Add("second", ns.SLOT_LABELS.second)
        return container:GetData()
    end

    local setting = Settings.RegisterProxySetting(category, variable, Settings.VarType.String,
        name, DONT_CHANGE, GetValue, SetValue)
    return Settings.CreateDropdown(category, setting, GetOptions, tooltip)
end

local ABOUT_STEPS = {
    "1. Save an equipment set for each spec in the Equipment Manager.",
    "2. Optional: save a second layout in Edit Mode.",
    "3. Optional: keep Carrot on a Stick, riding gloves and boots, and your zone trinkets in your bags.",
    "4. On the " .. TITLE .. " page, pick a set and a layout for each spec, and your mount gear.",
}
local ABOUT_HINT = "Then just change spec. Left-click the minimap button or type /ssf swap."

-- Spacing copies Blizzard's SettingsListTemplate header and SettingsListSectionHeaderTemplate.
local PAGE_INSET = 7
local HEADER_HEIGHT = 50
local SECTION_GAP = 24
local LINE_GAP = 8
local PARAGRAPH_GAP = 16
-- A section header is 45 high with its 16-point title at y=-16, which leaves 13 below it.
local HEADER_GAP = 13

-- Height 0 sizes the atlas to the line, as the game's own inline icons do.
local CREDIT = "Made with |A:delves-scenario-heart-icon:0:0|a for Darq Side of the Moon (" .. LINK_FONT_COLOR:WrapTextInColorCode("www.darqside.org") .. ")"

local function AddText(frame, font)
    local text = frame:CreateFontString(nil, "ARTWORK", font)
    text:SetJustifyH("LEFT")
    return text
end

local function ChangeLine(change)
    local value = change.value
    if change.missing then
        value = RED_FONT_COLOR:WrapTextInColorCode(value .. " (not found)")
    end
    return NORMAL_FONT_COLOR:WrapTextInColorCode(change.label .. ":") .. " " .. value
end

-- Canvas, because Blizzard's vertical layout has no element for plain text.
local function CreateAboutPage()
    local frame = CreateFrame("Frame")
    frame:Hide()

    local title = AddText(frame, "GameFontHighlightHuge")
    title:SetPoint("TOPLEFT", PAGE_INSET, -22)
    title:SetText("About")

    local divider = frame:CreateTexture(nil, "ARTWORK")
    divider:SetAtlas("Options_HorizontalDivider", true)
    divider:SetPoint("TOP", 0, -HEADER_HEIGHT)

    local gettingStarted = AddText(frame, "GameFontHighlightLarge")
    gettingStarted:SetText("Getting started")
    local steps = {}
    for index, step in ipairs(ABOUT_STEPS) do
        steps[index] = AddText(frame, "GameFontHighlight")
        steps[index]:SetText(step)
    end
    local hint = AddText(frame, "GameFontHighlight")
    hint:SetText(ABOUT_HINT)

    -- Anchored to the page, not to the chain above, so it stays at the bottom whatever the specs list.
    -- Addons cannot open a browser (LaunchURL is restricted), so the site is shown in the link color only.
    local credit = AddText(frame, "GameFontHighlight")
    credit:SetPoint("BOTTOMLEFT", PAGE_INSET, 16)
    credit:SetText(CREDIT)

    local specBlocks = {}
    for index, spec in ipairs(SPECS) do
        specBlocks[index] = { spec = spec, header = AddText(frame, "GameFontHighlightLarge"), lines = {} }
    end

    -- Hidden lines would still hold their place in an anchor chain, so the
    -- chain is rebuilt from the shown lines on every refresh.
    local function Refresh()
        local previous
        local function Place(region, gap)
            region:ClearAllPoints()
            if previous then
                region:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -gap)
                region:SetPoint("TOPRIGHT", previous, "BOTTOMRIGHT", 0, -gap)
            else
                region:SetPoint("TOPLEFT", PAGE_INSET, -(HEADER_HEIGHT + 16))
                region:SetPoint("TOPRIGHT", -PAGE_INSET, -(HEADER_HEIGHT + 16))
            end
            region:Show()
            previous = region
        end

        Place(gettingStarted)
        for index, step in ipairs(steps) do
            Place(step, index == 1 and HEADER_GAP or LINE_GAP)
        end
        Place(hint, PARAGRAPH_GAP)

        local active = ns.ActiveGroup()
        for index, block in ipairs(specBlocks) do
            local name = block.spec.name
            block.header:SetText(index == active and name .. " (active)" or name)
            Place(block.header, SECTION_GAP)

            local changes = ns.SpecChanges(block.spec.key)
            local count = math.max(#changes, 1)
            for line = 1, math.max(count, #block.lines) do
                if line > count then
                    block.lines[line]:Hide()
                else
                    local text = block.lines[line] or AddText(frame, "GameFontHighlight")
                    block.lines[line] = text
                    if #changes == 0 then
                        text:SetFontObject(GameFontDisable)
                        text:SetText("Nothing to swap.")
                    else
                        text:SetFontObject(GameFontHighlight)
                        text:SetText(ChangeLine(changes[line]))
                    end
                    Place(text, line == 1 and HEADER_GAP or LINE_GAP)
                end
            end
        end
    end

    frame:SetScript("OnShow", Refresh)
    return frame
end

function ns.SetupOptions()
    local category, layout = Settings.RegisterVerticalLayoutCategory(TITLE)

    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("Interface"))
    AddCheckbox(category, "minimapButton", "Show minimap button",
        "Toggles showing the minimap button.\n\nHidingBar overrides this unless Auto show/hide is on for this button in HidingBar.",
        true, function() return not ns.db.profile.minimap.hide end, ns.SetMinimapButtonShown)
    AddCheckbox(category, "addOnsMenu", "Show in AddOns menu",
        "Toggles showing " .. TITLE .. " in the AddOns menu.",
        true, function() return ns.db.profile.minimap.showInCompartment end, ns.SetInAddOnsMenu)

    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("Action Bars"))
    AddCheckbox(category, "blockAutoPush", "Don't add spells to action bars",
        "Stops the game from putting spells on your action bars when you change spec or learn a new spell. Your bars and macros stay as you set them up.",
        false, function() return ns.db.profile.blockAutoPush end, ns.SetAutoPushBlocked)

    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("Mount"))
    AddCheckbox(category, "ridingGear", "Wear riding gloves and boots", RIDING_TOOLTIP,
        false, function() return ns.db.profile.ridingGear end,
        function(value) ns.db.profile.ridingGear = value end)
    AddSlotDropdown(category, addonName .. "_carrotSlot", "Carrot on a Stick", CARROT_TOOLTIP,
        function() return ns.db.profile.carrotSlot end,
        function(value) ns.db.profile.carrotSlot = value end)

    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("Zone Trinkets"))
    AddSlotDropdown(category, addonName .. "_dawnSlot", "Argent Dawn trinket", DAWN_TOOLTIP,
        function() return ns.db.profile.dawnSlot end,
        function(value) ns.db.profile.dawnSlot = value end)

    for _, spec in ipairs(SPECS) do
        layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(spec.name))
        for _, feature in ipairs(FEATURES) do
            AddDropdown(category, spec, feature)
        end
        local sealRow = AddSlotDropdown(category, ("%s_%s_sealSlot"):format(addonName, spec.key),
            "Royal Seal of Eldre'Thalas", SEAL_TOOLTIP,
            function() return ns.db.profile.sealSlot[spec.key] end,
            function(value) ns.db.profile.sealSlot[spec.key] = value end)
        sealRow:AddShownPredicate(function() return ns.PLACE_SEAL_ID ~= nil end)
        AddSlotDropdown(category, ("%s_%s_forestSlot"):format(addonName, spec.key),
            ns.FOREST_TRINKET_NAME, FOREST_TOOLTIP,
            function() return ns.db.profile.forestSlot[spec.key] end,
            function(value) ns.db.profile.forestSlot[spec.key] = value end)
    end

    local addSearchTags = true
    layout:AddInitializer(CreateSettingsButtonInitializer("Active spec", "Apply Now",
        ns.ApplyNow,
        "Applies the settings of the spec you are in, including its equipment set. Same as /ssf apply.",
        addSearchTags))

    Settings.RegisterAddOnCategory(category)
    ns.optionsCategoryID = category:GetID()

    -- Subcategories are listed in the order they are registered.
    Settings.RegisterCanvasLayoutSubcategory(category, CreateAboutPage(), "About")

    LibStub("AceConfig-3.0"):RegisterOptionsTable(addonName .. "_Profiles",
        LibStub("AceDBOptions-3.0"):GetOptionsTable(ns.db))
    LibStub("AceConfigDialog-3.0"):AddToBlizOptions(addonName .. "_Profiles", "Profiles",
        ns.optionsCategoryID)
end

function ns.OpenOptions()
    Settings.OpenToCategory(ns.optionsCategoryID)
end
