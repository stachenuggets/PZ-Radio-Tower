RadioMast = RadioMast or {}

-- RadioMast.MAST_SPRITE, RadioMast.PIECES and the footprint come from the generated layout
require "RadioMast_Layout"

-- the sprites of the mast square (the radio cabinet: normal, and with the red "mail waiting" screen)
RadioMast.SPRITE_LIST = { RadioMast.MAST_SPRITE, RadioMast.MAST_SPRITE_ALERT }

-- Server options (Sandbox > Radio Tower). These are the defaults used when an option is missing.
local DEFAULTS = {
    Radius = 15,               -- tiles around a powered tower in which radios are boosted
    BoostRange = 30000,        -- transmit range given to boosted radios
    RequirePower = true,       -- a tower only works while powered
    Watts = 250,               -- draw reported to Live Wire
    AttractRadius = 20,        -- a running tower makes noise this far (0 = silent)
    WearDays = 60,             -- in-game days of running before a tower is worn out (0 = never)
    NetworkFrequency = 127500, -- radios tuned here hear general-channel messages
    MaxMessages = 50,          -- messages kept per tower
    KitLoot = 1.0,             -- multiplier on how often the kit spawns as world loot (0 = never)
}

function RadioMast.opt(name)
    local sv = SandboxVars and SandboxVars.RadioMast
    local v = sv and sv[name]
    if v == nil then return DEFAULTS[name] end
    return v
end
