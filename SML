local CONFIG = {
    enabledOnStart = false,
    updateRate = 0.05,
    hudRate = 0.15,
    justinLapAt = 0.30,
    brookFlashDuration = 0.55,
    stopKey = Enum.KeyCode.RightShift,
    debug = true,
}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

local function waitChild(parent, name)
    local child = parent:WaitForChild(name, 30)
    assert(child, "missing " .. name)
    return child
end

local RS = ReplicatedStorage
local WS = Workspace
local Seconds = waitChild(RS, "Seconds")
local NightLength = waitChild(RS, "NightLength")
local NightSelected = waitChild(RS, "NightSelected")
local CharacterAIs = waitChild(RS, "CharacterAIs")
local DoorClosed = waitChild(RS, "DoorClosed")
local DoorFlash = waitChild(RS, "DoorFlash")
local CameraFlash = waitChild(RS, "CameraFlash")
local CurrentCamera = waitChild(RS, "CurrentCamera")
local HasBall = waitChild(RS, "HasBall")
local LapComplete = waitChild(RS, "LapComplete")
local NightStarted = waitChild(RS, "NightStarted")
local NightWon = waitChild(RS, "NightWon")
local NightLost = waitChild(RS, "NightLost")
local Jumpscared = waitChild(RS, "Jumpscared")
local Nodes = waitChild(WS, "Nodes")
local Parts = waitChild(WS, "Parts")
local HarryDoor = waitChild(Nodes, "HarryDoor")
local DeweyDoor = waitChild(Nodes, "DeweyDoor")
local OutsideMap = waitChild(Nodes, "OutsideMap")
local BrookNodes = waitChild(Nodes, "BrookBadthings")
local Ball = waitChild(Parts, "Ball")
local BallHitbox = waitChild(Ball, "Hitbox")
local Train = waitChild(Parts, "thomas")
local TrainHighlight = waitChild(Train, "Highlight")
local CameraMap = PlayerGui:FindFirstChild("CameraMap")
local MainMenu = PlayerGui:FindFirstChild("MainMenu")
local NightSelect = PlayerGui:FindFirstChild("NightSelect")
local DiedTo = PlayerGui:FindFirstChild("DiedTo")
local SixAM = PlayerGui:FindFirstChild("6AM")
local GameOver = PlayerGui:FindFirstChild("GameOver")
local CustomNight = PlayerGui:FindFirstChild("CustomNight")

local state = {
    enabled = CONFIG.enabledOnStart,
    action = "Paused",
    lastLog = nil,
    nextHudUpdate = 0,
    nextJustinLap = 0,
    brookFlashStarted = nil,
    hoverText = "none",
    hoverObject = nil,
    ownedDoor = false,
    jeffreyScript = nil,
    jeffreyClick = nil,
    jeffreyCamera = nil,
    connections = {},
}

local HoverChanged = PlayerGui:FindFirstChild("SMLTestHoverChanged")
if not HoverChanged then
    HoverChanged = Instance.new("BindableEvent")
    HoverChanged.Name = "SMLTestHoverChanged"
    HoverChanged.Parent = PlayerGui
end

local function log(message)
    if CONFIG.debug and state.lastLog ~= message then
        state.lastLog = message
        print("[SMLTestBot] " .. message)
    end
end

local function setAction(message)
    if state.action == message then return end
    state.action = message
    log(message)
end

local function setValue(object, value)
    if object and object.Value ~= value then
        object.Value = value
    end
end

local function getAI(name)
    local value = CharacterAIs:FindFirstChild(name)
    return value and value.Value or 0
end

local function getCharacterAtDoor(name, door)
    local model = WS:FindFirstChild(name)
    local root = model and model:FindFirstChild("HumanoidRootPart")
    return root ~= nil and (root.Position - door.Position).Magnitude < 7
end

local function formatCamera(name)
    local number = name:match("%d+")
    return number and string.format("Cam%02d", tonumber(number)) or name
end

local function getBrookCamera()
    local brook = WS:FindFirstChild("Brook")
    if not brook then return nil end

    local ok, position = pcall(function()
        return brook:GetPivot().Position
    end)
    if not ok or not position or (position - OutsideMap.Position).Magnitude < 25 then
        return nil
    end

    local closestDistance = math.huge
    local closestCamera
    for _, folder in ipairs(BrookNodes:GetChildren()) do
        for _, node in ipairs(folder:GetChildren()) do
            if node:IsA("BasePart") then
                local distance = (node.Position - position).Magnitude
                if distance < closestDistance then
                    closestDistance = distance
                    closestCamera = formatCamera(folder.Name)
                end
            end
        end
    end

    if closestDistance <= 8 then
        return closestCamera
    end
    return nil
end

