-- MM2 Red Fly Hub (Full: Shoot Murderer + Auto Grab + Mesh Swap/Tune + Local Arm/Grip Pose + Fly/Move/TP)
-- Скрыть/показать меню на ПК: RightShift | Выстрелить в мардера на ПК: F

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")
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
	local oldHub = PARENT:FindFirstChild("MM2RedFlyHub")
	if oldHub then oldHub:Destroy() end
end

local CFG = {
	EquipSoundId = "rbxassetid://169799883",
	EquipSoundVolume = 0.7,
	EquipSoundCooldown = 0.25,
	TargetMeshId = "rbxassetid://15788248598",
	TargetTextureId = "rbxassetid://15374605641",

	DefaultArmPos = Vector3.new(0, 0, 0),
	DefaultArmRot = Vector3.new(0, 0, 0),
	DefaultGripPos = Vector3.new(0, 0.28, -3.0),
	DefaultGripRot = Vector3.new(0, -90, 0),

	DefaultHandMeshPos = Vector3.new(0.000, 1.350, -3.000),
	DefaultHandMeshRot = Vector3.new(0, 330, 0),
	DefaultHandMeshScale = Vector3.new(1, 1, 1),
	DefaultDisplayPos = Vector3.new(0.000, -0.750, 0.000),
	DefaultDisplayRot = Vector3.new(1350, 1035, 272),

	GrabEnabledDefault = false,
	GrabScanInterval = 0.08,
	GrabCooldown = 0.35,
	GrabMaxAttempts = 3,
	GrabReturnDelay = 0.012,

	ShotCooldown = 0.65,
	EquipSettleTime = 0.22,
	MaxReloadWaitTime = 2.5,
	PollInterval = 0.06,
	TapDebounce = 0.14,

	MaxLeadTime = 0.30,
	MinLeadTime = 0.02,
	BulletSpeed = 1200,
	MaxShotDistance = 350,
	JumpUpLimit = 4.5,
	FallDownLimit = 5.5,
	GravityInfluence = 1.0,
	JumpVelocityBoost = 1.18,
	AirMoveBlend = 0.92,
	FallShiftBlend = 0.88,
	MoveVelocityBlend = 0.85,
	InstantJumpLookahead = 0.12,
}

local State = {
	Fly = false,
	FlySpeed = 65,
	Noclip = false,
	WalkSpeed = 16,
	JumpPower = 50,
	MeshSwap = true,
	AutoGrab = CFG.GrabEnabledDefault,
	ArmPoseEnabled = true,

	ArmPos = CFG.DefaultArmPos,
	ArmRot = CFG.DefaultArmRot,
	GripPos = CFG.DefaultGripPos,
	GripRot = CFG.DefaultGripRot,

	HandMeshPos = CFG.DefaultHandMeshPos,
	HandMeshRot = CFG.DefaultHandMeshRot,
	HandMeshScale = CFG.DefaultHandMeshScale,
	DisplayPos = CFG.DefaultDisplayPos,
	DisplayRot = CFG.DefaultDisplayRot,
}

local meshDirtyFlag = true
local armPoseDirty = true
local Connections = {}
local function addConn(conn)
	table.insert(Connections, conn)
	return conn
end

local function normDeg(deg)
	local r = deg % 360
	if r < 0 then r += 360 end
	return math.round(r * 100) / 100
end

local function normRot(v)
	return Vector3.new(normDeg(v.X), normDeg(v.Y), normDeg(v.Z))
end

local function normScale(v)
	return Vector3.new(
		math.clamp(math.round(v.X * 1000) / 1000, 0.05, 20),
		math.clamp(math.round(v.Y * 1000) / 1000, 0.05, 20),
		math.clamp(math.round(v.Z * 1000) / 1000, 0.05, 20)
	)
end

local function copyTextSafe(text)
	for _, fnName in ipairs({ "setclipboard", "toclipboard", "set_clipboard" }) do
		local fn = (getgenv and getgenv()[fnName]) or _G[fnName]
		if type(fn) == "function" and pcall(fn, text) then
			print("[MM2Hub] " .. text .. " (в буфере)")
			return true
		end
	end
	print("[MM2Hub] " .. text .. " (в консоли)")
	return false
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
local function isGunEquipped()
	local c = getChar()
	if not c then return false end
	for _, ch in ipairs(c:GetChildren()) do
		if ch:IsA("Tool") and ch.Name == "Gun" then return true end
	end
	return false
end

local applyLocalArmPose = function() end
local refreshEquippedHandGunMesh = function() end
local shootMurderer = function() end
local stopActiveEquipSound = function() end
local setFly = function(_) end
local applyNoclip = function(_) end
local applyStats = function() end
local teleportToPlayer = function(_) end

-- ===================== БЛОК 1: ДВИЖЕНИЕ, FLY, NOCLIP, TP =====================
do
	local flyVel, flyGyro, noclipAcc = nil, nil, 0

	applyStats = function()
		local hum = getHum()
		if not hum then return end
		hum.WalkSpeed = State.WalkSpeed
		hum.UseJumpPower = true
		hum.JumpPower = State.JumpPower
	end

	applyNoclip = function(enabled)
		local c = getChar()
		if c then
			for _, name in ipairs({ "HumanoidRootPart", "Head", "Torso", "UpperTorso", "LowerTorso" }) do
				local part = c:FindFirstChild(name)
				if part and part:IsA("BasePart") then part.CanCollide = not enabled end
			end
		end
		local hum = getHum()
		if hum and hum.SeatPart and hum.SeatPart:IsA("BasePart") then
			hum.SeatPart.CanCollide = not enabled
		end
	end

	setFly = function(enabled)
		State.Fly = enabled
		local root, hum = getRoot(), getHum()
		if enabled then
			if not root or not hum then State.Fly = false; return end
			hum.PlatformStand = true
			flyVel = Instance.new("BodyVelocity")
			flyVel.MaxForce = Vector3.new(1e5, 1e5, 1e5)
			flyVel.Velocity = Vector3.zero
			flyVel.Parent = root

			flyGyro = Instance.new("BodyGyro")
			flyGyro.MaxTorque = Vector3.new(1e5, 1e5, 1e5)
			flyGyro.P = 8000
			flyGyro.CFrame = root.CFrame
			flyGyro.Parent = root
		else
			if hum then hum.PlatformStand = false end
			if flyVel then flyVel:Destroy(); flyVel = nil end
			if flyGyro then flyGyro:Destroy(); flyGyro = nil end
		end
	end

	local function calcFlyVel(cam, hum)
		local vel = Vector3.zero
		local look, right = cam.CFrame.LookVector, cam.CFrame.RightVector
		if UserInputService:IsKeyDown(Enum.KeyCode.W) then vel += look end
		if UserInputService:IsKeyDown(Enum.KeyCode.S) then vel -= look end
		if UserInputService:IsKeyDown(Enum.KeyCode.D) then vel += right end
		if UserInputService:IsKeyDown(Enum.KeyCode.A) then vel -= right end
		if UserInputService:IsKeyDown(Enum.KeyCode.Space) then vel += Vector3.yAxis end
		if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then vel -= Vector3.yAxis end
		if hum and hum.MoveDirection.Magnitude > 0.05 then
			local md = hum.MoveDirection
			local flatLook = Vector3.new(look.X, 0, look.Z)
			if flatLook.Magnitude > 0.01 then
				flatLook = flatLook.Unit
				local flatRight = Vector3.new(right.X, 0, right.Z).Unit
				vel += (look * flatLook:Dot(md)) + (flatRight * flatRight:Dot(md))
			else
				vel += md
			end
		end
		if UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonA) then vel += Vector3.yAxis end
		if UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonB) then vel -= Vector3.yAxis end
		return vel.Magnitude > 0 and (vel.Unit * State.FlySpeed) or Vector3.zero
	end

	teleportToPlayer = function(plr)
		if not plr or plr == LocalPlayer or not plr.Character then return end
		local tRoot = plr.Character:FindFirstChild("HumanoidRootPart")
		local myChar, myRoot = getChar(), getRoot()
		if tRoot and myRoot then
			myRoot.AssemblyLinearVelocity = Vector3.zero
			local dest = tRoot.CFrame * CFrame.new(0, 0, -3.5)
			if myChar and myChar.PrimaryPart then myChar:PivotTo(dest) else myRoot.CFrame = dest end
		end
	end

	addConn(LocalPlayer.CharacterAdded:Connect(function()
		task.wait(0.25)
		applyStats()
	end))

	addConn(RunService.Stepped:Connect(function(_, dt)
		if not State.Noclip then return end
		noclipAcc += dt
		if noclipAcc >= 0.08 then noclipAcc = 0; applyNoclip(true) end
	end))

	addConn(RunService.RenderStepped:Connect(function()
		if not State.Fly or not flyVel or not flyGyro then return end
		local root, hum, cam = getRoot(), getHum(), workspace.CurrentCamera
		if not root or not cam then return end
		flyVel.Velocity = calcFlyVel(cam, hum)
		flyGyro.CFrame = CFrame.lookAt(root.Position, root.Position + cam.CFrame.LookVector)
	end))
