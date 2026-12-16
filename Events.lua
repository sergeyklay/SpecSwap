local addonName, ns = ...

local OpenDatabase = ns.Database.OpenDatabase
local FollowLayoutRenames = ns.Layouts.FollowLayoutRenames
local SettleNextFrame = ns.Gear.SettleNextFrame
local OnEnteringWorld = ns.Gear.OnEnteringWorld
local OnMountChanged = ns.Gear.OnMountChanged
local OnItemUnlocked = ns.Gear.OnItemUnlocked
local OnBagsUpdated = ns.Gear.OnBagsUpdated
local OnEquipmentSwapFinished = ns.EquipmentSets.OnEquipmentSwapFinished
local FollowEquipmentSetRenames = ns.EquipmentSets.FollowEquipmentSetRenames
local ApplyAutoPush = ns.ActionBars.ApplyAutoPush
local ApplyCurrent = ns.SpecSettings.ApplyCurrent
local OnTalentGroupChanged = ns.SpecSettings.OnTalentGroupChanged
local OnLoginOrReload = ns.SpecSettings.OnLoginOrReload
local OnCombatEnded = ns.SpecSettings.OnCombatEnded
local OnCastStopped = ns.SpecSettings.OnCastStopped
local OnEditModeExit = ns.SpecSettings.OnEditModeExit
local RegisterLauncher = ns.Launcher.RegisterLauncher
local RefreshLauncher = ns.Launcher.RefreshLauncher
local SetupOptions = ns.Options.SetupOptions
local OpenOptions = ns.Options.OpenOptions

local function OnProfileChanged()
    RefreshLauncher()
    ApplyCurrent()
    ApplyAutoPush()
end

local function SettleOnNextFrame()
    SettleNextFrame()
end

local frame = CreateFrame("Frame")

local routes = {
    ADDON_LOADED = {
        handler = function(self, name)
            if name ~= addonName then
                return
            end
            self:UnregisterEvent("ADDON_LOADED")
            ns.db = OpenDatabase()
            ns.db.RegisterCallback(ns, "OnProfileChanged", OnProfileChanged)
            ns.db.RegisterCallback(ns, "OnProfileCopied", OnProfileChanged)
            ns.db.RegisterCallback(ns, "OnProfileReset", OnProfileChanged)
            SetupOptions()
            if EditModeManagerFrame then
                FollowLayoutRenames()
                EventRegistry:RegisterCallback("EditMode.Exit", OnEditModeExit, ns)
            end
            -- Edit Mode layouts arrive after login; apply once they are known.
            self:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
            RegisterLauncher(OpenOptions)
        end,
    },
    PLAYER_ENTERING_WORLD = {
        handler = function(_, isInitialLogin, isReloadingUi)
            if isInitialLogin or isReloadingUi then
                OnLoginOrReload()
                -- A CVar written before the game has loaded them is overwritten by
                -- the loaded value.
                EventUtil.ContinueOnVariablesLoaded(ApplyAutoPush)
            end
            OnEnteringWorld()
        end,
    },
    EDIT_MODE_LAYOUTS_UPDATED = {
        handler = function(self)
            self:UnregisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
            -- Let Blizzard's own handler for this event finish first.
            C_Timer.After(0, ApplyCurrent)
        end,
        afterLoad = true,
    },
    ACTIVE_TALENT_GROUP_CHANGED = {
        handler = function()
            OnTalentGroupChanged()
        end,
    },
    EQUIPMENT_SWAP_FINISHED = {
        handler = function(_, completed, setID)
            OnEquipmentSwapFinished(completed, setID)
        end,
    },
    EQUIPMENT_SETS_CHANGED = {
        handler = function()
            if ns.db then
                FollowEquipmentSetRenames()
            end
        end,
    },
    UNIT_SPELLCAST_STOP = {
        handler = function()
            OnCastStopped()
        end,
        unit = "player",
    },
    PLAYER_REGEN_ENABLED = {
        handler = function()
            OnCombatEnded()
        end,
    },
    PLAYER_MOUNT_DISPLAY_CHANGED = {
        handler = function()
            OnMountChanged()
        end,
    },
    ITEM_UNLOCKED = {
        handler = function()
            OnItemUnlocked()
        end,
    },
    BAG_UPDATE_DELAYED = {
        handler = function()
            OnBagsUpdated()
        end,
    },
    UNIT_SPELLCAST_CHANNEL_STOP = { handler = SettleOnNextFrame, unit = "player" },
    PLAYER_ALIVE = { handler = SettleOnNextFrame },
    PLAYER_UNGHOST = { handler = SettleOnNextFrame },
    PLAYER_CONTROL_LOST = { handler = SettleOnNextFrame },
    PLAYER_CONTROL_GAINED = { handler = SettleOnNextFrame },
    ZONE_CHANGED = { handler = SettleOnNextFrame },
    ZONE_CHANGED_INDOORS = { handler = SettleOnNextFrame },
    ZONE_CHANGED_NEW_AREA = { handler = SettleOnNextFrame },
}

for event, route in pairs(routes) do
    if not route.afterLoad then
        if route.unit then
            frame:RegisterUnitEvent(event, route.unit)
        else
            frame:RegisterEvent(event)
        end
    end
end

frame:SetScript("OnEvent", function(self, event, ...)
    routes[event].handler(self, ...)
end)
