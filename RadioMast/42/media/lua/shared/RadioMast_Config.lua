RadioMast = RadioMast or {}

-- RadioMast.MAST_SPRITE, RadioMast.PIECES and the footprint come from the generated layout
require "RadioMast_Layout"

-- the sprites of the mast square (the radio cabinet: normal, and with the red "mail waiting" screen)
RadioMast.SPRITE_LIST = { RadioMast.MAST_SPRITE, RadioMast.MAST_SPRITE_ALERT }

-- radios within this many tiles of a powered mast get boosted
RadioMast.RADIUS = 15
-- transmit range (in tiles) given to boosted radios; the map is ~20000 wide
RadioMast.BOOST_RANGE = 30000
-- a mast only works while powered (Live Wire network, generator or grid)
RadioMast.REQUIRE_POWER = true
-- draw of a running mast in watts (what Live Wire bills to the network)
RadioMast.WATTS = 250
