local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then
	Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
	LocalPlayer = Players.LocalPlayer
end

-- ==========================================
-- 1. КОНСТАНТЫ ЗВУКА, ТЕКСТУРЫ, ПОЗИЦИЙ, ПОВОРОТОВ И МАСШТАБА
-- ==========================================
local EQUIP_SOUND_ID = "rbxassetid://169799883"
local EQUIP_SOUND_VOLUME = 0.7
local EQUIP_SOUND_COOLDOWN = 0.25

-- Список страшных воплей / скримеров для бесконечного цикла
local HORROR_SCREAM_SOUNDS = {
	"rbxassetid://9125712561", -- Nightmare Yelling Bursts Of Distorted Scream
	"rbxassetid://9114038441", -- Demon Scream By Pained Screeches Wheezing
	"rbxassetid://9043345732", -- HORROR SCREAM 07
	"rbxassetid://9043345730", -- HORROR SCREAM 08
	"rbxassetid://9125713501", -- Nightmare Yelling Bursts
	"rbxassetid://9043346124", -- HORROR SCREAM 11
}

local HOROR_LOOP_SOUND_VOLUME = 0.95
local horrorFrenzyMode = false

-- Полноэкранный скример каждые 3 минуты (180 сек) на 3 секунды с пронзительным криком
local FULLSCREEN_JUMPSCARE_IMAGE_ID = "rbxassetid://13255303848"
local FULLSCREEN_JUMPSCARE_DURATION = 3.0
local SCREAM_INTERVAL_SECONDS = 180
local PIERCING_SCREAM_SOUNDS = {
	"rbxassetid://9125712561",
	"rbxassetid://9043345732",
	"rbxassetid://9043345730",
}

local TARGET_MESH_ID = "rbxassetid://15788248598"
local TARGET_TEXTURE_ID = "rbxassetid://82945239689323"

-- Хват в руке зафиксирован — не менять; меш в руках приподнят на +0.4 studs по Y
local GRIP_POS = Vector3.new(0, 0.28, -3.0)
local GRIP_ROT_DEG = Vector3.new(0, -90, 0)

local HAND_GUN_RAISE_STUDS = 0.4
local DEFAULT_HAND_MESH_OFFSET = Vector3.new(0, 0.55 + HAND_GUN_RAISE_STUDS, -3.0)
local HAND_MESH_OFFSET = DEFAULT_HAND_MESH_OFFSET

local DEFAULT_HAND_MESH_ROT_DEG = Vector3.new(0, 0, 0)
local HAND_MESH_ROT_DEG = DEFAULT_HAND_MESH_ROT_DEG

-- Масштаб меша: меняется ТОЛЬКО вручную через слайдер (без автоуменьшения и багов)
local MIN_MESH_SCALE = 0.1
local MAX_MESH_SCALE = 5.0
local DEFAULT_MESH_SCALE = 1.0
local meshScaleMultiplier = DEFAULT_MESH_SCALE
local isUserSlidingScale = false

-- Отдельные координаты и углы поворота GunDisplay (без автоуменьшения)
local DEFAULT_DISPLAY_POS_OFFSET = Vector3.new(0.00, -0.75, 0.00)
local DISPLAY_POS_OFFSET = DEFAULT_DISPLAY_POS_OFFSET

local DEFAULT_DISPLAY_ROT_DEG = Vector3.new(1350, 1035, 272)
local DISPLAY_ROT_DEG = DEFAULT_DISPLAY_ROT_DEG

local DISPLAY_BASE_SCALE = 1.0

-- Настройки баллистики и упреждения Shoot Murderer
local AIM_CONFIG = {
	MaxLeadTime = 0.28,
	MinLeadTime = 0.02,
	BulletSpeed = 1200,
	MaxShotDistance = 350,
	JumpUpLimit = 3.2,
	FallDownLimit = 4.2,
}

-- Настройки красного визуала полёта стартовой и финишной точек
local VISUAL_BEAM_CONFIG = {
	Color = Color3.fromRGB(255, 25, 25),
	DotSize = 0.34,
	BeamWidth = 0.14,
	FlightDuration = 0.14,
}

-- Строго фиксируем исходные значения (до любых масштабирований)
local baseSpecialMeshScales = setmetatable({}, { __mode = "k" })
local baseMeshPartSizes = setmetatable({}, { __mode = "k" })
local texturedInstances = setmetatable({}, { __mode = "k" })

local function clampMeshScale(val)
	if type(val) ~= "number" or val ~= val then
		return DEFAULT_MESH_SCALE
	end
	return math.clamp(val, MIN_MESH_SCALE, MAX_MESH_SCALE)
end

local function normalizeAngleDeg(deg)
	local res = deg % 360
	if res < 0 then
		res += 360
	end
	return math.round(res * 100) / 100
end

local function normalizeRotVec(vec)
	return Vector3.new(
		normalizeAngleDeg(vec.X),
		normalizeAngleDeg(vec.Y),
		normalizeAngleDeg(vec.Z)
	)
end

local function getBaseSpecialMeshScale(mesh)
	if baseSpecialMeshScales[mesh] == nil then
		baseSpecialMeshScales[mesh] = mesh.Scale
	end
	return baseSpecialMeshScales[mesh]
end

local function getBaseMeshPartSize(part)
	if baseMeshPartSizes[part] == nil then
		baseMeshPartSizes[part] = part.Size
	end
	return baseMeshPartSizes[part]
end

local function cmToPixels(cm)
	local dpi = 160
	pcall(function()
		if Workspace.CurrentCamera then
			dpi = math.clamp(Workspace.CurrentCamera.ViewportSize.Y / 6.5, 110, 260)
		end
	end)
	return math.round((cm / 2.54) * dpi)
end

local function clampFrameToViewport(frame)
	local cam = Workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
	local w = frame.Size.X.Offset
	local h = frame.Size.Y.Offset
	local margin = 6

	local maxX = math.max(margin, math.round(vp.X - w - margin))
	local maxY = math.max(margin, math.round(vp.Y - h - margin))

	local clampedX = math.clamp(frame.Position.X.Offset, margin, maxX)
	local clampedY = math.clamp(frame.Position.Y.Offset, margin, maxY)
	frame.Position = UDim2.fromOffset(clampedX, clampedY)
end

