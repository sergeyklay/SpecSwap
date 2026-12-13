-- Load(options) runs Core.lua and Options.lua in a fresh fake client and
-- returns its state.

local Wow = {}

local ADDON_NAME = "SpecSwapForever"
local PRESET_LAYOUTS = { "Modern", "Classic", "Gamepad" }

local originalPrint = print

local function DeepCopy(value)
    if type(value) ~= "table" then
        return value
    end
    local copy = {}
    for key, inner in pairs(value) do
        copy[key] = DeepCopy(inner)
    end
    return copy
end

function Wow.Load(options)
    options = options or {}
    local game = {
        sets = options.sets or {},
        layouts = {},
        activeLayout = 1,
        group = options.group or 1,
        inCombat = false,
        casting = false,
        editModeActive = false,
        useEquipmentSetResult = true,
        cvars = { cooldownViewerEnabled = "0", nameplateShowSelf = "0" },
        printed = {},
        usedSets = {},
        activatedLayouts = {},
        registered = {},
        registryCallbacks = {},
        optionsPage = {},
        settings = {},
    }
    for _, name in ipairs(PRESET_LAYOUTS) do
        table.insert(game.layouts, { layoutName = name, layoutType = 0 })
    end
    for _, name in ipairs(options.layouts or {}) do
        table.insert(game.layouts, { layoutName = name, layoutType = 1 })
    end

    print = function(message)
        table.insert(game.printed, message)
    end
    strtrim = function(text)
        return (text:gsub("^%s+", ""):gsub("%s+$", ""))
    end
    SlashCmdList = {}
    ERR_CLIENT_LOCKED_OUT = "You can't do that right now."
    InCombatLockdown = function() return game.inCombat end
    UnitCastingInfo = function()
        if game.casting then
            return "Hearthstone"
        end
    end
    C_Timer = { After = function(_, callback) callback() end }
    C_CVar = {
        GetCVar = function(name) return game.cvars[name] end,
        SetCVar = function(name, value) game.cvars[name] = value end,
    }
    C_SpecializationInfo = { GetActiveSpecGroup = function() return game.group end }

    hooksecurefunc = function(object, method, hook)
        local original = object[method]
        object[method] = function(...)
            local result = original(...)
            hook(...)
            return result
        end
    end
    EventRegistry = {
        RegisterCallback = function(_, event, callback, owner)
            game.registryCallbacks[event] = function(...) callback(owner, ...) end
        end,
    }

    local frame
    CreateFrame = function()
        frame = {
            RegisterEvent = function(_, event) game.registered[event] = true end,
            RegisterUnitEvent = function(_, event) game.registered[event] = true end,
            UnregisterEvent = function(_, event) game.registered[event] = nil end,
            SetScript = function(self, _, script) self.script = script end,
        }
        return frame
    end

    C_EquipmentSet = {
        GetEquipmentSetIDs = function()
            local ids = {}
            for setID in pairs(game.sets) do
                table.insert(ids, setID)
            end
            return ids
        end,
        GetEquipmentSetID = function(name)
            for setID, set in pairs(game.sets) do
                if set.name == name then
                    return setID
                end
            end
        end,
        GetEquipmentSetInfo = function(setID)
            local set = game.sets[setID]
            if set then
                return set.name, 0, setID, set.equipped or false, 0, 0, 0, set.lost or 0, 0
            end
        end,
        EquipmentSetContainsLockedItems = function(setID)
            return game.sets[setID].locked or false
        end,
        UseEquipmentSet = function(setID)
            table.insert(game.usedSets, setID)
            return game.useEquipmentSetResult
        end,
    }

    C_EditMode = {
        GetLayouts = function() return { activeLayout = game.activeLayout } end,
        SetActiveLayout = function(index)
            game.activeLayout = index
            table.insert(game.activatedLayouts, index)
        end,
    }
    EditModeManagerFrame = {
        layoutInfo = {},
        GetLayouts = function() return game.layouts end,
        IsEditModeActive = function() return game.editModeActive end,
        ShowRenameLayoutDialog = function() end,
        RenameLayout = function(_, index, name)
            if name ~= "" then
                game.layouts[index].layoutName = name
            end
        end,
    }

    -- Like AceDB, fills in the active profile's defaults on first access.
    local function NewDatabase(defaults)
        local profiles = DeepCopy(options.profiles or {})
        profiles.Default = DeepCopy(options.profile or {})
        local db = {
            profiles = profiles,
            global = DeepCopy(options.global or {}),
            char = options.char or DeepCopy(defaults.char),
            RegisterCallback = function() end,
        }
        return setmetatable(db, {
            __index = function(_, key)
                if key ~= "profile" then
                    return nil
                end
                local profile = profiles.Default
                for feature, settings in pairs(defaults.profile) do
                    profile[feature] = profile[feature] or DeepCopy(settings)
                end
                rawset(db, "profile", profile)
                return profile
            end,
        })
    end

    LibStub = function()
        return {
            New = function(_, _, defaults)
                game.db = NewDatabase(defaults)
                return game.db
            end,
            GetOptionsTable = function() return {} end,
            RegisterOptionsTable = function() end,
            AddToBlizOptions = function(_, _, name, parent)
                game.subcategory = { name = name, parent = parent }
            end,
        }
    end

    local CATEGORY_ID = 42
    local page = game.optionsPage
    Settings = {
        VarType = { String = "string" },
        RegisterVerticalLayoutCategory = function(name)
            local category = { name = name, GetID = function() return CATEGORY_ID end }
            local layout = {
                AddInitializer = function(_, initializer) table.insert(page, initializer) end,
            }
            return category, layout
        end,
        RegisterProxySetting = function(_, variable, _, name, default, getValue, setValue)
            local setting = {
                name = name,
                default = default,
                GetValue = function() return getValue() end,
                SetValue = function(_, value) setValue(value) end,
            }
            game.settings[variable] = setting
            return setting
        end,
        CreateDropdown = function(_, setting, getOptions, tooltip)
            setting.getOptions = getOptions
            setting.tooltip = tooltip
            table.insert(page, { kind = "dropdown", name = setting.name, setting = setting })
        end,
        CreateControlTextContainer = function()
            local data = {}
            return {
                Add = function(_, value, label)
                    table.insert(data, { value = value, label = label })
                end,
                GetData = function() return data end,
            }
        end,
        RegisterAddOnCategory = function(category) game.category = category end,
        OpenToCategory = function(categoryID) game.openedCategory = categoryID end,
    }
    CreateSettingsListSectionHeaderInitializer = function(name)
        return { kind = "header", name = name }
    end
    CreateSettingsButtonInitializer = function(name, buttonText, onClick)
        return { kind = "button", name = name, buttonText = buttonText, onClick = onClick }
    end

    game.ns = {}
    assert(loadfile("Core.lua"))(ADDON_NAME, game.ns)
    assert(loadfile("Options.lua"))(ADDON_NAME, game.ns)

    function game.Fire(event, ...)
        if game.registered[event] then
            frame.script(frame, event, ...)
        end
    end

    function game.TriggerRegistry(event, ...)
        local callback = game.registryCallbacks[event]
        if callback then
            callback(...)
        end
    end

    function game.LayoutIndex(name)
        for index, layout in ipairs(game.layouts) do
            if layout.layoutName == name then
                return index
            end
        end
    end

    function game.Printed(fragment)
        for _, message in ipairs(game.printed) do
            if message:find(fragment, 1, true) then
                return true
            end
        end
        return false
    end

    function game.Setting(specKey, featureKey)
        return game.settings[("%s_%s_%s"):format(ADDON_NAME, specKey, featureKey)]
    end

    function game.OptionLabels(setting)
        local labels = {}
        for _, option in ipairs(setting.getOptions()) do
            table.insert(labels, option.label)
        end
        return labels
    end

    function game.LogIn()
        game.Fire("ADDON_LOADED", ADDON_NAME)
        game.Fire("PLAYER_ENTERING_WORLD", true, false)
        game.Fire("EDIT_MODE_LAYOUTS_UPDATED")
    end

    function game.SwitchSpec(group)
        local previous = game.group
        game.group = group
        game.Fire("ACTIVE_TALENT_GROUP_CHANGED", group, previous)
    end

    return game
end

function Wow.Unload()
    print = originalPrint
end

return Wow
