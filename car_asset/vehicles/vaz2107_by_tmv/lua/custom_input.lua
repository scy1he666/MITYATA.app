

local M = {}

local function toggle_plafon()
  plafonState = plafonState + 1
  if plafonState == 1 then
    plafonOn_L = plafonOn_L or sounds.createSoundscapeSound("PlafonOn_L")
    sounds.playSoundSkipAI(plafonOn_L)
  elseif plafonState == 2 then
    plafonOn_L = plafonOn_L or sounds.createSoundscapeSound("PlafonOn_L")
    sounds.playSoundSkipAI(plafonOn_L)
  elseif plafonState == 3 then
    plafonState = 0
    plafonOff_L = plafonOff_L or sounds.createSoundscapeSound("PlafonOff_L")
    sounds.playSoundSkipAI(plafonOff_L)
  end
end

local function onReset()
  electrics.values['openQR'] = 0
  electrics.values['openQR_input'] = 0
  electrics.values['openQL'] = 0
  electrics.values['openQL_input'] = 0
  electrics.values['openFR'] = 0
  electrics.values['openFR_input'] = 0
  electrics.values['openFL'] = 0
  electrics.values['openFL_input'] = 0
  electrics.values['openRR'] = 0
  electrics.values['openRR_input'] = 0
  electrics.values['openRL'] = 0
  electrics.values['openRL_input'] = 0
  
  electrics.values['nonedrwipers'] = 0
  electrics.values['nonedrwipers_input'] = 0
  electrics.values['nonedrwipers_t1'] = 0
  electrics.values['sfx_nonedrwiperState'] = 0
  
  electrics.values['sunvisor_l_input'] = 0
  electrics.values['sunvisor_l'] = 0
  electrics.values['sunvisor_l_t1'] = 0
  electrics.values['sunvisor_r_input'] = 0
  electrics.values['sunvisor_r'] = 0
  electrics.values['sunvisor_r_t1'] = 0
  electrics.values['antenna_input'] = 0
  electrics.values['antenna'] = 0
  electrics.values['antenna_t1'] = 0
  electrics.values['nonedrwiper_l_input'] = 0
  electrics.values['nonedrwiper_l'] = 0
  electrics.values['nonedrwiper_l_t1'] = 0
  electrics.values['nonedrwiper_r_input'] = 0
  electrics.values['nonedrwiper_r'] = 0
  electrics.values['nonedrwiper_r_t1'] = 0
  
  electrics.values['nonedrwiperVolume'] = 0
  electrics.values['camera_to_vehicle_distance'] = {0, 0, 0, 0, 0, 0}
  
  electrics.values['doorFLCoupler_notAttached'] = 0
  electrics.values['doorFRCoupler_notAttached'] = 0
  electrics.values['doorRLCoupler_notAttached'] = 0
  electrics.values['doorRRCoupler_notAttached'] = 0
  
  electrics.values['vehicleIsReloaded'] = 1
  electrics.values['FilterNeedsToChange'] = 0

  --choke
  electrics.values['choke'] = 0
  --fuelcap
  electrics.values['bak'] = 0
  --blinkers
  --electrics.values['blinkTimerThreshold'] = 0.14

end

local sfx_nonedrwiper_l
local sfx_nonedrwiper_l_up
local sfx_nonedrwiper_r
local sfx_nonedrwiper_r_up
local sfx_antennaButton
local sfx_nonedrwiperButton
local nonedrwiper_l_isBroken = 0
local nonedrwiper_r_isBroken = 0

M.disabledState = {}
local blinkPulse = false
local blinkTimerThreshold = 0.4
local blinkTimer = 0
local generateBlinkPulseHandler = nop

