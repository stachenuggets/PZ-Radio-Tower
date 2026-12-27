require "RadioMast_Config"

local RM = RadioMast
RM.styles = {"civilian","military","survivor"}
function RM.validStyle(style)
    return style=="civilian" or style=="military" or style=="survivor"
end

-- Both the battery simulation and Live Wire's consumer callback use this value.
-- txUntil is in world hours, independent of frame rate and real-world time.
function RM.loadWatts(m, now)
    if m and (m.cond or 100)<=0 then return 0 end
    local tx = m and (m.txUntil or 0)>now
    local watts = RM.opt(tx and "TransmitWatts" or "Watts")
    local mods = m and m.upgrades or {}
    if mods.amplifier and tx then watts=watts*1.2 end
    if mods.economizer then watts=watts*.7 end
    return math.floor(watts+.5)
end

-- Translate at the receiving client, even when the server uses another locale.
function RM.costText(cost)
    if not cost then return "" end
    local out={getText("IGUI_RadioMast_ServiceLevel",cost.level), getItemNameFromFullType("Base.Screwdriver")}
    for _,entry in ipairs(cost.items) do
        out[#out+1]=entry.count.."× "..getItemNameFromFullType(entry.item)
    end
    return table.concat(out, "  ")
end
