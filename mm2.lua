local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = pcall(function() return game:GetService("VirtualInputManager") end) and game:GetService("VirtualInputManager") or nil
local CoreGui = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then
	Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
	LocalPlayer = Players.LocalPlayer
end

local PARENT = (function()
	if typeof(gethui) == "function" then
		local ok, res = pcall(gethui)
		if ok and res then return res end
	end
	local okCore, core = pcall(function() return CoreGui end)
	if okCore and core then return core end
	return LocalPlayer:WaitForChild("PlayerGui")
end)()

do
	local old = PARENT:FindFirstChild("MM2GrabAndShootGui")
	if old then old:Destroy() end
end

local CFG = {
	-- Auto Grab Gun
	GrabEnabledDefault = true,
	GrabScanInterval = 0.08,
	GrabCooldown = 0.35,
	GrabMaxAttempts = 4,
	GrabReturnDelay = 0.015,

	-- Shoot Murderer
	AutoShootFullBagDefault = false,
	AutoShootScanInterval = 0.14,
	AutoShootBurstInterval = 0.12,
	ShotCooldown = 0.65,
	TapDebounce = 0.14,
	MaxLeadTime = 0.35,
	MinLeadTime = 0.015,
	BulletSpeed = 1200,
	MaxShotDistance = 350,
	GravityInfluence = 1.0,
	Hotkey = Enum.KeyCode.F,

	-- Kill All (when full bag)
	KillAllWhenFullBagDefault = false,
	KillAllScanInterval = 0.16,
	KillAllEquipInterval = 0.08,
	KillAllDefaultCooldown = 0.25,

	-- Anti-AFK (input + screen taps)
	AntiAFKDefault = false,
	AntiAFKInterval = 28,
	AntiAFKTapJitterPx = 18,

	-- Handle wall-avoidance & safe TP
	HandleClearRadius = 1.15,
	HandleRaycastMargin = 0.65,
	SafeTpMaxRadius = 14,
	SafeTpReturnAfterKill = true,

	-- Динамический учёт прыжков, скорости и мгновенного ре-прыжка после приземления
	RejumpWindow = 0.22,
	RejumpBlend = 0.70,
	JumpImpulseBlend = 0.55,
	HorizontalAccelBlend = 0.25,
	MaxVerticalOffset = 32,
	MaxHorizontalOffset = 45,
	FloorRayDepth = 12,
}

local State = {
	AutoGrab = CFG.GrabEnabledDefault,
	AutoShootFullBag = CFG.AutoShootFullBagDefault,
	KillAllWhenFullBag = CFG.KillAllWhenFullBagDefault,
	AntiAFK = CFG.AntiAFKDefault,
}

local Connections = {}
local function addConn(conn)
	table.insert(Connections, conn)
	return conn
end

local function getChar() return LocalPlayer.Character end
local function getHum()
	local c = getChar()
	return c and c:FindFirstChildOfClass("Humanoid")
end
local function getRoot()
	local c = getChar()
	return c and (c:FindFirstChild("HumanoidRootPart") or c:FindFirstChildWhichIsA("BasePart"))
end

local roundData = {}
local velHist = setmetatable({}, { __mode = "k" })
local motionState = setmetatable({}, { __mode = "k" })
local dropAttempts = setmetatable({}, { __mode = "k" })

local grabbing, lastGrabT = false, 0
local lastShotT, lastTapT, busy = 0, 0, false
local autoShootLoopActive = false
local killAllLoopActive = false
local lastKnifeEquipT, lastKnifeAttackT = 0, 0
local cachedMurd, cachedMurdT = nil, 0
local cachedParts, cachedPartsChar, cachedPartsT = {}, nil, 0

local bagFullByRemote = false
local bagCurrentCoins = 0
local bagMaxCoins = 0
local panelRef = nil

-- ===================== ANTI-AFK (INPUT + SCREEN TAPS) =====================
local function getSafeScreenTapPoint(panel)
	local cam = workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
	local jitterX = math.random(-CFG.AntiAFKTapJitterPx, CFG.AntiAFKTapJitterPx)
	local jitterY = math.random(-CFG.AntiAFKTapJitterPx, CFG.AntiAFKTapJitterPx)

	-- Предпочитаем верхнюю центральную зону экрана, вдали от панели внизу
	local x = math.clamp(vp.X * 0.5 + jitterX, 60, math.max(120, vp.X - 60))
	local y = math.clamp(vp.Y * 0.22 + jitterY, 60, math.max(120, vp.Y - 60))

	if panel and panel.Parent then
		local pPos = panel.AbsolutePosition
		local pSize = panel.AbsoluteSize
		if x >= pPos.X - 24 and x <= pPos.X + pSize.X + 24 and y >= pPos.Y - 24 and y <= pPos.Y + pSize.Y + 24 then
			y = math.max(60, pPos.Y - 70)
		end
	end

	return Vector2.new(x, y)
end

local function performAntiAFKTap(panel)
	local pt = getSafeScreenTapPoint(panel)

	-- 1. Имитация VirtualUser (базовый анти-AFK Roblox)
	pcall(function()
		local vu = game:GetService("VirtualUser")
		if vu then
			vu:CaptureController()
			vu:ClickButton2(Vector2.zero)
		end
	end)

	-- 2. Лёгкий микро-сдвиг камеры (без изменения позиции персонажа)
	pcall(function()
		local cam = workspace.CurrentCamera
		if cam and cam.CameraType == Enum.CameraType.Custom then
			cam.CFrame = cam.CFrame * CFrame.Angles(0, math.rad(0.03), 0)
		end
	end)

	-- 3. Реальный тап / клик по экрану через функции экзекутора (если доступны)
	local tappedByExecutor = false
	if typeof(tap) == "function" then
		tappedByExecutor = pcall(function() tap(pt.X, pt.Y) end)
	elseif typeof(sendtap) == "function" then
		tappedByExecutor = pcall(function() sendtap(pt.X, pt.Y) end)
	elseif typeof(mouse1click) == "function" then
		tappedByExecutor = pcall(function()
			if typeof(mousemoveabs) == "function" then
				mousemoveabs(pt.X, pt.Y)
			end
			mouse1click()
		end)
	end

	-- 4. Фолбэк через VirtualInputManager (тач/мышь на Android и ПК)
	if not tappedByExecutor and VirtualInputManager then
		pcall(function()
			if UserInputService.TouchEnabled then
				VirtualInputManager:SendTouchEvent(1, Enum.UserInputState.Begin.Value, pt.X, pt.Y)
				task.wait(0.05)
				VirtualInputManager:SendTouchEvent(1, Enum.UserInputState.End.Value, pt.X, pt.Y)
			else
				VirtualInputManager:SendMouseButtonEvent(pt.X, pt.Y, 0, true, game, 0)
				task.wait(0.05)
				VirtualInputManager:SendMouseButtonEvent(pt.X, pt.Y, 0, false, game, 0)
			end
		end)
	end