local function countBeanTowers()
    local count = 0
    for _, object in ipairs(WS:GetChildren()) do
        if object.Name == "GreenBeanTower" and object:IsA("Model") then
            count = count + 1
        end
    end
    return count
end

local function getJeffreyClick()
    local characters = waitChild(LocalPlayer:WaitForChild("PlayerScripts"), "Characters")
    local scriptObject = waitChild(characters, "Jeffrey")
    if state.jeffreyScript == scriptObject and state.jeffreyClick then
        return state.jeffreyClick, state.jeffreyCamera
    end

    assert(type(getgc) == "function" and type(getupvalues) == "function"
        and type(hookmetamethod) == "function" and type(newcclosure) == "function"
        and type(getnamecallmethod) == "function",
        "Jeffrey automation requires executor introspection and hook functions")

    local handler
    for _, object in ipairs(getgc()) do
        if type(object) == "function"
            and debug.info(object, "n") == "handleClick"
            and debug.info(object, "s") == scriptObject:GetFullName()
        then
            assert(not handler, "multiple Jeffrey click handlers found")
            handler = object
        end
    end
    assert(handler, "Jeffrey click handler not found")

    local camera
    for _, value in pairs(getupvalues(handler)) do
        if typeof(value) == "Instance" and value:IsA("Camera") then
            assert(not camera, "multiple cameras found in Jeffrey click handler")
            camera = value
        end
    end
    assert(camera, "Jeffrey click handler camera not found")
    state.jeffreyScript = scriptObject
    state.jeffreyClick = handler
    state.jeffreyCamera = camera
    return handler, camera
end

local function handleJeffrey()
    local handler, camera = getJeffreyClick()
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Include
    params.FilterDescendantsInstances = { WS }

    for _, tower in ipairs(WS:GetChildren()) do
        if tower.Name == "GreenBeanTower" and tower:IsA("Model") then
            local hitbox = tower:FindFirstChild("Hitbox")
            if hitbox and hitbox:IsA("BasePart") then
                local offset = hitbox.Position - camera.CFrame.Position
                if offset.Magnitude > 0 then
                    local hit = WS:Raycast(camera.CFrame.Position, offset.Unit * 1000, params)
                    if hit and hit.Instance:IsDescendantOf(tower) then
                        local thread = coroutine.running()
                        local original
                        local active = true
                        original = hookmetamethod(game, "__namecall", newcclosure(function(object, ...)
                            if active and coroutine.running() == thread and object == WS
                                and getnamecallmethod() == "Raycast"
                            then
                                local args = { ... }
                                return original(object, args[1], (hitbox.Position - args[1]).Unit * 1000, args[3])
                            end
                            return original(object, ...)
                        end))

                        local hadBall = HasBall.Value
                        HasBall.Value = true
                        local ok, err = pcall(handler)
                        active = false
                        local restored, restoreErr = pcall(hookmetamethod, game, "__namecall", original)
                        HasBall.Value = hadBall
                        assert(restored, "failed to restore raycast hook: " .. tostring(restoreErr))
                        assert(ok, "Jeffrey click failed: " .. tostring(err))
                        assert(not tower.Parent, "Jeffrey click did not clear the tower")
                        setAction("Cleared Jeffrey tower")
                        return
                    end
                end
            end
        end
    end
    setAction("Jeffrey towers blocked or missing hitboxes")
end

local function getHoveredTarget()
    local camera = WS.CurrentCamera
    if not camera then return nil, nil end

    local mouse = UserInputService:GetMouseLocation()
    local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { LocalPlayer.Character }
    local result = WS:Raycast(ray.Origin, ray.Direction * 1000, params)
    if not result then return nil, nil end

    if result.Instance == BallHitbox and result.Distance <= 25 then
        return "Ball", Ball
    end

    local tower = result.Instance:FindFirstAncestor("GreenBeanTower")
    if tower and tower:IsA("Model") then
        return "Jeffrey tower", tower
    end
    return nil, nil
end

local function updateHover()
    local kind, object = getHoveredTarget()
    local text = kind or "none"
    if state.hoverText == text and state.hoverObject == object then return end

    state.hoverText = text
    state.hoverObject = object
    HoverChanged:Fire(text, object)
    log("hover: " .. text)
end

local releaseOwnedState

