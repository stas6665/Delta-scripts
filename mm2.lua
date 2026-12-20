--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local ContextActionService = game:GetService("ContextActionService")
local CollectionService = game:GetService("CollectionService")

local player = Players.LocalPlayer
if not player then
	Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
	player = Players.LocalPlayer
end

local playerGui = player:WaitForChild("PlayerGui")

local CONFIG = {
	DefaultFarmSpeed = 16,
	MinFarmSpeed = 4,
	MaxFarmSpeed = 80,
	ClusterRadius = 17,
	TeleportDelay = 1.6,
	AlternateCooldown = false,
	SecondaryCooldown = 2.0,
	FountainScanDelay = 1.5,
	ReturnDelay = 0.08,
	StrictRoundCheck = true,
	CoinScanInterval = 1.0,
	ToggleKey = Enum.KeyCode.RightShift,
	FountainColor = Color3.fromRGB(152, 194, 219),
	FountainTransparency = 0.25,
	InstantTouchRadius = 0,
	FootContactInset = 0.08,
	ForefootOffset = 0.55,
	CoinApproachDistance = 3.2,
	CoinPullSnapDistance = 1.35,
	CoinPullSpeed = 88,
	CoinPullDuration = 0.18,
	LockControlsDuringFarm = true,
	AutoFarmNoClip = true,
	AutoFarmNoClipRadius = 24,
	AntiKickEnabled = false,
	AntiKickPulseInterval = 45,
	AntiKickCameraJitterRad = 0.001,

	-- Full Bag Triggers
	AutoShootFullBagDefault = false,
	KillAllWhenFullBagDefault = false,
	FullBagPollInterval = 0.22,
	AutoShootBurstInterval = 0.14,
	ShotCooldown = 0.65,
	MaxShotDistance = 350,
	BulletSpeed = 1200,
	GravityInfluence = 1.0,
	HandleClearRadius = 1.15,
	SafeTpMaxRadius = 14,
	KillAllEquipInterval = 0.08,
	KillAllDefaultCooldown = 0.25,
	ReturnToAnchorAfterFullBag = true,
}

local function safeGetEnv(): { [string]: any }
	local ok, env = pcall(function()
		if type(getgenv) == "function" then
			return getgenv()
		end
		return nil
	end)
	if ok and type(env) == "table" then
		return env
	end
	return _G :: any
end

local stateHolder = safeGetEnv()
if type(stateHolder.__WinterFountainFarmCleanup) == "function" then
	pcall(stateHolder.__WinterFountainFarmCleanup)
end

local connections: { RBXScriptConnection } = {}
local farmingEnabled = false
local farmThread: thread? = nil
local fullBagWatcherThread: thread? = nil
local fullBagActionActive = false
local stopAdvancedAntiKick: (() -> ())? = nil
local fountainAnchorCFrame: CFrame? = nil
local cycleIndex = 0
local controlsLocked = false
local collectedCoinIds: { [string]: boolean } = {}
local bagFullByRemote = false
local bagCurrentCoins = 0
local bagMaxCoins = 0
local activeBagId: string? = nil
local activeCurrencyId: string? = nil
local farmElapsedSec = 0
local sessionCollected = 0

local autoShootFullBagEnabled = CONFIG.AutoShootFullBagDefault
local killAllWhenFullBagEnabled = CONFIG.KillAllWhenFullBagDefault

local savedHumanoidState = {
	walkSpeed = 16,
	jumpPower = 50,
	jumpHeight = 7.2,
	useJumpPower = true,
}

local autoFarmNoClipSaved: { [BasePart]: boolean } = {}

local function trackConn(conn: RBXScriptConnection): RBXScriptConnection
	table.insert(connections, conn)
	return conn
end

local function safeTouch(partA: BasePart, partB: BasePart)
	local okFn, touchFn = pcall(function()
		return (getgenv and getgenv().firetouchinterest) or firetouchinterest
	end)
	if okFn and type(touchFn) == "function" then
		pcall(touchFn, partA, partB, 0)
		pcall(touchFn, partA, partB, 1)
	end
end

-- ==================== ProfileData & Candy Helpers ====================
local profileData: any = nil
pcall(function()
	local modulesFolder = ReplicatedStorage:FindFirstChild("Modules")
	local profileMod = modulesFolder and modulesFolder:FindFirstChild("ProfileData")
	if profileMod and profileMod:IsA("ModuleScript") then
		profileData = require(profileMod)
	end
end)

local function formatComma(num: number): string
	local sign = if num < 0 then "-" else ""
	local s = tostring(math.floor(math.abs(num)))
	repeat
		local replaced: number
		s, replaced = string.gsub(s, "^(%d+)(%d%d%d)", "%1,%2")
	until replaced == 0
	return sign .. s
end

local function formatTimer(sec: number): string
	local total = math.max(0, math.floor(sec))
	local mins = math.floor(total / 60)
	local rem = total % 60
	return string.format("%02d:%02d", mins, rem)
end

local function getCandyBalance(): number
	local mats = profileData and profileData.Materials
	local owned = mats and mats.Owned
	if type(owned) == "table" then
		if activeCurrencyId and type(owned[activeCurrencyId]) == "number" then
			return owned[activeCurrencyId]
		end
		local bestVal: number? = nil
		for key, val in pairs(owned) do
			if type(key) == "string" and type(val) == "number" then
				local lower = string.lower(key)
				if string.find(lower, "cand", 1, true) or string.find(lower, "cookie", 1, true) or string.find(lower, "ginger", 1, true) then
					if not bestVal or val > bestVal then
						bestVal = val
					end
				end
			end
		end
		if bestVal ~= nil then
			return bestVal
		end
	end
	if profileData and type(profileData.Coins) == "number" then
		return profileData.Coins
	end
	return 0
end

-- ==================== Gentle Anti-AFK ====================
local function createAdvancedAntiKick(
	targetPlayer: Player,
	trackConnFn: (RBXScriptConnection) -> RBXScriptConnection,
	isAliveState: () -> boolean
): () -> ()
	local running = true

	trackConnFn(targetPlayer.Idled:Connect(function()
		if not running then
			return
		end
		local cam = workspace.CurrentCamera
		if cam then
			pcall(function()
				cam.CFrame = cam.CFrame * CFrame.Angles(0, CONFIG.AntiKickCameraJitterRad, 0)
			end)
		end
	end))

	trackConnFn(GuiService.ErrorMessageChanged:Connect(function(msg)
		if running and type(msg) == "string" and msg ~= "" then
			warn("[AntiKick] ErrorMessage:", msg)
		end
	end))

	local thread = task.spawn(function()
		local flip = false
		while running and isAliveState() do
			task.wait(CONFIG.AntiKickPulseInterval)
			if not running or not isAliveState() then
				break
			end
			flip = not flip
			local angle = if flip then CONFIG.AntiKickCameraJitterRad else -CONFIG.AntiKickCameraJitterRad
			local cam = workspace.CurrentCamera
			if cam then
				pcall(function()
					cam.CFrame = cam.CFrame * CFrame.Angles(0, angle, 0)
				end)
			end
		end
	end)

	return function()
		running = false
		pcall(task.cancel, thread)
	end
end

-- ==================== Round & Role Cache ====================
type RoleEntry = { Role: string, Dead: boolean }

local roundRolesCache: { [string]: RoleEntry } = {}
local roundActive = false
local hasReceivedRoleData = false

local function getMyRoleAndDead(): (string, boolean)
	local entry = roundRolesCache[player.Name]
	if entry then
		return entry.Role, entry.Dead == true
	end
	local attrRole = player:GetAttribute("Role")
	local attrDead = player:GetAttribute("Dead")
	local roleStr = if type(attrRole) == "string" then attrRole else ""
	return roleStr, attrDead == true