end

addConn(LocalPlayer.Idled:Connect(function()
	if State.AntiAFK then
		task.spawn(function() performAntiAFKTap(panelRef) end)
	end
end))

task.spawn(function()
	while true do
		task.wait(CFG.AntiAFKInterval)
		if State.AntiAFK then
			performAntiAFKTap(panelRef)
		end
	end
end)

local function isMurdRole(r)
	if type(r) ~= "string" then return false end
	local s = string.lower(r)
	return s == "murderer" or s == "murder" or s == "killer"
end

local function isDeadEntry(e)
	return type(e) == "table" and (e.Dead == true or e.IsDead == true or e.Eliminated == true)
end

local function aliveChar(c)
	if not c or not c.Parent then return false end
	local h = c:FindFirstChildOfClass("Humanoid")
	if not h or h.Health <= 0 then return false end
	return (c:FindFirstChild("HumanoidRootPart") or c:FindFirstChild("LowerTorso") or c:FindFirstChild("UpperTorso") or c:FindFirstChild("Torso")) ~= nil
end

local function activeRoleAlive()
	if not aliveChar(getChar()) then return false end
	local e = roundData[LocalPlayer.Name]
	if type(e) ~= "table" or isDeadEntry(e) then return true end
	if type(e.Role) == "string" then
		local tr = string.match(string.lower(e.Role), "^%s*(.-)%s*$")
		return tr ~= "spectator" and tr ~= "lobby"
	end
	return true
end

local function isGuiActuallyVisible(gui)
	local current = gui
	while current and current:IsA("GuiObject") do
		if not current.Visible then return false end
		current = current.Parent
	end
	if gui:IsA("ImageLabel") or gui:IsA("ImageButton") then
		if gui.ImageTransparency >= 0.99 then return false end
	end
	return true
end

local function isBagFull()
	local pg = LocalPlayer:FindFirstChild("PlayerGui")
	local mainGui = pg and pg:FindFirstChild("MainGUI")
	local gameFrame = mainGui and mainGui:FindFirstChild("Game")
	local coinBags = gameFrame and gameFrame:FindFirstChild("CoinBags")
	if not coinBags and mainGui then
		coinBags = mainGui:FindFirstChild("CoinBags", true)
	end
	local container = coinBags and coinBags:FindFirstChild("Container")
	if container then
		for _, bagFrame in ipairs(container:GetChildren()) do
			if bagFrame:IsA("Frame") and bagFrame.Visible then
				local fullIcon = bagFrame:FindFirstChild("FullBagIcon")
				if fullIcon and fullIcon:IsA("GuiObject") and isGuiActuallyVisible(fullIcon) then
					return true
				end
				local fullLabel = bagFrame:FindFirstChild("Full")
				if fullLabel and fullLabel:IsA("GuiObject") and isGuiActuallyVisible(fullLabel) then
					return true
				end
			end
		end
	end
	if coinBags then
		local deepIcon = coinBags:FindFirstChild("FullBagIcon", true)
		if deepIcon and deepIcon:IsA("GuiObject") and isGuiActuallyVisible(deepIcon) then
			return true
		end
	end
	if bagMaxCoins > 0 and bagCurrentCoins >= bagMaxCoins then
		return true
	end
	return bagFullByRemote
end

local function upsertEntry(keyOrPlr, data)
	if type(data) ~= "table" then return end
	local plr, keyName = nil, nil
	if typeof(keyOrPlr) == "Instance" and keyOrPlr:IsA("Player") then
		plr = keyOrPlr; keyName = keyOrPlr.Name
	elseif type(keyOrPlr) == "number" then
		for _, p in ipairs(Players:GetPlayers()) do
			if p.UserId == keyOrPlr then plr = p; keyName = p.Name; break end
		end
	elseif type(keyOrPlr) == "string" then
		keyName = keyOrPlr; plr = Players:FindFirstChild(keyOrPlr)
	end
	if not plr and type(data.UserId) == "number" then
		for _, p in ipairs(Players:GetPlayers()) do
			if p.UserId == data.UserId then plr = p; break end
		end
	end
	if not plr and type(data.PlayerName) == "string" then
		plr = Players:FindFirstChild(data.PlayerName)
	end
	if plr then keyName = plr.Name end
	if not keyName or keyName == "" then return end

	local ex = roundData[keyName] or {}
	for k, v in pairs(data) do ex[k] = v end
	if plr then
		ex.Player = plr
		ex.PlayerName = ex.PlayerName or plr.Name
		ex.UserId = ex.UserId or plr.UserId
	end
	roundData[keyName] = ex
end

local function parsePayload(p)
	if type(p) ~= "table" then return end
	if p.Role ~= nil or p.role ~= nil or p.Dead ~= nil or p.PlayerName ~= nil or p.UserId ~= nil then
		local m = table.clone(p)
		if m.Role == nil then m.Role = m.role end
		upsertEntry(m.PlayerName or m.Name or m.UserId, m)
		return
	end
	for k, v in pairs(p) do
		if type(v) == "table" then
			local m = table.clone(v)
			if m.Role == nil then m.Role = m.role end
			upsertEntry(k, m)
		end
	end
end

task.spawn(function()
	local rf = ReplicatedStorage:WaitForChild("Remotes", 15)
	local gf = rf and rf:WaitForChild("Gameplay", 15)
	if not gf then return end

	local ev = gf:FindFirstChild("PlayerDataChanged")
	if ev and ev:IsA("RemoteEvent") then
		ev.OnClientEvent:Connect(function(...)
			local args = { ... }
			if #args == 1 and type(args[1]) == "table" then
				parsePayload(args[1])
			elseif #args >= 2 and type(args[2]) == "table" then
				local m = table.clone(args[2])
				if m.Role == nil then m.Role = m.role end
				upsertEntry(args[1], m)
			else
				for _, it in ipairs(args) do
					if type(it) == "table" then parsePayload(it) end
				end
			end
		end)
	end

	local coinsStarted = gf:FindFirstChild("CoinsStarted")
	if coinsStarted and coinsStarted:IsA("RemoteEvent") then
		coinsStarted.OnClientEvent:Connect(function(bagMap)
			bagFullByRemote = false
			bagCurrentCoins = 0
			bagMaxCoins = 0
			if type(bagMap) == "table" then
				for _, info in pairs(bagMap) do
					if type(info) == "table" and type(info.MaxCoins) == "number" then
						bagMaxCoins = info.MaxCoins
						break
					end
				end
			end
		end)
	end

	local coinCollected = gf:FindFirstChild("CoinCollected")
	if coinCollected and coinCollected:IsA("RemoteEvent") then
		coinCollected.OnClientEvent:Connect(function(_, currentCoins, maxCoins)
			if type(currentCoins) == "number" then bagCurrentCoins = currentCoins end
			if type(maxCoins) == "number" then
				bagMaxCoins = maxCoins
				if maxCoins > 0 and bagCurrentCoins >= maxCoins then
					bagFullByRemote = true
				end
			end
		end)
	end

	local loadingMap = gf:FindFirstChild("LoadingMap")
	if loadingMap and loadingMap:IsA("RemoteEvent") then
		loadingMap.OnClientEvent:Connect(function()
			bagFullByRemote = false
			bagCurrentCoins = 0
			bagMaxCoins = 0
			table.clear(roundData)
			cachedMurd = nil
		end)
	end
end)

