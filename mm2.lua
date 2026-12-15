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

local function getUiParent()
	if typeof(gethui) == "function" then
		local ok, res = pcall(gethui)
		if ok and res then return res end
	end
	local okCore, core = pcall(function() return CoreGui end)
	if okCore and core then return core end
	return LocalPlayer:WaitForChild("PlayerGui")
end

local PARENT = getUiParent()
local OLD_HUB = PARENT:FindFirstChild("MM2RedFlyHub")
if OLD_HUB then OLD_HUB:Destroy() end

-- Настройки звука и меша
local EQUIP_SOUND_ID = "rbxassetid://169799883"
local EQUIP_SOUND_VOLUME = 0.7
local EQUIP_SOUND_COOLDOWN = 0.25

local TARGET_MESH_ID = "rbxassetid://15788248598"
local TARGET_TEXTURE_ID = "rbxassetid://15374605641"

local AUTO_GRAB_CONFIG = {
	EnabledByDefault = false,
	ScanInterval = 0.08,
	GrabCooldown = 0.35,
	MaxAttemptsPerDrop = 3,
	ReturnDelay = 0.012,
}

local RELOAD_CONFIG = {
	ShotCooldown = 0.65,
	EquipSettleTime = 0.22,
	MaxReloadWaitTime = 2.5,
	PollInterval = 0.06,
	TapDebounce = 0.14,
}

-- Локальные настройки рук и хвата при экипировке Gun (только на клиенте)
local DEFAULT_ARM_POS = Vector3.new(0, 0, 0)
local HAND_ARM_POS_OFFSET = DEFAULT_ARM_POS

local DEFAULT_ARM_ROT_DEG = Vector3.new(0, 0, 0)
local HAND_ARM_ROT_DEG = DEFAULT_ARM_ROT_DEG

local DEFAULT_GRIP_POS = Vector3.new(0, 0.28, -3.0)
local GRIP_POS = DEFAULT_GRIP_POS

local DEFAULT_GRIP_ROT_DEG = Vector3.new(0, -90, 0)
local GRIP_ROT_DEG = DEFAULT_GRIP_ROT_DEG

-- Настройки меша в руке и на GunDisplay
local DEFAULT_HAND_MESH_OFFSET = Vector3.new(0.000, 1.350, -3.000)
local HAND_MESH_OFFSET = DEFAULT_HAND_MESH_OFFSET

local DEFAULT_HAND_MESH_ROT_DEG = Vector3.new(0, 330, 0)
local HAND_MESH_ROT_DEG = DEFAULT_HAND_MESH_ROT_DEG

local DEFAULT_HAND_MESH_SCALE = Vector3.new(1, 1, 1)
local HAND_MESH_SCALE = DEFAULT_HAND_MESH_SCALE

local DEFAULT_DISPLAY_POS_OFFSET = Vector3.new(0.000, -0.750, 0.000)
local DISPLAY_POS_OFFSET = DEFAULT_DISPLAY_POS_OFFSET

local DEFAULT_DISPLAY_ROT_DEG = Vector3.new(1350, 1035, 272)
local DISPLAY_ROT_DEG = DEFAULT_DISPLAY_ROT_DEG

local AIM_CONFIG = {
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
	AutoGrab = AUTO_GRAB_CONFIG.EnabledByDefault,
	ArmPoseEnabled = true,
}

local meshDirtyFlag = true
local armPoseDirty = true
local partVelocityHistory = setmetatable({}, { __mode = "k" })
local meshPartBaseSizes = setmetatable({}, { __mode = "k" })
local dropAttemptCounts = setmetatable({}, { __mode = "k" })
local baseMotorC0 = setmetatable({}, { __mode = "k" })
local isGrabbingDrop = false
local lastGrabAttemptTime = 0

local targetMotionState = {
	char = nil,
	lastPos = nil,
	lastVel = Vector3.zero,
	lastHorizDir = Vector3.zero,
	wasFalling = false,
	lastGroundedTime = 0,
	lastJumpTick = 0,
	lastJumpVy = 0,
}

local Connections = {}
local function addConn(conn)
	table.insert(Connections, conn)
	return conn
end

local function normalizeAngleDeg(deg)
	local res = deg % 360
	if res < 0 then res = res + 360 end
	return math.round(res * 100) / 100
end

local function normalizeRotVec(vec)
	return Vector3.new(
		normalizeAngleDeg(vec.X),
		normalizeAngleDeg(vec.Y),
		normalizeAngleDeg(vec.Z)
	)
end

local function normalizeScaleVec(vec)
	return Vector3.new(
		math.clamp(math.round(vec.X * 1000) / 1000, 0.05, 20),
		math.clamp(math.round(vec.Y * 1000) / 1000, 0.05, 20),
		math.clamp(math.round(vec.Z * 1000) / 1000, 0.05, 20)
	)
end

local function formatMeshTuneCode(handPos, handRot, meshScale, dispPos, dispRot)
	return string.format(
		"HandPos=(%.3f,%.3f,%.3f) HandRot=(%.0f,%.0f,%.0f) MeshScale=(%.2f,%.2f,%.2f) | DispPos=(%.3f,%.3f,%.3f) DispRot=(%.0f,%.0f,%.0f)",
		handPos.X, handPos.Y, handPos.Z,
		handRot.X, handRot.Y, handRot.Z,
		meshScale.X, meshScale.Y, meshScale.Z,
		dispPos.X, dispPos.Y, dispPos.Z,
		dispRot.X, dispRot.Y, dispRot.Z
	)
end

local function formatArmPoseCode()
	return string.format(
		"ArmPos=(%.3f,%.3f,%.3f) ArmRot=(%.0f,%.0f,%.0f) | GripPos=(%.3f,%.3f,%.3f) GripRot=(%.0f,%.0f,%.0f)",
		HAND_ARM_POS_OFFSET.X, HAND_ARM_POS_OFFSET.Y, HAND_ARM_POS_OFFSET.Z,
		HAND_ARM_ROT_DEG.X, HAND_ARM_ROT_DEG.Y, HAND_ARM_ROT_DEG.Z,
		GRIP_POS.X, GRIP_POS.Y, GRIP_POS.Z,
		GRIP_ROT_DEG.X, GRIP_ROT_DEG.Y, GRIP_ROT_DEG.Z
	)
end

local function copyTextToClipboardSafe(text)
	local copied = false
	for _, fnName in ipairs({ "setclipboard", "toclipboard", "set_clipboard" }) do
		local fn = (getgenv and getgenv()[fnName]) or _G[fnName]
		if type(fn) == "function" then
			local ok = pcall(fn, text)
			if ok then
				copied = true
				break
			end
		end
	end
	print("[MM2Hub] " .. text .. (copied and " (скопировано в буфер)" or " (выведено в консоль)"))
	return copied
end

local function getChar()
	return LocalPlayer.Character
end

local function getHum()
	local c = getChar()
	return c and c:FindFirstChildOfClass("Humanoid")
end

local function getRoot()
	local c = getChar()
	return c and (c:FindFirstChild("HumanoidRootPart") or c:FindFirstChildWhichIsA("BasePart"))
end

local function applyStats()
	local hum = getHum()
	if not hum then return end
	hum.WalkSpeed = State.WalkSpeed
	hum.UseJumpPower = true
	hum.JumpPower = State.JumpPower
end

addConn(LocalPlayer.CharacterAdded:Connect(function()
	task.wait(0.25)
	applyStats()
end))

-- ===================== НОУКЛИП (NOCLIP) =====================
local function applyNoclip(enabled)
	local c = getChar()
	if c then
		for _, name in ipairs({ "HumanoidRootPart", "Head", "Torso", "UpperTorso", "LowerTorso" }) do
			local part = c:FindFirstChild(name)
			if part and part:IsA("BasePart") then
				part.CanCollide = not enabled
			end
		end
	end
	local hum = getHum()
	if hum and hum.SeatPart and hum.SeatPart:IsA("BasePart") then
		hum.SeatPart.CanCollide = not enabled
	end
end

local noclipAcc = 0
addConn(RunService.Stepped:Connect(function(_, dt)
	if not State.Noclip then return end
	noclipAcc += dt
	if noclipAcc >= 0.08 then
		noclipAcc = 0
		applyNoclip(true)
	end
end))

-- ===================== FLY СИСТЕМА =====================
local flyVel, flyGyro
local function setFly(enabled)
	State.Fly = enabled
	local root = getRoot()
	local hum = getHum()

	if enabled then
		if not root or not hum then
			State.Fly = false
			return
		end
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

local function computeFlyVelocity(cam, hum)
	local vel = Vector3.zero
	local look = cam.CFrame.LookVector
	local right = cam.CFrame.RightVector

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

	if UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonA) then
		vel += Vector3.yAxis
	end
	if UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonB) then
		vel -= Vector3.yAxis
	end

	if vel.Magnitude > 0 then
		vel = vel.Unit * State.FlySpeed
	end
	return vel
end

-- ===================== ЛОКАЛЬНАЯ РЕГУЛИРОВКА РУК И ХВАТА =====================
local ARM_JOINT_NAMES = {
	RightShoulder = true,
	LeftShoulder = true,
	["Right Shoulder"] = true,
	["Left Shoulder"] = true,
}

local function isGunEquipped()
	local char = LocalPlayer.Character
	if not char then return false end
	for _, child in ipairs(char:GetChildren()) do
		if child:IsA("Tool") and child.Name == "Gun" then
			return true
		end
	end
	return false
end

local function getArmOffsetCFrame()
	return CFrame.new(HAND_ARM_POS_OFFSET) * CFrame.Angles(
		math.rad(HAND_ARM_ROT_DEG.X),
		math.rad(HAND_ARM_ROT_DEG.Y),
		math.rad(HAND_ARM_ROT_DEG.Z)
	)
end

local function getGripCFrame()
	local rotCF = CFrame.Angles(
		math.rad(GRIP_ROT_DEG.X),
		math.rad(GRIP_ROT_DEG.Y),
		math.rad(GRIP_ROT_DEG.Z)
	)
	return CFrame.new(GRIP_POS) * rotCF
end

local function applyLocalArmPose()
	local char = LocalPlayer.Character
	if not char then
		armPoseDirty = false
		return
	end

	local equipped = isGunEquipped()
	local active = State.ArmPoseEnabled and equipped
	local deltaCF = active and getArmOffsetCFrame() or CFrame.identity

	for _, desc in ipairs(char:GetDescendants()) do
		if desc:IsA("Motor6D") and ARM_JOINT_NAMES[desc.Name] then
			if not baseMotorC0[desc] then
				baseMotorC0[desc] = desc.C0
			end
			pcall(function()
				desc.C0 = baseMotorC0[desc] * deltaCF
			end)
		end
	end

	if equipped and State.ArmPoseEnabled then
		local gripCF = getGripCFrame()
		for _, child in ipairs(char:GetChildren()) do
			if child:IsA("Tool") and child.Name == "Gun" then
				pcall(function()
					child.Grip = gripCF
				end)
			end
		end
	end

	armPoseDirty = false
end

-- ===================== ПОДМЕНА МЕША И ТЕКСТУРЫ =====================
local function isObjectInsideOtherPlayer(obj)
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer then
			if plr.Character and obj:IsDescendantOf(plr.Character) then return true end
			local otherBackpack = plr:FindFirstChild("Backpack")
			if otherBackpack and obj:IsDescendantOf(otherBackpack) then return true end
		end
	end
	return false
end

local function isPartOrAttachmentInCharacter(inst, char)
	if not inst or not char then return false end
	if inst:IsA("Attachment") then return inst.Parent ~= nil and inst.Parent:IsDescendantOf(char) end
	if inst:IsA("BasePart") then return inst:IsDescendantOf(char) end
	return false
end

local function isWeldLinkedToCharacter(displayObj, char)
	if not displayObj or not char then return false end
	for _, desc in ipairs(displayObj:GetDescendants()) do
		if desc:IsA("RigidConstraint") then
			local a0, a1 = desc.Attachment0, desc.Attachment1
			if (isPartOrAttachmentInCharacter(a0, char) and a1 and a1:IsDescendantOf(displayObj))
				or (isPartOrAttachmentInCharacter(a1, char) and a0 and a0:IsDescendantOf(displayObj)) then
				return true
			end
		elseif desc:IsA("Weld") or desc:IsA("WeldConstraint") or desc:IsA("Motor6D") then
			local p0, p1 = desc.Part0, desc.Part1
			if (isPartOrAttachmentInCharacter(p0, char) and p1 and p1:IsDescendantOf(displayObj))
				or (isPartOrAttachmentInCharacter(p1, char) and p0 and p0:IsDescendantOf(displayObj)) then
				return true
			end
		end
	end

	local searchRoot = displayObj.Parent
	if searchRoot and searchRoot ~= workspace then
		for _, desc in ipairs(searchRoot:GetDescendants()) do
			if desc:IsA("RigidConstraint") then
				local a0, a1 = desc.Attachment0, desc.Attachment1
				local touchesDisplay = (a0 and a0:IsDescendantOf(displayObj)) or (a1 and a1:IsDescendantOf(displayObj))
				local touchesChar = isPartOrAttachmentInCharacter(a0, char) or isPartOrAttachmentInCharacter(a1, char)
				if touchesDisplay and touchesChar then return true end
			elseif desc:IsA("Weld") or desc:IsA("WeldConstraint") or desc:IsA("Motor6D") then
				local p0, p1 = desc.Part0, desc.Part1
				local touchesDisplay = (p0 and p0:IsDescendantOf(displayObj)) or (p1 and p1:IsDescendantOf(displayObj))
				local touchesChar = isPartOrAttachmentInCharacter(p0, char) or isPartOrAttachmentInCharacter(p1, char)
				if touchesDisplay and touchesChar then return true end
			end
		end
	end
	return false
