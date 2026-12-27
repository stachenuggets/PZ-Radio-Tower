require "RadioMast_Site"
require "RadioMast_Styles"
Events.OnGameStart.Add(function()

ISRadioTowerCursor = ISBuildingObject:derive("ISRadioTowerCursor")

function ISRadioTowerCursor:new(player, name, style)
    local o = setmetatable({}, self)
    self.__index = self
    o:init()
    o.character=player
    o.player=player:getPlayerNum()
    o.name=name
    o.style=style or "civilian"
    o.noNeedHammer=true
    o.skipBuildAction=true
    o.ghosts={}
    o.checks={}
    o:setSprite(RadioMast.MAST_SPRITE)
    return o
end

function ISRadioTowerCursor:near(x,y,z)
    return z==math.floor(self.character:getZ()) and IsoUtils.DistanceTo(self.character:getX(), self.character:getY(), x+.5,y+.5)<=4
end

function ISRadioTowerCursor:isValid(square)
    return square and self:near(square:getX(),square:getY(),square:getZ())
        and RadioMast.checkSite(square:getX(),square:getY(),square:getZ())
end

function ISRadioTowerCursor:create(x,y,z,north,sprite)
    local square=getCell():getGridSquare(x,y,z)
    if not self:isValid(square) then return end
    getCell():setDrag(nil,self.player)
    ISTimedActionQueue.add(ISPlaceRadioMast:new(self.character,square,self.name,self.style))
end

function ISRadioTowerCursor:paint(name,x,y,z,valid,alpha)
    local sprite=self.ghosts[name]
    if not sprite then
        sprite=IsoSprite.new()
        sprite:LoadSingleTexture(name)
        self.ghosts[name]=sprite
    end
    if valid then sprite:RenderGhostTileColor(x,y,z,0,0,.50,1,.71,alpha)
    else sprite:RenderGhostTileColor(x,y,z,0,0,1,.18,.08,alpha) end
end

function ISRadioTowerCursor:render(x,y,z,square)
    if not square then return end
    local range=self:near(x,y,z)
    local valid=RadioMast.checkSite(x,y,z,self.checks) and range
    for dx=-3,0 do
        for dy=-3,0 do
            self:paint(RadioMast.PAD_SPRITE,x+dx,y+dy,z,range and self.checks[(dx+3)*4+dy+4],.74)
        end
    end
    for _,p in ipairs(RadioMast.PIECES) do
        self:paint(RadioMast.pieceSprite(p[4],self.style,100),x+p[1],y+p[2],z+p[3],valid,.62)
    end
    self:paint(RadioMast.MAST_SPRITE,x,y,z,valid,.88)
end

end)