end

local function isAliveCharacter(char: Model?): boolean
	if not char or not char.Parent then
		return false
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return false
	end
	return (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")) ~= nil
end

local function canFarmThisRound(): (boolean, string)
	local myRole, isDead = getMyRoleAndDead()
	if isDead or not isAliveCharacter(player.Character) then
		return false, "Status: You are DEAD — waiting"
	end
	if myRole == "" then
		return false, "Status: No role assigned — waiting"
	end
	if CONFIG.StrictRoundCheck then
		if hasReceivedRoleData and not roundActive then
			return false, "Status: Round not active — waiting"
		end
		if next(roundRolesCache) ~= nil then
			local hasAliveRole = false
			for _, entry in pairs(roundRolesCache) do
				if type(entry) == "table" and type(entry.Role) == "string" and entry.Role ~= "" and not entry.Dead then
					hasAliveRole = true
					break
				end
			end
			if not hasAliveRole then
				return false, "Status: Round ended — waiting"
			end
		end
	end
	return true, ("Status: Farming (%s)..."):format(myRole)
end

local function isGuiActuallyVisible(gui: GuiObject): boolean
	local current: Instance? = gui
	while current and current:IsA("GuiObject") do
		if not current.Visible then
			return false
		end
		current = current.Parent
	end
	if gui:IsA("ImageLabel") or gui:IsA("ImageButton") then
		if gui.ImageTransparency >= 0.99 then
			return false
		end
	end
	return true
end

local function isBagFull(): boolean
	local mainGui = playerGui:FindFirstChild("MainGUI")
	local gameFrame = mainGui and mainGui:FindFirstChild("Game")
	local coinBags = gameFrame and gameFrame:FindFirstChild("CoinBags")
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
	if bagMaxCoins > 0 and bagCurrentCoins >= bagMaxCoins then
		return true
	end
	return bagFullByRemote
end

-- ==================== Forward Declarations ====================
local restoreAutoFarmNoClip: () -> ()
local setManualControlsLocked: (locked: boolean) -> ()
local setStatusText: (text: string) -> ()
local getFeetOffset: (character: Model, root: BasePart) -> number
local applyAutoFarmNoClip: (char: Model, root: BasePart) -> ()
local findFountainIceAnchor: (origin: Vector3) -> CFrame?
local runFountainTeleportLoop: () -> ()

-- ==================== Knife / Kill All (Full Bag) ====================
local lastKnifeEquipT = 0
local lastKnifeAttackT = 0

local function isKnifeItem(item: Instance?): boolean
	return item ~= nil and item:IsA("Tool") and (item.Name == "Knife" or item:GetAttribute("IsKnife") == true)
end

local function isKnifeUsable(knifeTool: Tool?): boolean
	if not knifeTool or not knifeTool:IsA("Tool") or not knifeTool.Parent then
		return false
	end
	return knifeTool:GetAttribute("Disabled") ~= true
end

local function findUsableKnifeTool(): (Tool?, boolean)
	local backpack = player:FindFirstChild("Backpack")
	if backpack then
		for _, item in ipairs(backpack:GetChildren()) do
			if isKnifeItem(item) and isKnifeUsable(item :: Tool) then
				return item :: Tool, false
			end
		end
	end
	local char = player.Character
	if char then
		for _, item in ipairs(char:GetChildren()) do
			if isKnifeItem(item) and isKnifeUsable(item :: Tool) then
				return item :: Tool, true
			end
		end
	end
	return nil, false
end

local function hasKnifeInBackpackOrChar(): boolean
	local knife = findUsableKnifeTool()
	return knife ~= nil
end

local function getKnifeCooldown(knifeTool: Tool?): number
	local defaultCooldown = CONFIG.KillAllDefaultCooldown
	if knifeTool then
		for _, attrName in ipairs({ "Cooldown", "AttackCooldown", "KnifeCooldown", "StabCooldown", "SwingCooldown" }) do
			local attrVal = knifeTool:GetAttribute(attrName)
			if type(attrVal) == "number" and attrVal > 0 and attrVal <= 5 then
				defaultCooldown = attrVal
				break
			end
		end
		if knifeTool:GetAttribute("EquippedPerk") == "Sleight" then
			defaultCooldown = math.max(0.12, defaultCooldown * 0.7)
		end
	end
	return math.clamp(defaultCooldown, 0.08, 3)
end

local function collectAliveKillTargets()
	local targets: { { Player: Player, Humanoid: Humanoid, HRP: BasePart?, Part: BasePart } } = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= player and p.Parent and p.Character then
			local entry = roundRolesCache[p.Name]
			if not (entry ~= nil and entry.Dead == true) then
				local hum = p.Character:FindFirstChildOfClass("Humanoid")
				local hrp = p.Character:FindFirstChild("HumanoidRootPart")
				local part = (if hrp and hrp:IsA("BasePart") then hrp else nil)
					or (p.Character:FindFirstChild("UpperTorso") :: BasePart?)
					or (p.Character:FindFirstChild("Torso") :: BasePart?)
					or (p.Character:FindFirstChild("Head") :: BasePart?)
				if hum and hum.Health > 0 and part and part:IsA("BasePart") then
					table.insert(targets, {
						Player = p,
						Humanoid = hum,
						HRP = if hrp and hrp:IsA("BasePart") then hrp else nil,
						Part = part,
					})
				end
			end
		end
	end
	return targets
end

local function triggerKnifeStab(knifeTool: Tool, targetPart: BasePart)
	if not isKnifeUsable(knifeTool) then
		return
	end
	pcall(function()
		knifeTool:Activate()
	end)
	local eventsFolder = knifeTool:FindFirstChild("Events")
	local stabEvent = (eventsFolder and eventsFolder:FindFirstChild("KnifeStabbed"))
		or knifeTool:FindFirstChild("KnifeStabbed", true)
	if stabEvent and stabEvent:IsA("RemoteEvent") then
		pcall(function()
			stabEvent:FireServer()
		end)
	end
	local handle = knifeTool:FindFirstChild("Handle")
	if handle and handle:IsA("BasePart") then
		safeTouch(handle, targetPart)
	end
end

local function runKillAllWhenFullBag(anchorCf: CFrame?)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not (char and root and root:IsA("BasePart") and hum and hum.Health > 0) then
		return
	end

	local knifeTool, equipped = findUsableKnifeTool()
	if not knifeTool then
		return
	end

	local origin = anchorCf or root.CFrame
	local guard = 0
	while killAllWhenFullBagEnabled and isBagFull() and isAliveCharacter(char) and guard < 120 do
		guard += 1
		knifeTool, equipped = findUsableKnifeTool()
		if not knifeTool then
			break
		end
		local targets = collectAliveKillTargets()
		if #targets == 0 then
			break
		end
		if not equipped and (os.clock() - lastKnifeEquipT) >= CONFIG.KillAllEquipInterval then
			lastKnifeEquipT = os.clock()
			pcall(function()
				hum:EquipTool(knifeTool)
			end)
		end
		local cd = getKnifeCooldown(knifeTool)
		if (os.clock() - lastKnifeAttackT) >= cd then
			local strikePoint = origin.Position + (origin.LookVector * 1.8)
			pcall(function()
				root.CFrame = CFrame.lookAt(origin.Position, strikePoint)
				root.AssemblyLinearVelocity = Vector3.zero
				root.AssemblyAngularVelocity = Vector3.zero
			end)
			for _, entry in ipairs(targets) do
				local targetRoot = entry.HRP or entry.Part
				pcall(function()
					if targetRoot and not targetRoot.Anchored then
						targetRoot.CFrame = CFrame.new(strikePoint)
						targetRoot.AssemblyLinearVelocity = Vector3.zero
						targetRoot.AssemblyAngularVelocity = Vector3.zero
					end
				end)
				triggerKnifeStab(knifeTool, entry.Part)
			end
			lastKnifeAttackT = os.clock()
		end
		task.wait(0.12)
	end
end

-- ==================== Auto Shoot Murderer (Full Bag) ====================
local lastShotT = 0

local function isMurdererRoleStr(r: string?): boolean
	if type(r) ~= "string" then
		return false
	end
	local s = string.lower(r)
	return s == "murderer" or s == "murder" or s == "killer"
end

local function findMurdererCharacter(): Model?
	for name, entry in pairs(roundRolesCache) do
		if isMurdererRoleStr(entry.Role) and not entry.Dead then
			local plr = Players:FindFirstChild(name)
			if plr and plr:IsA("Player") and plr ~= player and isAliveCharacter(plr.Character) then
				return plr.Character
			end
		end
	end
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= player and isAliveCharacter(plr.Character) then
			local bp = plr:FindFirstChild("Backpack")
			if (plr.Character and plr.Character:FindFirstChild("Knife")) or (bp and bp:FindFirstChild("Knife")) then
				return plr.Character
			end
		end
	end
	return nil
end

local function findGunTool(): (Tool?, boolean)
	local char = player.Character
	if char then
		local g = char:FindFirstChild("Gun")
		if g and g:IsA("Tool") then
			return g, true
		end
	end
	local bp = player:FindFirstChild("Backpack")
	if bp then
		local g = bp:FindFirstChild("Gun")
		if g and g:IsA("Tool") then
			return g, false
		end
	end
	return nil, false
end

local function isMapPartForShot(hp: BasePart, murdChar: Model): boolean
	if not hp.CanCollide or hp.Transparency >= 0.95 then
		return false
	end
	local myChar = player.Character
	if (myChar and hp:IsDescendantOf(myChar)) or hp:IsDescendantOf(murdChar) then
		return false
	end
	local model = hp:FindFirstAncestorOfClass("Model")
	return not (model and Players:GetPlayerFromCharacter(model))
end

local function isHandleClearAtCFrame(gun: Tool, cf: CFrame, murdChar: Model): boolean
	local myChar = player.Character
	local root = myChar and myChar:FindFirstChild("HumanoidRootPart")
	if not (myChar and root and root:IsA("BasePart")) then
		return false
	end
	local handle = gun:FindFirstChild("Handle")
	local handleOffset = if handle and handle:IsA("BasePart")
		then root.CFrame:ToObjectSpace(handle.CFrame)
		else CFrame.new(1.2, -0.3, -1.6)
	local worldHandlePos = (cf * handleOffset).Position

	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = { myChar, murdChar }

	for _, hp in ipairs(workspace:GetPartBoundsInRadius(worldHandlePos, CONFIG.HandleClearRadius, op)) do
		if hp:IsA("BasePart") and isMapPartForShot(hp, murdChar) then
			return false
		end
	end

	local mRoot = murdChar:FindFirstChild("HumanoidRootPart") or murdChar:FindFirstChild("Torso")
	if mRoot and mRoot:IsA("BasePart") then
		local toMurd = mRoot.Position - worldHandlePos
		if toMurd.Magnitude > 0.5 and toMurd.Magnitude <= CONFIG.MaxShotDistance then
			local rp = RaycastParams.new()
			rp.FilterType = Enum.RaycastFilterType.Exclude
			rp.FilterDescendantsInstances = { myChar, murdChar }
			local res = workspace:Raycast(worldHandlePos, toMurd, rp)
			if res and res.Instance and res.Instance:IsA("BasePart") and isMapPartForShot(res.Instance, murdChar) then
				return false
			end
		end
	end
	return true
end

local function tryTeleportClearShot(gun: Tool, murdChar: Model)
	local myChar = player.Character
	local root = myChar and myChar:FindFirstChild("HumanoidRootPart")
	if not (myChar and root and root:IsA("BasePart")) then
		return
	end
	if isHandleClearAtCFrame(gun, root.CFrame, murdChar) then
		return
	end
	local mRoot = murdChar:FindFirstChild("HumanoidRootPart") or murdChar:FindFirstChild("Torso")
	if not (mRoot and mRoot:IsA("BasePart")) then
		return
	end
	for r = 7, 16, 4.5 do
		for deg = 0, 315, 45 do
			local rad = math.rad(deg)
			local candPos = mRoot.Position + Vector3.new(math.cos(rad) * r, 0.5, math.sin(rad) * r)
			if (candPos - root.Position).Magnitude <= CONFIG.SafeTpMaxRadius then
				local candCf = CFrame.lookAt(candPos, Vector3.new(mRoot.Position.X, candPos.Y, mRoot.Position.Z))
				if isHandleClearAtCFrame(gun, candCf, murdChar) then
					pcall(function()
						root.AssemblyLinearVelocity = Vector3.zero
						root.AssemblyAngularVelocity = Vector3.zero
						myChar:PivotTo(candCf)
					end)
					return
				end
			end
		end
	end
end

local function runAutoShootWhenFullBag()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not (char and hum and hum.Health > 0) then
		return
	end

	local guard = 0
	while autoShootFullBagEnabled and isBagFull() and isAliveCharacter(char) and guard < 80 do
		guard += 1
		local mc = findMurdererCharacter()
		if not mc then
			break
		end

		local gun, equipped = findGunTool()
		if not gun then
			break
		end
		if not equipped then
			pcall(function()
				hum:EquipTool(gun)
			end)
			task.wait(0.1)
			gun, equipped = findGunTool()
		end

		if gun and equipped then
			tryTeleportClearShot(gun, mc)
			local rem = gun:FindFirstChild("Shoot")
			if not rem then
				for _, desc in ipairs(gun:GetDescendants()) do
					if desc:IsA("RemoteEvent") and desc.Name == "Shoot" then
						rem = desc
						break
					end
				end
			end

			local targetPart = (mc:FindFirstChild("HumanoidRootPart") :: BasePart?)
				or (mc:FindFirstChild("UpperTorso") :: BasePart?)
				or (mc:FindFirstChild("Torso") :: BasePart?)

			local myRoot = char:FindFirstChild("HumanoidRootPart")
			if rem and rem:IsA("RemoteEvent") and targetPart and myRoot and myRoot:IsA("BasePart") and (os.clock() - lastShotT) >= CONFIG.ShotCooldown then
				local vel = targetPart.AssemblyLinearVelocity
				local dist = (targetPart.Position - myRoot.Position).Magnitude
				if dist <= CONFIG.MaxShotDistance then
					local tLead = math.clamp(dist / math.max(50, CONFIG.BulletSpeed), 0.015, 0.35)
					local g = math.max(0, workspace.Gravity) * CONFIG.GravityInfluence
					local predPos = targetPart.Position + Vector3.new(vel.X * tLead, vel.Y * tLead - 0.5 * g * tLead * tLead, vel.Z * tLead)
					local orig = myRoot.Position + Vector3.new(0, 1.2, 0)
					lastShotT = os.clock()
					pcall(function()
						rem:FireServer(CFrame.lookAt(orig, predPos), CFrame.new(predPos))
					end)
				end
			end
		end

		task.wait(CONFIG.AutoShootBurstInterval)
	end
end

-- ==================== UI (Christmas Art Edition) ====================
local function createChristmasGui()
	local old = playerGui:FindFirstChild("ChristmasFarmGui")
	if old then
		old:Destroy()
	end

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "ChristmasFarmGui"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	local baseW, baseH = 486, 444
	local collapsedH = 52

	local main = Instance.new("Frame")
	main.Name = "Main"
	main.Size = UDim2.fromOffset(baseW, baseH)
	main.Position = UDim2.fromScale(0.5, 0.5)
	main.AnchorPoint = Vector2.new(0.5, 0.5)
	main.BackgroundColor3 = Color3.fromRGB(12, 24, 34)
	main.BorderSizePixel = 0
	main.ClipsDescendants = true
	main.Parent = screenGui
	Instance.new("UICorner", main).CornerRadius = UDim.new(0, 18)

	local uiScale = Instance.new("UIScale")
	uiScale.Parent = main

	local function refreshScale()
		local cam = workspace.CurrentCamera
		local vp = cam and cam.ViewportSize or Vector2.new(baseW, baseH)
		local sx = (vp.X - 24) / baseW
		local sy = (vp.Y - 24) / baseH
		uiScale.Scale = math.clamp(math.min(sx, sy, 1), 0.55, 1)
	end
	refreshScale()
	do
		local cam = workspace.CurrentCamera
		if cam then
			trackConn(cam:GetPropertyChangedSignal("ViewportSize"):Connect(refreshScale))
		end
	end

	local outerStroke = Instance.new("UIStroke")
	outerStroke.Thickness = 2.5
	outerStroke.Color = Color3.fromRGB(246, 208, 118)
	outerStroke.Transparency = 0.1
	outerStroke.Parent = main

	local bgGrad = Instance.new("UIGradient")
	bgGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(18, 56, 48)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(12, 24, 36)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(82, 18, 28)),
	})
	bgGrad.Rotation = 32
	bgGrad.Parent = main

	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, collapsedH)
	header.BackgroundColor3 = Color3.fromRGB(142, 24, 38)
	header.BorderSizePixel = 0
	header.ZIndex = 3
	header.Parent = main

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -130, 1, 0)
	title.Position = UDim2.fromOffset(18, 2)
	title.BackgroundTransparency = 1
	title.Text = "🎄 Winter Hub  •  Fountain TP"
	title.TextColor3 = Color3.fromRGB(255, 246, 224)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 16
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.ZIndex = 6
	title.Parent = header

	local collapseBtn = Instance.new("TextButton")
	collapseBtn.Size = UDim2.fromOffset(30, 30)
	collapseBtn.Position = UDim2.new(1, -48, 0.5, 1)
	collapseBtn.AnchorPoint = Vector2.new(1, 0.5)
	collapseBtn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	collapseBtn.BackgroundTransparency = 0.82
	collapseBtn.Text = "−"
	collapseBtn.TextColor3 = Color3.fromRGB(255, 248, 235)
	collapseBtn.Font = Enum.Font.GothamBold
	collapseBtn.TextSize = 20
	collapseBtn.ZIndex = 6
	collapseBtn.Parent = header
	Instance.new("UICorner", collapseBtn).CornerRadius = UDim.new(0, 9)

	local closeBtn = Instance.new("TextButton")
	closeBtn.Size = UDim2.fromOffset(30, 30)
	closeBtn.Position = UDim2.new(1, -12, 0.5, 1)
	closeBtn.AnchorPoint = Vector2.new(1, 0.5)
	closeBtn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	closeBtn.BackgroundTransparency = 0.82
	closeBtn.Text = "×"
	closeBtn.TextColor3 = Color3.fromRGB(255, 248, 235)
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.TextSize = 20
	closeBtn.ZIndex = 6
	closeBtn.Parent = header
	Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 9)

	do
		local dragging = false
		local dragStart = Vector2.zero
		local startPos = UDim2.zero

		trackConn(header.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging = true
				dragStart = input.Position
				startPos = main.Position
			end
		end))

		trackConn(UserInputService.InputChanged:Connect(function(input)
			if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
				local delta = input.Position - dragStart
				local s = math.max(uiScale.Scale, 0.01)
				main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X / s, startPos.Y.Scale, startPos.Y.Offset + delta.Y / s)
			end
		end))

		trackConn(UserInputService.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging = false
			end
		end))
	end

	local bodyContainer = Instance.new("Frame")
	bodyContainer.Name = "Body"
	bodyContainer.Size = UDim2.new(1, 0, 1, -collapsedH)
	bodyContainer.Position = UDim2.fromOffset(0, collapsedH)
	bodyContainer.BackgroundTransparency = 1
	bodyContainer.ZIndex = 2
	bodyContainer.Parent = main

	local sidebar = Instance.new("Frame")
	sidebar.Size = UDim2.fromOffset(132, 344)
	sidebar.Position = UDim2.fromOffset(14, 24)
	sidebar.BackgroundColor3 = Color3.fromRGB(10, 22, 30)
	sidebar.BackgroundTransparency = 0.25
	sidebar.BorderSizePixel = 0
	sidebar.ZIndex = 2
	sidebar.Parent = bodyContainer
	Instance.new("UICorner", sidebar).CornerRadius = UDim.new(0, 14)

	local farmingTab = Instance.new("TextButton")
	farmingTab.Size = UDim2.new(1, -14, 0, 42)
	farmingTab.Position = UDim2.fromOffset(7, 8)
	farmingTab.BackgroundColor3 = Color3.fromRGB(188, 38, 54)
	farmingTab.Text = "❄️ Farming"
	farmingTab.TextColor3 = Color3.fromRGB(255, 250, 240)
	farmingTab.Font = Enum.Font.GothamBold
	farmingTab.TextSize = 14
	farmingTab.ZIndex = 3
	farmingTab.Parent = sidebar
	Instance.new("UICorner", farmingTab).CornerRadius = UDim.new(0, 11)

	local farmingPage = Instance.new("Frame")
	farmingPage.Name = "FarmingPage"
	farmingPage.Size = UDim2.new(1, -172, 0, 344)
	farmingPage.Position = UDim2.fromOffset(158, 24)
	farmingPage.BackgroundColor3 = Color3.fromRGB(12, 24, 34)
	farmingPage.BackgroundTransparency = 0.22
	farmingPage.BorderSizePixel = 0
	farmingPage.ZIndex = 2
	farmingPage.Parent = bodyContainer
	Instance.new("UICorner", farmingPage).CornerRadius = UDim.new(0, 14)

	local function createSwitch(
		parent: Instance,
		yPos: number,
		titleText: string,
		subText: string,
		initial: boolean,
		onToggle: (boolean) -> ()
	)
		local card = Instance.new("Frame")
		card.Size = UDim2.new(1, -20, 0, 56)
		card.Position = UDim2.fromOffset(10, yPos)
		card.BackgroundColor3 = Color3.fromRGB(22, 48, 56)
		card.BackgroundTransparency = 0.14
		card.BorderSizePixel = 0
		card.ZIndex = 3
		card.Parent = parent
		Instance.new("UICorner", card).CornerRadius = UDim.new(0, 12)

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, -86, 0, 22)
		lbl.Position = UDim2.fromOffset(14, 6)
		lbl.BackgroundTransparency = 1
		lbl.Text = titleText
		lbl.TextColor3 = Color3.fromRGB(246, 252, 255)
		lbl.Font = Enum.Font.GothamBold
		lbl.TextSize = 13
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.ZIndex = 4
		lbl.Parent = card

		local sub = Instance.new("TextLabel")
		sub.Size = UDim2.new(1, -86, 0, 18)
		sub.Position = UDim2.fromOffset(14, 29)
		sub.BackgroundTransparency = 1
		sub.Text = subText
		sub.TextColor3 = Color3.fromRGB(182, 218, 234)
		sub.Font = Enum.Font.Gotham
		sub.TextSize = 10
		sub.TextXAlignment = Enum.TextXAlignment.Left
		sub.ZIndex = 4
		sub.Parent = card

		local btn = Instance.new("TextButton")
		btn.Size = UDim2.fromOffset(58, 30)
		btn.Position = UDim2.new(1, -14, 0.5, 0)
		btn.AnchorPoint = Vector2.new(1, 0.5)
		btn.BackgroundColor3 = if initial then Color3.fromRGB(46, 185, 115) else Color3.fromRGB(54, 70, 82)
		btn.Text = ""
		btn.AutoButtonColor = false
		btn.ZIndex = 4
		btn.Parent = card
		Instance.new("UICorner", btn).CornerRadius = UDim.new(1, 0)

		local knob = Instance.new("Frame")
		knob.Size = UDim2.fromOffset(24, 24)
		knob.Position = if initial then UDim2.fromOffset(31, 3) else UDim2.fromOffset(3, 3)
		knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		knob.BorderSizePixel = 0
		knob.ZIndex = 5
		knob.Parent = btn
		Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

		local state = initial
		local function setVisual(v: boolean)
			state = v
			TweenService:Create(btn, TweenInfo.new(0.18), {
				BackgroundColor3 = if v then Color3.fromRGB(46, 185, 115) else Color3.fromRGB(54, 70, 82),
			}):Play()
			TweenService:Create(knob, TweenInfo.new(0.18), {
				Position = if v then UDim2.fromOffset(31, 3) else UDim2.fromOffset(3, 3),
			}):Play()
		end

		trackConn(btn.MouseButton1Click:Connect(function()
			setVisual(not state)
			onToggle(state)
		end))

		return btn, knob, setVisual
	end

	local toggleBtn, knob, setFarmToggleVisual = createSwitch(
		farmingPage,
		8,
		"Fountain TP Farm ❄️",
		"Near-TP → Snap Pull → Full CD",
		false,
		function(v)
			if v then
				farmingEnabled = true
				cycleIndex = 0
				farmElapsedSec = 0
				sessionCollected = 0
				setManualControlsLocked(true)
				if not farmThread then
					farmThread = task.spawn(runFountainTeleportLoop)
				end
			else
				farmingEnabled = false
				farmThread = nil
				restoreAutoFarmNoClip()
				setManualControlsLocked(false)
				setStatusText("Status: Stopped by user")
			end
		end
	)

	local autoShootBtn, autoShootKnob, setAutoShootToggleVisual = createSwitch(
		farmingPage,
		70,
		"Auto shoot murderer(when full bag)",
		"Pause farm → Shoot Murderer",
		autoShootFullBagEnabled,
		function(v)
			autoShootFullBagEnabled = v
			setStatusText(if v then "Status: Auto Shoot (Full Bag) ON" else "Status: Auto Shoot (Full Bag) OFF")
		end
	)

	local killAllBtn, killAllKnob, setKillAllToggleVisual = createSwitch(
		farmingPage,
		132,
		"Kill All (when full bag)",
		"Pause farm → Knife sweep",
		killAllWhenFullBagEnabled,
		function(v)
			killAllWhenFullBagEnabled = v
			setStatusText(if v then "Status: Kill All (Full Bag) ON" else "Status: Kill All (Full Bag) OFF")
		end
	)

	local trackerCard = Instance.new("Frame")
	trackerCard.Size = UDim2.new(1, -20, 0, 62)
	trackerCard.Position = UDim2.fromOffset(10, 196)
	trackerCard.BackgroundColor3 = Color3.fromRGB(18, 36, 46)
	trackerCard.BackgroundTransparency = 0.12
	trackerCard.BorderSizePixel = 0
	trackerCard.ZIndex = 3
	trackerCard.Parent = farmingPage
	Instance.new("UICorner", trackerCard).CornerRadius = UDim.new(0, 12)

	local timerBadge = Instance.new("TextLabel")
	timerBadge.Size = UDim2.new(0.45, -12, 0, 20)
	timerBadge.Position = UDim2.fromOffset(12, 6)
	timerBadge.BackgroundTransparency = 1
	timerBadge.Text = "⏱ 00:00"
	timerBadge.TextColor3 = Color3.fromRGB(255, 232, 168)
	timerBadge.Font = Enum.Font.GothamBold
	timerBadge.TextSize = 12
	timerBadge.TextXAlignment = Enum.TextXAlignment.Left
	timerBadge.ZIndex = 4
	timerBadge.Parent = trackerCard

	local rateBadge = Instance.new("TextLabel")
	rateBadge.Size = UDim2.new(0.55, -12, 0, 20)
	rateBadge.Position = UDim2.new(0.45, 0, 0, 6)
	rateBadge.BackgroundTransparency = 1
	rateBadge.Text = "0/min"
	rateBadge.TextColor3 = Color3.fromRGB(132, 240, 188)
	rateBadge.Font = Enum.Font.GothamBold
	rateBadge.TextSize = 11
	rateBadge.TextXAlignment = Enum.TextXAlignment.Right
	rateBadge.ZIndex = 4
	rateBadge.Parent = trackerCard

	local balanceLabel = Instance.new("TextLabel")
	balanceLabel.Size = UDim2.new(0.52, -12, 0, 20)
	balanceLabel.Position = UDim2.fromOffset(12, 28)
	balanceLabel.BackgroundTransparency = 1
	balanceLabel.Text = "🍬 Balance: 0"
	balanceLabel.TextColor3 = Color3.fromRGB(248, 252, 255)
	balanceLabel.Font = Enum.Font.GothamBold
	balanceLabel.TextSize = 12
	balanceLabel.TextXAlignment = Enum.TextXAlignment.Left
	balanceLabel.ZIndex = 4
	balanceLabel.Parent = trackerCard

	local bagLabel = Instance.new("TextLabel")
	bagLabel.Size = UDim2.new(0.48, -12, 0, 20)
	bagLabel.Position = UDim2.new(0.52, 0, 0, 28)
	bagLabel.BackgroundTransparency = 1
	bagLabel.Text = "🎒 Bag: 0/0"
	bagLabel.TextColor3 = Color3.fromRGB(182, 226, 255)
	bagLabel.Font = Enum.Font.GothamBold
	bagLabel.TextSize = 12
	bagLabel.TextXAlignment = Enum.TextXAlignment.Right
	bagLabel.ZIndex = 4
	bagLabel.Parent = trackerCard

	local statusLabel = Instance.new("TextLabel")
	statusLabel.Size = UDim2.new(1, -20, 0, 32)
	statusLabel.Position = UDim2.fromOffset(10, 268)
	statusLabel.BackgroundColor3 = Color3.fromRGB(10, 20, 28)
	statusLabel.BackgroundTransparency = 0.2
	statusLabel.Text = "Status: Idle"
	statusLabel.TextColor3 = Color3.fromRGB(224, 242, 252)
	statusLabel.Font = Enum.Font.GothamMedium
	statusLabel.TextSize = 11
	statusLabel.ZIndex = 3
	statusLabel.Parent = farmingPage
	Instance.new("UICorner", statusLabel).CornerRadius = UDim.new(0, 10)

	local speedLabel = Instance.new("TextLabel")
	speedLabel.Size = UDim2.new(1, -20, 0, 18)
	speedLabel.Position = UDim2.fromOffset(10, 306)
	speedLabel.BackgroundTransparency = 1
	speedLabel.Text = ("Toggle UI: %s  |  Anchor Scan: %.1fs"):format(CONFIG.ToggleKey.Name, CONFIG.FountainScanDelay)
	speedLabel.TextColor3 = Color3.fromRGB(168, 200, 214)
	speedLabel.Font = Enum.Font.Gotham
	speedLabel.TextSize = 10
	speedLabel.ZIndex = 3
	speedLabel.Parent = farmingPage

	local collapsed = false
	trackConn(collapseBtn.MouseButton1Click:Connect(function()
		collapsed = not collapsed
		bodyContainer.Visible = not collapsed
		collapseBtn.Text = if collapsed then "+" else "−"
		TweenService:Create(main, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = UDim2.fromOffset(baseW, if collapsed then collapsedH else baseH),
		}):Play()
	end))

	trackConn(closeBtn.MouseButton1Click:Connect(function()
		main.Visible = false
	end))

	trackConn(UserInputService.InputBegan:Connect(function(input, gp)
		if not gp and input.KeyCode == CONFIG.ToggleKey then
			main.Visible = not main.Visible
		end
	end))

	local trackerAccum = 0
	trackConn(RunService.RenderStepped:Connect(function(dt)
		if farmingEnabled and not fullBagActionActive then
			farmElapsedSec += dt
		end
		if not main.Visible or collapsed then
			return
		end
		trackerAccum += dt
		if trackerAccum >= 0.25 then
			trackerAccum = 0
			timerBadge.Text = "⏱ " .. formatTimer(farmElapsedSec)
			local rate = if farmElapsedSec > 1 then math.floor((sessionCollected / farmElapsedSec) * 60 + 0.5) else 0
			rateBadge.Text = ("%d/min"):format(rate)
			balanceLabel.Text = ("🍬 Balance: %s"):format(formatComma(getCandyBalance()))
			bagLabel.Text = if bagMaxCoins > 0 then ("🎒 Bag: %d/%d"):format(bagCurrentCoins, bagMaxCoins) else ("🎒 Bag: %d"):format(bagCurrentCoins)
		end
	end))

	return {
		screenGui = screenGui,
		main = main,
		toggleBtn = toggleBtn,
		knob = knob,
		setFarmToggleVisual = setFarmToggleVisual,
		autoShootBtn = autoShootBtn,
		autoShootKnob = autoShootKnob,
		setAutoShootToggleVisual = setAutoShootToggleVisual,
		killAllBtn = killAllBtn,
		killAllKnob = killAllKnob,
		setKillAllToggleVisual = setKillAllToggleVisual,
		statusLabel = statusLabel,
	}