local function generateBlinkPulseFun(dt)
  blinkTimer = blinkTimer + dt
  if blinkTimer > blinkTimerThreshold then
    if blinkPulse then
      indLoopSnd1 = indLoopSnd1 or sounds.createSoundscapeSound("indLoop1")
      sounds.playSoundSkipAI(indLoopSnd1)
    else
      indLoopSnd2 = indLoopSnd2 or sounds.createSoundscapeSound("indLoop2")
      sounds.playSoundSkipAI(indLoopSnd2)
    end
    blinkPulse = not blinkPulse
    blinkTimer = 0
  end
end

local function updateSignals()
  generateBlinkPulseHandler = (signalLeftState or signalRightState) and generateBlinkPulseFun or nop
end

function updateGlass(input, currentValue, dt)
  return clamp((currentValue + input * dt), -1, 0)
end
function timeToRadians(currentTime, mod, dt)
  return (currentTime + dt*math.pi*2) % (math.pi*mod)
end
function cosFunc(currentTime)
  return -(-math.cos(currentTime)*0.5+0.5)
end

function updateGeneral(input, currentTime, currentValue, dt)
  local t2 = timeToRadians(currentTime, 2, dt)
  if (currentTime < math.pi and t2 > math.pi) or (currentTime < math.pi*2 and t2 < currentTime) then
    input = 0
  else
    currentValue = cosFunc(currentTime)
  end
  currentTime = t2
  return input, currentTime, currentValue
end

function doorFilter(couplerState, windowState, filterState, doorBroken_u, doorBroken_l, windowBroken, quarterWindowBroken, quarterWindowState)
  if windowState < 0 or couplerState == 1 or quarterWindowState < 0 or doorBroken_u or doorBroken_l or windowBroken or quarterWindowBroken then
    if filterState == 1 then
      filterState = 0
      electrics.values.FilterNeedsToChange = 1
    end
  elseif filterState == 0 then
    filterState = 1
    electrics.values.FilterNeedsToChange = 1
  end
  return filterState
end

function checkIfTheVehicleIsReloaded()
  if electrics.values.vehicleIsReloaded == 1 then
    if initialFilter == nil then
      obj:queueGameEngineLua("initialFilter = core_sounds.cabinFilterStrength be:getPlayerVehicle(0):queueLuaCommand('initialFilter = '..initialFilter)")
      return
    end
    obj:queueGameEngineLua("core_sounds.cabinFilterStrength = " .. (initialFilter or 1))
    electrics.values.vehicleIsReloaded = 0
  end
end

function createSFX()
  if sfx_nonedrwiper_l == nil then sfx_nonedrwiper_l = sounds.createSoundscapeSound("nonedrwiper_l") end
  if sfx_nonedrwiper_l_up == nil then sfx_nonedrwiper_l_up = sounds.createSoundscapeSound("nonedrwiper_l_up") end
  if sfx_nonedrwiper_r == nil then sfx_nonedrwiper_r = sounds.createSoundscapeSound("nonedrwiper_r") end
  if sfx_nonedrwiper_r_up == nil then sfx_nonedrwiper_r_up = sounds.createSoundscapeSound("nonedrwiper_r_up") end
end

function updateCameraDistance()
  obj:queueGameEngineLua("cameraPosition_xyz = {core_camera.getPosition().x, core_camera.getPosition().y, core_camera.getPosition().z} be:getPlayerVehicle(0):queueLuaCommand('electrics.values.camera_to_vehicle_distance[4] = ' ..cameraPosition_xyz[1].. ' electrics.values.camera_to_vehicle_distance[5] = ' ..cameraPosition_xyz[2].. ' electrics.values.camera_to_vehicle_distance[6] = ' ..cameraPosition_xyz[3].. ' electrics.values.camera_to_vehicle_distance[1] = obj:getPosition().x electrics.values.camera_to_vehicle_distance[2] = obj:getPosition().y electrics.values.camera_to_vehicle_distance[3] = obj:getPosition().z')")
  electrics.values.nonedrwiperVolume = 0.3 - 0.02*math.sqrt(
    (electrics.values.camera_to_vehicle_distance[1]-electrics.values.camera_to_vehicle_distance[4])^2+
    (electrics.values.camera_to_vehicle_distance[2]-electrics.values.camera_to_vehicle_distance[5])^2+
    (electrics.values.camera_to_vehicle_distance[3]-electrics.values.camera_to_vehicle_distance[6])^2
  )
