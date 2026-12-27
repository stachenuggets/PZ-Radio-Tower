-- Keep the cabinet, pad, crown and all save-compatible slots in the base layout.
-- tools/make_styles.py appends six structural frames per finish/wear combination
-- and three frames for the top service deck of each alternate finish.
require "RadioMast_Config"

local canonical = {}
local slots = {}
local prefix = "radiomast_01_"
local lower = {3, 4, 7, 12, 13, 14}
local deck = {16, 17, 18}
for _, p in ipairs(RadioMast.PIECES) do
    local base = p[4]
    canonical[base] = base
    local lit = RadioMast.BEACON_LIT[base]
    if lit then canonical[lit] = base end
end

local function register(group, bases, first)
    for i, n in ipairs(bases) do
        local base = prefix .. n
        local sprite = prefix .. (first + i - 1)
        group[base] = sprite
        canonical[sprite] = base
    end
end

for i, style in ipairs({"civilian", "military", "survivor"}) do
    local stages = {}
    slots[style] = stages
    for wear = 0, 4 do
        local group = {}
        stages[wear] = group
        local offset = (i - 1) * 5 + wear
        if offset > 0 then register(group, lower, 33 + (offset - 1) * #lower) end
        if i > 1 then register(group, deck, 117 + (i - 2) * #deck) end
    end
end

function RadioMast.basePiece(name)
    return canonical[name]
end

function RadioMast.pieceSprite(name, style, condition)
    local base = canonical[name] or name
    local c = tonumber(condition) or 100
    local wear = c <= 0 and 4 or c <= 25 and 3 or c <= 50 and 2 or c <= 75 and 1 or 0
    return (slots[style] or slots.civilian)[wear][base] or base
end
