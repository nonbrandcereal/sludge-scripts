local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
-- // change these values as you see fit
local CONFIG = {
    FireInterval = 0.02,
    AutoEquip = true,
    EquipCooldown = 0.5,
    AimAtHead = true,
    MaxRange = math.huge,
    FastShootSpeed = 0.001,
}

local STATE = { Enabled = true }
if getgenv then
    getgenv().GunAutoFarm = STATE
end
-- ok maybe don't touch anything down there
local player = Players.LocalPlayer
local Guns = require(ReplicatedStorage.ModularSystems.Local.Client.ItemControl.Guns)
local EntityControl = require(ReplicatedStorage.ModularSystems.Local.Client.Round.EntityControl)
local lastEquipAttempt = 0

local function getCharacter()
    local char = player.Character
    if not char then
        return nil
    end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then
        return nil
    end
    return char, hum
end

local function getGunTool(char)
    for _, tool in ipairs(char:GetChildren()) do
        if tool:IsA("Tool") and tool:GetAttribute("ItemType") == 1 then
            local assoc = tool:GetAttribute("ItemAssociate")
            if assoc and Guns.gunDatabase[assoc] and tool:FindFirstChild("BaseAttach") then
                return tool
            end
        end
    end
    return nil
end

local function equipGunFromBackpack(hum)
    if os.clock() - lastEquipAttempt < CONFIG.EquipCooldown then
        return
    end
    lastEquipAttempt = os.clock()
    local backpack = player:FindFirstChildOfClass("Backpack")
    if not backpack then
        return
    end
    for _, tool in ipairs(backpack:GetChildren()) do
        if tool:IsA("Tool") and tool:GetAttribute("ItemType") == 1 then
            pcall(function()
                hum:EquipTool(tool)
            end)
            return
        end
    end
end

local function getEntitiesFolder()
    local content = workspace:FindFirstChild("Content")
    local clones = content and content:FindFirstChild("Clones")
    local client = clones and clones:FindFirstChild("Client")
    return client and client:FindFirstChild("Entities")
end

local function isAlive(model)
    local configObj = model:FindFirstChild("EntityControllerObject")
    local config = configObj and configObj.Value
    if config then
        local attr = config:GetAttribute("Health")
        if attr ~= nil then
            return attr > 0
        end
        local record = EntityControl.entityDatabase[config]
        if record then
            return not record.isDead and (record.health or 0) > 0
        end
    end
    return true
end

local function getNearestTarget()
    local folder = getEntitiesFolder()
    local camera = workspace.CurrentCamera
    if not folder or not camera then
        return nil
    end
    local camPos = camera.CFrame.Position
    local bestPos = nil
    local bestDist = math.huge
    for _, model in ipairs(folder:GetChildren()) do
        if model:IsA("Model") and isAlive(model) then
            local part
            if CONFIG.AimAtHead then
                part = model:FindFirstChild("Head")
            end
            part = part or model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
            local pos = part and part.Position or model:GetPivot().Position
            local dist = (pos - camPos).Magnitude
            if dist < bestDist and dist <= CONFIG.MaxRange then
                bestPos = pos
                bestDist = dist
            end
        end
    end
    return bestPos
end

local function buffAllGuns()
    for _, gun in pairs(Guns.gunDatabase) do
        local values = gun.values
        if type(values) == "table" then
            values.shootSpeed = CONFIG.FastShootSpeed
            if values.reloadSpeed then
                values.reloadSpeed = CONFIG.FastShootSpeed
            end
            values.ammo = values.ammoBase or values.ammo
            values.ammoMax = values.ammoMaxBase or values.ammoMax
            values.canShoot = true
            values.canReload = true
            values.isReloading = false
            if values.overheatFactor ~= nil then
                values.overheatFactor = values.overheatMax or 1
            end
        end
    end
end

local function tick()
    local char, hum = getCharacter()
    if not char then
        return
    end

    local tool = getGunTool(char)
    if not tool then
        if CONFIG.AutoEquip then
            equipGunFromBackpack(hum)
        end
        return
    end

    local aimPos = getNearestTarget()
    if not aimPos then
        return
    end

    pcall(function()
        Guns:Shoot(tool, aimPos, false)
    end)
end

task.spawn(function()
    while STATE.Enabled do
        pcall(function()
            buffAllGuns()
            tick()
        end)
        task.wait(CONFIG.FireInterval)
    end
end)