end

function checkIfBacklightIsBroken()
  if electrics.values.backlight_Filter == 1 then
    if #backlight == 0 then
      for _, b in pairs(v.data.beams) do 
        if b.deformGroup == "backlight_break" then 
          table.insert(backlight, b.cid)
        end 
      end
    end
    local conditionIsMet = false
    for i=1, #backlight do
      if math.abs(1 - obj:getBeamDebugDeformation(backlight[i])) > 0.05 then
        conditionIsMet = true
        break
      end
    end
    return conditionIsMet
  else
    return true
  end
end

local function updateGFX(dt)
  
  checkIfTheVehicleIsReloaded()
  createSFX()
  
  if electrics.values.openQR_input ~= 0 then electrics.values.openQR = updateGlass(electrics.values.openQR_input, electrics.values.openQR, 0.65*dt) end
  if electrics.values.openQL_input ~= 0 then electrics.values.openQL = updateGlass(electrics.values.openQL_input, electrics.values.openQL, 0.65*dt) end
  if electrics.values.openFR_input ~= 0 then electrics.values.openFR = updateGlass(electrics.values.openFR_input, electrics.values.openFR, 0.4*dt) end
  if electrics.values.openRR_input ~= 0 then electrics.values.openRR = updateGlass(electrics.values.openRR_input, electrics.values.openRR, 0.4*dt) end
  if electrics.values.openFL_input ~= 0 then electrics.values.openFL = updateGlass(electrics.values.openFL_input, electrics.values.openFL, 0.4*dt) end
  if electrics.values.openRL_input ~= 0 then electrics.values.openRL = updateGlass(electrics.values.openRL_input, electrics.values.openRL, 0.4*dt) end
  
  if electrics.values.ignitionLevel == 0 and electrics.values.sfx_nonedrwiperState == 1 then
    sfx_play(0, sfx_nonedrwiper_l, 0, sfx_nonedrwiper_r, sfx_nonedrwiper_l_up, sfx_nonedrwiper_r_up)
  end
  
  if electrics.values.ignitionLevel ~= 0 then
    
    if obj:beamIsBroken(3648111) then 
      if nonedrwiper_l_isBroken == 0 then
        sfx_play(0, sfx_nonedrwiper_l, 0, 0, sfx_nonedrwiper_l_up, 0)
        nonedrwiper_l_isBroken = 1
      end
    elseif nonedrwiper_l_isBroken == 1 then
      nonedrwiper_l_isBroken = 0
    end
    if obj:beamIsBroken(3649111) then 
      if nonedrwiper_r_isBroken == 0 then
        sfx_play(0, sfx_nonedrwiper_r, 0, 0, sfx_nonedrwiper_r_up, 0)
        nonedrwiper_r_isBroken = 1
      end
    elseif nonedrwiper_r_isBroken == 1 then
      nonedrwiper_r_isBroken = 0
    end
    
    if nonedrwiper_l_isBroken == 0 or nonedrwiper_r_isBroken == 0 then
      if electrics.values.nonedrwipers_t1 > 0 and electrics.values.nonedrwipers_t1 < math.pi*1.9 then
        updateCameraDistance()
        electrics.values.sfx_nonedrwiperState = 1
        if nonedrwiper_l_isBroken == 0 then
          if electrics.values.nonedrwiper_l > -0.05 and nonedrwiper_l_isBroken == 0 then 
            sfx_play(1, sfx_nonedrwiper_l, electrics.values.nonedrwiperVolume, sfx_nonedrwiper_l_up)
          else 
            sfx_play(1, sfx_nonedrwiper_l_up, electrics.values.nonedrwiperVolume, sfx_nonedrwiper_l)
          end
        end
        if nonedrwiper_r_isBroken == 0 then
          if electrics.values.nonedrwiper_r > -0.05 and nonedrwiper_r_isBroken == 0 then 
            sfx_play(1, sfx_nonedrwiper_r, electrics.values.nonedrwiperVolume, sfx_nonedrwiper_r_up)
          else 
            sfx_play(1, sfx_nonedrwiper_r_up, electrics.values.nonedrwiperVolume, sfx_nonedrwiper_r)
          end
        end
      elseif electrics.values.sfx_nonedrwiperState == 1 then
        electrics.values.sfx_nonedrwiperState = 0
        sfx_play(0, sfx_nonedrwiper_l, 0, sfx_nonedrwiper_r, sfx_nonedrwiper_l_up, sfx_nonedrwiper_r_up)
      end
    end
    
    if electrics.values.nonedrwipers_input == 0 then
      if electrics.values.nonedrwipers ~= 0 then
        electrics.values.nonedrwipers_t1 = timeToRadians(electrics.values.nonedrwipers_t1, 4, dt)
        if electrics.values.nonedrwipers_t1 > math.pi*2 then
          electrics.values.nonedrwipers_t1 = 0
          electrics.values.nonedrwipers = 0
        else
          electrics.values.nonedrwipers = cosFunc(electrics.values.nonedrwipers_t1)
        end
      end
    end
    
    if electrics.values.nonedrwipers_input == 1 then
      electrics.values.nonedrwipers_t1 = timeToRadians(electrics.values.nonedrwipers_t1, 4, dt)
      if electrics.values.nonedrwipers_t1 > math.pi*2 then
        electrics.values.nonedrwipers = 0
      else
        electrics.values.nonedrwipers = cosFunc(electrics.values.nonedrwipers_t1)
      end
    end
    
    if electrics.values.nonedrwipers_input == 2 then
      if electrics.values.nonedrwipers_t1 > math.pi*2 then 
        electrics.values.nonedrwipers_t1 = 0
      end
      electrics.values.nonedrwipers_t1 = timeToRadians(electrics.values.nonedrwipers_t1, 2, dt)
      electrics.values.nonedrwipers = cosFunc(electrics.values.nonedrwipers_t1)
    end
  end
  
  if electrics.values.sunvisor_l_input == 1 then 
    electrics.values.sunvisor_l_input, electrics.values.sunvisor_l_t1, electrics.values.sunvisor_l = updateGeneral(electrics.values.sunvisor_l_input, electrics.values.sunvisor_l_t1, electrics.values.sunvisor_l, 1*dt)
  end
  if electrics.values.sunvisor_r_input == 1 then 
    electrics.values.sunvisor_r_input, electrics.values.sunvisor_r_t1, electrics.values.sunvisor_r = updateGeneral(electrics.values.sunvisor_r_input, electrics.values.sunvisor_r_t1, electrics.values.sunvisor_r, 1*dt)
  end
  if electrics.values.nonedrwiper_l_input == 1 then 
    electrics.values.nonedrwiper_l_input, electrics.values.nonedrwiper_l_t1, electrics.values.nonedrwiper_l = updateGeneral(electrics.values.nonedrwiper_l_input, electrics.values.nonedrwiper_l_t1, electrics.values.nonedrwiper_l, 0.8*dt)
  end
  if electrics.values.nonedrwiper_r_input == 1 then 
    electrics.values.nonedrwiper_r_input, electrics.values.nonedrwiper_r_t1, electrics.values.nonedrwiper_r = updateGeneral(electrics.values.nonedrwiper_r_input, electrics.values.nonedrwiper_r_t1, electrics.values.nonedrwiper_r, 0.8*dt)
  end
  if electrics.values.antenna_input == 1 then 
    electrics.values.antenna_input, electrics.values.antenna_t1, electrics.values.antenna = updateGeneral(electrics.values.antenna_input, electrics.values.antenna_t1, electrics.values.antenna, 0.1*dt)
  end