end

local ui = createChristmasGui()

setStatusText = function(text: string)
	if ui and ui.statusLabel then
		ui.statusLabel.Text = text
	end
end

-- ==================== Remotes ====================
local function resetForNewMap()
	table.clear(roundRolesCache)
	table.clear(collectedCoinIds)
	bagFullByRemote = false
	bagCurrentCoins = 0
	bagMaxCoins = 0
	roundActive = false
	hasReceivedRoleData = false
	fountainAnchorCFrame = nil
end

local function ingestRolesTable(data: any, replaceAll: boolean, markRoundActive: boolean?)
	if type(data) ~= "table" then
		return
	end
	if replaceAll then
		table.clear(roundRolesCache)
	end
	for playerName, info in pairs(data) do
		if type(info) == "table" and info.Role then
			roundRolesCache[tostring(playerName)] = {
				Role = tostring(info.Role),
				Dead = info.Dead == true,
			}
			hasReceivedRoleData = true
		end
	end
	if markRoundActive ~= nil then
		roundActive = markRoundActive
	elseif next(roundRolesCache) ~= nil then
		roundActive = true
	end
end

do
	local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes")
	local gameplayFolder = remotesFolder and remotesFolder:FindFirstChild("Gameplay")
	if gameplayFolder then
		local loadingMapEvent = gameplayFolder:FindFirstChild("LoadingMap")
		if loadingMapEvent and loadingMapEvent:IsA("RemoteEvent") then
			trackConn(loadingMapEvent.OnClientEvent:Connect(resetForNewMap))
		end
		local fadeEvent = gameplayFolder:FindFirstChild("Fade")
		if fadeEvent and fadeEvent:IsA("RemoteEvent") then
			trackConn(fadeEvent.OnClientEvent:Connect(function(data)
				ingestRolesTable(data, true, true)
			end))
		end
		local playerDataChangedEvent = gameplayFolder:FindFirstChild("PlayerDataChanged")
		if playerDataChangedEvent and playerDataChangedEvent:IsA("RemoteEvent") then
			trackConn(playerDataChangedEvent.OnClientEvent:Connect(function(data)
				ingestRolesTable(data, false, nil)
			end))
		end
		local roundStartEvent = gameplayFolder:FindFirstChild("RoundStart")
		if roundStartEvent and roundStartEvent:IsA("RemoteEvent") then
			trackConn(roundStartEvent.OnClientEvent:Connect(function(_, data)
				ingestRolesTable(data, true, true)
			end))
		end
		local roundEndEvent = gameplayFolder:FindFirstChild("RoundEnd")
		if roundEndEvent and roundEndEvent:IsA("RemoteEvent") then
			trackConn(roundEndEvent.OnClientEvent:Connect(function()
				roundActive = false
			end))
		end
		local coinsStartedEvent = gameplayFolder:FindFirstChild("CoinsStarted")
		if coinsStartedEvent and coinsStartedEvent:IsA("RemoteEvent") then
			trackConn(coinsStartedEvent.OnClientEvent:Connect(function(bagMap: any)
				table.clear(collectedCoinIds)
				bagFullByRemote = false
				bagCurrentCoins = 0
				bagMaxCoins = 0
				activeBagId = nil
				activeCurrencyId = nil
				if type(bagMap) == "table" then
					for bagName, info in pairs(bagMap) do
						if type(info) == "table" then
							activeBagId = tostring(bagName)
							if type(info.CurrencyID) == "string" then
								activeCurrencyId = info.CurrencyID
							end
							if type(info.MaxCoins) == "number" then
								bagMaxCoins = info.MaxCoins
							end
							break
						end
					end
				end
			end))
		end
		local coinCollectedEvent = gameplayFolder:FindFirstChild("CoinCollected")
		if coinCollectedEvent and coinCollectedEvent:IsA("RemoteEvent") then
			trackConn(coinCollectedEvent.OnClientEvent:Connect(function(bagOrCoinId, currentCoins, maxCoins)
				if type(bagOrCoinId) == "string" then
					activeBagId = bagOrCoinId
				end
				if type(currentCoins) == "number" then
					local delta = currentCoins - bagCurrentCoins
					if delta > 0 then
						sessionCollected += delta
					end
					bagCurrentCoins = currentCoins
				end
				if type(maxCoins) == "number" then
					bagMaxCoins = maxCoins
					if maxCoins > 0 and bagCurrentCoins >= maxCoins then
						bagFullByRemote = true
						if type(bagOrCoinId) == "string" then
							collectedCoinIds[bagOrCoinId] = true
						end
					end
				end
			end))
		end
	end
