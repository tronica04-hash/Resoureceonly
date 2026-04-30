local QBCore = exports['qb-core']:GetCoreObject()
local isDoingMinigame = false
local attachingVeh = nil
local attachingIndex = nil

heldWheelProp = nil
heldWheelType = nil 

local PropOffsets = {
    ['prop_wheel_01']   = { loc = vec3(0.1, 0.08, 0.25), rot = vec3(190.0, 0.0, 0.0) }, 
    ['prop_wheel_rim_01'] = { loc = vec3(0.1, 0.08, 0.25), rot = vec3(190.0, 0.0, 0.0) }, 
    ['prop_wheel_tyre'] = { loc = vec3(0.0, 0.15, 0.25), rot = vec3(190.0, 0.0, 0.0) }  
}

local PROP_ASSEMBLY = `prop_wheel_01`
local PROP_RIM = `prop_wheel_rim_01`
local PROP_TYRE = `prop_wheel_tyre`

local function RaycastToGround(coords)
    local ray = StartShapeTestRay(coords.x, coords.y, coords.z + 1.0, coords.x, coords.y, coords.z - 10.0, 1, PlayerPedId(), 0)
    local _, hit, hitPos, _, _ = GetShapeTestResult(ray)
    if hit == 1 then return hitPos.z else return coords.z - 0.95 end
end

local function UpdateVehiclePhysics(veh)
    if not DoesEntityExist(veh) then return end
    SetTimeout(500, function()
        if DoesEntityExist(veh) then
            local removedWheels = Entity(veh).state.removedWheels or {}
            local driveBias = GetVehicleHandlingFloat(veh, 'CHandlingData', 'fDriveBiasFront')
            local canMove = true

            if driveBias > 0.5 then 
                if removedWheels["0"] or removedWheels["1"] then canMove = false end
            elseif driveBias < 0.5 then 
                if removedWheels["4"] or removedWheels["5"] then canMove = false end
            else 
                local missing = 0
                for _, _ in pairs(removedWheels) do missing = missing + 1 end
                if missing > 1 then canMove = false end
            end

            if not canMove then SetVehicleEnginePowerMultiplier(veh, 0.0) 
            else
                SetVehicleEnginePowerMultiplier(veh, 1.0)
                ApplyForceToEntity(veh, 3, 0.0, 0.0, 0.1, 0.0, 0.0, 0.0, 0, false, false, true, false, false)
            end
        end
    end)
end

local function GetExactWheelPos(vehicle, wheelIndex)
    local removedWheels = Entity(vehicle).state.removedWheels or {}
    local savedData = removedWheels[tostring(wheelIndex)]
    if type(savedData) == 'table' and savedData.pos then return GetOffsetFromEntityInWorldCoords(vehicle, savedData.pos.x, savedData.pos.y, savedData.pos.z) end

    local wIndex = tonumber(wheelIndex)
    local numWheels = GetVehicleNumberOfWheels(vehicle)
    local boneName = nil

    if wIndex == 0 then boneName = 'wheel_lf'
    elseif wIndex == 1 then boneName = 'wheel_rf'
    elseif wIndex == 2 then boneName = (numWheels > 4) and 'wheel_lm' or 'wheel_lr'
    elseif wIndex == 3 then boneName = (numWheels > 4) and 'wheel_rm' or 'wheel_rr'
    elseif wIndex == 4 then boneName = 'wheel_lr'
    elseif wIndex == 5 then boneName = 'wheel_rr' end
    
    if boneName then
        local boneIndex = GetEntityBoneIndexByName(vehicle, boneName)
        if boneIndex ~= -1 then return GetWorldPositionOfEntityBone(vehicle, boneIndex) end
    end
    return nil
end

function AttachWheelToHands(propModelName, propType)
    if heldWheelProp then DeleteEntity(heldWheelProp) end
    
    local ped = PlayerPedId()
    local modelHash = type(propModelName) == 'string' and GetHashKey(propModelName) or propModelName
    if not IsModelValid(modelHash) then return end
    
    RequestModel(modelHash)
    local timeout = 0
    while not HasModelLoaded(modelHash) and timeout < 50 do Wait(10) timeout = timeout + 1 end
    
    local prop = CreateObject(modelHash, GetEntityCoords(ped), true, true, true)
    local boneIndex = GetPedBoneIndex(ped, 28422)
    
    local offsets = PropOffsets[propModelName] or { loc = vec3(0.1, 0.08, 0.25), rot = vec3(190.0, 0.0, 0.0) }
    
    AttachEntityToEntity(prop, ped, boneIndex, offsets.loc.x, offsets.loc.y, offsets.loc.z, offsets.rot.x, offsets.rot.y, offsets.rot.z, true, false, false, false, 2, true)
    SetModelAsNoLongerNeeded(modelHash)
    
    RequestAnimDict('anim@heists@box_carry@')
    while not HasAnimDictLoaded('anim@heists@box_carry@') do Wait(10) end
    TaskPlayAnim(ped, 'anim@heists@box_carry@', 'idle', 5.0, 1.0, -1, 49, 0.0, false, false, false)
    
    heldWheelProp = prop
    heldWheelType = propType
