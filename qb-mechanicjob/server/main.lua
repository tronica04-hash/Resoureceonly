local QBCore = exports['qb-core']:GetCoreObject()
local vehicleComponents = {}
local drivingDistance = {}
local tunedVehicles = {}
local nitrousVehicles = {}

local HASH_ASSEMBLY = `prop_wheel_01`
local HASH_RIM = `prop_wheel_02`
local HASH_TYRE = `prop_wheel_tyre`

function Trim(plate) return (string.gsub(plate, '^%s*(.-)%s*$', '%1')) end

local function IsVehicleOwned(plate)
    local result = MySQL.scalar.await('SELECT 1 from player_vehicles WHERE plate = ?', { plate })
    if result then return true end
    return false
end

local function StartParticles(coords, netId, color)
    for _, playerId in ipairs(GetPlayers()) do
        local playerPed = GetPlayerPed(playerId)
        local playerCoords = GetEntityCoords(playerPed)
        if #(coords - playerCoords) < 10 then
            Player(playerId).state:set('paint_particles', true, false)
            TriggerClientEvent('qb-mechanicjob:client:startParticles', playerId, netId, color)
        end
    end
end

local function StopParticles()
    for _, playerId in ipairs(GetPlayers()) do
        if Player(playerId).state.paint_particles then
            Player(playerId).state:set('paint_particles', false, false)
            TriggerClientEvent('qb-mechanicjob:client:stopParticles', playerId)
        end
    end
end

local function LerpColor(colorFrom, colorTo, fraction)
    return {
        r = colorFrom.r + (colorTo.r - colorFrom.r) * fraction,
        g = colorFrom.g + (colorTo.g - colorFrom.g) * fraction,
        b = colorFrom.b + (colorTo.b - colorFrom.b) * fraction
    }
end

local function TransitionVehicleColor(vehicle, section, currentColor, targetColor, duration)
    local startTime = GetGameTimer()
    local endTime = startTime + duration
    while GetGameTimer() <= endTime do
        local currentTime = GetGameTimer()
        local fraction = (currentTime - startTime) / duration
        local newColor = LerpColor(currentColor, targetColor, fraction)
        if section == 'primary' then SetVehicleCustomPrimaryColour(vehicle, math.floor(newColor.r), math.floor(newColor.g), math.floor(newColor.b))
        elseif section == 'secondary' then SetVehicleCustomSecondaryColour(vehicle, math.floor(newColor.r), math.floor(newColor.g), math.floor(newColor.b)) end
        Wait(0)
    end
end

local function GetPaintTypeIndex(type)
    if type == 'metallic' then return 0 end
    if type == 'matte' then return 12 end
    if type == 'chrome' then return 120 end
    return 0
end

QBCore.Functions.CreateCallback('qb-mechanicjob:server:getnitrousVehicles', function(_, cb) cb(nitrousVehicles) end)
QBCore.Functions.CreateCallback('qb-mechanicjob:server:checkTune', function(_, cb, plate) cb(tunedVehicles[plate] or false) end)
QBCore.Functions.CreateCallback('qb-mechanicjob:server:getVehicleStatus', function(_, cb, plate) cb(vehicleComponents[plate] or false) end)
QBCore.Functions.CreateCallback('qb-mechanicjob:server:hasPermission', function(source, cb) cb(QBCore.Functions.HasPermission(source, { 'god', 'admin', 'command' })) end)
QBCore.Functions.CreateCallback('qb-mechanicjob:server:hasJackstand', function(source, cb) cb(exports['qb-inventory']:HasItem(source, 'ls_jackstand') or exports['qb-inventory']:HasItem(source, 'ls_jackstand_alt')) end)

QBCore.Functions.CreateCallback('qb-mechanicjob:server:checkItem', function(source, cb, item)
    local hasItem = exports['qb-inventory']:HasItem(source, item)
    cb(hasItem)
end)

