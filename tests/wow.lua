-- Load(options) runs Core.lua and Options.lua in a fresh fake client and
-- returns its state.

local Wow = {}

local ADDON_NAME = "SpecSwapForever"
local PRESET_LAYOUTS = { "Modern", "Classic", "Gamepad" }

local originalPrint = print

-- From Gethe/wow-ui-source 733304d.
local CLIENT_CONSTANTS = {
    INVSLOT_FEET = 8,
    INVSLOT_HAND = 10,
    INVSLOT_TRINKET1 = 13,
    INVSLOT_TRINKET2 = 14,
    BACKPACK_CONTAINER = 0,
    NUM_BAG_SLOTS = 4,
    CONTAINER_BAG_OFFSET = 30,
}
local BACKPACK_SIZE = 16

local EQUIP_LOCATION_SLOTS = {
    INVTYPE_TRINKET = { [13] = true, [14] = true },
    INVTYPE_HAND = { [10] = true },
    INVTYPE_FEET = { [8] = true },
}

-- By item ID, for C_Item.GetItemInfoInstant. Never cleared, so items made
-- when a spec file loads outlive Wow.Unload.
local knownItems = {}

-- guid tells two copies of one item apart; id and enchant make up the link.
function Wow.Item(fields)
    assert(fields.guid and fields.id and fields.name, "Wow.Item needs guid, id, and name")
    local item = {
        guid = fields.guid,
        id = fields.id,
        enchant = fields.enchant,
        equipLoc = fields.equipLoc,
        bound = fields.bound ~= false,
        locked = fields.locked or false,
        name = fields.name,
    }
    item.link = ("|cffffffff|Hitem:%d:%s::::::::|h[%s]|h|r"):format(
        item.id, item.enchant and tostring(item.enchant) or "", item.name)
    knownItems[item.id] = item
    return item
end

local function CopyFlat(values)
    local copy = {}
    for key, value in pairs(values) do
        copy[key] = value
    end
    return copy
end

local function NewBags(given)
    local bags = {}
    for bag = CLIENT_CONSTANTS.BACKPACK_CONTAINER, CLIENT_CONSTANTS.NUM_BAG_SLOTS do
        local options = given[bag] or {}
        bags[bag] = {
            size = options.size or (bag == CLIENT_CONSTANTS.BACKPACK_CONTAINER and BACKPACK_SIZE or 0),
            family = options.family or 0,
            items = CopyFlat(options.items or {}),
        }
    end
    return bags