end

-- ===================== БЛОК 2: ЛОКАЛЬНЫЕ РУКИ И ХВАТ ПРИ ЭКИПИРОВКЕ GUN =====================
do
	local baseMotorC0 = setmetatable({}, { __mode = "k" })
	local armJointNames = {
		RightShoulder = true,
		LeftShoulder = true,
		["Right Shoulder"] = true,
		["Left Shoulder"] = true,
	}

	local function getArmOffsetCF()
		return CFrame.new(State.ArmPos) * CFrame.Angles(
			math.rad(State.ArmRot.X), math.rad(State.ArmRot.Y), math.rad(State.ArmRot.Z)
		)
	end

	local function getGripCF()
		return CFrame.new(State.GripPos) * CFrame.Angles(
			math.rad(State.GripRot.X), math.rad(State.GripRot.Y), math.rad(State.GripRot.Z)
		)
	end

	applyLocalArmPose = function()
		local char = getChar()
		if not char then armPoseDirty = false; return end
		local equipped = isGunEquipped()
		local active = State.ArmPoseEnabled and equipped
		local deltaCF = active and getArmOffsetCF() or CFrame.identity

		for _, desc in ipairs(char:GetDescendants()) do
			if desc:IsA("Motor6D") and armJointNames[desc.Name] then
				if not baseMotorC0[desc] then baseMotorC0[desc] = desc.C0 end
				pcall(function() desc.C0 = baseMotorC0[desc] * deltaCF end)
			end
		end

		if active then
			local gripCF = getGripCF()
			for _, child in ipairs(char:GetChildren()) do
				if child:IsA("Tool") and child.Name == "Gun" then
					pcall(function() child.Grip = gripCF end)
				end
			end
		end
		armPoseDirty = false
	end

	addConn(RunService.RenderStepped:Connect(function()
		if armPoseDirty or isGunEquipped() then applyLocalArmPose() end
	end))
end

