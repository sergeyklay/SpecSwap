-- Load(options) runs Core.lua in a fresh fake client and returns its state.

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

    LibStub = function()
        return {
            New = function(_, _, defaults)
                local profile = DeepCopy(defaults.profile)
                for feature, settings in pairs(options.profile or {}) do
                    profile[feature] = DeepCopy(settings)
                end
                game.db = {
                    profile = profile,
                    char = options.char or DeepCopy(defaults.char),
                    RegisterCallback = function() end,
                }
                return game.db
            end,
        }
    end

    game.ns = { SetupOptions = function() end, OpenOptions = function() end }
    assert(loadfile("Core.lua"))(ADDON_NAME, game.ns)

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
