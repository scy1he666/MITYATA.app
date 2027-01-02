local M = {}

local keyAngles = {
  off = 0,
  accessory = 180,
  ignition = 200,
  starter = 225 -- если нужен +40°
  -- starter = 225 -- если нужен +45°
}

local currentAngle = 0
local turnSpeed = 1040 -- градусов в секунду

local function moveTowards(current, target, maxDelta)
  local delta = target - current
  if math.abs(delta) <= maxDelta then
    return target
  end
  return current + (delta > 0 and maxDelta or -maxDelta)
end

local function getTargetAngle()
  local ignitionLevel = electrics.values.ignitionLevel or 0
  local starterEngaged = electrics.values.starterEngaged or false

  if starterEngaged then
    return keyAngles.starter
  elseif ignitionLevel == 3 then
    return keyAngles.ignition
  elseif ignitionLevel == 2 then
    return keyAngles.accessory
  else
    return keyAngles.off
  end
end

local function onInit()
  currentAngle = keyAngles.off
  electrics.values.ignitionKeyAngle = currentAngle
  electrics.values.ignitionKeyNormalized = 0
end

local function updateGFX(dt)
  local targetAngle = getTargetAngle()
  currentAngle = moveTowards(currentAngle, targetAngle, turnSpeed * dt)

  electrics.values.ignitionKeyAngle = currentAngle
  electrics.values.ignitionKeyNormalized = currentAngle / keyAngles.starter
end

M.onInit = onInit
M.updateGFX = updateGFX

return M
