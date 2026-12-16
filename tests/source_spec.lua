local Wow = dofile("tests/wow.lua")

local function ReadFile(file)
    local handle = assert(io.open(file, "r"))
    local source = handle:read("*a")
    handle:close()
    return source
end

local function Sources()
    local sources = {}
    for _, file in ipairs(Wow.AddonFiles()) do
        sources[#sources + 1] = { file = file, text = ReadFile(file) }
    end
    assert.is_true(#sources > 0, "SpecSwapForever.toc lists no Lua file")
    return sources
end

local function Lines(text)
    local lines = {}
    for line in (text .. "\n"):gmatch("(.-)\n") do
        lines[#lines + 1] = line
    end
    return lines
end

after_each(function()
    Wow.Unload()
end)

describe("the addon source", function()
    local function OwnerOf(line)
        return line:match("^local function ([%w_]+)") or line:match("^function ([%w_.]+)")
            or line:match("^(ns%.[%w_]+) = {") or line:match("^local (routes) = {") or line
    end

    local function MatchesWithOwner(pattern)
        local found = {}
        for _, source in ipairs(Sources()) do
            local owner
            for _, line in ipairs(Lines(source.text)) do
                if line:find("^%S") and not line:find("^end") and not line:find("^%-%-") and not line:find("^[})]") then
                    owner = OwnerOf(line)
                end
                for _ in line:gmatch(pattern) do
                    table.insert(found, { file = source.file, owner = owner, line = line })
                end
            end
        end
        return found
    end

    local function Owners(matches)
        local owners = {}
        for _, match in ipairs(matches) do
            table.insert(owners, match.file .. ":" .. match.owner)
        end
        return owners
    end

    local function ContainsInEvery(names, exempt)
        for _, source in ipairs(Sources()) do
            if source.file ~= exempt then
                for _, name in ipairs(names) do
                    assert.is_nil(source.text:find(name, 1, true), name .. " appears in " .. source.file)
                end
            end
        end
    end

    it("names ApplyAutoPush only at its definition and at the places that may call it", function()
        local matches = MatchesWithOwner("%f[%w_]ApplyAutoPush%f[^%w_]")

        assert.are.same({
            "ActionBars.lua:ApplyAutoPush",
            "ActionBars.lua:SetAutoPushBlocked",
            "ActionBars.lua:ns.ActionBars", -- the key and the value of the export entry
            "ActionBars.lua:ns.ActionBars",
            "Events.lua:local ApplyAutoPush = ns.ActionBars.ApplyAutoPush", -- the local and the member
            "Events.lua:local ApplyAutoPush = ns.ActionBars.ApplyAutoPush",
            "Events.lua:OnProfileChanged",
            "Events.lua:routes",
        }, Owners(matches))
        assert.is_truthy(matches[#matches].line:find("EventUtil.ContinueOnVariablesLoaded(ApplyAutoPush)", 1, true))
    end)

    it("calls C_CVar.SetCVar only inside SetCVarIfChanged", function()
        local matches = MatchesWithOwner("C_CVar%.SetCVar%f[^%w_]")

        assert.are.same({ "CVars.lua:SetCVarIfChanged" }, Owners(matches))
    end)

    local function Callers(name)
        local callers = {}
        for _, match in ipairs(MatchesWithOwner("%f[%w_]" .. name .. "%f[^%w_]")) do
            local isOwnDefinition = match.file == "Gear.lua" and match.owner == name
            if not isOwnDefinition then
                callers[#callers + 1] = match
            end
        end
        return callers
    end

    local function OnlyIn(allowed, callers)
        assert.is_true(#callers > 0)
        for _, caller in ipairs(callers) do
            local site = caller.file .. ":" .. tostring(caller.owner)
            assert.is_true(caller.file == "Gear.lua" and allowed[caller.owner] == true, "called from " .. site)
        end
    end

    for _, name in ipairs({ "PickupInventoryItem", "C_Container%.PickupContainerItem", "PutItemInBackpack",
        "PutItemInBag" }) do
        it("calls " .. name:gsub("%%", "") .. " only inside Equip and TakeOff", function()
            OnlyIn({ Equip = true, TakeOff = true }, Callers(name))
        end)
    end

    it("calls Equip and TakeOff only inside PutOn and PutBack", function()
        OnlyIn({ PutOn = true, PutBack = true }, Callers("Equip"))
        OnlyIn({ PutBack = true }, Callers("TakeOff"))
    end)

    it("calls PutOn and PutBack only inside SettleGear", function()
        OnlyIn({ SettleGear = true }, Callers("PutOn"))
        OnlyIn({ SettleGear = true }, Callers("PutBack"))
    end)

    it("registers UNIT_SPELLCAST_CHANNEL_STOP for the player only", function()
        local game = Wow.Load()

        assert.is_true(game.registered.UNIT_SPELLCAST_CHANNEL_STOP)
        assert.are.equal("player", game.registeredUnits.UNIT_SPELLCAST_CHANNEL_STOP)
    end)

    it("V-20 registers the three zone events", function()
        local game = Wow.Load()

        for _, event in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA" }) do
            assert.is_true(game.registered[event], event .. " is not registered")
        end
    end)

    it("V-20 reads no zone name from the game", function()
        ContainsInEvery({ "GetZoneText", "GetRealZoneText", "GetMinimapZoneText" })
    end)

    it("V-20 holds no place name to compare a text with", function()
        ContainsInEvery({ "Plaguelands", "Stratholme", "Scholomance", "Ironforge", "Undercity", "Tirisfal",
            "Hyjal", "Barrow Deeps", "Verdant Labyrinth", "Undergrove" }, "Options.lua")
    end)

    it("V-20 keeps zoneRecords and zoneHolds in the character table", function()
        for _, name in ipairs({ "zoneRecords", "zoneHolds" }) do
            local matches = MatchesWithOwner("%f[%w_]" .. name .. "%f[^%w_]")
            assert.is_true(#matches > 0)
            for _, match in ipairs(matches) do
                local inCharTable = match.line:find("ns.db.char." .. name, 1, true)
                local isDefault = match.file == "Database.lua" and match.line:find("^%s+" .. name .. " = {},$")
                assert.is_truthy(inCharTable or isDefault, match.file .. ": " .. match.line)
            end
        end
    end)

    it("never writes an equipment set or calls C_Item.EquipItemByName", function()
        ContainsInEvery({ "SaveEquipmentSet", "ModifyEquipmentSet", "CreateEquipmentSet",
            "DeleteEquipmentSet", "IgnoreSlotForSave", "UnignoreSlotForSave", "ClearIgnoredSlotsForSave",
            "AssignSpecToEquipmentSet", "UnassignEquipmentSetSpec", "EquipItemByName" })
    end)
end)

describe("the addon structure", function()
    local IMPORT = "^local ([%w_]+) = ns%.([%w_]+)%.([%w_]+)$"
    local STANDALONE = { Commands = true, Events = true }

    local function BaseName(file)
        return (file:gsub("%.lua$", ""))
    end

    local function FirstStatement(lines)
        for index, line in ipairs(lines) do
            if not line:find("^%s*$") and not line:find("^%-%-") then
                return index
            end
        end
    end

    -- The imports are the block of import lines after the M-2 line; blank lines may sit between them.
    local function ParsedFiles()
        local parsed = {}
        for position, source in ipairs(Sources()) do
            local lines = Lines(source.text)
            local first = FirstStatement(lines)
            local file = { file = source.file, base = BaseName(source.file), position = position, lines = lines,
                first = first, imports = {}, importLines = {} }
            local index = first and first + 1 or 0
            while lines[index] and (lines[index]:find("^%s*$") or lines[index]:find(IMPORT)) do
                local name, module, member = lines[index]:match(IMPORT)
                if name then
                    file.importLines[index] = true
                    table.insert(file.imports, { name = name, module = module, member = member, index = index })
                end
                index = index + 1
            end
            parsed[#parsed + 1] = file
        end
        return parsed
    end

    local function AssignedMembers(lines)
        local members = {}
        for _, line in ipairs(lines) do
            for member in (line .. " "):gmatch("%f[%w_]ns%.([%w_]+)%s*=[^=]") do
                members[#members + 1] = member
            end
            for member in line:gmatch("function%s+ns[.:]([%w_]+)%s*%(") do
                members[#members + 1] = member
            end
        end
        return members
    end

    it("builds one module table per file and assigns no other ns member (ST-1)", function()
        for _, file in ipairs(ParsedFiles()) do
            local tables = 0
            for _, line in ipairs(file.lines) do
                if line:find("^ns%." .. file.base .. " = {") then
                    tables = tables + 1
                end
            end
            local expectedTables = STANDALONE[file.base] and 0 or 1
            assert.are.equal(expectedTables, tables, file.file .. ": lines starting with ns." .. file.base .. " = {")

            local expectedMembers = {}
            if file.base == "Events" then
                expectedMembers = { "db" }
            elseif not STANDALONE[file.base] then
                expectedMembers = { file.base }
            end
            assert.are.same(expectedMembers, AssignedMembers(file.lines), file.file .. ": assigned ns members")
        end
    end)

    it("reaches other modules only through imports after the first statement (ST-2)", function()
        local game = Wow.Load({ class = "DRUID" })
        local files = ParsedFiles()
        local positionOf = {}
        for _, file in ipairs(files) do
            positionOf[file.base] = file.position
        end

        local imported = 0
        for _, file in ipairs(files) do
            local first = file.lines[file.first]
            assert.is_true(first == "local addonName, ns = ..." or first == "local _, ns = ...",
                file.file .. ": the first statement is " .. tostring(first))
            if first == "local _, ns = ..." then
                local usesAddonName = table.concat(file.lines, "\n"):find("%f[%w_]addonName%f[^%w_]")
                assert.is_nil(usesAddonName, file.file .. " names addonName after `local _, ns = ...`")
            end

            for index, line in ipairs(file.lines) do
                local site = file.file .. ":" .. index
                assert.is_nil(line:find("%f[%w_]ns%["), site .. ": ns indexed by brackets")
                local isImport = file.importLines[index] == true
                local isModuleTable = line:find("^ns%." .. file.base .. " = {") ~= nil
                for member in line:gmatch("%f[%w_]ns%.([%w_]+)") do
                    if member ~= "db" then
                        assert.is_true(isImport or isModuleTable,
                            site .. ": ns." .. member .. " read outside the import block: " .. line)
                    end
                end
            end

            for _, import in ipairs(file.imports) do
                imported = imported + 1
                local where = file.file .. ":" .. import.index .. ": ns." .. import.module .. "." .. import.member
                assert.are.equal(import.member, import.name, where .. " is imported under another name")
                assert.is_true((positionOf[import.module] or math.huge) < file.position,
                    where .. " is not from an earlier file in the .toc")
                assert.is_table(game.ns[import.module], where .. ": no such module after load")
                assert.is_not_nil(game.ns[import.module][import.member], where .. ": the module exports no such member")
            end
        end
        assert.is_true(imported > 0, "no import was found")
    end)

    it("exports every name once and has another file import it (ST-3)", function()
        local game = Wow.Load({ class = "DRUID" })
        local importedBy = {}
        for _, file in ipairs(ParsedFiles()) do
            for _, import in ipairs(file.imports) do
                local key = import.module .. "." .. import.member
                importedBy[key] = importedBy[key] or {}
                importedBy[key][file.base] = true
            end
        end

        local owners, duplicates, unimported, exported = {}, {}, {}, 0
        for module, exports in pairs(game.ns) do
            for name in pairs(type(exports) == "table" and exports or {}) do
                exported = exported + 1
                if owners[name] then
                    duplicates[#duplicates + 1] = name .. " in " .. owners[name] .. " and " .. module
                end
                owners[name] = module
                local others = false
                for importer in pairs(importedBy[module .. "." .. name] or {}) do
                    others = others or importer ~= module
                end
                if not others then
                    unimported[#unimported + 1] = module .. "." .. name
                end
            end
        end
        table.sort(duplicates)
        table.sort(unimported)

        assert.is_true(exported > 0, "no module exports anything")
        assert.are.same({}, duplicates, "exported names that are not unique")
        assert.are.same({}, unimported, "exports that no other file imports")
    end)

    it("leaves exactly the modules of the .toc on the namespace (ST-4)", function()
        local game = Wow.Load()

        local expected = {}
        for _, file in ipairs(ParsedFiles()) do
            if not STANDALONE[file.base] then
                expected[#expected + 1] = file.base
            end
        end
        local actual = {}
        for module in pairs(game.ns) do
            actual[#actual + 1] = module
        end
        table.sort(expected)
        table.sort(actual)

        assert.are.same(expected, actual)
        assert.is_nil(game.ns.Commands)
        assert.is_nil(game.ns.Events)
    end)

    local V4_GLOBALS = {
     "BACKPACK_CONTAINER", "CONTAINER_BAG_OFFSET", "C_AddOns", "C_CVar", "C_Container", "C_EditMode",
     "C_EquipmentSet", "C_Item", "C_Map", "C_PaperDollInfo", "C_SpecializationInfo", "C_Timer", "ClearCursor",
     "CreateFrame", "CreateSettingsButtonInitializer", "CreateSettingsListSectionHeaderInitializer",
     "CursorHasItem", "ERR_CLIENT_LOCKED_OUT", "EditModeManagerFrame", "EventRegistry", "EventUtil",
     "GameFontDisable", "GameFontHighlight", "GetInstanceInfo", "GetInventoryItemID", "GetInventoryItemLink",
     "GetNumSpecGroups", "GetSubZoneText", "INVSLOT_FEET", "INVSLOT_HAND", "INVSLOT_TRINKET1",
     "INVSLOT_TRINKET2", "InCombatLockdown", "IsInventoryItemLocked", "IsMounted", "ItemLocation",
     "LINK_FONT_COLOR", "LibStub", "NORMAL_FONT_COLOR", "NUM_BAG_SLOTS", "PickupInventoryItem",
     "PutItemInBackpack", "PutItemInBag", "RED_FONT_COLOR", "Settings", "SlashCmdList", "UnitAffectingCombat",
     "UnitCastingInfo", "UnitChannelInfo", "UnitClass", "UnitFactionGroup", "UnitIsDeadOrGhost", "UnitOnTaxi",
     "hooksecurefunc", "ipairs", "math", "next", "pairs", "print", "select", "strtrim", "table", "tonumber",
    }
    local ONLY_WRITTEN_GLOBAL = "SLASH_SPECSWAPFOREVER1"

    local function LuacBannerIsLua51()
        local opened, pipe = pcall(io.popen, "luac -v 2>&1")
        if not opened or not pipe then
            return false
        end
        local banner = pipe:read("*a")
        pipe:close()
        return banner:find("^Lua 5%.1") ~= nil
    end

    local function GlobalsOf(file)
        local pipe = assert(io.popen("luac -l -p '" .. file .. "' 2>&1"))
        local listing = pipe:read("*a")
        pipe:close()
        assert.is_truthy(listing:find("^%s*main <"), "luac printed no listing for " .. file .. ": " .. listing)

        local reads, writes = {}, {}
        for _, line in ipairs(Lines(listing)) do
            local name = line:match("; (.+)$")
            if name and line:find("%sGETGLOBAL%s") then
                reads[name] = true
            elseif name and line:find("%sSETGLOBAL%s") then
                writes[name] = true
            end
        end
        return reads, writes
    end

    it("reads and writes only the globals of the addon (ST-5)", function()
        assert.is_true(LuacBannerIsLua51(), "ST-5 needs luac for Lua 5.1 on PATH: `luac -v` must report Lua 5.1")

        local allowed = {}
        for _, name in ipairs(V4_GLOBALS) do
            allowed[name] = true
        end
        local problems, readBy, written = {}, {}, {}
        for _, file in ipairs(Wow.AddonFiles()) do
            local reads, writes = GlobalsOf(file)
            for name in pairs(reads) do
                readBy[name] = readBy[name] or file
                if not allowed[name] then
                    problems[#problems + 1] = file .. " reads the global " .. name
                end
            end
            for name in pairs(writes) do
                written[name] = true
                if name ~= ONLY_WRITTEN_GLOBAL then
                    problems[#problems + 1] = file .. " writes the global " .. name
                end
            end
        end
        for _, name in ipairs(V4_GLOBALS) do
            if not readBy[name] then
                problems[#problems + 1] = "no file reads the global " .. name
            end
        end
        if not written[ONLY_WRITTEN_GLOBAL] then
            problems[#problems + 1] = "no file writes the global " .. ONLY_WRITTEN_GLOBAL
        end
        table.sort(problems)

        assert.are.same({}, problems)
    end)
end)