end

-- ==================== Coins & Movement Helpers ====================
local cachedCoinContainers: { Instance } = {}
local lastContainerScan = 0

local function refreshCoinContainers()
	table.clear(cachedCoinContainers)
	for _, mapObj in ipairs(workspace:GetChildren()) do
		local container = mapObj:FindFirstChild("CoinContainer")
		if container then
			table.insert(cachedCoinContainers, container)
		end
	end
	lastContainerScan = os.clock()
end
refreshCoinContainers()

local function isValidCoinVisual(part: Instance?): boolean
	if not part or not part:IsA("BasePart") or not part.Parent or not part:IsDescendantOf(workspace) then
		return false
	end
	if part:GetAttribute("Delete") == true or part:GetAttribute("Collected") == true or part.Transparency >= 0.99 then
		return false
	end
	local coinId = part:GetAttribute("CoinID")
	return not (coinId ~= nil and collectedCoinIds[tostring(coinId)])
end

local function pickNextTarget(rootPos: Vector3): BasePart?
	if os.clock() - lastContainerScan >= CONFIG.CoinScanInterval then
		refreshCoinContainers()
	end
	local seen: { [BasePart]: boolean } = {}
	local bestCluster: BasePart? = nil
	local bestClusterDist = math.huge
	local bestAny: BasePart? = nil
	local bestAnyDist = math.huge

	local function check(inst: Instance?)
		if not isValidCoinVisual(inst) then
			return
		end
		local p = inst :: BasePart
		if seen[p] then
			return
		end
		seen[p] = true
		local d = (p.Position - rootPos).Magnitude
		if d < bestAnyDist then
			bestAnyDist = d
			bestAny = p
		end
		if d <= CONFIG.ClusterRadius and d < bestClusterDist then
			bestClusterDist = d
			bestCluster = p
		end
	end

	for _, tagged in ipairs(CollectionService:GetTagged("CoinVisual")) do
		check(tagged)
	end
	for _, container in ipairs(cachedCoinContainers) do
		if container.Parent then
			for _, cs in ipairs(container:GetChildren()) do
				if cs.Name == "Coin_Server" then
					check(cs:FindFirstChild("CoinVisual"))
				end
			end
		end
	end
	return bestCluster or bestAny
