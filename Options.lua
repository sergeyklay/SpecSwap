-- SpecSwap: the options page in Options > AddOns, built from Blizzard's own
-- settings controls so it matches the game's pages and shows up in search.

local addonName, ns = ...

local TITLE = "SpecSwap: Forever"

-- A setting holds a string; this one stands for a value that is not set.
local DONT_CHANGE = ""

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
        "Stops the game from putting spells on your action bars when you change spec or learn a new spell. Your bars and macros stay as you set them up.\n\nApplies to every character on this profile.",
        false, function() return ns.db.profile.blockAutoPush end, ns.SetAutoPushBlocked)

    for _, spec in ipairs(SPECS) do
        layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(spec.name))
        for _, feature in ipairs(FEATURES) do
            AddDropdown(category, spec, feature)
        end
    end

    local addSearchTags = true
    layout:AddInitializer(CreateSettingsButtonInitializer("Active spec", "Apply Now",
        function() ns.Apply(ns.ActiveGroup(), true) end,
        "Applies the settings of the spec you are in, including its equipment set. Same as /ssf apply.",
        addSearchTags))

    Settings.RegisterAddOnCategory(category)
    ns.optionsCategoryID = category:GetID()

    LibStub("AceConfig-3.0"):RegisterOptionsTable(addonName .. "_Profiles",
        LibStub("AceDBOptions-3.0"):GetOptionsTable(ns.db))
    LibStub("AceConfigDialog-3.0"):AddToBlizOptions(addonName .. "_Profiles", "Profiles",
        ns.optionsCategoryID)
end

function ns.OpenOptions()
    Settings.OpenToCategory(ns.optionsCategoryID)
end
