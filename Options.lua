-- The settings page uses Blizzard's own controls so it matches the game's
-- pages and shows up in search.

local addonName, ns = ...

local TITLE = ns.Addon.TITLE
local SPECS = ns.Specs.SPECS
local GetLayoutNames = ns.Layouts.GetLayoutNames
local SLOT_LABELS = ns.GearKinds.SLOT_LABELS
local SEAL_IDS = ns.GearKinds.SEAL_IDS
local PLACE_SEAL_ID = ns.GearKinds.PLACE_SEAL_ID
local FOREST_TRINKET_NAME = ns.GearKinds.FOREST_TRINKET_NAME
local GetEquipmentSetNames = ns.EquipmentSets.GetEquipmentSetNames
local SetAutoPushBlocked = ns.ActionBars.SetAutoPushBlocked
local ApplyCurrent = ns.SpecSettings.ApplyCurrent
local ApplyNow = ns.SpecSettings.ApplyNow
local SetMinimapButtonShown = ns.Launcher.SetMinimapButtonShown
local SetInAddOnsMenu = ns.Launcher.SetInAddOnsMenu
local CreateAboutPage = ns.About.CreateAboutPage

local DONT_CHANGE = ""

local CARROT_TOOLTIP = "Automatically put on Carrot on a Stick from your bags while you ride, in place of the trinket in this slot. Your trinket goes back on when you dismount, unless a zone trinket takes this slot. In combat, the swap waits until the fight is over."
local RIDING_TOOLTIP = "Automatically put on gloves with Riding Skill and boots with Mithril Spurs from your bags while you ride. Your own gloves and boots go back on when you dismount. In combat, the swap waits until the fight is over."
local DAWN_TOOLTIP = "Automatically put on Seal of the Dawn, Rune of the Dawn or the Argent Dawn Commission from your bags in the Plaguelands, Stratholme and Scholomance, in place of the trinket in this slot. Your trinket goes back on when you leave, unless another zone trinket takes this slot. In combat, the swap waits until the fight is over."

local SEAL_PLACES = {
    [SEAL_IDS.PRIEST] = "in caves and underground, such as Onyxia's Lair, The Barrow Deeps and Blackrock Depths",
    [SEAL_IDS.PALADIN] = "in haunted places, such as Stratholme, Scholomance and Dire Maul",
    [SEAL_IDS.DRUID] = "in forests and grasslands, such as Hyjal Summit and most of the outdoors",
}
-- No tooltip for a class whose seal carries no place bonus: the row is hidden for it.
local SEAL_TOOLTIP = PLACE_SEAL_ID and ("Automatically put on your Royal Seal of Eldre'Thalas from your bags %s, where its bonus works, in place of the trinket in this slot. Your trinket goes back on when you leave, unless another zone trinket takes this slot. In combat, the swap waits until the fight is over."):format(SEAL_PLACES[PLACE_SEAL_ID])
local FOREST_TOOLTIP = ("Automatically put on %s from your bags in forests and grasslands, such as Hyjal Summit, where its bonus is tripled, in place of the trinket in this slot. Your trinket goes back on when you leave, unless another zone trinket takes this slot. In combat, the swap waits until the fight is over."):format(FOREST_TRINKET_NAME)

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
        addOptions = NameOptions(GetEquipmentSetNames),
    },
    {
        key = "layout",
        name = "Edit Mode layout",
        tooltip = "Activated when you switch to this spec and at login.",
        addOptions = NameOptions(GetLayoutNames),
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
        ApplyCurrent()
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
        container:Add("first", SLOT_LABELS.first)
        container:Add("second", SLOT_LABELS.second)
        return container:GetData()
    end

    local setting = Settings.RegisterProxySetting(category, variable, Settings.VarType.String,
        name, DONT_CHANGE, GetValue, SetValue)
    return Settings.CreateDropdown(category, setting, GetOptions, tooltip)
end

local optionsCategoryID

local function SetupOptions()
    local category, layout = Settings.RegisterVerticalLayoutCategory(TITLE)

    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("Interface"))
    AddCheckbox(category, "minimapButton", "Show minimap button",
        "Toggles showing the minimap button.\n\nHidingBar overrides this unless Auto show/hide is on for this button in HidingBar.",
        true, function() return not ns.db.profile.minimap.hide end, SetMinimapButtonShown)
    AddCheckbox(category, "addOnsMenu", "Show in AddOns menu",
        "Toggles showing " .. TITLE .. " in the AddOns menu.",
        true, function() return ns.db.profile.minimap.showInCompartment end, SetInAddOnsMenu)

    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("Action Bars"))
    AddCheckbox(category, "blockAutoPush", "Don't add spells to action bars",
        "Stops the game from putting spells on your action bars when you change spec or learn a new spell. Your bars and macros stay as you set them up.",
        false, function() return ns.db.profile.blockAutoPush end, SetAutoPushBlocked)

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
        sealRow:AddShownPredicate(function() return PLACE_SEAL_ID ~= nil end)
        AddSlotDropdown(category, ("%s_%s_forestSlot"):format(addonName, spec.key),
            FOREST_TRINKET_NAME, FOREST_TOOLTIP,
            function() return ns.db.profile.forestSlot[spec.key] end,
            function(value) ns.db.profile.forestSlot[spec.key] = value end)
    end

    local addSearchTags = true
    layout:AddInitializer(CreateSettingsButtonInitializer("Active spec", "Apply Now",
        ApplyNow,
        "Applies the settings of the spec you are in, including its equipment set. Same as /ssf apply.",
        addSearchTags))

    Settings.RegisterAddOnCategory(category)
    optionsCategoryID = category:GetID()

    -- Subcategories are listed in the order they are registered.
    Settings.RegisterCanvasLayoutSubcategory(category, CreateAboutPage(), "About")

    LibStub("AceConfig-3.0"):RegisterOptionsTable(addonName .. "_Profiles",
        LibStub("AceDBOptions-3.0"):GetOptionsTable(ns.db))
    LibStub("AceConfigDialog-3.0"):AddToBlizOptions(addonName .. "_Profiles", "Profiles",
        optionsCategoryID)
end

local function OpenOptions()
    Settings.OpenToCategory(optionsCategoryID)
end

ns.Options = { SetupOptions = SetupOptions, OpenOptions = OpenOptions }