end

getFeetOffset = function(character: Model, root: BasePart): number
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local leftFoot = character:FindFirstChild("LeftFoot")
	local rightFoot = character:FindFirstChild("RightFoot")
	if leftFoot and leftFoot:IsA("BasePart") and rightFoot and rightFoot:IsA("BasePart") then
		local avgFootY = (leftFoot.Position.Y + rightFoot.Position.Y) * 0.5
		local footHalfHeight = (leftFoot.Size.Y + rightFoot.Size.Y) * 0.25
		return (root.Position.Y - avgFootY) + footHalfHeight
	end
	if humanoid and humanoid.HipHeight > 0 then
		return humanoid.HipHeight + (root.Size.Y * 0.5)
	end
	return 2.8
end

restoreAutoFarmNoClip = function()
	for part, prevCollide in pairs(autoFarmNoClipSaved) do
		if part and part.Parent then
			pcall(function()
				part.CanCollide = prevCollide
			end)
		end
		autoFarmNoClipSaved[part] = nil
	end
end

local function isFloorPart(part: BasePart, feetY: number): boolean
	if part.Name == "Block" and part.Material == Enum.Material.Ice then
		return true
	end
	local topY = part.Position.Y + part.Size.Y * 0.5
	local isHorizontalSlab = math.max(part.Size.X, part.Size.Z) >= 6 and part.Size.Y <= 4.5
	return (isHorizontalSlab and topY <= feetY + 0.55) or (topY <= feetY - 0.15)