end

RegisterNetEvent('qb-mechanicjob:client:holdItem', function(propModelName, propType)
    AttachWheelToHands(propModelName, propType)
end)

CreateThread(function()
    while true do
        local sleep = 1000
        if heldWheelProp and DoesEntityExist(heldWheelProp) then
            sleep = 0
            DisableControlAction(0, 24, true)
            DisableControlAction(0, 25, true)
            DisableControlAction(0, 140, true)
            DisableControlAction(0, 141, true)
            DisableControlAction(0, 142, true)
        end
        Wait(sleep)
    end
end)

CreateThread(function()
    RequestAnimDict('pickup_object')
    while not HasAnimDictLoaded('pickup_object') do Wait(10) end

    exports['qb-target']:AddTargetModel(PROP_ASSEMBLY, {
        options = {
            {
                type = "client",
                action = function(entity)
                    local info = Entity(entity).state.itemData
                    if not info then return end
                    QBCore.Functions.TriggerCallback('qb-mechanicjob:server:checkItem', function(hasItem)
                        if hasItem then
                            QBCore.Functions.Progressbar("split_wheel", "กำลังแยกยางออกจากแม็ก...", 5000, false, true, {
                                disableMovement = true, disableCombat = true,
                            }, { animDict = "amb@world_human_vehicle_mechanic@male@base", anim = "base", flags = 1 }, 
                            {}, {}, function()
                                QBCore.Functions.TriggerCallback('qb-mechanicjob:server:splitWheelProp', function(success)
                                    if success then
                                        ClearPedTasks(PlayerPedId())
                                        local coords = GetEntityCoords(entity)
                                        local rimInfo = { type = info.rim_type or 0, mod = info.rim_mod or -1, health = info.rim_health or 100 }
                                        local tyreInfo = { brand = "Standard", health = info.tyre_health or 100 }
                                        
                                        local propRim = CreateObject(`prop_wheel_rim_01`, coords.x - 0.5, coords.y, coords.z, true, true, true)
                                        PlaceObjectOnGroundProperly(propRim)
                                        SetNetworkIdExistsOnAllMachines(NetworkGetNetworkIdFromEntity(propRim), true)
                                        Entity(propRim).state:set('itemData', rimInfo, true)
                                        
                                        local propTyre = CreateObject(`prop_wheel_tyre`, coords.x + 0.5, coords.y, coords.z, true, true, true)
                                        PlaceObjectOnGroundProperly(propTyre)
                                        SetNetworkIdExistsOnAllMachines(NetworkGetNetworkIdFromEntity(propTyre), true)
                                        Entity(propTyre).state:set('itemData', tyreInfo, true)
                                    end
                                end, NetworkGetNetworkIdFromEntity(entity))
                            end)
                        else
                            QBCore.Functions.Notify('คุณไม่มีเหล็กงัดยาง (tire_iron)', 'error')
                        end
                    end, 'tire_iron')
                end,
                icon = "fas fa-tools", label = "แยกยางและแม็ก",
            },
            {
                type = "client",
                action = function(entity)
                    local info = Entity(entity).state.itemData
                    TaskPlayAnim(PlayerPedId(), 'pickup_object', 'pickup_low', 8.0, -8.0, 1000, 48, 0, false, false, false)
                    Wait(800)
                    QBCore.Functions.TriggerCallback('qb-mechanicjob:server:pickupProp', function(success)
                        if success then
                            DeleteEntity(entity)
                            AttachWheelToHands('prop_wheel_01', 'wheel_assembly')
                        else
                            QBCore.Functions.Notify('กระเป๋าเต็ม!', 'error')
                        end
                    end, 'wheel_assembly', info)
                end,
                icon = "fas fa-hand-holding", label = "เก็บชุดล้อ",
            },
        }, distance = 2.0
    })

    exports['qb-target']:AddTargetModel(PROP_RIM, {
        options = {
            {
                type = "client",
                action = function(entity)
                    local info = Entity(entity).state.itemData
                    if not info then return end
                    QBCore.Functions.Progressbar("assemble_wheel", "กำลังประกอบยางเข้ากับแม็ก...", 6000, false, true, {
                        disableMovement = true, disableCombat = true,
                    }, { animDict = "amb@world_human_vehicle_mechanic@male@base", anim = "base", flags = 1 }, 
                    {}, {}, function()
                        QBCore.Functions.TriggerCallback('qb-mechanicjob:server:checkItem', function(hasItem)
                            if hasItem then
                                TriggerServerEvent('qb-mechanicjob:server:assembleWheelProp', NetworkGetNetworkIdFromEntity(entity), info)
                            else
                                QBCore.Functions.Notify('คุณไม่มีเหล็กงัดยาง (tire_iron)', 'error')
                            end
                            ClearPedTasks(PlayerPedId())
                        end, 'tire_iron')
                    end)
                end,
                icon = "fas fa-wrench", label = "ประกอบยางเข้าแม็ก",
            },
            {
                type = "client",
                action = function(entity)
                    local info = Entity(entity).state.itemData
                    TaskPlayAnim(PlayerPedId(), 'pickup_object', 'pickup_low', 8.0, -8.0, 1000, 48, 0, false, false, false)
                    Wait(800)
                    QBCore.Functions.TriggerCallback('qb-mechanicjob:server:pickupProp', function(success)
                        if success then
                            DeleteEntity(entity)
                        else
                            QBCore.Functions.Notify('กระเป๋าเต็ม!', 'error')
                        end
                    end, 'veh_rim', info)
                end,
                icon = "fas fa-hand-holding", label = "เก็บล้อแม็ก",
            },
        }, distance = 2.0
    })

    exports['qb-target']:AddTargetModel(PROP_TYRE, {
        options = {
            {
                type = "client",
                action = function(entity)
                    local info = Entity(entity).state.itemData
                    TaskPlayAnim(PlayerPedId(), 'pickup_object', 'pickup_low', 8.0, -8.0, 1000, 48, 0, false, false, false)
                    Wait(800)
                    QBCore.Functions.TriggerCallback('qb-mechanicjob:server:pickupProp', function(success)
                        if success then
                            DeleteEntity(entity)
                        else
                            QBCore.Functions.Notify('กระเป๋าเต็ม!', 'error')
                        end
                    end, 'veh_tyre', info)
                end,
                icon = "fas fa-hand-holding", label = "เก็บยางรถยนต์",
            },
        }, distance = 2.0
    })
end)

