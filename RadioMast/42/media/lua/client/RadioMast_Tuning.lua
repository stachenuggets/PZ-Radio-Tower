require "RadioMast_Weather"
require "RadioCom/ISRadioAction"

local function frequencyMHz(freq)
    local text = string.format("%.3f", (freq or RadioMast.opt("NetworkFrequency")) / 1000)
    return (text:gsub("0+$", ""):gsub("%.$", ""))
end

local function device(item)
    local dd = item and item.getDeviceData and item:getDeviceData()
    if dd and dd:getIsTwoWay() and not dd:getIsTelevision() then return dd end
end

function RadioMast.tuneRadio(player, item, channel)
    local dd = device(item)
    if not dd or not player:getInventory():containsRecursive(item) then return false end
    local freq = channel or RadioMast.opt("NetworkFrequency")
    if freq < dd:getMinChannelRange() or freq > dd:getMaxChannelRange() then
        player:Say(getText("IGUI_RadioMast_TuneRange", frequencyMHz(freq)))
        return false
    end
    -- Use the same timed actions as the vanilla device window. They handle
    -- multiplayer updates, the power switch click and the tuning sound.
    if dd:getPower() <= 0 then
        player:Say(getText("IGUI_RadioMast_TuneNoPower"))
        return false
    end
    if not dd:getIsTurnedOn() then
        ISTimedActionQueue.add(ISRadioAction:new("ToggleOnOff", player, item))
    end
    if dd:getChannel() ~= freq then
        ISTimedActionQueue.add(ISRadioAction:new("SetChannel", player, item, freq))
    end
    return true
end

local function findReceiver(inv,freq)
    local list=inv:getItems()
    for i=0,list:size()-1 do
        local it=list:get(i)
        if instanceof(it,"InventoryContainer") then
            local found=findReceiver(it:getInventory(),freq)
            if found then return found end
        else
            local dd=device(it)
            if dd and dd:getPower()>0 and freq>=dd:getMinChannelRange() and freq<=dd:getMaxChannelRange() then return it end
        end
    end
end

function RadioMast.tuneFaction(player,freq)
    local item=type(freq)=="number" and findReceiver(player:getInventory(),freq)
    if item then return RadioMast.tuneRadio(player,item,freq) end
    player:Say(getText("IGUI_RadioMast_NeedReceiver"))
    return false
end

Events.OnFillInventoryObjectContextMenu.Add(function(playerNum, context, items)
    local player = getSpecificPlayer(playerNum)
    for _, entry in ipairs(items) do
        local it = instanceof(entry, "InventoryItem") and entry or (entry.items and entry.items[1])
        if device(it) and player:getInventory():containsRecursive(it) then
            context:addOption(getText("ContextMenu_RadioMast_Tune", frequencyMHz()), player, RadioMast.tuneRadio, it)
            return
        end
    end
end)

local function playLocal(dd, sound)
    if dd:getHeadphoneType() >= 0 then
        -- Keep the headset in the receiving client's sound mix.
        local manager = getSoundManager()
        local handle = manager:playUISound(sound)
        if handle and manager.getUIEmitter then
            manager:getUIEmitter():setVolume(handle, dd:getDeviceVolume())
        end
    else
        -- Local radio audio respects the device volume. Sending this over
        -- the network again would duplicate it for neighbouring receivers.
        dd:playSoundLocal(sound, false)
    end
end

function RadioMast.receiveBroadcast(player, storm, freq, quality)
    local dd = RadioMast.radioReceiver(player:getInventory(), freq or RadioMast.opt("NetworkFrequency"))
    if not dd then return false end
    -- A disabled sound device must never suppress the live message.
    local weak=quality and quality<35
    pcall(playLocal, dd, (storm or weak) and "RadioStatic" or "RadioZap")
    if storm then player:setHaloNote(getText("IGUI_RadioMast_Interference"), 235, 185, 92, 220)
    elseif weak then player:setHaloNote(getText("IGUI_RadioMast_WeakSignal",quality),235,185,92,180) end
    return true
end