end

applyAutoFarmNoClip = function(char: Model, root: BasePart)
	if not CONFIG.AutoFarmNoClip then
		return
	end
	local rootPos = root.Position
	local feetY = rootPos.Y - getFeetOffset(char, root)
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = { char }
	for _, part in ipairs(workspace:GetPartBoundsInRadius(rootPos, CONFIG.AutoFarmNoClipRadius, op)) do
		if part:IsA("BasePart") and part.CanCollide and not isFloorPart(part, feetY) then
			if autoFarmNoClipSaved[part] == nil then
				autoFarmNoClipSaved[part] = part.CanCollide
			end
			part.CanCollide = false
		end
	end
end

setManualControlsLocked = function(locked: boolean)
	if not CONFIG.LockControlsDuringFarm then
		return
	end
	local char = player.Character
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	if locked then
		if not controlsLocked then
			controlsLocked = true
			if humanoid then
				savedHumanoidState.walkSpeed = humanoid.WalkSpeed
				savedHumanoidState.jumpPower = humanoid.JumpPower
				savedHumanoidState.jumpHeight = humanoid.JumpHeight
				savedHumanoidState.useJumpPower = humanoid.UseJumpPower
			end
			pcall(function()
				ContextActionService:BindActionAtPriority("WinterFarmBlockJump", function()
					return Enum.ContextActionResult.Sink
				end, false, Enum.ContextActionPriority.High.Value + 50, Enum.PlayerActions.CharacterJump)
				ContextActionService:BindActionAtPriority("WinterFarmBlockMove", function()
					return Enum.ContextActionResult.Sink
				end, false, Enum.ContextActionPriority.High.Value + 50, Enum.PlayerActions.CharacterForward, Enum.PlayerActions.CharacterBackward, Enum.PlayerActions.CharacterLeft, Enum.PlayerActions.CharacterRight)
			end)
		end
		if humanoid then
			humanoid.AutoRotate = false
			humanoid.WalkSpeed = 0
			humanoid.UseJumpPower = true
			humanoid.JumpPower = 0
			humanoid.JumpHeight = 0
			humanoid:Move(Vector3.zero, false)
			humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
		end
	else
		if controlsLocked then
			controlsLocked = false
			pcall(function()
				ContextActionService:UnbindAction("WinterFarmBlockJump")
				ContextActionService:UnbindAction("WinterFarmBlockMove")
			end)
		end
		if humanoid then
			humanoid.AutoRotate = true
			humanoid.WalkSpeed = if savedHumanoidState.walkSpeed > 0 then savedHumanoidState.walkSpeed else CONFIG.DefaultFarmSpeed
			humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
			humanoid.UseJumpPower = savedHumanoidState.useJumpPower
			if savedHumanoidState.useJumpPower then
				humanoid.JumpPower = if savedHumanoidState.jumpPower > 0 then savedHumanoidState.jumpPower else 50
			else
				humanoid.JumpHeight = if savedHumanoidState.jumpHeight > 0 then savedHumanoidState.jumpHeight else 7.2
			end
		end
	end