-- ===================== AUTO GRAB GUN =====================
local function hasGun()
	local c, bp = getChar(), LocalPlayer:FindFirstChild("Backpack")
	return (c and c:FindFirstChild("Gun") ~= nil) or (bp and bp:FindFirstChild("Gun") ~= nil)
end

local function isMapDrop(obj)
	if not obj or not obj.Parent or not obj:IsA("BasePart") or obj.Name ~= "GunDrop" then return false end
	local top = obj
	while top.Parent and top.Parent ~= workspace do top = top.Parent end
	if top.Parent ~= workspace or (not top:IsA("Model") and not top:IsA("Folder")) then return false end
	local low = string.lower(top.Name)
	if low == "camera" or low == "terrain" or low == "weapondisplays" or low == "debris" then return false end
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Character and (top == plr.Character or top:IsDescendantOf(plr.Character)) then return false end
	end
	return true
end

local function findDrop()
	for _, ch in ipairs(workspace:GetChildren()) do
		if ch:IsA("Model") or ch:IsA("Folder") then
			local d = ch:FindFirstChild("GunDrop")
			if d and isMapDrop(d) then return d end
			for _, desc in ipairs(ch:GetDescendants()) do
				if isMapDrop(desc) then return desc end
			end
		end
	end
	return nil
end

local function grabDrop(drop)
	if grabbing or killAllLoopActive or not drop or not drop.Parent or not activeRoleAlive() or hasGun() then return end
	local root = getRoot()
	if not root then return end
	local att = dropAttempts[drop] or 0
	if att >= CFG.GrabMaxAttempts or (os.clock() - lastGrabT) < CFG.GrabCooldown then return end
	grabbing = true; lastGrabT = os.clock(); dropAttempts[drop] = att + 1

	local savedCF, savedLV, savedAV = root.CFrame, root.AssemblyLinearVelocity, root.AssemblyAngularVelocity
	pcall(function()
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
	end)
	root.CFrame = drop.CFrame * CFrame.new(0, 0.5, 0)

	local el = 0
	while el < CFG.GrabReturnDelay do
		if hasGun() or not activeRoleAlive() or not drop.Parent then break end
		el += RunService.RenderStepped:Wait()
	end

	local r2 = getRoot()
	if r2 then
		r2.CFrame = savedCF
		pcall(function()
			r2.AssemblyLinearVelocity = savedLV
			r2.AssemblyAngularVelocity = savedAV
		end)
	end
	grabbing = false
end

addConn(workspace.DescendantAdded:Connect(function(d)
	if State.AutoGrab and isMapDrop(d) then
		task.defer(function() grabDrop(d) end)
	end
end))

task.spawn(function()
	while true do
		task.wait(CFG.GrabScanInterval)
		if State.AutoGrab and not grabbing and not killAllLoopActive and not hasGun() and activeRoleAlive() then
			local d = findDrop()
			if d then grabDrop(d) end
		end
	end
end)

-- ===================== KNIFE / KILL ALL (WHEN FULL BAG) =====================
local function isKnifeItem(item)
	return item and item:IsA("Tool") and (item.Name == "Knife" or item:GetAttribute("IsKnife") == true)
end

local function isKnifeUsable(knifeTool)
	if not knifeTool or not knifeTool:IsA("Tool") or not knifeTool.Parent then
		return false
	end
	if knifeTool:GetAttribute("Disabled") == true then
		return false
	end
	return true
end

local function findUsableKnifeTool()
	local backpack = LocalPlayer:FindFirstChild("Backpack")
	if backpack then
		for _, item in ipairs(backpack:GetChildren()) do
			if isKnifeItem(item) and isKnifeUsable(item) then
				return item, false
			end
		end
	end
	local char = getChar()
	if char then
		for _, item in ipairs(char:GetChildren()) do
			if isKnifeItem(item) and isKnifeUsable(item) then
				return item, true
			end
		end
	end
	return nil, false
end

local function hasKnifeInBackpackOrChar()
	local knifeTool = findUsableKnifeTool()
	return knifeTool ~= nil
end

local function getKnifeCooldown(knifeTool)
	local defaultCooldown = CFG.KillAllDefaultCooldown
	if knifeTool then
		for _, attrName in ipairs({ "Cooldown", "AttackCooldown", "KnifeCooldown", "StabCooldown", "SwingCooldown" }) do
			local attrVal = knifeTool:GetAttribute(attrName)
			if type(attrVal) == "number" and attrVal > 0 and attrVal <= 5 then
				defaultCooldown = attrVal
				break
			end
		end
		if defaultCooldown == CFG.KillAllDefaultCooldown then
			for _, obj in ipairs(knifeTool:GetDescendants()) do
				if obj:IsA("NumberValue") or obj:IsA("IntValue") then
					local lowerName = string.lower(obj.Name)
					if string.find(lowerName, "cooldown") or string.find(lowerName, "delay") then
						if obj.Value > 0 and obj.Value <= 5 then
							defaultCooldown = obj.Value
							break
						end
					end
				end
			end
		end
		if knifeTool:GetAttribute("EquippedPerk") == "Sleight" then
			defaultCooldown = math.max(0.12, defaultCooldown * 0.7)
		end
	end
	return math.clamp(defaultCooldown, 0.08, 3)
end

