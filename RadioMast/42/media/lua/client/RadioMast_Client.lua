require "TimedActions/ISBaseTimedAction"
require "ISUI/ISTextBox"
require "RadioMast_Equipment"

-- Building a tower from its kit, and repairing a worn one.

-- ---------------------------------------------------------------- build

ISPlaceRadioMast = ISBaseTimedAction:derive("ISPlaceRadioMast")

require "RadioMast_Site"

function ISPlaceRadioMast:isValid()
    return self.character:getInventory():containsTypeRecurse("RadioMast.RadioMastKit")
        and self.square:isOutside()
        and RadioMast.checkSite(self.square:getX(),self.square:getY(),self.square:getZ())
end

function ISPlaceRadioMast:start()
    self:setActionAnim("Loot")
end

function ISPlaceRadioMast:perform()
    sendClientCommand(self.character, "RadioMast", "place",
        { x = self.square:getX(), y = self.square:getY(), z = self.square:getZ(), name = self.name, style = self.style })
    ISBaseTimedAction.perform(self)
end

function ISPlaceRadioMast:new(character, square, name, style)
    local o = ISBaseTimedAction.new(self, character)
    o.square = square
    o.name = name
    o.style = style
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
            local root = context:addOption(getText("ContextMenu_RadioMast_Build"),player,nil)
            local styles = context:getNew(context)
            context:addSubMenu(root,styles)
            local function choose(p,style)
                -- the builder names the tower; the name is all other factions ever see of it
                local modal = ISTextBox:new(getCore():getScreenWidth() / 2 - 160, getCore():getScreenHeight() / 2 - 60,
                    320, 120, getText("IGUI_RadioMast_NamePrompt"), "", nil, function(_, button)
                        if button.internal ~= "OK" then return end
                        local name = button.parent.entry:getText():gsub("^%s+", ""):gsub("%s+$", "")
                        if name == "" then p:Say(getText("IGUI_RadioMast_NeedName")) return end
                        getCell():setDrag(ISRadioTowerCursor:new(p, string.sub(name,1,24),style),playerNum)
                        p:setHaloNote(getText("IGUI_RadioMast_SiteHelp"), 185, 245, 207, 320)
                    end, playerNum)
                modal:initialise()
                modal:addToUIManager()
            end
            for _,style in ipairs(RadioMast.styles) do
                styles:addOption(getText("IGUI_RadioMast_Style_"..style),player,choose,style)
            end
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
    self:setAnimVariable("LootPosition","Mid")
    self.sound = self.character:playSound("GeneratorRepair")
end

function ISRepairRadioTower:stop()
    if self.sound then self.character:stopOrTriggerSound(self.sound) end
    ISBaseTimedAction.stop(self)
end

function ISRepairRadioTower:perform()
    if self.sound then self.character:stopOrTriggerSound(self.sound) end
    sendClientCommand(self.character, "RadioMast", self.command, { key = self.key, part = self.part })
    ISBaseTimedAction.perform(self)
end

function ISRepairRadioTower:new(character, key, part, command)
    local o = ISBaseTimedAction.new(self, character)
    o.key = key
    o.part = part
    o.command = command or "repair"
    o.maxTime = 200
    o.stopOnWalk = true
    o.stopOnRun = true
    return o
end
