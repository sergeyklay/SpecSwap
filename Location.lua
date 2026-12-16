local _, ns = ...

local function Set(list)
    local set = {}
    for _, value in ipairs(list) do
        set[value] = true
    end
    return set
end

-- IDs, never names, so detection works in every client language. A subzone is an area inside an instance that has no map of its own.
local function Places(places)
    return { instances = Set(places.instances), uiMaps = Set(places.uiMaps), subzones = places.subzones or {} }
end

-- nil means the game cannot say where the player is yet.
local function CurrentPlace()
    local _, instanceType, _, _, _, _, _, instanceID = GetInstanceInfo()
    local subzone = GetSubZoneText()
    if instanceType ~= "none" then
        return { instance = instanceID, subzone = subzone }
    end
    local map = C_Map.GetBestMapForUnit("player")
    if not map then
        return nil
    end
    local maps = {}
    while map and map ~= 0 do
        maps[#maps + 1] = map
        local info = C_Map.GetMapInfo(map)
        map = info and info.parentMapID
    end
    return { maps = maps, subzone = subzone }
end

local function InPlaces(places, place)
    if places.instances[place.instance] then
        return true
    end
    for _, map in ipairs(place.maps or {}) do
        if places.uiMaps[map] then
            return true
        end
    end
    -- Both sides come from the game in the client's language, so the comparison holds in every language.
    for _, subzone in ipairs(places.subzones) do
        if subzone.instance == place.instance and place.subzone ~= ""
            and C_Map.GetAreaInfo(subzone.area) == place.subzone then
            return true
        end
    end
    return false
end

ns.Location = { Places = Places, CurrentPlace = CurrentPlace, InPlaces = InPlaces }