local function triggerKnifeStab(knifeTool, targetPart)
	if not knifeTool or not targetPart or not isKnifeUsable(knifeTool) then return end
	pcall(function() knifeTool:Activate() end)

	local eventsFolder = knifeTool:FindFirstChild("Events")
	local stabEvent = (eventsFolder and eventsFolder:FindFirstChild("KnifeStabbed"))
		or knifeTool:FindFirstChild("KnifeStabbed", true)
	if stabEvent and stabEvent:IsA("RemoteEvent") then
		pcall(function() stabEvent:FireServer() end)
	end

	local handleTouchedEvent = (eventsFolder and eventsFolder:FindFirstChild("HandleTouched"))
		or knifeTool:FindFirstChild("HandleTouched", true)
	if handleTouchedEvent and handleTouchedEvent:IsA("RemoteEvent") then
		pcall(function() handleTouchedEvent:FireServer(targetPart) end)
	end

	local handle = knifeTool:FindFirstChild("Handle")
	if handle and handle:IsA("BasePart") and typeof(firetouchinterest) == "function" then
		pcall(function()
			firetouchinterest(handle, targetPart, 0)
			firetouchinterest(handle, targetPart, 1)
		end)
	end
end

local function collectAliveKillTargets()
	local targets = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= LocalPlayer and p.Parent and p.Character then
			local entry = roundData[p.Name]
			local isDeadInRound = entry and isDeadEntry(entry)
			local invalidRoleInActiveRound = next(roundData) ~= nil and (not entry or not entry.Role or entry.Role == "")

			if not isDeadInRound and not invalidRoleInActiveRound then
				local hum = p.Character:FindFirstChildOfClass("Humanoid")
				local hrp = p.Character:FindFirstChild("HumanoidRootPart")
				local part = hrp
					or p.Character:FindFirstChild("UpperTorso")
					or p.Character:FindFirstChild("Torso")
					or p.Character:FindFirstChild("Head")

				if hum and hum.Health > 0 and part and part:IsA("BasePart") then
					table.insert(targets, {
						Player = p,
						Humanoid = hum,
						HRP = hrp,
						Part = part,
					})
				end
			end
		end
	end
	return targets
end

local function isKillTargetStillAlive(entry)
	if not entry or not entry.Player or not entry.Player.Parent or not entry.Player.Character then
		return false
	end
	local roleEntry = roundData[entry.Player.Name]
	if roleEntry and isDeadEntry(roleEntry) then
		return false
	end
	if not entry.Humanoid or entry.Humanoid.Health <= 0 then
		return false
	end
	if not entry.Part or not entry.Part.Parent then
		return false
	end
	return true
end

local function executeKillAllCycle(char, hrp, hum, anchorCFrame)
	if not char or not hrp or not hrp.Parent or not hum or not anchorCFrame then
		return false, false
	end

	local knifeTool, equipped = findUsableKnifeTool()
	if not knifeTool then
		return false, false
	end

	local targets = collectAliveKillTargets()
	if #targets == 0 then
		pcall(function()
			hrp.CFrame = anchorCFrame
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.AssemblyAngularVelocity = Vector3.zero
		end)
		return false, true
	end

	pcall(function()
		hum.AutoRotate = false
		hum.PlatformStand = false
		hum.Sit = false
	end)

	if not equipped then
		if (os.clock() - lastKnifeEquipT) >= CFG.KillAllEquipInterval then
			lastKnifeEquipT = os.clock()
			pcall(function() hum:EquipTool(knifeTool) end)
		end
		return true, false
	end

	local knifeCooldown = getKnifeCooldown(knifeTool)
	if (os.clock() - lastKnifeAttackT) < knifeCooldown then
		return true, false
	end

	local strikePoint = anchorCFrame.Position + (anchorCFrame.LookVector * 1.8)
	pcall(function()
		hrp.CFrame = CFrame.lookAt(anchorCFrame.Position, strikePoint)
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.AssemblyAngularVelocity = Vector3.zero
	end)

	local handle = knifeTool:FindFirstChild("Handle")
	if handle and handle:IsA("BasePart") and not handle.Anchored then
		pcall(function()
			handle.CFrame = CFrame.lookAt(strikePoint, strikePoint + anchorCFrame.LookVector)
		end)
	end

	local didAttack = false
	for _, entry in ipairs(targets) do
		if isKillTargetStillAlive(entry) and isKnifeUsable(knifeTool) then
			local targetRoot = entry.HRP or entry.Part
			pcall(function()
				if targetRoot and targetRoot:IsA("BasePart") and not targetRoot.Anchored then
					targetRoot.CFrame = CFrame.new(strikePoint)
					targetRoot.AssemblyLinearVelocity = Vector3.zero
					targetRoot.AssemblyAngularVelocity = Vector3.zero
				end
			end)
			triggerKnifeStab(knifeTool, entry.Part)
			didAttack = true
		end
	end

	if didAttack then
		lastKnifeAttackT = os.clock()
	end

	if #collectAliveKillTargets() == 0 then
		pcall(function()
			hrp.CFrame = anchorCFrame
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.AssemblyAngularVelocity = Vector3.zero
		end)
		return false, true
	end

	return true, false
end

local function runKillAllWhenFullBagLoop()
	if killAllLoopActive then return end
	killAllLoopActive = true

	local originCf = nil
	local root0 = getRoot()
	if root0 then originCf = root0.CFrame end

	while State.KillAllWhenFullBag and isBagFull() and activeRoleAlive() and hasKnifeInBackpackOrChar() do
		local char = getChar()
		local hrp = getRoot()
		local hum = getHum()
		if not char or not hrp or not hum or hum.Health <= 0 then break end

		local keepGoing, finishedAll = executeKillAllCycle(char, hrp, hum, originCf or hrp.CFrame)
		if finishedAll or not keepGoing then
			break
		end
		task.wait(CFG.KillAllScanInterval)
	end

	if CFG.SafeTpReturnAfterKill and originCf and activeRoleAlive() then
		local char = getChar()
		local root = getRoot()
		if char and root then
			pcall(function()
				root.AssemblyLinearVelocity = Vector3.zero
				root.AssemblyAngularVelocity = Vector3.zero
				char:PivotTo(originCf)
			end)
		end
	end

	killAllLoopActive = false
end

task.spawn(function()
	while true do
		task.wait(CFG.KillAllScanInterval)
		if State.KillAllWhenFullBag
			and not killAllLoopActive
			and activeRoleAlive()
			and isBagFull()
			and hasKnifeInBackpackOrChar()
		then
			task.spawn(runKillAllWhenFullBagLoop)
		end
	end
end)

