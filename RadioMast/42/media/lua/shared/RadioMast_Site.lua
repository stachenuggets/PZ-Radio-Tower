-- Shared by the placement cursor, timed action and authoritative build handler.
require "RadioMast_Config"

local function clearColumn(x,y,z,inner,cabinet)
    local cell=getCell()
    local ground=cell:getGridSquare(x,y,z)
    if not ground or not ground:isOutside() or ground:getRoom() or ground:isVehicleIntersecting()
        or not ground:isFree(false) then return false end
    local f=ground:getFloor()
    if not f or not f:getSprite() or f:getSprite():getName()==RadioMast.PAD_SPRITE then return false end
    if ground:HasTree() or ground:HasStairs() then return false end
    -- Never place a solid footing or the cabinet on top of a character.
    if (inner or cabinet) and ground:getMovingObjects():size()>0 then return false end
    if inner then
        for dz=1,3 do
            local sq=cell:getGridSquare(x,y,z+dz)
            if sq and (sq:getRoom() or sq:getFloor() or sq:getObjects():size()>0) then return false end
        end
    end
    return true
end

function RadioMast.checkSite(x,y,z,marks)
    local ok=true
    for dx=-3,0 do
        for dy=-3,0 do
            local inner=dx>=-2 and dx<=-1 and dy>=-2 and dy<=-1
            local valid=clearColumn(x+dx,y+dy,z,inner,dx==0 and dy==0)
            if marks then marks[(dx+3)*4+dy+4]=valid end
            if not valid then
                if not marks then return false end
                ok=false
            end
        end
    end
    return ok
end
