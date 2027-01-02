local M={type="auxiliary"}
local html=require("htmlTexture")
local screen,km,prev
local function reset() km,prev=0,-1 end
local function init()
 reset()
 screen=html.new("@sevenTrip","local://local/vehicles/vaz2107_by_tmv/seven.html",208,98,2)
end
local function updateGFX(dt)
 km=km+math.abs(electrics.values.wheelspeed or 0)*dt*.001
 local tenth=math.floor(km*10)
 if tenth~=prev and screen then
  screen:streamJS("seven","refresh",{km=tenth*.1})
  prev=tenth
 end
end
M.init=init
M.reset=reset
M.updateGFX=updateGFX
return M