-- ===================== SHOOT MURDERER =====================
local function getMurdererPlayerAndChar()
	local now = os.clock()
	if cachedMurd and (now - cachedMurdT) < 0.08 then
		local plr = Players:GetPlayerFromCharacter(cachedMurd)
		if aliveChar(cachedMurd) then
			return plr, cachedMurd
		end
	end
	for name, e in pairs(roundData) do
		if isMurdRole(e.Role) and not isDeadEntry(e) then
			local plr = e.Player
			if not plr and type(e.UserId) == "number" then
				for _, p in ipairs(Players:GetPlayers()) do
					if p.UserId == e.UserId then plr = p; break end
				end
			end
			if not plr then plr = Players:FindFirstChild(e.PlayerName or name) end
			if plr and plr ~= LocalPlayer and aliveChar(plr.Character) then
				cachedMurd = plr.Character; cachedMurdT = now
				return plr, plr.Character
			end
		end
	end
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer and aliveChar(plr.Character) then
			local bp = plr:FindFirstChild("Backpack")
			if plr.Character:FindFirstChild("Knife") or (bp and bp:FindFirstChild("Knife")) then
				cachedMurd = plr.Character; cachedMurdT = now
				return plr, plr.Character
			end
		end
	end
	cachedMurd = nil
	return nil, nil
end

local function getMurderer()
	local _, mc = getMurdererPlayerAndChar()
	return mc
end

local function isMurdererMarkedDead()
	local murdPlr, murdChar = getMurdererPlayerAndChar()
	if murdPlr then
		local entry = roundData[murdPlr.Name]
		if entry and isDeadEntry(entry) then
			return true
		end
		if murdPlr:GetAttribute("Dead") == true then
			return true
		end
	end
	if murdChar then
		if murdChar:GetAttribute("Dead") == true then
			return true
		end
		local hum = murdChar:FindFirstChildOfClass("Humanoid")
		if not hum or hum.Health <= 0 then
			return true
		end
		return false
	end
	for name, e in pairs(roundData) do
		if isMurdRole(e.Role) then
			if isDeadEntry(e) then
				return true
			end
			local plr = e.Player or Players:FindFirstChild(e.PlayerName or name)
			if plr and plr.Character then
				local hum = plr.Character:FindFirstChildOfClass("Humanoid")
				if not hum or hum.Health <= 0 then
					return true
				end
			end
		end
	end
	return true
end

local function clampInside(part, pos, margin)
	if not part or not part:IsA("BasePart") or not part.Parent then return pos end
	local f = math.clamp(margin or 0.36, 0.05, 0.45)
	local lp = part.CFrame:PointToObjectSpace(pos)
	return part.CFrame:PointToWorldSpace(Vector3.new(
		math.clamp(lp.X, -math.max(0.03, part.Size.X * f), math.max(0.03, part.Size.X * f)),
		math.clamp(lp.Y, -math.max(0.03, part.Size.Y * f), math.max(0.03, part.Size.Y * f)),
		math.clamp(lp.Z, -math.max(0.03, part.Size.Z * f), math.max(0.03, part.Size.Z * f))
	))
end

local function getBodyParts(c)
	if not aliveChar(c) then return {} end
	local now = os.clock()
	if cachedPartsChar == c and (now - cachedPartsT) < 0.25 and #cachedParts > 0 then
		local okList = {}
		for _, p in ipairs(cachedParts) do
			if p and p.Parent then table.insert(okList, p) end
		end
		if #okList > 0 then return okList end
	end
	local prio = {
		LowerTorso = 1, UpperTorso = 2, Torso = 2, Head = 3,
		HumanoidRootPart = 4, LeftUpperArm = 5, RightUpperArm = 5,
		LeftUpperLeg = 6, RightUpperLeg = 6,
	}
	local list = {}
	for n, _ in pairs(prio) do
		local o = c:FindFirstChild(n)
		if o and o:IsA("BasePart") and o.Size.Magnitude > 0.01 then table.insert(list, o) end
	end
	table.sort(list, function(a, b) return (prio[a.Name] or 10) < (prio[b.Name] or 10) end)
	cachedPartsChar = c; cachedPartsT = now; cachedParts = list
	return list
end

local function isMapPart(hp, mc)
	if not hp or not hp:IsA("BasePart") or not hp.CanCollide or hp.Transparency >= 0.95 then return false end
	if (mc and hp:IsDescendantOf(mc)) or (getChar() and hp:IsDescendantOf(getChar())) then return false end
	local m = hp:FindFirstAncestorOfClass("Model")
	return not (m and Players:GetPlayerFromCharacter(m))
end

local function getGunHandle(gun)
	if not gun or not gun:IsA("Tool") then return nil end
	local h = gun:FindFirstChild("Handle")
	if h and h:IsA("BasePart") then return h end
	for _, desc in ipairs(gun:GetDescendants()) do
		if desc:IsA("BasePart") then return desc end
	end
	return nil
end

local function isHandleClearAtCFrame(gun, cf, mc)
	local char = getChar()
	local root = getRoot()
	if not char or not root then return false end

	local excl = { char }
	if mc then table.insert(excl, mc) end

	local handle = getGunHandle(gun)
	local handleOffset = (handle and root.CFrame:ToObjectSpace(handle.CFrame)) or CFrame.new(1.2, -0.3, -1.6)
	local worldHandleCf = cf * handleOffset
	local handleRadius = CFG.HandleClearRadius
	if handle then
		local maxExt = math.max(handle.Size.X, handle.Size.Y, handle.Size.Z) * 0.55
		handleRadius = math.max(handleRadius, maxExt + 0.35)
	end

	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = excl

	for _, hp in ipairs(workspace:GetPartBoundsInRadius(worldHandleCf.Position, handleRadius, op)) do
		if isMapPart(hp, mc) then
			return false
		end
	end

	for _, hp in ipairs(workspace:GetPartBoundsInRadius(cf.Position, 1.05, op)) do
		if isMapPart(hp, mc) then
			return false
		end
	end

	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = excl
	local rayVec = worldHandleCf.Position - cf.Position
	if rayVec.Magnitude > 0.05 then
		local res = workspace:Raycast(cf.Position, rayVec, rp)
		if res and res.Instance and isMapPart(res.Instance, mc) then
			return false
		end
	end

	if mc then
		local mRoot = mc:FindFirstChild("HumanoidRootPart") or mc:FindFirstChild("LowerTorso") or mc:FindFirstChild("Torso")
		if mRoot and mRoot:IsA("BasePart") then
			local toMurd = mRoot.Position - worldHandleCf.Position
			if toMurd.Magnitude > 0.5 and toMurd.Magnitude <= CFG.MaxShotDistance then
				local los = workspace:Raycast(worldHandleCf.Position, toMurd, rp)
				if los and los.Instance and isMapPart(los.Instance, mc) then
					return false
				end
			end
		end
	end

	return true
end

local function pointBlocked(pos, mc, excl)
	if not pos then return true end
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = excl
	for _, hp in ipairs(workspace:GetPartBoundsInRadius(pos, 0.14, op)) do
		if isMapPart(hp, mc) then return true end
	end
	return false
end