RegisterNetEvent('qb-mechanicjob:server:stash', function(data)
    local src = source
    local shopName = data.job
    if not Config.Shops[shopName] then return end
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end
    if Config.Shops[shopName].managed and Player.PlayerData.job.name ~= shopName then return end
    if #(GetEntityCoords(GetPlayerPed(src)) - Config.Shops[shopName].stash) < 2.5 then
        exports['qb-inventory']:OpenInventory(src, shopName .. '_stash', { maxweight = 4000000, slots = 100 })
    end
end)

RegisterNetEvent('qb-mechanicjob:server:sprayVehicleCustom', function(netId, section, type, color)
    local vehicle = NetworkGetEntityFromNetworkId(netId)
    FreezeEntityPosition(vehicle, true)
    StartParticles(GetEntityCoords(vehicle), netId, color)
    local r, g, b
    if section == 'primary' then
        SetVehicleColours(vehicle, GetPaintTypeIndex(type), select(2, GetVehicleColours(vehicle)))
        r, g, b = GetVehicleCustomPrimaryColour(vehicle)
    elseif section == 'secondary' then
        SetVehicleColours(vehicle, GetVehicleColours(vehicle), GetPaintTypeIndex(type))
        r, g, b = GetVehicleCustomSecondaryColour(vehicle)
    end
    TransitionVehicleColor(vehicle, section, { r = r, g = g, b = b }, color, Config.PaintTime * 1000)
    StopParticles()
    FreezeEntityPosition(vehicle, false)
end)

RegisterNetEvent('qb-mechanicjob:server:sprayVehicle', function(netId, primary, secondary, pearlescent, wheel, colors)
    local vehicle = NetworkGetEntityFromNetworkId(netId)
    FreezeEntityPosition(vehicle, true)
    if colors.primary then StartParticles(GetEntityCoords(vehicle), netId, colors.primary) Wait(Config.PaintTime * 1000) TriggerClientEvent('qb-mechanicjob:client:vehicleSetColors', -1, netId, 'primary', primary) StopParticles() end
    if colors.secondary then StartParticles(GetEntityCoords(vehicle), netId, colors.secondary) Wait(Config.PaintTime * 1000) TriggerClientEvent('qb-mechanicjob:client:vehicleSetColors', -1, netId, 'secondary', secondary) StopParticles() end
    if colors.pearlescent then StartParticles(GetEntityCoords(vehicle), netId, colors.pearlescent) Wait(Config.PaintTime * 1000) TriggerClientEvent('qb-mechanicjob:client:vehicleSetColors', -1, netId, 'pearlescent', pearlescent) StopParticles() end
    if colors.wheel then StartParticles(GetEntityCoords(vehicle), netId, colors.wheel) Wait(Config.PaintTime * 1000) TriggerClientEvent('qb-mechanicjob:client:vehicleSetColors', -1, netId, 'wheel', wheel) StopParticles() end
    FreezeEntityPosition(vehicle, false)
end)