end

local function isMyGunDisplay(obj)
	if not obj or not obj.Parent or obj.Name ~= "GunDisplay" then return false end
	if isObjectInsideOtherPlayer(obj) then return false end
	local char = LocalPlayer.Character
	if not char or not char.Parent then return false end
	if not isWeldLinkedToCharacter(obj, char) then return false end
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer and plr.Character and isWeldLinkedToCharacter(obj, plr.Character) then
			return false
		end
	end
	return true
end

local function getHandMeshTransformCFrame()
	return CFrame.new(HAND_MESH_OFFSET) * CFrame.Angles(
		math.rad(HAND_MESH_ROT_DEG.X),
		math.rad(HAND_MESH_ROT_DEG.Y),
		math.rad(HAND_MESH_ROT_DEG.Z)
	)
end

local function applyGripToTool(tool)
	if tool and tool:IsA("Tool") then
		local desiredGrip = getGripCFrame()
		pcall(function()
			if (tool.Grip.Position - desiredGrip.Position).Magnitude > 0.001 then
				tool.Grip = desiredGrip
			end
		end)
	end
end

local function applyHandJointOffset(parentPart, handCF)
	if not parentPart or not parentPart:IsA("BasePart") then return end
	for _, child in ipairs(parentPart:GetChildren()) do
		if child:IsA("Weld") or child:IsA("Motor6D") then
			if child.Part1 == parentPart then child.C1 = handCF:Inverse()
			elseif child.Part0 == parentPart then child.C0 = handCF end
		elseif child:IsA("WeldConstraint") then
			local part0 = child.Part0
			if part0 and part0:IsA("BasePart") then parentPart.CFrame = part0.CFrame * handCF end
		end
	end
end

local function applyMeshPartScaleSafe(meshPart, scaleVec)
	if not meshPart or not meshPart:IsA("MeshPart") then return end
	if not meshPartBaseSizes[meshPart] then meshPartBaseSizes[meshPart] = meshPart.Size end
	local baseSize = meshPartBaseSizes[meshPart]
	meshPart.Size = Vector3.new(
		math.max(0.01, baseSize.X * scaleVec.X),
		math.max(0.01, baseSize.Y * scaleVec.Y),
		math.max(0.01, baseSize.Z * scaleVec.Z)
	)
end

local function setHandMeshAndTextureSafe(obj)
	if not State.MeshSwap then return end
	local handCF = getHandMeshTransformCFrame()
	pcall(function()
		if obj:IsA("SpecialMesh") then
			obj.MeshId = TARGET_MESH_ID
			obj.TextureId = TARGET_TEXTURE_ID
			obj.Offset = HAND_MESH_OFFSET
			obj.Scale = HAND_MESH_SCALE
			applyHandJointOffset(obj.Parent, handCF)
		elseif obj:IsA("MeshPart") then
			obj.MeshId = TARGET_MESH_ID
			obj.TextureId = TARGET_TEXTURE_ID
			applyMeshPartScaleSafe(obj, HAND_MESH_SCALE)
			applyHandJointOffset(obj, handCF)
		end
	end)
end

local function getDisplayFixedCFrame()
	return CFrame.new(DISPLAY_POS_OFFSET) * CFrame.Angles(
		math.rad(DISPLAY_ROT_DEG.X),
		math.rad(DISPLAY_ROT_DEG.Y),
		math.rad(DISPLAY_ROT_DEG.Z)
	)
end

local function applyDisplayImmediate(displayObj)
	if not State.MeshSwap or not displayObj or not isMyGunDisplay(displayObj) then return end
	local fixedCF = getDisplayFixedCFrame()
	local mainPart = displayObj:IsA("BasePart") and displayObj
		or (displayObj:IsA("Model") and (displayObj.PrimaryPart or displayObj:FindFirstChildWhichIsA("BasePart", true)))
		or displayObj:FindFirstChildWhichIsA("BasePart", true)

	pcall(function()
		for _, desc in ipairs(displayObj:GetDescendants()) do
			if desc:IsA("SpecialMesh") then
				desc.MeshId = TARGET_MESH_ID
				desc.TextureId = TARGET_TEXTURE_ID
				desc.Offset = DISPLAY_POS_OFFSET
				desc.Scale = HAND_MESH_SCALE
			elseif desc:IsA("MeshPart") then
				desc.MeshId = TARGET_MESH_ID
				desc.TextureId = TARGET_TEXTURE_ID
				applyMeshPartScaleSafe(desc, HAND_MESH_SCALE)
			elseif desc:IsA("Attachment") and mainPart and desc.Parent == mainPart then
				desc.CFrame = fixedCF
			elseif desc:IsA("Weld") or desc:IsA("Motor6D") then
				if desc.Part1 == mainPart then desc.C1 = fixedCF:Inverse()
				elseif desc.Part0 == mainPart then desc.C0 = fixedCF end
			end
		end
	end)
end

local function refreshAllMyGunDisplays()
	if not State.MeshSwap then return end
	local containers = {
		LocalPlayer.Character,
		LocalPlayer:FindFirstChild("Backpack"),
		workspace:FindFirstChild("WeaponDisplays"),
	}
	for _, container in ipairs(containers) do
		if container then
			for _, obj in ipairs(container:GetDescendants()) do
				if obj.Name == "GunDisplay" and isMyGunDisplay(obj) then applyDisplayImmediate(obj) end
			end
		end
	end
end

local function applyMeshToTarget(root)
	if not State.MeshSwap or not root then return end
	if root:IsA("Tool") then applyGripToTool(root)
	elseif root.Name == "GunDisplay" then applyDisplayImmediate(root); return end
	setHandMeshAndTextureSafe(root)
	for _, desc in ipairs(root:GetDescendants()) do
		if desc:IsA("SpecialMesh") or desc:IsA("MeshPart") then setHandMeshAndTextureSafe(desc) end
	end
end

local function applyGunAndDisplayMods(gunTool)
	if not State.MeshSwap then return end
	refreshAllMyGunDisplays()
	if gunTool and gunTool:IsA("Tool") then applyMeshToTarget(gunTool) end
end

local function refreshEquippedHandGunMesh()
	if not State.MeshSwap then meshDirtyFlag = false; return end
	refreshAllMyGunDisplays()
	local char = LocalPlayer.Character
	if not char then return end
	for _, child in ipairs(char:GetChildren()) do
		if child:IsA("Tool") and child.Name == "Gun" then applyMeshToTarget(child) end
	end
	meshDirtyFlag = false
end

local playedGunEquipSound = setmetatable({}, { __mode = "k" })
local lastEquipSoundTick = 0
local activeEquipSound = nil
local lastEquipTime = 0

local function stopActiveEquipSound()
	if activeEquipSound then
		pcall(function() activeEquipSound:Stop(); activeEquipSound:Destroy() end)
		activeEquipSound = nil
	end
end

local function playGunEquipSound(gunTool)
	if not gunTool or not gunTool:IsA("Tool") or playedGunEquipSound[gunTool] then return end
	local now = os.clock()
	if (now - lastEquipSoundTick) < EQUIP_SOUND_COOLDOWN then return end
	lastEquipSoundTick = now
	playedGunEquipSound[gunTool] = true

	local ancestryConn
	ancestryConn = gunTool.AncestryChanged:Connect(function(_, parent)
		if parent ~= LocalPlayer.Character then
			playedGunEquipSound[gunTool] = nil
			if ancestryConn then ancestryConn:Disconnect(); ancestryConn = nil end
		end
	end)

	stopActiveEquipSound()
	local sound = Instance.new("Sound")
	sound.Name = "GunEquipSound"; sound.SoundId = EQUIP_SOUND_ID; sound.Volume = EQUIP_SOUND_VOLUME; sound.Parent = SoundService
	activeEquipSound = sound
	sound.Ended:Connect(function()
		if activeEquipSound == sound then activeEquipSound = nil end
		pcall(function() sound:Destroy() end)
	end)
	pcall(function() sound:Play() end)
	task.delay(4, function()
		if sound and sound.Parent then
			if activeEquipSound == sound then activeEquipSound = nil end
			pcall(function() sound:Stop(); sound:Destroy() end)
		end
	end)
end

local myCharConns = {}
local function clearMyCharConns()
	for _, c in ipairs(myCharConns) do c:Disconnect() end
	table.clear(myCharConns)
end

local function hookCharacterAll(character)
	clearMyCharConns()
	if not character then return end
	armPoseDirty = true
	task.defer(applyLocalArmPose)

	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("Tool") and child.Name == "Gun" then
			lastEquipTime = os.clock(); playGunEquipSound(child); applyGunAndDisplayMods(child); armPoseDirty = true; applyLocalArmPose()
		elseif child.Name == "GunDisplay" and isMyGunDisplay(child) then
			applyDisplayImmediate(child)
		end
	end

	table.insert(myCharConns, character.ChildAdded:Connect(function(child)
		if child:IsA("Tool") and child.Name == "Gun" then
			lastEquipTime = os.clock(); playGunEquipSound(child); applyGunAndDisplayMods(child); armPoseDirty = true; applyLocalArmPose()
		elseif child.Name == "GunDisplay" and isMyGunDisplay(child) then
			applyDisplayImmediate(child)
		end
	end))

	table.insert(myCharConns, character.ChildRemoved:Connect(function(child)
		if child:IsA("Tool") and child.Name == "Gun" then
			armPoseDirty = true; task.defer(applyLocalArmPose)
		end
	end))
end

if LocalPlayer.Character then hookCharacterAll(LocalPlayer.Character) end
addConn(LocalPlayer.CharacterAdded:Connect(function(char)
	hookCharacterAll(char); meshDirtyFlag = true; armPoseDirty = true; task.defer(refreshAllMyGunDisplays)
end))

do
	local backpack = LocalPlayer:FindFirstChild("Backpack") or LocalPlayer:WaitForChild("Backpack", 10)
	if backpack then
		addConn(backpack.DescendantAdded:Connect(function(desc)
			if State.MeshSwap and ((desc.Name == "GunDisplay" and isMyGunDisplay(desc))
				or (desc.Parent and desc.Parent.Name == "GunDisplay" and isMyGunDisplay(desc.Parent))) then
				meshDirtyFlag = true
			end
		end))
	end
	local weaponDisplays = workspace:FindFirstChild("WeaponDisplays")
	if weaponDisplays then
		addConn(weaponDisplays.DescendantAdded:Connect(function(desc)
			if State.MeshSwap and ((desc.Name == "GunDisplay" and isMyGunDisplay(desc))
				or (desc.Parent and desc.Parent.Name == "GunDisplay" and isMyGunDisplay(desc.Parent))) then
				meshDirtyFlag = true
			end
		end))
	end
end

-- ===================== ДАННЫЕ РАУНДА + AUTO GRAB + SHOOT MURDERER =====================
local playerRoundData = {}

local function normalizeRole(role)
	if type(role) == "string" then return string.lower(role) end
	return role
end

local function isMurdererRole(role)
	local r = normalizeRole(role)
	return r == "murderer" or r == "murder" or r == "killer"
end

local function isDeadEntry(entry)
	if type(entry) ~= "table" then return false end
	return entry.Dead == true or entry.IsDead == true or entry.Eliminated == true
end

local function getLocalPlayerRoundEntry()
	local byName = playerRoundData[LocalPlayer.Name]
	if type(byName) == "table" then return byName end
	for _, entry in pairs(playerRoundData) do
		if type(entry) == "table" then
			if entry.Player == LocalPlayer or entry.UserId == LocalPlayer.UserId or entry.PlayerName == LocalPlayer.Name then
				return entry
			end
		end
	end
	return nil
end

local function isCharacterAliveAndValid(char)
	if not char or not char.Parent then return false end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then return false end
	local root = char:FindFirstChild("HumanoidRootPart")
		or char:FindFirstChild("LowerTorso")
		or char:FindFirstChild("UpperTorso")
		or char:FindFirstChild("Torso")
	return root ~= nil and root.Parent ~= nil
end

local function hasActiveRoundRoleAndAlive()
	if not isCharacterAliveAndValid(LocalPlayer.Character) then return false end
	local entry = getLocalPlayerRoundEntry()
	if type(entry) ~= "table" or isDeadEntry(entry) then return false end
	local role = entry.Role
	if type(role) == "string" then
		local trimmed = string.match(string.lower(role), "^%s*(.-)%s*$")
		if not trimmed or trimmed == "" or trimmed == "none" or trimmed == "spectator" or trimmed == "lobby" then
			return false
		end
		return true
	end
	return role ~= nil and role ~= false
end

local function upsertPlayerEntry(keyOrPlayer, data)
	if type(data) ~= "table" then return end
	local targetPlayer, keyName = nil, nil

	if typeof(keyOrPlayer) == "Instance" and keyOrPlayer:IsA("Player") then
		targetPlayer = keyOrPlayer; keyName = keyOrPlayer.Name
	elseif type(keyOrPlayer) == "number" then
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr.UserId == keyOrPlayer then targetPlayer = plr; keyName = plr.Name; break end
		end
	elseif type(keyOrPlayer) == "string" then
		keyName = keyOrPlayer; targetPlayer = Players:FindFirstChild(keyOrPlayer)
	end

	if not targetPlayer then
		if type(data.UserId) == "number" then
			for _, plr in ipairs(Players:GetPlayers()) do
				if plr.UserId == data.UserId then targetPlayer = plr; break end
			end
		end
		if not targetPlayer and type(data.PlayerName) == "string" then targetPlayer = Players:FindFirstChild(data.PlayerName) end
		if not targetPlayer and type(data.Name) == "string" then targetPlayer = Players:FindFirstChild(data.Name) end
	end

	if targetPlayer then keyName = targetPlayer.Name end
	if not keyName or keyName == "" then return end

	local existing = playerRoundData[keyName] or {}
	for k, v in pairs(data) do existing[k] = v end
	if targetPlayer then
		existing.Player = targetPlayer
		existing.PlayerName = existing.PlayerName or targetPlayer.Name
		existing.UserId = existing.UserId or targetPlayer.UserId
	end
	playerRoundData[keyName] = existing