local function pathClear(orig, tgt, mc, excl)
	if not orig or not tgt or pointBlocked(tgt, mc, excl) then return false end
	local d = tgt - orig
	if d.Magnitude < 0.05 then return true end
	if d.Magnitude > CFG.MaxShotDistance then return false end
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = excl
	local res = workspace:Raycast(orig, d, rp)
	return not (res and res.Instance and isMapPart(res.Instance, mc))
end

local function computeJumpVy(hum, measuredVy)
	local g = math.max(0, workspace.Gravity) * CFG.GravityInfluence
	local theoreticalVy = 0
	if hum and g > 0 then
		if hum.UseJumpPower then
			if hum.JumpPower > 0 then theoreticalVy = hum.JumpPower end
		else
			if hum.JumpHeight > 0 then theoreticalVy = math.sqrt(2 * g * hum.JumpHeight) end
		end
	end
	if measuredVy > theoreticalVy then return measuredVy end
	if theoreticalVy > 0 and measuredVy > 1 then
		return theoreticalVy * (1 - CFG.JumpImpulseBlend) + measuredVy * CFG.JumpImpulseBlend
	end
	return math.max(theoreticalVy, measuredVy)
end

local function getFloorY(pos, mc, excl)
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = excl
	local res = workspace:Raycast(pos, Vector3.new(0, -CFG.FloorRayDepth, 0), rp)
	if res and res.Instance and isMapPart(res.Instance, mc) then
		return res.Position.Y
	end
	return nil
end

local function predictPartPos(part, mc, hum, st, orig, excl)
	local h = velHist[part]
	local rawVel = part.AssemblyLinearVelocity
	local vel = rawVel
	if h and h.vel then
		vel = (h.vel.Magnitude > rawVel.Magnitude) and rawVel:Lerp(h.vel, 0.72) or rawVel:Lerp(h.vel, 0.35)
	end

	local accel = (st and st.accel) or Vector3.zero
	local speed = math.max(50, CFG.BulletSpeed)
	local rel = part.Position - orig
	local t = math.clamp(rel.Magnitude / speed, CFG.MinLeadTime, CFG.MaxLeadTime)

	local dx = math.clamp(vel.X * t + 0.5 * accel.X * CFG.HorizontalAccelBlend * t * t, -CFG.MaxHorizontalOffset, CFG.MaxHorizontalOffset)
	local dz = math.clamp(vel.Z * t + 0.5 * accel.Z * CFG.HorizontalAccelBlend * t * t, -CFG.MaxHorizontalOffset, CFG.MaxHorizontalOffset)

	local g = math.max(0, workspace.Gravity) * CFG.GravityInfluence
	local now = os.clock()
	local vy = vel.Y
	local dy = 0

	local grounded = (st and st.grounded) or false
	local timeSinceLand = st and st.lastLandT and (now - st.lastLandT) or 999
	local jumpVy = computeJumpVy(hum, (st and st.lastJumpVy) or 0)

	if grounded and timeSinceLand <= CFG.RejumpWindow and jumpVy > 1 then
		local fallDy = vy * t - 0.5 * g * t * t
		local rejumpDy = math.max(0, jumpVy * t - 0.5 * g * t * t)
		local weight = CFG.RejumpBlend * (1 - (timeSinceLand / CFG.RejumpWindow))
		dy = fallDy * (1 - weight) + rejumpDy * weight
	elseif not grounded and vy < -4 and jumpVy > 1 and st and st.wasFalling then
		local floorY = getFloorY(part.Position, mc, excl)
		if floorY then
			local distToFloor = math.max(0, (part.Position.Y - 2.6) - floorY)
			local tLand = (g > 0) and (math.max(0, -vy - math.sqrt(math.max(0, vy * vy - 2 * g * distToFloor))) / g) or 999
			if tLand > 0 and tLand < t then
				local remT = t - tLand
				local bounceDy = math.max(0, jumpVy * remT - 0.5 * g * remT * remT)
				dy = -distToFloor + bounceDy * CFG.RejumpBlend
			else
				dy = vy * t - 0.5 * g * t * t
			end
		else
			dy = vy * t - 0.5 * g * t * t
		end
	else
		dy = vy * t - 0.5 * g * t * t
	end

	dy = math.clamp(dy, -CFG.MaxVerticalOffset, CFG.MaxVerticalOffset)
	return part.Position + Vector3.new(dx, dy, dz)
end

local function pickShot(mc)
	local lt = mc:FindFirstChild("LowerTorso") or mc:FindFirstChild("Torso") or mc:FindFirstChild("HumanoidRootPart") or mc:FindFirstChild("UpperTorso")
	if not lt or not lt:IsA("BasePart") then return nil, nil end
	local orig = clampInside(lt, lt.CFrame:PointToWorldSpace(Vector3.new(0, -lt.Size.Y * 0.35, 0)), 0.40)
	local hum = mc:FindFirstChildOfClass("Humanoid")
	local st = motionState[mc]
	local excl = { mc }
	if getChar() then table.insert(excl, getChar()) end

	for _, part in ipairs(getBodyParts(mc)) do
		local pred = predictPartPos(part, mc, hum, st, orig, excl)
		local tgt = clampInside(part, pred, 0.38)
		if not pointBlocked(tgt, mc, excl) and pathClear(orig, tgt, mc, excl) then
			return orig, tgt
		end
	end
	return orig, clampInside(lt, lt.Position, 0.35)
end

local function findGun(cont)
	if not cont then return nil end
	local d = cont:FindFirstChild("Gun")
	if d and d:IsA("Tool") then return d end
	for _, o in ipairs(cont:GetDescendants()) do
		if o:IsA("Tool") and o.Name == "Gun" then return o end
	end
	return nil
end

local function ensureGun()
	local c, h, bp = getChar(), getHum(), LocalPlayer:FindFirstChild("Backpack")
	if not c or not h or h.Health <= 0 then return nil end
	local eq = findGun(c)
	if eq then return eq end
	local bg = findGun(bp)
	if not bg then return nil end
	h:EquipTool(bg)
	local el = 0
	while el < 0.5 do
		eq = findGun(c)
		if eq then return eq end
		el += RunService.Heartbeat:Wait()
	end
	return findGun(c)
end