local function createHud()
    local old = PlayerGui:FindFirstChild("SMLTestBotHud")
    if old then old:Destroy() end

    local gui = Instance.new("ScreenGui")
    gui.Name = "SMLTestBotHud"
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 900
    gui.Parent = PlayerGui

    local frame = Instance.new("Frame")
    frame.Name = "Panel"
    frame.Position = UDim2.fromOffset(14, 14)
    frame.Size = UDim2.fromOffset(320, 236)
    frame.BackgroundColor3 = Color3.fromRGB(20, 27, 26)
    frame.BackgroundTransparency = 0.08
    frame.BorderSizePixel = 0
    frame.Active = true
    frame.Parent = gui

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 6)
    corner.Parent = frame

    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromRGB(83, 123, 108)
    stroke.Transparency = 0.2
    stroke.Parent = frame

    local title = Instance.new("TextLabel")
    title.Name = "Title"
    title.Position = UDim2.fromOffset(10, 7)
    title.Size = UDim2.new(1, -20, 0, 22)
    title.BackgroundTransparency = 1
    title.Font = Enum.Font.Code
    title.TextSize = 14
    title.TextColor3 = Color3.fromRGB(245, 248, 245)
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Text = "sml autoplay ft. cllaude cuz i cant make ui for shi"
    title.Parent = frame

    local threats = Instance.new("TextLabel")
    threats.Name = "Threats"
    threats.Position = UDim2.fromOffset(10, 34)
    threats.Size = UDim2.new(1, -20, 0, 142)
    threats.BackgroundTransparency = 1
    threats.Font = Enum.Font.Code
    threats.TextSize = 13
    threats.TextColor3 = Color3.fromRGB(194, 221, 207)
    threats.TextXAlignment = Enum.TextXAlignment.Left
    threats.TextYAlignment = Enum.TextYAlignment.Top
    threats.Text = "Reading game state..."
    threats.Parent = frame

    local action = Instance.new("TextLabel")
    action.Name = "Action"
    action.Position = UDim2.fromOffset(10, 177)
    action.Size = UDim2.new(1, -20, 0, 20)
    action.BackgroundTransparency = 1
    action.Font = Enum.Font.Code
    action.TextSize = 12
    action.TextColor3 = Color3.fromRGB(239, 191, 111)
    action.TextXAlignment = Enum.TextXAlignment.Left
    action.Text = "Action: Paused"
    action.Parent = frame

    local toggle = Instance.new("TextButton")
    toggle.Name = "Toggle"
    toggle.Position = UDim2.fromOffset(10, 204)
    toggle.Size = UDim2.fromOffset(102, 24)
    toggle.BackgroundColor3 = Color3.fromRGB(60, 83, 72)
    toggle.BorderSizePixel = 0
    toggle.Font = Enum.Font.Code
    toggle.TextSize = 12
    toggle.TextColor3 = Color3.fromRGB(255, 255, 255)
    toggle.Parent = frame

    local toggleCorner = Instance.new("UICorner")
    toggleCorner.CornerRadius = UDim.new(0, 4)
    toggleCorner.Parent = toggle

    local hint = Instance.new("TextLabel")
    hint.Name = "Hint"
    hint.Position = UDim2.fromOffset(122, 204)
    hint.Size = UDim2.new(1, -132, 0, 24)
    hint.BackgroundTransparency = 1
    hint.Font = Enum.Font.Code
    hint.TextSize = 10
    hint.TextColor3 = Color3.fromRGB(157, 170, 163)
    hint.TextXAlignment = Enum.TextXAlignment.Left
    hint.Text = "RightShift: pause"
    hint.Parent = frame

    local function refreshToggle()
        toggle.Text = state.enabled and "Bot: ON" or "Bot: OFF"
        toggle.BackgroundColor3 = state.enabled and Color3.fromRGB(45, 122, 73) or Color3.fromRGB(60, 83, 72)
    end

    toggle.Activated:Connect(function()
        state.enabled = not state.enabled
        if not state.enabled and releaseOwnedState then
            releaseOwnedState()
        end
        setAction(state.enabled and "Running local test controls" or "Paused")
        refreshToggle()
    end)

    return gui, threats, action, refreshToggle
end

local gui, HudThreats, HudAction, refreshToggle = createHud()

local function refreshHud()
    local now = os.clock()
    if now < state.nextHudUpdate then return end
    state.nextHudUpdate = now + CONFIG.hudRate

    local brook = getAI("Brook") > 0 and (getBrookCamera() or "waiting to spawn") or "inactive"
    local justin = getAI("Justin") > 0 and string.format("train (%d%%)", math.floor((1 - TrainHighlight.FillColor.G) * 100 + 0.5)) or "inactive"
    local towers = countBeanTowers()
    local jeffrey = getAI("Jeffrey") <= 0 and "inactive" or (towers > 0 and string.format("%d tower(s)", towers) or "active, waiting for tower")
    local harry = getAI("Harry") <= 0 and "inactive" or (getCharacterAtDoor("Harry", HarryDoor) and "left door" or "active / away")
    local dewey = getAI("Dewey") <= 0 and "inactive" or (getCharacterAtDoor("Dewey", DeweyDoor) and "left door" or "active / away")
    local elapsed = math.max(0, Seconds.Value)

    HudThreats.Text = string.format(
        "%s  %02d:%02d\nHarry: %s\nDewey: %s\nBrook: %s\nJustin: %s\nJeffrey: %s\nHover: %s",
        tostring(NightSelected.Value),
        math.floor(elapsed / 60),
        elapsed % 60,
        harry,
        dewey,
        brook,
        justin,
        jeffrey,
        state.hoverText
    )
    HudAction.Text = "Action: " .. state.action