end

local function processPlayerDataPayload(payload)
	if type(payload) ~= "table" then return end
	if payload.Role ~= nil or payload.role ~= nil or payload.Dead ~= nil or payload.PlayerName ~= nil or payload.UserId ~= nil then
		local merged = table.clone(payload)
		if merged.Role == nil and merged.role ~= nil then merged.Role = merged.role end
		upsertPlayerEntry(merged.PlayerName or merged.Name or merged.UserId, merged)
		return
	end
	for key, entry in pairs(payload) do
		if type(entry) == "table" then
			local merged = table.clone(entry)
			if merged.Role == nil and merged.role ~= nil then merged.Role = merged.role end
			upsertPlayerEntry(key, merged)
		end
	end
end

task.spawn(function()
	local remotesFolder = ReplicatedStorage:WaitForChild("Remotes", 15)
	local gameplayFolder = remotesFolder and remotesFolder:WaitForChild("Gameplay", 15)
	local playerDataChanged = gameplayFolder and gameplayFolder:WaitForChild("PlayerDataChanged", 15)
	if playerDataChanged and playerDataChanged:IsA("RemoteEvent") then
		playerDataChanged.OnClientEvent:Connect(function(...)
			local args = { ... }
			if #args == 1 and type(args[1]) == "table" then
				processPlayerDataPayload(args[1])
			elseif #args >= 2 and type(args[2]) == "table" then
				local merged = table.clone(args[2])
				if merged.Role == nil and merged.role ~= nil then merged.Role = merged.role end
				if type(args[1]) == "string" and not merged.PlayerName then merged.PlayerName = args[1]
				elseif type(args[1]) == "number" and not merged.UserId then merged.UserId = args[1] end
				upsertPlayerEntry(args[1], merged)
			else
				for _, item in ipairs(args) do
					if type(item) == "table" then processPlayerDataPayload(item) end
				end
			end
		end)
	end
end)

local function isPlayerCharacterRoot(container)
	if not container then return false end
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Character and (container == plr.Character or container:IsDescendantOf(plr.Character)) then return true end
	end
	return false
end

local function isLikelyMapContainer(inst)
	if not inst or not inst.Parent or inst.Parent ~= workspace then return false end
	if not inst:IsA("Model") and not inst:IsA("Folder") then return false end
	local lower = string.lower(inst.Name)
	if lower == "camera" or lower == "terrain" or lower == "weapondisplays" or lower == "debris" then return false end
	return not isPlayerCharacterRoot(inst)
end

local function isMapGunDropBasePart(obj)
	if not obj or not obj.Parent or not obj:IsA("BasePart") or obj.Name ~= "GunDrop" then return false end
	local topAncestor = obj
	while topAncestor.Parent and topAncestor.Parent ~= workspace do topAncestor = topAncestor.Parent end
	return isLikelyMapContainer(topAncestor)
end

local function findMapGunDrop()
	for _, child in ipairs(workspace:GetChildren()) do
		if isLikelyMapContainer(child) then
			local directDrop = child:FindFirstChild("GunDrop")
			if directDrop and directDrop:IsA("BasePart") then return directDrop end
			for _, desc in ipairs(child:GetDescendants()) do
				if desc:IsA("BasePart") and desc.Name == "GunDrop" then return desc end
			end
		end
	end
	return nil
end

local function playerAlreadyHasGun()
	local char = LocalPlayer.Character
	if char and char:FindFirstChild("Gun") then return true end
	local backpack = LocalPlayer:FindFirstChild("Backpack")
	if backpack and backpack:FindFirstChild("Gun") then return true end
	return false
end

local function teleportRootToCFrame(root, targetCF, zeroVel)
	if not root or not root.Parent then return end
	if zeroVel then
		pcall(function()
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
		end)
	end
	root.CFrame = targetCF
end

local function grabGunDropHalfFrame(dropPart)
	if isGrabbingDrop or not dropPart or not dropPart.Parent or not dropPart:IsA("BasePart") then return end
	if not hasActiveRoundRoleAndAlive() or playerAlreadyHasGun() then return end
	local root = getRoot()
	if not root then return end

	local attempts = dropAttemptCounts[dropPart] or 0
	if attempts >= AUTO_GRAB_CONFIG.MaxAttemptsPerDrop then return end
	local now = os.clock()
	if (now - lastGrabAttemptTime) < AUTO_GRAB_CONFIG.GrabCooldown then return end

	isGrabbingDrop = true
	lastGrabAttemptTime = now
	dropAttemptCounts[dropPart] = attempts + 1

	local savedCF = root.CFrame
	local savedLinVel = root.AssemblyLinearVelocity
	local savedAngVel = root.AssemblyAngularVelocity

	teleportRootToCFrame(root, dropPart.CFrame * CFrame.new(0, 0.5, 0), true)

	local elapsed = 0
	while elapsed < AUTO_GRAB_CONFIG.ReturnDelay do
		if playerAlreadyHasGun() or not hasActiveRoundRoleAndAlive() or not dropPart.Parent then break end
		elapsed = elapsed + RunService.RenderStepped:Wait()
	end

	local returnRoot = getRoot()
	if returnRoot then
		teleportRootToCFrame(returnRoot, savedCF, false)
		pcall(function()
			returnRoot.AssemblyLinearVelocity = savedLinVel
			returnRoot.AssemblyAngularVelocity = savedAngVel
		end)
	end

	isGrabbingDrop = false
end

addConn(workspace.DescendantAdded:Connect(function(desc)
	if State.AutoGrab and desc:IsA("BasePart") and desc.Name == "GunDrop" then
		task.defer(function()
			if isMapGunDropBasePart(desc) then grabGunDropHalfFrame(desc) end
		end)
	end
end))

task.spawn(function()
	while true do
		task.wait(AUTO_GRAB_CONFIG.ScanInterval)
		if State.AutoGrab and not isGrabbingDrop and not playerAlreadyHasGun() and hasActiveRoundRoleAndAlive() then
			local dropPart = findMapGunDrop()
			if dropPart then grabGunDropHalfFrame(dropPart) end
		end
	end
end)

local function playerHasKnife(plr)
	if not plr then return false end
	if plr.Character and plr.Character:FindFirstChild("Knife") then return true end
	local backpack = plr:FindFirstChild("Backpack")
	if backpack and backpack:FindFirstChild("Knife") then return true end
	return false
end

local cachedMurdererChar = nil
local cachedMurdererTime = 0

local function getLiveMurdererCharacter()
	local now = os.clock()
	if cachedMurdererChar and (now - cachedMurdererTime) < 0.08 and isCharacterAliveAndValid(cachedMurdererChar) then
		return cachedMurdererChar
	end

	for plrName, entry in pairs(playerRoundData) do
		if type(entry) == "table" and isMurdererRole(entry.Role) and not isDeadEntry(entry) then
			local plr = entry.Player
			if not plr and type(entry.UserId) == "number" then
				for _, p in ipairs(Players:GetPlayers()) do
					if p.UserId == entry.UserId then plr = p; break end
				end
			end
			if not plr then plr = Players:FindFirstChild(entry.PlayerName or plrName) end
			if plr and plr ~= LocalPlayer and isCharacterAliveAndValid(plr.Character) then
				cachedMurdererChar = plr.Character; cachedMurdererTime = now; return plr.Character
			end
		end
	end

	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer and isCharacterAliveAndValid(plr.Character) and playerHasKnife(plr) then
			cachedMurdererChar = plr.Character; cachedMurdererTime = now; return plr.Character
		end
	end

	cachedMurdererChar = nil
	return nil
end

local function getMurdererLowerTorsoPart(murdererChar)
	if not isCharacterAliveAndValid(murdererChar) then return nil end
	return murdererChar:FindFirstChild("LowerTorso")
		or murdererChar:FindFirstChild("Torso")
		or murdererChar:FindFirstChild("HumanoidRootPart")
		or murdererChar:FindFirstChild("UpperTorso")
end

local function getHumanoidJumpSpeed(humanoid)
	if not humanoid then return 50 end
	if humanoid.UseJumpPower then return math.max(0, humanoid.JumpPower) end
	return math.sqrt(2 * math.max(0, workspace.Gravity) * math.max(0, humanoid.JumpHeight))
end

local function isHumanoidAirborneState(humanoid)
	if not humanoid then return false end
	local state = humanoid:GetState()
	return state == Enum.HumanoidStateType.Jumping
		or state == Enum.HumanoidStateType.Freefall
		or state == Enum.HumanoidStateType.Flying
end

local trackedMotionPartNames = {
	"LowerTorso", "UpperTorso", "Torso", "Head", "HumanoidRootPart",
	"LeftUpperArm", "RightUpperArm", "LeftUpperLeg", "RightUpperLeg",
}

local function clampPointStrictlyInsidePart(part, worldPos, marginFactor)
	if not part or not part:IsA("BasePart") or not part.Parent then return worldPos end
	local factor = math.clamp(marginFactor or 0.36, 0.05, 0.45)
	local localPt = part.CFrame:PointToObjectSpace(worldPos)
	local boundX = math.max(0.03, part.Size.X * factor)
	local boundY = math.max(0.03, part.Size.Y * factor)
	local boundZ = math.max(0.03, part.Size.Z * factor)
	return part.CFrame:PointToWorldSpace(Vector3.new(
		math.clamp(localPt.X, -boundX, boundX),
		math.clamp(localPt.Y, -boundY, boundY),
		math.clamp(localPt.Z, -boundZ, boundZ)
	))
end

local function getLowerTorsoInteriorOrigin(murdererChar)
	local lowerTorso = getMurdererLowerTorsoPart(murdererChar)
	if not lowerTorso or not lowerTorso:IsA("BasePart") or not lowerTorso.Parent then return nil, nil end
	local maxHalfY = math.max(0.03, lowerTorso.Size.Y * 0.40)
	local bottomInsideLocal = Vector3.new(0, math.clamp(-lowerTorso.Size.Y * 0.35, -maxHalfY, maxHalfY), 0)
	return clampPointStrictlyInsidePart(lowerTorso, lowerTorso.CFrame:PointToWorldSpace(bottomInsideLocal), 0.40), lowerTorso
end

local function getPointStrictlyInsideChosenPart(part, preferredWorldPos, marginFactor)
	if not part or not part:IsA("BasePart") or not part.Parent then return nil end
	return clampPointStrictlyInsidePart(part, preferredWorldPos or part.Position, marginFactor or 0.36)
end

local cachedBodyParts, cachedBodyChar, cachedBodyTime = {}, nil, 0

local function getLiveBodyParts(char)
	if not isCharacterAliveAndValid(char) then return {} end
	local now = os.clock()
	if cachedBodyChar == char and (now - cachedBodyTime) < 0.25 and #cachedBodyParts > 0 then
		local validList = {}
		for _, p in ipairs(cachedBodyParts) do
			if p and p.Parent then table.insert(validList, p) end
		end
		if #validList > 0 then return validList end
	end

	local list = {}
	local priorityNames = {
		LowerTorso = 1, UpperTorso = 2, Torso = 2, Head = 3, HumanoidRootPart = 4,
		LeftUpperArm = 5, RightUpperArm = 5, LeftUpperLeg = 6, RightUpperLeg = 6,
	}
	for name, _ in pairs(priorityNames) do
		local obj = char:FindFirstChild(name)
		if obj and obj:IsA("BasePart") and obj.Parent and obj.Size.Magnitude > 0.01 then table.insert(list, obj) end
	end
	table.sort(list, function(a, b) return (priorityNames[a.Name] or 10) < (priorityNames[b.Name] or 10) end)
	cachedBodyChar = char; cachedBodyTime = now; cachedBodyParts = list
	return list
end

local function isMapCollisionPart(hitPart, murdererChar)
	if not hitPart or not hitPart:IsA("BasePart") or not hitPart.CanCollide then return false end
	if hitPart.Transparency >= 0.95 then return false end
	if murdererChar and hitPart:IsDescendantOf(murdererChar) then return false end
	if LocalPlayer.Character and hitPart:IsDescendantOf(LocalPlayer.Character) then return false end
	local model = hitPart:FindFirstAncestorOfClass("Model")
	if model and Players:GetPlayerFromCharacter(model) then return false end
	return true
end

local function buildExcludeList(murdererChar)
	local excludeList = {}
	if murdererChar then table.insert(excludeList, murdererChar) end
	if LocalPlayer.Character then table.insert(excludeList, LocalPlayer.Character) end
	return excludeList
end

local function isPointIntersectingMap(worldPos, murdererChar, probeRadius, excludeList)
	if not worldPos then return true end
	local overlapParams = OverlapParams.new()
	overlapParams.FilterType = Enum.RaycastFilterType.Exclude
	overlapParams.FilterDescendantsInstances = excludeList or buildExcludeList(murdererChar)
	for _, hitPart in ipairs(workspace:GetPartBoundsInRadius(worldPos, math.max(0.04, probeRadius or 0.14), overlapParams)) do
		if isMapCollisionPart(hitPart, murdererChar) then return true end
	end
	return false
end