end

local function open_quarter_r(value) electrics.values.openQR_input = -value end
local function close_quarter_r(value) electrics.values.openQR_input = value end
local function open_quarter_l(value) electrics.values.openQL_input = -value end
local function close_quarter_l(value) electrics.values.openQL_input = value end
local function open_glass_FR(value) electrics.values.openFR_input = -value end
local function close_glass_FR(value) electrics.values.openFR_input = value end
local function open_glass_FL(value) electrics.values.openFL_input = -value end
local function close_glass_FL(value) electrics.values.openFL_input = value end
local function open_glass_RR(value) electrics.values.openRR_input = -value end
local function close_glass_RR(value) electrics.values.openRR_input = value end
local function open_glass_RL(value) electrics.values.openRL_input = -value end
local function close_glass_RL(value) electrics.values.openRL_input = value end

local function sunvisor_l(value) electrics.values.sunvisor_l_input = 1 end
local function sunvisor_r(value) electrics.values.sunvisor_r_input = 1 end
local function nonedrwiper_l(value) electrics.values.nonedrwiper_l_input = 1 end
local function nonedrwiper_r(value) electrics.values.nonedrwiper_r_input = 1 end

local function nonedrwipers(value) 
  electrics.values.nonedrwipers_input = (electrics.values.nonedrwipers_input + 1) % 3 
  guihooks.message("nonedrwiper mode: ".. electrics.values.nonedrwipers_input)
  sfx_nonedrwiperButton  = sounds.createSoundscapeSound("nonedrwiperButton")
  sfx_play(1, sfx_nonedrwiperButton, 0.6, sfx_nonedrwiperButton)
