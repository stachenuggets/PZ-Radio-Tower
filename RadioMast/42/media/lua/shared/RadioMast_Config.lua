RadioMast = RadioMast or {}

-- RadioMast.MAST_SPRITE, RadioMast.PIECES and the footprint come from the generated layout
require "RadioMast_Layout"

-- All radio states keep the same world-object type and logic.
local prefix = "radiomast_01_"
RadioMast.OFF = prefix.."25"
RadioMast.BROKEN = prefix.."26"
RadioMast.WORN = prefix.."27"
RadioMast.WORN_ALERT = prefix.."28"
RadioMast.SPRITE_LIST = { RadioMast.MAST_SPRITE, RadioMast.MAST_SPRITE_ALERT,
    RadioMast.OFF, RadioMast.BROKEN, RadioMast.WORN, RadioMast.WORN_ALERT }
RadioMast.BEACON_LIT = {
    [prefix.."19"] = prefix.."30", [prefix.."20"] = prefix.."31",
    [prefix.."21"] = prefix.."32", [prefix.."22"] = prefix.."29"
}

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
    StormInterference = false,
    TransmitWatts = 400,
    BackupWh = 1200,
    ChargeWatts = 150,
    SendCooldown = 3,
    SOSCooldown = 120,
    FactionFrequency = 128500,
    AllowGuestSend = true,
    MaxSchedules = 4,
    KitLoot = 1.0,             -- multiplier on how often the kit spawns as world loot (0 = never)
}

function RadioMast.opt(name)
    local sv = SandboxVars and SandboxVars.RadioMast
    local v = sv and sv[name]
    if v == nil then return DEFAULTS[name] end
    return v
end