end

releaseOwnedState = function()
    setValue(DoorFlash, false)
    setValue(CameraFlash, false)
    if state.ownedDoor then
        setValue(DoorClosed, false)
        state.ownedDoor = false
    end
    state.brookFlashStarted = nil
end

local function handleBrook()
    local camera = getBrookCamera()
    if not camera then
        if state.brookFlashStarted then
            setValue(CameraFlash, false)
            if CameraMap then CameraMap.Enabled = false end
            state.brookFlashStarted = nil
            setAction("Brook cycle cleared")
        end
        return false
    end

    if state.brookFlashStarted then
        if os.clock() - state.brookFlashStarted >= CONFIG.brookFlashDuration then
            setValue(CameraFlash, false)
            if CameraMap then CameraMap.Enabled = false end
            state.brookFlashStarted = nil
            setAction("Brook flash completed on " .. camera)
        end
        return true
    end

    setValue(CurrentCamera, camera)
    if CameraMap then CameraMap.Enabled = true end
    setValue(CameraFlash, true)
    state.brookFlashStarted = os.clock()
    setAction("Flashing Brook on " .. camera)
    return true
end

local function runStep()
    if (MainMenu and MainMenu.Enabled)
        or (NightSelect and NightSelect.Enabled)
        or (DiedTo and DiedTo.Enabled)
        or (SixAM and SixAM.Enabled)
        or (GameOver and GameOver.Enabled)
        or (CustomNight and CustomNight.Enabled)
    then
        releaseOwnedState()
        setAction("Waiting for active night")
        return
    end

    if Seconds.Value >= NightLength.Value then
        releaseOwnedState()
        setAction("Night timer complete")
        return
    end

    local harryAtDoor = getAI("Harry") > 0 and getCharacterAtDoor("Harry", HarryDoor)
    local deweyAtDoor = getAI("Dewey") > 0 and getCharacterAtDoor("Dewey", DeweyDoor)

    if harryAtDoor then
        state.ownedDoor = false
        setValue(DoorClosed, false)
        setValue(DoorFlash, true)
        setAction("Harry at left door: open and flash")
    else
        setValue(DoorFlash, false)
        if deweyAtDoor then
            setValue(DoorClosed, true)
            state.ownedDoor = true
            setAction("Dewey at left door: holding door closed")
        elseif state.ownedDoor then
            setValue(DoorClosed, false)
            state.ownedDoor = false
        end
    end

    if harryAtDoor or deweyAtDoor then
        if countBeanTowers() > 0 and getAI("Jeffrey") > 0 then
            handleJeffrey()
        end
        return
    end

    if handleBrook() then return end

    if countBeanTowers() > 0 and getAI("Jeffrey") > 0 then
        handleJeffrey()
        return
    end

    local danger = 1 - TrainHighlight.FillColor.G
    if getAI("Justin") > 0 and danger >= CONFIG.justinLapAt and os.clock() >= state.nextJustinLap then
        state.nextJustinLap = os.clock() + 1.2
        LapComplete:Fire()
        setAction(string.format("Recorded Justin lap at %d%% danger", math.floor(danger * 100 + 0.5)))
        return
    end

    setValue(CameraFlash, false)
    setAction("Monitoring threats")
end

state.connections[#state.connections + 1] = UserInputService.InputBegan:Connect(function(input, processed)
    if not processed and input.KeyCode == CONFIG.stopKey then
        state.enabled = false
        releaseOwnedState()
        setAction("Paused")
        refreshToggle()
    end
end)

state.connections[#state.connections + 1] = NightStarted.Event:Connect(function()
    state.ownedDoor = false
    state.brookFlashStarted = nil
    setAction("Night started")
end)

state.connections[#state.connections + 1] = NightLost.Event:Connect(function()
    releaseOwnedState()
    setAction("Night lost: " .. tostring(RS.WhoKilled.Value))
end)

state.connections[#state.connections + 1] = NightWon.Event:Connect(function()
    releaseOwnedState()
    setAction("Night won")
end)

state.connections[#state.connections + 1] = Jumpscared.Event:Connect(function()
    releaseOwnedState()
    setAction("Jumpscare")
end)

refreshToggle()
refreshHud()

task.spawn(function()
    while gui.Parent do
        updateHover()
        if state.enabled then
            local ok, err = pcall(runStep)
            if not ok then
                warn("[SMLTestBot] " .. tostring(err))
                setAction("Error: " .. tostring(err))
            end
        end
        refreshHud()
        task.wait(CONFIG.updateRate)
    end
end)

-- Client
