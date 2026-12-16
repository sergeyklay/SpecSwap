local _, ns = ...

local Print = ns.Addon.Print
local SPEC_KEYS = ns.Specs.SPEC_KEYS

local layoutAfterEditMode

-- Edit Mode keeps the preset layouts first and the saved ones after them;
-- C_EditMode.SetActiveLayout takes an index into that combined list.
local function GetLayoutList()
    if EditModeManagerFrame and EditModeManagerFrame.layoutInfo then
        return EditModeManagerFrame:GetLayouts()
    end
end

local function GetLayoutNames()
    local names = {}
    for _, layout in ipairs(GetLayoutList() or {}) do
        if layout.layoutName then
            names[#names + 1] = layout.layoutName
        end
    end
    return names
end

local function LayoutExists(layoutName)
    for _, name in ipairs(GetLayoutNames()) do
        if name == layoutName then
            return true
        end
    end
    return false
end

local function ActivateLayout(layoutName)
    local layouts = GetLayoutList()
    if not layouts then
        return
    end
    if EditModeManagerFrame:IsEditModeActive() then
        layoutAfterEditMode = true
        return
    end
    for index, layout in ipairs(layouts) do
        if layout.layoutName == layoutName then
            -- Ask the client: the frame's copy lags behind it during a spec change.
            if index ~= C_EditMode.GetLayouts().activeLayout then
                C_EditMode.SetActiveLayout(index)
            end
            return
        end
    end
    Print(('Edit Mode layout "%s" not found.'):format(layoutName))
end

local function ReplaceLayoutName(oldName, newName)
    local names = ns.db.profile.layout
    for _, specKey in ipairs(SPEC_KEYS) do
        if names[specKey] == oldName then
            names[specKey] = newName
        end
    end
end

-- Blizzard renames a layout only through its rename dialog, which is opened
-- with the old name.
local function FollowLayoutRenames()
    local renaming
    hooksecurefunc(EditModeManagerFrame, "ShowRenameLayoutDialog", function(_, _, layoutInfo)
        renaming = layoutInfo and layoutInfo.layoutName
    end)
    hooksecurefunc(EditModeManagerFrame, "RenameLayout", function(_, layoutIndex, newName)
        local layout = EditModeManagerFrame:GetLayouts()[layoutIndex]
        if renaming and layout and layout.layoutName == newName then
            ReplaceLayoutName(renaming, newName)
        end
        renaming = nil
    end)
end

local function TakeLayoutAfterEditMode()
    local pending = layoutAfterEditMode
    layoutAfterEditMode = nil
    return pending
end

ns.Layouts = {
    GetLayoutNames = GetLayoutNames,
    LayoutExists = LayoutExists,
    ActivateLayout = ActivateLayout,
    FollowLayoutRenames = FollowLayoutRenames,
    TakeLayoutAfterEditMode = TakeLayoutAfterEditMode,
}
