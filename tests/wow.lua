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

-- Like AceDB's copyDefaults, a default fills only a nil value, so a saved
-- false stays false, and a default table fills the saved table beside it.
local function FillDefaults(profile, defaults)
    for key, value in pairs(defaults) do
        if type(value) == "table" then
            if type(profile[key]) ~= "table" then
                profile[key] = {}
            end
            FillDefaults(profile[key], value)
        elseif profile[key] == nil then
            profile[key] = value
        end
    end
end

local function ResetInPlace(profile, defaults)
    for key in pairs(profile) do
        profile[key] = nil
    end
    FillDefaults(profile, defaults)
end

local function ReadTocField(field)
    local pattern = "^##%s*" .. field:gsub("%p", "%%%0") .. ":%s*(.-)%s*$"
    for line in io.lines("SpecSwapForever.toc") do
        local value = line:match(pattern)
        if value then
            return value
        end
    end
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
        cvars = {
            cooldownViewerEnabled = "0",
            nameplateShowSelf = "0",
            AutoPushSpellToActionBar = "1",
        },
        cvarsLoaded = options.cvarsLoaded ~= false,
        pendingCVarCallbacks = {},
        printed = {},
        usedSets = {},
        activatedLayouts = {},
        registered = {},
        registryCallbacks = {},
        optionsPage = {},
        settings = {},
        requestedGroups = {},
        numSpecGroups = options.numSpecGroups or 2,
        dataObjects = {},
        minimapButtons = {},
        compartmentEntries = {},
        dbCallbacks = {},
    }
    for name, value in pairs(options.cvars or {}) do
        game.cvars[name] = value
    end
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
    EventUtil = {
        ContinueOnVariablesLoaded = function(callback)
            if game.cvarsLoaded then
                callback()
            else
                table.insert(game.pendingCVarCallbacks, callback)
            end
        end,
    }
    C_SpecializationInfo = {
        GetActiveSpecGroup = function() return game.group end,
        SetActiveSpecGroup = function(groupIndex)
            table.insert(game.requestedGroups, groupIndex)
        end,
    }
    GetNumSpecGroups = function() return game.numSpecGroups end

    C_AddOns = {
        GetAddOnMetadata = function(_, field) return ReadTocField(field) end,
    }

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
        local char = options.char or {}
        FillDefaults(char, defaults.char)
        local db = {
            profiles = profiles,
            global = DeepCopy(options.global or {}),
            char = char,
            defaults = defaults,
            RegisterCallback = function(_, event, method)
                game.dbCallbacks[event] = game.dbCallbacks[event] or {}
                table.insert(game.dbCallbacks[event], method)
            end,
        }
        return setmetatable(db, {
            __index = function(_, key)
                if key ~= "profile" then
                    return nil
                end
                local profile = profiles.Default
                FillDefaults(profile, defaults.profile)
                rawset(db, "profile", profile)
                return profile
            end,
        })
    end

    -- LibDataBroker-1.1: NewDataObject refuses a name taken before.
    local brokerLibrary = {
        NewDataObject = function(_, name, object)
            if game.dataObjects[name] then
                return
            end
            game.dataObjects[name] = object
            return object
        end,
    }

    -- LibDBIcon-1.0, from its source: Show and Hide leave db.hide to the
    -- caller, Refresh rebinds the db and applies hide but not the
    -- compartment, and the compartment calls write db.showInCompartment.
    -- game.compartmentEntries stands for the game's list of AddOns menu
    -- entries, which the library appends to and removes from.
    local iconLibrary = {}

    function iconLibrary:IsRegistered(name)
        return game.minimapButtons[name] ~= nil
    end

    function iconLibrary:Register(name, object, db)
        assert(object.icon, "Can't register LDB objects without icons set!")
        assert(not game.minimapButtons[name], "Object '" .. name .. "' is already registered.")
        game.minimapButtons[name] = { dataObject = object, db = db, shown = not (db and db.hide) }
        if db and db.showInCompartment then
            self:AddButtonToCompartment(name)
        end
    end

    function iconLibrary:Show(name)
        local button = game.minimapButtons[name]
        if button then
            button.shown = true
        end
    end

    function iconLibrary:Hide(name)
        local button = game.minimapButtons[name]
        if button then
            button.shown = false
        end
    end

    function iconLibrary:Refresh(name, db)
        local button = game.minimapButtons[name]
        if button then
            button.db = db or button.db
            button.shown = not (button.db and button.db.hide)
        end
    end

    function iconLibrary:AddButtonToCompartment(name)
        local button = game.minimapButtons[name]
        if button and not button.compartmentData then
            if button.db then
                button.db.showInCompartment = true
            end
            button.compartmentData = { text = name, icon = button.dataObject.icon }
            table.insert(game.compartmentEntries, button.compartmentData)
        end
    end

    function iconLibrary:RemoveButtonFromCompartment(name)
        local button = game.minimapButtons[name]
        if button and button.compartmentData then
            for index, entry in ipairs(game.compartmentEntries) do
                if entry == button.compartmentData then
                    table.remove(game.compartmentEntries, index)
                    break
                end
            end
            button.compartmentData = nil
            if button.db then
                button.db.showInCompartment = nil
            end
        end
    end

    local aceLibrary = {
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

    local libraries = { ["LibDataBroker-1.1"] = brokerLibrary, ["LibDBIcon-1.0"] = iconLibrary }
    LibStub = function(name)
        return libraries[name] or aceLibrary
    end

    local CATEGORY_ID = 42
    local page = game.optionsPage
    Settings = {
        VarType = { String = "string", Boolean = "boolean" },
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
        CreateCheckbox = function(_, setting, tooltip)
            setting.tooltip = tooltip
            table.insert(page, { kind = "checkbox", name = setting.name, setting = setting })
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

    function game.Launcher()
        return game.dataObjects["SpecSwap: Forever"]
    end

    function game.MinimapButton()
        return game.minimapButtons["SpecSwap: Forever"]
    end

    -- The tooltip LibDBIcon hands to OnTooltipShow.
    function game.NewTooltip()
        local tooltip = { lines = {} }
        function tooltip:SetText(text) self.lines = { text } end
        function tooltip:AddLine(text) table.insert(self.lines, text) end
        return tooltip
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

    function game.LoadCVars()
        game.cvarsLoaded = true
        local callbacks = game.pendingCVarCallbacks
        game.pendingCVarCallbacks = {}
        for _, callback in ipairs(callbacks) do
            callback()
        end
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

    local function FireProfileEvent(event, ...)
        for _, method in ipairs(game.dbCallbacks[event] or {}) do
            method(event, game.db, ...)
        end
    end

    function game.SetProfile(name)
        local db = game.db
        db.profiles[name] = db.profiles[name] or {}
        FillDefaults(db.profiles[name], db.defaults.profile)
        rawset(db, "profile", db.profiles[name])
        FireProfileEvent("OnProfileChanged", name)
    end

    function game.CopyProfile(name)
        local db = game.db
        ResetInPlace(db.profile, db.defaults.profile)
        for key, value in pairs(db.profiles[name]) do
            db.profile[key] = DeepCopy(value)
        end
        FireProfileEvent("OnProfileCopied", name)
    end

    function game.ResetProfile()
        local db = game.db
        ResetInPlace(db.profile, db.defaults.profile)
        FireProfileEvent("OnProfileReset")
    end

    return game
end

function Wow.Unload()
    print = originalPrint
end

return Wow
