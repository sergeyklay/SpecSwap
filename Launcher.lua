local addonName, ns = ...

local TITLE = ns.Addon.TITLE
local SPEC_NAMES = ns.Specs.SPEC_NAMES
local ActiveGroup = ns.Specs.ActiveGroup
local OtherGroup = ns.Specs.OtherGroup
local RequestSwitch = ns.Specs.RequestSwitch

local openOptions

local function OnLauncherClick(_, buttonName)
    if buttonName == "RightButton" then
        openOptions()
    else
        RequestSwitch(OtherGroup())
    end
end

local function OnLauncherTooltip(tooltip)
    tooltip:SetText(TITLE)
    tooltip:AddLine("Active spec: " .. SPEC_NAMES[ActiveGroup()])
    tooltip:AddLine("Left-click: switch to " .. SPEC_NAMES[OtherGroup()])
    tooltip:AddLine("Right-click: open options")
end

-- LibDBIcon reads and writes the table it is given: hide, minimapPos and
-- showInCompartment. The minimap button and the AddOns menu entry both come
-- from this one registration.
local function RegisterLauncher(open)
    openOptions = open
    local launcher = LibStub("LibDataBroker-1.1"):NewDataObject(TITLE, {
        type = "launcher",
        icon = C_AddOns.GetAddOnMetadata(addonName, "IconTexture"),
        OnClick = OnLauncherClick,
        OnTooltipShow = OnLauncherTooltip,
    })
    LibStub("LibDBIcon-1.0"):Register(TITLE, launcher, ns.db.profile.minimap)
end

-- LibDBIcon's Show and Hide leave the saved value to the caller.
local function SetMinimapButtonShown(shown)
    ns.db.profile.minimap.hide = not shown
    local icon = LibStub("LibDBIcon-1.0")
    if shown then
        icon:Show(TITLE)
    else
        icon:Hide(TITLE)
    end
end

-- Removing the entry makes LibDBIcon store nil, which AceDB fills with the
-- default true at the next load, so the value is written back as false.
local function SetInAddOnsMenu(shown)
    local icon = LibStub("LibDBIcon-1.0")
    if shown then
        icon:AddButtonToCompartment(TITLE)
    else
        icon:RemoveButtonFromCompartment(TITLE)
    end
    ns.db.profile.minimap.showInCompartment = shown
end

-- Another profile means another table, which the button must be pointed at
-- first so that its later writes land in the active profile. Refresh leaves
-- the AddOns menu entry alone.
local function RefreshLauncher()
    local settings = ns.db.profile.minimap
    LibStub("LibDBIcon-1.0"):Refresh(TITLE, settings)
    SetInAddOnsMenu(settings.showInCompartment)
end

ns.Launcher = {
    RegisterLauncher = RegisterLauncher,
    SetMinimapButtonShown = SetMinimapButtonShown,
    SetInAddOnsMenu = SetInAddOnsMenu,
    RefreshLauncher = RefreshLauncher,
}