-- ===================== БЛОК 3: ПОДМЕНА МЕША И ЗВУКА =====================
do
	local meshPartBaseSizes = setmetatable({}, { __mode = "k" })
	local playedEquipSound = setmetatable({}, { __mode = "k" })
	local activeEquipSound, lastEquipSoundTick = nil, 0
	local charConns = {}

	local function clearCharConns()
		for _, c in ipairs(charConns) do c:Disconnect() end
		table.clear(charConns)
	end

	stopActiveEquipSound = function()
		if activeEquipSound then
			pcall(function() activeEquipSound:Stop(); activeEquipSound:Destroy() end)
			activeEquipSound = nil
		end
	end

	local function playEquipSound(tool)
		if not tool or not tool:IsA("Tool") or playedEquipSound[tool] then return end
		local now = os.clock()
		if (now - lastEquipSoundTick) < CFG.EquipSoundCooldown then return end
		lastEquipSoundTick = now
		playedEquipSound[tool] = true

		local ancConn
		ancConn = tool.AncestryChanged:Connect(function(_, parent)
			if parent ~= getChar() then
				playedEquipSound[tool] = nil
				if ancConn then ancConn:Disconnect(); ancConn = nil end
			end
		end)

		stopActiveEquipSound()
		local s = Instance.new("Sound")
		s.Name = "GunEquipSound"; s.SoundId = CFG.EquipSoundId; s.Volume = CFG.EquipSoundVolume; s.Parent = SoundService
		activeEquipSound = s
		s.Ended:Connect(function()
			if activeEquipSound == s then activeEquipSound = nil end
			pcall(function() s:Destroy() end)
		end)
		pcall(function() s:Play() end)
		task.delay(4, function()
			if s and s.Parent then
				if activeEquipSound == s then activeEquipSound = nil end
				pcall(function() s:Stop(); s:Destroy() end)
			end
		end)
	end

	local function isOtherPlrObj(obj)
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr ~= LocalPlayer then
				if plr.Character and obj:IsDescendantOf(plr.Character) then return true end
				local bp = plr:FindFirstChild("Backpack")
				if bp and obj:IsDescendantOf(bp) then return true end
			end
		end
		return false
	end

	local function isInChar(inst, char)
		if not inst or not char then return false end
		if inst:IsA("Attachment") then return inst.Parent ~= nil and inst.Parent:IsDescendantOf(char) end
		if inst:IsA("BasePart") then return inst:IsDescendantOf(char) end
		return false
	end

	local function isWeldLinked(disp, char)
		if not disp or not char then return false end
		for _, desc in ipairs(disp:GetDescendants()) do
			if desc:IsA("RigidConstraint") then
				local a0, a1 = desc.Attachment0, desc.Attachment1
				if (isInChar(a0, char) and a1 and a1:IsDescendantOf(disp)) or (isInChar(a1, char) and a0 and a0:IsDescendantOf(disp)) then return true end
			elseif desc:IsA("Weld") or desc:IsA("WeldConstraint") or desc:IsA("Motor6D") then
				local p0, p1 = desc.Part0, desc.Part1
				if (isInChar(p0, char) and p1 and p1:IsDescendantOf(disp)) or (isInChar(p1, char) and p0 and p0:IsDescendantOf(disp)) then return true end
			end
		end
		local root = disp.Parent
		if root and root ~= workspace then
			for _, desc in ipairs(root:GetDescendants()) do
				if desc:IsA("RigidConstraint") then
					local a0, a1 = desc.Attachment0, desc.Attachment1
					if ((a0 and a0:IsDescendantOf(disp)) or (a1 and a1:IsDescendantOf(disp))) and (isInChar(a0, char) or isInChar(a1, char)) then return true end
				elseif desc:IsA("Weld") or desc:IsA("WeldConstraint") or desc:IsA("Motor6D") then
					local p0, p1 = desc.Part0, desc.Part1
					if ((p0 and p0:IsDescendantOf(disp)) or (p1 and p1:IsDescendantOf(disp))) and (isInChar(p0, char) or isInChar(p1, char)) then return true end
				end
			end
		end
		return false
	end

	local function isMyGunDisplay(obj)
		if not obj or not obj.Parent or obj.Name ~= "GunDisplay" or isOtherPlrObj(obj) then return false end
		local char = getChar()
		if not char or not char.Parent or not isWeldLinked(obj, char) then return false end
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr ~= LocalPlayer and plr.Character and isWeldLinked(obj, plr.Character) then return false end
		end
		return true
	end

	local function applyScale(mp, sv)
		if not mp or not mp:IsA("MeshPart") then return end
		if not meshPartBaseSizes[mp] then meshPartBaseSizes[mp] = mp.Size end
		local bs = meshPartBaseSizes[mp]
		mp.Size = Vector3.new(math.max(0.01, bs.X * sv.X), math.max(0.01, bs.Y * sv.Y), math.max(0.01, bs.Z * sv.Z))
	end

	local function applyJointOffset(part, cf)
		if not part or not part:IsA("BasePart") then return end
		for _, ch in ipairs(part:GetChildren()) do
			if ch:IsA("Weld") or ch:IsA("Motor6D") then
				if ch.Part1 == part then ch.C1 = cf:Inverse() elseif ch.Part0 == part then ch.C0 = cf end
			elseif ch:IsA("WeldConstraint") and ch.Part0 and ch.Part0:IsA("BasePart") then
				part.CFrame = ch.Part0.CFrame * cf
			end
		end
	end

	local function applyHandMesh(obj)
		if not State.MeshSwap then return end
		local handCF = CFrame.new(State.HandMeshPos) * CFrame.Angles(math.rad(State.HandMeshRot.X), math.rad(State.HandMeshRot.Y), math.rad(State.HandMeshRot.Z))
		pcall(function()
			if obj:IsA("SpecialMesh") then
				obj.MeshId = CFG.TargetMeshId; obj.TextureId = CFG.TargetTextureId
				obj.Offset = State.HandMeshPos; obj.Scale = State.HandMeshScale
				applyJointOffset(obj.Parent, handCF)
			elseif obj:IsA("MeshPart") then
				obj.MeshId = CFG.TargetMeshId; obj.TextureId = CFG.TargetTextureId
				applyScale(obj, State.HandMeshScale); applyJointOffset(obj, handCF)
			end
		end)
	end

	local function applyDisplay(disp)
		if not State.MeshSwap or not disp or not isMyGunDisplay(disp) then return end
		local fixedCF = CFrame.new(State.DisplayPos) * CFrame.Angles(math.rad(State.DisplayRot.X), math.rad(State.DisplayRot.Y), math.rad(State.DisplayRot.Z))
		local mainPart = disp:IsA("BasePart") and disp or (disp:IsA("Model") and (disp.PrimaryPart or disp:FindFirstChildWhichIsA("BasePart", true))) or disp:FindFirstChildWhichIsA("BasePart", true)
		pcall(function()
			for _, desc in ipairs(disp:GetDescendants()) do
				if desc:IsA("SpecialMesh") then
					desc.MeshId = CFG.TargetMeshId; desc.TextureId = CFG.TargetTextureId
					desc.Offset = State.DisplayPos; desc.Scale = State.HandMeshScale
				elseif desc:IsA("MeshPart") then
					desc.MeshId = CFG.TargetMeshId; desc.TextureId = CFG.TargetTextureId
					applyScale(desc, State.HandMeshScale)
				elseif desc:IsA("Attachment") and mainPart and desc.Parent == mainPart then
					desc.CFrame = fixedCF
				elseif desc:IsA("Weld") or desc:IsA("Motor6D") then
					if desc.Part1 == mainPart then desc.C1 = fixedCF:Inverse() elseif desc.Part0 == mainPart then desc.C0 = fixedCF end
				end
			end
		end)
	end

	local function refreshDisplays()
		if not State.MeshSwap then return end
		for _, cont in ipairs({ getChar(), LocalPlayer:FindFirstChild("Backpack"), workspace:FindFirstChild("WeaponDisplays") }) do
			if cont then
				for _, obj in ipairs(cont:GetDescendants()) do
					if obj.Name == "GunDisplay" and isMyGunDisplay(obj) then applyDisplay(obj) end
				end
			end
		end
	end

	refreshEquippedHandGunMesh = function()
		if not State.MeshSwap then meshDirtyFlag = false; return end
		refreshDisplays()
		local c = getChar()
		if c then
			for _, ch in ipairs(c:GetChildren()) do
				if ch:IsA("Tool") and ch.Name == "Gun" then
					applyHandMesh(ch)
					for _, desc in ipairs(ch:GetDescendants()) do
						if desc:IsA("SpecialMesh") or desc:IsA("MeshPart") then applyHandMesh(desc) end
					end
				end
			end
		end
		meshDirtyFlag = false
	end

	local function hookChar(char)
		clearCharConns()
		if not char then return end
		armPoseDirty = true; task.defer(applyLocalArmPose)
		for _, ch in ipairs(char:GetChildren()) do
			if ch:IsA("Tool") and ch.Name == "Gun" then
				playEquipSound(ch); meshDirtyFlag = true; armPoseDirty = true; refreshEquippedHandGunMesh(); applyLocalArmPose()
			elseif ch.Name == "GunDisplay" and isMyGunDisplay(ch) then
				applyDisplay(ch)
			end
		end
		table.insert(charConns, char.ChildAdded:Connect(function(ch)
			if ch:IsA("Tool") and ch.Name == "Gun" then
				playEquipSound(ch); meshDirtyFlag = true; armPoseDirty = true; refreshEquippedHandGunMesh(); applyLocalArmPose()
			elseif ch.Name == "GunDisplay" and isMyGunDisplay(ch) then
				applyDisplay(ch)
			end
		end))
		table.insert(charConns, char.ChildRemoved:Connect(function(ch)
			if ch:IsA("Tool") and ch.Name == "Gun" then armPoseDirty = true; task.defer(applyLocalArmPose) end
		end))
	end

	if getChar() then hookChar(getChar()) end
	addConn(LocalPlayer.CharacterAdded:Connect(function(c) hookChar(c); meshDirtyFlag = true; armPoseDirty = true; task.defer(refreshDisplays) end))
	addConn(LocalPlayer.AncestryChanged:Connect(function(_, p) if not p then stopActiveEquipSound(); clearCharConns() end end))

	addConn(RunService.Heartbeat:Connect(function()
		if meshDirtyFlag and State.MeshSwap then refreshEquippedHandGunMesh() end
	end))
end

