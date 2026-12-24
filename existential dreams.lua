if _G.ExDreamsStop then
	pcall(_G.ExDreamsStop)
end
local stopped = false
_G.ExDreamsStop = function()
	stopped = true
end

local CONFIG = {
	enabled = false,
	tick = 0.05,
	doorLinger = 0.18,
	vocRebound = 0.55,
	maskLinger = 0.35,
	maskMemory = 2.6,
	shockCooldown = 0.2,
	shockCost = 0.66,
	payShock = false,
	keepCamsOff = true,
	autoDoor = true,
	autoShock = true,
	autoMask = true,
	autoClick = true,
	autoOrbs = true,
	heheRetry = 0.35,
	debug = false,
}

local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local RS = game:GetService("ReplicatedStorage")
local SS = game:GetService("SoundService")
local WS = workspace

local Values = RS:WaitForChild("Values")
local Events = RS:WaitForChild("Events")
local Holder = WS:WaitForChild("Holder")
local Phases = RS:WaitForChild("CharacterPhases")
local PlayerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

local BUILD = "ed-2026-11-21"
print("[ExDreams] build " .. BUILD .. " loaded")

local enabled = CONFIG.enabled
local lastInGame = false
local lastThreat = {left = 0, right = 0}
local vocHold = 0
local maskUntil = 0
local memoryMaskWas = false
local shockLast = {}
local genClickAt = 0
local padUntil = 0
local clickPad, clickPadPart
local heheHead = nil
local heheCF = nil
local heheNext = 0
local heheDist = 2
local clickViaConns = nil
local moveViaConns = nil
local lastSig = ""
local state = {s = nil, night = 0, time = 0, power = 0, inGame = false}

local function log(text)
	print("[ExDreams] " .. text)
end

local function val(name, default)
	local o = Values:FindFirstChild(name)
	if o then
		return o.Value
	end
	return default
end

local function setDoor(side, want)
	local cur = (side == "left") and Values.leftdoor.Value or Values.rightdoor.Value
	if cur == want then
		return
	end
	local ev = (side == "left") and Events.LeftDoor or Events.RightDoor
	pcall(function()
		ev:Fire()
	end)
end

local function setCams(on)
	if Values.CamsOn.Value ~= on then
		Values.CamsOn.Value = on
	end
end

local function setMask(on)
	if Values.Mask.Value ~= on then
		Values.Mask.Value = on
	end
	local gui = PlayerGui:FindFirstChild("MaskGui")
	if gui and gui.Enabled ~= on then
		gui.Enabled = on
	end
end

local function shock(cam)
	if not cam then
		return
	end
	Values.camnumber.Value = cam
	pcall(function()
		Events.shock:Fire(cam)
	end)
	if CONFIG.payShock then
		Values.Power.Value = Values.Power.Value - CONFIG.shockCost
	end
end

local function kidNames(name)
	local f = Holder:FindFirstChild(name)
	if not f then
		return nil
	end
	local list = f:GetChildren()
	if #list == 0 then
		return nil
	end
	return list
end

local function aquiColor()
	local holder = Holder:FindFirstChild("Aqui")
	local aqui = (holder and holder:FindFirstChild("Aqui")) or Phases:FindFirstChild("Aqui")
	local lay = aqui and aqui:FindFirstChild("AquiLay")
	local hl = lay and lay:FindFirstChildOfClass("Highlight")
	return hl and hl.OutlineColor or nil
end