CreateThread(function()
    while true do
        local sleep = 1000
        local ped = PlayerPedId()
        local pCoords = GetEntityCoords(ped)

        if isRepairingTire or (heldWheelProp and heldWheelType == 'wheel_assembly') then
            local veh, dist = QBCore.Functions.GetClosestVehicle()
            if dist > 15.0 then isRepairingTire = false
            elseif veh ~= 0 and DoesEntityExist(veh) and Entity(veh).state.IsVehicleRaised then
                sleep = 0
                local wheelCount = GetVehicleNumberOfWheels(veh)
                
                for i = 0, wheelCount - 1 do
                    local wheelPos = GetExactWheelPos(veh, i)
                    local removedWheels = Entity(veh).state.removedWheels or {}
                    
                    if wheelPos and #(pCoords - wheelPos) < 1.5 then
                        
                        -- ถอดล้อ
                        if not removedWheels[tostring(i)] and isRepairingTire and not heldWheelProp then
                            Draw3DText(wheelPos.x, wheelPos.y, wheelPos.z + 0.3, 'Press [E] to remove wheel')
                            if IsControlJustReleased(0, 38) and not isDoingMinigame then
                                isDoingMinigame = true
                                NetworkRequestControlOfEntity(veh)
                                SetEntityAsMissionEntity(veh, true, true)
                                local success = exports['ls_bolt_minigame']:BoltMinigame(veh, i, false, true, wheelPos)
                                
                                if success then
                                    ClearPedTasksImmediately(ped)
                                    local netId = NetworkGetNetworkIdFromEntity(veh)
                                    local offset = GetOffsetFromEntityGivenWorldCoords(veh, wheelPos.x, wheelPos.y, wheelPos.z)
                                    local originalX = GetVehicleWheelXOffset(veh, i)
                                    local rimMod = GetVehicleMod(veh, 23)
                                    local rimType = GetVehicleWheelType(veh)
                                    
                                    QBCore.Functions.TriggerCallback('qb-mechanicjob:server:removeWheelFromVehicle', function(cbSuccess)
                                        if cbSuccess then
                                            AttachWheelToHands('prop_wheel_01', 'wheel_assembly')
                                            SetVehicleWheelXOffset(veh, i, 9999.0)
                                            isRepairingTire = false
                                            UpdateVehiclePhysics(veh)
                                        end
                                        isDoingMinigame = false
                                    end, netId, i, offset, originalX, rimMod, rimType)
                                else
                                    isDoingMinigame = false
                                end
                            end

                        -- โหมด 2: ใส่ล้อ
                        elseif removedWheels[tostring(i)] and heldWheelProp and heldWheelType == 'wheel_assembly' then
                            Draw3DText(wheelPos.x, wheelPos.y, wheelPos.z + 0.3, '[E] ติดตั้งล้อ')
                            if IsControlJustReleased(0, 38) and not isDoingMinigame then
                                isDoingMinigame = true
                                attachingVeh, attachingIndex = veh, i
                                
                                NetworkRequestControlOfEntity(veh)
                                SetEntityVisible(heldWheelProp, false, false) 
                                
                                local itemData = Entity(heldWheelProp).state.itemData
                                if itemData then
                                    if itemData.is_custom then
                                        SetVehicleWheelType(veh, itemData.rim_type)
                                        SetVehicleMod(veh, 23, itemData.rim_mod, false)
                                    else
                                        SetVehicleMod(veh, 23, -1, false)
                                    end
                                end
                                SetVehicleWheelXOffset(veh, i, removedWheels[tostring(i)].x or 0.0)
                                
                                local success = exports['ls_bolt_minigame']:BoltMinigame(veh, i, true, true, wheelPos)
                                ClearPedTasksImmediately(ped)
                                
                                if success then
                                    local originalX = removedWheels[tostring(i)].x or 0.0
                                    SetVehicleWheelXOffset(veh, i, originalX) 
                                    
                                    local currentWheels = Entity(veh).state.removedWheels or {}
                                    currentWheels[tostring(i)] = nil
                                    Entity(veh).state:set('removedWheels', currentWheels, true)
                                    
                                    DeleteEntity(heldWheelProp)
                                    heldWheelProp = nil
                                    heldWheelType = nil
                                    
                                    UpdateVehiclePhysics(veh)
                                    TriggerServerEvent('qb-mechanicjob:server:installWheelToVehicle', NetworkGetNetworkIdFromEntity(veh), i)
                                else
                                    SetEntityVisible(heldWheelProp, true, false)
                                    SetVehicleWheelXOffset(veh, i, 9999.0)
                                end
                                isDoingMinigame = false
                                attachingVeh, attachingIndex = nil, nil
                            end
                        end

                    end
                end
            end
        end
        Wait(sleep)
    end
end)

