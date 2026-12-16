local _, ns = ...

local Print = ns.Addon.Print

local SPECS = {
    { key = "primary", name = "Primary Spec" },
    { key = "secondary", name = "Secondary Spec" },
}

local SPEC_KEYS = {}
local SPEC_NAMES = {}
for group, spec in ipairs(SPECS) do
    SPEC_KEYS[group] = spec.key
    SPEC_NAMES[group] = spec.name
end

local function ActiveGroup()
    return C_SpecializationInfo.GetActiveSpecGroup()
end

local function OtherGroup()
    return 3 - ActiveGroup()
end

local function SwitchRefusal(group)
    if group == 2 and not (GetNumSpecGroups() > 1) then
        return "you don't have a Secondary Spec."
    end
    if group == ActiveGroup() then
        return SPEC_NAMES[group] .. " is already active."
    end
    if InCombatLockdown() then
        return "can't switch spec in combat."
    end
end

local function RequestSwitch(group)
    local refusal = SwitchRefusal(group)
    if refusal then
        Print(refusal)
        return
    end
    C_SpecializationInfo.SetActiveSpecGroup(group)
end

ns.Specs = {
    SPECS = SPECS,
    SPEC_KEYS = SPEC_KEYS,
    SPEC_NAMES = SPEC_NAMES,
    ActiveGroup = ActiveGroup,
    OtherGroup = OtherGroup,
    RequestSwitch = RequestSwitch,
}
