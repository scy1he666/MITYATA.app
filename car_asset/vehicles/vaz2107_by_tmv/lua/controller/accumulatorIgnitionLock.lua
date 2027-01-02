local M = {}

local watchedBreakGroup = nil
local broken = false

local function init(jbeamData)
    watchedBreakGroup = (jbeamData and jbeamData.breakGroup) or "accumulator_break"
    broken = false
end

local function reset()
    broken = false
end

-- Этот колбэк у вас уже работает по ручной команде из консоли
local function onBreakGroupBroken(groupName)
    if groupName == watchedBreakGroup then
        broken = true
    end
end

-- Основной цикл кадра (вызывается игрой автоматически для вашего контроллера)
local function updateGFX(dt)
    -- 1. АВТОНОМНЫЙ ОПРОС ФИЗИКИ БАЛОК (Специфично для версии 0.38+)
    -- Перебираем балки и сверяем их с официальным массивом повреждений beamstate.damageBeams
    if not broken and v and v.data and v.data.beams and beamstate and beamstate.damageBeams then
        for _, beam in pairs(v.data.beams) do
            -- Ищем балки, привязанные к нужной группе, у которых есть физический ID (cid)
            if beam.breakGroup == watchedBreakGroup and beam.cid then
                -- Если ID балки находится в таблице damageBeams — значит, она разорвана
                if beamstate.damageBeams[beam.cid] then
                    broken = true
                    break -- Выходим из цикла, аварийный режим активирован
                end
            end
        end
    end

    -- 2. Если сработал любой из триггеров или ручная команда — глушим всё
    if broken then
        if electrics and electrics.values and electrics.values.ignitionLevel ~= 0 then
            electrics.setIgnitionLevel(0)
        end

        if electrics and electrics.values then
            electrics.values.ignition = 0
            electrics.values.running = 0
            electrics.values.engineRunning = 0
            electrics.values.energy = 0
            electrics.values.abs = 0
        end
    end
end

M.init = init
M.reset = reset
M.updateGFX = updateGFX
M.onBreakGroupBroken = onBreakGroupBroken

return M