end
local function antenna(value) 
  if electrics.values.antenna_t1 < math.pi then guihooks.message("Lowering telescopic antenna") end
  if electrics.values.antenna_t1 >= math.pi then guihooks.message("Raising telescopic antenna") end
  electrics.values.antenna_input = 1 
  sfx_antennaButton  = sounds.createSoundscapeSound("antennaButton")
  sfx_play(1, sfx_antennaButton, 0.6, sfx_antennaButton)
end

local function RR_door(value)
  if electrics.values.doorFRCoupler_notAttached == 1 then 
    controller.getControllerSafe('doorRRCoupler').toggleGroup() return
  else 
    guihooks.message("Open the front door first")
  end
end
local function RL_door(value)
  if electrics.values.doorFLCoupler_notAttached == 1 then 
    controller.getControllerSafe('doorRLCoupler').toggleGroup() return
  else 
    guihooks.message("Open the front door first")
  end
end

-- public interface
M.onInit    = onReset
M.onReset   = onReset
M.updateGFX = updateGFX

M.open_quarter_r = open_quarter_r
M.close_quarter_r = close_quarter_r
M.open_quarter_l = open_quarter_l
M.close_quarter_l = close_quarter_l
M.open_glass_FR = open_glass_FR
M.close_glass_FR = close_glass_FR
M.open_glass_RR = open_glass_RR
M.close_glass_RR = close_glass_RR
M.open_glass_FL = open_glass_FL
M.close_glass_FL = close_glass_FL
M.open_glass_RL = open_glass_RL
M.close_glass_RL = close_glass_RL

M.RR_door = RR_door
M.RL_door = RL_door

M.nonedrwipers = nonedrwipers
M.antenna = antenna

M.nonedrwiper_l = nonedrwiper_l
M.nonedrwiper_r = nonedrwiper_r
M.sunvisor_l = sunvisor_l
M.sunvisor_r = sunvisor_r
M.blinkTimerThreshold = blinkTimerThreshold
--local cid for _, b in pairs (v.data.beams) do if b.tag == "myTag" then cid = b.cid end end print(cid)
--copy this function to the vlua terminal to get a beam cid (a beam has to have a tag defined in a jbeam file), 
--for example: ["d7l", "b9ll", {"tag": "myTag"}],

return M