local function isPathClearFromMap(originPos, targetPos, murdererChar, excludeList)
	if not originPos or not targetPos then return false end
	local excl = excludeList or buildExcludeList(murdererChar)
	if isPointIntersectingMap(targetPos, murdererChar, 0.12, excl) then return false end
	local delta = targetPos - originPos
	local dist = delta.Magnitude
	if dist < 0.05 then return true end
	if dist > AIM_CONFIG.MaxShotDistance then return false end

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = excl
	local result = workspace:Raycast(originPos, delta, rayParams)
	if result and result.Instance and isMapCollisionPart(result.Instance, murdererChar) then return false end
	return true
end

local function getFullTargetMotionVector(part, fallbackRootVel, humanoid)
	local now = os.clock()
	local baseVel = Vector3.zero
	if part and part:IsA("BasePart") then
		local hist = partVelocityHistory[part]
		local instVel = part.AssemblyLinearVelocity
		if hist and hist.vel and hist.vel.Magnitude > instVel.Magnitude then
			baseVel = instVel:Lerp(hist.vel, 0.55)
		else
			baseVel = instVel
		end
	end
	if baseVel.Magnitude < 0.05 and fallbackRootVel then baseVel = fallbackRootVel end

	local moveSpeedFromHum = humanoid and math.max(0, humanoid.WalkSpeed) or 16
	local airborne = isHumanoidAirborneState(humanoid) or (math.abs(baseVel.Y) > 1.5)
	local horizVel = Vector3.new(baseVel.X, 0, baseVel.Z)

	if targetMotionState.char and targetMotionState.lastHorizDir.Magnitude > 0.1 then
		local dir = targetMotionState.lastHorizDir
		if airborne then
			local speedMag = math.max(horizVel.Magnitude, moveSpeedFromHum * 0.85)
			local cappedSpeed = math.min(speedMag, math.max(moveSpeedFromHum * 1.65, 28))
			local blendedDir = horizVel.Magnitude > 0.25 and horizVel.Unit:Lerp(dir, 0.35).Unit or dir
			horizVel = blendedDir * cappedSpeed
		elseif horizVel.Magnitude > 0.05 then
			horizVel = horizVel.Unit * math.min(horizVel.Magnitude, math.max(moveSpeedFromHum * 1.45, 24))
		end
	elseif horizVel.Magnitude > 0.05 then
		local cap = airborne and math.max(moveSpeedFromHum * 1.65, 28) or math.max(moveSpeedFromHum * 1.45, 24)
		horizVel = horizVel.Unit * math.min(horizVel.Magnitude, cap)
	end

	local vy = baseVel.Y
	local jumpSpeed = getHumanoidJumpSpeed(humanoid)
	local groundedRecently = (now - targetMotionState.lastGroundedTime) <= AIM_CONFIG.InstantJumpLookahead
	local justJumped = (now - targetMotionState.lastJumpTick) <= 0.14

	if justJumped and vy < targetMotionState.lastJumpVy * 0.85 then
		vy = math.max(vy, targetMotionState.lastJumpVy)
	elseif groundedRecently and vy >= -0.5 and vy < jumpSpeed * 0.45 and horizVel.Magnitude > 2.0 then
		vy = vy + jumpSpeed * 0.35
	end
	if vy > 1.2 then vy = vy * AIM_CONFIG.JumpVelocityBoost end

	local blend = AIM_CONFIG.MoveVelocityBlend
	if vy < -1.5 then blend = AIM_CONFIG.FallShiftBlend
	elseif airborne then blend = AIM_CONFIG.AirMoveBlend end

	return Vector3.new(horizVel.X, vy, horizVel.Z), vy, blend, airborne
end

local function solveInterceptLeadTime(relPos, motionVel, bulletSpeed)
	local speed = math.max(50, bulletSpeed)
	local a = motionVel:Dot(motionVel) - speed * speed
	local b = 2 * relPos:Dot(motionVel)
	local c = relPos:Dot(relPos)

	local t = nil
	if math.abs(a) < 1e-4 then
		if math.abs(b) > 1e-4 then
			local linearT = -c / b
			if linearT > 0 then t = linearT end
		end
	else
		local disc = b * b - 4 * a * c
		if disc >= 0 then
			local sqrtDisc = math.sqrt(disc)
			local t1 = (-b - sqrtDisc) / (2 * a)
			local t2 = (-b + sqrtDisc) / (2 * a)
			if t1 > 0 and t2 > 0 then t = math.min(t1, t2)
			elseif t1 > 0 then t = t1
			elseif t2 > 0 then t = t2 end
		end
	end

	local ping = 0.05
	pcall(function() ping = math.clamp(LocalPlayer:GetNetworkPing(), 0.01, 0.25) end)
	return math.clamp((t or (relPos.Magnitude / speed)) + ping * 0.65, AIM_CONFIG.MinLeadTime, AIM_CONFIG.MaxLeadTime)
end

local function computeJumpAndGravityVerticalY(baseY, vy, leadTime, gravity)
	local g = math.max(0, gravity or workspace.Gravity) * AIM_CONFIG.GravityInfluence
	if vy > 1.2 then
		local dy = vy * leadTime - 0.5 * g * (leadTime * leadTime)
		return baseY + math.clamp(dy, -1.2, math.max(AIM_CONFIG.JumpUpLimit, vy * math.min(leadTime, 0.20)))
	elseif vy < -1.2 then
		local fallSpeed = math.abs(vy)
		local dy = vy * leadTime - 0.5 * g * (leadTime * leadTime)
		return baseY + math.clamp(dy, -math.max(AIM_CONFIG.FallDownLimit, (fallSpeed + g * leadTime) * math.min(leadTime, 0.22)), 0.8)
	end
	return baseY + math.clamp(vy * leadTime - 0.30 * g * (leadTime * leadTime), -0.85, 0.75)
end

local function getCandidatePointsForPart(part)
	local cf = part.CFrame
	local hx = math.max(part.Size.X * 0.36, 0.05)
	local hy = math.max(part.Size.Y * 0.36, 0.05)
	local hz = math.max(part.Size.Z * 0.36, 0.05)
	return {
		cf.Position,
		cf:PointToWorldSpace(Vector3.new(0, hy, 0)),
		cf:PointToWorldSpace(Vector3.new(0, -hy, 0)),
		cf:PointToWorldSpace(Vector3.new(hx, 0, 0)),
		cf:PointToWorldSpace(Vector3.new(-hx, 0, 0)),
		cf:PointToWorldSpace(Vector3.new(0, 0, hz)),
		cf:PointToWorldSpace(Vector3.new(0, 0, -hz)),
	}
end

local function computeEndpointVelocityTarget(part, baseWorldPos, motionVel, vy, originPos, marginFactor, blendWeight)
	local relPos = baseWorldPos - originPos
	local leadTime = solveInterceptLeadTime(relPos, motionVel, AIM_CONFIG.BulletSpeed)
	local predX = baseWorldPos.X + motionVel.X * leadTime
	local predZ = baseWorldPos.Z + motionVel.Z * leadTime
	local predY = computeJumpAndGravityVerticalY(baseWorldPos.Y, vy, leadTime, workspace.Gravity)
	local shiftedPoint = baseWorldPos + (Vector3.new(predX, predY, predZ) - baseWorldPos) * (blendWeight or AIM_CONFIG.MoveVelocityBlend)
	return clampPointStrictlyInsidePart(part, shiftedPoint, marginFactor or 0.36)
end

local function evaluatePartAgainstMapCollision(part, motionVel, vy, defaultOriginPos, murdererChar, marginFactor, blendWeight, excludeList)
	local hasClear, hasBlocked, bestClearTarget = false, false, nil
	for _, rawPt in ipairs(getCandidatePointsForPart(part)) do
		local insidePt = clampPointStrictlyInsidePart(part, rawPt, marginFactor)
		if isPointIntersectingMap(insidePt, murdererChar, 0.14, excludeList) then
			hasBlocked = true
		else
			hasClear = true
			local endTarget = computeEndpointVelocityTarget(part, insidePt, motionVel, vy, defaultOriginPos, marginFactor, blendWeight)
			if not bestClearTarget and not isPointIntersectingMap(endTarget, murdererChar, 0.12, excludeList) and isPathClearFromMap(defaultOriginPos, endTarget, murdererChar, excludeList) then
				bestClearTarget = endTarget
			elseif not bestClearTarget and not isPointIntersectingMap(insidePt, murdererChar, 0.12, excludeList) then
				bestClearTarget = insidePt
			end
		end
	end
	return hasClear, hasBlocked, bestClearTarget
end

local function pickBestShotPositions(murdererChar)
	local defaultOriginPos, lowerTorsoPart = getLowerTorsoInteriorOrigin(murdererChar)
	if not defaultOriginPos or not isCharacterAliveAndValid(murdererChar) then return nil, nil end

	local humanoid = murdererChar:FindFirstChildOfClass("Humanoid")
	local rootPart = murdererChar:FindFirstChild("HumanoidRootPart") or lowerTorsoPart
	local rootVel = (rootPart and rootPart:IsA("BasePart")) and rootPart.AssemblyLinearVelocity or Vector3.zero
	local candidates = getLiveBodyParts(murdererChar)
	local excludeList = buildExcludeList(murdererChar)
	local completelyBlockedParts = {}

	for _, part in ipairs(candidates) do
		if part and part.Parent and part:IsA("BasePart") then
			local motionVel, vy, partBlend = getFullTargetMotionVector(part, rootVel, humanoid)
			local hasClear, hasBlocked, bestClearTarget = evaluatePartAgainstMapCollision(
				part, motionVel, vy, defaultOriginPos, murdererChar, 0.36, partBlend, excludeList
			)
			if hasClear and bestClearTarget then return defaultOriginPos, bestClearTarget
			elseif not hasClear and hasBlocked then table.insert(completelyBlockedParts, part) end
		end
	end

	for _, part in ipairs(candidates) do
		if part and part.Parent and part:IsA("BasePart") then
			local motionVel, vy, partBlend = getFullTargetMotionVector(part, rootVel, humanoid)
			local insideTarget = clampPointStrictlyInsidePart(part, part.Position, 0.34)
			local chosenOrigin = getPointStrictlyInsideChosenPart(part, insideTarget, 0.36)
			local chosenTarget = computeEndpointVelocityTarget(
				part, insideTarget, motionVel, vy, chosenOrigin or defaultOriginPos, 0.30, math.min(0.95, partBlend * 0.85)
			)
			if chosenOrigin and chosenTarget then return chosenOrigin, chosenTarget end
		end
	end

	local fallbackPart = completelyBlockedParts[1] or candidates[1] or lowerTorsoPart
	if fallbackPart and fallbackPart:IsA("BasePart") and fallbackPart.Parent then
		local motionVel, vy, partBlend = getFullTargetMotionVector(fallbackPart, rootVel, humanoid)
		local safeOrigin = getPointStrictlyInsideChosenPart(fallbackPart, fallbackPart.Position, 0.35) or defaultOriginPos
		local safeTarget = computeEndpointVelocityTarget(
			fallbackPart, fallbackPart.Position, motionVel, vy, safeOrigin, 0.25, math.min(0.90, partBlend * 0.70)
		)
		return safeOrigin, safeTarget
	end

	return defaultOriginPos, defaultOriginPos
end

local lastShotTime, lastTapTime = 0, 0

local function findGunInContainer(container)
	if not container then return nil end
	local direct = container:FindFirstChild("Gun")
	if direct and direct:IsA("Tool") then return direct end
	for _, obj in ipairs(container:GetDescendants()) do
		if obj:IsA("Tool") and obj.Name == "Gun" then return obj end
	end
	return nil
end

local function findShootRemote(gun)
	if not gun then return nil end
	local direct = gun:FindFirstChild("Shoot")
	if direct and direct:IsA("RemoteEvent") then return direct end
	for _, desc in ipairs(gun:GetDescendants()) do
		if desc:IsA("RemoteEvent") and desc.Name == "Shoot" then return desc end
	end
	return nil
end

local function isReloadNameMatch(nameLower)
	if type(nameLower) ~= "string" then return false end
	return string.find(nameLower, "reload", 1, true) ~= nil
		or string.find(nameLower, "reloading", 1, true) ~= nil
		or string.find(nameLower, "cooldown", 1, true) ~= nil
		or string.find(nameLower, "debounce", 1, true) ~= nil
end

local function isGunReloadingOrBusy(gun)
	if not gun or not gun.Parent then return false end
	for attrName, attrVal in pairs(gun:GetAttributes()) do
		local lower = string.lower(attrName)
		if isReloadNameMatch(lower) then
			if (type(attrVal) == "boolean" and attrVal) or (type(attrVal) == "number" and attrVal > 0) then return true end
		elseif (lower == "canshoot" or lower == "can_shoot" or lower == "ready") and attrVal == false then return true
		elseif (lower == "ammo" or lower == "magazine" or lower == "bullets") and type(attrVal) == "number" and attrVal <= 0 then return true end
	end

	for _, desc in ipairs(gun:GetDescendants()) do
		if desc:IsA("BoolValue") and isReloadNameMatch(string.lower(desc.Name)) and desc.Value == true then return true
		elseif desc:IsA("NumberValue") or desc:IsA("IntValue") then
			local lower = string.lower(desc.Name)
			if isReloadNameMatch(lower) and desc.Value > 0 then return true end
			if (lower == "ammo" or lower == "magazine" or lower == "bullets") and desc.Value <= 0 then return true end
		elseif desc:IsA("Sound") and isReloadNameMatch(string.lower(desc.Name)) and desc.IsPlaying then return true end
	end

	local hum = getHum()
	local animator = hum and hum:FindFirstChildOfClass("Animator")
	if animator then
		local ok, tracks = pcall(function() return animator:GetPlayingAnimationTracks() end)
		if ok and type(tracks) == "table" then
			for _, track in ipairs(tracks) do
				local animName = string.lower((track.Animation and track.Animation.Name) or track.Name or "")
				if isReloadNameMatch(animName) and track.IsPlaying then return true end
			end
		end
	end
	return false