CreateThread(function()
    while true do
        if heldWheelProp then
            Wait(0)
            if IsControlJustReleased(0, 73) then 
                local ped = PlayerPedId()
                local coords = GetEntityCoords(ped)
                local forward = GetEntityForwardVector(ped)
                local spawnPos = coords + (forward * 0.8)
                spawnPos = vector3(spawnPos.x, spawnPos.y, RaycastToGround(spawnPos))
                
                local dropType = heldWheelType
                local modelStr = 'prop_wheel_01'
                if dropType == 'veh_rim' then modelStr = 'prop_wheel_rim_01'
                elseif dropType == 'veh_tyre' then modelStr = 'prop_wheel_tyre' end
                
                DeleteEntity(heldWheelProp)
                ClearPedTasksImmediately(ped)
                heldWheelProp = nil
                heldWheelType = nil
                
                QBCore.Functions.TriggerCallback('qb-mechanicjob:server:dropItemAsProp', function(success, info)
                    if success then
                        local prop = CreateObject(GetHashKey(modelStr), spawnPos.x, spawnPos.y, spawnPos.z, true, true, true)
                        PlaceObjectOnGroundProperly(prop)
                        local netId = NetworkGetNetworkIdFromEntity(prop)
                        SetNetworkIdExistsOnAllMachines(netId, true)
                        Entity(prop).state:set('itemData', info, true)
                    else
                        QBCore.Functions.Notify('ไม่พบไอเทมในกระเป๋า', 'error')
                    end
                end, dropType)
            end
        else
            Wait(500)
        end
    end
end)