end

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
        channeling = false,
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
        subcategories = {},
        settings = {},
        requestedGroups = {},
        numSpecGroups = options.numSpecGroups or 2,
        dataObjects = {},
        minimapButtons = {},
        compartmentEntries = {},
        dbCallbacks = {},
        worn = CopyFlat(options.worn or {}),
        bags = NewBags(options.bags or {}),
        bagsLoaded = options.bagsLoaded ~= false,
        mounted = options.mounted or false,
        onTaxi = false,
        dead = options.dead or false,
        deferSwaps = options.deferSwaps or false,
        cursor = nil,
        locks = {},
        pendingSwaps = {},
        slotChanges = {},
        refusedSwaps = 0,
        castsInterrupted = 0,
    }
    for name, value in pairs(CLIENT_CONSTANTS) do
        _G[name] = value
    end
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
    UnitChannelInfo = function()
        if game.channeling then
            return "Fishing"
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

    -- Like the game, every change of gear exchanges what two locations hold.
    local function Key(location)
        return location.worn and ("worn:" .. location.worn) or (location.bag .. ":" .. location.slot)
    end

    local function ItemAt(location)
        if location.worn then
            return game.worn[location.worn]
        end
        local bag = game.bags[location.bag]
        return game.bagsLoaded and bag and bag.items[location.slot] or nil
    end

    local function SetItemAt(location, item)
        if location.worn then
            game.worn[location.worn] = item
        else
            game.bags[location.bag].items[location.slot] = item
        end
    end

    local function IsWornLocked(slot)
        return game.locks[Key({ worn = slot })] or (game.cursor and game.cursor.from.worn == slot) or false
    end

    local function IsBagLocked(bag, slot)
        local item = ItemAt({ bag = bag, slot = slot })
        return item ~= nil and (item.locked or game.locks[Key({ bag = bag, slot = slot })] or false)
    end

    local function FitsSlot(item, slot)
        local slots = EQUIP_LOCATION_SLOTS[item.equipLoc]
        return slots ~= nil and slots[slot] == true
    end

    -- Armor changes are refused in combat and during a channel (the game answers the put-back in a channel with "You can't do that right now."), and a change during a cast ends the cast. A bag move touches none of these.
    local function Complete(change)
        local wornSlots = {}
        for _, location in ipairs({ change.a, change.b }) do
            if location.worn then
                table.insert(wornSlots, location.worn)
            end
        end
        if #wornSlots > 0 and game.inCombat then
            game.refusedSwaps = game.refusedSwaps + 1
            return {}
        end
        if #wornSlots > 0 and game.channeling then
            game.refusedSwaps = game.refusedSwaps + 1
            return {}
        end
        if #wornSlots > 0 and game.casting then
            game.casting = false
            game.castsInterrupted = game.castsInterrupted + 1
        end
        local first, second = ItemAt(change.a), ItemAt(change.b)
        SetItemAt(change.a, second)
        SetItemAt(change.b, first)
        for _, slot in ipairs(wornSlots) do
            local item = game.worn[slot]
            table.insert(game.slotChanges, { slot = slot, guid = item and item.guid })
        end
        return wornSlots
    end

    local function Request(a, b)
        local change = { a = a, b = b }
        if game.deferSwaps then
            game.locks[Key(a)] = true
            game.locks[Key(b)] = true
            table.insert(game.pendingSwaps, change)
        else
            Complete(change)
        end
    end

    local function FirstUnclaimedEmptySlot(bag)
        local entry = game.bags[bag]
        if not (game.bagsLoaded and entry) then
            return nil
        end
        for slot = 1, entry.size do
            if not entry.items[slot] and not game.locks[Key({ bag = bag, slot = slot })] then
                return slot
            end
        end
    end

    IsMounted = function() return game.mounted end
    UnitOnTaxi = function() return game.onTaxi end
    UnitAffectingCombat = function() return game.inCombat end
    UnitIsDeadOrGhost = function() return game.dead end

    GetInventoryItemID = function(unit, slot)
        assert(unit == "player", "the fake knows only the player")
        local item = game.worn[slot]
        return item and item.id
    end
    GetInventoryItemLink = function(unit, slot)
        assert(unit == "player", "the fake knows only the player")
        local item = game.worn[slot]
        return item and item.link
    end
    -- The game function takes the slot alone; a unit argument would read as a slot.
    IsInventoryItemLocked = function(slot)
        assert(type(slot) == "number", "IsInventoryItemLocked takes the slot only")
        return IsWornLocked(slot)
    end

    C_Container = {
        GetContainerNumSlots = function(bag)
            local entry = game.bags[bag]
            return game.bagsLoaded and entry and entry.size or 0
        end,
        GetContainerItemInfo = function(bag, slot)
            local item = ItemAt({ bag = bag, slot = slot })
            if not item then
                return nil
            end
            return {
                iconFileID = 134400,
                stackCount = 1,
                isLocked = IsBagLocked(bag, slot),
                quality = 1,
                isReadable = false,
                hasLoot = false,
                hyperlink = item.link,
                isFiltered = false,
                hasNoValue = false,
                itemID = item.id,
                isBound = item.bound,
                itemName = item.name,
            }
        end,
        GetContainerNumFreeSlots = function(bag)
            local entry = game.bags[bag]
            if not (game.bagsLoaded and entry) then
                return 0, 0
            end
            local free = 0
            for slot = 1, entry.size do
                if not entry.items[slot] and not game.locks[Key({ bag = bag, slot = slot })] then
                    free = free + 1
                end
            end
            return free, entry.family
        end,
        PickupContainerItem = function(bag, slot)
            assert(not game.cursor, "the fake does not model a bag pickup with an item on the cursor")
            if ItemAt({ bag = bag, slot = slot }) and not IsBagLocked(bag, slot) then
                game.cursor = { item = ItemAt({ bag = bag, slot = slot }), from = { bag = bag, slot = slot } }
            end
        end,
    }

    ItemLocation = {
        CreateFromBagAndSlot = function(_, bag, slot) return { bag = bag, slot = slot } end,
        CreateFromEquipmentSlot = function(_, slot) return { worn = slot } end,
    }
    C_Item = {
        DoesItemExist = function(location) return ItemAt(location) ~= nil end,
        GetItemGUID = function(location)
            local item = ItemAt(location)
            return item and item.guid
        end,
        GetItemInfoInstant = function(itemID)
            local item = knownItems[itemID]
            if item then
                return item.id, "Armor", "Miscellaneous", item.equipLoc, 134400, 4, 0
            end
        end,
    }

    ClearCursor = function() game.cursor = nil end
    CursorHasItem = function() return game.cursor ~= nil end
    C_PaperDollInfo = {
        CursorCanGoInSlot = function(slot)
            return game.cursor ~= nil and FitsSlot(game.cursor.item, slot)
        end,
    }

    PickupInventoryItem = function(slot)
        local cursor = game.cursor
        if not cursor then
            local item = game.worn[slot]
            if item and not IsWornLocked(slot) then
                game.cursor = { item = item, from = { worn = slot } }
            end
            return
        end
        game.cursor = nil
        local displaced = game.worn[slot]
        if cursor.from.worn == slot or IsWornLocked(slot) or not FitsSlot(cursor.item, slot) then
            return
        end
        if cursor.from.worn and displaced and not FitsSlot(displaced, cursor.from.worn) then
            return
        end
        Request(cursor.from, { worn = slot })
    end

    local function PutCursorInBag(bag)
        local cursor = game.cursor
        local slot = cursor and cursor.from.worn and FirstUnclaimedEmptySlot(bag)
        if slot then
            game.cursor = nil
            Request(cursor.from, { bag = bag, slot = slot })
        end
    end
    PutItemInBackpack = function() PutCursorInBag(BACKPACK_CONTAINER) end
    PutItemInBag = function(containerID) PutCursorInBag(containerID - CONTAINER_BAG_OFFSET) end

    local function FindItem(item)
        for slot, worn in pairs(game.worn) do
            if worn.guid == item.guid then
                return { worn = slot }
            end
        end
        for bag = BACKPACK_CONTAINER, NUM_BAG_SLOTS do
            local entry = game.bags[bag]
            for slot = 1, entry.size do
                if entry.items[slot] and entry.items[slot].guid == item.guid then
                    return { bag = bag, slot = slot }
                end
            end
        end
    end

    local function WearSetItems(set)
        local slots = {}
        for slot in pairs(set.items) do
            table.insert(slots, slot)
        end
        table.sort(slots)
        for _, slot in ipairs(slots) do
            local item = set.items[slot]
            local worn = game.worn[slot]
            local from = not (worn and worn.guid == item.guid) and FindItem(item)
            if from and not game.locks[Key(from)] and not IsWornLocked(slot) then
                Request(from, { worn = slot })
            end
        end
    end

    local function SetIsEquipped(set)
        if not set.items then
            return set.equipped or false
        end
        for slot, item in pairs(set.items) do
            local worn = game.worn[slot]
            if not (set.ignored and set.ignored[slot]) and not (worn and worn.guid == item.guid) then
                return false
            end
        end
        return true
    end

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

    local function NewRegion()
        local region = { shown = true, points = {} }
        function region:Show() self.shown = true end
        function region:Hide() self.shown = false end
        function region:IsShown() return self.shown end
        function region:ClearAllPoints() self.points = {} end
        function region:SetPoint(point, relative, ...)
            if type(relative) ~= "table" then
                relative = nil
            end
            table.insert(self.points, { point = point, relative = relative })
        end
        return region
    end

    -- Core.lua creates the event frame first; later frames are option pages.
    local frame
    CreateFrame = function()
        if frame then
            local page = NewRegion()
            page.scripts = {}
            page.fontStrings = {}
            function page:SetScript(script, handler) self.scripts[script] = handler end
            function page:CreateFontString(_, _, font)
                local text = NewRegion()
                text.font = font
                function text:SetJustifyH() end
                function text:SetFontObject(fontObject) self.font = fontObject end
                function text:SetText(value) self.text = value end
                function text:GetText() return self.text end
                table.insert(self.fontStrings, text)
                return text
            end
            function page:CreateTexture()
                local texture = NewRegion()
                function texture:SetAtlas(atlas) self.atlas = atlas end
                return texture
            end
            return page
        end
        frame = {
            RegisterEvent = function(_, event) game.registered[event] = true end,
            RegisterUnitEvent = function(_, event) game.registered[event] = true end,
            UnregisterEvent = function(_, event) game.registered[event] = nil end,
            SetScript = function(self, _, script) self.script = script end,
        }
        return frame
    end
    GameFontHighlight = "GameFontHighlight"
    GameFontDisable = "GameFontDisable"
    -- Readable stand-ins for the game's color escape codes.
    NORMAL_FONT_COLOR = { WrapTextInColorCode = function(_, text) return text end }
    RED_FONT_COLOR = { WrapTextInColorCode = function(_, text) return "<red>" .. text .. "</red>" end }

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
                return set.name, 0, setID, SetIsEquipped(set), 0, 0, 0, set.lost or 0, 0
            end
        end,
        EquipmentSetContainsLockedItems = function(setID)
            return game.sets[setID].locked or false
        end,
        UseEquipmentSet = function(setID)
            table.insert(game.usedSets, setID)
            local set = game.sets[setID]
            if game.useEquipmentSetResult and set and set.items then
                WearSetItems(set)
            end
            return game.useEquipmentSetResult
        end,
        GetIgnoredSlots = function(setID)
            return CopyFlat(game.sets[setID].ignored or {})
        end,
        GetItemIDs = function(setID)
            local itemIDs = {}
            for slot, item in pairs(game.sets[setID].items or {}) do
                itemIDs[slot] = item.id
            end
            return itemIDs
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
            table.insert(game.subcategories, { name = name, parent = parent })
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
        RegisterCanvasLayoutSubcategory = function(parent, page, name)
            local subcategory = { GetID = function() return CATEGORY_ID + 1 + #game.subcategories end }
            table.insert(game.subcategories, { name = name, parent = parent:GetID(), page = page, id = subcategory.GetID() })
            return subcategory
        end,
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

    function game.Worn(slot)
        local item = game.worn[slot]
        return item and item.guid
    end

    function game.BagGUID(bag, slot)
        local item = game.bags[bag].items[slot]
        return item and item.guid
    end

    function game.Mount()
        game.mounted = true
        game.Fire("PLAYER_MOUNT_DISPLAY_CHANGED")
    end

    function game.Dismount()
        game.mounted = false
        game.Fire("PLAYER_MOUNT_DISPLAY_CHANGED")
    end

    function game.TakeTaxi()
        game.onTaxi = true
        game.Fire("PLAYER_CONTROL_LOST")
    end

    function game.Land()
        game.onTaxi = false
        game.Fire("PLAYER_CONTROL_GAINED")
    end

    function game.LoadBags()
        game.bagsLoaded = true
        game.Fire("BAG_UPDATE_DELAYED")
    end

    -- Completes the changes pending now, or with refuse leaves everything in
    -- place. The locks hold while the equipment events fire.
    function game.CompleteSwaps(refuse)
        local batch = game.pendingSwaps
        game.pendingSwaps = {}
        local changedSlots = {}
        if not refuse then
            for _, change in ipairs(batch) do
                for _, slot in ipairs(Complete(change)) do
                    table.insert(changedSlots, slot)
                end
            end
        end
        for _, slot in ipairs(changedSlots) do
            game.Fire("PLAYER_EQUIPMENT_CHANGED", slot, false)
        end
        for _, change in ipairs(batch) do
            game.locks[Key(change.a)] = nil
            game.locks[Key(change.b)] = nil
        end
        for _ in ipairs(batch) do
            game.Fire("ITEM_UNLOCKED")
        end
    end

    function game.Launcher()
        return game.dataObjects["SpecSwap: Forever"]
    end

    function game.MinimapButton()
        return game.minimapButtons["SpecSwap: Forever"]
    end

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

    -- Shows the About page and returns its lines in the order the anchor
    -- chain places them, so a hidden line left in the chain cuts it short.
    function game.ShowAbout()
        local page = game.subcategories[1].page
        page:Show()
        page.scripts.OnShow(page)
        local lines, current = {}, nil
        for _, text in ipairs(page.fontStrings) do
            if text.text == "Getting started" then
                current = text
            end
        end
        while current do
            table.insert(lines, current.text)
            local nextLine
            for _, text in ipairs(page.fontStrings) do
                if text.shown and text.points[1] and text.points[1].relative == current then
                    nextLine = text
                end
            end
            current = nextLine
        end
        return lines, page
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