RegisterNetEvent('qb-mechanicjob:server:syncNitrous', function(plate, hasnitro, level) nitrousVehicles[plate] = { hasnitro = hasnitro, level = level } end)
RegisterNetEvent('qb-mechanicjob:server:syncNitrousFlames', function(netId, toggle) TriggerClientEvent('qb-mechanicjob:client:syncNitrousFlames', -1, netId, toggle) end)
RegisterNetEvent('qb-mechanicjob:server:tuneStatus', function(plate) if not tunedVehicles[plate] then tunedVehicles[plate] = true end end)
RegisterNetEvent('qb-mechanicjob:server:repairVehicleComponent', function(plate, component) if vehicleComponents[plate] and vehicleComponents[plate][component] then vehicleComponents[plate][component] = 100 end end)
RegisterNetEvent('qb-mechanicjob:server:updateVehicleComponents', function(plate, componentData) vehicleComponents[plate] = componentData if IsVehicleOwned(plate) then MySQL.update('UPDATE player_vehicles SET status = ? WHERE plate = ?', { json.encode(vehicleComponents[plate]), plate }) end end)
RegisterNetEvent('qb-mechanicjob:server:updateDrivingDistance', function(plate, distance) drivingDistance[plate] = (drivingDistance[plate] or 0) + distance if IsVehicleOwned(plate) then MySQL.update('UPDATE player_vehicles SET drivingdistance = drivingdistance + ? WHERE plate = ?', { drivingDistance[plate], plate }) end end)
RegisterNetEvent('qb-mechanicjob:server:setVehicleRaised', function(netId, state) local veh = NetworkGetEntityFromNetworkId(netId) if DoesEntityExist(veh) then Entity(veh).state:set('IsVehicleRaised', state, true) end end)
RegisterNetEvent('qb-mechanicjob:server:saveJacks', function(netId, j1, j2, j3, j4) local veh = NetworkGetEntityFromNetworkId(netId) if DoesEntityExist(veh) then Entity(veh).state:set('jackStand1', j1, true) Entity(veh).state:set('jackStand2', j2, true) Entity(veh).state:set('jackStand3', j3, true) Entity(veh).state:set('jackStand4', j4, true) end end)
RegisterNetEvent('qb-mechanicjob:server:deleteJackStand', function(netId) local obj = NetworkGetEntityFromNetworkId(netId) if DoesEntityExist(obj) then DeleteEntity(obj) end end)
RegisterNetEvent('qb-mechanicjob:server:SaveVehicleProps', function(vehicleProps) if IsVehicleOwned(vehicleProps.plate) then MySQL.update('UPDATE player_vehicles SET mods = ? WHERE plate = ?', { json.encode(vehicleProps), vehicleProps.plate }) end end)

QBCore.Functions.CreateCallback('qb-mechanicjob:server:removeWheelFromVehicle', function(source, cb, netId, wheelIndex, offsetData, originalX, rimMod, rimType)
    local Player = QBCore.Functions.GetPlayer(source)
    local veh = NetworkGetEntityFromNetworkId(netId)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return cb(false) end

    local currentWheels = Entity(veh).state.removedWheels or {}
    local wheelInfo = { rim_type = rimType, rim_mod = rimMod, rim_health = 100, tyre_health = 100, is_custom = rimMod ~= -1 }
    
    if Player.Functions.AddItem('wheel_assembly', 1, false, wheelInfo) then
        currentWheels[tostring(wheelIndex)] = { pos = offsetData, x = originalX, info = wheelInfo }
        Entity(veh).state:set('removedWheels', currentWheels, true)
        TriggerClientEvent('inventory:client:ItemBox', source, QBCore.Shared.Items['wheel_assembly'], 'add')
        TriggerClientEvent('qb-inventory:client:updateInventory', source)
        cb(true)
    else
        TriggerClientEvent('QBCore:Notify', source, 'กระเป๋าเต็ม! ถอดล้อไม่ได้', 'error')
        cb(false)
    end
end)

QBCore.Functions.CreateCallback('qb-mechanicjob:server:dropItemAsProp', function(source, cb, propType)
    local Player = QBCore.Functions.GetPlayer(source)
    local item = Player.Functions.GetItemByName(propType)
    
    if item then
        local info = item.info
        Player.Functions.RemoveItem(propType, 1, item.slot)
        TriggerClientEvent('inventory:client:ItemBox', source, QBCore.Shared.Items[propType], 'remove')
        TriggerClientEvent('qb-inventory:client:updateInventory', source)
        cb(true, info)
    else
        cb(false, nil)
    end
end)

QBCore.Functions.CreateCallback('qb-mechanicjob:server:pickupProp', function(source, cb, itemName, info)
    local Player = QBCore.Functions.GetPlayer(source)
    if Player.Functions.AddItem(itemName, 1, false, info) then
        TriggerClientEvent('inventory:client:ItemBox', source, QBCore.Shared.Items[itemName], 'add')
        TriggerClientEvent('qb-inventory:client:updateInventory', source)
        cb(true)
    else
        cb(false)
    end
end)