local cachedVehicles = {}
CreateThread(function()
    while true do
        Wait(1000)
        local pedCoords = GetEntityCoords(PlayerPedId())
        local pool = GetGamePool('CVehicle')
        local temp = {}
        for i=1, #pool do
            local veh = pool[i]
            if #(pedCoords - GetEntityCoords(veh)) < 50.0 then
                local state = Entity(veh).state.removedWheels
                if state then temp[#temp+1] = { entity = veh, wheels = state } end
            end
        end
        cachedVehicles = temp
    end
end)

-- [แก้บัครถเด้ง] ลบความกว้างหน้ายาง ทำให้รถไถลได้สมูทขึ้น
CreateThread(function()
    while true do
        Wait(0)
        for i=1, #cachedVehicles do
            local vData = cachedVehicles[i]
            if DoesEntityExist(vData.entity) then
                for wIndexStr, _ in pairs(vData.wheels) do
                    local wIndex = tonumber(wIndexStr)
                    if wIndex and not (attachingVeh == vData.entity and attachingIndex == wIndex) then
                        if GetVehicleWheelXOffset(vData.entity, wIndex) < 9000.0 then
                            SetVehicleWheelXOffset(vData.entity, wIndex, 9999.0)
                        end
                        -- บังคับลด Collider เพื่อลดแรงต้านเวลาท้องรถครูดพื้น (Anti-Bounce)
                        SetVehicleTyreFixed(vData.entity, wIndex)
                        SetVehicleWheelTireColliderWidth(vData.entity, wIndex, 0.0)
                    end
                end
            end
        end
    end
end)

RegisterNetEvent('qb-mechanicjob:client:useTireIron', function()
    local ped = PlayerPedId()
    QBCore.Functions.TriggerCallback('qb-mechanicjob:server:checkItem', function(hasRim)
        QBCore.Functions.TriggerCallback('qb-mechanicjob:server:checkItem', function(hasTyre)
            if hasRim and hasTyre then
                QBCore.Functions.Progressbar("craft_wheel", "กำลังประกอบล้อ...", 5000, false, true, {
                    disableMovement = true, disableCombat = true,
                }, { animDict = "amb@world_human_vehicle_mechanic@male@base", anim = "base", flags = 1 },
                {}, {}, function()
                    QBCore.Functions.TriggerCallback('qb-mechanicjob:server:craftWheelAssembly', function(success)
                        if success then
                            ClearPedTasks(ped)
                            AttachWheelToHands('prop_wheel_01', 'wheel_assembly')
                            QBCore.Functions.Notify('ประกอบล้อสำเร็จ!', 'success')
                        else
                            ClearPedTasks(ped)
                            QBCore.Functions.Notify('กระเป๋าเต็ม หรือเกิดข้อผิดพลาด', 'error')
                        end
                    end)
                end)
            else
                QBCore.Functions.Notify('คุณต้องมียาง (veh_tyre) และล้อแม็ก (veh_rim) ในกระเป๋า', 'error')
            end
        end, 'veh_tyre')
    end, 'veh_rim')
end)

RegisterNetEvent('qb-mechanicjob:client:DropWheelItem', function(itemName, info)
    local ped = PlayerPedId()
    local coords = GetEntityCoords(ped)
    local forward = GetEntityForwardVector(ped)
    local spawnPos = coords + (forward * 0.8)
    spawnPos = vector3(spawnPos.x, spawnPos.y, RaycastToGround(spawnPos))
    
    local modelStr = 'prop_wheel_01'
    if itemName == 'veh_rim' then modelStr = 'prop_wheel_rim_01'
    elseif itemName == 'veh_tyre' then modelStr = 'prop_wheel_tyre' end
    
    TaskPlayAnim(ped, 'pickup_object', 'putdown_low', 8.0, -8.0, 1000, 48, 0, false, false, false)
    Wait(500)
    
    local prop = CreateObject(GetHashKey(modelStr), spawnPos.x, spawnPos.y, spawnPos.z, true, true, true)
    PlaceObjectOnGroundProperly(prop)
    local netId = NetworkGetNetworkIdFromEntity(prop)
    SetNetworkIdExistsOnAllMachines(netId, true)
    Entity(prop).state:set('itemData', info, true)
end)