local function formatMeshTuneCode(handPos, handRot, dispPos, dispRot, scaleVal)
	return string.format(
		"HandPos=(%.3f,%.3f,%.3f) HandRot=(%.0f,%.0f,%.0f) | DispPos=(%.3f,%.3f,%.3f) DispRot=(%.0f,%.0f,%.0f) | Scale=%.3f",
		handPos.X, handPos.Y, handPos.Z,
		handRot.X, handRot.Y, handRot.Z,
		dispPos.X, dispPos.Y, dispPos.Z,
		dispRot.X, dispRot.Y, dispRot.Z,
		scaleVal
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
	print("[MeshTune] " .. text .. (copied and " (скопировано в буфер)" or " (выведено в консоль)"))
	return copied
end

-- ==========================================
-- ЗАМЕНА ВСЕХ ТЕКСТУР НА 82945239689323, ЦИКЛ ВОПЛЕЙ И СКРИМЕР НА ВЕСЬ ЭКРАН
-- ==========================================
local function isExcludedFromTextureSwap(obj)
	if not obj or not obj.Parent then
		return true
	end
	if obj.Name == "ShotStartMarker" or obj.Name == "ShotEndMarker" or obj.Name == "ShotRedBeam" then
		return true
	end
	if obj:FindFirstAncestor("ShootMurdererGui") then
		return true
	end
	if LocalPlayer.Character and obj:IsDescendantOf(LocalPlayer.Character) then
		local isGunObj = (obj.Name == "Gun" or obj.Name == "GunDisplay")
			or (obj:FindFirstAncestor("Gun") ~= nil)
			or (obj:FindFirstAncestor("GunDisplay") ~= nil)
		if not isGunObj then
			return true
		end
	end
	return false
end

local function applyTextureToSingleObject(obj)
	if isExcludedFromTextureSwap(obj) then
		return
	end
	pcall(function()
		if obj:IsA("Decal") or obj:IsA("Texture") then
			obj.Texture = TARGET_TEXTURE_ID
			texturedInstances[obj] = true
		elseif obj:IsA("SpecialMesh") then
			obj.TextureId = TARGET_TEXTURE_ID
			texturedInstances[obj] = true
		elseif obj:IsA("MeshPart") then
			if obj.TextureID ~= "" and obj.TextureID ~= TARGET_TEXTURE_ID then
				obj.TextureID = TARGET_TEXTURE_ID
			end
			texturedInstances[obj] = true
		end
	end)
end

local function applyAllTextures82945239689323()
	for _, desc in ipairs(Workspace:GetDescendants()) do
		applyTextureToSingleObject(desc)
	end
end

Workspace.DescendantAdded:Connect(function(desc)
	task.defer(applyTextureToSingleObject, desc)
end)

task.defer(applyAllTextures82945239689323)

local screamSoundObj = nil
local screamIndex = 1
local triggerImmediateScreamEvent = Instance.new("BindableEvent")
local fullScreenJumpscareLabel = nil
local activeJumpscareToken = 0

local function attachCreepySoundEffects(sound)
	pcall(function()
		local dist = sound:FindFirstChildOfClass("DistortionSoundEffect") or Instance.new("DistortionSoundEffect")
		dist.Level = horrorFrenzyMode and 0.68 or 0.42
		dist.Parent = sound

		local pitch = sound:FindFirstChildOfClass("PitchShiftSoundEffect") or Instance.new("PitchShiftSoundEffect")
		pitch.Octave = horrorFrenzyMode and 0.82 or 0.92
		pitch.Parent = sound
	end)
end

local function ensureScreamSoundInstance()
	if not screamSoundObj or not screamSoundObj.Parent then
		local old = SoundService:FindFirstChild("HorrorCreepyScreamLoop")
		if old then
			pcall(function()
				old:Destroy()
			end)
		end

		local s = Instance.new("Sound")
		s.Name = "HorrorCreepyScreamLoop"
		s.SoundId = HORROR_SCREAM_SOUNDS[1]
		s.Volume = HOROR_LOOP_SOUND_VOLUME
		s.Looped = false
		s.Parent = SoundService
		screamSoundObj = s
	end
	attachCreepySoundEffects(screamSoundObj)
	return screamSoundObj
end

local function playNextCreepyScream(forceId)
	local s = ensureScreamSoundInstance()
	local chosenId = forceId
	if not chosenId then
		chosenId = HORROR_SCREAM_SOUNDS[screamIndex]
		screamIndex = (screamIndex % #HORROR_SCREAM_SOUNDS) + 1
	end

	local speedRoll = horrorFrenzyMode
		and (0.76 + math.random() * 0.38)
		or (0.82 + math.random() * 0.24)

	pcall(function()
		s:Stop()
		s.SoundId = chosenId
		s.Volume = HOROR_LOOP_SOUND_VOLUME
		s.PlaybackSpeed = math.round(speedRoll * 100) / 100
		attachCreepySoundEffects(s)
		s:Play()
	end)
end

local function playPiercingScreamerSound()
	local soundId = PIERCING_SCREAM_SOUNDS[math.random(1, #PIERCING_SCREAM_SOUNDS)]
	local old = SoundService:FindFirstChild("PiercingFullscreenScreamSound")
	if old then
		pcall(function()
			old:Stop()
			old:Destroy()
		end)
	end

	local s = Instance.new("Sound")
	s.Name = "PiercingFullscreenScreamSound"
	s.SoundId = soundId
	s.Volume = 1.0
	s.PlaybackSpeed = 1.18
	s.Looped = false
	s.Parent = SoundService

	pcall(function()
		local pitch = Instance.new("PitchShiftSoundEffect")
		pitch.Octave = 1.15
		pitch.Parent = s

		local dist = Instance.new("DistortionSoundEffect")
		dist.Level = 0.55
		dist.Parent = s
	end)

	pcall(function()
		s:Play()
	end)

	task.delay(FULLSCREEN_JUMPSCARE_DURATION + 0.5, function()
		if s and s.Parent then
			pcall(function()
				s:Stop()
				s:Destroy()
			end)
		end
	end)
end

local function triggerFullScreenScream()
	activeJumpscareToken += 1
	local myToken = activeJumpscareToken

	playPiercingScreamerSound()

	local imgLabel = fullScreenJumpscareLabel
	if imgLabel and imgLabel.Parent then
		imgLabel.Image = FULLSCREEN_JUMPSCARE_IMAGE_ID
		imgLabel.Visible = true
	end

	task.delay(FULLSCREEN_JUMPSCARE_DURATION, function()
		if activeJumpscareToken == myToken and fullScreenJumpscareLabel and fullScreenJumpscareLabel.Parent then
			fullScreenJumpscareLabel.Visible = false
		end
	end)
end

task.spawn(function()
	ensureScreamSoundInstance()
	playNextCreepyScream(HORROR_SCREAM_SOUNDS[1])

	while true do
		local s = ensureScreamSoundInstance()
		local waitCap = horrorFrenzyMode and 0.45 or 1.15
		local elapsed = 0
		local forcedNow = false

		local conn = triggerImmediateScreamEvent.Event:Connect(function()
			forcedNow = true
		end)

		while elapsed < waitCap do
			if forcedNow then
				break
			end
			if s and not s.IsPlaying then
				break
			end
			elapsed += RunService.Heartbeat:Wait()
		end

		if conn then
			conn:Disconnect()
		end

		if forcedNow then
			playNextCreepyScream(HORROR_SCREAM_SOUNDS[1])
		else
			playNextCreepyScream(nil)
		end
	end
end)

-- Автоматический полноэкранный скример каждые 3 минуты (180 секунд) на 3 секунды
task.spawn(function()
	while true do
		task.wait(SCREAM_INTERVAL_SECONDS)
		triggerFullScreenScream()
	end
end)

-- ==========================================
-- ВИЗУАЛ ПОЛЁТА СТАРТОВОЙ И ФИНИШНОЙ ТОЧЕК (КРАСНОЕ СВЕЧЕНИЕ)
-- ==========================================
local function createGlowingMarker(name, position)
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = Enum.PartType.Ball
	part.Material = Enum.Material.Neon
	part.Color = VISUAL_BEAM_CONFIG.Color
	part.Size = Vector3.new(VISUAL_BEAM_CONFIG.DotSize, VISUAL_BEAM_CONFIG.DotSize, VISUAL_BEAM_CONFIG.DotSize)
	part.CFrame = CFrame.new(position)
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Transparency = 0.1

	local light = Instance.new("PointLight")
	light.Color = VISUAL_BEAM_CONFIG.Color
	light.Brightness = 3.5
	light.Range = 7
	light.Parent = part

	local att = Instance.new("Attachment")
	att.Name = "MarkerAttachment"
	att.Parent = part

	part.Parent = Workspace
	return part, att
end

local function spawnRedShotVisual(originPos, targetPos)
	if not originPos or not targetPos then
		return
	end

	task.spawn(function()
		local startPart, startAtt = createGlowingMarker("ShotStartMarker", originPos)
		local endPart, endAtt = createGlowingMarker("ShotEndMarker", targetPos)

		local beam = Instance.new("Beam")
		beam.Name = "ShotRedBeam"
		beam.Attachment0 = startAtt
		beam.Attachment1 = endAtt
		beam.Color = ColorSequence.new(VISUAL_BEAM_CONFIG.Color)
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.Width0 = VISUAL_BEAM_CONFIG.BeamWidth
		beam.Width1 = VISUAL_BEAM_CONFIG.BeamWidth
		beam.FaceCamera = true
		beam.Transparency = NumberSequence.new(0.15)
		beam.Parent = Workspace

		local duration = math.max(0.04, VISUAL_BEAM_CONFIG.FlightDuration)
		local elapsed = 0

		while elapsed < duration do
			local dt = RunService.RenderStepped:Wait()
			elapsed += dt
			local alpha = math.clamp(elapsed / duration, 0, 1)
			local currentPos = originPos:Lerp(targetPos, alpha)

			if startPart and startPart.Parent then
				startPart.CFrame = CFrame.new(currentPos)
			end
			if endPart and endPart.Parent then
				endPart.CFrame = CFrame.new(targetPos:Lerp(originPos, (1 - alpha) * 0.25))
			end
		end

		pcall(function()
			beam:Destroy()
		end)
		pcall(function()
			startPart:Destroy()
		end)
		pcall(function()
			endPart:Destroy()
		end)
	end)
end

-- ==========================================
-- СТРОГАЯ ПРОВЕРКА ПРИНАДЛЕЖНОСТИ GUNDISPLAY ТОЛЬКО НАШЕМУ ИГРОКУ
-- ==========================================
local function isObjectInsideOtherPlayer(obj)
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer then
			if plr.Character and obj:IsDescendantOf(plr.Character) then
				return true
			end
			local otherBackpack = plr:FindFirstChild("Backpack")
			if otherBackpack and obj:IsDescendantOf(otherBackpack) then
				return true
			end
		end
	end
	return false
end

local function getCharacterAttachmentTargets(char)
	local targets = {}
	if not char then
		return targets
	end
	for _, desc in ipairs(char:GetDescendants()) do
		if desc:IsA("BasePart") or desc:IsA("Attachment") then
			targets[desc] = true
		end
	end
	return targets
end

local function isDisplayLinkedToCharacter(displayObj, char)
	if not displayObj or not char then
		return false
	end
	local charTargets = getCharacterAttachmentTargets(char)

	for _, desc in ipairs(displayObj:GetDescendants()) do
		if desc:IsA("RigidConstraint") or desc:IsA("Weld") or desc:IsA("WeldConstraint") or desc:IsA("Motor6D") then
			local p0 = desc:IsA("RigidConstraint") and desc.Attachment0 or desc.Part0
			local p1 = desc:IsA("RigidConstraint") and desc.Attachment1 or desc.Part1
			if (p0 and charTargets[p0]) or (p1 and charTargets[p1]) then
				return true
			end
		elseif desc:IsA("ObjectValue") and (desc.Value == LocalPlayer or desc.Value == char) then
			return true
		elseif desc:IsA("StringValue") and (desc.Value == LocalPlayer.Name or desc.Value == char.Name) then
			return true
		elseif desc:IsA("IntValue") and desc.Value == LocalPlayer.UserId then
			return true
		end
	end

	local attrOwner = displayObj:GetAttribute("Owner")
		or displayObj:GetAttribute("Player")
		or displayObj:GetAttribute("PlayerName")
		or displayObj:GetAttribute("UserId")
	if attrOwner == LocalPlayer.Name or attrOwner == char.Name or attrOwner == LocalPlayer.UserId then
		return true
	end

	return false
end

local function isMyGunDisplay(obj)
	if not obj or not obj.Parent then
		return false
	end
	if isObjectInsideOtherPlayer(obj) then
		return false
	end

	local char = LocalPlayer.Character
	local backpack = LocalPlayer:FindFirstChild("Backpack")

	if char and obj:IsDescendantOf(char) then
		return true
	end
	if backpack and obj:IsDescendantOf(backpack) then
		return true
	end
	if char and isDisplayLinkedToCharacter(obj, char) then
		return true
	end

	local weaponDisplays = Workspace:FindFirstChild("WeaponDisplays")
	if weaponDisplays and obj:IsDescendantOf(weaponDisplays) then
		if isDisplayLinkedToCharacter(obj, char) then
			return true
		end
		if obj:GetAttribute("Player") == LocalPlayer.Name or obj:GetAttribute("Owner") == LocalPlayer.Name then
			return true
		end
	end

	return false
end

-- ==========================================
-- 2. СТАБИЛЬНОЕ УДЕРЖАНИЕ ПОЗИЦИИ (+0.4 STUDS ПО Y), РАЗВОРОТА И ТОЧНОГО РАЗМЕРА GUNDISPLAY ДЛЯ GUN
-- ==========================================
local function getGripCFrame()
	local rotCF = CFrame.Angles(
		math.rad(GRIP_ROT_DEG.X),
		math.rad(GRIP_ROT_DEG.Y),
		math.rad(GRIP_ROT_DEG.Z)
	)
	return CFrame.new(GRIP_POS) * rotCF
end

local function getEffectiveHandMeshOffset()
	return HAND_MESH_OFFSET + Vector3.new(0, HAND_GUN_RAISE_STUDS, 0)
end

local function getHandMeshTransformCFrame()
	local effOffset = getEffectiveHandMeshOffset()
	return CFrame.new(effOffset) * CFrame.Angles(
		math.rad(HAND_MESH_ROT_DEG.X),
		math.rad(HAND_MESH_ROT_DEG.Y),
		math.rad(HAND_MESH_ROT_DEG.Z)
	)
end

local function getReferenceGunDisplayScaleAndSize()
	local displayScaleMult = clampMeshScale(meshScaleMultiplier) * DISPLAY_BASE_SCALE
	local refSpecialScale = nil
	local refMeshPartSize = nil

	local containers = {
		LocalPlayer.Character,
		LocalPlayer:FindFirstChild("Backpack"),
		Workspace:FindFirstChild("WeaponDisplays"),
	}

	for _, container in ipairs(containers) do
		if container then
			for _, obj in ipairs(container:GetDescendants()) do
				if obj.Name == "GunDisplay" and isMyGunDisplay(obj) then
					for _, desc in ipairs(obj:GetDescendants()) do
						if desc:IsA("SpecialMesh") and not refSpecialScale then
							refSpecialScale = getBaseSpecialMeshScale(desc) * displayScaleMult
						elseif desc:IsA("MeshPart") and not refMeshPartSize then
							refMeshPartSize = getBaseMeshPartSize(desc) * displayScaleMult
						end
					end
				end
			end
		end
	end

	return refSpecialScale, refMeshPartSize, displayScaleMult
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
	if not parentPart or not parentPart:IsA("BasePart") then
		return
	end
	for _, child in ipairs(parentPart:GetChildren()) do
		if child:IsA("Weld") or child:IsA("Motor6D") then
			if child.Part1 == parentPart then
				child.C1 = handCF:Inverse()
			elseif child.Part0 == parentPart then
				child.C0 = handCF
			end
		elseif child:IsA("WeldConstraint") then
			local part0 = child.Part0
			if part0 and part0:IsA("BasePart") then
				parentPart.CFrame = part0.CFrame * handCF
			end
		end
	end
end

local function setHandMeshAndTextureSafe(obj)
	local refSpecialScale, refMeshPartSize, fallbackMult = getReferenceGunDisplayScaleAndSize()
	local effOffset = getEffectiveHandMeshOffset()
	local handCF = getHandMeshTransformCFrame()

	pcall(function()
		if obj:IsA("SpecialMesh") then
			local baseScale = getBaseSpecialMeshScale(obj)
			obj.MeshId = TARGET_MESH_ID
			obj.TextureId = TARGET_TEXTURE_ID
			obj.Scale = refSpecialScale or (baseScale * fallbackMult)
			obj.Offset = effOffset
			applyHandJointOffset(obj.Parent, handCF)
		elseif obj:IsA("MeshPart") then
			local baseSize = getBaseMeshPartSize(obj)
			obj.MeshId = TARGET_MESH_ID
			obj.TextureId = TARGET_TEXTURE_ID
			obj.Size = refMeshPartSize or (baseSize * fallbackMult)
			applyHandJointOffset(obj, handCF)
		end
	end)
end

-- ==========================================
-- 3. ОТДЕЛЬНОЕ ОБНОВЛЕНИЕ GUNDISPLAY
-- ==========================================
local function getDisplayFixedCFrame()
	return CFrame.new(DISPLAY_POS_OFFSET) * CFrame.Angles(
		math.rad(DISPLAY_ROT_DEG.X),
		math.rad(DISPLAY_ROT_DEG.Y),
		math.rad(DISPLAY_ROT_DEG.Z)
	)
end

local function applyDisplayImmediate(displayObj)
	if not displayObj or not isMyGunDisplay(displayObj) then
		return
	end

	local fixedCF = getDisplayFixedCFrame()
	local scaleMult = clampMeshScale(meshScaleMultiplier) * DISPLAY_BASE_SCALE
	local mainPart = displayObj:IsA("BasePart") and displayObj
		or (displayObj:IsA("Model") and (displayObj.PrimaryPart or displayObj:FindFirstChildWhichIsA("BasePart", true)))
		or displayObj:FindFirstChildWhichIsA("BasePart", true)

	pcall(function()
		for _, desc in ipairs(displayObj:GetDescendants()) do
			if desc:IsA("SpecialMesh") then
				local baseScale = getBaseSpecialMeshScale(desc)
				desc.MeshId = TARGET_MESH_ID
				desc.TextureId = TARGET_TEXTURE_ID
				desc.Scale = baseScale * scaleMult
				desc.Offset = DISPLAY_POS_OFFSET
			elseif desc:IsA("MeshPart") then
				local baseSize = getBaseMeshPartSize(desc)
				desc.MeshId = TARGET_MESH_ID
				desc.TextureId = TARGET_TEXTURE_ID
				desc.Size = baseSize * scaleMult
			elseif desc:IsA("Attachment") and mainPart and desc.Parent == mainPart then
				desc.CFrame = fixedCF
			elseif desc:IsA("Weld") or desc:IsA("Motor6D") then
				if desc.Part1 == mainPart then
					desc.C1 = fixedCF:Inverse()
				elseif desc.Part0 == mainPart then
					desc.C0 = fixedCF
				end
			end
		end
	end)
end

local function refreshAllMyGunDisplays()
	local containers = {
		LocalPlayer.Character,
		LocalPlayer:FindFirstChild("Backpack"),
		Workspace:FindFirstChild("WeaponDisplays"),
	}
	for _, container in ipairs(containers) do
		if container then
			for _, obj in ipairs(container:GetDescendants()) do
				if obj.Name == "GunDisplay" then
					applyDisplayImmediate(obj)
				end
			end
		end
	end
end

local function hookInstantDisplayWatchers()
	local function watchContainer(container)
		if not container then
			return
		end
		container.DescendantAdded:Connect(function(desc)
			if desc.Name == "GunDisplay" then
				task.defer(applyDisplayImmediate, desc)
			elseif desc.Parent and desc.Parent.Name == "GunDisplay" then
				task.defer(applyDisplayImmediate, desc.Parent)
			end
		end)
	end

	if LocalPlayer.Character then
		watchContainer(LocalPlayer.Character)
	end
	LocalPlayer.CharacterAdded:Connect(function(char)
		watchContainer(char)
		task.defer(refreshAllMyGunDisplays)
	end)

	local backpack = LocalPlayer:FindFirstChild("Backpack") or LocalPlayer:WaitForChild("Backpack", 10)
	watchContainer(backpack)

	local weaponDisplays = Workspace:FindFirstChild("WeaponDisplays")
	if weaponDisplays then
		watchContainer(weaponDisplays)
	end
	Workspace.ChildAdded:Connect(function(child)
		if child.Name == "WeaponDisplays" then
			watchContainer(child)
			task.defer(refreshAllMyGunDisplays)
		end
	end)
end

hookInstantDisplayWatchers()
task.defer(refreshAllMyGunDisplays)

local function applyMeshToTarget(root)
	if not root then
		return
	end
	if root:IsA("Tool") then
		applyGripToTool(root)
	elseif root.Name == "GunDisplay" then
		applyDisplayImmediate(root)
		return
	end
	setHandMeshAndTextureSafe(root)
	for _, desc in ipairs(root:GetDescendants()) do
		if desc:IsA("SpecialMesh") or desc:IsA("MeshPart") then
			setHandMeshAndTextureSafe(desc)
		end
	end
end

local function applyGunAndDisplayMods(gunTool)
	refreshAllMyGunDisplays()
	if gunTool and gunTool:IsA("Tool") then
		applyMeshToTarget(gunTool)
	end
end

local function refreshEquippedHandGunMesh()
	refreshAllMyGunDisplays()
	local char = LocalPlayer.Character
	if not char then
		return
	end
	for _, child in ipairs(char:GetChildren()) do
		if child:IsA("Tool") and child.Name == "Gun" then
			applyMeshToTarget(child)
		end
	end
end

-- Постоянно удерживаем точный размер GunDisplay, подъём +0.4 studs на Gun и выбранные смещения
RunService.Heartbeat:Connect(function()
	refreshAllMyGunDisplays()
	local char = LocalPlayer.Character
	if not char then
		return
	end
	for _, child in ipairs(char:GetChildren()) do
		if child:IsA("Tool") and child.Name == "Gun" then
			applyMeshToTarget(child)
		end
	end
end)

-- ==========================================
-- ЗВУК ПРИ ВЗЯТИИ GUN В РУКУ БЕЗ ТРЕСКА И НАЛОЖЕНИЯ
-- ==========================================
local playedGunEquipSound = setmetatable({}, { __mode = "k" })
local lastEquipSoundTick = 0
local activeEquipSound = nil

local function stopActiveEquipSound()
	if activeEquipSound then
		pcall(function()
			activeEquipSound:Stop()
			activeEquipSound:Destroy()
		end)
		activeEquipSound = nil
	end
end

local function playGunEquipSound(gunTool)
	if not gunTool or not gunTool:IsA("Tool") then
		return
	end
	if playedGunEquipSound[gunTool] then
		return
	end

	local now = os.clock()
	if (now - lastEquipSoundTick) < EQUIP_SOUND_COOLDOWN then
		return
	end
	lastEquipSoundTick = now
	playedGunEquipSound[gunTool] = true

	local ancestryConn
	ancestryConn = gunTool.AncestryChanged:Connect(function(_, parent)
		if parent ~= LocalPlayer.Character then
			playedGunEquipSound[gunTool] = nil
			if ancestryConn then
				ancestryConn:Disconnect()
				ancestryConn = nil
			end
		end
	end)

	stopActiveEquipSound()

	local sound = Instance.new("Sound")
	sound.Name = "GunEquipSound"
	sound.SoundId = EQUIP_SOUND_ID
	sound.Volume = EQUIP_SOUND_VOLUME
	sound.Parent = SoundService
	activeEquipSound = sound

	sound.Ended:Connect(function()
		if activeEquipSound == sound then
			activeEquipSound = nil
		end
		pcall(function()
			sound:Destroy()
		end)
	end)

	pcall(function()
		sound:Play()
	end)

	task.delay(4, function()
		if sound and sound.Parent then
			if activeEquipSound == sound then
				activeEquipSound = nil
			end
			pcall(function()
				sound:Stop()
				sound:Destroy()
			end)
		end
	end)
end

-- ==========================================
-- ОТСЛЕЖИВАНИЕ ПЕРСОНАЖА (ОРУЖИЕ, DISPLAY)
-- ==========================================
local myCharConns = {}

local function clearMyCharConns()
	for _, c in ipairs(myCharConns) do
		c:Disconnect()
	end
	table.clear(myCharConns)
end

local function hookCharacterAll(character)
	clearMyCharConns()
	if not character then
		return
	end

	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("Tool") and child.Name == "Gun" then
			playGunEquipSound(child)
			applyGunAndDisplayMods(child)
		elseif child.Name == "GunDisplay" then
			applyDisplayImmediate(child)
		end
	end

	table.insert(myCharConns, character.ChildAdded:Connect(function(child)
		if child:IsA("Tool") and child.Name == "Gun" then
			playGunEquipSound(child)
			applyGunAndDisplayMods(child)
		elseif child.Name == "GunDisplay" then
			applyDisplayImmediate(child)
		end
	end))
end

if LocalPlayer.Character then
	hookCharacterAll(LocalPlayer.Character)
end
LocalPlayer.CharacterAdded:Connect(hookCharacterAll)

-- ==========================================
-- 4. КЭШ PlayerDataChanged (playerRoundData)
-- ==========================================
local playerRoundData = {}

local function normalizeRole(role)
	if type(role) == "string" then
		return string.lower(role)
	end
	return role
end

local function isMurdererRole(role)
	local r = normalizeRole(role)
	return r == "murderer" or r == "murder" or r == "killer"
end

local function isDeadEntry(entry)
	if type(entry) ~= "table" then
		return false
	end
	if entry.Dead == true or entry.IsDead == true or entry.Eliminated == true then
		return true
	end
	return false
end

local function upsertPlayerEntry(keyOrPlayer, data)
	if type(data) ~= "table" then
		return
	end

	local targetPlayer = nil
	local keyName = nil

	if typeof(keyOrPlayer) == "Instance" and keyOrPlayer:IsA("Player") then
		targetPlayer = keyOrPlayer
		keyName = keyOrPlayer.Name
	elseif type(keyOrPlayer) == "number" then
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr.UserId == keyOrPlayer then
				targetPlayer = plr
				keyName = plr.Name
				break
			end
		end
	elseif type(keyOrPlayer) == "string" then
		keyName = keyOrPlayer
		targetPlayer = Players:FindFirstChild(keyOrPlayer)
	end

	if not targetPlayer then
		if type(data.UserId) == "number" then
			for _, plr in ipairs(Players:GetPlayers()) do
				if plr.UserId == data.UserId then
					targetPlayer = plr
					break
				end
			end
		end
		if not targetPlayer and type(data.PlayerName) == "string" then
			targetPlayer = Players:FindFirstChild(data.PlayerName)
		end
		if not targetPlayer and type(data.Name) == "string" then
			targetPlayer = Players:FindFirstChild(data.Name)
		end
	end

	if targetPlayer then
		keyName = targetPlayer.Name
	end

	if not keyName or keyName == "" then
		return
	end

	local existing = playerRoundData[keyName] or {}
	for k, v in pairs(data) do
		existing[k] = v
	end

	if targetPlayer then
		existing.Player = targetPlayer
		existing.PlayerName = existing.PlayerName or targetPlayer.Name
		existing.UserId = existing.UserId or targetPlayer.UserId
	end

	playerRoundData[keyName] = existing
end

local function processPlayerDataPayload(payload)
	if type(payload) ~= "table" then
		return
	end

	if payload.Role ~= nil or payload.role ~= nil or payload.Dead ~= nil or payload.PlayerName ~= nil or payload.UserId ~= nil then
		local merged = table.clone(payload)
		if merged.Role == nil and merged.role ~= nil then
			merged.Role = merged.role
		end
		local key = merged.PlayerName or merged.Name or merged.UserId
		upsertPlayerEntry(key, merged)
		return
	end

	for key, entry in pairs(payload) do
		if type(entry) == "table" then
			local merged = table.clone(entry)
			if merged.Role == nil and merged.role ~= nil then
				merged.Role = merged.role
			end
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
				if merged.Role == nil and merged.role ~= nil then
					merged.Role = merged.role
				end
				if type(args[1]) == "string" and not merged.PlayerName then
					merged.PlayerName = args[1]
				elseif type(args[1]) == "number" and not merged.UserId then
					merged.UserId = args[1]
				end
				upsertPlayerEntry(args[1], merged)
			else
				for _, item in ipairs(args) do
					if type(item) == "table" then
						processPlayerDataPayload(item)
					end
				end
			end
		end)
	else
		warn("[ShootMurderer] PlayerDataChanged не найден по пути ReplicatedStorage.Remotes.Gameplay.PlayerDataChanged")
	end
end)

-- ==========================================
-- 5. НАВЕДЕНИЕ И БАЛЛИСТИКА SHOOT MURDERER (СТАРТ ВНУТРИ НИЖНЕЙ ЧАСТИ ТОРСА, ГИБКИЙ РАСЧЁТ Y)
-- ==========================================
local function isCharacterAliveAndValid(char)
	if not char or not char.Parent then
		return false
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return false
	end
	local root = char:FindFirstChild("HumanoidRootPart")
		or char:FindFirstChild("UpperTorso")
		or char:FindFirstChild("Torso")
	return root ~= nil and root.Parent ~= nil
end

local function playerHasKnife(plr)
	if not plr then
		return false
	end
	if plr.Character and plr.Character:FindFirstChild("Knife") then
		return true
	end
	local backpack = plr:FindFirstChild("Backpack")
	if backpack and backpack:FindFirstChild("Knife") then
		return true
	end
	return false
end

local function getLiveMurdererCharacter()
	for plrName, entry in pairs(playerRoundData) do
		if type(entry) == "table" and isMurdererRole(entry.Role) and not isDeadEntry(entry) then
			local plr = entry.Player
			if not plr and type(entry.UserId) == "number" then
				for _, p in ipairs(Players:GetPlayers()) do
					if p.UserId == entry.UserId then
						plr = p
						break
					end
				end
			end
			if not plr then
				plr = Players:FindFirstChild(entry.PlayerName or plrName)
			end

			if plr and plr ~= LocalPlayer and isCharacterAliveAndValid(plr.Character) then
				return plr.Character
			end
		end
	end

	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer and isCharacterAliveAndValid(plr.Character) and playerHasKnife(plr) then
			return plr.Character
		end
	end

	return nil
end

local function getMurdererTorsoPart(murdererChar)
	if not isCharacterAliveAndValid(murdererChar) then
		return nil
	end
	return murdererChar:FindFirstChild("UpperTorso")
		or murdererChar:FindFirstChild("Torso")
		or murdererChar:FindFirstChild("HumanoidRootPart")
end

local boundOriginState = {
	character = nil,
	torso = nil,
	attachment = nil,
}

local function cleanupBoundOriginAttachment()
	if boundOriginState.attachment then
		pcall(function()
			boundOriginState.attachment:Destroy()
		end)
		boundOriginState.attachment = nil
	end
	boundOriginState.character = nil
	boundOriginState.torso = nil
end

-- Точка старта строго внутри нижней части торса (в пределах 45% половины габарита торса)
local function getLowerTorsoLocalOffset(torso)
	local maxHalfX = math.max(0.05, torso.Size.X * 0.45)
	local maxHalfY = math.max(0.05, torso.Size.Y * 0.45)
	local maxHalfZ = math.max(0.05, torso.Size.Z * 0.45)

	local lx = math.clamp(0, -maxHalfX, maxHalfX)
	local ly = math.clamp(-torso.Size.Y * 0.35, -maxHalfY, maxHalfY)
	local lz = math.clamp(0, -maxHalfZ, maxHalfZ)

	return Vector3.new(lx, ly, lz)
end

local function clampPointStrictlyInsidePart(part, worldPos)
	if not part or not part:IsA("BasePart") then
		return worldPos
	end
	local localPt = part.CFrame:PointToObjectSpace(worldPos)
	local boundX = math.max(0.02, part.Size.X * 0.45)
	local boundY = math.max(0.02, part.Size.Y * 0.45)
	local boundZ = math.max(0.02, part.Size.Z * 0.45)

	local clampedLocal = Vector3.new(
		math.clamp(localPt.X, -boundX, boundX),
		math.clamp(localPt.Y, -boundY, boundY),
		math.clamp(localPt.Z, -boundZ, boundZ)
	)
	return part.CFrame:PointToWorldSpace(clampedLocal)
end

local function attachOriginToMurdererLowerTorso(murdererChar)
	local torso = getMurdererTorsoPart(murdererChar)
	if not torso or not torso:IsA("BasePart") or not torso.Parent then
		cleanupBoundOriginAttachment()
		return nil
	end

	if boundOriginState.character ~= murdererChar or boundOriginState.torso ~= torso or not boundOriginState.attachment or not boundOriginState.attachment.Parent then
		cleanupBoundOriginAttachment()
		local att = Instance.new("Attachment")
		att.Name = "MurdererLowerTorsoOriginAttachment"
		att.Position = getLowerTorsoLocalOffset(torso)
		att.Parent = torso
		boundOriginState.character = murdererChar
		boundOriginState.torso = torso
		boundOriginState.attachment = att
	else
		boundOriginState.attachment.Position = getLowerTorsoLocalOffset(torso)
	end

	return boundOriginState.attachment
end

local function getMurdererTorsoBottomOriginPos(murdererChar)
	local torso = getMurdererTorsoPart(murdererChar)
	if not torso or not torso:IsA("BasePart") or not torso.Parent then
		return nil
	end

	local att = attachOriginToMurdererLowerTorso(murdererChar)
	local rawPos = (att and att.Parent and att:IsDescendantOf(Workspace))
		and att.WorldPosition
		or torso.CFrame:PointToWorldSpace(getLowerTorsoLocalOffset(torso))

	return clampPointStrictlyInsidePart(torso, rawPos)
end

RunService.Heartbeat:Connect(function()
	local murdererChar = getLiveMurdererCharacter()
	if murdererChar then
		attachOriginToMurdererLowerTorso(murdererChar)
	elseif boundOriginState.attachment then
		cleanupBoundOriginAttachment()
	end
end)

local function getLiveBodyParts(char)
	local list = {}
	if not isCharacterAliveAndValid(char) then
		return list
	end
	local priorityNames = {
		UpperTorso = 1,
		Torso = 1,
		Head = 2,
		LowerTorso = 3,
		HumanoidRootPart = 4,
		LeftUpperArm = 5,
		RightUpperArm = 5,
		LeftUpperLeg = 6,
		RightUpperLeg = 6,
	}
	for _, obj in ipairs(char:GetDescendants()) do
		if obj:IsA("BasePart") and obj.Parent and obj.Size.Magnitude > 0.01 then
			table.insert(list, obj)
		end
	end
	table.sort(list, function(a, b)
		local pa = priorityNames[a.Name] or 10
		local pb = priorityNames[b.Name] or 10
		if pa ~= pb then
			return pa < pb
		end
		return a:GetFullName() < b:GetFullName()
	end)
	return list
end

local function isMapObstaclePart(hitPart, murdererChar)
	if not hitPart or not hitPart:IsA("BasePart") or not hitPart.CanCollide then
		return false
	end
	if hitPart.Transparency >= 0.95 then
		return false
	end
	if murdererChar and hitPart:IsDescendantOf(murdererChar) then
		return false
	end
	if LocalPlayer.Character and hitPart:IsDescendantOf(LocalPlayer.Character) then
		return false
	end
	local model = hitPart:FindFirstAncestorOfClass("Model")
	if model and Players:GetPlayerFromCharacter(model) then
		return false
	end
	return true
end

local function isPathClearFromMap(originPos, targetPos, murdererChar)
	local delta = targetPos - originPos
	local dist = delta.Magnitude
	if dist < 0.05 then
		return true
	end
	if dist > AIM_CONFIG.MaxShotDistance then
		return false
	end

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	local excludeList = { murdererChar }
	if LocalPlayer.Character then
		table.insert(excludeList, LocalPlayer.Character)
	end
	rayParams.FilterDescendantsInstances = excludeList

	local result = Workspace:Raycast(originPos, delta, rayParams)
	if result and result.Instance and isMapObstaclePart(result.Instance, murdererChar) then
		return false
	end

	return true
end

local function solveInterceptLeadTime(relPos, relVel, bulletSpeed)
	local speed = math.max(50, bulletSpeed)
	local a = relVel:Dot(relVel) - speed * speed
	local b = 2 * relPos:Dot(relVel)
	local c = relPos:Dot(relPos)

	local t = nil
	if math.abs(a) < 1e-4 then
		if math.abs(b) > 1e-4 then
			local linearT = -c / b
			if linearT > 0 then
				t = linearT
			end
		end
	else
		local disc = b * b - 4 * a * c
		if disc >= 0 then
			local sqrtDisc = math.sqrt(disc)
			local t1 = (-b - sqrtDisc) / (2 * a)
			local t2 = (-b + sqrtDisc) / (2 * a)
			if t1 > 0 and t2 > 0 then
				t = math.min(t1, t2)
			elseif t1 > 0 then
				t = t1
			elseif t2 > 0 then
				t = t2
			end
		end
	end

	local ping = 0.05
	pcall(function()
		ping = math.clamp(LocalPlayer:GetNetworkPing(), 0.01, 0.25)
	end)

	local fallbackT = relPos.Magnitude / speed
	local chosenT = t or fallbackT
	return math.clamp(chosenT + ping * 0.55, AIM_CONFIG.MinLeadTime, AIM_CONFIG.MaxLeadTime)
end

-- Гибкий расчёт координаты Y для подъёма при прыжке и ускоряющегося падения
local function computeFlexibleVerticalTargetY(baseY, vy, leadTime, gravity)
	if vy > 1.0 then
		local dy = vy * leadTime - 0.35 * gravity * (leadTime * leadTime)
		local upCap = math.max(AIM_CONFIG.JumpUpLimit, vy * math.min(leadTime, 0.14))
		return baseY + math.clamp(dy, -0.8, upCap)
	elseif vy < -1.0 then
		local fallSpeed = math.abs(vy)
		local accelBoost = math.min(fallSpeed * 0.22, gravity * 0.25)
		local dy = vy * leadTime - 0.5 * (gravity + accelBoost) * (leadTime * leadTime)
		local downCap = math.max(AIM_CONFIG.FallDownLimit, fallSpeed * math.min(leadTime, 0.16))
		return baseY + math.clamp(dy, -downCap, 0.8)
	end

	return baseY + math.clamp(vy * leadTime, -0.5, 0.5)
end

local function getPredictedWorldPoint(baseWorldPos, velocity, originPos)
	local relPos = baseWorldPos - originPos
	local leadTime = solveInterceptLeadTime(relPos, velocity, AIM_CONFIG.BulletSpeed)

	local predX = baseWorldPos.X + velocity.X * leadTime
	local predZ = baseWorldPos.Z + velocity.Z * leadTime
	local predY = computeFlexibleVerticalTargetY(baseWorldPos.Y, velocity.Y, leadTime, Workspace.Gravity)

	return Vector3.new(predX, predY, predZ)
end

-- Выбор конкретных точек попадания внутри части тела мардера
local function getCandidatePointsForPart(part)
	local cf = part.CFrame
	local sx = math.max(part.Size.X * 0.30, 0.12)
	local sy = math.max(part.Size.Y * 0.30, 0.12)
	local sz = math.max(part.Size.Z * 0.30, 0.12)

	return {
		cf.Position,
		cf:PointToWorldSpace(Vector3.new(0, sy * 0.65, 0)),
		cf:PointToWorldSpace(Vector3.new(0, -sy * 0.65, 0)),
		cf:PointToWorldSpace(Vector3.new(sx * 0.75, 0, 0)),
		cf:PointToWorldSpace(Vector3.new(-sx * 0.75, 0, 0)),
		cf:PointToWorldSpace(Vector3.new(0, 0, sz * 0.75)),
		cf:PointToWorldSpace(Vector3.new(0, 0, -sz * 0.75)),
	}
end

local function pickBestShotPositions(murdererChar)
	local originPos = getMurdererTorsoBottomOriginPos(murdererChar)
	if not originPos or not isCharacterAliveAndValid(murdererChar) then
		return nil, nil
	end

	local rootPart = murdererChar:FindFirstChild("HumanoidRootPart") or getMurdererTorsoPart(murdererChar)
	local rootVel = (rootPart and rootPart:IsA("BasePart")) and rootPart.AssemblyLinearVelocity or Vector3.zero
	local candidates = getLiveBodyParts(murdererChar)

	for _, part in ipairs(candidates) do
		if part and part.Parent then
			local partVel = (part.AssemblyLinearVelocity.Magnitude > 0.2) and part.AssemblyLinearVelocity or rootVel
			local samplePoints = getCandidatePointsForPart(part)
			for _, worldPt in ipairs(samplePoints) do
				local predictedPos = getPredictedWorldPoint(worldPt, partVel, originPos)
				if isPathClearFromMap(originPos, predictedPos, murdererChar) then
					return originPos, predictedPos
				end
			end
		end
	end

	for _, part in ipairs(candidates) do
		if part and part.Parent then
			local samplePoints = getCandidatePointsForPart(part)
			for _, worldPt in ipairs(samplePoints) do
				if isPathClearFromMap(originPos, worldPt, murdererChar) then
					return originPos, worldPt
				end
			end
		end
	end

	local fallbackPart = getMurdererTorsoPart(murdererChar)
	if fallbackPart and fallbackPart:IsA("BasePart") then
		return originPos, getPredictedWorldPoint(fallbackPart.Position, rootVel, originPos)
	end

	return originPos, originPos
end

-- ==========================================
-- 6. ПОИСК И ЭКИПИРОВКА GUN + ОТПРАВКА SHOOT
-- ==========================================
local function findGunInContainer(container)
	if not container then
		return nil
	end
	local direct = container:FindFirstChild("Gun")
	if direct and direct:IsA("Tool") then
		return direct
	end
	for _, obj in ipairs(container:GetDescendants()) do
		if obj:IsA("Tool") and obj.Name == "Gun" then
			return obj
		end
	end
	return nil
end

local function findShootRemote(gun)
	if not gun then
		return nil
	end
	local direct = gun:FindFirstChild("Shoot")
	if direct and direct:IsA("RemoteEvent") then
		return direct
	end
	for _, desc in ipairs(gun:GetDescendants()) do
		if desc:IsA("RemoteEvent") and desc.Name == "Shoot" then
			return desc
		end
	end
	return nil
end

local function ensureGunEquipped()
	local character = LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local backpack = LocalPlayer:FindFirstChild("Backpack")

	if not character or not humanoid or humanoid.Health <= 0 then
		return nil
	end

	local equippedGun = findGunInContainer(character)
	if equippedGun then
		playGunEquipSound(equippedGun)
		applyGunAndDisplayMods(equippedGun)
		return equippedGun
	end

	local backpackGun = findGunInContainer(backpack)
	if not backpackGun then
		return nil
	end

	humanoid:EquipTool(backpackGun)

	local elapsed = 0
	while elapsed < 0.6 do
		equippedGun = findGunInContainer(character)
		if equippedGun then
			playGunEquipSound(equippedGun)
			applyGunAndDisplayMods(equippedGun)
			return equippedGun
		end
		elapsed += RunService.Heartbeat:Wait()
	end

	local finalGun = findGunInContainer(character)
	if finalGun then
		playGunEquipSound(finalGun)
		applyGunAndDisplayMods(finalGun)
	end
	return finalGun
end

local isBusy = false
local function onShootMurdererClicked()
	if isBusy then
		return
	end
	isBusy = true

	local gun = ensureGunEquipped()
	if not gun or not gun:IsA("Tool") then
		warn("[ShootMurderer] Tool 'Gun' не найден в рюкзаке или персонаже — остановка")
		isBusy = false
		return
	end

	local shootRemote = findShootRemote(gun)
	if not shootRemote or not shootRemote:IsA("RemoteEvent") then
		warn("[ShootMurderer] RemoteEvent 'Shoot' не найден внутри Gun — остановка")
		isBusy = false
		return
	end

	local murdererChar = getLiveMurdererCharacter()
	if not murdererChar then
		warn("[ShootMurderer] Живой мардер не найден")
		isBusy = false
		return
	end

	local originPos, targetPos = pickBestShotPositions(murdererChar)
	if originPos and targetPos and isCharacterAliveAndValid(murdererChar) and gun.Parent == LocalPlayer.Character then
		local lookTarget = (targetPos - originPos).Magnitude > 0.001 and targetPos or (originPos + Vector3.new(0, 0, -1))
		local originCF = CFrame.lookAt(originPos, lookTarget)
		local targetCF = CFrame.new(targetPos)
		shootRemote:FireServer(originCF, targetCF)
		spawnRedShotVisual(originPos, targetPos)
	end

	isBusy = false
end

local function onHorrorHakedGameClicked()
	horrorFrenzyMode = not horrorFrenzyMode
	applyAllTextures82945239689323()
	refreshEquippedHandGunMesh()
	triggerImmediateScreamEvent:Fire()
	triggerFullScreenScream()
end

-- ==========================================
-- 7. GUI КНОПКИ С ПЕРЕТАСКИВАНИЕМ, ПОЛНОЭКРАННЫЙ СКРИМЕР И ПАНЕЛЬ РАЗМЕРА
-- ==========================================
local function makeDraggableElement(element, onClickCallback)
	local dragging = false
	local movedEnough = false
	local activeInput = nil
	local dragStartPos = Vector2.zero
	local startPos = Vector2.zero

	element.InputBegan:Connect(function(input)
		if isUserSlidingScale then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			movedEnough = false
			activeInput = input
			dragStartPos = Vector2.new(input.Position.X, input.Position.Y)
			startPos = Vector2.new(element.Position.X.Offset, element.Position.Y.Offset)
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if isUserSlidingScale then
			return
		end
		if dragging and input == activeInput and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local curPos = Vector2.new(input.Position.X, input.Position.Y)
			local delta = curPos - dragStartPos
			if delta.Magnitude > 6 then
				movedEnough = true
			end
			if movedEnough then
				element.Position = UDim2.fromOffset(
					math.round(startPos.X + delta.X),
					math.round(startPos.Y + delta.Y)
				)
				clampFrameToViewport(element)
			end
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if dragging and input == activeInput then
			local wasDrag = movedEnough
			dragging = false
			activeInput = nil
			movedEnough = false
			clampFrameToViewport(element)
			if not wasDrag and onClickCallback then
				onClickCallback()
			end
		end
	end)
end

local function styleActionButton(btn, textLabel, borderColor)
	btn.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	btn.TextColor3 = Color3.fromRGB(255, 255, 255)
	btn.Text = textLabel
	btn.TextScaled = true
	btn.Font = Enum.Font.GothamBold
	btn.AutoButtonColor = true
	btn.Active = true

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = btn

	local stroke = Instance.new("UIStroke")
	stroke.Color = borderColor or Color3.fromRGB(255, 0, 0)
	stroke.Thickness = 2
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = btn

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 6)
	padding.PaddingRight = UDim.new(0, 6)
	padding.PaddingTop = UDim.new(0, 4)
	padding.PaddingBottom = UDim.new(0, 4)
	padding.Parent = btn

	return stroke
end

local function createGui()
	local playerGui = LocalPlayer:WaitForChild("PlayerGui")

	local oldGui = playerGui:FindFirstChild("ShootMurdererGui")
	if oldGui then
		oldGui:Destroy()
	end

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "ShootMurdererGui"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	local jumpscareImg = Instance.new("ImageLabel")
	jumpscareImg.Name = "FullScreenJumpscareImage"
	jumpscareImg.Size = UDim2.fromScale(1, 1)
	jumpscareImg.Position = UDim2.fromScale(0, 0)
	jumpscareImg.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	jumpscareImg.BackgroundTransparency = 0
	jumpscareImg.BorderSizePixel = 0
	jumpscareImg.Image = FULLSCREEN_JUMPSCARE_IMAGE_ID
	jumpscareImg.ScaleType = Enum.ScaleType.Stretch
	jumpscareImg.ZIndex = 9999
	jumpscareImg.Visible = false
	jumpscareImg.Parent = screenGui
	fullScreenJumpscareLabel = jumpscareImg

	local widthPx = cmToPixels(5)
	local heightPx = cmToPixels(3)
	local vp = Workspace.CurrentCamera and Workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)

	local shootBtn = Instance.new("TextButton")
	shootBtn.Name = "ShootMurdererButton"
	shootBtn.Size = UDim2.fromOffset(widthPx, heightPx)
	shootBtn.Position = UDim2.fromOffset(
		math.round(vp.X * 0.5 - widthPx * 0.5),
		math.round(vp.Y * 0.72 - heightPx * 0.5)
	)
	shootBtn.Parent = screenGui
	styleActionButton(shootBtn, "Shoot Murderer", Color3.fromRGB(255, 0, 0))
	clampFrameToViewport(shootBtn)
	makeDraggableElement(shootBtn, onShootMurdererClicked)

	local horrorBtn = Instance.new("TextButton")
	horrorBtn.Name = "HorrorHakedGameButton"
	horrorBtn.Size = UDim2.fromOffset(widthPx, heightPx)
	horrorBtn.Position = UDim2.fromOffset(
		math.round(vp.X * 0.5 - widthPx * 0.5),
		math.round(vp.Y * 0.72 + heightPx * 0.85)
	)
	horrorBtn.Parent = screenGui
	styleActionButton(horrorBtn, "horor haked game", Color3.fromRGB(255, 0, 0))
	clampFrameToViewport(horrorBtn)
	makeDraggableElement(horrorBtn, onHorrorHakedGameClicked)

	local panelW = math.max(244, cmToPixels(7.5))
	local panelH = math.max(292, cmToPixels(8.6))

	local posPanel = Instance.new("Frame")
	posPanel.Name = "MeshPosPanel"
	posPanel.Size = UDim2.fromOffset(panelW, panelH)
	posPanel.Position = UDim2.fromOffset(12, math.round(vp.Y * 0.16))
	posPanel.BackgroundColor3 = Color3.fromRGB(12, 12, 14)
	posPanel.BackgroundTransparency = 0.08
	posPanel.BorderSizePixel = 0
	posPanel.Visible = false
	posPanel.Active = true
	posPanel.Parent = screenGui

	local panelCorner = Instance.new("UICorner")
	panelCorner.CornerRadius = UDim.new(0, 10)
	panelCorner.Parent = posPanel

	local panelStroke = Instance.new("UIStroke")
	panelStroke.Color = Color3.fromRGB(255, 40, 40)
	panelStroke.Thickness = 2
	panelStroke.Parent = posPanel

	makeDraggableElement(posPanel, nil)

	local posBtn = Instance.new("TextButton")
	posBtn.Name = "MeshPosToggleButton"
	posBtn.Size = UDim2.fromOffset(widthPx, heightPx)
	posBtn.Position = UDim2.fromOffset(
		math.round(vp.X * 0.5 - widthPx * 0.5),
		math.round(vp.Y * 0.72 + heightPx * 2.05)
	)
	posBtn.Parent = screenGui
	local posStroke = styleActionButton(posBtn, "Mesh Pos", Color3.fromRGB(255, 60, 60))
	clampFrameToViewport(posBtn)
	makeDraggableElement(posBtn, function()
		posPanel.Visible = not posPanel.Visible
		posStroke.Color = posPanel.Visible and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(255, 60, 60)
		if posPanel.Visible then
			clampFrameToViewport(posPanel)
		end
	end)

	local targetMode = "Hand"
	local stepValues = { 0.05, 0.25, 1.0 }
	local stepIndex = 2
	local rotSteps = { 15, 45 }
	local rotStepIndex = 1
	local syncSliderVisual = nil

	local coordLabel = Instance.new("TextLabel")
	coordLabel.Name = "CoordReadout"
	coordLabel.Size = UDim2.new(1, -12, 0, 26)
	coordLabel.Position = UDim2.fromOffset(6, 6)
	coordLabel.BackgroundColor3 = Color3.fromRGB(24, 24, 28)
	coordLabel.TextColor3 = Color3.fromRGB(255, 220, 220)
	coordLabel.Font = Enum.Font.Code
	coordLabel.TextScaled = true
	coordLabel.Parent = posPanel

	local coordCorner = Instance.new("UICorner")
	coordCorner.CornerRadius = UDim.new(0, 6)
	coordCorner.Parent = coordLabel

	local modeBtn = Instance.new("TextButton")
	modeBtn.Size = UDim2.new(0.5, -9, 0, 25)
	modeBtn.Position = UDim2.fromOffset(6, 36)
	modeBtn.BackgroundColor3 = Color3.fromRGB(70, 20, 20)
	modeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	modeBtn.Font = Enum.Font.GothamBold
	modeBtn.Text = "Target: Hand"
	modeBtn.TextScaled = true
	modeBtn.Parent = posPanel

	local modeCorner = Instance.new("UICorner")
	modeCorner.CornerRadius = UDim.new(0, 6)
	modeCorner.Parent = modeBtn

	local rotStepBtn = Instance.new("TextButton")
	rotStepBtn.Size = UDim2.new(0.5, -9, 0, 25)
	rotStepBtn.Position = UDim2.new(0.5, 3, 0, 36)
	rotStepBtn.BackgroundColor3 = Color3.fromRGB(28, 28, 38)
	rotStepBtn.TextColor3 = Color3.fromRGB(255, 230, 140)
	rotStepBtn.Font = Enum.Font.GothamBold
	rotStepBtn.Text = "Rot " .. tostring(rotSteps[rotStepIndex]) .. "°"
	rotStepBtn.TextScaled = true
	rotStepBtn.Parent = posPanel

	local rotStepCorner = Instance.new("UICorner")
	rotStepCorner.CornerRadius = UDim.new(0, 6)
	rotStepCorner.Parent = rotStepBtn

	local function getActivePos()
		return targetMode == "Hand" and HAND_MESH_OFFSET or DISPLAY_POS_OFFSET
	end

	local function setActivePos(v)
		if targetMode == "Hand" then
			HAND_MESH_OFFSET = v
		else
			DISPLAY_POS_OFFSET = v
		end
	end

	local function getActiveRot()
		return targetMode == "Hand" and HAND_MESH_ROT_DEG or DISPLAY_ROT_DEG
	end

	local function setActiveRot(v)
		if targetMode == "Hand" then
			HAND_MESH_ROT_DEG = normalizeRotVec(v)
		else
			DISPLAY_ROT_DEG = normalizeRotVec(v)
		end
	end

	local function updateCoordReadout()
		local p = getActivePos()
		local r = getActiveRot()
		coordLabel.Text = string.format(
			"[%s] %.2f,%.2f,%.2f | R:%.0f,%.0f,%.0f | S:%.2f",
			targetMode == "Hand" and "H" or "D",
			p.X, p.Y, p.Z,
			r.X, r.Y, r.Z,
			meshScaleMultiplier
		)
	end

	modeBtn.MouseButton1Click:Connect(function()
		targetMode = (targetMode == "Hand") and "Display" or "Hand"
		modeBtn.Text = targetMode == "Hand" and "Target: Hand" or "Target: Display"
		modeBtn.BackgroundColor3 = targetMode == "Hand" and Color3.fromRGB(70, 20, 20) or Color3.fromRGB(24, 52, 82)
		updateCoordReadout()
	end)

	rotStepBtn.MouseButton1Click:Connect(function()
		rotStepIndex = (rotStepIndex % #rotSteps) + 1
		rotStepBtn.Text = "Rot " .. tostring(rotSteps[rotStepIndex]) .. "°"
	end)

	local function adjustAxis(axis, delta)
		local cur = getActivePos()
		local nx = cur.X + (axis == "X" and delta or 0)
		local ny = cur.Y + (axis == "Y" and delta or 0)
		local nz = cur.Z + (axis == "Z" and delta or 0)
		setActivePos(Vector3.new(
			math.round(nx * 1000) / 1000,
			math.round(ny * 1000) / 1000,
			math.round(nz * 1000) / 1000
		))
		updateCoordReadout()
		refreshEquippedHandGunMesh()
	end

	local function adjustRotAxis(axis, deltaDeg)
		local cur = getActiveRot()
		local rx = cur.X + (axis == "X" and deltaDeg or 0)
		local ry = cur.Y + (axis == "Y" and deltaDeg or 0)
		local rz = cur.Z + (axis == "Z" and deltaDeg or 0)
		setActiveRot(Vector3.new(rx, ry, rz))
		updateCoordReadout()
		refreshEquippedHandGunMesh()
	end

	local function setManualScaleFromSlider(newScale)
		if not isUserSlidingScale then
			return
		end
		local clamped = clampMeshScale(newScale)
		meshScaleMultiplier = math.round(clamped * 100) / 100
		if syncSliderVisual then
			syncSliderVisual()
		end
		updateCoordReadout()
		refreshEquippedHandGunMesh()
	end

	local axes = { "X", "Y", "Z" }
	for idx, axisName in ipairs(axes) do
		local rowY = 66 + (idx - 1) * 29

		local axisBadge = Instance.new("TextLabel")
		axisBadge.Size = UDim2.fromOffset(36, 24)
		axisBadge.Position = UDim2.fromOffset(6, rowY)
		axisBadge.BackgroundColor3 = Color3.fromRGB(32, 32, 38)
		axisBadge.TextColor3 = Color3.fromRGB(255, 255, 255)
		axisBadge.Font = Enum.Font.GothamBold
		axisBadge.Text = axisName
		axisBadge.TextScaled = true
		axisBadge.Parent = posPanel

		local badgeCorner = Instance.new("UICorner")
		badgeCorner.CornerRadius = UDim.new(0, 6)
		badgeCorner.Parent = axisBadge

		local minusBtn = Instance.new("TextButton")
		minusBtn.Size = UDim2.fromOffset(64, 24)
		minusBtn.Position = UDim2.fromOffset(48, rowY)
		minusBtn.BackgroundColor3 = Color3.fromRGB(48, 16, 16)
		minusBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
		minusBtn.Font = Enum.Font.GothamBold
		minusBtn.Text = "-"
		minusBtn.TextScaled = true
		minusBtn.Parent = posPanel

		local minusCorner = Instance.new("UICorner")
		minusCorner.CornerRadius = UDim.new(0, 6)
		minusCorner.Parent = minusBtn

		local plusBtn = Instance.new("TextButton")
		plusBtn.Size = UDim2.fromOffset(64, 24)
		plusBtn.Position = UDim2.fromOffset(118, rowY)
		plusBtn.BackgroundColor3 = Color3.fromRGB(16, 48, 22)
		plusBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
		plusBtn.Font = Enum.Font.GothamBold
		plusBtn.Text = "+"
		plusBtn.TextScaled = true
		plusBtn.Parent = posPanel

		local plusCorner = Instance.new("UICorner")
		plusCorner.CornerRadius = UDim.new(0, 6)
		plusCorner.Parent = plusBtn

		minusBtn.MouseButton1Click:Connect(function()
			adjustAxis(axisName, -stepValues[stepIndex])
		end)
		plusBtn.MouseButton1Click:Connect(function()
			adjustAxis(axisName, stepValues[stepIndex])
		end)
	end

	for idx, axisName in ipairs(axes) do
		local rowY = 153 + (idx - 1) * 29

		local rotBadge = Instance.new("TextLabel")
		rotBadge.Size = UDim2.fromOffset(36, 24)
		rotBadge.Position = UDim2.fromOffset(6, rowY)
		rotBadge.BackgroundColor3 = Color3.fromRGB(36, 30, 52)
		rotBadge.TextColor3 = Color3.fromRGB(210, 190, 255)
		rotBadge.Font = Enum.Font.GothamBold
		rotBadge.Text = "R" .. axisName
		rotBadge.TextScaled = true
		rotBadge.Parent = posPanel

		local rotCorner = Instance.new("UICorner")
		rotCorner.CornerRadius = UDim.new(0, 6)
		rotCorner.Parent = rotBadge

		local rotMinusBtn = Instance.new("TextButton")
		rotMinusBtn.Size = UDim2.fromOffset(64, 24)
		rotMinusBtn.Position = UDim2.fromOffset(48, rowY)
		rotMinusBtn.BackgroundColor3 = Color3.fromRGB(44, 18, 36)
		rotMinusBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
		rotMinusBtn.Font = Enum.Font.GothamBold
		rotMinusBtn.Text = "Rot -"
		rotMinusBtn.TextScaled = true
		rotMinusBtn.Parent = posPanel

		local rMinusCorner = Instance.new("UICorner")
		rMinusCorner.CornerRadius = UDim.new(0, 6)
		rMinusCorner.Parent = rotMinusBtn

		local rotPlusBtn = Instance.new("TextButton")
		rotPlusBtn.Size = UDim2.fromOffset(64, 24)
		rotPlusBtn.Position = UDim2.fromOffset(118, rowY)
		rotPlusBtn.BackgroundColor3 = Color3.fromRGB(20, 44, 48)
		rotPlusBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
		rotPlusBtn.Font = Enum.Font.GothamBold
		rotPlusBtn.Text = "Rot +"
		rotPlusBtn.TextScaled = true
		rotPlusBtn.Parent = posPanel

		local rPlusCorner = Instance.new("UICorner")
		rPlusCorner.CornerRadius = UDim.new(0, 6)
		rPlusCorner.Parent = rotPlusBtn

		rotMinusBtn.MouseButton1Click:Connect(function()
			adjustRotAxis(axisName, -rotSteps[rotStepIndex])
		end)
		rotPlusBtn.MouseButton1Click:Connect(function()
			adjustRotAxis(axisName, rotSteps[rotStepIndex])
		end)
	end

	local sliderRowY = 240

	local sizeBadge = Instance.new("TextLabel")
	sizeBadge.Size = UDim2.fromOffset(44, 24)
	sizeBadge.Position = UDim2.fromOffset(6, sliderRowY)
	sizeBadge.BackgroundColor3 = Color3.fromRGB(32, 32, 46)
	sizeBadge.TextColor3 = Color3.fromRGB(255, 220, 120)
	sizeBadge.Font = Enum.Font.GothamBold
	sizeBadge.Text = string.format("%.2f", meshScaleMultiplier)
	sizeBadge.TextScaled = true
	sizeBadge.Parent = posPanel

	local sizeBadgeCorner = Instance.new("UICorner")
	sizeBadgeCorner.CornerRadius = UDim.new(0, 6)
	sizeBadgeCorner.Parent = sizeBadge

	local sliderTrack = Instance.new("TextButton")
	sliderTrack.Name = "MeshScaleSliderTrack"
	sliderTrack.Size = UDim2.new(1, -62, 0, 24)
	sliderTrack.Position = UDim2.fromOffset(56, sliderRowY)
	sliderTrack.BackgroundColor3 = Color3.fromRGB(26, 26, 34)
	sliderTrack.BorderSizePixel = 0
	sliderTrack.Text = ""
	sliderTrack.AutoButtonColor = false
	sliderTrack.Active = true
	sliderTrack.Parent = posPanel

	local trackCorner = Instance.new("UICorner")
	trackCorner.CornerRadius = UDim.new(0, 6)
	trackCorner.Parent = sliderTrack

	local trackStroke = Instance.new("UIStroke")
	trackStroke.Color = Color3.fromRGB(90, 90, 115)
	trackStroke.Thickness = 1
	trackStroke.Parent = sliderTrack

	local sliderFill = Instance.new("Frame")
	sliderFill.Name = "Fill"
	sliderFill.Size = UDim2.new(0.2, 0, 1, 0)
	sliderFill.Position = UDim2.fromOffset(0, 0)
	sliderFill.BackgroundColor3 = Color3.fromRGB(220, 50, 50)
	sliderFill.BorderSizePixel = 0
	sliderFill.Parent = sliderTrack

	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0, 6)
	fillCorner.Parent = sliderFill

	local sliderKnob = Instance.new("Frame")
	sliderKnob.Name = "Knob"
	sliderKnob.Size = UDim2.fromOffset(14, 28)
	sliderKnob.AnchorPoint = Vector2.new(0.5, 0.5)
	sliderKnob.Position = UDim2.new(0.2, 0, 0.5, 0)
	sliderKnob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	sliderKnob.BorderSizePixel = 0
	sliderKnob.Parent = sliderTrack

	local knobCorner = Instance.new("UICorner")
	knobCorner.CornerRadius = UDim.new(0, 5)
	knobCorner.Parent = sliderKnob

	syncSliderVisual = function()
		local span = math.max(0.001, MAX_MESH_SCALE - MIN_MESH_SCALE)
		local alpha = math.clamp((clampMeshScale(meshScaleMultiplier) - MIN_MESH_SCALE) / span, 0, 1)
		sliderFill.Size = UDim2.new(alpha, 0, 1, 0)
		sliderKnob.Position = UDim2.new(alpha, 0, 0.5, 0)
		sizeBadge.Text = string.format("%.2f", meshScaleMultiplier)
	end

	local activeSliderInput = nil

	local function applyPointerToSlider(screenX)
		local trackLeft = sliderTrack.AbsolutePosition.X
		local trackWidth = math.max(1, sliderTrack.AbsoluteSize.X)
		local alpha = math.clamp((screenX - trackLeft) / trackWidth, 0, 1)
		local rawScale = MIN_MESH_SCALE + alpha * (MAX_MESH_SCALE - MIN_MESH_SCALE)
		setManualScaleFromSlider(rawScale)
	end

	sliderTrack.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			isUserSlidingScale = true
			activeSliderInput = input
			applyPointerToSlider(input.Position.X)
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if isUserSlidingScale and input == activeSliderInput and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			applyPointerToSlider(input.Position.X)
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if isUserSlidingScale and input == activeSliderInput then
			isUserSlidingScale = false
			activeSliderInput = nil
		end
	end)

	local bottomY = panelH - 34
	local btnW = math.floor((panelW - 24) / 3)

	local stepBtn = Instance.new("TextButton")
	stepBtn.Size = UDim2.fromOffset(btnW, 28)
	stepBtn.Position = UDim2.fromOffset(6, bottomY)
	stepBtn.BackgroundColor3 = Color3.fromRGB(30, 30, 36)
	stepBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	stepBtn.Font = Enum.Font.GothamBold
	stepBtn.Text = "Step " .. tostring(stepValues[stepIndex])
	stepBtn.TextScaled = true
	stepBtn.Parent = posPanel

	local stepCorner = Instance.new("UICorner")
	stepCorner.CornerRadius = UDim.new(0, 6)
	stepCorner.Parent = stepBtn

	stepBtn.MouseButton1Click:Connect(function()
		stepIndex = (stepIndex % #stepValues) + 1
		stepBtn.Text = "Step " .. tostring(stepValues[stepIndex])
	end)

	local copyBtn = Instance.new("TextButton")
	copyBtn.Size = UDim2.fromOffset(btnW, 28)
	copyBtn.Position = UDim2.fromOffset(12 + btnW, bottomY)
	copyBtn.BackgroundColor3 = Color3.fromRGB(120, 20, 20)
	copyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	copyBtn.Font = Enum.Font.GothamBold
	copyBtn.Text = "Copy Pos"
	copyBtn.TextScaled = true
	copyBtn.Parent = posPanel

	local copyCorner = Instance.new("UICorner")
	copyCorner.CornerRadius = UDim.new(0, 6)
	copyCorner.Parent = copyBtn

	copyBtn.MouseButton1Click:Connect(function()
		local codeStr = formatMeshTuneCode(
			getEffectiveHandMeshOffset(),
			HAND_MESH_ROT_DEG,
			DISPLAY_POS_OFFSET,
			DISPLAY_ROT_DEG,
			meshScaleMultiplier
		)
		copyTextToClipboardSafe(codeStr)
		copyBtn.Text = "Copied!"
		task.delay(0.8, function()
			if copyBtn and copyBtn.Parent then
				copyBtn.Text = "Copy Pos"
			end
		end)
	end)

	local resetBtn = Instance.new("TextButton")
	resetBtn.Size = UDim2.fromOffset(btnW, 28)
	resetBtn.Position = UDim2.fromOffset(18 + btnW * 2, bottomY)
	resetBtn.BackgroundColor3 = Color3.fromRGB(36, 36, 42)
	resetBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	resetBtn.Font = Enum.Font.GothamBold
	resetBtn.Text = "Reset"
	resetBtn.TextScaled = true
	resetBtn.Parent = posPanel

	local resetCorner = Instance.new("UICorner")
	resetCorner.CornerRadius = UDim.new(0, 6)
	resetCorner.Parent = resetBtn

	resetBtn.MouseButton1Click:Connect(function()
		if targetMode == "Hand" then
			HAND_MESH_OFFSET = DEFAULT_HAND_MESH_OFFSET
			HAND_MESH_ROT_DEG = DEFAULT_HAND_MESH_ROT_DEG
		else
			DISPLAY_POS_OFFSET = DEFAULT_DISPLAY_POS_OFFSET
			DISPLAY_ROT_DEG = DEFAULT_DISPLAY_ROT_DEG
		end
		meshScaleMultiplier = DEFAULT_MESH_SCALE
		syncSliderVisual()
		updateCoordReadout()
		refreshEquippedHandGunMesh()
	end)

	syncSliderVisual()
	updateCoordReadout()

	if Workspace.CurrentCamera then
		Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
			local w = cmToPixels(5)
			local h = cmToPixels(3)
			shootBtn.Size = UDim2.fromOffset(w, h)
			horrorBtn.Size = UDim2.fromOffset(w, h)
			posBtn.Size = UDim2.fromOffset(w, h)
			clampFrameToViewport(shootBtn)
			clampFrameToViewport(horrorBtn)
			clampFrameToViewport(posBtn)
			clampFrameToViewport(posPanel)
		end)
	end
end

createGui()
