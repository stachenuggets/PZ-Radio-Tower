require "RadioMast_Equipment"

-- Live Wire (optional): declare the mast as a power consumer so it is billed to the network
-- it stands in, and can be wired to an inverter with electric wire like Live Wire's own
-- devices. Must run while files load (registration closes at OnInitGlobalModData).
local loaded, err = pcall(require, "LiveWire/LW_API")
if not loaded then
    print("[RadioMast] Live Wire not available, using vanilla power only (" .. tostring(err) .. ")")
elseif not (LiveWire and LiveWire.API and LiveWire.API.registerConsumer) then
    print("[RadioMast] Live Wire loaded but has no registerConsumer API (old version?)")
else
    local ok, why = LiveWire.API.registerConsumer("RadioMast", {
        sprites = RadioMast.SPRITE_LIST,
        powerConsumption = function(o)
            local sq=o and o:getSquare()
            local core=RadioMast.Core
            local m=sq and core and core.masts()[core.key(sq:getX(),sq:getY(),sq:getZ())]
            local watts=RadioMast.loadWatts(m,getGameTime():getWorldAgeHours())
            if m and watts>0 and m.upgrades.battery and m.chargeWh<RadioMast.opt("BackupWh")*m.parts.battery/100 then
                watts=watts+RadioMast.opt("ChargeWatts")
            end
            return watts
        end,
        category = "radio",
        circuit = "equipment",
        link = { level = 2 },   -- can be wired to an inverter (Electrical level 2)
    })
    print("[RadioMast] Live Wire consumer registration: " .. tostring(ok) .. " " .. tostring(why))
end
