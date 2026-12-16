local _, ns = ...

local CVAR_AUTO_PUSH = ns.CVars.CVAR_AUTO_PUSH
local SetCVarIfChanged = ns.CVars.SetCVarIfChanged

-- The mark records that SpecSwap wrote the 0, so a cleared checkbox restores
-- only what it changed and leaves a 0 the player set by console alone.
local function ApplyAutoPush()
    if ns.db.profile.blockAutoPush then
        SetCVarIfChanged(CVAR_AUTO_PUSH, false)
        ns.db.char.autoPushTurnedOff = true
    elseif ns.db.char.autoPushTurnedOff then
        SetCVarIfChanged(CVAR_AUTO_PUSH, true)
        ns.db.char.autoPushTurnedOff = false
    end
end

local function SetAutoPushBlocked(blocked)
    ns.db.profile.blockAutoPush = blocked
    ApplyAutoPush()
end

ns.ActionBars = { ApplyAutoPush = ApplyAutoPush, SetAutoPushBlocked = SetAutoPushBlocked }
