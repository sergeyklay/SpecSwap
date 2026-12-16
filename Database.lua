local _, ns = ...

local SPEC_KEYS = ns.Specs.SPEC_KEYS

local defaults = {
    profile = {
        equipmentSet = {},
        layout = {},
        cooldownManager = {},
        resourceDisplay = {},
        sealSlot = {},
        forestSlot = {},
        minimap = { hide = false, showInCompartment = true },
        blockAutoPush = false,
        ridingGear = false,
    },
    char = {
        knownSets = {},
        autoPushTurnedOff = false,
        mountRecords = {},
        zoneRecords = {},
        zoneHolds = {},
    },
}

-- Up to 1.2.1 each feature had an on/off switch. AceDB does not save a
-- value equal to its default, so a feature that was off has no "enabled"
-- key and cannot be told apart from the current format without this mark.
local SETTINGS_VERSION = 2
local SWITCHED_FEATURES = { "equipmentSet", "layout", "cooldownManager", "resourceDisplay" }

local function MigrateSettings(db)
    if (db.global.settingsVersion or 1) >= SETTINGS_VERSION then
        return
    end
    for _, profile in pairs(db.profiles) do
        for _, featureKey in ipairs(SWITCHED_FEATURES) do
            local feature = profile[featureKey]
            if feature then
                if feature.enabled ~= true then
                    for _, specKey in ipairs(SPEC_KEYS) do
                        feature[specKey] = nil
                    end
                end
                feature.enabled = nil
            end
        end
    end
    db.global.settingsVersion = SETTINGS_VERSION
end

local function OpenDatabase()
    local db = LibStub("AceDB-3.0"):New("SpecSwapForeverDB", defaults)
    MigrateSettings(db)
    return db
end

ns.Database = { OpenDatabase = OpenDatabase }