local function findSafeShotCFrame(gun, mc)
	local char = getChar()
	local root = getRoot()
	if not char or not root then return nil end

	local mRoot = mc:FindFirstChild("HumanoidRootPart") or mc:FindFirstChild("LowerTorso") or mc:FindFirstChild("Torso")
	if not mRoot or not mRoot:IsA("BasePart") then return nil end

	local basePos = root.Position
	local lookPos = Vector3.new(mRoot.Position.X, basePos.Y, mRoot.Position.Z)
	local baseCf = CFrame.lookAt(basePos, lookPos)
	if isHandleClearAtCFrame(gun, baseCf, mc) then
		return baseCf
	end

	local offsets = {
		Vector3.new(0, 0, 2.5),
		Vector3.new(2.5, 0, 0),
		Vector3.new(-2.5, 0, 0),
		Vector3.new(0, 0, -2.5),
		Vector3.new(4.5, 0, 2.0),
		Vector3.new(-4.5, 0, 2.0),
		Vector3.new(0, 2.2, 1.5),
		Vector3.new(0, -1.6, 2.0),
	}
	for _, off in ipairs(offsets) do
		local candPos = basePos + off
		if (candPos - basePos).Magnitude <= CFG.SafeTpMaxRadius then
			local candCf = CFrame.lookAt(candPos, Vector3.new(mRoot.Position.X, candPos.Y, mRoot.Position.Z))
			if isHandleClearAtCFrame(gun, candCf, mc) then
				return candCf
			end
		end
	end

	local ringRadii = { 7, 11, 16 }
	for _, r in ipairs(ringRadii) do
		for deg = 0, 315, 45 do
			local rad = math.rad(deg)
			local candPos = mRoot.Position + Vector3.new(math.cos(rad) * r, 0.5, math.sin(rad) * r)
			local candCf = CFrame.lookAt(candPos, Vector3.new(mRoot.Position.X, candPos.Y, mRoot.Position.Z))
			if isHandleClearAtCFrame(gun, candCf, mc) then
				return candCf
			end
		end
	end

	return nil
end

local function teleportForClearHandle(gun, mc)
	local char = getChar()
	local root = getRoot()
	if not char or not root or not gun or not mc then return false end
	if isHandleClearAtCFrame(gun, root.CFrame, mc) then
		return true
	end

	local safeCf = findSafeShotCFrame(gun, mc)
	if not safeCf then return false end

	pcall(function()
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
	end)
	char:PivotTo(safeCf)
	RunService.Heartbeat:Wait()
	return isHandleClearAtCFrame(gun, root.CFrame, mc)
end

local function shootMurderer(forceClearHandle)
	local now = os.clock()
	if busy or (not forceClearHandle and (now - lastTapT) < CFG.TapDebounce) then return false end
	lastTapT = now; busy = true

	local fired = false
	local gun = ensureGun()
	if gun and gun:IsA("Tool") then
		local mc = getMurderer()
		if mc and not isMurdererMarkedDead() then
			if forceClearHandle then
				teleportForClearHandle(gun, mc)
			end
			local rem = gun:FindFirstChild("Shoot")
			if not rem then
				for _, desc in ipairs(gun:GetDescendants()) do
					if desc:IsA("RemoteEvent") and desc.Name == "Shoot" then rem = desc; break end
				end
			end
			if rem and rem:IsA("RemoteEvent") and (os.clock() - lastShotT) >= CFG.ShotCooldown then
				local o, t = pickShot(mc)
				if o and t and aliveChar(mc) and not isMurdererMarkedDead() and gun.Parent == getChar() then
					lastShotT = os.clock()
					fired = true
					local lt = (t - o).Magnitude > 0.001 and t or (o + Vector3.new(0, 0, -1))
					rem:FireServer(CFrame.lookAt(o, lt), CFrame.new(t))
				end
			end
		end
	end

	busy = false
	return fired
end

local function runFullBagAutoShootLoop()
	if autoShootLoopActive then return end
	autoShootLoopActive = true

	local originCf = nil
	local root0 = getRoot()
	if root0 then originCf = root0.CFrame end

	while State.AutoShootFullBag and isBagFull() and activeRoleAlive() do
		if isMurdererMarkedDead() then
			break
		end

		local gun = ensureGun()
		local mc = getMurderer()
		if gun and mc and not isMurdererMarkedDead() then
			local root = getRoot()
			if root and not isHandleClearAtCFrame(gun, root.CFrame, mc) then
				teleportForClearHandle(gun, mc)
			end
			shootMurderer(true)
		end

		task.wait(CFG.AutoShootBurstInterval)
	end

	if CFG.SafeTpReturnAfterKill and originCf and activeRoleAlive() then
		local char = getChar()
		local root = getRoot()
		if char and root then
			pcall(function()
				root.AssemblyLinearVelocity = Vector3.zero
				root.AssemblyAngularVelocity = Vector3.zero
				char:PivotTo(originCf)
			end)
		end
	end

	autoShootLoopActive = false
end

task.spawn(function()
	while true do
		task.wait(CFG.AutoShootScanInterval)
		if State.AutoShootFullBag and not autoShootLoopActive and activeRoleAlive() and isBagFull() and not isMurdererMarkedDead() then
			task.spawn(runFullBagAutoShootLoop)
		end
	end
end)

addConn(RunService.Heartbeat:Connect(function(dt)
	local mc = getMurderer()
	if not mc then return end
	local now = os.clock()
	local sdt = math.clamp(dt or 0.016, 0.004, 0.08)

	local root = mc:FindFirstChild("HumanoidRootPart") or mc:FindFirstChild("LowerTorso") or mc:FindFirstChild("Torso")
	local hum = mc:FindFirstChildOfClass("Humanoid")
	local st = motionState[mc]
	if not st then
		st = {
			lastPos = root and root.Position or nil,
			lastVel = Vector3.zero,
			accel = Vector3.zero,
			grounded = true,
			wasFalling = false,
			lastLandT = 0,
			lastJumpVy = 0,
		}
		motionState[mc] = st
	end

	if root and root:IsA("BasePart") then
		local pos = root.Position
		local vel = root.AssemblyLinearVelocity
		if st.lastPos then
			local dispVel = (pos - st.lastPos) / sdt
			if dispVel.Magnitude < 260 then vel = vel:Lerp(dispVel, 0.5) end
		end
		st.accel = (vel - st.lastVel) / sdt

		local state = hum and hum:GetState()
		local isAirState = state == Enum.HumanoidStateType.Freefall
			or state == Enum.HumanoidStateType.Jumping
			or state == Enum.HumanoidStateType.Flying

		local nowGrounded = not isAirState
		if hum and nowGrounded and math.abs(vel.Y) > 6 then
			local excl = { mc }
			if getChar() then table.insert(excl, getChar()) end
			if not getFloorY(pos, mc, excl) then nowGrounded = false end
		end

		if not st.grounded and nowGrounded then st.lastLandT = now end
		if vel.Y > 4 and (st.grounded or (now - st.lastLandT) <= CFG.RejumpWindow) then
			if vel.Y > st.lastJumpVy then st.lastJumpVy = vel.Y end
		end
		st.wasFalling = (not nowGrounded and vel.Y < -2)
		st.grounded = nowGrounded
		st.lastPos = pos
		st.lastVel = vel
	end

	for _, n in ipairs({ "LowerTorso", "UpperTorso", "Torso", "Head", "HumanoidRootPart" }) do
		local p = mc:FindFirstChild(n)
		if p and p:IsA("BasePart") then
			local prev = velHist[p]
			local vel = p.AssemblyLinearVelocity
			if prev and prev.pos and (now - prev.t) > 0.002 and (now - prev.t) < 0.25 then
				local sv = (p.Position - prev.pos) / (now - prev.t)
				if sv.Magnitude < 260 then vel = vel:Lerp(sv, 0.5) end
			end
			velHist[p] = { pos = p.Position, t = now, vel = vel, dt = sdt }
		end
	end
end))

