require "TimedActions/ISBaseTimedAction"
require "ISUI/ISTextBox"
require "RadioMast_Config"

-- Building a tower from its kit, and repairing a worn one.

-- ---------------------------------------------------------------- build

ISPlaceRadioMast = ISBaseTimedAction:derive("ISPlaceRadioMast")

local function footprintClear(sq)
    local x, y, z = sq:getX(), sq:getY(), sq:getZ()
    for dx = RadioMast.FOOTPRINT_FROM, RadioMast.FOOTPRINT_TO do
        for dy = RadioMast.FOOTPRINT_FROM, RadioMast.FOOTPRINT_TO do
            local s = getCell():getGridSquare(x + dx, y + dy, z)
            if not s or not s:isOutside() or s:getRoom() then return false end
        end
    end
    return true
end

function ISPlaceRadioMast:isValid()
    return self.character:getInventory():containsTypeRecurse("RadioMast.RadioMastKit")
        and self.square:isOutside()
end

function ISPlaceRadioMast:start()
    self:setActionAnim("Loot")
end

function ISPlaceRadioMast:perform()
    sendClientCommand(self.character, "RadioMast", "place",
        { x = self.square:getX(), y = self.square:getY(), z = self.square:getZ(), name = self.name })
    ISBaseTimedAction.perform(self)
end

function ISPlaceRadioMast:new(character, square, name)
    local o = ISBaseTimedAction.new(self, character)
    o.square = square
    o.name = name
    o.maxTime = 600
    o.stopOnWalk = true
    o.stopOnRun = true
    return o
end

local function onFillInventory(playerNum, context, items)
    local player = getSpecificPlayer(playerNum)
    for _, entry in ipairs(items) do
        local it = entry
        if not instanceof(entry, "InventoryItem") then it = entry.items and entry.items[1] end
        if it and it:getFullType() == "RadioMast.RadioMastKit" then
            context:addOption(getText("ContextMenu_RadioMast_Build"), player, function(p)
                local sq = p:getSquare()
                if not sq or not footprintClear(sq) then
                    p:Say(getText("IGUI_RadioMast_NeedSpace"))
                    return
                end
                -- the builder names the tower; the name is all other factions ever see of it
                local modal = ISTextBox:new(getCore():getScreenWidth() / 2 - 160, getCore():getScreenHeight() / 2 - 60,
                    320, 120, getText("IGUI_RadioMast_NamePrompt"), "", nil, function(_, button)
                        if button.internal ~= "OK" then return end
                        local name = button.parent.entry:getText():gsub("^%s+", ""):gsub("%s+$", "")
                        if name == "" then p:Say(getText("IGUI_RadioMast_NeedName")) return end
                        ISTimedActionQueue.add(ISPlaceRadioMast:new(p, sq, string.sub(name, 1, 24)))
                    end, playerNum)
                modal:initialise()
                modal:addToUIManager()
            end)
            return
        end
    end
end

Events.OnFillInventoryObjectContextMenu.Add(onFillInventory)

-- ---------------------------------------------------------------- repair

ISRepairRadioTower = ISBaseTimedAction:derive("ISRepairRadioTower")

function ISRepairRadioTower:isValid()
    return true
end

function ISRepairRadioTower:start()
    self:setActionAnim("Loot")
end

function ISRepairRadioTower:perform()
    sendClientCommand(self.character, "RadioMast", "repair", { key = self.key })
    ISBaseTimedAction.perform(self)
end

function ISRepairRadioTower:new(character, key)
    local o = ISBaseTimedAction.new(self, character)
    o.key = key
    o.maxTime = 200
    o.stopOnWalk = true
    o.stopOnRun = true
    return o
end
