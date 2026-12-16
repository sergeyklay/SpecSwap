local _, ns = ...

local RequestSwitch = ns.Specs.RequestSwitch
local OtherGroup = ns.Specs.OtherGroup
local ApplyNow = ns.SpecSettings.ApplyNow
local PrintStatus = ns.Status.PrintStatus
local OpenOptions = ns.Options.OpenOptions

SLASH_SPECSWAPFOREVER1 = "/ssf"
SlashCmdList.SPECSWAPFOREVER = function(message)
    message = strtrim(message or ""):lower()
    if message == "apply" then
        ApplyNow()
    elseif message == "status" then
        PrintStatus()
    elseif message == "swap" then
        RequestSwitch(OtherGroup())
    elseif message == "primary" or message == "1" then
        RequestSwitch(1)
    elseif message == "secondary" or message == "2" then
        RequestSwitch(2)
    else
        OpenOptions()
    end
end
