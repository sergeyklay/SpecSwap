local _, ns = ...

local TITLE = ns.Addon.TITLE
local SPECS = ns.Specs.SPECS
local ActiveGroup = ns.Specs.ActiveGroup
local SpecChanges = ns.Status.SpecChanges

local ABOUT_STEPS = {
    "1. Save an equipment set for each spec in the Equipment Manager.",
    "2. Optional: save a second layout in Edit Mode.",
    "3. Optional: keep Carrot on a Stick, riding gloves and boots, and your zone trinkets in your bags.",
    "4. On the " .. TITLE .. " page, pick a set and a layout for each spec, and your mount gear.",
}
local ABOUT_HINT = "Then just change spec. Left-click the minimap button or type /ssf swap."

-- Spacing copies Blizzard's SettingsListTemplate header and SettingsListSectionHeaderTemplate.
local PAGE_INSET = 7
local HEADER_HEIGHT = 50
local SECTION_GAP = 24
local LINE_GAP = 8
local PARAGRAPH_GAP = 16
-- A section header is 45 high with its 16-point title at y=-16, which leaves 13 below it.
local HEADER_GAP = 13

-- Height 0 sizes the atlas to the line, as the game's own inline icons do.
local CREDIT = "Made with |A:delves-scenario-heart-icon:0:0|a for Darq Side of the Moon (" .. LINK_FONT_COLOR:WrapTextInColorCode("www.darqside.org") .. ")"

local function AddText(frame, font)
    local text = frame:CreateFontString(nil, "ARTWORK", font)
    text:SetJustifyH("LEFT")
    return text
end

local function ChangeLine(change)
    local value = change.value
    if change.missing then
        value = RED_FONT_COLOR:WrapTextInColorCode(value .. " (not found)")
    end
    return NORMAL_FONT_COLOR:WrapTextInColorCode(change.label .. ":") .. " " .. value
end

-- Canvas, because Blizzard's vertical layout has no element for plain text.
local function CreateAboutPage()
    local frame = CreateFrame("Frame")
    frame:Hide()

    local title = AddText(frame, "GameFontHighlightHuge")
    title:SetPoint("TOPLEFT", PAGE_INSET, -22)
    title:SetText("About")

    local divider = frame:CreateTexture(nil, "ARTWORK")
    divider:SetAtlas("Options_HorizontalDivider", true)
    divider:SetPoint("TOP", 0, -HEADER_HEIGHT)

    local gettingStarted = AddText(frame, "GameFontHighlightLarge")
    gettingStarted:SetText("Getting started")
    local steps = {}
    for index, step in ipairs(ABOUT_STEPS) do
        steps[index] = AddText(frame, "GameFontHighlight")
        steps[index]:SetText(step)
    end
    local hint = AddText(frame, "GameFontHighlight")
    hint:SetText(ABOUT_HINT)

    -- Anchored to the page, not to the chain above, so it stays at the bottom whatever the specs list.
    -- Addons cannot open a browser (LaunchURL is restricted), so the site is shown in the link color only.
    local credit = AddText(frame, "GameFontHighlight")
    credit:SetPoint("BOTTOMLEFT", PAGE_INSET, 16)
    credit:SetText(CREDIT)

    local specBlocks = {}
    for index, spec in ipairs(SPECS) do
        specBlocks[index] = { spec = spec, header = AddText(frame, "GameFontHighlightLarge"), lines = {} }
    end

    -- Hidden lines would still hold their place in an anchor chain, so the
    -- chain is rebuilt from the shown lines on every refresh.
    local function Refresh()
        local previous
        local function Place(region, gap)
            region:ClearAllPoints()
            if previous then
                region:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -gap)
                region:SetPoint("TOPRIGHT", previous, "BOTTOMRIGHT", 0, -gap)
            else
                region:SetPoint("TOPLEFT", PAGE_INSET, -(HEADER_HEIGHT + 16))
                region:SetPoint("TOPRIGHT", -PAGE_INSET, -(HEADER_HEIGHT + 16))
            end
            region:Show()
            previous = region
        end

        Place(gettingStarted)
        for index, step in ipairs(steps) do
            Place(step, index == 1 and HEADER_GAP or LINE_GAP)
        end
        Place(hint, PARAGRAPH_GAP)

        local active = ActiveGroup()
        for index, block in ipairs(specBlocks) do
            local name = block.spec.name
            block.header:SetText(index == active and name .. " (active)" or name)
            Place(block.header, SECTION_GAP)

            local changes = SpecChanges(block.spec.key)
            local count = math.max(#changes, 1)
            for line = 1, math.max(count, #block.lines) do
                if line > count then
                    block.lines[line]:Hide()
                else
                    local text = block.lines[line] or AddText(frame, "GameFontHighlight")
                    block.lines[line] = text
                    if #changes == 0 then
                        text:SetFontObject(GameFontDisable)
                        text:SetText("Nothing to swap.")
                    else
                        text:SetFontObject(GameFontHighlight)
                        text:SetText(ChangeLine(changes[line]))
                    end
                    Place(text, line == 1 and HEADER_GAP or LINE_GAP)
                end
            end
        end
    end

    frame:SetScript("OnShow", Refresh)
    return frame
end

ns.About = { CreateAboutPage = CreateAboutPage }
