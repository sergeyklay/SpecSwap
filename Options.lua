-- SpecSwap: options in Options > AddOns.
-- SpecSwap shows a short overview; General and Profiles sit under it.

local addonName, ns = ...

local AceConfig = LibStub("AceConfig-3.0")
local AceConfigDialog = LibStub("AceConfigDialog-3.0")
local AceDBOptions = LibStub("AceDBOptions-3.0")

local TITLE = "SpecSwap: Forever"

local VISIBILITY_VALUES = { shown = "Shown", hidden = "Hidden" }
local VISIBILITY_SORTING = { "shown", "hidden" }

-- One block of the General page: a checkbox that turns the feature on and,
-- under it, a Primary Spec and a Secondary Spec dropdown that are disabled
-- while the checkbox is off.
local function AddSection(args, order, sectionKey, label, description, values, sorting)
    local function settings()
        return ns.db.profile[sectionKey]
    end

    args[sectionKey .. "Enabled"] = {
        type = "toggle",
        order = order,
        width = "full",
        name = label,
        desc = description,
        get = function() return settings().enabled end,
        set = function(_, value)
            settings().enabled = value
            ns.ApplyCurrent()
        end,
    }

    local function specSelect(selectOrder, specKey, specName)
        return {
            type = "select",
            order = selectOrder,
            name = specName,
            values = values,
            sorting = sorting,
            get = function() return settings()[specKey] end,
            set = function(_, value)
                settings()[specKey] = value
                ns.ApplyCurrent()
            end,
        }
    end

    args[sectionKey] = {
        type = "group",
        inline = true,
        order = order + 1,
        name = "",
        disabled = function() return not settings().enabled end,
        args = {
            primary = specSelect(1, "primary", "Primary Spec"),
            secondary = specSelect(2, "secondary", "Secondary Spec"),
        },
    }

    args[sectionKey .. "Spacer"] = {
        type = "description",
        order = order + 2,
        name = " ",
    }
end

local function BuildGeneralOptions()
    local args = {}
    AddSection(args, 10, "equipmentSet",
        "Swap equipment set on spec change",
        "Equips the selected equipment set when you switch to that spec.",
        ns.GetEquipmentSetNames)
    AddSection(args, 20, "layout",
        "Swap Edit Mode layout on spec change",
        "Activates the selected Edit Mode layout for that spec.",
        ns.GetLayoutNames)
    AddSection(args, 30, "cooldownManager",
        "Show or hide the Cooldown Manager on spec change",
        "Shows or hides the Cooldown Manager for that spec.",
        VISIBILITY_VALUES, VISIBILITY_SORTING)
    AddSection(args, 40, "resourceDisplay",
        "Show or hide the Personal Resource Display on spec change",
        "Shows or hides the Personal Resource Display for that spec.",
        VISIBILITY_VALUES, VISIBILITY_SORTING)
    return { type = "group", name = "General", args = args }
end

local function BuildOverview()
    local version = C_AddOns.GetAddOnMetadata(addonName, "Version") or ""
    return {
        type = "group",
        name = TITLE,
        args = {
            intro = {
                type = "description",
                order = 1,
                fontSize = "medium",
                name = "Swaps your gear and UI when you change spec. Set it up under General.\n ",
            },
            commands = {
                type = "description",
                order = 2,
                fontSize = "medium",
                name = "|cffffd100/specswap|r  Open these options\n"
                    .. "|cffffd100/specswap apply|r  Apply the settings of the active spec again\n"
                    .. "|cffffd100/specswap status|r  Show the active spec\n ",
            },
            version = {
                type = "description",
                order = 3,
                name = "Version: " .. version,
            },
        },
    }
end

function ns.SetupOptions()
    AceConfig:RegisterOptionsTable(addonName, BuildOverview)
    AceConfig:RegisterOptionsTable(addonName .. "_General", BuildGeneralOptions)
    AceConfig:RegisterOptionsTable(addonName .. "_Profiles", AceDBOptions:GetOptionsTable(ns.db))

    local _, categoryID = AceConfigDialog:AddToBlizOptions(addonName, TITLE)
    AceConfigDialog:AddToBlizOptions(addonName .. "_General", "General", TITLE)
    AceConfigDialog:AddToBlizOptions(addonName .. "_Profiles", "Profiles", TITLE)
    ns.optionsCategoryID = categoryID
end

function ns.OpenOptions()
    Settings.OpenToCategory(ns.optionsCategoryID)
end
