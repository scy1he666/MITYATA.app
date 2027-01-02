local M = {type = "auxiliary"}
local box, original
local delay, loaded, threshold, last, misses = 0,0,0,0,0
local chance = {[-1]=0.45,0.38,0.74,0.66,0.43,0.31}
local function engage(d,i,sync)
  if i==0 or i==d.gearIndex or not chance[i] then return original(d,i,sync) end
  if delay>0 then return original(d,0) end
  if last~=i then last,misses=i,0 end
  if misses<4 and ((misses==0 and (i==2 or i==3)) or math.random()<chance[i]) then
    misses=misses+1
    delay=0.36+math.random()*0.55
    return original(d,0)
  end
  loaded,threshold=0,1.4+math.random()*3
  local result=original(d,i,sync)
  if d.gearIndex==i then misses=0 end
  return result
end
local function reset()
  box=powertrain.getDevice("gearbox")
  if box and box.setGearIndex~=engage then
    original=box.setGearIndex
    box.setGearIndex=engage
  end
  delay,loaded,threshold,last,misses=0,0,3,0,0
end
local function updateGFX(dt)
  if not box or box.setGearIndex~=engage then reset() end
  if not box then return end
  delay=math.max(0,delay-dt)
  local i=box.gearIndex
  if (i==2 or i==3) and (electrics.values.throttle or 0)>0.55 and math.abs(box.outputAV1 or 0)>10 then
    loaded=loaded+dt
    if loaded>=threshold then
      original(box,0)
      loaded,delay=0,0.7
    end
  elseif i==0 then loaded=0 end
end
M.init=function() end
M.initSecondStage=reset
M.reset=reset
M.updateGFX=updateGFX
return M