end

local function waitForReloadAndAnimations(gun)
	local now = os.clock()
	local sinceEquip = now - lastEquipTime
	if lastEquipTime > 0 and sinceEquip < RELOAD_CONFIG.EquipSettleTime then
		task.wait(RELOAD_CONFIG.EquipSettleTime - sinceEquip)
	end
	now = os.clock()
	local sinceShot = now - lastShotTime
	if lastShotTime > 0 and sinceShot < RELOAD_CONFIG.ShotCooldown then
		task.wait(RELOAD_CONFIG.ShotCooldown - sinceShot)
	end
	local waitElapsed = 0
	while gun and gun.Parent == LocalPlayer.Character and isGunReloadingOrBusy(gun) do
		if waitElapsed >= RELOAD_CONFIG.MaxReloadWaitTime then break end
		task.wait(RELOAD_CONFIG.PollInterval)
		waitElapsed = waitElapsed + RELOAD_CONFIG.PollInterval
	end
end

local function ensureGunEquipped()
	local character = getChar()
	local humanoid = getHum()
	local backpack = LocalPlayer:FindFirstChild("Backpack")
	if not character or not humanoid or humanoid.Health <= 0 then return nil end

	local equippedGun = findGunInContainer(character)
	if equippedGun then
		playGunEquipSound(equippedGun)
		if meshDirtyFlag then applyGunAndDisplayMods(equippedGun) end
		if armPoseDirty then applyLocalArmPose() end
		return equippedGun
	end

	local backpackGun = findGunInContainer(backpack)
	if not backpackGun then return nil end

	lastEquipTime = os.clock()
	humanoid:EquipTool(backpackGun)

	local elapsed = 0
	while elapsed < 0.5 do
		equippedGun = findGunInContainer(character)
		if equippedGun then
			playGunEquipSound(equippedGun); applyGunAndDisplayMods(equippedGun); armPoseDirty = true; applyLocalArmPose(); return equippedGun
		end
		elapsed = elapsed + RunService.Heartbeat:Wait()
	end

	local finalGun = findGunInContainer(character)
	if finalGun then playGunEquipSound(finalGun); applyGunAndDisplayMods(finalGun); armPoseDirty = true; applyLocalArmPose() end
	return finalGun
end

local isBusy = false
local function shootMurderer()
	local now = os.clock()
	if isBusy or (now - lastTapTime) < RELOAD_CONFIG.TapDebounce then return end
	lastTapTime = now; isBusy = true

	local gun = ensureGunEquipped()
	if not gun or not gun:IsA("Tool") then isBusy = false; return end

	local shootRemote = findShootRemote(gun)
	if not shootRemote or not shootRemote:IsA("RemoteEvent") then isBusy = false; return end

	waitForReloadAndAnimations(gun)
	if gun.Parent ~= LocalPlayer.Character then isBusy = false; return end

	local murdererChar = getLiveMurdererCharacter()
	if not murdererChar then isBusy = false; return end

	local originPos, targetPos = pickBestShotPositions(murdererChar)
	if originPos and targetPos and isCharacterAliveAndValid(murdererChar) and gun.Parent == LocalPlayer.Character then
		lastShotTime = os.clock()
		local lookTarget = (targetPos - originPos).Magnitude > 0.001 and targetPos or (originPos + Vector3.new(0, 0, -1))
		shootRemote:FireServer(CFrame.lookAt(originPos, lookTarget), CFrame.new(targetPos))
	end

	isBusy = false
end

-- ===================== ЕДИНЫЙ HEARTBEAT + RENDERSTEPPED =====================
addConn(RunService.Heartbeat:Connect(function(dt)
	if meshDirtyFlag and State.MeshSwap then refreshEquippedHandGunMesh() end

	local murdererChar = getLiveMurdererCharacter()
	if not murdererChar then return end

	local now = os.clock()
	local safeDt = math.clamp(dt or 0.016, 0.004, 0.08)

	for _, partName in ipairs(trackedMotionPartNames) do
		local desc = murdererChar:FindFirstChild(partName)
		if desc and desc:IsA("BasePart") and desc.Parent then
			local prev = partVelocityHistory[desc]
			local instVel = desc.AssemblyLinearVelocity
			local calcVel = instVel
			if prev and prev.pos and (now - prev.time) > 0.002 and (now - prev.time) < 0.25 then
				local stepVel = (desc.Position - prev.pos) / (now - prev.time)
				if stepVel.Magnitude < 250 then
					local blend = (math.abs(instVel.Y) > 1.5) and 0.65 or 0.45
					calcVel = instVel:Lerp(stepVel, blend)
				end
			end
			partVelocityHistory[desc] = { pos = desc.Position, time = now, vel = calcVel, dt = safeDt }
		end
	end

	local anchorPart = murdererChar:FindFirstChild("HumanoidRootPart") or getMurdererLowerTorsoPart(murdererChar)
	local hum = murdererChar:FindFirstChildOfClass("Humanoid")
	if anchorPart and anchorPart:IsA("BasePart") then
		local hist = partVelocityHistory[anchorPart]
		local curVel = (hist and hist.vel) or anchorPart.AssemblyLinearVelocity
		local horiz = Vector3.new(curVel.X, 0, curVel.Z)
		local isFalling = curVel.Y < -2.0
		local isGrounded = (hum and hum.FloorMaterial ~= Enum.Material.Air and not isHumanoidAirborneState(hum))
			or (math.abs(curVel.Y) <= 1.2 and not isFalling)

		if targetMotionState.char ~= murdererChar then
			targetMotionState.char = murdererChar
			targetMotionState.lastPos = anchorPart.Position
			targetMotionState.lastVel = curVel
			targetMotionState.lastHorizDir = horiz.Magnitude > 0.2 and horiz.Unit or Vector3.zero
			targetMotionState.wasFalling = isFalling
			targetMotionState.lastGroundedTime = isGrounded and now or 0
			targetMotionState.lastJumpTick = 0
			targetMotionState.lastJumpVy = 0
		else
			if isGrounded then targetMotionState.lastGroundedTime = now end
			if curVel.Y > 4.0 and (targetMotionState.lastVel.Y <= 4.0 or isGrounded) then
				targetMotionState.lastJumpTick = now
				targetMotionState.lastJumpVy = curVel.Y
			end
			if horiz.Magnitude > 0.25 then
				local newDir = horiz.Unit
				local dirBlend = isFalling and 0.75 or 0.55
				if targetMotionState.lastHorizDir.Magnitude > 0.1 then
					targetMotionState.lastHorizDir = targetMotionState.lastHorizDir:Lerp(newDir, dirBlend).Unit
				else
					targetMotionState.lastHorizDir = newDir
				end
			end
			targetMotionState.wasFalling = isFalling
			targetMotionState.lastPos = anchorPart.Position
			targetMotionState.lastVel = curVel
		end
	end
end))

addConn(RunService.RenderStepped:Connect(function()
	if armPoseDirty or isGunEquipped() then
		applyLocalArmPose()
	end
	if not State.Fly or not flyVel or not flyGyro then return end
	local root = getRoot()
	local hum = getHum()
	local cam = workspace.CurrentCamera
	if not root or not cam then return end
	flyVel.Velocity = computeFlyVelocity(cam, hum)
	flyGyro.CFrame = CFrame.lookAt(root.Position, root.Position + cam.CFrame.LookVector)
end))

local function teleportToPlayer(plr)
	if not plr or plr == LocalPlayer or not plr.Character then return end
	local tRoot = plr.Character:FindFirstChild("HumanoidRootPart")
	local myChar, myRoot = getChar(), getRoot()
	if tRoot and myRoot then
		myRoot.AssemblyLinearVelocity = Vector3.zero
		local dest = tRoot.CFrame * CFrame.new(0, 0, -3.5)
		if myChar and myChar.PrimaryPart then myChar:PivotTo(dest) else myRoot.CFrame = dest end
	end
end

-- ===================== КРАСНЫЙ UI + ПАНЕЛИ ПОДСТРОЙКИ =====================
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "MM2RedFlyHub"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.Parent = PARENT

local Main = Instance.new("Frame")
Main.Name = "MainFrame"
Main.Size = UDim2.fromOffset(510, 340)
Main.Position = UDim2.new(0.5, -255, 0.5, -170)
Main.BackgroundColor3 = Color3.fromRGB(22, 10, 12)
Main.BorderSizePixel = 0
Main.Active = true
Main.Parent = ScreenGui
Instance.new("UICorner", Main).CornerRadius = UDim.new(0, 12)
Instance.new("UIStroke", Main).Color = Color3.fromRGB(205, 35, 50)

-- Панель 1: Координаты, поворот и масштаб меша
local TunePanel = Instance.new("Frame")
TunePanel.Name = "MeshTunePanel"
TunePanel.Size = UDim2.fromOffset(238, 356)
TunePanel.Position = UDim2.new(0.5, 264, 0.5, -178)
TunePanel.BackgroundColor3 = Color3.fromRGB(20, 9, 11)
TunePanel.BorderSizePixel = 0
TunePanel.Visible = false
TunePanel.Active = true
TunePanel.Parent = ScreenGui
Instance.new("UICorner", TunePanel).CornerRadius = UDim.new(0, 12)
Instance.new("UIStroke", TunePanel).Color = Color3.fromRGB(205, 35, 50)

local tuneTop = Instance.new("Frame")
tuneTop.Size = UDim2.new(1, 0, 0, 32); tuneTop.BackgroundColor3 = Color3.fromRGB(45, 14, 18); tuneTop.BorderSizePixel = 0; tuneTop.Parent = TunePanel
Instance.new("UICorner", tuneTop).CornerRadius = UDim.new(0, 12)

local tuneTitle = Instance.new("TextLabel")
tuneTitle.Size = UDim2.new(1, -38, 1, 0); tuneTitle.Position = UDim2.fromOffset(10, 0); tuneTitle.BackgroundTransparency = 1
tuneTitle.Text = "MESH COORDS & SCALE"; tuneTitle.TextColor3 = Color3.fromRGB(255, 225, 228)
tuneTitle.Font = Enum.Font.GothamBold; tuneTitle.TextSize = 11; tuneTitle.TextXAlignment = Enum.TextXAlignment.Left; tuneTitle.Parent = tuneTop

local tuneHideBtn = Instance.new("TextButton")
tuneHideBtn.Size = UDim2.fromOffset(22, 22); tuneHideBtn.Position = UDim2.new(1, -27, 0, 5); tuneHideBtn.BackgroundColor3 = Color3.fromRGB(210, 35, 50)
tuneHideBtn.Text = "X"; tuneHideBtn.TextColor3 = Color3.new(1, 1, 1); tuneHideBtn.Font = Enum.Font.GothamBold; tuneHideBtn.TextSize = 11; tuneHideBtn.Parent = tuneTop
Instance.new("UICorner", tuneHideBtn).CornerRadius = UDim.new(0, 6)
tuneHideBtn.MouseButton1Click:Connect(function() TunePanel.Visible = false end)

do
	local dragging, dragStart, startPos
	tuneTop.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true; dragStart = input.Position; startPos = TunePanel.Position
		end
	end)
	addConn(UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = input.Position - dragStart
			TunePanel.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
		end
	end))
	addConn(UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then dragging = false end
	end))
end

local coordReadout = Instance.new("TextLabel")
coordReadout.Size = UDim2.new(1, -12, 0, 24); coordReadout.Position = UDim2.fromOffset(6, 38); coordReadout.BackgroundColor3 = Color3.fromRGB(34, 13, 17)
coordReadout.TextColor3 = Color3.fromRGB(255, 225, 228); coordReadout.Font = Enum.Font.Code; coordReadout.TextSize = 10; coordReadout.TextTruncate = Enum.TextTruncate.AtEnd; coordReadout.Parent = TunePanel
Instance.new("UICorner", coordReadout).CornerRadius = UDim.new(0, 6)

local targetMode = "Hand"
local posSteps, posStepIdx = { 0.05, 0.25, 1.0 }, 2
local rotSteps, rotStepIdx = { 15, 45 }, 1
local sizeSteps, sizeStepIdx = { 0.05, 0.15, 0.5 }, 2

local modeBtn = Instance.new("TextButton"); modeBtn.Size = UDim2.new(0.36, -6, 0, 22); modeBtn.Position = UDim2.fromOffset(6, 66)
modeBtn.BackgroundColor3 = Color3.fromRGB(195, 32, 46); modeBtn.Text = "Target: Hand"; modeBtn.TextColor3 = Color3.new(1, 1, 1); modeBtn.Font = Enum.Font.GothamBold; modeBtn.TextSize = 10; modeBtn.Parent = TunePanel
Instance.new("UICorner", modeBtn).CornerRadius = UDim.new(0, 6)

local rotStepBtn = Instance.new("TextButton"); rotStepBtn.Size = UDim2.new(0.32, -4, 0, 22); rotStepBtn.Position = UDim2.new(0.36, 2, 0, 66)
rotStepBtn.BackgroundColor3 = Color3.fromRGB(48, 17, 22); rotStepBtn.Text = "Rot " .. tostring(rotSteps[rotStepIdx]) .. "°"; rotStepBtn.TextColor3 = Color3.fromRGB(255, 225, 228); rotStepBtn.Font = Enum.Font.GothamBold; rotStepBtn.TextSize = 10; rotStepBtn.Parent = TunePanel
Instance.new("UICorner", rotStepBtn).CornerRadius = UDim.new(0, 6)