-- ===================== БЛОК 4: AUTO GRAB + SHOOT MURDERER =====================
do
	local roundData = {}
	local velHist = setmetatable({}, { __mode = "k" })
	local dropAttempts = setmetatable({}, { __mode = "k" })
	local grabbing, lastGrabT, lastShotT, lastTapT, busy = false, 0, 0, 0, false
	local cachedMurd, cachedMurdT = nil, 0
	local cachedParts, cachedPartsChar, cachedPartsT = {}, nil, 0

	local motion = {
		char = nil, lastPos = nil, lastVel = Vector3.zero, lastHorizDir = Vector3.zero,
		wasFalling = false, lastGroundedT = 0, lastJumpT = 0, lastJumpVy = 0,
	}

	local function isMurdRole(r)
		if type(r) ~= "string" then return false end
		local s = string.lower(r)
		return s == "murderer" or s == "murder" or s == "killer"
	end

	local function isDead(e)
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
		if type(e) ~= "table" or isDead(e) then return false end
		if type(e.Role) == "string" then
			local tr = string.match(string.lower(e.Role), "^%s*(.-)%s*$")
			return tr ~= nil and tr ~= "" and tr ~= "none" and tr ~= "spectator" and tr ~= "lobby"
		end
		return e.Role ~= nil and e.Role ~= false
	end

	local function upsertEntry(keyOrPlr, data)
		if type(data) ~= "table" then return end
		local plr, keyName = nil, nil
		if typeof(keyOrPlr) == "Instance" and keyOrPlr:IsA("Player") then plr = keyOrPlr; keyName = keyOrPlr.Name
		elseif type(keyOrPlr) == "number" then
			for _, p in ipairs(Players:GetPlayers()) do if p.UserId == keyOrPlr then plr = p; keyName = p.Name; break end end
		elseif type(keyOrPlr) == "string" then keyName = keyOrPlr; plr = Players:FindFirstChild(keyOrPlr) end
		if not plr and type(data.UserId) == "number" then
			for _, p in ipairs(Players:GetPlayers()) do if p.UserId == data.UserId then plr = p; break end end
		end
		if not plr and type(data.PlayerName) == "string" then plr = Players:FindFirstChild(data.PlayerName) end
		if plr then keyName = plr.Name end
		if not keyName or keyName == "" then return end
		local ex = roundData[keyName] or {}
		for k, v in pairs(data) do ex[k] = v end
		if plr then ex.Player = plr; ex.PlayerName = ex.PlayerName or plr.Name; ex.UserId = ex.UserId or plr.UserId end
		roundData[keyName] = ex
	end

	local function parsePayload(p)
		if type(p) ~= "table" then return end
		if p.Role ~= nil or p.role ~= nil or p.Dead ~= nil or p.PlayerName ~= nil or p.UserId ~= nil then
			local m = table.clone(p); if m.Role == nil then m.Role = m.role end
			upsertEntry(m.PlayerName or m.Name or m.UserId, m); return
		end
		for k, v in pairs(p) do
			if type(v) == "table" then
				local m = table.clone(v); if m.Role == nil then m.Role = m.role end
				upsertEntry(k, m)
			end
		end
	end

	task.spawn(function()
		local rf = ReplicatedStorage:WaitForChild("Remotes", 15)
		local gf = rf and rf:WaitForChild("Gameplay", 15)
		local ev = gf and gf:WaitForChild("PlayerDataChanged", 15)
		if ev and ev:IsA("RemoteEvent") then
			ev.OnClientEvent:Connect(function(...)
				local args = { ... }
				if #args == 1 and type(args[1]) == "table" then parsePayload(args[1])
				elseif #args >= 2 and type(args[2]) == "table" then
					local m = table.clone(args[2]); if m.Role == nil then m.Role = m.role end
					upsertEntry(args[1], m)
				else
					for _, it in ipairs(args) do if type(it) == "table" then parsePayload(it) end end
				end
			end)
		end
	end)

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
		if grabbing or not drop or not drop.Parent or not activeRoleAlive() or hasGun() then return end
		local root = getRoot()
		if not root then return end
		local att = dropAttempts[drop] or 0
		if att >= CFG.GrabMaxAttempts or (os.clock() - lastGrabT) < CFG.GrabCooldown then return end
		grabbing = true; lastGrabT = os.clock(); dropAttempts[drop] = att + 1

		local savedCF, savedLV, savedAV = root.CFrame, root.AssemblyLinearVelocity, root.AssemblyAngularVelocity
		pcall(function() root.AssemblyLinearVelocity = Vector3.zero; root.AssemblyAngularVelocity = Vector3.zero end)
		root.CFrame = drop.CFrame * CFrame.new(0, 0.5, 0)

		local el = 0
		while el < CFG.GrabReturnDelay do
			if hasGun() or not activeRoleAlive() or not drop.Parent then break end
			el += RunService.RenderStepped:Wait()
		end

		local r2 = getRoot()
		if r2 then
			r2.CFrame = savedCF
			pcall(function() r2.AssemblyLinearVelocity = savedLV; r2.AssemblyAngularVelocity = savedAV end)
		end
		grabbing = false
	end

	addConn(workspace.DescendantAdded:Connect(function(d)
		if State.AutoGrab and isMapDrop(d) then task.defer(function() grabDrop(d) end) end
	end))

	task.spawn(function()
		while true do
			task.wait(CFG.GrabScanInterval)
			if State.AutoGrab and not grabbing and not hasGun() and activeRoleAlive() then
				local d = findDrop()
				if d then grabDrop(d) end
			end
		end
	end)

	local function getMurderer()
		local now = os.clock()
		if cachedMurd and (now - cachedMurdT) < 0.08 and aliveChar(cachedMurd) then return cachedMurd end
		for name, e in pairs(roundData) do
			if isMurdRole(e.Role) and not isDead(e) then
				local plr = e.Player
				if not plr and type(e.UserId) == "number" then
					for _, p in ipairs(Players:GetPlayers()) do if p.UserId == e.UserId then plr = p; break end end
				end
				if not plr then plr = Players:FindFirstChild(e.PlayerName or name) end
				if plr and plr ~= LocalPlayer and aliveChar(plr.Character) then cachedMurd = plr.Character; cachedMurdT = now; return plr.Character end
			end
		end
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr ~= LocalPlayer and aliveChar(plr.Character) then
				local bp = plr:FindFirstChild("Backpack")
				if plr.Character:FindFirstChild("Knife") or (bp and bp:FindFirstChild("Knife")) then
					cachedMurd = plr.Character; cachedMurdT = now; return plr.Character
				end
			end
		end
		cachedMurd = nil; return nil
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
			for _, p in ipairs(cachedParts) do if p and p.Parent then table.insert(okList, p) end end
			if #okList > 0 then return okList end
		end
		local prio = { LowerTorso = 1, UpperTorso = 2, Torso = 2, Head = 3, HumanoidRootPart = 4, LeftUpperArm = 5, RightUpperArm = 5, LeftUpperLeg = 6, RightUpperLeg = 6 }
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

	local function pointBlocked(pos, mc, excl)
		if not pos then return true end
		local op = OverlapParams.new(); op.FilterType = Enum.RaycastFilterType.Exclude; op.FilterDescendantsInstances = excl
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
		local rp = RaycastParams.new(); rp.FilterType = Enum.RaycastFilterType.Exclude; rp.FilterDescendantsInstances = excl
		local res = workspace:Raycast(orig, d, rp)
		return not (res and res.Instance and isMapPart(res.Instance, mc))
	end

	local function pickShot(mc)
		local lt = mc:FindFirstChild("LowerTorso") or mc:FindFirstChild("Torso") or mc:FindFirstChild("HumanoidRootPart") or mc:FindFirstChild("UpperTorso")
		if not lt or not lt:IsA("BasePart") then return nil, nil end
		local orig = clampInside(lt, lt.CFrame:PointToWorldSpace(Vector3.new(0, -lt.Size.Y * 0.35, 0)), 0.40)
		local hum = mc:FindFirstChildOfClass("Humanoid")
		local root = mc:FindFirstChild("HumanoidRootPart") or lt
		local rVel = root:IsA("BasePart") and root.AssemblyLinearVelocity or Vector3.zero
		local excl = {}; if mc then table.insert(excl, mc) end; if getChar() then table.insert(excl, getChar()) end

		for _, part in ipairs(getBodyParts(mc)) do
			local h = velHist[part]
			local v = (h and h.vel and h.vel.Magnitude > part.AssemblyLinearVelocity.Magnitude) and part.AssemblyLinearVelocity:Lerp(h.vel, 0.55) or part.AssemblyLinearVelocity
			if v.Magnitude < 0.05 then v = rVel end
			local speed = math.max(50, CFG.BulletSpeed)
			local rel = part.Position - orig
			local t = math.clamp(rel.Magnitude / speed, CFG.MinLeadTime, CFG.MaxLeadTime)
			local g = math.max(0, workspace.Gravity) * CFG.GravityInfluence
			local vy = v.Y * (v.Y > 1.2 and CFG.JumpVelocityBoost or 1)
			local dy = vy * t - 0.5 * g * t * t
			local tgt = clampInside(part, part.Position + Vector3.new(v.X * t, math.clamp(dy, -CFG.FallDownLimit, CFG.JumpUpLimit), v.Z * t), 0.36)
			if not pointBlocked(tgt, mc, excl) and pathClear(orig, tgt, mc, excl) then return orig, tgt end
		end
		return orig, clampInside(lt, lt.Position, 0.35)
	end

	local function findGun(cont)
		if not cont then return nil end
		local d = cont:FindFirstChild("Gun")
		if d and d:IsA("Tool") then return d end
		for _, o in ipairs(cont:GetDescendants()) do if o:IsA("Tool") and o.Name == "Gun" then return o end end
		return nil
	end

	local function ensureGun()
		local c, h, bp = getChar(), getHum(), LocalPlayer:FindFirstChild("Backpack")
		if not c or not h or h.Health <= 0 then return nil end
		local eq = findGun(c)
		if eq then
			if meshDirtyFlag then refreshEquippedHandGunMesh() end
			if armPoseDirty then applyLocalArmPose() end
			return eq
		end
		local bg = findGun(bp)
		if not bg then return nil end
		h:EquipTool(bg)
		local el = 0
		while el < 0.5 do
			eq = findGun(c)
			if eq then meshDirtyFlag = true; armPoseDirty = true; refreshEquippedHandGunMesh(); applyLocalArmPose(); return eq end
			el += RunService.Heartbeat:Wait()
		end
		return findGun(c)
	end

	shootMurderer = function()
		local now = os.clock()
		if busy or (now - lastTapT) < CFG.TapDebounce then return end
		lastTapT = now; busy = true
		local gun = ensureGun()
		if gun and gun:IsA("Tool") then
			local rem = gun:FindFirstChild("Shoot")
			if not rem then for _, desc in ipairs(gun:GetDescendants()) do if desc:IsA("RemoteEvent") and desc.Name == "Shoot" then rem = desc; break end end end
			if rem and rem:IsA("RemoteEvent") and (now - lastShotT) >= CFG.ShotCooldown then
				local mc = getMurderer()
				if mc then
					local o, t = pickShot(mc)
					if o and t and aliveChar(mc) and gun.Parent == getChar() then
						lastShotT = os.clock()
						local lt = (t - o).Magnitude > 0.001 and t or (o + Vector3.new(0, 0, -1))
						rem:FireServer(CFrame.lookAt(o, lt), CFrame.new(t))
					end
				end
			end
		end
		busy = false
	end

	addConn(RunService.Heartbeat:Connect(function(dt)
		local mc = getMurderer()
		if not mc then return end
		local now = os.clock()
		local sdt = math.clamp(dt or 0.016, 0.004, 0.08)
		for _, n in ipairs({ "LowerTorso", "UpperTorso", "Torso", "Head", "HumanoidRootPart" }) do
			local p = mc:FindFirstChild(n)
			if p and p:IsA("BasePart") then
				local prev = velHist[p]
				local vel = p.AssemblyLinearVelocity
				if prev and prev.pos and (now - prev.t) > 0.002 and (now - prev.t) < 0.25 then
					local sv = (p.Position - prev.pos) / (now - prev.t)
					if sv.Magnitude < 250 then vel = vel:Lerp(sv, 0.5) end
				end
				velHist[p] = { pos = p.Position, t = now, vel = vel, dt = sdt }
			end
		end
		motion.char = mc
	end))