local function scan()
	local s = {
		left = false,
		right = false,
		shock = {},
		mask = false,
		vocDoor = false,
		office = nil,
		gen = false,
		hehe = nil,
		souls = nil,
		orbs = nil,
	}
	local function addShock(cam)
		if cam then
			s.shock[cam] = true
		end
	end

	for _, c in ipairs(kidNames("Tryfly") or {}) do
		if c.Name == "tryflydoor" then
			s.left = true
		end
	end
	for _, c in ipairs(kidNames("Aven") or {}) do
		if c.Name == "avenatdoor" then
			s.right = true
		end
	end
	for _, c in ipairs(kidNames("Svord") or {}) do
		if c.Name == "svordleftdoor" then
			s.left = true
		elseif c.Name == "svordrightdoor" then
			s.right = true
		end
	end
	for _, c in ipairs(kidNames("YourMemory") or {}) do
		local n = c.Name
		if n == "DoorL" then
			s.left = true
		elseif n == "DoorR" then
			s.right = true
		elseif n == "Generator" then
			addShock(7)
		else
			addShock(tonumber(n))
		end
	end
	for _, c in ipairs(kidNames("VisitorOfConscience") or {}) do
		local n = c.Name
		local num = tonumber(n)
		if num then
			addShock(num)
		elseif n == "LeftDoorVOC" then
			s.left = true
			s.vocDoor = true
			addShock(1)
		elseif n == "RightDoorVOC" then
			s.right = true
			s.vocDoor = true
			addShock(2)
		elseif n == "VOCGen" then
			s.gen = true
			addShock(7)
		elseif n == "LeftSideOfficeVOC" or n == "RightSideOfficeVOC" then
			s.office = n
		end
	end
	for _, c in ipairs(kidNames("Gekki") or {}) do
		if c.Name == "GekkiShock" then
			addShock(5)
			s.right = true
		end
	end
	for _, c in ipairs(kidNames("Tre") or {}) do
		addShock(tonumber(c.Name))
	end
	for _, c in ipairs(kidNames("Trueskillz") or {}) do
		if c.Name == "TrueskillzAttack" then
			addShock(3)
		end
	end
	local misha = {
		MishaLeft = 1,
		MishaRight = 2,
		MishaLeftHighlight = 2,
		MishaRightHighlight = 1,
	}
	for _, c in ipairs(kidNames("Misha") or {}) do
		addShock(misha[c.Name])
	end
	for _, c in ipairs(kidNames("Divi") or {}) do
		if c.Name == "DiviAttack" then
			s.mask = true
		end
	end
	if kidNames("Watcher") then
		s.mask = true
	end
	s.hehe = kidNames("Hehegrounded")
	s.souls = kidNames("LostSouls")
	s.orbs = kidNames("Orbs")

	local col = aquiColor()
	if col then
		if col.R > 0.75 and col.G < 0.35 and col.B < 0.35 then
			s.left = true
		elseif col.B > 0.75 and col.R < 0.4 and col.G < 0.4 then
			s.right = true
		end
	end
	return s
end

