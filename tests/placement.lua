-- Run from the repository root with lua tests/placement.lua (Lua 5.1 or newer).
local lua = "RadioMast/42/media/lua/"
package.path = lua .. "shared/?.lua;" .. lua .. "client/?.lua;" .. package.path
Events = {OnGameStart={Add=function(f) f() end}}
ISBuildingObject = {derive=function() return {init=function() end, setSprite=function() end} end}
IsoUtils = {DistanceTo=function(x,y,a,b) return math.sqrt((x-a)^2+(y-b)^2) end}
require "RadioMast_Cursor"

local function pos(x,y,z)
    return {x=x, getX=function(self) return self.x end, getY=function() return y end,
        getZ=function() return z end, getPlayerNum=function() return 0 end}
end
local player = pos(4.5,.5,0)
local cursor = ISRadioTowerCursor:new(player,"Test")
local grid = {}
local function key(x,y,z) return x..","..y..","..z end
local cell = {getGridSquare=function(_,x,y,z) return grid[key(x,y,z)] end}
function getCell() return cell end
local function square(x,y,z)
    local s = pos(x,y,z)
    grid[key(x,y,z)] = s
    function s:isOutside() return true end
    function s:getRoom() end
    function s:isVehicleIntersecting() return self.vehicle end
    function s:isFree() return true end
    function s:HasTree() return false end
    function s:HasStairs() return false end
    function s:getFloor() if z==0 then return self end end
    function s:getSprite() return self end
    function s:getName() return self.floor or "road" end
    function s:getMovingObjects() return {size=function() return self.occupied and 1 or 0 end} end
    function s:getObjects() return {size=function() return self.blocked and 1 or 0 end} end
    return s
end
for x=-3,0 do for y=-3,0 do square(x,y,0) end end
local anchor = grid["0,0,0"]
local pads, pieces
IsoSprite = {new=function()
    return {
        LoadSingleTexture=function(self,name) self.name=name end,
        RenderGhostTileColor=function(self,x,y,z,ox,oy,r,g,b,a)
            assert(a>0 and (g>r or r>g))
            if self.name==RadioMast.PAD_SPRITE then pads[key(x,y,z)]=g>r
            else pieces[#pieces+1]=g>r end
        end
    }
end}
local function preview(blocked)
    pads, pieces = {}, {}
    cursor:render(0,0,0,anchor)
    local valid = blocked==nil
    assert(cursor:isValid(anchor)==valid)
    assert(RadioMast.checkSite(0,0,0)==(valid or blocked=="range"))
    for k,s in pairs(grid) do
        if s:getZ()==0 then assert(pads[k]==(blocked~="range" and blocked~=k),k) end
    end
    assert(#pieces==#RadioMast.PIECES+1)
    for _,green in ipairs(pieces) do assert(green==valid) end
end

preview() -- exactly four tiles away
player.x=4.51
preview("range")
player.x=4.5
for _,k in ipairs({"0,0,0","-1,-1,0","-2,-1,0","-1,-2,0","-2,-2,0"}) do
    grid[k].occupied=true
    preview(k)
    grid[k].occupied=false
end
grid["-3,0,0"].occupied=true
preview() -- the outer walkway remains passable
local top = square(-2,-1,3)
top.blocked=true
preview("-2,-1,0")
top.blocked=false
anchor.floor=RadioMast.PAD_SPRITE
preview("0,0,0")
anchor.floor=nil
grid["-3,-3,0"].vehicle=true
preview("-3,-3,0")
grid["-3,-3,0"].vehicle=false
preview()
print("PASS: placement colours, range, occupied tiles, overhead clearance, overlap and vehicles")
