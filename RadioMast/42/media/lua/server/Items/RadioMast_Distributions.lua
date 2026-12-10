if isClient() then return end

-- Radio Tower: world loot. A ready-made Radio Tower Kit turns up, rarely, where radio and
-- electronics equipment is kept: ham radio shops, army electronics storage, radio factories,
-- electronics crates, control rooms and engineers' or electricians' tool shelves.
-- The sandbox option Radio Tower > "Kit loot multiplier" scales every weight (0 = never found).
-- Same two-step pattern as other Build 42 mods: weights are written at the pre-merge event with
-- multiplier 1 (sandbox options are not readable yet), then rewritten once the world's real
-- sandbox values are known. Weights are absolute, so applying twice never compounds.
require "Items/ProceduralDistributions"
require "RadioMast_Config"

local KIT = "RadioMast.RadioMastKit"

-- list name (vanilla ProceduralDistributions) -> weight. For scale, a vanilla ham radio is 1
-- in army electronics storage and 20 to 100 in a ham radio shop.
local LISTS = {
    ElectronicStoreHAMRadio = 1.0,
    ArmyStorageElectronics = 0.5,
    RadioFactoryComponents = 0.5,
    ControlRoomCounter = 0.5,
    EngineerTools = 0.3,
    ElectricianTools = 0.2,
    CrateElectronics = 0.2,
    ElectronicStoreMisc = 0.2,
    ArmyBunkerStorage = 0.1,
    ArmyHangarTools = 0.1,
    SecurityStorage = 0.1,
}

-- returns true if anything changed
local function apply(multiplier)
    local changed = false
    for name, weight in pairs(LISTS) do
        local list = ProceduralDistributions.list[name]
        if list and list.items then
            local items, index = list.items, nil
            for i = 1, #items, 2 do
                if items[i] == KIT then index = i; break end
            end
            local target = weight * multiplier
            if target <= 0 then
                -- 0 = never found: leave no zero-weight entry behind
                if index then
                    table.remove(items, index + 1)
                    table.remove(items, index)
                    changed = true
                end
            elseif index then
                if items[index + 1] ~= target then
                    items[index + 1] = target
                    changed = true
                end
            else
                table.insert(items, KIT)
                table.insert(items, target)
                changed = true
            end
        end
    end
    return changed
end

local function onPreDistributionMerge()
    apply(1)
end

local function onInitGlobalModData()
    local multiplier = RadioMast.opt("KitLoot")
    if apply(multiplier) and ItemPickerJava and ItemPickerJava.Parse then
        -- Parse rereads the tables without resetting vanilla sandbox loot factors
        ItemPickerJava.Parse()
        print("[RadioMast] Radio Tower Kit loot multiplier applied: x" .. tostring(multiplier))
    end
end

Events.OnPreDistributionMerge.Add(onPreDistributionMerge)
Events.OnInitGlobalModData.Add(onInitGlobalModData)