local sizeStepBtn = Instance.new("TextButton"); sizeStepBtn.Size = UDim2.new(0.32, -6, 0, 22); sizeStepBtn.Position = UDim2.new(0.68, 0, 0, 66)
sizeStepBtn.BackgroundColor3 = Color3.fromRGB(48, 17, 22); sizeStepBtn.Text = "Sz " .. tostring(sizeSteps[sizeStepIdx]); sizeStepBtn.TextColor3 = Color3.fromRGB(255, 225, 228); sizeStepBtn.Font = Enum.Font.GothamBold; sizeStepBtn.TextSize = 10; sizeStepBtn.Parent = TunePanel
Instance.new("UICorner", sizeStepBtn).CornerRadius = UDim.new(0, 6)

local function getActivePos() return targetMode == "Hand" and HAND_MESH_OFFSET or DISPLAY_POS_OFFSET end
local function setActivePos(v) if targetMode == "Hand" then HAND_MESH_OFFSET = v else DISPLAY_POS_OFFSET = v end end
local function getActiveRot() return targetMode == "Hand" and HAND_MESH_ROT_DEG or DISPLAY_ROT_DEG end
local function setActiveRot(v) if targetMode == "Hand" then HAND_MESH_ROT_DEG = normalizeRotVec(v) else DISPLAY_ROT_DEG = normalizeRotVec(v) end end

local function updateCoordReadout()
	local p = getActivePos()
	coordReadout.Text = string.format("[%s] %.2f,%.2f,%.2f | S:%.2f,%.2f,%.2f", targetMode == "Hand" and "H" or "D", p.X, p.Y, p.Z, HAND_MESH_SCALE.X, HAND_MESH_SCALE.Y, HAND_MESH_SCALE.Z)
end