QBCore.Functions.CreateUseableItem('tire_iron', function(source, item)
    TriggerClientEvent('qb-mechanicjob:client:useTireIron', source)
end)

QBCore.Functions.CreateCallback('qb-mechanicjob:server:craftWheelAssembly', function(source, cb)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player then return cb(false) end

    local rim = Player.Functions.GetItemByName('veh_rim')
    local tyre = Player.Functions.GetItemByName('veh_tyre')

    if rim and tyre then
        local assemblyInfo = {
            rim_type = rim.info.type or 0,
            rim_mod = rim.info.mod or -1,
            rim_health = rim.info.health or 100,
            tyre_health = tyre.info.health or 100,
            is_custom = (rim.info.mod or -1) ~= -1
        }
        
        Player.Functions.RemoveItem('veh_rim', 1, rim.slot)
        Player.Functions.RemoveItem('veh_tyre', 1, tyre.slot)
        TriggerClientEvent('inventory:client:ItemBox', source, QBCore.Shared.Items['veh_rim'], 'remove')
        TriggerClientEvent('inventory:client:ItemBox', source, QBCore.Shared.Items['veh_tyre'], 'remove')

        if Player.Functions.AddItem('wheel_assembly', 1, false, assemblyInfo) then
            TriggerClientEvent('inventory:client:ItemBox', source, QBCore.Shared.Items['wheel_assembly'], 'add')
            TriggerClientEvent('qb-inventory:client:updateInventory', source)
            cb(true)
        else
            Player.Functions.AddItem('veh_rim', 1, false, rim.info)
            Player.Functions.AddItem('veh_tyre', 1, false, tyre.info)
            TriggerClientEvent('qb-inventory:client:updateInventory', source)
            cb(false)
        end
    else
        cb(false)
    end
end)

QBCore.Functions.CreateCallback('qb-mechanicjob:server:splitWheelProp', function(source, cb, netId)
    local prop = NetworkGetEntityFromNetworkId(netId)
    if DoesEntityExist(prop) then
        DeleteEntity(prop)
        cb(true)
    else
        cb(false)
    end
end)

RegisterNetEvent('qb-mechanicjob:server:assembleWheelProp', function(netId, rimInfo)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    local tyreItem = Player.Functions.GetItemByName('veh_tyre')
    
    if tyreItem then
        local prop = NetworkGetEntityFromNetworkId(netId)
        if DoesEntityExist(prop) then
            local coords = GetEntityCoords(prop)
            local tyreInfo = tyreItem.info or {}
            
            local assemblyInfo = {
                rim_type = rimInfo.type or 0,
                rim_mod = rimInfo.mod or -1,
                rim_health = rimInfo.health or 100,
                tyre_health = tyreInfo.health or 100,
                is_custom = (rimInfo.mod or -1) ~= -1
            }
            
            Player.Functions.RemoveItem('veh_tyre', 1, tyreItem.slot)
            TriggerClientEvent('qb-inventory:client:updateInventory', src)
            DeleteEntity(prop)
            
            local propAssembly = CreateObject(HASH_ASSEMBLY, coords.x, coords.y, coords.z, true, true, true)
            Wait(200)
            Entity(propAssembly).state:set('itemData', assemblyInfo, true)
            
            TriggerClientEvent('QBCore:Notify', src, 'ประกอบชุดล้อเสร็จสิ้น วางอยู่บนพื้น', 'success')
        end
    else
        TriggerClientEvent('QBCore:Notify', src, 'คุณต้องมียาง (veh_tyre) ในกระเป๋าเพื่อประกอบ', 'error')
    end
end)