end

local function colorDistance(a: Color3, b: Color3): number
	local dr, dg, db = a.R - b.R, a.G - b.G, a.B - b.B
	return math.sqrt(dr * dr + dg * dg + db * db)
end

findFountainIceAnchor = function(origin: Vector3): CFrame?
	local bestPart: BasePart? = nil
	local bestScore = math.huge
	for _, obj in ipairs(workspace:GetDescendants()) do
		if obj:IsA("BasePart") and obj.Name == "Block" and obj.Material == Enum.Material.Ice then
			local transpDiff = math.abs(obj.Transparency - CONFIG.FountainTransparency)
			local colDiff = colorDistance(obj.Color, CONFIG.FountainColor)
			if transpDiff <= 0.12 and colDiff <= 0.25 then
				local score = (obj.Position - origin).Magnitude + colDiff * 20
				if score < bestScore then
					bestScore = score
					bestPart = obj
				end
			end
		end
	end
	if bestPart then
		return CFrame.new(bestPart.Position.X, bestPart.Position.Y + (bestPart.Size.Y * 0.5) + 3.0, bestPart.Position.Z)
	end
	return nil
end

local function teleportFeetToFrame(cf: CFrame, lookAtPos: Vector3?)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	if not (char and root and root:IsA("BasePart") and humanoid and humanoid.Health > 0) then
		return
	end
	local targetCf = cf
	if lookAtPos then
		local flatDir = Vector3.new(lookAtPos.X - cf.Position.X, 0, lookAtPos.Z - cf.Position.Z)
		if flatDir.Magnitude > 1e-4 then
			targetCf = CFrame.lookAt(cf.Position, cf.Position + flatDir.Unit)
		end
	end
	setManualControlsLocked(true)
	humanoid.AutoRotate = false
	humanoid.PlatformStand = false
	root.Anchored = false
	char:PivotTo(targetCf)
	if farmingEnabled and not fullBagActionActive then
		applyAutoFarmNoClip(char, root)
	end
	for _, desc in ipairs(char:GetDescendants()) do
		if desc:IsA("BasePart") then
			desc.AssemblyLinearVelocity = Vector3.zero
			desc.AssemblyAngularVelocity = Vector3.zero
		end
	end