-- ===================== GUI (ПК + Android) =====================
do
	local sg = Instance.new("ScreenGui")
	sg.Name = "MM2GrabAndShootGui"
	sg.ResetOnSpawn = false
	sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	sg.Parent = PARENT

	local panel = Instance.new("Frame")
	panel.Size = UDim2.fromOffset(256, 236)
	panel.Position = UDim2.new(0.5, -128, 0.68, 0)
	panel.BackgroundColor3 = Color3.fromRGB(22, 10, 12)
	panel.BorderSizePixel = 0
	panel.Active = true
	panel.Parent = sg
	panelRef = panel
	Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 12)
	local stroke = Instance.new("UIStroke", panel)
	stroke.Color = Color3.fromRGB(205, 35, 50)
	stroke.Thickness = 1

	local function makeDraggable(target)
		local dragging, dragStart, startPos
		target.InputBegan:Connect(function(inp)
			if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
				dragging = true; dragStart = inp.Position; startPos = target.Position
			end
		end)
		addConn(UserInputService.InputChanged:Connect(function(inp)
			if dragging and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
				local d = inp.Position - dragStart
				target.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
			end
		end))
		addConn(UserInputService.InputEnded:Connect(function(inp)
			if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
				dragging = false
			end
		end))
	end
	makeDraggable(panel)

	local function createToggleRow(yPos, labelText, getState, setState, onEnable)
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -16, 0, 38)
		row.Position = UDim2.fromOffset(8, yPos)
		row.BackgroundColor3 = Color3.fromRGB(36, 15, 20)
		row.BorderSizePixel = 0
		row.Parent = panel
		Instance.new("UICorner", row).CornerRadius = UDim.new(0, 8)

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, -66, 1, 0)
		lbl.Position = UDim2.fromOffset(10, 0)
		lbl.BackgroundTransparency = 1
		lbl.Text = labelText
		lbl.TextColor3 = Color3.new(1, 1, 1)
		lbl.Font = Enum.Font.GothamBold
		lbl.TextSize = 10
		lbl.TextWrapped = true
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.Parent = row

		local track = Instance.new("TextButton")
		track.Size = UDim2.fromOffset(48, 24)
		track.Position = UDim2.new(1, -8, 0.5, 0)
		track.AnchorPoint = Vector2.new(1, 0.5)
		track.BackgroundColor3 = getState() and Color3.fromRGB(46, 185, 115) or Color3.fromRGB(64, 72, 82)
		track.Text = ""
		track.AutoButtonColor = false
		track.Parent = row
		Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)

		local knob = Instance.new("Frame")
		knob.Size = UDim2.fromOffset(18, 18)
		knob.Position = getState() and UDim2.fromOffset(27, 3) or UDim2.fromOffset(3, 3)
		knob.BackgroundColor3 = Color3.new(1, 1, 1)
		knob.BorderSizePixel = 0
		knob.Parent = track
		Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

		local function refresh()
			local active = getState()
			TweenService:Create(track, TweenInfo.new(0.16), {
				BackgroundColor3 = active and Color3.fromRGB(46, 185, 115) or Color3.fromRGB(64, 72, 82),
			}):Play()
			TweenService:Create(knob, TweenInfo.new(0.16), {
				Position = active and UDim2.fromOffset(27, 3) or UDim2.fromOffset(3, 3),
			}):Play()
		end

		track.MouseButton1Click:Connect(function()
			setState(not getState())
			refresh()
			if getState() and onEnable then
				onEnable()
			end
		end)
	end

	-- 1: Тумблер auto grab gun
	createToggleRow(
		8,
		"auto grab gun",
		function() return State.AutoGrab end,
		function(v) State.AutoGrab = v end,
		function()
			if not hasGun() and activeRoleAlive() then
				local d = findDrop()
				if d then task.spawn(function() grabDrop(d) end) end
			end
		end
	)

	-- 2: Тумблер auto shoot murderer(when full bag)
	createToggleRow(
		52,
		"auto shoot murderer(when full bag)",
		function() return State.AutoShootFullBag end,
		function(v) State.AutoShootFullBag = v end,
		function()
			if isBagFull() and not isMurdererMarkedDead() then
				task.spawn(runFullBagAutoShootLoop)
			end
		end
	)

	-- 3: Тумблер Kill all (when full bag)
	createToggleRow(
		96,
		"Kill all (when full bag)",
		function() return State.KillAllWhenFullBag end,
		function(v) State.KillAllWhenFullBag = v end,
		function()
			if isBagFull() and hasKnifeInBackpackOrChar() then
				task.spawn(runKillAllWhenFullBagLoop)
			end
		end
	)

	-- 4: Тумблер anti-AFK
	createToggleRow(
		140,
		"anti-AFK",
		function() return State.AntiAFK end,
		function(v) State.AntiAFK = v end,
		function()
			task.spawn(function() performAntiAFKTap(panelRef) end)
		end
	)

	local shootBtn = Instance.new("TextButton")
	shootBtn.Size = UDim2.new(1, -16, 0, 40)
	shootBtn.Position = UDim2.fromOffset(8, 188)
	shootBtn.BackgroundColor3 = Color3.fromRGB(205, 35, 50)
	shootBtn.TextColor3 = Color3.new(1, 1, 1)
	shootBtn.Font = Enum.Font.GothamBold
	shootBtn.TextSize = 12
	shootBtn.Text = "SHOOT MURDERER [F]"
	shootBtn.Parent = panel
	Instance.new("UICorner", shootBtn).CornerRadius = UDim.new(0, 8)
	shootBtn.MouseButton1Click:Connect(function()
		task.spawn(function() shootMurderer(true) end)
	end)

	addConn(UserInputService.InputBegan:Connect(function(inp, gp)
		if not gp and inp.KeyCode == CFG.Hotkey then
			task.spawn(function() shootMurderer(true) end)
		end
	end))
end
