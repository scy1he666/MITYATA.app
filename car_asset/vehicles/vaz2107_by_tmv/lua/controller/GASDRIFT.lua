
local M = {}

M.type = "auxilary"
local throttle = 0
electrics.values.throttle = 0

local function init(jbeamData)
    throttle = 0
    electrics.values.throttle = 0
end
local function onInit()
    throttle = 0
    electrics.values.throttle = 0
end
local function onReset()
    onInit()
end

local function throttleOff()
    throttle = 0
end

local function throttleUp()
    throttle = 1
end

local function updateGFX(dt)
    electrics.values.throttle = electrics.values.throttle + throttle
end
M.throttleOff = throttleOff
M.throttleUp = throttleUp
M.init = init
M.onInit = onInit
M.onReset = onReset
M.updateGFX = updateGFX

return M