RegisterNetEvent('qb-mechanicjob:server:installWheelToVehicle', function(netId, index)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    local item = Player.Functions.GetItemByName('wheel_assembly')
    
    if item then
        Player.Functions.RemoveItem('wheel_assembly', 1, item.slot)
        TriggerClientEvent('qb-inventory:client:updateInventory', src)
        
        local veh = NetworkGetEntityFromNetworkId(netId)
        if DoesEntityExist(veh) then
            local currentWheels = Entity(veh).state.removedWheels or {}
            currentWheels[tostring(index)] = nil
            Entity(veh).state:set('removedWheels', currentWheels, true)
        end
    end
end)

QBCore.Functions.CreateUseableItem('wheel_assembly', function(source, item) TriggerClientEvent('qb-mechanicjob:client:holdItem', source, 'prop_wheel_01', 'wheel_assembly') end)
QBCore.Functions.CreateUseableItem('veh_rim', function(source, item) TriggerClientEvent('qb-mechanicjob:client:holdItem', source, 'prop_wheel_02', 'veh_rim') end)
QBCore.Functions.CreateUseableItem('veh_tyre', function(source, item) TriggerClientEvent('qb-mechanicjob:client:holdItem', source, 'prop_wheel_tyre', 'veh_tyre') end)

local performanceParts = { 'veh_armor', 'veh_brakes', 'veh_engine', 'veh_suspension', 'veh_transmission', 'veh_turbo' }
for i = 1, #performanceParts do QBCore.Functions.CreateUseableItem(performanceParts[i], function(source, item) local Player = QBCore.Functions.GetPlayer(source) if not Player or (Config.RequireJob and Player.PlayerData.job.type ~= 'mechanic') then return end TriggerClientEvent('qb-mechanicjob:client:installPart', source, item.name) end) end
local cosmeticParts = { 'veh_interior', 'veh_exterior', 'veh_wheels', 'veh_neons', 'veh_xenons', 'veh_tint', 'veh_plates' }
for i = 1, #cosmeticParts do QBCore.Functions.CreateUseableItem(cosmeticParts[i], function(source, item) local Player = QBCore.Functions.GetPlayer(source) if not Player or (Config.RequireJob and Player.PlayerData.job.type ~= 'mechanic') then return end TriggerClientEvent('qb-mechanicjob:client:installCosmetic', source, item.name) end) end

QBCore.Functions.CreateUseableItem('veh_toolbox', function(source) TriggerClientEvent('qb-mechanicjob:client:PartsMenu', source) end)
QBCore.Functions.CreateUseableItem('tunerlaptop', function(source) TriggerClientEvent('qb-mechanicjob:client:openChip', source) end)
QBCore.Functions.CreateUseableItem('nitrous', function(source) TriggerClientEvent('qb-mechanicjob:client:installNitrous', source) end)
QBCore.Functions.CreateUseableItem('tirerepairkit', function(source) TriggerClientEvent('qb-mechanicjob:client:repairTire', source) end)
QBCore.Functions.CreateUseableItem('repairkit', function(source) TriggerClientEvent('qb-mechanicjob:client:repairVehicle', source) end)
QBCore.Functions.CreateUseableItem('advancedrepairkit', function(source) TriggerClientEvent('qb-mechanicjob:client:repairVehicleFull', source) end)
QBCore.Functions.CreateUseableItem('cleaningkit', function(source) TriggerClientEvent('qb-mechanicjob:client:cleanVehicle', source) end)

QBCore.Commands.Add('fix', 'Repair your vehicle (Admin Only)', {}, false, function(source)
    local ped = GetPlayerPed(source)
    local vehicle = GetVehiclePedIsIn(ped, false)
    if not vehicle then return end
    local plate = Trim(GetVehicleNumberPlateText(vehicle))
    if vehicleComponents[plate] then for k in pairs(vehicleComponents[plate]) do vehicleComponents[plate][k] = 100 end end
    TriggerClientEvent('qb-mechanicjob:client:fixEverything', source)
end, 'admin')