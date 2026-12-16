local _, ns = ...

local Print = ns.Addon.Print

-- Blizzard's own UI reads these, so changing one shows or hides its frame at once.
local CVAR_COOLDOWN_MANAGER = "cooldownViewerEnabled"
local CVAR_RESOURCE_DISPLAY = "nameplateShowSelf"
local CVAR_AUTO_PUSH = "AutoPushSpellToActionBar"

local function SetCVarIfChanged(name, enabled)
    local current = C_CVar.GetCVar(name)
    if current == nil then
        Print("unknown setting " .. name .. ", skipped.")
        return
    end
    local wanted = enabled and "1" or "0"
    if current ~= wanted then
        C_CVar.SetCVar(name, wanted)
    end
end

ns.CVars = {
    CVAR_COOLDOWN_MANAGER = CVAR_COOLDOWN_MANAGER,
    CVAR_RESOURCE_DISPLAY = CVAR_RESOURCE_DISPLAY,
    CVAR_AUTO_PUSH = CVAR_AUTO_PUSH,
    SetCVarIfChanged = SetCVarIfChanged,
}