local function describe(s)
	local p = {}
	if s.left then
		p[#p + 1] = "DoorL"
	end
	if s.right then
		p[#p + 1] = "DoorR"
	end
	if s.vocDoor then
		p[#p + 1] = "VOC-door"
	end
	if s.office then
		p[#p + 1] = "VOC-office"
	end
	if s.gen then
		p[#p + 1] = "VOC-gen"
	end
	if s.mask then
		p[#p + 1] = "Mask"
	end
	if s.hehe then
		p[#p + 1] = "Hehe"
	end
	if s.souls then
		p[#p + 1] = "Souls"
	end
	if s.orbs then
		p[#p + 1] = "Orbs"
	end
	local cams = {}
	for cam in pairs(s.shock) do
		cams[#cams + 1] = tostring(cam)
	end
	table.sort(cams)
	if #cams > 0 then
		p[#p + 1] = "Shock " .. table.concat(cams, ",")
	end
	if #p == 0 then
		return "clear"
	end
	return table.concat(p, " ")
end

local function mouseRay()
	local cam = WS.CurrentCamera
	local m = UIS:GetMouseLocation()
	return cam:ViewportPointToRay(m.X, m.Y)
end

local function aimAtMouse(part, dist)
	local ray = mouseRay()
	local d = dist or 2
	part.CFrame = CFrame.lookAt(ray.Origin + ray.Direction * d, ray.Origin + ray.Direction * (d + 1))
end

local function canFireConnections(signal)
	local ok, result = pcall(function()
		local conns = getconnections(signal)
		for _, c in ipairs(conns) do
			if c.Fire then
				return true
			end
		end
		return false
	end)
	return ok and result
end

local function fireConnections(signal, input)
	pcall(function()
		for _, c in ipairs(getconnections(signal)) do
			pcall(function()
				c:Fire(input, false)
			end)
		end
	end)
end

local function doClick()
	if clickViaConns == nil then
		clickViaConns = canFireConnections(UIS.InputBegan)
	end
	if clickViaConns then
		fireConnections(UIS.InputBegan, {UserInputType = Enum.UserInputType.MouseButton1})
	else
		pcall(mouse1click)
	end
end

local function doMouseMove()
	if moveViaConns == nil then
		moveViaConns = canFireConnections(UIS.InputChanged)
	end
	if moveViaConns then
		fireConnections(UIS.InputChanged, {UserInputType = Enum.UserInputType.MouseMovement})
	else
		pcall(function()
			mousemoverel(1, 0)
		end)
	end
end

local function initPad()
	if clickPad then
		return
	end
	clickPad = Instance.new("Model")
	clickPad.Name = "ClickPad"
	local part = Instance.new("Part")
	part.Name = "Pad"
	part.Size = Vector3.new(6, 6, 6)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = true
	part.Transparency = 1
	part.Parent = clickPad
	clickPadPart = part
end

local function padClick(name, now)
	initPad()
	clickPad.Name = name
	clickPad.Parent = WS
	aimAtMouse(clickPadPart, 2)
	doClick()
	padUntil = now + 0.15
end

local function hidePad(now)
	if clickPad and clickPad.Parent and now > padUntil then
		clickPad.Parent = nil
	end
end

local function clickSoul(model, now)
	local part
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			part = d
			break
		end
	end
	if not part then
		return
	end
	local cf = part.CFrame
	aimAtMouse(part, 2)
	doClick()
	task.delay(0.12, function()
		pcall(function()
			part.CFrame = cf
		end)
	end)
end

local function hoverHehe(model, now)
	local head = model:FindFirstChild("Head")
	if not head then
		return
	end
	if heheHead ~= head then
		heheHead = head
		heheCF = head.CFrame
	end
	if now < heheNext then
		return
	end
	heheNext = now + CONFIG.heheRetry
	heheDist = (heheDist == 2) and 2.5 or 2
	aimAtMouse(head, heheDist)
	doMouseMove()
end

local function restoreHehe()
	if heheHead then
		local head = heheHead
		local cf = heheCF
		heheHead = nil
		heheCF = nil
		pcall(function()
			head.CFrame = cf
		end)
	end
end

local function resetNight()
	lastThreat.left = 0
	lastThreat.right = 0
	vocHold = 0
	maskUntil = 0
	memoryMaskWas = false
	shockLast = {}
	genClickAt = 0
	padUntil = 0
	restoreHehe()
	if clickPad then
		clickPad.Parent = nil
	end
	log("night start, holds reset")
end

local function step()
	local now = os.clock()
	local s = scan()
	state.s = s
	state.night = val("Night", 0)
	state.time = val("Time", 0)
	state.power = val("Power", 0)
	state.inGame = val("nightstarted", false) and state.power > 0

	local sig = describe(s)
	if sig ~= lastSig then
		lastSig = sig
		if sig ~= "clear" and CONFIG.debug then
			log(sig)
		end
	end

	if state.inGame and not lastInGame then
		resetNight()
	end
	lastInGame = state.inGame

	if not enabled or not state.inGame then
		restoreHehe()
		return
	end

	if CONFIG.keepCamsOff then
		setCams(false)
	end

	if CONFIG.autoOrbs and s.orbs then
		local pos = Phases:FindFirstChild("OrbPositions")
		if pos then
			for _, orb in ipairs(s.orbs) do
				orb.Parent = pos
				if Values.OrbCount.Value > 0 then
					Values.OrbCount.Value = Values.OrbCount.Value - 1
				end
			end
		end
	end

	if CONFIG.autoClick then
		if s.office then
			setCams(false)
			padClick(s.office, now)
		end
		if s.gen then
			padClick("VOCGen", now)
			genClickAt = now
		end
		if s.souls then
			clickSoul(s.souls[1], now)
		end
		if s.hehe then
			hoverHehe(s.hehe[1], now)
		else
			restoreHehe()
		end
	end

	hidePad(now)

	if CONFIG.autoShock then
		for cam in pairs(s.shock) do
			local genWait = s.gen and cam == 7 and (now - genClickAt < 0.15)
			if not genWait and now - (shockLast[cam] or 0) >= CONFIG.shockCooldown then
				shockLast[cam] = now
				shock(cam)
			end
		end
	end

	if CONFIG.autoDoor then
		if s.left then
			lastThreat.left = now
		end
		if s.right then
			lastThreat.right = now
		end
		if s.vocDoor then
			vocHold = now
		end
		local rebound = now - vocHold <= CONFIG.vocRebound
		setDoor("left", (now - lastThreat.left <= CONFIG.doorLinger) or rebound)
		setDoor("right", (now - lastThreat.right <= CONFIG.doorLinger) or rebound)
	end

	if CONFIG.autoMask then
		local mm = SS:FindFirstChild("MemoryMask")
		local mmPlaying = mm and mm.Playing
		if mmPlaying and not memoryMaskWas then
			maskUntil = now + CONFIG.maskMemory
		end
		memoryMaskWas = mmPlaying
		if s.mask then
			maskUntil = now + CONFIG.maskLinger
		end
		local wantMask = now <= maskUntil
		setMask(wantMask)
		if wantMask then
			setCams(false)
		end
	end
end

local parent
if gethui then
	local ok, h = pcall(gethui)
	if ok and h then
		parent = h
	end
end
if not parent then
	parent = PlayerGui
end

local old = parent:FindFirstChild("ExDreamsHud")
if old then
	old:Destroy()
end

local gui = Instance.new("ScreenGui")
gui.Name = "ExDreamsHud"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 900
gui.Parent = parent

local frame = Instance.new("Frame")
frame.Name = "Frame"
frame.Position = UDim2.new(0, 16, 0, 16)
frame.Size = UDim2.new(0, 276, 0, 156)
frame.BackgroundColor3 = Color3.fromRGB(18, 18, 24)
frame.BorderSizePixel = 0
frame.Active = true
frame.Parent = gui

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 6)
corner.Parent = frame

local title = Instance.new("TextLabel")
title.Name = "Title"
title.Position = UDim2.new(0, 10, 0, 6)
title.Size = UDim2.new(1, -20, 0, 20)
title.BackgroundTransparency = 1
title.Font = Enum.Font.Code
title.TextSize = 14
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = Color3.fromRGB(255, 255, 255)
title.Text = "Existential Dreams |  RCTRL = start/stop"
title.Parent = frame

local status = Instance.new("TextLabel")
status.Name = "Status"
status.Position = UDim2.new(0, 10, 0, 30)
status.Size = UDim2.new(1, -20, 1, -72)
status.BackgroundTransparency = 1
status.Font = Enum.Font.Code
status.TextSize = 13
status.TextXAlignment = Enum.TextXAlignment.Left
status.TextYAlignment = Enum.TextYAlignment.Top
status.TextColor3 = Color3.fromRGB(190, 220, 190)
status.Text = ""
status.Parent = frame

local toggle = Instance.new("TextButton")
toggle.Name = "Toggle"
toggle.Position = UDim2.new(0, 10, 1, -34)
toggle.Size = UDim2.new(0, 100, 0, 26)
toggle.BackgroundColor3 = Color3.fromRGB(40, 90, 50)
toggle.BorderSizePixel = 0
toggle.Font = Enum.Font.Code
toggle.TextSize = 14
toggle.TextColor3 = Color3.fromRGB(255, 255, 255)
toggle.Text = "Bot: OFF"
toggle.Parent = frame

local toggleCorner = Instance.new("UICorner")
toggleCorner.CornerRadius = UDim.new(0, 5)
toggleCorner.Parent = toggle

local hint = Instance.new("TextLabel")
hint.Name = "Hint"
hint.Position = UDim2.new(0, 120, 1, -34)
hint.Size = UDim2.new(1, -130, 0, 26)
hint.BackgroundTransparency = 1
hint.Font = Enum.Font.Code
hint.TextSize = 11
hint.TextXAlignment = Enum.TextXAlignment.Left
hint.TextColor3 = Color3.fromRGB(140, 140, 150)
hint.Text = "doors/shocks/mask/clicks"
hint.Parent = frame

local dragging = false
local dragStart, startPos

title.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging = true
		dragStart = input.Position
		startPos = frame.Position
	end
end)

UIS.InputChanged:Connect(function(input)
	if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		local d = input.Position - dragStart
		frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
	end
end)

UIS.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging = false
	end
end)

local function setEnabled(v)
	enabled = v
	toggle.Text = enabled and "Bot: ON" or "Bot: OFF"
	toggle.BackgroundColor3 = enabled and Color3.fromRGB(40, 140, 60) or Color3.fromRGB(90, 40, 40)
end

toggle.MouseButton1Click:Connect(function()
	setEnabled(not enabled)
end)

UIS.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then
		return
	end
	if input.KeyCode == Enum.KeyCode.RightControl then
		setEnabled(not enabled)
	end
end)

local function refreshHud()
	local s = state.s or {shock = {}}
	local powerText = tostring(math.floor(state.power or 0))
	local maskText = Values.Mask.Value and "ON" or "off"
	status.Text = string.format(
		"Night %s   Time %.0f   Power %s\nDoor L:%s  R:%s   Mask:%s\nThreats: %s",
		tostring(state.night or 0),
		state.time or 0,
		powerText,
		Values.leftdoor.Value and "CLOSED" or "open",
		Values.rightdoor.Value and "CLOSED" or "open",
		maskText,
		describe(s)
	)
end

setEnabled(enabled)

task.spawn(function()
	while not stopped do
		local ok, err = pcall(step)
		if not ok then
			warn("ExDreams: " .. tostring(err))
		end
		pcall(refreshHud)
		task.wait(CONFIG.tick)
	end
end)