end

-- ===================== БЛОК 5: ИНТЕРФЕЙС (UI) =====================
do
	local sg = Instance.new("ScreenGui")
	sg.Name = "MM2RedFlyHub"; sg.ResetOnSpawn = false; sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling; sg.Parent = PARENT

	local main = Instance.new("Frame")
	main.Name = "MainFrame"; main.Size = UDim2.fromOffset(510, 340); main.Position = UDim2.new(0.5, -255, 0.5, -170)
	main.BackgroundColor3 = Color3.fromRGB(22, 10, 12); main.BorderSizePixel = 0; main.Active = true; main.Parent = sg
	Instance.new("UICorner", main).CornerRadius = UDim.new(0, 12)
	Instance.new("UIStroke", main).Color = Color3.fromRGB(205, 35, 50)

	local armPanel = Instance.new("Frame")
	armPanel.Name = "ArmPosePanel"; armPanel.Size = UDim2.fromOffset(238, 186); armPanel.Position = UDim2.new(0.5, -502, 0.5, -93)
	armPanel.BackgroundColor3 = Color3.fromRGB(20, 9, 11); armPanel.BorderSizePixel = 0; armPanel.Visible = false; armPanel.Active = true; armPanel.Parent = sg
	Instance.new("UICorner", armPanel).CornerRadius = UDim.new(0, 12)
	Instance.new("UIStroke", armPanel).Color = Color3.fromRGB(205, 35, 50)

	local tunePanel = Instance.new("Frame")
	tunePanel.Name = "MeshTunePanel"; tunePanel.Size = UDim2.fromOffset(238, 356); tunePanel.Position = UDim2.new(0.5, 264, 0.5, -178)
	tunePanel.BackgroundColor3 = Color3.fromRGB(20, 9, 11); tunePanel.BorderSizePixel = 0; tunePanel.Visible = false; tunePanel.Active = true; tunePanel.Parent = sg
	Instance.new("UICorner", tunePanel).CornerRadius = UDim.new(0, 12)
	Instance.new("UIStroke", tunePanel).Color = Color3.fromRGB(205, 35, 50)

	local function makeDraggable(handle, target)
		local dragging, dragStart, startPos
		handle.InputBegan:Connect(function(inp)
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
			if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then dragging = false end
		end))
	end

	local function makeBtn(parent, pos, sz, bg, txt, tsz, fn)
		local b = Instance.new("TextButton")
		b.Position = pos; b.Size = sz; b.BackgroundColor3 = bg; b.Text = txt; b.TextColor3 = Color3.new(1, 1, 1)
		b.Font = Enum.Font.GothamBold; b.TextSize = tsz; b.Parent = parent
		Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
		if fn then b.MouseButton1Click:Connect(fn) end
		return b
	end

	local function makeLbl(parent, pos, sz, bg, txt, tsz, align)
		local l = Instance.new("TextLabel")
		l.Position = pos; l.Size = sz; l.BackgroundColor3 = bg or Color3.fromRGB(34, 13, 17)
		l.BackgroundTransparency = bg and 0 or 1; l.Text = txt; l.TextColor3 = Color3.fromRGB(255, 225, 228)
		l.Font = Enum.Font.Code; l.TextSize = tsz; l.TextXAlignment = align or Enum.TextXAlignment.Center
		l.TextTruncate = Enum.TextTruncate.AtEnd; l.Parent = parent
		if bg then Instance.new("UICorner", l).CornerRadius = UDim.new(0, 6) end
		return l
	end

	-- Панель рук и хвата
	do
		local top = Instance.new("Frame"); top.Size = UDim2.new(1, 0, 0, 30); top.BackgroundColor3 = Color3.fromRGB(45, 14, 18); top.BorderSizePixel = 0; top.Parent = armPanel
		Instance.new("UICorner", top).CornerRadius = UDim.new(0, 12); makeDraggable(top, armPanel)
		makeLbl(top, UDim2.fromOffset(10, 0), UDim2.new(1, -34, 1, 0), nil, "LOCAL ARM & GRIP POSE", 11, Enum.TextXAlignment.Left).Font = Enum.Font.GothamBold
		makeBtn(top, UDim2.new(1, -25, 0, 5), UDim2.fromOffset(20, 20), Color3.fromRGB(210, 35, 50), "X", 10, function() armPanel.Visible = false end)

		local ro = makeLbl(armPanel, UDim2.fromOffset(6, 34), UDim2.new(1, -12, 0, 22), Color3.fromRGB(34, 13, 17), "", 10)
		local mode, pSteps, pIdx, rSteps, rIdx = "Arm", { 0.05, 0.15, 0.5 }, 2, { 10, 30, 90 }, 1

		local function syncArm()
			local p = mode == "Arm" and State.ArmPos or State.GripPos
			local r = mode == "Arm" and State.ArmRot or State.GripRot
			ro.Text = string.format("[%s] %.2f,%.2f,%.2f | R:%.0f,%.0f,%.0f", mode, p.X, p.Y, p.Z, r.X, r.Y, r.Z)
			armPoseDirty = true; meshDirtyFlag = true; applyLocalArmPose(); refreshEquippedHandGunMesh()
		end

		local mBtn = makeBtn(armPanel, UDim2.fromOffset(6, 60), UDim2.new(0.42, -6, 0, 20), Color3.fromRGB(195, 32, 46), "Mode: Arm", 10, nil)
		mBtn.MouseButton1Click:Connect(function() mode = mode == "Arm" and "Grip" or "Arm"; mBtn.Text = "Mode: " .. mode; syncArm() end)
		local psBtn = makeBtn(armPanel, UDim2.new(0.42, 2, 0, 60), UDim2.new(0.29, -4, 0, 20), Color3.fromRGB(48, 17, 22), "P 0.15", 10, nil)
		psBtn.MouseButton1Click:Connect(function() pIdx = (pIdx % #pSteps) + 1; psBtn.Text = "P " .. tostring(pSteps[pIdx]) end)
		local rsBtn = makeBtn(armPanel, UDim2.new(0.71, 0, 0, 60), UDim2.new(0.29, -6, 0, 20), Color3.fromRGB(48, 17, 22), "R 10°", 10, nil)
		rsBtn.MouseButton1Click:Connect(function() rIdx = (rIdx % #rSteps) + 1; rsBtn.Text = "R " .. tostring(rSteps[rIdx]) .. "°" end)

		for i, ax in ipairs({ "X", "Y", "Z" }) do
			local y = 84 + (i - 1) * 22
			makeLbl(armPanel, UDim2.fromOffset(6, y), UDim2.fromOffset(26, 18), Color3.fromRGB(38, 14, 18), ax, 10).Font = Enum.Font.GothamBold
			local function addP(s)
				local p = mode == "Arm" and State.ArmPos or State.GripPos
				local d = pSteps[pIdx] * s
				local nv = Vector3.new(math.round((p.X + (ax == "X" and d or 0)) * 1000) / 1000, math.round((p.Y + (ax == "Y" and d or 0)) * 1000) / 1000, math.round((p.Z + (ax == "Z" and d or 0)) * 1000) / 1000)
				if mode == "Arm" then State.ArmPos = nv else State.GripPos = nv end; syncArm()
			end
			local function addR(s)
				local r = mode == "Arm" and State.ArmRot or State.GripRot
				local d = rSteps[rIdx] * s
				local nr = normRot(Vector3.new(r.X + (ax == "X" and d or 0), r.Y + (ax == "Y" and d or 0), r.Z + (ax == "Z" and d or 0)))
				if mode == "Arm" then State.ArmRot = nr else State.GripRot = nr end; syncArm()
			end
			makeBtn(armPanel, UDim2.fromOffset(36, y), UDim2.fromOffset(49, 18), Color3.fromRGB(54, 18, 23), "P-", 10, function() addP(-1) end)
			makeBtn(armPanel, UDim2.fromOffset(87, y), UDim2.fromOffset(49, 18), Color3.fromRGB(165, 28, 40), "P+", 10, function() addP(1) end)
			makeBtn(armPanel, UDim2.fromOffset(140, y), UDim2.fromOffset(45, 18), Color3.fromRGB(54, 18, 23), "R-", 10, function() addR(-1) end)
			makeBtn(armPanel, UDim2.fromOffset(187, y), UDim2.fromOffset(45, 18), Color3.fromRGB(165, 28, 40), "R+", 10, function() addR(1) end)
		end

		makeBtn(armPanel, UDim2.fromOffset(6, 156), UDim2.new(0.5, -9, 0, 22), Color3.fromRGB(195, 32, 46), "Copy Pose", 10, function()
			copyTextSafe(string.format("ArmPos=(%.3f,%.3f,%.3f) ArmRot=(%.0f,%.0f,%.0f) | GripPos=(%.3f,%.3f,%.3f) GripRot=(%.0f,%.0f,%.0f)",
				State.ArmPos.X, State.ArmPos.Y, State.ArmPos.Z, State.ArmRot.X, State.ArmRot.Y, State.ArmRot.Z,
				State.GripPos.X, State.GripPos.Y, State.GripPos.Z, State.GripRot.X, State.GripRot.Y, State.GripRot.Z))
		end)
		makeBtn(armPanel, UDim2.new(0.5, 3, 0, 156), UDim2.new(0.5, -9, 0, 22), Color3.fromRGB(48, 17, 22), "Reset", 10, function()
			if mode == "Arm" then State.ArmPos = CFG.DefaultArmPos; State.ArmRot = CFG.DefaultArmRot
			else State.GripPos = CFG.DefaultGripPos; State.GripRot = CFG.DefaultGripRot end
			syncArm()
		end)
		syncArm()
	end

	-- Панель координат, поворота и размера меша
	do
		local top = Instance.new("Frame"); top.Size = UDim2.new(1, 0, 0, 32); top.BackgroundColor3 = Color3.fromRGB(45, 14, 18); top.BorderSizePixel = 0; top.Parent = tunePanel
		Instance.new("UICorner", top).CornerRadius = UDim.new(0, 12); makeDraggable(top, tunePanel)
		makeLbl(top, UDim2.fromOffset(10, 0), UDim2.new(1, -38, 1, 0), nil, "MESH COORDS & SCALE", 11, Enum.TextXAlignment.Left).Font = Enum.Font.GothamBold
		makeBtn(top, UDim2.new(1, -27, 0, 5), UDim2.fromOffset(22, 22), Color3.fromRGB(210, 35, 50), "X", 11, function() tunePanel.Visible = false end)

		local ro = makeLbl(tunePanel, UDim2.fromOffset(6, 38), UDim2.new(1, -12, 0, 24), Color3.fromRGB(34, 13, 17), "", 10)
		local tMode, pSteps, pIdx, rSteps, rIdx, sSteps, sIdx = "Hand", { 0.05, 0.25, 1.0 }, 2, { 15, 45 }, 1, { 0.05, 0.15, 0.5 }, 2

		local function syncTune()
			local p = tMode == "Hand" and State.HandMeshPos or State.DisplayPos
			ro.Text = string.format("[%s] %.2f,%.2f,%.2f | S:%.2f,%.2f,%.2f", tMode == "Hand" and "H" or "D", p.X, p.Y, p.Z, State.HandMeshScale.X, State.HandMeshScale.Y, State.HandMeshScale.Z)
			meshDirtyFlag = true; refreshEquippedHandGunMesh()
		end

		local tmBtn = makeBtn(tunePanel, UDim2.fromOffset(6, 66), UDim2.new(0.36, -6, 0, 22), Color3.fromRGB(195, 32, 46), "Target: Hand", 10, nil)
		tmBtn.MouseButton1Click:Connect(function() tMode = tMode == "Hand" and "Display" or "Hand"; tmBtn.Text = tMode == "Hand" and "Target: Hand" or "Target: Disp"; syncTune() end)
		local rsBtn = makeBtn(tunePanel, UDim2.new(0.36, 2, 0, 66), UDim2.new(0.32, -4, 0, 22), Color3.fromRGB(48, 17, 22), "Rot 15°", 10, nil)
		rsBtn.MouseButton1Click:Connect(function() rIdx = (rIdx % #rSteps) + 1; rsBtn.Text = "Rot " .. tostring(rSteps[rIdx]) .. "°" end)
		local ssBtn = makeBtn(tunePanel, UDim2.new(0.68, 0, 0, 66), UDim2.new(0.32, -6, 0, 22), Color3.fromRGB(48, 17, 22), "Sz 0.15", 10, nil)
		ssBtn.MouseButton1Click:Connect(function() sIdx = (sIdx % #sSteps) + 1; ssBtn.Text = "Sz " .. tostring(sSteps[sIdx]) end)

		for i, ax in ipairs({ "X", "Y", "Z" }) do
			local y1, y2, y3 = 92 + (i - 1) * 24, 166 + (i - 1) * 24, 240 + (i - 1) * 24
			makeLbl(tunePanel, UDim2.fromOffset(6, y1), UDim2.fromOffset(30, 20), Color3.fromRGB(38, 14, 18), ax, 10).Font = Enum.Font.GothamBold
			makeBtn(tunePanel, UDim2.fromOffset(40, y1), UDim2.fromOffset(96, 20), Color3.fromRGB(54, 18, 23), "-", 12, function()
				local p = tMode == "Hand" and State.HandMeshPos or State.DisplayPos; local d = -pSteps[pIdx]
				local np = Vector3.new(math.round((p.X + (ax == "X" and d or 0)) * 1000) / 1000, math.round((p.Y + (ax == "Y" and d or 0)) * 1000) / 1000, math.round((p.Z + (ax == "Z" and d or 0)) * 1000) / 1000)
				if tMode == "Hand" then State.HandMeshPos = np else State.DisplayPos = np end; syncTune()
			end)
			makeBtn(tunePanel, UDim2.fromOffset(136, y1), UDim2.fromOffset(96, 20), Color3.fromRGB(165, 28, 40), "+", 12, function()
				local p = tMode == "Hand" and State.HandMeshPos or State.DisplayPos; local d = pSteps[pIdx]
				local np = Vector3.new(math.round((p.X + (ax == "X" and d or 0)) * 1000) / 1000, math.round((p.Y + (ax == "Y" and d or 0)) * 1000) / 1000, math.round((p.Z + (ax == "Z" and d or 0)) * 1000) / 1000)
				if tMode == "Hand" then State.HandMeshPos = np else State.DisplayPos = np end; syncTune()
			end)

			makeLbl(tunePanel, UDim2.fromOffset(6, y2), UDim2.fromOffset(30, 20), Color3.fromRGB(38, 14, 18), "R" .. ax, 10).Font = Enum.Font.GothamBold
			makeBtn(tunePanel, UDim2.fromOffset(40, y2), UDim2.fromOffset(96, 20), Color3.fromRGB(54, 18, 23), "Rot -", 10, function()
				local r = tMode == "Hand" and State.HandMeshRot or State.DisplayRot; local d = -rSteps[rIdx]
				local nr = normRot(Vector3.new(r.X + (ax == "X" and d or 0), r.Y + (ax == "Y" and d or 0), r.Z + (ax == "Z" and d or 0)))
				if tMode == "Hand" then State.HandMeshRot = nr else State.DisplayRot = nr end; syncTune()
			end)
			makeBtn(tunePanel, UDim2.fromOffset(136, y2), UDim2.fromOffset(96, 20), Color3.fromRGB(165, 28, 40), "Rot +", 10, function()
				local r = tMode == "Hand" and State.HandMeshRot or State.DisplayRot; local d = rSteps[rIdx]
				local nr = normRot(Vector3.new(r.X + (ax == "X" and d or 0), r.Y + (ax == "Y" and d or 0), r.Z + (ax == "Z" and d or 0)))
				if tMode == "Hand" then State.HandMeshRot = nr else State.DisplayRot = nr end; syncTune()
			end)

			makeLbl(tunePanel, UDim2.fromOffset(6, y3), UDim2.fromOffset(30, 20), Color3.fromRGB(38, 14, 18), "S" .. ax, 10).Font = Enum.Font.GothamBold
			makeBtn(tunePanel, UDim2.fromOffset(40, y3), UDim2.fromOffset(96, 20), Color3.fromRGB(54, 18, 23), "Size -", 10, function()
				local d = -sSteps[sIdx]
				State.HandMeshScale = normScale(Vector3.new(State.HandMeshScale.X + (ax == "X" and d or 0), State.HandMeshScale.Y + (ax == "Y" and d or 0), State.HandMeshScale.Z + (ax == "Z" and d or 0))); syncTune()
			end)
			makeBtn(tunePanel, UDim2.fromOffset(136, y3), UDim2.fromOffset(96, 20), Color3.fromRGB(165, 28, 40), "Size +", 10, function()
				local d = sSteps[sIdx]
				State.HandMeshScale = normScale(Vector3.new(State.HandMeshScale.X + (ax == "X" and d or 0), State.HandMeshScale.Y + (ax == "Y" and d or 0), State.HandMeshScale.Z + (ax == "Z" and d or 0))); syncTune()
			end)
		end

		makeLbl(tunePanel, UDim2.fromOffset(6, 314), UDim2.fromOffset(30, 20), Color3.fromRGB(38, 14, 18), "ALL", 10).Font = Enum.Font.GothamBold
		makeBtn(tunePanel, UDim2.fromOffset(40, 314), UDim2.fromOffset(96, 20), Color3.fromRGB(54, 18, 23), "All -", 10, function()
			local d = -sSteps[sIdx]; State.HandMeshScale = normScale(State.HandMeshScale + Vector3.new(d, d, d)); syncTune()
		end)
		makeBtn(tunePanel, UDim2.fromOffset(136, 314), UDim2.fromOffset(96, 20), Color3.fromRGB(165, 28, 40), "All +", 10, function()
			local d = sSteps[sIdx]; State.HandMeshScale = normScale(State.HandMeshScale + Vector3.new(d, d, d)); syncTune()
		end)

		local stBtn = makeBtn(tunePanel, UDim2.fromOffset(6, 337), UDim2.new(0.32, -6, 0, 16), Color3.fromRGB(48, 17, 22), "Step 0.25", 9, nil)
		stBtn.MouseButton1Click:Connect(function() pIdx = (pIdx % #pSteps) + 1; stBtn.Text = "Step " .. tostring(pSteps[pIdx]) end)
		makeBtn(tunePanel, UDim2.new(0.32, 2, 0, 337), UDim2.new(0.34, -4, 0, 16), Color3.fromRGB(195, 32, 46), "Copy", 9, function()
			copyTextSafe(string.format("HandPos=(%.3f,%.3f,%.3f) HandRot=(%.0f,%.0f,%.0f) MeshScale=(%.2f,%.2f,%.2f) | DispPos=(%.3f,%.3f,%.3f) DispRot=(%.0f,%.0f,%.0f)",
				State.HandMeshPos.X, State.HandMeshPos.Y, State.HandMeshPos.Z, State.HandMeshRot.X, State.HandMeshRot.Y, State.HandMeshRot.Z,
				State.HandMeshScale.X, State.HandMeshScale.Y, State.HandMeshScale.Z, State.DisplayPos.X, State.DisplayPos.Y, State.DisplayPos.Z,
				State.DisplayRot.X, State.DisplayRot.Y, State.DisplayRot.Z))
		end)
		makeBtn(tunePanel, UDim2.new(0.66, 0, 0, 337), UDim2.new(0.34, -6, 0, 16), Color3.fromRGB(48, 17, 22), "Reset", 9, function()
			State.HandMeshScale = CFG.DefaultHandMeshScale
			if tMode == "Hand" then State.HandMeshPos = CFG.DefaultHandMeshPos; State.HandMeshRot = CFG.DefaultHandMeshRot
			else State.DisplayPos = CFG.DefaultDisplayPos; State.DisplayRot = CFG.DefaultDisplayRot end
			syncTune()
		end)
		syncTune()
	end

	-- Главное окно
	do
		local top = Instance.new("Frame"); top.Size = UDim2.new(1, 0, 0, 42); top.BackgroundColor3 = Color3.fromRGB(45, 14, 18); top.BorderSizePixel = 0; top.Parent = main
		Instance.new("UICorner", top).CornerRadius = UDim.new(0, 12); makeDraggable(top, main)
		makeLbl(top, UDim2.fromOffset(14, 0), UDim2.new(1, -90, 1, 0), nil, "MM2 CRIMSON FLY HUB  [RightShift]", 13, Enum.TextXAlignment.Left).Font = Enum.Font.GothamBold
		makeBtn(top, UDim2.new(1, -35, 0, 7), UDim2.fromOffset(28, 28), Color3.fromRGB(210, 35, 50), "X", 13, function()
			State.ArmPoseEnabled = false; armPoseDirty = true; applyLocalArmPose()
			setFly(false); stopActiveEquipSound()
			for _, c in ipairs(Connections) do pcall(function() c:Disconnect() end) end
			sg:Destroy()
		end)

		addConn(UserInputService.InputBegan:Connect(function(inp, gp)
			if gp then return end
			if inp.KeyCode == Enum.KeyCode.RightShift then
				main.Visible = not main.Visible
				if not main.Visible then tunePanel.Visible = false; armPanel.Visible = false end
			elseif inp.KeyCode == Enum.KeyCode.F then
				task.spawn(shootMurderer)
			end
		end))

		local side = Instance.new("Frame"); side.Size = UDim2.new(0, 128, 1, -42); side.Position = UDim2.fromOffset(0, 42); side.BackgroundColor3 = Color3.fromRGB(30, 12, 15); side.BorderSizePixel = 0; side.Parent = main
		Instance.new("UIListLayout", side).Padding = UDim.new(0, 6)
		local sp = Instance.new("UIPadding", side); sp.PaddingTop = UDim.new(0, 10); sp.PaddingLeft = UDim.new(0, 8); sp.PaddingRight = UDim.new(0, 8)

		local body = Instance.new("Frame"); body.Size = UDim2.new(1, -128, 1, -42); body.Position = UDim2.fromOffset(128, 42); body.BackgroundTransparency = 1; body.Parent = main
		local pages = {}
		local function newPage(n)
			local p = Instance.new("ScrollingFrame"); p.Name = n; p.Size = UDim2.fromScale(1, 1); p.BackgroundTransparency = 1; p.ScrollBarThickness = 4
			p.ScrollBarImageColor3 = Color3.fromRGB(210, 40, 55); p.CanvasSize = UDim2.fromScale(0, 0); p.AutomaticCanvasSize = Enum.AutomaticSize.Y; p.Visible = false; p.Parent = body
			Instance.new("UIListLayout", p).Padding = UDim.new(0, 8)
			local pad = Instance.new("UIPadding", p); pad.PaddingTop = UDim.new(0, 10); pad.PaddingLeft = UDim.new(0, 10); pad.PaddingRight = UDim.new(0, 10); pad.PaddingBottom = UDim.new(0, 10)
			pages[n] = p; return p
		end

		local function addTab(txt, pg)
			local b = makeBtn(side, UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 34), Color3.fromRGB(48, 17, 22), txt, 12, nil)
			b.Font = Enum.Font.GothamMedium
			b.MouseButton1Click:Connect(function()
				for k, v in pairs(pages) do v.Visible = (k == pg) end
				for _, ch in ipairs(side:GetChildren()) do
					if ch:IsA("TextButton") then
						TweenService:Create(ch, TweenInfo.new(0.15), { BackgroundColor3 = (ch == b) and Color3.fromRGB(195, 32, 46) or Color3.fromRGB(48, 17, 22) }):Play()
					end
				end
			end)
			return b
		end

		local function addToggle(pg, lbl, def, fn)
			local act = def or false
			local b = makeBtn(pg, UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 34), act and Color3.fromRGB(195, 32, 46) or Color3.fromRGB(48, 17, 22), string.format("%s: %s", lbl, act and "ON" or "OFF"), 12, nil)
			b.Font = Enum.Font.GothamMedium
			local st = Instance.new("UIStroke", b); st.Color = Color3.fromRGB(120, 25, 35); st.Thickness = 1
			b.MouseButton1Click:Connect(function() act = not act; b.Text = string.format("%s: %s", lbl, act and "ON" or "OFF"); b.BackgroundColor3 = act and Color3.fromRGB(195, 32, 46) or Color3.fromRGB(48, 17, 22); pcall(fn, act) end)
		end

		local function addSlider(pg, lbl, minV, maxV, defV, fn)
			local h = Instance.new("Frame"); h.Size = UDim2.new(1, 0, 0, 44); h.BackgroundColor3 = Color3.fromRGB(38, 14, 18); h.Parent = pg; Instance.new("UICorner", h).CornerRadius = UDim.new(0, 8)
			local l = makeLbl(h, UDim2.fromOffset(8, 4), UDim2.new(1, -16, 0, 18), nil, string.format("%s: %d", lbl, defV), 12, Enum.TextXAlignment.Left); l.Font = Enum.Font.GothamMedium
			local bar = Instance.new("Frame"); bar.Size = UDim2.new(1, -16, 0, 8); bar.Position = UDim2.fromOffset(8, 28); bar.BackgroundColor3 = Color3.fromRGB(68, 22, 28); bar.Parent = h; Instance.new("UICorner", bar).CornerRadius = UDim.new(1, 0)
			local fill = Instance.new("Frame"); fill.Size = UDim2.fromScale(math.clamp((defV - minV) / (maxV - minV), 0, 1), 1); fill.BackgroundColor3 = Color3.fromRGB(220, 38, 54); fill.Parent = bar; Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)
			local sl = false
			local function upd(x)
				local r = math.clamp((x - bar.AbsolutePosition.X) / bar.AbsoluteSize.X, 0, 1)
				local v = math.floor(minV + (maxV - minV) * r + 0.5)
				fill.Size = UDim2.fromScale(r, 1); l.Text = string.format("%s: %d", lbl, v); pcall(fn, v)
			end
			bar.InputBegan:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then sl = true; upd(i.Position.X) end end)
			addConn(UserInputService.InputChanged:Connect(function(i) if sl and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then upd(i.Position.X) end end))
			addConn(UserInputService.InputEnded:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then sl = false end end))
		end

		local pC, pF, pP = newPage("Combat"), newPage("Fly"), newPage("Players")
		local t1 = addTab("MM2 Combat", "Combat"); addTab("Fly & Move", "Fly"); addTab("Players TP", "Players")
		pC.Visible = true; t1.BackgroundColor3 = Color3.fromRGB(195, 32, 46)

		makeBtn(pC, UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 36), Color3.fromRGB(205, 35, 50), "Shoot Murderer  [F]", 12, function() task.spawn(shootMurderer) end)
		addToggle(pC, "Auto Grab Gun", State.AutoGrab, function(v) State.AutoGrab = v end)
		addToggle(pC, "Mesh Swap (Gun & Display)", State.MeshSwap, function(v) State.MeshSwap = v; if v then meshDirtyFlag = true; refreshEquippedHandGunMesh() end end)
		addToggle(pC, "Local Arm & Grip Pose", State.ArmPoseEnabled, function(v) State.ArmPoseEnabled = v; armPoseDirty = true; meshDirtyFlag = true; applyLocalArmPose(); refreshEquippedHandGunMesh() end)
		makeBtn(pC, UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 36), Color3.fromRGB(205, 35, 50), "Arm & Grip Pose Tune", 12, function() armPanel.Visible = not armPanel.Visible end)
		makeBtn(pC, UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 36), Color3.fromRGB(205, 35, 50), "Mesh Coords & Scale", 12, function() tunePanel.Visible = not tunePanel.Visible end)
		makeBtn(pC, UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 36), Color3.fromRGB(205, 35, 50), "Refresh Gun Mesh", 12, function() meshDirtyFlag = true; armPoseDirty = true; refreshEquippedHandGunMesh(); applyLocalArmPose() end)

		addToggle(pF, "Fly (PC / Mobile / Pad)", false, setFly)
		addSlider(pF, "Fly Speed", 20, 180, State.FlySpeed, function(v) State.FlySpeed = v end)
		addToggle(pF, "Noclip", false, function(v) State.Noclip = v; applyNoclip(v) end)
		addSlider(pF, "WalkSpeed", 16, 100, State.WalkSpeed, function(v) State.WalkSpeed = v; applyStats() end)
		addSlider(pF, "JumpPower", 50, 150, State.JumpPower, function(v) State.JumpPower = v; applyStats() end)

		local function rebuildPlr()
			for _, ch in ipairs(pP:GetChildren()) do if ch:IsA("Frame") then ch:Destroy() end end
			for _, plr in ipairs(Players:GetPlayers()) do
				if plr ~= LocalPlayer then
					local row = Instance.new("Frame"); row.Size = UDim2.new(1, 0, 0, 34); row.BackgroundColor3 = Color3.fromRGB(38, 14, 18); row.Parent = pP; Instance.new("UICorner", row).CornerRadius = UDim.new(0, 8)
					local nl = makeLbl(row, UDim2.fromOffset(8, 0), UDim2.new(1, -76, 1, 0), nil, plr.DisplayName .. " (@" .. plr.Name .. ")", 11, Enum.TextXAlignment.Left); nl.Font = Enum.Font.GothamMedium
					makeBtn(row, UDim2.new(1, -64, 0, 5), UDim2.fromOffset(58, 24), Color3.fromRGB(205, 35, 50), "TP", 11, function() teleportToPlayer(plr) end)
				end
			end
		end
		rebuildPlr()
		addConn(Players.PlayerAdded:Connect(rebuildPlr))
		addConn(Players.PlayerRemoving:Connect(function() task.defer(rebuildPlr) end))
	end
end