end

local function pullIntoCoinVisual(character: Model, root: BasePart, coinPart: BasePart)
	if not (coinPart and coinPart.Parent) then
		return
	end
	applyAutoFarmNoClip(character, root)
	local feetOffset = getFeetOffset(character, root)
	local targetCenter = Vector3.new(coinPart.Position.X, coinPart.Position.Y + (feetOffset * 0.45), coinPart.Position.Z)
	local snapDir = targetCenter - root.Position
	local snapUnit = if snapDir.Magnitude > 1e-4 then snapDir.Unit else Vector3.new(0, 0, -1)
	if snapDir.Magnitude > CONFIG.CoinPullSnapDistance then
		character:PivotTo(CFrame.lookAt(root.Position + snapUnit * (snapDir.Magnitude - 0.6), coinPart.Position))
	end
	local elapsed = 0
	while farmingEnabled and not fullBagActionActive and coinPart.Parent and elapsed < CONFIG.CoinPullDuration do
		local curPos = coinPart.Position
		local toCoin = curPos - root.Position
		local dir = if toCoin.Magnitude > 1e-4 then toCoin.Unit else snapUnit
		root.AssemblyLinearVelocity = dir * math.max(CONFIG.CoinPullSpeed, toCoin.Magnitude * 24)
		elapsed += task.wait(0.016)
	end
end

runFountainTeleportLoop = function()
	while farmingEnabled do
		if fullBagActionActive then
			task.wait(0.15)
			continue
		end

		local roundOk, roundReason = canFarmThisRound()
		if not roundOk then
			restoreAutoFarmNoClip()
			setManualControlsLocked(false)
			setStatusText(roundReason)
			task.wait(0.5)
			continue
		end

		if isBagFull() then
			restoreAutoFarmNoClip()
			setManualControlsLocked(false)
			setStatusText("Status: Bag FULL — waiting triggers 🎒")
			task.wait(0.35)
			continue
		end

		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local humanoid = char and char:FindFirstChildOfClass("Humanoid")
		if not (char and root and root:IsA("BasePart") and humanoid and humanoid.Health > 0) then
			task.wait(0.5)
			continue
		end

		if not fountainAnchorCFrame then
			fountainAnchorCFrame = findFountainIceAnchor(root.Position)
		end
		if not fountainAnchorCFrame then
			setStatusText("Status: Fountain Ice Block not found")
			task.wait(0.5)
			continue
		end
		local anchorCf = fountainAnchorCFrame :: CFrame

		local target = pickNextTarget(root.Position)
		if not target then
			teleportFeetToFrame(anchorCf, nil)
			setStatusText("Status: At Anchor — waiting CoinVisual...")
			task.wait(math.max(CONFIG.FountainScanDelay, 0.5))
			continue
		end

		local feetOffset = getFeetOffset(char, root)
		local topOfCoinY = target.Position.Y + (target.Size.Y * 0.5) - CONFIG.FootContactInset
		local flatDir = Vector3.new(target.Position.X - root.Position.X, 0, target.Position.Z - root.Position.Z)
		local dir = if flatDir.Magnitude > 1e-4 then flatDir.Unit else Vector3.new(0, 0, -1)
		local approachPos = target.Position - (dir * CONFIG.CoinApproachDistance)
		local approachCf = CFrame.lookAt(Vector3.new(approachPos.X, topOfCoinY + feetOffset, approachPos.Z), target.Position)

		setStatusText(("Status: TP Near → Snap Pull → Wait %.1fs"):format(CONFIG.TeleportDelay))
		teleportFeetToFrame(approachCf, target.Position)
		pullIntoCoinVisual(char, root, target)

		local waited = 0
		while farmingEnabled and not fullBagActionActive and not isBagFull() and waited < CONFIG.TeleportDelay do
			waited += task.wait(0.1)
		end
		if not fullBagActionActive then
			teleportFeetToFrame(anchorCf, nil)
		end
	end

	restoreAutoFarmNoClip()
	setManualControlsLocked(false)
end

-- ==================== Full Bag Orchestrator ====================
fullBagWatcherThread = task.spawn(function()
	while true do
		task.wait(CONFIG.FullBagPollInterval)
		if fullBagActionActive or not isBagFull() or not isAliveCharacter(player.Character) then
			continue
		end

		local wantKillAll = killAllWhenFullBagEnabled and hasKnifeInBackpackOrChar()
		local wantAutoShoot = autoShootFullBagEnabled and (findMurdererCharacter() ~= nil)
		if not wantKillAll and not wantAutoShoot then
			continue
		end

		fullBagActionActive = true
		restoreAutoFarmNoClip()
		setManualControlsLocked(false)

		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local originCf = fountainAnchorCFrame or (if root and root:IsA("BasePart") then root.CFrame else nil)

		local ok, err = pcall(function()
			if wantKillAll then
				setStatusText("Status: Full Bag → Kill All 🔪")
				runKillAllWhenFullBag(originCf)
			end
			if wantAutoShoot and isBagFull() and findMurdererCharacter() ~= nil then
				setStatusText("Status: Full Bag → Auto Shoot 🔫")
				runAutoShootWhenFullBag()
			end
		end)
		if not ok then
			warn("[FullBagAction]", err)
		end

		if CONFIG.ReturnToAnchorAfterFullBag and originCf and isAliveCharacter(player.Character) then
			local char = player.Character :: Model
			local r = char:FindFirstChild("HumanoidRootPart")
			if r and r:IsA("BasePart") then
				pcall(function()
					r.AssemblyLinearVelocity = Vector3.zero
					r.AssemblyAngularVelocity = Vector3.zero
					char:PivotTo(originCf)
				end)
			end
		end

		fullBagActionActive = false
	end
end)

trackConn(player.CharacterAdded:Connect(function()
	fountainAnchorCFrame = nil
	controlsLocked = false
	table.clear(autoFarmNoClipSaved)
end))

if CONFIG.AntiKickEnabled then
	stopAdvancedAntiKick = createAdvancedAntiKick(player, trackConn, function()
		return stateHolder.__WinterFountainFarmCleanup ~= nil
	end)
end

stateHolder.__WinterFountainFarmCleanup = function()
	farmingEnabled = false
	fullBagActionActive = false
	autoShootFullBagEnabled = false
	killAllWhenFullBagEnabled = false
	farmThread = nil
	if fullBagWatcherThread then
		pcall(task.cancel, fullBagWatcherThread)
		fullBagWatcherThread = nil
	end
	restoreAutoFarmNoClip()
	setManualControlsLocked(false)
	if stopAdvancedAntiKick then
		pcall(stopAdvancedAntiKick)
		stopAdvancedAntiKick = nil
	end
	if ui then
		pcall(function()
			ui.setFarmToggleVisual(false)
			ui.setAutoShootToggleVisual(false)
			ui.setKillAllToggleVisual(false)
		end)
	end
	for _, conn in ipairs(connections) do
		conn:Disconnect()
	end
	table.clear(connections)
	if ui and ui.screenGui then
		ui.screenGui:Destroy()
	end
end