modeBtn.MouseButton1Click:Connect(function()
	targetMode = (targetMode == "Hand") and "Display" or "Hand"
	modeBtn.Text = targetMode == "Hand" and "Target: Hand" or "Target: Disp"
	updateCoordReadout()
end)
rotStepBtn.MouseButton1Click:Connect(function()
	rotStepIdx = (rotStepIdx % #rotSteps) + 1; rotStepBtn.Text = "Rot " .. tostring(rotSteps[rotStepIdx]) .. "°"
end)
sizeStepBtn.MouseButton1Click:Connect(function()
	sizeStepIdx = (sizeStepIdx % #sizeSteps) + 1; sizeStepBtn.Text = "Sz " .. tostring(sizeSteps[sizeStepIdx])
end)

local function applyTuneChange()
	meshDirtyFlag = true; updateCoordReadout(); refreshEquippedHandGunMesh()
end

local axes = { "X", "Y", "Z" }
for idx, axisName in ipairs(axes) do
	local y = 92 + (idx - 1) * 24
	local badge = Instance.new("TextLabel"); badge.Size = UDim2.fromOffset(30, 20); badge.Position = UDim2.fromOffset(6, y); badge.BackgroundColor3 = Color3.fromRGB(38, 14, 18); badge.Text = axisName; badge.TextColor3 = Color3.fromRGB(255, 225, 228); badge.Font = Enum.Font.GothamBold; badge.TextSize = 10; badge.Parent = TunePanel; Instance.new("UICorner", badge).CornerRadius = UDim.new(0, 5)
	local mBtn = Instance.new("TextButton"); mBtn.Size = UDim2.fromOffset(96, 20); mBtn.Position = UDim2.fromOffset(40, y); mBtn.BackgroundColor3 = Color3.fromRGB(54, 18, 23); mBtn.Text = "-"; mBtn.TextColor3 = Color3.new(1, 1, 1); mBtn.Font = Enum.Font.GothamBold; mBtn.TextSize = 12; mBtn.Parent = TunePanel; Instance.new("UICorner", mBtn).CornerRadius = UDim.new(0, 5)
	local pBtn = Instance.new("TextButton"); pBtn.Size = UDim2.fromOffset(96, 20); pBtn.Position = UDim2.fromOffset(136, y); pBtn.BackgroundColor3 = Color3.fromRGB(165, 28, 40); pBtn.Text = "+"; pBtn.TextColor3 = Color3.new(1, 1, 1); pBtn.Font = Enum.Font.GothamBold; pBtn.TextSize = 12; pBtn.Parent = TunePanel; Instance.new("UICorner", pBtn).CornerRadius = UDim.new(0, 5)
	local function shiftPos(sign)
		local cur = getActivePos(); local d = posSteps[posStepIdx] * sign
		setActivePos(Vector3.new(math.round((cur.X + (axisName == "X" and d or 0)) * 1000) / 1000, math.round((cur.Y + (axisName == "Y" and d or 0)) * 1000) / 1000, math.round((cur.Z + (axisName == "Z" and d or 0)) * 1000) / 1000))
		applyTuneChange()
	end
	mBtn.MouseButton1Click:Connect(function() shiftPos(-1) end); pBtn.MouseButton1Click:Connect(function() shiftPos(1) end)
end

for idx, axisName in ipairs(axes) do
	local y = 166 + (idx - 1) * 24
	local badge = Instance.new("TextLabel"); badge.Size = UDim2.fromOffset(30, 20); badge.Position = UDim2.fromOffset(6, y); badge.BackgroundColor3 = Color3.fromRGB(38, 14, 18); badge.Text = "R" .. axisName; badge.TextColor3 = Color3.fromRGB(255, 225, 228); badge.Font = Enum.Font.GothamBold; badge.TextSize = 10; badge.Parent = TunePanel; Instance.new("UICorner", badge).CornerRadius = UDim.new(0, 5)
	local mBtn = Instance.new("TextButton"); mBtn.Size = UDim2.fromOffset(96, 20); mBtn.Position = UDim2.fromOffset(40, y); mBtn.BackgroundColor3 = Color3.fromRGB(54, 18, 23); mBtn.Text = "Rot -"; mBtn.TextColor3 = Color3.new(1, 1, 1); mBtn.Font = Enum.Font.GothamBold; mBtn.TextSize = 10; mBtn.Parent = TunePanel; Instance.new("UICorner", mBtn).CornerRadius = UDim.new(0, 5)
	local pBtn = Instance.new("TextButton"); pBtn.Size = UDim2.fromOffset(96, 20); pBtn.Position = UDim2.fromOffset(136, y); pBtn.BackgroundColor3 = Color3.fromRGB(165, 28, 40); pBtn.Text = "Rot +"; pBtn.TextColor3 = Color3.new(1, 1, 1); pBtn.Font = Enum.Font.GothamBold; pBtn.TextSize = 10; pBtn.Parent = TunePanel; Instance.new("UICorner", pBtn).CornerRadius = UDim.new(0, 5)
	local function shiftRot(sign)
		local cur = getActiveRot(); local d = rotSteps[rotStepIdx] * sign
		setActiveRot(Vector3.new(cur.X + (axisName == "X" and d or 0), cur.Y + (axisName == "Y" and d or 0), cur.Z + (axisName == "Z" and d or 0)))
		applyTuneChange()
	end
	mBtn.MouseButton1Click:Connect(function() shiftRot(-1) end); pBtn.MouseButton1Click:Connect(function() shiftRot(1) end)
end

for idx, axisName in ipairs(axes) do
	local y = 240 + (idx - 1) * 24
	local badge = Instance.new("TextLabel"); badge.Size = UDim2.fromOffset(30, 20); badge.Position = UDim2.fromOffset(6, y); badge.BackgroundColor3 = Color3.fromRGB(38, 14, 18); badge.Text = "S" .. axisName; badge.TextColor3 = Color3.fromRGB(255, 225, 228); badge.Font = Enum.Font.GothamBold; badge.TextSize = 10; badge.Parent = TunePanel; Instance.new("UICorner", badge).CornerRadius = UDim.new(0, 5)
	local mBtn = Instance.new("TextButton"); mBtn.Size = UDim2.fromOffset(96, 20); mBtn.Position = UDim2.fromOffset(40, y); mBtn.BackgroundColor3 = Color3.fromRGB(54, 18, 23); mBtn.Text = "Size -"; mBtn.TextColor3 = Color3.new(1, 1, 1); mBtn.Font = Enum.Font.GothamBold; mBtn.TextSize = 10; mBtn.Parent = TunePanel; Instance.new("UICorner", mBtn).CornerRadius = UDim.new(0, 5)
	local pBtn = Instance.new("TextButton"); pBtn.Size = UDim2.fromOffset(96, 20); pBtn.Position = UDim2.fromOffset(136, y); pBtn.BackgroundColor3 = Color3.fromRGB(165, 28, 40); pBtn.Text = "Size +"; pBtn.TextColor3 = Color3.new(1, 1, 1); pBtn.Font = Enum.Font.GothamBold; pBtn.TextSize = 10; pBtn.Parent = TunePanel; Instance.new("UICorner", pBtn).CornerRadius = UDim.new(0, 5)
	local function shiftScale(sign)
		local d = sizeSteps[sizeStepIdx] * sign
		HAND_MESH_SCALE = normalizeScaleVec(Vector3.new(HAND_MESH_SCALE.X + (axisName == "X" and d or 0), HAND_MESH_SCALE.Y + (axisName == "Y" and d or 0), HAND_MESH_SCALE.Z + (axisName == "Z" and d or 0)))
		applyTuneChange()
	end
	mBtn.MouseButton1Click:Connect(function() shiftScale(-1) end); pBtn.MouseButton1Click:Connect(function() shiftScale(1) end)
end

local allRowY = 314
local allBadge = Instance.new("TextLabel"); allBadge.Size = UDim2.fromOffset(30, 20); allBadge.Position = UDim2.fromOffset(6, allRowY); allBadge.BackgroundColor3 = Color3.fromRGB(38, 14, 18); allBadge.Text = "ALL"; allBadge.TextColor3 = Color3.fromRGB(255, 225, 228); allBadge.Font = Enum.Font.GothamBold; allBadge.TextSize = 10; allBadge.Parent = TunePanel; Instance.new("UICorner", allBadge).CornerRadius = UDim.new(0, 5)
local allMinus = Instance.new("TextButton"); allMinus.Size = UDim2.fromOffset(96, 20); allMinus.Position = UDim2.fromOffset(40, allRowY); allMinus.BackgroundColor3 = Color3.fromRGB(54, 18, 23); allMinus.Text = "All -"; allMinus.TextColor3 = Color3.new(1, 1, 1); allMinus.Font = Enum.Font.GothamBold; allMinus.TextSize = 10; allMinus.Parent = TunePanel; Instance.new("UICorner", allMinus).CornerRadius = UDim.new(0, 5)
local allPlus = Instance.new("TextButton"); allPlus.Size = UDim2.fromOffset(96, 20); allPlus.Position = UDim2.fromOffset(136, allRowY); allPlus.BackgroundColor3 = Color3.fromRGB(165, 28, 40); allPlus.Text = "All +"; allPlus.TextColor3 = Color3.new(1, 1, 1); allPlus.Font = Enum.Font.GothamBold; allPlus.TextSize = 10; allPlus.Parent = TunePanel; Instance.new("UICorner", allPlus).CornerRadius = UDim.new(0, 5)
allMinus.MouseButton1Click:Connect(function() local d = -sizeSteps[sizeStepIdx]; HAND_MESH_SCALE = normalizeScaleVec(Vector3.new(HAND_MESH_SCALE.X + d, HAND_MESH_SCALE.Y + d, HAND_MESH_SCALE.Z + d)); applyTuneChange() end)
allPlus.MouseButton1Click:Connect(function() local d = sizeSteps[sizeStepIdx]; HAND_MESH_SCALE = normalizeScaleVec(Vector3.new(HAND_MESH_SCALE.X + d, HAND_MESH_SCALE.Y + d, HAND_MESH_SCALE.Z + d)); applyTuneChange() end)

local stepTuneBtn = Instance.new("TextButton"); stepTuneBtn.Size = UDim2.new(0.32, -6, 0, 16); stepTuneBtn.Position = UDim2.fromOffset(6, 337); stepTuneBtn.BackgroundColor3 = Color3.fromRGB(48, 17, 22); stepTuneBtn.Text = "Step " .. tostring(posSteps[posStepIdx]); stepTuneBtn.TextColor3 = Color3.new(1, 1, 1); stepTuneBtn.Font = Enum.Font.GothamBold; stepTuneBtn.TextSize = 9; stepTuneBtn.Parent = TunePanel; Instance.new("UICorner", stepTuneBtn).CornerRadius = UDim.new(0, 4)
stepTuneBtn.MouseButton1Click:Connect(function() posStepIdx = (posStepIdx % #posSteps) + 1; stepTuneBtn.Text = "Step " .. tostring(posSteps[posStepIdx]) end)

local copyTuneBtn = Instance.new("TextButton"); copyTuneBtn.Size = UDim2.new(0.34, -4, 0, 16); copyTuneBtn.Position = UDim2.new(0.32, 2, 0, 337); copyTuneBtn.BackgroundColor3 = Color3.fromRGB(195, 32, 46); copyTuneBtn.Text = "Copy"; copyTuneBtn.TextColor3 = Color3.new(1, 1, 1); copyTuneBtn.Font = Enum.Font.GothamBold; copyTuneBtn.TextSize = 9; copyTuneBtn.Parent = TunePanel; Instance.new("UICorner", copyTuneBtn).CornerRadius = UDim.new(0, 4)
copyTuneBtn.MouseButton1Click:Connect(function() copyTextToClipboardSafe(formatMeshTuneCode(HAND_MESH_OFFSET, HAND_MESH_ROT_DEG, HAND_MESH_SCALE, DISPLAY_POS_OFFSET, DISPLAY_ROT_DEG)); copyTuneBtn.Text = "Copied!"; task.delay(0.8, function() if copyTuneBtn and copyTuneBtn.Parent then copyTuneBtn.Text = "Copy" end end) end)

local resetTuneBtn = Instance.new("TextButton"); resetTuneBtn.Size = UDim2.new(0.34, -6, 0, 16); resetTuneBtn.Position = UDim2.new(0.66, 0, 0, 337); resetTuneBtn.BackgroundColor3 = Color3.fromRGB(48, 17, 22); resetTuneBtn.Text = "Reset"; resetTuneBtn.TextColor3 = Color3.new(1, 1, 1); resetTuneBtn.Font = Enum.Font.GothamBold; resetTuneBtn.TextSize = 9; resetTuneBtn.Parent = TunePanel; Instance.new("UICorner", resetTuneBtn).CornerRadius = UDim.new(0, 4)
resetTuneBtn.MouseButton1Click:Connect(function()
	HAND_MESH_SCALE = DEFAULT_HAND_MESH_SCALE
	if targetMode == "Hand" then HAND_MESH_OFFSET = DEFAULT_HAND_MESH_OFFSET; HAND_MESH_ROT_DEG = DEFAULT_HAND_MESH_ROT_DEG
	else DISPLAY_POS_OFFSET = DEFAULT_DISPLAY_POS_OFFSET; DISPLAY_ROT_DEG = DEFAULT_DISPLAY_ROT_DEG end
	applyTuneChange()
end)
updateCoordReadout()

-- Панель 2: Локальная регулировка рук и хвата при экипировке Gun
local ArmPanel = Instance.new("Frame")
ArmPanel.Name = "ArmPosePanel"
ArmPanel.Size = UDim2.fromOffset(238, 186)
ArmPanel.Position = UDim2.new(0.5, -502, 0.5, -93)
ArmPanel.BackgroundColor3 = Color3.fromRGB(20, 9, 11)
ArmPanel.BorderSizePixel = 0
ArmPanel.Visible = false
ArmPanel.Active = true
ArmPanel.Parent = ScreenGui
Instance.new("UICorner", ArmPanel).CornerRadius = UDim.new(0, 12)
Instance.new("UIStroke", ArmPanel).Color = Color3.fromRGB(205, 35, 50)

local armTop = Instance.new("Frame")
armTop.Size = UDim2.new(1, 0, 0, 30); armTop.BackgroundColor3 = Color3.fromRGB(45, 14, 18); armTop.BorderSizePixel = 0; armTop.Parent = ArmPanel
Instance.new("UICorner", armTop).CornerRadius = UDim.new(0, 12)

local armTitle = Instance.new("TextLabel")
armTitle.Size = UDim2.new(1, -34, 1, 0); armTitle.Position = UDim2.fromOffset(10, 0); armTitle.BackgroundTransparency = 1
armTitle.Text = "LOCAL ARM & GRIP POSE"; armTitle.TextColor3 = Color3.fromRGB(255, 225, 228)
armTitle.Font = Enum.Font.GothamBold; armTitle.TextSize = 11; armTitle.TextXAlignment = Enum.TextXAlignment.Left; armTitle.Parent = armTop

local armHideBtn = Instance.new("TextButton")
armHideBtn.Size = UDim2.fromOffset(20, 20); armHideBtn.Position = UDim2.new(1, -25, 0, 5); armHideBtn.BackgroundColor3 = Color3.fromRGB(210, 35, 50)
armHideBtn.Text = "X"; armHideBtn.TextColor3 = Color3.new(1, 1, 1); armHideBtn.Font = Enum.Font.GothamBold; armHideBtn.TextSize = 10; armHideBtn.Parent = armTop
Instance.new("UICorner", armHideBtn).CornerRadius = UDim.new(0, 6)
armHideBtn.MouseButton1Click:Connect(function() ArmPanel.Visible = false end)

do
	local dragging, dragStart, startPos
	armTop.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true; dragStart = input.Position; startPos = ArmPanel.Position
		end
	end)
	addConn(UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = input.Position - dragStart
			ArmPanel.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
		end
	end))
	addConn(UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then dragging = false end
	end))
end

local armReadout = Instance.new("TextLabel")
armReadout.Size = UDim2.new(1, -12, 0, 22); armReadout.Position = UDim2.fromOffset(6, 34); armReadout.BackgroundColor3 = Color3.fromRGB(34, 13, 17)
armReadout.TextColor3 = Color3.fromRGB(255, 225, 228); armReadout.Font = Enum.Font.Code; armReadout.TextSize = 10; armReadout.TextTruncate = Enum.TextTruncate.AtEnd; armReadout.Parent = ArmPanel
Instance.new("UICorner", armReadout).CornerRadius = UDim.new(0, 6)

local armMode = "Arm"
local armPosSteps, armPosIdx = { 0.05, 0.15, 0.5 }, 2
local armRotSteps, armRotIdx = { 10, 30, 90 }, 1

local function getArmActivePos() return armMode == "Arm" and HAND_ARM_POS_OFFSET or GRIP_POS end
local function setArmActivePos(v) if armMode == "Arm" then HAND_ARM_POS_OFFSET = v else GRIP_POS = v end end
local function getArmActiveRot() return armMode == "Arm" and HAND_ARM_ROT_DEG or GRIP_ROT_DEG end
local function setArmActiveRot(v) if armMode == "Arm" then HAND_ARM_ROT_DEG = normalizeRotVec(v) else GRIP_ROT_DEG = normalizeRotVec(v) end end

local function updateArmReadout()
	local p = getArmActivePos(); local r = getArmActiveRot()
	armReadout.Text = string.format("[%s] %.2f,%.2f,%.2f | R:%.0f,%.0f,%.0f", armMode, p.X, p.Y, p.Z, r.X, r.Y, r.Z)
	armPoseDirty = true; meshDirtyFlag = true; applyLocalArmPose(); refreshEquippedHandGunMesh()
end

local armModeBtn = Instance.new("TextButton"); armModeBtn.Size = UDim2.new(0.42, -6, 0, 20); armModeBtn.Position = UDim2.fromOffset(6, 60)
armModeBtn.BackgroundColor3 = Color3.fromRGB(195, 32, 46); armModeBtn.Text = "Mode: Arm"; armModeBtn.TextColor3 = Color3.new(1, 1, 1); armModeBtn.Font = Enum.Font.GothamBold; armModeBtn.TextSize = 10; armModeBtn.Parent = ArmPanel
Instance.new("UICorner", armModeBtn).CornerRadius = UDim.new(0, 5)
armModeBtn.MouseButton1Click:Connect(function() armMode = (armMode == "Arm") and "Grip" or "Arm"; armModeBtn.Text = "Mode: " .. armMode; updateArmReadout() end)

local armPosStepBtn = Instance.new("TextButton"); armPosStepBtn.Size = UDim2.new(0.29, -4, 0, 20); armPosStepBtn.Position = UDim2.new(0.42, 2, 0, 60)
armPosStepBtn.BackgroundColor3 = Color3.fromRGB(48, 17, 22); armPosStepBtn.Text = "P " .. tostring(armPosSteps[armPosIdx]); armPosStepBtn.TextColor3 = Color3.new(1, 1, 1); armPosStepBtn.Font = Enum.Font.GothamBold; armPosStepBtn.TextSize = 10; armPosStepBtn.Parent = ArmPanel
Instance.new("UICorner", armPosStepBtn).CornerRadius = UDim.new(0, 5)
armPosStepBtn.MouseButton1Click:Connect(function() armPosIdx = (armPosIdx % #armPosSteps) + 1; armPosStepBtn.Text = "P " .. tostring(armPosSteps[armPosIdx]) end)

local armRotStepBtn = Instance.new("TextButton"); armRotStepBtn.Size = UDim2.new(0.29, -6, 0, 20); armRotStepBtn.Position = UDim2.new(0.71, 0, 0, 60)
armRotStepBtn.BackgroundColor3 = Color3.fromRGB(48, 17, 22); armRotStepBtn.Text = "R " .. tostring(armRotSteps[armRotIdx]) .. "°"; armRotStepBtn.TextColor3 = Color3.new(1, 1, 1); armRotStepBtn.Font = Enum.Font.GothamBold; armRotStepBtn.TextSize = 10; armRotStepBtn.Parent = ArmPanel
Instance.new("UICorner", armRotStepBtn).CornerRadius = UDim.new(0, 5)
armRotStepBtn.MouseButton1Click:Connect(function() armRotIdx = (armRotIdx % #armRotSteps) + 1; armRotStepBtn.Text = "R " .. tostring(armRotSteps[armRotIdx]) .. "°" end)

for i, ax in ipairs(axes) do
	local y = 84 + (i - 1) * 22
	local lbl = Instance.new("TextLabel"); lbl.Size = UDim2.fromOffset(26, 18); lbl.Position = UDim2.fromOffset(6, y); lbl.BackgroundColor3 = Color3.fromRGB(38, 14, 18); lbl.Text = ax; lbl.TextColor3 = Color3.new(1, 1, 1); lbl.Font = Enum.Font.GothamBold; lbl.TextSize = 10; lbl.Parent = ArmPanel; Instance.new("UICorner", lbl).CornerRadius = UDim.new(0, 5)
	local mP = Instance.new("TextButton"); mP.Size = UDim2.fromOffset(49, 18); mP.Position = UDim2.fromOffset(36, y); mP.BackgroundColor3 = Color3.fromRGB(54, 18, 23); mP.Text = "P-"; mP.TextColor3 = Color3.new(1, 1, 1); mP.Font = Enum.Font.GothamBold; mP.TextSize = 10; mP.Parent = ArmPanel; Instance.new("UICorner", mP).CornerRadius = UDim.new(0, 5)
	local pP = Instance.new("TextButton"); pP.Size = UDim2.fromOffset(49, 18); pP.Position = UDim2.fromOffset(87, y); pP.BackgroundColor3 = Color3.fromRGB(165, 28, 40); pP.Text = "P+"; pP.TextColor3 = Color3.new(1, 1, 1); pP.Font = Enum.Font.GothamBold; pP.TextSize = 10; pP.Parent = ArmPanel; Instance.new("UICorner", pP).CornerRadius = UDim.new(0, 5)
	local mR = Instance.new("TextButton"); mR.Size = UDim2.fromOffset(45, 18); mR.Position = UDim2.fromOffset(140, y); mR.BackgroundColor3 = Color3.fromRGB(54, 18, 23); mR.Text = "R-"; mR.TextColor3 = Color3.new(1, 1, 1); mR.Font = Enum.Font.GothamBold; mR.TextSize = 10; mR.Parent = ArmPanel; Instance.new("UICorner", mR).CornerRadius = UDim.new(0, 5)
	local pR = Instance.new("TextButton"); pR.Size = UDim2.fromOffset(45, 18); pR.Position = UDim2.fromOffset(187, y); pR.BackgroundColor3 = Color3.fromRGB(165, 28, 40); pR.Text = "R+"; pR.TextColor3 = Color3.new(1, 1, 1); pR.Font = Enum.Font.GothamBold; pR.TextSize = 10; pR.Parent = ArmPanel; Instance.new("UICorner", pR).CornerRadius = UDim.new(0, 5)

	local function shiftArmP(s)
		local p = getArmActivePos(); local d = armPosSteps[armPosIdx] * s
		setArmActivePos(Vector3.new(math.round((p.X + (ax == "X" and d or 0)) * 1000) / 1000, math.round((p.Y + (ax == "Y" and d or 0)) * 1000) / 1000, math.round((p.Z + (ax == "Z" and d or 0)) * 1000) / 1000))
		updateArmReadout()
	end
	local function shiftArmR(s)
		local r = getArmActiveRot(); local d = armRotSteps[armRotIdx] * s
		setArmActiveRot(Vector3.new(r.X + (ax == "X" and d or 0), r.Y + (ax == "Y" and d or 0), r.Z + (ax == "Z" and d or 0)))
		updateArmReadout()
	end
	mP.MouseButton1Click:Connect(function() shiftArmP(-1) end); pP.MouseButton1Click:Connect(function() shiftArmP(1) end)
	mR.MouseButton1Click:Connect(function() shiftArmR(-1) end); pR.MouseButton1Click:Connect(function() shiftArmR(1) end)
end

local copyArmBtn = Instance.new("TextButton"); copyArmBtn.Size = UDim2.new(0.5, -9, 0, 22); copyArmBtn.Position = UDim2.fromOffset(6, 156)
copyArmBtn.BackgroundColor3 = Color3.fromRGB(195, 32, 46); copyArmBtn.Text = "Copy Pose"; copyArmBtn.TextColor3 = Color3.new(1, 1, 1); copyArmBtn.Font = Enum.Font.GothamBold; copyArmBtn.TextSize = 10; copyArmBtn.Parent = ArmPanel; Instance.new("UICorner", copyArmBtn).CornerRadius = UDim.new(0, 5)
copyArmBtn.MouseButton1Click:Connect(function() copyTextToClipboardSafe(formatArmPoseCode()); copyArmBtn.Text = "Copied!"; task.delay(0.8, function() if copyArmBtn.Parent then copyArmBtn.Text = "Copy Pose" end end) end)

local resetArmBtn = Instance.new("TextButton"); resetArmBtn.Size = UDim2.new(0.5, -9, 0, 22); resetArmBtn.Position = UDim2.new(0.5, 3, 0, 156)
resetArmBtn.BackgroundColor3 = Color3.fromRGB(48, 17, 22); resetArmBtn.Text = "Reset"; resetArmBtn.TextColor3 = Color3.new(1, 1, 1); resetArmBtn.Font = Enum.Font.GothamBold; resetArmBtn.TextSize = 10; resetArmBtn.Parent = ArmPanel; Instance.new("UICorner", resetArmBtn).CornerRadius = UDim.new(0, 5)
resetArmBtn.MouseButton1Click:Connect(function()
	if armMode == "Arm" then HAND_ARM_POS_OFFSET = DEFAULT_ARM_POS; HAND_ARM_ROT_DEG = DEFAULT_ARM_ROT_DEG
	else GRIP_POS = DEFAULT_GRIP_POS; GRIP_ROT_DEG = DEFAULT_GRIP_ROT_DEG end
	updateArmReadout()
end)
updateArmReadout()

-- Главный бар, вкладки и страницы
local TopBar = Instance.new("Frame"); TopBar.Size = UDim2.new(1, 0, 0, 42); TopBar.BackgroundColor3 = Color3.fromRGB(45, 14, 18); TopBar.BorderSizePixel = 0; TopBar.Parent = Main; Instance.new("UICorner", TopBar).CornerRadius = UDim.new(0, 12)
local Title = Instance.new("TextLabel"); Title.Size = UDim2.new(1, -90, 1, 0); Title.Position = UDim2.fromOffset(14, 0); Title.BackgroundTransparency = 1; Title.Text = "MM2 CRIMSON FLY HUB  [RightShift]"; Title.TextColor3 = Color3.fromRGB(255, 225, 228); Title.Font = Enum.Font.GothamBold; Title.TextSize = 13; Title.TextXAlignment = Enum.TextXAlignment.Left; Title.Parent = TopBar
local CloseBtn = Instance.new("TextButton"); CloseBtn.Size = UDim2.fromOffset(28, 28); CloseBtn.Position = UDim2.new(1, -35, 0, 7); CloseBtn.BackgroundColor3 = Color3.fromRGB(210, 35, 50); CloseBtn.Text = "X"; CloseBtn.TextColor3 = Color3.new(1, 1, 1); CloseBtn.Font = Enum.Font.GothamBold; CloseBtn.TextSize = 13; CloseBtn.Parent = TopBar; Instance.new("UICorner", CloseBtn).CornerRadius = UDim.new(0, 8)
CloseBtn.MouseButton1Click:Connect(function()
	State.ArmPoseEnabled = false; armPoseDirty = true; applyLocalArmPose()
	setFly(false); stopActiveEquipSound(); clearMyCharConns()
	for _, c in ipairs(Connections) do pcall(function() c:Disconnect() end) end
	ScreenGui:Destroy()
end)

addConn(UserInputService.InputBegan:Connect(function(input, gp)
	if gp then return end
	if input.KeyCode == Enum.KeyCode.RightShift then
		Main.Visible = not Main.Visible
		if not Main.Visible then TunePanel.Visible = false; ArmPanel.Visible = false end
	elseif input.KeyCode == Enum.KeyCode.F then
		task.spawn(shootMurderer)
	end
end))

do
	local dragging, dragStart, startPos
	TopBar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then dragging = true; dragStart = input.Position; startPos = Main.Position end
	end)
	addConn(UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType.Touch) then
			local delta = input.Position - dragStart; Main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
		end
	end))
	addConn(UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then dragging = false end
	end))
end

local Sidebar = Instance.new("Frame"); Sidebar.Size = UDim2.new(0, 128, 1, -42); Sidebar.Position = UDim2.fromOffset(0, 42); Sidebar.BackgroundColor3 = Color3.fromRGB(30, 12, 15); Sidebar.BorderSizePixel = 0; Sidebar.Parent = Main
Instance.new("UIListLayout", Sidebar).Padding = UDim.new(0, 6)
local sidePad = Instance.new("UIPadding", Sidebar); sidePad.PaddingTop = UDim.new(0, 10); sidePad.PaddingLeft = UDim.new(0, 8); sidePad.PaddingRight = UDim.new(0, 8)

local Content = Instance.new("Frame"); Content.Size = UDim2.new(1, -128, 1, -42); Content.Position = UDim2.fromOffset(128, 42); Content.BackgroundTransparency = 1; Content.Parent = Main

local pages = {}
local function createPage(name)
	local p = Instance.new("ScrollingFrame"); p.Name = name; p.Size = UDim2.fromScale(1, 1); p.BackgroundTransparency = 1; p.ScrollBarThickness = 4; p.ScrollBarImageColor3 = Color3.fromRGB(210, 40, 55); p.CanvasSize = UDim2.fromScale(0, 0); p.AutomaticCanvasSize = Enum.AutomaticSize.Y; p.Visible = false; p.Parent = Content
	Instance.new("UIListLayout", p).Padding = UDim.new(0, 8)
	local pad = Instance.new("UIPadding", p); pad.PaddingTop = UDim.new(0, 10); pad.PaddingLeft = UDim.new(0, 10); pad.PaddingRight = UDim.new(0, 10); pad.PaddingBottom = UDim.new(0, 10)
	pages[name] = p; return p
end
local function switchPage(name) for k, v in pairs(pages) do v.Visible = (k == name) end end

local function makeTab(text, target)
	local b = Instance.new("TextButton"); b.Size = UDim2.new(1, 0, 0, 34); b.BackgroundColor3 = Color3.fromRGB(48, 17, 22); b.Text = text; b.TextColor3 = Color3.fromRGB(255, 225, 228); b.Font = Enum.Font.GothamMedium; b.TextSize = 12; b.Parent = Sidebar; Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
	b.MouseButton1Click:Connect(function()
		switchPage(target)
		for _, ch in ipairs(Sidebar:GetChildren()) do
			if ch:IsA("TextButton") then TweenService:Create(ch, TweenInfo.new(0.15), { BackgroundColor3 = (ch == b) and Color3.fromRGB(195, 32, 46) or Color3.fromRGB(48, 17, 22) }):Play() end
		end
	end)
	return b
end

local function makeToggle(parent, label, initVal, cb)
	local active = initVal or false
	local b = Instance.new("TextButton"); b.Size = UDim2.new(1, 0, 0, 34); b.BackgroundColor3 = active and Color3.fromRGB(195, 32, 46) or Color3.fromRGB(48, 17, 22); b.Text = string.format("%s: %s", label, active and "ON" or "OFF"); b.TextColor3 = Color3.new(1, 1, 1); b.Font = Enum.Font.GothamMedium; b.TextSize = 12; b.Parent = parent; Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
	local st = Instance.new("UIStroke", b); st.Color = Color3.fromRGB(120, 25, 35); st.Thickness = 1
	b.MouseButton1Click:Connect(function() active = not active; b.Text = string.format("%s: %s", label, active and "ON" or "OFF"); b.BackgroundColor3 = active and Color3.fromRGB(195, 32, 46) or Color3.fromRGB(48, 17, 22); pcall(cb, active) end)
end

local function makeActionBtn(parent, label, cb)
	local b = Instance.new("TextButton"); b.Size = UDim2.new(1, 0, 0, 36); b.BackgroundColor3 = Color3.fromRGB(205, 35, 50); b.Text = label; b.TextColor3 = Color3.new(1, 1, 1); b.Font = Enum.Font.GothamBold; b.TextSize = 12; b.Parent = parent; Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
	b.MouseButton1Click:Connect(function() pcall(cb) end)
end

local function makeSlider(parent, label, minV, maxV, defV, cb)
	local h = Instance.new("Frame"); h.Size = UDim2.new(1, 0, 0, 44); h.BackgroundColor3 = Color3.fromRGB(38, 14, 18); h.Parent = parent; Instance.new("UICorner", h).CornerRadius = UDim.new(0, 8)
	local lbl = Instance.new("TextLabel"); lbl.Size = UDim2.new(1, -16, 0, 18); lbl.Position = UDim2.fromOffset(8, 4); lbl.BackgroundTransparency = 1; lbl.Text = string.format("%s: %d", label, defV); lbl.TextColor3 = Color3.fromRGB(255, 225, 228); lbl.Font = Enum.Font.GothamMedium; lbl.TextSize = 12; lbl.TextXAlignment = Enum.TextXAlignment.Left; lbl.Parent = h
	local bar = Instance.new("Frame"); bar.Size = UDim2.new(1, -16, 0, 8); bar.Position = UDim2.fromOffset(8, 28); bar.BackgroundColor3 = Color3.fromRGB(68, 22, 28); bar.Parent = h; Instance.new("UICorner", bar).CornerRadius = UDim.new(1, 0)
	local fill = Instance.new("Frame"); fill.Size = UDim2.fromScale(math.clamp((defV - minV) / (maxV - minV), 0, 1), 1); fill.BackgroundColor3 = Color3.fromRGB(220, 38, 54); fill.Parent = bar; Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)
	local sliding = false
	local function setValFromX(x)
		local r = math.clamp((x - bar.AbsolutePosition.X) / bar.AbsoluteSize.X, 0, 1)
		local v = math.floor(minV + (maxV - minV) * r + 0.5)
		fill.Size = UDim2.fromScale(r, 1); lbl.Text = string.format("%s: %d", label, v); pcall(cb, v)
	end
	bar.InputBegan:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then sliding = true; setValFromX(i.Position.X) end end)
	addConn(UserInputService.InputChanged:Connect(function(i) if sliding and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then setValFromX(i.Position.X) end end))
	addConn(UserInputService.InputEnded:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then sliding = false end end))
