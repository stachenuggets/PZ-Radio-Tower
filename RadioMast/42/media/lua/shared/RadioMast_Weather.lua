require "RadioMast_Config"

-- Decide interference once on the server, at broadcast time. Only live
-- reception is affected. Saved and queued mail always retains the full text.
function RadioMast.stormActive()
    if not RadioMast.opt("StormInterference") then return false end
    local climate = getClimateManager()
    local weather = climate and climate:getWeatherPeriod()
    if not weather or not weather:isRunning() then return false end
    local stage = weather:getCurrentStageID()
    return stage == WeatherPeriod.STAGE_STORM or stage == WeatherPeriod.STAGE_TROPICAL_STORM
        or stage == WeatherPeriod.STAGE_BLIZZARD
end

-- Pick the loudest audible receiver, including radios carried in nested bags.
-- One broadcast should not play once for each radio in the player's pack.
function RadioMast.radioReceiver(inv, freq)
    local items = inv:getItems()
    local best = nil
    for i = 0, items:size() - 1 do
        local it = items:get(i)
        local dd = it.getDeviceData and it:getDeviceData()
        if instanceof(it, "InventoryContainer") then
            dd = RadioMast.radioReceiver(it:getInventory(), freq)
        end
        if dd and dd:getIsTwoWay() and dd:getIsTurnedOn() and dd:getChannel() == freq
            and dd:getDeviceVolume() > 0 and (not best or dd:getDeviceVolume() > best:getDeviceVolume()) then
            best = dd
        end
    end
    return best
end
