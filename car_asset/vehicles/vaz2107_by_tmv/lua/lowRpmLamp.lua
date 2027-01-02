local M = {}

local function updateGFX(dt)
    if electrics and electrics.values then
        local rpm = electrics.values.rpm or 0
        local ignition = electrics.values.ignitionLevel or 0

        -- Логика для лампы масла (срабатывание ниже 500 RPM)
        if ignition > 0 and rpm < 500 then
            electrics.values.oilRpmAlert = 1
        else
            electrics.values.oilRpmAlert = 0
        end

        -- Логика для лампы аккумулятора/ACC (срабатывание ниже 650 RPM)
        if ignition > 0 and rpm < 650 then
            electrics.values.accRpmAlert = 1
        else
            electrics.values.accRpmAlert = 0
        end
    end
end

M.updateGFX = updateGFX

return M