end

local pageCombat = createPage("CombatPage")
local pageFly = createPage("FlyPage")
local pagePlr = createPage("PlayersPage")

local tab1 = makeTab("MM2 Combat", "CombatPage")
makeTab("Fly & Move", "FlyPage")
makeTab("Players TP", "PlayersPage")
switchPage("CombatPage")
tab1.BackgroundColor3 = Color3.fromRGB(195, 32, 46)

makeActionBtn(pageCombat, "Shoot Murderer  [F]", function() task.spawn(shootMurderer) end)
makeToggle(pageCombat, "Auto Grab Gun", State.AutoGrab, function(v) State.AutoGrab = v end)
makeToggle(pageCombat, "Mesh Swap (Gun & Display)", State.MeshSwap, function(v) State.MeshSwap = v; if v then meshDirtyFlag = true; refreshEquippedHandGunMesh() end end)
makeToggle(pageCombat, "Local Arm & Grip Pose", State.ArmPoseEnabled, function(v) State.ArmPoseEnabled = v; armPoseDirty = true; meshDirtyFlag = true; applyLocalArmPose(); refreshEquippedHandGunMesh() end)
makeActionBtn(pageCombat, "Arm & Grip Pose Tune", function() ArmPanel.Visible = not ArmPanel.Visible; if ArmPanel.Visible then updateArmReadout() end end)
makeActionBtn(pageCombat, "Mesh Coords & Scale", function() TunePanel.Visible = not TunePanel.Visible; if TunePanel.Visible then updateCoordReadout() end end)
makeActionBtn(pageCombat, "Refresh Gun Mesh", function() meshDirtyFlag = true; armPoseDirty = true; refreshEquippedHandGunMesh(); applyLocalArmPose() end)

makeToggle(pageFly, "Fly (PC / Mobile / Pad)", false, setFly)
makeSlider(pageFly, "Fly Speed", 20, 180, State.FlySpeed, function(v) State.FlySpeed = v end)
makeToggle(pageFly, "Noclip", false, function(v) State.Noclip = v; applyNoclip(v) end)
makeSlider(pageFly, "WalkSpeed", 16, 100, State.WalkSpeed, function(v) State.WalkSpeed = v; applyStats() end)
makeSlider(pageFly, "JumpPower", 50, 150, State.JumpPower, function(v) State.JumpPower = v; applyStats() end)

local function rebuildPlayers()
	for _, ch in ipairs(pagePlr:GetChildren()) do if ch:IsA("Frame") then ch:Destroy() end end
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer then
			local row = Instance.new("Frame"); row.Size = UDim2.new(1, 0, 0, 34); row.BackgroundColor3 = Color3.fromRGB(38, 14, 18); row.Parent = pagePlr; Instance.new("UICorner", row).CornerRadius = UDim.new(0, 8)
			local nl = Instance.new("TextLabel"); nl.Size = UDim2.new(1, -76, 1, 0); nl.Position = UDim2.fromOffset(8, 0); nl.BackgroundTransparency = 1; nl.Text = plr.DisplayName .. " (@" .. plr.Name .. ")"; nl.TextColor3 = Color3.fromRGB(255, 225, 228); nl.Font = Enum.Font.GothamMedium; nl.TextSize = 11; nl.TextXAlignment = Enum.TextXAlignment.Left; nl.TextTruncate = Enum.TextTruncate.AtEnd; nl.Parent = row
			local tpBtn = Instance.new("TextButton"); tpBtn.Size = UDim2.fromOffset(58, 24); tpBtn.Position = UDim2.new(1, -64, 0, 5); tpBtn.BackgroundColor3 = Color3.fromRGB(205, 35, 50); tpBtn.Text = "TP"; tpBtn.TextColor3 = Color3.new(1, 1, 1); tpBtn.Font = Enum.Font.GothamBold; tpBtn.TextSize = 11; tpBtn.Parent = row; Instance.new("UICorner", tpBtn).CornerRadius = UDim.new(0, 6)
			tpBtn.MouseButton1Click:Connect(function() teleportToPlayer(plr) end)
		end
	end
end

rebuildPlayers()
addConn(Players.PlayerAdded:Connect(rebuildPlayers))
addConn(Players.PlayerRemoving:Connect(function() task.defer(rebuildPlayers) end))
