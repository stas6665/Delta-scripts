local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local UIS = game:GetService("UserInputService")

local Player = Players.LocalPlayer
local PlayerGui = Player:WaitForChild("PlayerGui")

do
	local LoadingGui = Instance.new("ScreenGui")
	LoadingGui.Name = "MM2LoadingScreen"
	LoadingGui.ResetOnSpawn = false
	LoadingGui.IgnoreGuiInset = true
	LoadingGui.Parent = PlayerGui

	local Background = Instance.new("Frame")
	Background.Size = UDim2.fromScale(1, 1)
	Background.BackgroundColor3 = Color3.fromRGB(12, 12, 15)
	Background.BorderSizePixel = 0
	Background.Parent = LoadingGui

	local Title = Instance.new("TextLabel")
	Title.Size = UDim2.new(1, 0, 0, 50)
	Title.Position = UDim2.new(0, 0, 0.42, 0)
	Title.BackgroundTransparency = 1
	Title.Text = "MM2 HUB"
	Title.TextColor3 = Color3.fromRGB(220, 220, 220)
	Title.TextSize = 30
	Title.Font = Enum.Font.GothamBold
	Title.Parent = Background

	local Percent = Instance.new("TextLabel")
	Percent.Size = UDim2.new(1, 0, 0, 30)
	Percent.Position = UDim2.new(0, 0, 0.52, 0)
	Percent.BackgroundTransparency = 1
	Percent.Text = "1%"
	Percent.TextColor3 = Color3.fromRGB(255, 255, 255)
	Percent.TextSize = 18
	Percent.Font = Enum.Font.GothamMedium
	Percent.Parent = Background

	local Track = Instance.new("Frame")
	Track.Size = UDim2.new(0, 300, 0, 8)
	Track.Position = UDim2.new(0.5, -150, 0.58, 0)
	Track.BackgroundColor3 = Color3.fromRGB(40, 40, 45)
	Track.BorderSizePixel = 0
	Track.Parent = Background

	local TrackCorner = Instance.new("UICorner", Track)
	TrackCorner.CornerRadius = UDim.new(1, 0)

	local Fill = Instance.new("Frame")
	Fill.Size = UDim2.new(0.01, 0, 1, 0)
	Fill.BackgroundColor3 = Color3.fromRGB(160, 25, 45)
	Fill.BorderSizePixel = 0
	Fill.Parent = Track

	local FillCorner = Instance.new("UICorner", Fill)
	FillCorner.CornerRadius = UDim.new(1, 0)

	local FillTween = TweenService:Create(
		Fill,
		TweenInfo.new(2, Enum.EasingStyle.Linear),
		{Size = UDim2.new(1, 0, 1, 0)}
	)

	FillTween:Play()

	local percentThread = task.spawn(function()
		for i = 1, 100 do
			if not Percent or not Percent.Parent then break end
			Percent.Text = i .. "%"
			task.wait(0.02)
		end
	end)

	FillTween.Completed:Wait()
	pcall(task.cancel, percentThread)

	local Fade = TweenService:Create(
		Background,
		TweenInfo.new(0.25),
		{BackgroundTransparency = 1}
	)

	Fade:Play()
	Fade.Completed:Wait()
	LoadingGui:Destroy()
end

do
	local Old = PlayerGui:FindFirstChild("MM2UltimateUI")
	if Old then
		Old:Destroy()
	end
end

local State = {
	Alive = true,
	ActivePage = "Farming",
	Colors = {
		Red = Color3.fromRGB(220, 45, 55),
		Blue = Color3.fromRGB(45, 115, 230),
		Green = Color3.fromRGB(50, 190, 105),
		Yellow = Color3.fromRGB(235, 195, 45),
		Purple = Color3.fromRGB(145, 75, 220),
		Pink = Color3.fromRGB(230, 90, 165),
		Orange = Color3.fromRGB(235, 125, 45),
		Cyan = Color3.fromRGB(55, 190, 220)
	},
	ColorNames = {"Red", "Blue", "Green", "Yellow", "Purple", "Pink", "Orange", "Cyan", "Rainbow"},
	ThemeColors = {
		Red = Color3.fromRGB(65, 25, 30),
		Blue = Color3.fromRGB(23, 38, 65),
		Green = Color3.fromRGB(24, 53, 39),
		Yellow = Color3.fromRGB(60, 52, 25),
		Purple = Color3.fromRGB(46, 30, 65),
		Pink = Color3.fromRGB(65, 30, 48),
		Orange = Color3.fromRGB(65, 40, 24),
		Cyan = Color3.fromRGB(25, 52, 62)
	},
	Accent = Color3.fromRGB(220, 45, 55),
	OutlineColor = Color3.fromRGB(220, 45, 55),
	RainbowOutline = false,
	RainbowTheme = false,
	BaseSpeed = 16,
	BaseJumpPower = 50,
	BaseJumpHeight = 7.2,
	DefaultGravity = Workspace.Gravity,
	MinSpeed = 1,
	MaxSpeed = 60,
	MinFarmSpeed = 1,
	MaxFarmSpeed = 45,
	DragThresholdPx = 8,
	TransparencyValue = 0,
	DraggingSlider = false,
	SettingsOpen = false,
	Minimized = false,
	LastEquipTick = 0,
	LastShootTick = 0,
	StaticModelActive = false,
	SavedPartCollisions = {},
	SavedAnimateDisabled = nil,
	SmilePhase = 0,
	EvilPhase = 0,
	CoinFarmActive = false,
	FlingPhase = 0,
	LastKnifeEquipTick = 0,
	LastKnifeAttackTick = 0,
	KillAllAnchorCFrame = nil,
	ManualKillAllActive = false,
	ManualKillAllAnchorCFrame = nil,
	DraggingWindow = false,
	DragStart = nil,
	StartPosition = nil,
	DragInput = nil,
	ESP = {
		Sheriff = false,
		Murderer = false,
		Innocent = false,
		Hero = false
	},
	Aimbot = {
		Enabled = false
	},
	ShootButton = {
		Enabled = false
	},
	AutoGrab = {
		Enabled = false
	},
	MurdererCombat = {
		KillAllButtonEnabled = false,
		KillAllTriggered = false
	},
	Protection = {
		AntiFling = false
	},
	Farming = {
		AutoFarmCoin = false,
		UndergroundMode = false,
		FarmSpeed = 24,
		FlingMurdererWhenFullBag = false,
		ShootMurdererWhenFullBag = false,
		KillAllWhenFullBag = false
	},
	Troll = {
		TargetPlayer = nil,
		Speed = 16,
		EvilSpeed = 16,
		SmileEnabled = false,
		EvilSmileEnabled = false
	},
	FlingAction = {
		Active = false,
		Mode = nil,
		AnchorCFrame = nil,
		TargetStartY = nil,
		StartedAt = 0,
		Phase = 0
	}
}

local UI = {
	GUI = nil,
	Connections = {},
	Threads = {},
	ActiveESPObjects = {},
	RoundRolesCache = {},
	HeroPlayers = {},
	TrackedDrops = {},
	ToggleRecords = {},
	AccordionRecords = {},
	ActionButtonRecords = {},
	Crosshair = nil,
	ShootButton = nil,
	KillAllActionButton = nil,
	Main = nil,
	MainStroke = nil,
	Header = nil,
	HeaderCover = nil,
	TitleLabel = nil,
	MinimizeButton = nil,
	SettingsButton = nil,
	CloseButton = nil,
	Body = nil,
	Sidebar = nil,
	Tabs = {},
	Content = nil,
	Pages = {},
	Layouts = {},
	FarmSpeedSliderFill = nil,
	TrollSliderFill = nil,
	EvilTrollSliderFill = nil,
	TransparencyLabel = nil,
	Slider = nil,
	SliderFill = nil,
	SliderKnob = nil,
	SliderButton = nil
}

local Fn = {}
local MotionTracker = {}
local MurdererHumanoidTracker = {}
local CoinFarmNoClipSaved = {}
local CoinFarmNoClipActive = false
local FlingCollisionSaved = {}
local FlingCollisionActive = false
local CurrentTargetCoinVisual = nil
local AntiFlingConstraints = {}
local LastSafeMyVel = {}
local StuckStepTracker = {
	LastPos = nil,
	StuckTime = 0,
	LastStepLiftTick = 0
}

local SilentAimState = {
	TargetPlayer = nil,
	TargetHumanoid = nil,
	TargetPart = nil,
	LastPoint = nil,
	LastUpdateTick = 0
}

local FlingRuntime = {
	LastStrikeTick = 0,
	StrikeToggle = false,
	Attempts = 0,
	MaxAttempts = 18,
	LastTargetPos = nil,
	StuckTicks = 0
}

local function ResetFlingRuntime()
	FlingRuntime.LastStrikeTick = 0
	FlingRuntime.StrikeToggle = false
	FlingRuntime.Attempts = 0
	FlingRuntime.LastTargetPos = nil
	FlingRuntime.StuckTicks = 0
end

local function Connect(signal, callback)
	if not signal or type(callback) ~= "function" then return nil end
	local connection = signal:Connect(callback)
	table.insert(UI.Connections, connection)
	return connection
end

local function TrackThread(thread)
	if thread then
		table.insert(UI.Threads, thread)
	end
	return thread
end

local function SpawnTracked(fn)
	if type(fn) ~= "function" then return nil end
	return TrackThread(task.spawn(fn))
end

local function DelayTracked(delaySeconds, fn)
	if type(fn) ~= "function" then return nil end
	return TrackThread(task.delay(delaySeconds, fn))
end

local function ClearAntiFlingConstraints()
	for _, constraint in pairs(AntiFlingConstraints) do
		if constraint and constraint.Parent then
			pcall(function()
				constraint:Destroy()
			end)
		end
	end
	table.clear(AntiFlingConstraints)
	table.clear(LastSafeMyVel)
end

local function IsPartHighImpulseOrAngular(part)
	if not part or not part:IsA("BasePart") then return false end
	local linVel = part.AssemblyLinearVelocity
	local angVel = part.AssemblyAngularVelocity
	local mass = part.AssemblyMass or 1
	local momentumMag = linVel.Magnitude * mass
	return linVel.Magnitude > 50 or angVel.Magnitude > 55 or momentumMag > 650
end

local function GetHorizontalLookVector(hrp, hum)
	if hrp and hrp:IsA("BasePart") then
		local look = hrp.CFrame.LookVector
		local flatLook = Vector3.new(look.X, 0, look.Z)
		if flatLook.Magnitude > 1e-4 then
			return flatLook.Unit
		end
	end
	if hum and hum.MoveDirection.Magnitude > 1e-4 then
		local flatMove = Vector3.new(hum.MoveDirection.X, 0, hum.MoveDirection.Z)
		if flatMove.Magnitude > 1e-4 then
			return flatMove.Unit
		end
	end
	return Vector3.new(0, 0, -1)
end

local function LevelRootWithoutTilt(hrp, hum, force)
	if not hrp or not hrp:IsA("BasePart") or not hrp.Parent then return end
	local upY = hrp.CFrame.UpVector.Y
	if not force and upY >= 0.965 then
		return
	end

	local flatLook = GetHorizontalLookVector(hrp, hum)
	local pos = hrp.CFrame.Position
	local leveledCFrame = CFrame.lookAt(pos, pos + flatLook, Vector3.yAxis)
	pcall(function()
		hrp.CFrame = leveledCFrame
		local ang = hrp.AssemblyAngularVelocity
		hrp.AssemblyAngularVelocity = Vector3.new(0, ang.Y * 0.2, 0)
	end)
end

local function StabilizeAndResetCharacterState(char, hum)
	char = char or Player.Character
	hum = hum or (char and char:FindFirstChildOfClass("Humanoid"))
	StuckStepTracker.LastPos = nil
	StuckStepTracker.StuckTime = 0
	table.clear(LastSafeMyVel)

	if Workspace.Gravity ~= State.DefaultGravity then
		pcall(function()
			Workspace.Gravity = State.DefaultGravity
		end)
	end

	if char then
		local animateScript = char:FindFirstChild("Animate")
		if animateScript and (animateScript:IsA("LocalScript") or animateScript:IsA("Script")) then
			local initDisabled = char:GetAttribute("InitAnimateDisabled")
			pcall(function()
				animateScript.Disabled = (initDisabled == true)
			end)
		end

		for _, part in ipairs(char:GetDescendants()) do
			if part:IsA("BasePart") then
				pcall(function()
					part.AssemblyAngularVelocity = Vector3.zero
					if part.AssemblyLinearVelocity.Magnitude > 140 then
						part.AssemblyLinearVelocity = Vector3.zero
					end
					if part.Name ~= "HumanoidRootPart" then
						part.CanCollide = true
					end
				end)
			end
		end

		local hrp = char:FindFirstChild("HumanoidRootPart")
		if hrp and hrp:IsA("BasePart") then
			LevelRootWithoutTilt(hrp, hum, true)
		end
	end

	if hum and hum.Parent and hum.Health > 0 then
		pcall(function()
			hum.BreakJointsOnDeath = false
			hum.PlatformStand = false
			hum.Sit = false
			hum.AutoRotate = true

			local initWalkSpeed = char and char:GetAttribute("InitWalkSpeed")
			if type(initWalkSpeed) == "number" and initWalkSpeed > 0 then
				hum.WalkSpeed = initWalkSpeed
			elseif hum.WalkSpeed <= 0 then
				hum.WalkSpeed = State.BaseSpeed
			end

			local initUseJumpPower = char and char:GetAttribute("InitUseJumpPower")
			if type(initUseJumpPower) == "boolean" then
				hum.UseJumpPower = initUseJumpPower
			end

			if hum.UseJumpPower then
				local initJumpPower = char and char:GetAttribute("InitJumpPower")
				if type(initJumpPower) == "number" and initJumpPower > 0 then
					hum.JumpPower = initJumpPower
				elseif hum.JumpPower <= 0 then
					hum.JumpPower = State.BaseJumpPower
				end
			else
				local initJumpHeight = char and char:GetAttribute("InitJumpHeight")
				if type(initJumpHeight) == "number" and initJumpHeight > 0 then
					hum.JumpHeight = initJumpHeight
				elseif hum.JumpHeight <= 0 then
					hum.JumpHeight = State.BaseJumpHeight
				end
			end

			local hState = hum:GetState()
			if hState == Enum.HumanoidStateType.Physics
				or hState == Enum.HumanoidStateType.PlatformStanding
				or hState == Enum.HumanoidStateType.Seated
				or hState == Enum.HumanoidStateType.Ragdoll
				or hState == Enum.HumanoidStateType.FallingDown
				or hState == Enum.HumanoidStateType.GettingUp
				or hState == Enum.HumanoidStateType.Dead then
				hum:ChangeState(Enum.HumanoidStateType.Running)
			end
		end)
	end
end

local function PreventBodyTiltAndLedgeStuck(char, hrp, hum, dt)
	if not State.Alive or not char or not char.Parent or not hrp or not hrp.Parent or not hum or not hum.Parent or hum.Health <= 0 then
		StuckStepTracker.LastPos = nil
		StuckStepTracker.StuckTime = 0
		return
	end

	if State.FlingAction.Active or State.StaticModelActive or State.ManualKillAllActive or State.CoinFarmActive then
		StuckStepTracker.LastPos = hrp.Position
		StuckStepTracker.StuckTime = 0
		return
	end

	local hState = hum:GetState()
	if hState == Enum.HumanoidStateType.Physics
		or hState == Enum.HumanoidStateType.FallingDown
		or hState == Enum.HumanoidStateType.Ragdoll
		or hState == Enum.HumanoidStateType.GettingUp then
		pcall(function()
			hum.PlatformStand = false
			hum.Sit = false
			hum.AutoRotate = true
			hum:ChangeState(Enum.HumanoidStateType.Running)
		end)
	elseif not hum.AutoRotate then
		pcall(function()
			hum.AutoRotate = true
		end)
	end

	LevelRootWithoutTilt(hrp, hum, false)

	if hState == Enum.HumanoidStateType.Jumping or hState == Enum.HumanoidStateType.Freefall then
		StuckStepTracker.LastPos = hrp.Position
		StuckStepTracker.StuckTime = 0
		return
	end

	local stepDt = math.clamp(dt or (1 / 60), 0.004, 0.05)
	local currentPos = hrp.Position
	local moveDir = hum.MoveDirection
	local flatMove = Vector3.new(moveDir.X, 0, moveDir.Z)

	if StuckStepTracker.LastPos and flatMove.Magnitude > 0.35 then
		local horizDelta = Vector3.new(currentPos.X - StuckStepTracker.LastPos.X, 0, currentPos.Z - StuckStepTracker.LastPos.Z)
		local expectedDist = (hum.WalkSpeed > 0 and hum.WalkSpeed or State.BaseSpeed) * stepDt * 0.18
		if horizDelta.Magnitude < math.max(0.012, expectedDist) then
			StuckStepTracker.StuckTime = StuckStepTracker.StuckTime + stepDt
		else
			StuckStepTracker.StuckTime = 0
		end
	else
		StuckStepTracker.StuckTime = 0
	end
	StuckStepTracker.LastPos = currentPos

	local now = os.clock()
	if StuckStepTracker.StuckTime >= 0.22 and (now - StuckStepTracker.LastStepLiftTick) >= 0.18 then
		local forwardDir = flatMove.Unit
		local rayParams = RaycastParams.new()
		rayParams.FilterType = Enum.RaycastFilterType.Exclude
		rayParams.FilterDescendantsInstances = {char}

		local lowOrigin = currentPos + Vector3.new(0, -1.25, 0)
		local highOrigin = currentPos + Vector3.new(0, 0.85, 0)
		local lowHit = Workspace:Raycast(lowOrigin, forwardDir * 1.8, rayParams)
		local highHit = Workspace:Raycast(highOrigin, forwardDir * 1.8, rayParams)

		if lowHit and not highHit then
			StuckStepTracker.LastStepLiftTick = now
			StuckStepTracker.StuckTime = 0
			pcall(function()
				hrp.CFrame = CFrame.lookAt(
					currentPos + Vector3.new(forwardDir.X * 0.3, 0.85, forwardDir.Z * 0.3),
					currentPos + Vector3.new(forwardDir.X * 1.3, 0.85, forwardDir.Z * 1.3),
					Vector3.yAxis
				)
				hrp.AssemblyLinearVelocity = Vector3.new(forwardDir.X * 8, 2, forwardDir.Z * 8)
				hrp.AssemblyAngularVelocity = Vector3.zero
			end)
		end
	end
end

local function UpdateAntiFling(char, hrp, hum, dt)
	if not State.Protection.AntiFling or not State.Alive or not char or not char.Parent then
		if next(AntiFlingConstraints) ~= nil then
			ClearAntiFlingConstraints()
		end
		return
	end

	local stepDt = math.max(dt or (1 / 60), 0.008)
	local maxSafeLinVel = math.max(75, (hum and hum.WalkSpeed or State.BaseSpeed) * 4.2)
	local maxSafeAngVel = 95
	local maxSafeAccel = 420

	for _, part in ipairs(char:GetDescendants()) do
		if part:IsA("BasePart") then
			local linVel = part.AssemblyLinearVelocity
			local angVel = part.AssemblyAngularVelocity
			local prev = LastSafeMyVel[part]
			local accelMag = 0
			if prev then
				accelMag = (linVel - prev).Magnitude / stepDt
			end

			if linVel.Magnitude > maxSafeLinVel or angVel.Magnitude > maxSafeAngVel or accelMag > maxSafeAccel then
				pcall(function()
					part.AssemblyLinearVelocity = Vector3.zero
					part.AssemblyAngularVelocity = Vector3.zero
				end)
				LastSafeMyVel[part] = Vector3.zero
			else
				LastSafeMyVel[part] = linVel
			end
		end
	end

	if hum and hum.Parent and hum.Health > 0 then
		pcall(function()
			local hState = hum:GetState()
			if hState == Enum.HumanoidStateType.Physics
				or hState == Enum.HumanoidStateType.FallingDown
				or hState == Enum.HumanoidStateType.Ragdoll
				or hState == Enum.HumanoidStateType.GettingUp then
				hum:ChangeState(Enum.HumanoidStateType.Running)
			end
		end)
	end

	LevelRootWithoutTilt(hrp, hum, false)

	local activeKeys = {}
	local myParts = {}
	for _, part in ipairs(char:GetDescendants()) do
		if part:IsA("BasePart") then
			table.insert(myParts, part)
		end
	end

	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= Player and p.Character and p.Character.Parent then
			for _, oPart in ipairs(p.Character:GetDescendants()) do
				if oPart:IsA("BasePart") and IsPartHighImpulseOrAngular(oPart) then
					for _, mPart in ipairs(myParts) do
						local key = tostring(mPart:GetDebugId()) .. "_" .. tostring(oPart:GetDebugId())
						activeKeys[key] = true
						if not AntiFlingConstraints[key] then
							local ok, constraint = pcall(function()
								local c = Instance.new("NoCollisionConstraint")
								c.Name = "AntiFlingNoCollide"
								c.Part0 = mPart
								c.Part1 = oPart
								c.Parent = mPart
								return c
							end)
							if ok and constraint then
								AntiFlingConstraints[key] = constraint
							end
						end
					end
				end
			end
		end
	end

	for key, constraint in pairs(AntiFlingConstraints) do
		if not activeKeys[key] then
			if constraint and constraint.Parent then
				pcall(function()
					constraint:Destroy()
				end)
			end
			AntiFlingConstraints[key] = nil
		end
	end
end

local function SafeGetCollisionGroup(part)
	if not part or typeof(part) ~= "Instance" or not part:IsA("BasePart") then
		return nil
	end
	local ok, groupName = pcall(function()
		return part.CollisionGroup
	end)
	return (ok and type(groupName) == "string") and groupName or nil
end

local function SafeSetCollisionGroup(part, groupName)
	if not part or typeof(part) ~= "Instance" or not part:IsA("BasePart") or type(groupName) ~= "string" then
		return
	end
	pcall(function()
		if part.CollisionGroup ~= groupName then
			part.CollisionGroup = groupName
		end
	end)
end

local function GetFarmSpeed()
	local num = tonumber(State.Farming.FarmSpeed)
	if not num or num ~= num then
		num = 24
	end
	return math.clamp(num, State.MinFarmSpeed, State.MaxFarmSpeed)
end

local function IsValidGunDrop(obj)
	if not obj or typeof(obj) ~= "Instance" or not obj:IsA("BasePart") then
		return false
	end
	if obj.Name ~= "GunDrop" or not obj.Parent or not obj:IsDescendantOf(Workspace) then
		return false
	end
	return true
end

local function FindGunDrop()
	for _, mapObj in ipairs(Workspace:GetChildren()) do
		if mapObj:IsA("Model") or mapObj:IsA("Folder") then
			local gunDrop = mapObj:FindFirstChild("GunDrop")
			if IsValidGunDrop(gunDrop) then
				return gunDrop
			end
		end
	end

	for _, child in ipairs(Workspace:GetChildren()) do
		if IsValidGunDrop(child) then
			return child
		end
	end

	for _, obj in ipairs(Workspace:GetDescendants()) do
		if IsValidGunDrop(obj) then
			return obj
		end
	end

	return nil
end

local function IsValidHipHeight(hum, value)
	if type(value) ~= "number" or value ~= value then
		return false
	end
	if hum and hum.RigType == Enum.HumanoidRigType.R6 then
		return value >= 0 and value <= 5
	end
	return value > 0.5 and value <= 10
end

local function CaptureInitialCharacterState(char, hum)
	if not char or not hum then return end

	pcall(function()
		hum.BreakJointsOnDeath = false
	end)

	if char:GetAttribute("InitWalkSpeed") == nil then
		char:SetAttribute("InitWalkSpeed", hum.WalkSpeed > 0 and hum.WalkSpeed or State.BaseSpeed)
	end
	if char:GetAttribute("InitJumpPower") == nil then
		char:SetAttribute("InitJumpPower", hum.JumpPower > 0 and hum.JumpPower or State.BaseJumpPower)
	end
	if char:GetAttribute("InitJumpHeight") == nil then
		char:SetAttribute("InitJumpHeight", hum.JumpHeight > 0 and hum.JumpHeight or State.BaseJumpHeight)
	end
	if char:GetAttribute("InitUseJumpPower") == nil then
		char:SetAttribute("InitUseJumpPower", hum.UseJumpPower)
	end
	if char:GetAttribute("InitHipHeight") == nil and IsValidHipHeight(hum, hum.HipHeight) then
		char:SetAttribute("InitHipHeight", hum.HipHeight)
	end

	local animateScript = char:FindFirstChild("Animate")
	if animateScript and char:GetAttribute("InitAnimateDisabled") == nil then
		char:SetAttribute("InitAnimateDisabled", animateScript.Disabled == true)
	end
end

local function RestoreOriginalState(char, hum)
	if Workspace.Gravity ~= State.DefaultGravity then
		pcall(function()
			Workspace.Gravity = State.DefaultGravity
		end)
	end

	if char then
		local animateScript = char:FindFirstChild("Animate")
		if animateScript and (animateScript:IsA("LocalScript") or animateScript:IsA("Script")) then
			local initDisabled = char:GetAttribute("InitAnimateDisabled")
			pcall(function()
				animateScript.Disabled = (initDisabled == true)
			end)
		end
	end

	if hum and hum.Parent and hum.Health > 0 then
		CaptureInitialCharacterState(char, hum)

		pcall(function()
			hum.BreakJointsOnDeath = false
			hum.PlatformStand = false
			hum.Sit = false
			hum.AutoRotate = true

			local initWalkSpeed = char and char:GetAttribute("InitWalkSpeed")
			if type(initWalkSpeed) == "number" and initWalkSpeed > 0 then
				hum.WalkSpeed = initWalkSpeed
			elseif hum.WalkSpeed <= 0 then
				hum.WalkSpeed = State.BaseSpeed
			end

			local initUseJumpPower = char and char:GetAttribute("InitUseJumpPower")
			if type(initUseJumpPower) == "boolean" then
				hum.UseJumpPower = initUseJumpPower
			end

			if hum.UseJumpPower then
				local initJumpPower = char and char:GetAttribute("InitJumpPower")
				if type(initJumpPower) == "number" and initJumpPower > 0 then
					hum.JumpPower = initJumpPower
				elseif hum.JumpPower <= 0 then
					hum.JumpPower = State.BaseJumpPower
				end
			else
				local initJumpHeight = char and char:GetAttribute("InitJumpHeight")
				if type(initJumpHeight) == "number" and initJumpHeight > 0 then
					hum.JumpHeight = initJumpHeight
				elseif hum.JumpHeight <= 0 then
					hum.JumpHeight = State.BaseJumpHeight
				end
			end

			local initHipHeight = char and char:GetAttribute("InitHipHeight")
			if IsValidHipHeight(hum, initHipHeight) and not IsValidHipHeight(hum, hum.HipHeight) then
				hum.HipHeight = initHipHeight
			end

			local humanoidState = hum:GetState()
			if humanoidState == Enum.HumanoidStateType.Physics
				or humanoidState == Enum.HumanoidStateType.PlatformStanding
				or humanoidState == Enum.HumanoidStateType.Seated
				or humanoidState == Enum.HumanoidStateType.Dead then
				hum:ChangeState(Enum.HumanoidStateType.Running)
			end
		end)
	end
end

local function RestoreFlingCollision(char)
	char = char or Player.Character
	for part, saved in pairs(FlingCollisionSaved) do
		if part and part.Parent and saved then
			pcall(function()
				part.CanCollide = saved.CanCollide
				if saved.CollisionGroup then
					SafeSetCollisionGroup(part, saved.CollisionGroup)
				end
			end)
		end
	end
	table.clear(FlingCollisionSaved)

	if char then
		for _, part in ipairs(char:GetDescendants()) do
			if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
				pcall(function()
					part.CanCollide = true
				end)
			end
		end
	end

	FlingCollisionActive = false
end

local function SyncFlingCollisionWithTarget(char, targetChar)
	if not char or not char.Parent then
		RestoreFlingCollision(nil)
		return
	end

	if not FlingCollisionActive or next(FlingCollisionSaved) == nil then
		table.clear(FlingCollisionSaved)
		for _, part in ipairs(char:GetDescendants()) do
			if part:IsA("BasePart") then
				FlingCollisionSaved[part] = {
					CanCollide = part.CanCollide,
					CollisionGroup = SafeGetCollisionGroup(part)
				}
			end
		end
		FlingCollisionActive = true
	end

	local targetGroup = nil
	if targetChar and targetChar.Parent then
		local refPart = targetChar:FindFirstChild("HumanoidRootPart")
			or targetChar:FindFirstChild("UpperTorso")
			or targetChar:FindFirstChild("Torso")
			or targetChar:FindFirstChild("Head")
			or targetChar:FindFirstChildWhichIsA("BasePart")
		targetGroup = SafeGetCollisionGroup(refPart)
	end

	for _, part in ipairs(char:GetDescendants()) do
		if part:IsA("BasePart") then
			if targetGroup then
				SafeSetCollisionGroup(part, targetGroup)
			end
			pcall(function()
				part.CanCollide = (part.Name ~= "HumanoidRootPart")
			end)
		end
	end
end

local function RestoreCharacterCollision(char)
	for part, prevCanCollide in pairs(CoinFarmNoClipSaved) do
		if part and part.Parent then
			pcall(function()
				part.CanCollide = prevCanCollide
			end)
		end
	end
	table.clear(CoinFarmNoClipSaved)

	if char then
		for _, part in ipairs(char:GetDescendants()) do
			if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
				pcall(function()
					part.CanCollide = true
				end)
			end
		end
	end

	CoinFarmNoClipActive = false
	State.CoinFarmActive = false
end

local function SetCharacterFlightNoClip(char, enabled)
	if not char or not char.Parent then
		RestoreCharacterCollision(nil)
		return
	end

	if enabled then
		for _, part in ipairs(char:GetDescendants()) do
			if part:IsA("BasePart") then
				if CoinFarmNoClipSaved[part] == nil then
					CoinFarmNoClipSaved[part] = part.CanCollide
				end
				pcall(function()
					part.CanCollide = false
				end)
			end
		end
		CoinFarmNoClipActive = true
		State.CoinFarmActive = true
	else
		if CoinFarmNoClipActive or next(CoinFarmNoClipSaved) ~= nil or State.CoinFarmActive then
			RestoreCharacterCollision(char)
		end
	end
end

local function RemoveESP(p)
	local data = UI.ActiveESPObjects[p]
	if data then
		if data.Highlight then pcall(function() data.Highlight:Destroy() end) end
		if data.Billboard then pcall(function() data.Billboard:Destroy() end) end
		UI.ActiveESPObjects[p] = nil
	end
end

local function ClearAllESP()
	for p, _ in pairs(UI.ActiveESPObjects) do
		RemoveESP(p)
	end
	for _, p in ipairs(Players:GetPlayers()) do
		local char = p.Character
		if char then
			for _, child in ipairs(char:GetChildren()) do
				if child:IsA("Highlight") then
					pcall(function() child:Destroy() end)
				end
			end
			local head = char:FindFirstChild("Head")
			local hrp = char:FindFirstChild("HumanoidRootPart")
			if head then
				for _, child in ipairs(head:GetChildren()) do
					if child:IsA("BillboardGui") then
						pcall(function() child:Destroy() end)
					end
				end
			end
			if hrp then
				for _, child in ipairs(hrp:GetChildren()) do
					if child:IsA("BillboardGui") then
						pcall(function() child:Destroy() end)
					end
				end
			end
		end
	end
end

local function ResetForNewMap()
	table.clear(UI.RoundRolesCache)
	table.clear(UI.HeroPlayers)
	table.clear(UI.TrackedDrops)
	table.clear(MotionTracker)
	table.clear(MurdererHumanoidTracker)
	ClearAntiFlingConstraints()
	CurrentTargetCoinVisual = nil
	SetCharacterFlightNoClip(Player.Character, false)
	RestoreFlingCollision(Player.Character)
	StabilizeAndResetCharacterState(Player.Character, Player.Character and Player.Character:FindFirstChildOfClass("Humanoid"))
	ClearAllESP()
end

local function New(class, properties, parent)
	local obj = Instance.new(class)
	if properties then
		for key, value in pairs(properties) do
			pcall(function()
				obj[key] = value
			end)
		end
	end
	if parent then
		obj.Parent = parent
	end
	return obj
end

local function Corner(parent, radius)
	New("UICorner", {CornerRadius = UDim.new(0, radius)}, parent)
end

local function Stroke(parent, color, thickness)
	return New("UIStroke", {
		Color = color,
		Thickness = thickness,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	}, parent)
end

local function CmToPx(cm)
	return math.floor((cm * 37.7952755906) + 0.5)
end

local function MakeDraggableActionButton(button, onShortClick)
	if not button then return end
	button.Active = true
	button.Draggable = false

	local activeInput = nil
	local dragStartPos = nil
	local buttonStartPos = nil
	local isDragging = false

	Connect(button.InputBegan, function(input)
		if activeInput ~= nil then return end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			activeInput = input
			dragStartPos = input.Position
			buttonStartPos = button.Position
			isDragging = false
		end
	end)

	Connect(UIS.InputChanged, function(input)
		if activeInput == nil or input ~= activeInput then return end
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			local delta = input.Position - dragStartPos
			if not isDragging and delta.Magnitude >= State.DragThresholdPx then
				isDragging = true
			end

			if isDragging then
				button.Position = UDim2.new(
					buttonStartPos.X.Scale,
					buttonStartPos.X.Offset + delta.X,
					buttonStartPos.Y.Scale,
					buttonStartPos.Y.Offset + delta.Y
				)
			end
		end
	end)

	Connect(UIS.InputEnded, function(input)
		if activeInput == nil or input ~= activeInput then return end
		local wasDragging = isDragging
		activeInput = nil
		dragStartPos = nil
		buttonStartPos = nil
		isDragging = false

		if not wasDragging and onShortClick then
			onShortClick()
		end
	end)
end

local function DestroyAimbotCrosshair()
	if UI.Crosshair then
		pcall(function()
			UI.Crosshair:Destroy()
		end)
		UI.Crosshair = nil
	end
	if UI.GUI then
		local staleDot = UI.GUI:FindFirstChild("AimbotCenterDot")
		if staleDot then
			pcall(function()
				staleDot:Destroy()
			end)
		end
	end
end

local function EnsureAimbotCrosshair()
	if not UI.GUI or not UI.GUI.Parent then return nil end
	if UI.Crosshair and UI.Crosshair.Parent == UI.GUI then
		UI.Crosshair.Position = UDim2.new(0.5, -5, 0.5, -5)
		UI.Crosshair.Visible = true
		return UI.Crosshair
	end

	DestroyAimbotCrosshair()
	local dot = New("Frame", {
		Name = "AimbotCenterDot",
		Size = UDim2.fromOffset(10, 10),
		Position = UDim2.new(0.5, -5, 0.5, -5),
		BackgroundColor3 = Color3.fromRGB(255, 25, 40),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		Visible = true,
		ZIndex = 1000
	}, UI.GUI)
	Corner(dot, 50)
	UI.Crosshair = dot
	return dot
end

local function Cleanup()
	if not State.Alive then return end
	State.Alive = false
	State.Farming.AutoFarmCoin = false
	State.Farming.FlingMurdererWhenFullBag = false
	State.Farming.ShootMurdererWhenFullBag = false
	State.Farming.KillAllWhenFullBag = false
	State.MurdererCombat.KillAllButtonEnabled = false
	State.MurdererCombat.KillAllTriggered = false
	State.Protection.AntiFling = false
	ClearAntiFlingConstraints()

	if Fn.StopTargetedFling then
		Fn.StopTargetedFling()
	end

	if Fn.StopManualKillAll then
		Fn.StopManualKillAll()
	end

	if Fn.StopCoinFarmFlight then
		Fn.StopCoinFarmFlight()
	end

	if Player.Character then
		RestoreFlingCollision(Player.Character)
		RestoreCharacterCollision(Player.Character)
		RestoreOriginalState(Player.Character, Player.Character:FindFirstChildOfClass("Humanoid"))
		StabilizeAndResetCharacterState(Player.Character, Player.Character:FindFirstChildOfClass("Humanoid"))
	else
		pcall(function()
			Workspace.Gravity = State.DefaultGravity
		end)
	end

	DestroyAimbotCrosshair()

	for _, thread in ipairs(UI.Threads) do
		if thread and coroutine.status(thread) ~= "dead" then
			pcall(task.cancel, thread)
		end
	end
	table.clear(UI.Threads)

	for _, connection in ipairs(UI.Connections) do
		if connection and connection.Connected then
			pcall(function()
				connection:Disconnect()
			end)
		end
	end
	table.clear(UI.Connections)

	table.clear(MotionTracker)
	table.clear(MurdererHumanoidTracker)
	ClearAllESP()

	if UI.GUI then
		pcall(function()
			UI.GUI:Destroy()
		end)
	end
end

local function UpdateToggleAppearance(record)
	if not record or not record.Button or not record.Stroke then return end
	if State.RainbowTheme then
		record.Button.BackgroundColor3 = record.Enabled and State.Accent or Color3.fromRGB(0, 0, 0)
	else
		record.Button.BackgroundColor3 = record.Enabled and State.Accent or Color3.fromRGB(65, 65, 70)
	end
	record.Stroke.Color = Color3.fromRGB(0, 0, 0)
	record.Stroke.Transparency = 0
end

local function ApplyTransparency()
	if not UI.Main or not UI.Body or not UI.Sidebar or not UI.Header or not UI.HeaderCover or not UI.MainStroke then return end
	local transparency = State.TransparencyValue / 100
	UI.Main.BackgroundTransparency = transparency
	UI.Body.BackgroundTransparency = transparency
	UI.Sidebar.BackgroundTransparency = transparency
	UI.Header.BackgroundTransparency = 0
	UI.HeaderCover.BackgroundTransparency = 0
	UI.MainStroke.Transparency = 0
end

local function ApplyNormalTheme(themeBackground)
	if not UI.Main or not UI.Body or not UI.Header or not UI.HeaderCover or not UI.Sidebar then return end
	local background = themeBackground or Color3.fromRGB(24, 24, 28)
	local headerBg = Color3.fromRGB(17, 17, 20)
	local sidebarBg = Color3.fromRGB(19, 19, 23)
	local headerBtnBg = Color3.fromRGB(38, 38, 43)
	local rowBg = Color3.fromRGB(34, 34, 39)
	local inactiveTabBg = Color3.fromRGB(28, 28, 34)

	UI.Main.BackgroundColor3 = background
	UI.Body.BackgroundColor3 = background
	UI.Header.BackgroundColor3 = headerBg
	UI.HeaderCover.BackgroundColor3 = headerBg
	UI.Sidebar.BackgroundColor3 = sidebarBg

	if UI.MinimizeButton then
		UI.MinimizeButton.BackgroundColor3 = headerBtnBg
	end
	if UI.SettingsButton then
		UI.SettingsButton.BackgroundColor3 = headerBtnBg
	end
	if UI.CloseButton then
		UI.CloseButton.BackgroundColor3 = headerBtnBg
	end

	for key, tab in pairs(UI.Tabs) do
		if tab then
			tab.BackgroundColor3 = (key == State.ActivePage) and State.Accent or inactiveTabBg
		end
	end

	for _, rec in ipairs(UI.ActionButtonRecords) do
		if rec.Button then rec.Button.BackgroundColor3 = rowBg end
		if rec.Stroke then rec.Stroke.Color = State.Accent end
	end

	for _, record in ipairs(UI.ToggleRecords) do
		if record.Row then record.Row.BackgroundColor3 = rowBg end
		UpdateToggleAppearance(record)
	end

	for _, record in ipairs(UI.AccordionRecords) do
		if record.Container then record.Container.BackgroundColor3 = rowBg end
		if record.Head then record.Head.TextColor3 = Color3.new(1, 1, 1) end
	end
end

local function ShowPage(pageName)
	State.ActivePage = pageName
	for key, page in pairs(UI.Pages) do
		if page then
			page.Visible = (key == pageName)
		end
	end

	if UI.Sidebar then
		UI.Sidebar.Visible = true
	end
	if UI.Content then
		UI.Content.Position = UDim2.fromOffset(130, 0)
		UI.Content.Size = UDim2.new(1, -130, 1, 0)
	end

	for key, tab in pairs(UI.Tabs) do
		if tab then
			TweenService:Create(tab, TweenInfo.new(0.2), {
				BackgroundColor3 = (key == pageName) and State.Accent or Color3.fromRGB(28, 28, 34)
			}):Play()
		end
	end
end

local function SetMinimized(state)
	if not UI.Body or not UI.Main then return end
	State.Minimized = state
	if State.Minimized then
		UI.Body.Visible = true
		TweenService:Create(UI.Main, TweenInfo.new(0.35, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
			Size = UDim2.fromOffset(480, 54)
		}):Play()
		DelayTracked(0.25, function()
			if State.Alive and State.Minimized and UI.Body then UI.Body.Visible = false end
		end)
	else
		UI.Body.Visible = true
		TweenService:Create(UI.Main, TweenInfo.new(0.35, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
			Size = UDim2.fromOffset(480, 390)
		}):Play()
	end
end

local function BuildUI()
	UI.GUI = Instance.new("ScreenGui")
	UI.GUI.Name = "MM2UltimateUI"
	UI.GUI.ResetOnSpawn = false
	UI.GUI.IgnoreGuiInset = true
	UI.GUI.DisplayOrder = 999
	UI.GUI.Parent = PlayerGui

	UI.ShootButton = New("TextButton", {
		Size = UDim2.fromOffset(190, 114),
		Position = UDim2.new(0.8, -95, 0.7, -57),
		BackgroundColor3 = Color3.fromRGB(0, 0, 0),
		Text = "Shoot Murderer",
		TextColor3 = Color3.fromRGB(255, 255, 255),
		TextSize = 16,
		Font = Enum.Font.GothamBold,
		Visible = false,
		Active = true,
		ZIndex = 1001
	}, UI.GUI)
	Corner(UI.ShootButton, 10)
	Stroke(UI.ShootButton, Color3.fromRGB(220, 45, 55), 3.5)

	local killAllBtnW = CmToPx(5)
	local killAllBtnH = CmToPx(3)

	UI.KillAllActionButton = New("TextButton", {
		Name = "KillAllActionButton",
		Size = UDim2.fromOffset(killAllBtnW, killAllBtnH),
		Position = UDim2.new(0.8, -math.floor(killAllBtnW / 2), 0.5, -math.floor(killAllBtnH / 2)),
		BackgroundColor3 = Color3.fromRGB(0, 0, 0),
		BackgroundTransparency = 0,
		Text = "Kill all",
		TextColor3 = Color3.fromRGB(255, 255, 255),
		TextSize = 18,
		Font = Enum.Font.GothamBold,
		BorderSizePixel = 0,
		Visible = false,
		Active = true,
		ZIndex = 1002
	}, UI.GUI)
	Corner(UI.KillAllActionButton, 10)
	Stroke(UI.KillAllActionButton, Color3.fromRGB(220, 45, 55), 3.5)

	UI.Main = New("Frame", {
		Name = "MainWindow",
		Size = UDim2.fromOffset(480, 390),
		Position = UDim2.new(0.5, -240, 0.5, -195),
		BackgroundColor3 = Color3.fromRGB(24, 24, 28),
		BackgroundTransparency = 0,
		BorderSizePixel = 0
	}, UI.GUI)
	Corner(UI.Main, 14)
	UI.MainStroke = Stroke(UI.Main, State.OutlineColor, 2.5)

	UI.Header = New("Frame", {
		Size = UDim2.new(1, 0, 0, 54),
		BackgroundColor3 = Color3.fromRGB(17, 17, 20),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ZIndex = 5
	}, UI.Main)
	Corner(UI.Header, 14)

	UI.HeaderCover = New("Frame", {
		Size = UDim2.new(1, 0, 0, 14),
		Position = UDim2.new(0, 0, 1, -14),
		BackgroundColor3 = UI.Header.BackgroundColor3,
		BorderSizePixel = 0,
		ZIndex = 5
	}, UI.Header)

	UI.TitleLabel = New("TextLabel", {
		Size = UDim2.new(1, -150, 1, 0),
		Position = UDim2.fromOffset(16, 0),
		BackgroundTransparency = 1,
		Text = "MM2 Ultimate Hub",
		TextColor3 = Color3.new(1, 1, 1),
		TextSize = 19,
		Font = Enum.Font.GothamBold,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 6
	}, UI.Header)

	local function HeaderButton(text, x, color)
		local button = New("TextButton", {
			Size = UDim2.fromOffset(36, 36),
			Position = UDim2.new(1, x, 0, 9),
			BackgroundColor3 = Color3.fromRGB(38, 38, 43),
			BackgroundTransparency = 0,
			Text = text,
			TextColor3 = color or Color3.new(1, 1, 1),
			TextSize = 20,
			Font = Enum.Font.GothamBold,
			BorderSizePixel = 0,
			ZIndex = 7
		}, UI.Header)
		Corner(button, 9)
		return button
	end

	UI.MinimizeButton = HeaderButton("−", -126)
	UI.SettingsButton = HeaderButton("⚙", -84)
	UI.CloseButton = HeaderButton("×", -42, Color3.fromRGB(255, 90, 90))

	UI.Body = New("Frame", {
		Name = "Body",
		Position = UDim2.fromOffset(0, 54),
		Size = UDim2.new(1, 0, 1, -54),
		BackgroundColor3 = UI.Main.BackgroundColor3,
		BackgroundTransparency = 0,
		BorderSizePixel = 0
	}, UI.Main)

	UI.Sidebar = New("ScrollingFrame", {
		Size = UDim2.new(0, 130, 1, 0),
		BackgroundColor3 = Color3.fromRGB(19, 19, 23),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ScrollBarThickness = 3,
		CanvasSize = UDim2.new(0, 0, 0, 370)
	}, UI.Body)

	local function SidebarButton(text, yPos)
		local btn = New("TextButton", {
			Size = UDim2.new(1, -16, 0, 40),
			Position = UDim2.fromOffset(8, yPos),
			BackgroundColor3 = Color3.fromRGB(28, 28, 34),
			BackgroundTransparency = 0,
			Text = text,
			TextColor3 = Color3.new(1, 1, 1),
			TextSize = 15,
			Font = Enum.Font.GothamBold,
			BorderSizePixel = 0
		}, UI.Sidebar)
		Corner(btn, 9)
		return btn
	end

	UI.Tabs.Farming = SidebarButton("Farming", 16)
	UI.Tabs.ESP = SidebarButton("ESP", 64)
	UI.Tabs.Sheriff = SidebarButton("Sheriff", 112)
	UI.Tabs.Murderer = SidebarButton("Murderer", 160)
	UI.Tabs.Troll = SidebarButton("Troll", 208)
	UI.Tabs.Fling = SidebarButton("Fling", 256)
	UI.Tabs.Protection = SidebarButton("Protection", 304)

	UI.Content = New("Frame", {
		Position = UDim2.fromOffset(130, 0),
		Size = UDim2.new(1, -130, 1, 0),
		BackgroundTransparency = 1
	}, UI.Body)

	local function Page(name)
		return New("ScrollingFrame", {
			Name = name,
			Size = UDim2.new(1, -16, 1, -16),
			Position = UDim2.fromOffset(8, 8),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScrollBarThickness = 4,
			ScrollBarImageColor3 = State.Accent,
			CanvasSize = UDim2.new(0, 0, 0, 0),
			Visible = false,
			CanvasPosition = Vector2.new(0, 0)
		}, UI.Content)
	end

	UI.Pages.Farming = Page("FarmingPage")
	UI.Pages.ESP = Page("ESP")
	UI.Pages.Sheriff = Page("SheriffPage")
	UI.Pages.Murderer = Page("MurdererPage")
	UI.Pages.Troll = Page("TrollPage")
	UI.Pages.Fling = Page("FlingPage")
	UI.Pages.Protection = Page("ProtectionPage")
	UI.Pages.Settings = Page("Settings")
	UI.Pages.Farming.Visible = true

	local function AddLayout(page)
		local layout = New("UIListLayout", {
			Padding = UDim.new(0, 12),
			SortOrder = Enum.SortOrder.LayoutOrder
		}, page)
		Connect(layout:GetPropertyChangedSignal("AbsoluteContentSize"), function()
			if State.Alive and page and page.Parent then
				page.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y + 16)
			end
		end)
		return layout
	end

	UI.Layouts.Farming = AddLayout(UI.Pages.Farming)
	UI.Layouts.ESP = AddLayout(UI.Pages.ESP)
	UI.Layouts.Sheriff = AddLayout(UI.Pages.Sheriff)
	UI.Layouts.Murderer = AddLayout(UI.Pages.Murderer)
	UI.Layouts.Troll = AddLayout(UI.Pages.Troll)
	UI.Layouts.Fling = AddLayout(UI.Pages.Fling)
	UI.Layouts.Protection = AddLayout(UI.Pages.Protection)
	UI.Layouts.Settings = AddLayout(UI.Pages.Settings)

	local function Label(parent, text)
		return New("TextLabel", {
			Size = UDim2.new(1, -6, 0, 34),
			BackgroundTransparency = 1,
			Text = text,
			TextColor3 = Color3.fromRGB(235, 235, 235),
			TextSize = 17,
			Font = Enum.Font.GothamBold,
			TextXAlignment = Enum.TextXAlignment.Left
		}, parent)
	end

	local function RectangularActionButton(parent, name, callback)
		local btn = New("TextButton", {
			Size = UDim2.new(1, -6, 0, 48),
			BackgroundColor3 = Color3.fromRGB(34, 34, 39),
			BackgroundTransparency = 0,
			Text = name,
			TextColor3 = Color3.new(1, 1, 1),
			TextSize = 15,
			Font = Enum.Font.GothamBold,
			BorderSizePixel = 0
		}, parent)
		Corner(btn, 8)
		local btnStroke = Stroke(btn, State.Accent, 1.8)

		table.insert(UI.ActionButtonRecords, {
			Button = btn,
			Stroke = btnStroke
		})

		Connect(btn.Activated, function()
			if callback then
				callback()
			end
		end)

		return btn
	end

	local function Toggle(parent, name, callback)
		local row = New("Frame", {
			Size = UDim2.new(1, -6, 0, 52),
			BackgroundColor3 = Color3.fromRGB(34, 34, 39),
			BackgroundTransparency = 0,
			BorderSizePixel = 0
		}, parent)
		Corner(row, 10)

		New("TextLabel", {
			Size = UDim2.new(1, -85, 1, 0),
			Position = UDim2.fromOffset(14, 0),
			BackgroundTransparency = 1,
			Text = name,
			TextColor3 = Color3.new(1, 1, 1),
			TextSize = 15,
			Font = Enum.Font.GothamMedium,
			TextXAlignment = Enum.TextXAlignment.Left
		}, row)

		local enabled = false
		local button = New("TextButton", {
			Size = UDim2.fromOffset(54, 28),
			Position = UDim2.new(1, -64, 0.5, -14),
			BackgroundColor3 = Color3.fromRGB(65, 65, 70),
			BackgroundTransparency = 0,
			Text = "",
			BorderSizePixel = 0
		}, row)
		Corner(button, 14)
		local toggleStroke = Stroke(button, Color3.fromRGB(0, 0, 0), 1.5)

		local knob = New("Frame", {
			Size = UDim2.fromOffset(22, 22),
			Position = UDim2.fromOffset(3, 3),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BorderSizePixel = 0
		}, button)
		Corner(knob, 12)

		local record = {Button = button, Row = row, Stroke = toggleStroke, Knob = knob, Enabled = false}
		table.insert(UI.ToggleRecords, record)

		Connect(button.Activated, function()
			enabled = not enabled
			record.Enabled = enabled
			TweenService:Create(knob, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
				Position = enabled and UDim2.new(1, -25, 0, 3) or UDim2.fromOffset(3, 3)
			}):Play()
			UpdateToggleAppearance(record)
			if callback then callback(enabled) end
		end)
		return button
	end

	Label(UI.Pages.Farming, "FARMING")
	Toggle(UI.Pages.Farming, "Auto Farm Coin", function(state)
		State.Farming.AutoFarmCoin = state
		CurrentTargetCoinVisual = nil
		if state then
			State.CoinFarmActive = true
		elseif Fn.StopCoinFarmFlight then
			Fn.StopCoinFarmFlight()
		end
	end)

	do
		local sliderLabel = Label(UI.Pages.Farming, "Farm Speed: " .. State.Farming.FarmSpeed)

		local sliderFrame = New("Frame", {
			Size = UDim2.new(1, -6, 0, 10),
			BackgroundColor3 = Color3.fromRGB(55, 55, 60),
			BackgroundTransparency = 0,
			BorderSizePixel = 0,
			ClipsDescendants = false
		}, UI.Pages.Farming)
		Corner(sliderFrame, 10)

		local initPercent = (State.Farming.FarmSpeed - State.MinFarmSpeed) / (State.MaxFarmSpeed - State.MinFarmSpeed)

		UI.FarmSpeedSliderFill = New("Frame", {
			Size = UDim2.new(initPercent, 0, 1, 0),
			BackgroundColor3 = State.Accent,
			BackgroundTransparency = 0,
			BorderSizePixel = 0,
			ZIndex = 2
		}, sliderFrame)
		Corner(UI.FarmSpeedSliderFill, 10)

		local knobFrame = New("Frame", {
			Size = UDim2.fromOffset(20, 20),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(initPercent, 0, 0.5, 0),
			BackgroundColor3 = Color3.fromRGB(255, 255, 255),
			BackgroundTransparency = 0,
			BorderSizePixel = 0,
			ZIndex = 4
		}, sliderFrame)
		Corner(knobFrame, 50)

		local hitButton = New("TextButton", {
			Size = UDim2.new(1, 0, 0, 34),
			Position = UDim2.new(0, 0, 0.5, -17),
			BackgroundTransparency = 1,
			Text = "",
			Active = true,
			ZIndex = 5
		}, sliderFrame)

		local dragging = false

		local function UpdateFarmSpeed(x)
			local width = sliderFrame.AbsoluteSize.X
			if width <= 0 then return end
			local percent = math.clamp((x - sliderFrame.AbsolutePosition.X) / width, 0, 1)
			local val = math.clamp(math.floor(State.MinFarmSpeed + (percent * (State.MaxFarmSpeed - State.MinFarmSpeed))), State.MinFarmSpeed, State.MaxFarmSpeed)

			TweenService:Create(UI.FarmSpeedSliderFill, TweenInfo.new(0.08), {Size = UDim2.new(percent, 0, 1, 0)}):Play()
			TweenService:Create(knobFrame, TweenInfo.new(0.08), {Position = UDim2.new(percent, 0, 0.5, 0)}):Play()
			sliderLabel.Text = "Farm Speed: " .. val
			State.Farming.FarmSpeed = val
		end

		Connect(hitButton.InputBegan, function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging = true
				UpdateFarmSpeed(input.Position.X)
			end
		end)

		Connect(UIS.InputChanged, function(input)
			if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
				UpdateFarmSpeed(input.Position.X)
			end
		end)

		Connect(UIS.InputEnded, function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging = false
			end
		end)
	end

	Toggle(UI.Pages.Farming, "Underground Coin Farm", function(state)
		State.Farming.UndergroundMode = state
		if not state and Player.Character then
			RestoreOriginalState(Player.Character, Player.Character:FindFirstChildOfClass("Humanoid"))
			StabilizeAndResetCharacterState(Player.Character, Player.Character:FindFirstChildOfClass("Humanoid"))
		end
	end)
	Toggle(UI.Pages.Farming, "Fling Murderer (When Full Bag)", function(state)
		State.Farming.FlingMurdererWhenFullBag = state
		if not state and Fn.StopCoinFarmFlight then
			Fn.StopCoinFarmFlight()
		end
	end)
	Toggle(UI.Pages.Farming, "Shoot Murderer (When Full Bag)", function(state)
		State.Farming.ShootMurdererWhenFullBag = state
	end)
	Toggle(UI.Pages.Farming, "Kill All (When Full Bag)", function(state)
		State.Farming.KillAllWhenFullBag = state
		if not state and Fn.StopCoinFarmFlight then
			Fn.StopCoinFarmFlight()
		end
	end)

	Label(UI.Pages.ESP, "ROLE ESP")
	Toggle(UI.Pages.ESP, "ESP Murderer", function(state) State.ESP.Murderer = state; if Fn.UpdateESP then Fn.UpdateESP() end end)
	Toggle(UI.Pages.ESP, "ESP Sheriff", function(state) State.ESP.Sheriff = state; if Fn.UpdateESP then Fn.UpdateESP() end end)
	Toggle(UI.Pages.ESP, "ESP Innocent", function(state) State.ESP.Innocent = state; if Fn.UpdateESP then Fn.UpdateESP() end end)
	Toggle(UI.Pages.ESP, "ESP Hero", function(state) State.ESP.Hero = state; if Fn.UpdateESP then Fn.UpdateESP() end end)

	Label(UI.Pages.Sheriff, "SHERIFF COMBAT")
	Toggle(UI.Pages.Sheriff, "AimBot", function(state)
		State.Aimbot.Enabled = state
		if not state then
			DestroyAimbotCrosshair()
			return
		end
		State.LastEquipTick = 0
		if Fn.UpdateAimbotState then
			Fn.UpdateAimbotState(true)
		else
			DestroyAimbotCrosshair()
		end
	end)
	Toggle(UI.Pages.Sheriff, "Shoot Murderer button", function(state)
		State.ShootButton.Enabled = state
		if UI.ShootButton then UI.ShootButton.Visible = state end
	end)
	Toggle(UI.Pages.Sheriff, "Auto Grab Gun", function(state) State.AutoGrab.Enabled = state end)

	Label(UI.Pages.Murderer, "MURDERER COMBAT")
	Toggle(UI.Pages.Murderer, "Kill all button", function(state)
		State.MurdererCombat.KillAllButtonEnabled = state
		if UI.KillAllActionButton then UI.KillAllActionButton.Visible = state end
		if not state and Fn.StopManualKillAll then
			Fn.StopManualKillAll()
		end
	end)

	Label(UI.Pages.Troll, "TROLL ACTIONS")
	Toggle(UI.Pages.Troll, ":)", function(state)
		State.Troll.SmileEnabled = state
		if not state and not State.Troll.EvilSmileEnabled and Fn.RestoreStaticModelState then
			Fn.RestoreStaticModelState()
		end
	end)
	Toggle(UI.Pages.Troll, ">:)", function(state)
		State.Troll.EvilSmileEnabled = state
		if not state and not State.Troll.SmileEnabled and Fn.RestoreStaticModelState then
			Fn.RestoreStaticModelState()
		end
	end)

	do
		local baseHeight = 48
		local itemHeight = 34
		local spacing = 6
		local defaultItems = 1
		local expandedHeight = baseHeight + (defaultItems * itemHeight) + ((defaultItems - 1) * spacing) + 16

		local container = New("Frame", {
			Size = UDim2.new(1, -6, 0, baseHeight),
			BackgroundColor3 = Color3.fromRGB(34, 34, 39),
			BackgroundTransparency = 0,
			BorderSizePixel = 0,
			ClipsDescendants = true
		}, UI.Pages.Troll)
		Corner(container, 10)

		local head = New("TextButton", {
			Size = UDim2.new(1, 0, 0, baseHeight),
			BackgroundTransparency = 1,
			Text = "Select Target: Auto (Murderer)     ▼",
			TextColor3 = Color3.new(1, 1, 1),
			TextSize = 15,
			Font = Enum.Font.GothamBold
		}, container)

		local listFrame = New("Frame", {
			Position = UDim2.fromOffset(12, baseHeight),
			Size = UDim2.new(1, -24, 0, 0),
			BackgroundTransparency = 1
		}, container)

		New("UIListLayout", {
			Padding = UDim.new(0, spacing),
			SortOrder = Enum.SortOrder.LayoutOrder
		}, listFrame)

		local open = false
		table.insert(UI.AccordionRecords, {Container = container, Head = head})

		local function GetHeaderArrow()
			return open and "     ▲" or "     ▼"
		end

		local function UpdateHeaderText()
			local name = State.Troll.TargetPlayer and State.Troll.TargetPlayer.Name or "Auto (Murderer)"
			head.Text = "Select Target: " .. name .. GetHeaderArrow()
		end

		local function RefreshTrollTargetList()
			if not State.Alive or not listFrame or not listFrame.Parent then return end
			for _, child in ipairs(listFrame:GetChildren()) do
				if child:IsA("TextButton") then
					child:Destroy()
				end
			end

			local playersList = Players:GetPlayers()
			local count = 0

			local autoBtn = New("TextButton", {
				Size = UDim2.new(1, 0, 0, itemHeight),
				BackgroundColor3 = Color3.fromRGB(44, 44, 50),
				BackgroundTransparency = 0,
				Text = "Auto (Murderer)",
				TextColor3 = Color3.new(1, 1, 1),
				TextSize = 14,
				Font = Enum.Font.GothamMedium,
				BorderSizePixel = 0
			}, listFrame)
			Corner(autoBtn, 8)
			Connect(autoBtn.Activated, function()
				State.Troll.TargetPlayer = nil
				UpdateHeaderText()
			end)
			count = count + 1

			for _, p in ipairs(playersList) do
				if p ~= Player then
					local pBtn = New("TextButton", {
						Size = UDim2.new(1, 0, 0, itemHeight),
						BackgroundColor3 = Color3.fromRGB(44, 44, 50),
						BackgroundTransparency = 0,
						Text = p.Name,
						TextColor3 = Color3.new(1, 1, 1),
						TextSize = 14,
						Font = Enum.Font.GothamMedium,
						BorderSizePixel = 0
					}, listFrame)
					Corner(pBtn, 8)
					Connect(pBtn.Activated, function()
						State.Troll.TargetPlayer = p
						UpdateHeaderText()
					end)
					count = count + 1
				end
			end

			expandedHeight = baseHeight + (count * itemHeight) + ((count - 1) * spacing) + 16
			listFrame.Size = UDim2.new(1, -24, 0, expandedHeight - baseHeight - 12)
			if open then
				container.Size = UDim2.new(1, -6, 0, expandedHeight)
				DelayTracked(0, function()
					if not State.Alive or not UI.Pages.Troll or not UI.Layouts.Troll then return end
					UI.Pages.Troll.CanvasSize = UDim2.new(0, 0, 0, UI.Layouts.Troll.AbsoluteContentSize.Y + 16)
				end)
			end
		end

		RefreshTrollTargetList()

		Connect(Players.PlayerAdded, function()
			RefreshTrollTargetList()
		end)

		Connect(Players.PlayerRemoving, function()
			RefreshTrollTargetList()
		end)

		Connect(head.Activated, function()
			open = not open
			if open then RefreshTrollTargetList() end
			local targetHeight = open and expandedHeight or baseHeight

			TweenService:Create(container, TweenInfo.new(0.3, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
				Size = UDim2.new(1, -6, 0, targetHeight)
			}):Play()

			UpdateHeaderText()
			DelayTracked(0, function()
				if not State.Alive or not UI.Pages.Troll or not UI.Layouts.Troll then return end
				UI.Pages.Troll.CanvasSize = UDim2.new(0, 0, 0, UI.Layouts.Troll.AbsoluteContentSize.Y + 16)
			end)
		end)
	end

	local function CreateTrollSpeedSlider(labelText, initialValue, onChanged)
		local sliderLabel = Label(UI.Pages.Troll, labelText .. ": " .. initialValue)

		local sliderFrame = New("Frame", {
			Size = UDim2.new(1, -6, 0, 10),
			BackgroundColor3 = Color3.fromRGB(55, 55, 60),
			BackgroundTransparency = 0,
			BorderSizePixel = 0,
			ClipsDescendants = false
		}, UI.Pages.Troll)
		Corner(sliderFrame, 10)

		local initPercent = (initialValue - State.MinSpeed) / (State.MaxSpeed - State.MinSpeed)

		local fillFrame = New("Frame", {
			Size = UDim2.new(initPercent, 0, 1, 0),
			BackgroundColor3 = State.Accent,
			BackgroundTransparency = 0,
			BorderSizePixel = 0,
			ZIndex = 2
		}, sliderFrame)
		Corner(fillFrame, 10)

		local knobFrame = New("Frame", {
			Size = UDim2.fromOffset(20, 20),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(initPercent, 0, 0.5, 0),
			BackgroundColor3 = Color3.fromRGB(255, 255, 255),
			BackgroundTransparency = 0,
			BorderSizePixel = 0,
			ZIndex = 4
		}, sliderFrame)
		Corner(knobFrame, 50)

		local hitButton = New("TextButton", {
			Size = UDim2.new(1, 0, 0, 34),
			Position = UDim2.new(0, 0, 0.5, -17),
			BackgroundTransparency = 1,
			Text = "",
			Active = true,
			ZIndex = 5
		}, sliderFrame)

		local dragging = false

		local function UpdateValue(x)
			local width = sliderFrame.AbsoluteSize.X
			if width <= 0 then return end
			local percent = math.clamp((x - sliderFrame.AbsolutePosition.X) / width, 0, 1)
			local val = math.clamp(math.floor(State.MinSpeed + (percent * (State.MaxSpeed - State.MinSpeed))), State.MinSpeed, State.MaxSpeed)

			TweenService:Create(fillFrame, TweenInfo.new(0.08), {Size = UDim2.new(percent, 0, 1, 0)}):Play()
			TweenService:Create(knobFrame, TweenInfo.new(0.08), {Position = UDim2.new(percent, 0, 0.5, 0)}):Play()
			sliderLabel.Text = labelText .. ": " .. val
			if onChanged then
				onChanged(val)
			end
		end

		Connect(hitButton.InputBegan, function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging = true
				UpdateValue(input.Position.X)
			end
		end)

		Connect(UIS.InputChanged, function(input)
			if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
				UpdateValue(input.Position.X)
			end
		end)

		Connect(UIS.InputEnded, function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging = false
			end
		end)

		return fillFrame
	end

	UI.TrollSliderFill = CreateTrollSpeedSlider(":) Speed", State.BaseSpeed, function(val)
		State.Troll.Speed = val
	end)

	UI.EvilTrollSliderFill = CreateTrollSpeedSlider(">:) Speed", State.BaseSpeed, function(val)
		State.Troll.EvilSpeed = val
	end)

	Label(UI.Pages.Fling, "FLING DOWN")
	RectangularActionButton(UI.Pages.Fling, "Fling Sheriff/Hero", function()
		if Fn.StartTargetedFling then Fn.StartTargetedFling("SheriffHero") end
	end)
	RectangularActionButton(UI.Pages.Fling, "Fling Murderer", function()
		if Fn.StartTargetedFling then Fn.StartTargetedFling("Murderer") end
	end)

	Label(UI.Pages.Protection, "PROTECTION")
	Toggle(UI.Pages.Protection, "Anti Fling", function(state)
		State.Protection.AntiFling = state
		if not state then
			ClearAntiFlingConstraints()
			StabilizeAndResetCharacterState(Player.Character, Player.Character and Player.Character:FindFirstChildOfClass("Humanoid"))
		end
	end)

	Label(UI.Pages.Settings, "GENERAL SETTINGS")
	UI.TransparencyLabel = Label(UI.Pages.Settings, "Window Transparency: 0%")

	UI.Slider = New("Frame", {
		Size = UDim2.new(1, -10, 0, 10),
		BackgroundColor3 = Color3.fromRGB(55, 55, 60),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ClipsDescendants = false
	}, UI.Pages.Settings)
	Corner(UI.Slider, 10)

	UI.SliderFill = New("Frame", {
		Size = UDim2.new(0, 0, 1, 0),
		BackgroundColor3 = State.Accent,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ZIndex = 2
	}, UI.Slider)
	Corner(UI.SliderFill, 10)

	UI.SliderKnob = New("Frame", {
		Size = UDim2.fromOffset(20, 20),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ZIndex = 4
	}, UI.Slider)
	Corner(UI.SliderKnob, 50)

	UI.SliderButton = New("TextButton", {
		Size = UDim2.new(1, 0, 0, 34),
		Position = UDim2.new(0, 0, 0.5, -17),
		BackgroundTransparency = 1,
		Text = "",
		Active = true,
		ZIndex = 5
	}, UI.Slider)

	local function UpdateTransparency(x)
		local width = UI.Slider.AbsoluteSize.X
		if width <= 0 then return end
		local percent = math.clamp((x - UI.Slider.AbsolutePosition.X) / width, 0, 1)
		State.TransparencyValue = math.floor(percent * 80)
		TweenService:Create(UI.SliderFill, TweenInfo.new(0.08), {Size = UDim2.new(percent, 0, 1, 0)}):Play()
		TweenService:Create(UI.SliderKnob, TweenInfo.new(0.08), {Position = UDim2.new(percent, 0, 0.5, 0)}):Play()
		UI.TransparencyLabel.Text = "Window Transparency: " .. State.TransparencyValue .. "%"
		ApplyTransparency()
	end

	Connect(UI.SliderButton.InputBegan, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			State.DraggingSlider = true
			UpdateTransparency(input.Position.X)
		end
	end)

	Connect(UIS.InputChanged, function(input)
		if State.DraggingSlider and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			UpdateTransparency(input.Position.X)
		end
	end)

	Connect(UIS.InputEnded, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			State.DraggingSlider = false
		end
	end)

	local function Accordion(parent, title, callback)
		local baseHeight = 48
		local itemHeight = 34
		local spacing = 6
		local totalItems = #State.ColorNames
		local expandedHeight = baseHeight + (totalItems * itemHeight) + ((totalItems - 1) * spacing) + 16

		local container = New("Frame", {
			Size = UDim2.new(1, -6, 0, baseHeight),
			BackgroundColor3 = Color3.fromRGB(34, 34, 39),
			BackgroundTransparency = 0,
			BorderSizePixel = 0,
			ClipsDescendants = true
		}, parent)
		Corner(container, 10)

		local head = New("TextButton", {
			Size = UDim2.new(1, 0, 0, baseHeight),
			BackgroundTransparency = 1,
			Text = title .. "     ▼",
			TextColor3 = Color3.new(1, 1, 1),
			TextSize = 15,
			Font = Enum.Font.GothamBold
		}, container)

		local list = New("Frame", {
			Position = UDim2.fromOffset(12, baseHeight),
			Size = UDim2.new(1, -24, 0, expandedHeight - baseHeight - 12),
			BackgroundTransparency = 1
		}, container)

		New("UIListLayout", {
			Padding = UDim.new(0, spacing),
			SortOrder = Enum.SortOrder.LayoutOrder
		}, list)

		local open = false
		table.insert(UI.AccordionRecords, {Container = container, Head = head})

		for _, colorName in ipairs(State.ColorNames) do
			local button = New("TextButton", {
				Size = UDim2.new(1, 0, 0, itemHeight),
				BackgroundColor3 = Color3.fromRGB(44, 44, 50),
				BackgroundTransparency = 0,
				Text = colorName,
				TextColor3 = Color3.new(1, 1, 1),
				TextSize = 14,
				Font = Enum.Font.GothamMedium,
				BorderSizePixel = 0
			}, list)
			Corner(button, 8)

			Connect(button.MouseEnter, function()
				TweenService:Create(button, TweenInfo.new(0.2), {BackgroundColor3 = Color3.fromRGB(60, 60, 70)}):Play()
			end)
			Connect(button.MouseLeave, function()
				TweenService:Create(button, TweenInfo.new(0.2), {BackgroundColor3 = Color3.fromRGB(44, 44, 50)}):Play()
			end)

			Connect(button.Activated, function()
				if callback then callback(colorName) end
			end)
		end

		Connect(head.Activated, function()
			open = not open
			local targetHeight = open and expandedHeight or baseHeight

			TweenService:Create(container, TweenInfo.new(0.3, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
				Size = UDim2.new(1, -6, 0, targetHeight)
			}):Play()

			head.Text = title .. (open and "     ▲" or "     ▼")
			DelayTracked(0, function()
				if not State.Alive or not UI.Pages.Settings or not UI.Layouts.Settings then return end
				UI.Pages.Settings.CanvasSize = UDim2.new(0, 0, 0, UI.Layouts.Settings.AbsoluteContentSize.Y + 16)
			end)
		end)
	end

	Accordion(UI.Pages.Settings, "Outline Color", function(colorName)
		if colorName == "Rainbow" then
			State.RainbowOutline = true
		else
			State.RainbowOutline = false
			State.OutlineColor = State.Colors[colorName] or State.Colors.Red
			if UI.MainStroke then UI.MainStroke.Color = State.OutlineColor end
		end
	end)

	Accordion(UI.Pages.Settings, "Window Theme", function(colorName)
		if colorName == "Rainbow" then
			State.RainbowTheme = true
		else
			State.RainbowTheme = false
			State.Accent = State.Colors[colorName] or State.Colors.Red
			local background = State.ThemeColors[colorName]
			ApplyNormalTheme(background)

			if UI.FarmSpeedSliderFill then
				UI.FarmSpeedSliderFill.BackgroundColor3 = State.Accent
			end
			if UI.TrollSliderFill then
				UI.TrollSliderFill.BackgroundColor3 = State.Accent
			end
			if UI.EvilTrollSliderFill then
				UI.EvilTrollSliderFill.BackgroundColor3 = State.Accent
			end
			if UI.SliderFill then
				UI.SliderFill.BackgroundColor3 = State.Accent
			end

			if UI.MainStroke then
				UI.MainStroke.Color = State.OutlineColor
			end
			ApplyTransparency()
		end
	end)

	Connect(UI.Tabs.Farming.Activated, function() ShowPage("Farming") end)
	Connect(UI.Tabs.ESP.Activated, function() ShowPage("ESP") end)
	Connect(UI.Tabs.Sheriff.Activated, function() ShowPage("Sheriff") end)
	Connect(UI.Tabs.Murderer.Activated, function() ShowPage("Murderer") end)
	Connect(UI.Tabs.Troll.Activated, function() ShowPage("Troll") end)
	Connect(UI.Tabs.Fling.Activated, function() ShowPage("Fling") end)
	Connect(UI.Tabs.Protection.Activated, function() ShowPage("Protection") end)

	Connect(UI.SettingsButton.Activated, function()
		State.SettingsOpen = not State.SettingsOpen
		if State.SettingsOpen then
			ShowPage("Settings")
		else
			ShowPage("Farming")
		end
	end)

	Connect(UI.MinimizeButton.Activated, function()
		SetMinimized(not State.Minimized)
	end)

	Connect(UI.Header.InputBegan, function(input)
		if not UI.Main then return end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			State.DraggingWindow = true
			State.DragStart = input.Position
			State.StartPosition = UI.Main.Position
			State.DragInput = input
		end
	end)

	Connect(UIS.InputChanged, function(input)
		if State.DraggingWindow and State.DragStart and State.StartPosition and UI.Main and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = input.Position - State.DragStart
			UI.Main.Position = UDim2.new(
				State.StartPosition.X.Scale, State.StartPosition.X.Offset + delta.X,
				State.StartPosition.Y.Scale, State.StartPosition.Y.Offset + delta.Y
			)
		end
	end)

	Connect(UIS.InputEnded, function(input)
		if input == State.DragInput or input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			State.DraggingWindow = false
			State.DragInput = nil
		end
	end)

	Connect(UI.CloseButton.Activated, function() Cleanup() end)

	MakeDraggableActionButton(UI.KillAllActionButton, function()
		if not State.MurdererCombat.KillAllButtonEnabled then return end
		State.MurdererCombat.KillAllTriggered = true
	end)

	MakeDraggableActionButton(UI.ShootButton, function()
		if Fn.ShootAtMurderer then
			Fn.ShootAtMurderer()
		end
	end)

	ApplyTransparency()
	ApplyNormalTheme()
end

BuildUI()

if Player.Character then
	local initChar = Player.Character
	local initHum = initChar:FindFirstChildOfClass("Humanoid")
	CaptureInitialCharacterState(initChar, initHum)
	RestoreOriginalState(initChar, initHum)
	StabilizeAndResetCharacterState(initChar, initHum)
end

local function IsGunItem(item)
	return item and item:IsA("Tool") and (item.Name == "Gun" or item:GetAttribute("IsGun") == true)
end

local function GetGunState()
	local backpack = Player:FindFirstChildOfClass("Backpack")
	if backpack then
		for _, item in ipairs(backpack:GetChildren()) do
			if IsGunItem(item) then
				return "Backpack", item
			end
		end
	end

	local char = Player.Character
	if char then
		for _, item in ipairs(char:GetChildren()) do
			if IsGunItem(item) then
				return "Equipped", item
			end
		end
	end

	return "None", nil
end

local function FindGunTool()
	if Player.Character then
		for _, item in ipairs(Player.Character:GetChildren()) do
			if IsGunItem(item) then
				return item, true, true
			end
		end
	end

	local backpack = Player:FindFirstChildOfClass("Backpack")
	if backpack then
		for _, item in ipairs(backpack:GetChildren()) do
			if IsGunItem(item) then
				return item, false, true
			end
		end
	end

	return nil, false, false
end

local function InstantEquipGun(char, hum)
	if not char or not char.Parent or not hum or not hum.Parent or hum.Health <= 0 then
		return nil, false
	end

	local gunTool, isEquipped, found = FindGunTool()
	if not found or not gunTool or not gunTool.Parent then
		return nil, false
	end

	if isEquipped and gunTool.Parent == char then
		return gunTool, true
	end

	State.LastEquipTick = tick()
	pcall(function()
		hum:EquipTool(gunTool)
	end)

	if gunTool.Parent ~= char then
		pcall(function()
			gunTool.Parent = char
		end)
	end

	return gunTool, (gunTool.Parent == char)
end

local function HasGun(p)
	if not p then return false end
	if p.Character then
		for _, item in ipairs(p.Character:GetChildren()) do
			if IsGunItem(item) then
				return true
			end
		end
	end
	local backpack = p:FindFirstChildOfClass("Backpack")
	if backpack then
		for _, item in ipairs(backpack:GetChildren()) do
			if IsGunItem(item) then
				return true
			end
		end
	end
	return false
end

local function IsHoldingKnife(p)
	if not p or not p.Character then return false end
	for _, item in ipairs(p.Character:GetChildren()) do
		if item:IsA("Tool") and (item.Name == "Knife" or item:GetAttribute("IsKnife") == true) then
			return true
		end
	end
	return false
end

local function IsSheriffDead()
	for _, entry in pairs(UI.RoundRolesCache) do
		if type(entry) == "table" and entry.Role == "Sheriff" and entry.Dead then
			return true
		end
	end
	return false
end

local function HasAnyAliveHero()
	for p, _ in pairs(UI.HeroPlayers) do
		local entry = p and UI.RoundRolesCache[p.Name]
		if p and p.Parent and entry and not entry.Dead and (entry.Role == "Innocent" or entry.Role == "Hero") then
			local hum = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
			if not hum or hum.Health > 0 then
				return true
			end
		end
	end
	return false
end

local function SyncHeroStates()
	for p, _ in pairs(UI.HeroPlayers) do
		local entry = p and UI.RoundRolesCache[p.Name]
		local hum = p and p.Character and p.Character:FindFirstChildOfClass("Humanoid")
		local isDeadChar = hum and hum.Health <= 0
		if not p or not p.Parent or not entry or entry.Dead or isDeadChar or (entry.Role ~= "Innocent" and entry.Role ~= "Hero") then
			UI.HeroPlayers[p] = nil
		end
	end

	if IsSheriffDead() and not HasAnyAliveHero() then
		for _, p in ipairs(Players:GetPlayers()) do
			local entry = UI.RoundRolesCache[p.Name]
			if entry and not entry.Dead and entry.Role == "Innocent" and HasGun(p) then
				local hum = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
				if not hum or hum.Health > 0 then
					UI.HeroPlayers[p] = true
					break
				end
			end
		end
	end
end

local function GetPlayerRole(p)
	if not p then return nil end
	local entry = UI.RoundRolesCache[p.Name]
	if entry and entry.Dead then
		UI.HeroPlayers[p] = nil
		return nil
	end

	if entry and entry.Role then
		if entry.Role == "Sheriff" then
			return "Sheriff"
		elseif entry.Role == "Murderer" then
			return "Murderer"
		elseif entry.Role == "Hero" then
			return "Hero"
		elseif entry.Role == "Innocent" then
			if UI.HeroPlayers[p] or (IsSheriffDead() and HasGun(p)) then
				return "Hero"
			end
			return "Innocent"
		end
	end

	return nil
end

local function FindMurdererHumanoid()
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= Player and p.Parent and p.Character then
			local entry = UI.RoundRolesCache[p.Name]
			local isMurderer = (entry and entry.Role == "Murderer" and not entry.Dead)
				or (GetPlayerRole(p) == "Murderer")
			if isMurderer then
				local hum = p.Character:FindFirstChildOfClass("Humanoid")
				if hum and hum.Parent and hum.Health > 0 then
					return p, hum, p.Character
				end
			end
		end
	end

	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= Player and p.Parent and p.Character then
			local hum = p.Character:FindFirstChildOfClass("Humanoid")
			if hum and hum.Parent and hum.Health > 0 then
				local hasKnife = IsHoldingKnife(p)
				if not hasKnife then
					local backpack = p:FindFirstChildOfClass("Backpack")
					if backpack then
						for _, item in ipairs(backpack:GetChildren()) do
							if item:IsA("Tool") and (item.Name == "Knife" or item:GetAttribute("IsKnife") == true) then
								hasKnife = true
								break
							end
						end
					end
				end

				if hasKnife then
					return p, hum, p.Character
				end
			end
		end
	end

	return nil, nil, nil
end

local function GetMurdererRootPart(hum, char)
	if not char or not char.Parent then
		char = hum and hum.Parent
	end
	if not char or not char.Parent then
		return nil
	end

	local part = char:FindFirstChild("UpperTorso")
		or char:FindFirstChild("Torso")
		or char:FindFirstChild("HumanoidRootPart")
		or (hum and hum.RootPart and hum.RootPart:IsA("BasePart") and hum.RootPart)
		or char:FindFirstChild("Head")

	if part and part:IsA("BasePart") and part.Parent then
		return part
	end

	return nil
end

local function GetCurrentExactCoordinates(targetPlayer, targetHum, targetChar, fallbackPart)
	local _, liveHum, liveChar = FindMurdererHumanoid()
	local char = (liveChar and liveChar.Parent) and liveChar or targetChar
	local hum = (liveHum and liveHum.Parent) and liveHum or targetHum
	local part = (char and GetMurdererRootPart(hum, char))
		or (fallbackPart and fallbackPart.Parent and fallbackPart)

	if not part or not part.Parent then
		return nil, nil
	end

	return part, part.CFrame.Position
end

local function UpdateHumanoidMotion(hum, char)
	if not hum or not hum.Parent or hum.Health <= 0 then
		return nil, Vector3.zero, nil
	end

	char = char or hum.Parent
	local anchorPart = GetMurdererRootPart(hum, char)
	if not anchorPart then
		return nil, Vector3.zero, nil
	end

	local now = os.clock()
	local currentPos = anchorPart.CFrame.Position
	local state = hum:GetState()
	local moveDir = hum.MoveDirection
	local rawVel = anchorPart.AssemblyLinearVelocity or Vector3.zero

	local entry = MurdererHumanoidTracker[hum]
	if not entry then
		entry = {
			LastPos = currentPos,
			Vel = rawVel,
			Accel = Vector3.zero,
			LastTick = now,
			LastState = state,
			LastJumpTick = 0,
			LastMoveDir = moveDir,
			PeakY = currentPos.Y
		}
		MurdererHumanoidTracker[hum] = entry
		return currentPos, rawVel, entry
	end

	local dt = now - entry.LastTick
	if dt > 0.0005 and dt < 0.25 then
		local delta = currentPos - entry.LastPos
		if delta.Magnitude < 45 then
			local measuredVel = delta / dt
			local newVel = Vector3.new(
				(measuredVel.X * 0.75) + (rawVel.X * 0.25),
				(measuredVel.Y * 0.75) + (rawVel.Y * 0.25),
				(measuredVel.Z * 0.75) + (rawVel.Z * 0.25)
			)
			local measuredAccel = (newVel - entry.Vel) / dt
			entry.Accel = Vector3.new(
				math.clamp(measuredAccel.X, -200, 200),
				math.clamp(measuredAccel.Y, -350, 350),
				math.clamp(measuredAccel.Z, -200, 200)
			)
			entry.Vel = newVel
		else
			entry.Vel = rawVel
			entry.Accel = Vector3.zero
		end
		entry.LastPos = currentPos
		entry.LastTick = now
	elseif dt >= 0.25 then
		entry.Vel = rawVel
		entry.Accel = Vector3.zero
		entry.LastPos = currentPos
		entry.LastTick = now
	end

	if state == Enum.HumanoidStateType.Jumping and entry.LastState ~= Enum.HumanoidStateType.Jumping then
		entry.LastJumpTick = now
		entry.PeakY = currentPos.Y
	elseif state == Enum.HumanoidStateType.Jumping or state == Enum.HumanoidStateType.Freefall then
		if currentPos.Y > entry.PeakY then
			entry.PeakY = currentPos.Y
		end
	else
		entry.PeakY = currentPos.Y
	end

	entry.LastState = state
	entry.LastMoveDir = moveDir
	return currentPos, entry.Vel, entry
end

local function UpdateSilentMurdererTracking()
	local targetPlayer, hum, char = FindMurdererHumanoid()
	if not targetPlayer or not targetPlayer.Parent or not hum or not hum.Parent or hum.Health <= 0 or not char or not char.Parent then
		SilentAimState.TargetPlayer = nil
		SilentAimState.TargetHumanoid = nil
		SilentAimState.TargetPart = nil
		SilentAimState.LastPoint = nil
		return nil, nil, nil
	end

	local rootPart = GetMurdererRootPart(hum, char)
	if not rootPart then
		SilentAimState.TargetPlayer = targetPlayer
		SilentAimState.TargetHumanoid = hum
		SilentAimState.TargetPart = nil
		SilentAimState.LastPoint = nil
		return targetPlayer, hum, nil
	end

	UpdateHumanoidMotion(hum, char)

	local exactPos = rootPart.CFrame.Position
	SilentAimState.TargetPlayer = targetPlayer
	SilentAimState.TargetHumanoid = hum
	SilentAimState.TargetPart = rootPart
	SilentAimState.LastPoint = exactPos
	SilentAimState.LastUpdateTick = os.clock()

	return targetPlayer, rootPart, exactPos
end

local function GetMurdererAimTarget()
	local targetPlayer, hum, char = FindMurdererHumanoid()
	if not targetPlayer or not targetPlayer.Parent or not hum or not hum.Parent or hum.Health <= 0 or not char or not char.Parent then
		SilentAimState.TargetPlayer = nil
		SilentAimState.TargetHumanoid = nil
		SilentAimState.TargetPart = nil
		SilentAimState.LastPoint = nil
		return nil, nil, nil
	end

	local aimPart = GetMurdererRootPart(hum, char)
	if not aimPart or not aimPart.Parent then
		SilentAimState.TargetPlayer = targetPlayer
		SilentAimState.TargetHumanoid = hum
		SilentAimState.TargetPart = nil
		SilentAimState.LastPoint = nil
		return nil, nil, nil
	end

	UpdateHumanoidMotion(hum, char)

	local currentPos = aimPart.CFrame.Position
	SilentAimState.TargetPlayer = targetPlayer
	SilentAimState.TargetHumanoid = hum
	SilentAimState.TargetPart = aimPart
	SilentAimState.LastPoint = currentPos
	SilentAimState.LastUpdateTick = os.clock()

	return targetPlayer, aimPart, currentPos
end

local function FindPlayerWithKnife()
	local targetPlayer, targetPart = GetMurdererAimTarget()
	return targetPlayer, targetPart
end

local function FindSheriffOrHeroTarget()
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= Player and p.Character then
			local role = GetPlayerRole(p)
			if role == "Sheriff" or role == "Hero" then
				local hum = p.Character:FindFirstChildOfClass("Humanoid")
				if not hum or hum.Health > 0 then
					local targetPart = p.Character:FindFirstChild("HumanoidRootPart")
						or p.Character:FindFirstChild("UpperTorso")
						or p.Character:FindFirstChild("Torso")
						or p.Character:FindFirstChild("Head")
					if targetPart and targetPart:IsA("BasePart") then
						return p, targetPart
					end
				end
			end
		end
	end

	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= Player and p.Character and HasGun(p) then
			local entry = UI.RoundRolesCache[p.Name]
			if not entry or entry.Dead ~= true then
				local hum = p.Character:FindFirstChildOfClass("Humanoid")
				if not hum or hum.Health > 0 then
					local targetPart = p.Character:FindFirstChild("HumanoidRootPart")
						or p.Character:FindFirstChild("Head")
					if targetPart and targetPart:IsA("BasePart") then
						return p, targetPart
					end
				end
			end
		end
	end

	return nil, nil
end

local function FindMurdererFlingTarget()
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= Player and p.Character and GetPlayerRole(p) == "Murderer" then
			local hum = p.Character:FindFirstChildOfClass("Humanoid")
			if not hum or hum.Health > 0 then
				local targetPart = p.Character:FindFirstChild("HumanoidRootPart")
					or p.Character:FindFirstChild("Torso")
					or p.Character:FindFirstChild("UpperTorso")
					or p.Character:FindFirstChild("Head")
				if targetPart and targetPart:IsA("BasePart") then
					return p, targetPart
				end
			end
		end
	end

	local knifePlayer, knifePart = FindPlayerWithKnife()
	if knifePlayer and knifePart then
		return knifePlayer, knifePart
	end

	return nil, nil
end

local function ZeroRootAndStabilize(char, hrp, hum)
	if hrp and hrp:IsA("BasePart") and hrp.Parent then
		pcall(function()
			hrp.CanCollide = false
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.AssemblyAngularVelocity = Vector3.zero
		end)
	end
	if char and char.Parent then
		for _, part in ipairs(char:GetDescendants()) do
			if part:IsA("BasePart") and part ~= hrp then
				pcall(function()
					part.AssemblyLinearVelocity = Vector3.zero
					part.AssemblyAngularVelocity = Vector3.zero
				end)
			end
		end
	end
	if hum and hum.Parent then
		pcall(function()
			hum.BreakJointsOnDeath = false
			hum.PlatformStand = false
			hum.Sit = false
			if hum.Health > 0 and hum:GetState() == Enum.HumanoidStateType.Dead then
				hum:ChangeState(Enum.HumanoidStateType.Running)
			end
		end)
	end
end

local function ProtectSelfFromPhysicsReset(char, hum, anchorCFrame)
	if not char or not char.Parent or not hum or not hum.Parent then
		return false
	end

	pcall(function()
		hum.BreakJointsOnDeath = false
		if hum.Health > 0 and hum:GetState() == Enum.HumanoidStateType.Dead then
			hum:ChangeState(Enum.HumanoidStateType.Running)
		end
	end)

	local hrp = char:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		local destroyY = Workspace.FallenPartsDestroyHeight
		local minSafeY = (destroyY == destroyY) and (destroyY + 65) or -400
		if anchorCFrame then
			minSafeY = math.max(minSafeY, anchorCFrame.Position.Y - 18)
		end

		if hrp.Position.Y < minSafeY then
			if anchorCFrame then
				pcall(function()
					hrp.CFrame = anchorCFrame
				end)
			end
			ZeroRootAndStabilize(char, hrp, hum)
			return false
		end
	end

	return true
end

local function GetFlingRootPart(character)
	if not character or not character.Parent then return nil end

	for _, partName in ipairs({"UpperTorso", "Torso", "LowerTorso", "Head"}) do
		local part = character:FindFirstChild(partName)
		if part and part:IsA("BasePart") and part.CanCollide then
			return part
		end
	end

	for _, partName in ipairs({"UpperTorso", "Torso", "LowerTorso", "HumanoidRootPart", "Head"}) do
		local part = character:FindFirstChild(partName)
		if part and part:IsA("BasePart") then
			return part
		end
	end

	return character:FindFirstChildWhichIsA("BasePart")
end

local function PulseTouchWithTarget(char, hrp, targetChar, targetPart)
	if typeof(firetouchinterest) ~= "function" or not char or not targetPart or not targetPart.Parent then
		return
	end

	local myParts = {}
	for _, part in ipairs(char:GetDescendants()) do
		if part:IsA("BasePart") and part.Parent and part ~= hrp then
			table.insert(myParts, part)
		end
	end
	if hrp and hrp:IsA("BasePart") and hrp.Parent then
		table.insert(myParts, hrp)
	end

	local enemyParts = {targetPart}
	if targetChar and targetChar.Parent then
		for _, partName in ipairs({"UpperTorso", "Torso", "LowerTorso", "Head", "HumanoidRootPart"}) do
			local p = targetChar:FindFirstChild(partName)
			if p and p:IsA("BasePart") and p ~= targetPart then
				table.insert(enemyParts, p)
			end
		end
	end

	pcall(function()
		for _, mPart in ipairs(myParts) do
			for _, ePart in ipairs(enemyParts) do
				if mPart.Parent and ePart.Parent then
					firetouchinterest(mPart, ePart, 0)
					firetouchinterest(mPart, ePart, 1)
				end
			end
		end
	end)
end

local function PrepareCharacterForDownwardFling(char, hrp, hum, targetChar, targetPart)
	CaptureInitialCharacterState(char, hum)
	SetCharacterFlightNoClip(char, false)
	SyncFlingCollisionWithTarget(char, targetChar)

	local targetGroup = SafeGetCollisionGroup(targetPart)
	for _, part in ipairs(char:GetDescendants()) do
		if part:IsA("BasePart") then
			if targetGroup then
				SafeSetCollisionGroup(part, targetGroup)
			end
			pcall(function()
				part.CanCollide = (part ~= hrp)
			end)
		end
	end

	if hum then
		pcall(function()
			hum.BreakJointsOnDeath = false
			hum.AutoRotate = false
			hum.PlatformStand = false
			hum.Sit = false
		end)
	end
end

local function IsTargetFlungIntoVoid(targetPart, startY)
	if not targetPart or not targetPart.Parent then
		return true
	end
	local pos = targetPart.Position
	local vel = targetPart.AssemblyLinearVelocity or Vector3.zero
	local destroyY = Workspace.FallenPartsDestroyHeight
	if destroyY == destroyY and pos.Y <= destroyY + 50 then
		return true
	end
	if startY and pos.Y <= startY - 30 then
		return true
	end
	if vel.Y <= -180 then
		return true
	end
	return false
end

local function ApplyDownwardPushAgainstTarget(char, hrp, targetChar, targetPart, dt)
	if not hrp or not hrp.Parent or not targetPart or not targetPart.Parent then return end
	local stepDt = math.clamp(dt or (1 / 60), 0, 0.05)
	State.FlingPhase = (State.FlingPhase + stepDt * 840) % (math.pi * 2)
	FlingRuntime.Attempts = FlingRuntime.Attempts + 1

	local now = os.clock()
	if now - FlingRuntime.LastStrikeTick >= 0.035 then
		FlingRuntime.LastStrikeTick = now
		FlingRuntime.StrikeToggle = not FlingRuntime.StrikeToggle
	end

	local targetVel = targetPart.AssemblyLinearVelocity or Vector3.zero
	local leadPos = targetPart.Position + Vector3.new(targetVel.X * 0.03, 0, targetVel.Z * 0.03)

	local strikePos
	if FlingRuntime.StrikeToggle then
		strikePos = Vector3.new(
			leadPos.X + math.cos(State.FlingPhase) * 0.35,
			leadPos.Y + 0.55,
			leadPos.Z + math.sin(State.FlingPhase) * 0.35
		)
	else
		local sideAngle = State.FlingPhase + math.pi * 0.5
		strikePos = Vector3.new(
			leadPos.X + math.cos(sideAngle) * 3.2,
			leadPos.Y + 2.2,
			leadPos.Z + math.sin(sideAngle) * 3.2
		)
	end

	local downImpulse = Vector3.new(0, -85000, 0)
	local spinImpulse = Vector3.new(3500000, 3500000, 3500000)

	pcall(function()
		hrp.CFrame = CFrame.new(strikePos) * CFrame.Angles(State.FlingPhase * 19, State.FlingPhase * 23, State.FlingPhase * 19)
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.AssemblyAngularVelocity = Vector3.zero
	end)

	for _, part in ipairs(char:GetDescendants()) do
		if part:IsA("BasePart") and part ~= hrp then
			pcall(function()
				part.AssemblyLinearVelocity = downImpulse
				part.AssemblyAngularVelocity = spinImpulse
			end)
		end
	end

	PulseTouchWithTarget(char, hrp, targetChar, targetPart)

	for _, part in ipairs(char:GetDescendants()) do
		if part:IsA("BasePart") and part ~= hrp then
			pcall(function()
				part.AssemblyLinearVelocity = Vector3.zero
				part.AssemblyAngularVelocity = Vector3.zero
			end)
		end
	end
end

Fn.StartTargetedFling = function(mode)
	local char = Player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not hrp or not hum or hum.Health <= 0 then
		return
	end

	local targetPlayer = nil
	if mode == "SheriffHero" then
		targetPlayer = FindSheriffOrHeroTarget()
	elseif mode == "Murderer" then
		targetPlayer = FindMurdererFlingTarget()
	end

	local targetChar = targetPlayer and targetPlayer.Character
	local targetPart = GetFlingRootPart(targetChar)
	if not targetPlayer or not targetPart then
		return
	end

	ResetFlingRuntime()
	FlingRuntime.LastTargetPos = targetPart.Position
	CaptureInitialCharacterState(char, hum)
	State.FlingAction.AnchorCFrame = hrp.CFrame
	State.FlingAction.TargetStartY = targetPart.Position.Y
	State.FlingAction.Active = true
	State.FlingAction.Mode = mode
	State.FlingAction.StartedAt = tick()
	State.FlingAction.Phase = 0
	PrepareCharacterForDownwardFling(char, hrp, hum, targetChar, targetPart)
end

Fn.StopTargetedFling = function()
	local anchor = State.FlingAction.AnchorCFrame
	State.FlingAction.Active = false
	State.FlingAction.Mode = nil
	State.FlingAction.AnchorCFrame = nil
	State.FlingAction.TargetStartY = nil
	State.FlingAction.StartedAt = 0
	State.FlingAction.Phase = 0
	ResetFlingRuntime()

	local char = Player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	RestoreFlingCollision(char)
	if anchor and hrp and hrp.Parent then
		pcall(function()
			hrp.CFrame = anchor
		end)
	end
	ZeroRootAndStabilize(char, hrp, hum)
	RestoreOriginalState(char, hum)
	StabilizeAndResetCharacterState(char, hum)
end

local function UpdateTargetedFling(char, hrp, hum, dt)
	if not State.FlingAction.Active then
		return false
	end

	if not ProtectSelfFromPhysicsReset(char, hum, State.FlingAction.AnchorCFrame) then
		Fn.StopTargetedFling()
		return false
	end

	local elapsed = tick() - State.FlingAction.StartedAt
	if elapsed > 0.42 or FlingRuntime.Attempts >= FlingRuntime.MaxAttempts then
		Fn.StopTargetedFling()
		return false
	end

	local targetPlayer = nil
	if State.FlingAction.Mode == "SheriffHero" then
		targetPlayer = FindSheriffOrHeroTarget()
	elseif State.FlingAction.Mode == "Murderer" then
		targetPlayer = FindMurdererFlingTarget()
	end

	local targetChar = targetPlayer and targetPlayer.Character
	local targetPart = GetFlingRootPart(targetChar)
	local targetHum = targetChar and targetChar:FindFirstChildOfClass("Humanoid")

	if not targetPlayer or not targetPart or not targetPart.Parent or (targetHum and targetHum.Health <= 0) then
		Fn.StopTargetedFling()
		return false
	end

	if IsTargetFlungIntoVoid(targetPart, State.FlingAction.TargetStartY) then
		Fn.StopTargetedFling()
		return false
	end

	if FlingRuntime.LastTargetPos and (targetPart.Position - FlingRuntime.LastTargetPos).Magnitude < 0.02 then
		FlingRuntime.StuckTicks = FlingRuntime.StuckTicks + 1
	else
		FlingRuntime.StuckTicks = 0
	end
	FlingRuntime.LastTargetPos = targetPart.Position

	if FlingRuntime.StuckTicks >= 12 then
		Fn.StopTargetedFling()
		return false
	end

	PrepareCharacterForDownwardFling(char, hrp, hum, targetChar, targetPart)
	ApplyDownwardPushAgainstTarget(char, hrp, targetChar, targetPart, dt)
	return ProtectSelfFromPhysicsReset(char, hum, State.FlingAction.AnchorCFrame)
end

local function UpdateFlingMurderer(char, hrp, hum, dt)
	local safeAnchor = hrp and hrp.CFrame or nil
	if not ProtectSelfFromPhysicsReset(char, hum, safeAnchor) then
		RestoreFlingCollision(char)
		ZeroRootAndStabilize(char, hrp, hum)
		return false
	end

	local targetPlayer = FindMurdererFlingTarget()
	local targetChar = targetPlayer and targetPlayer.Character
	local targetPart = GetFlingRootPart(targetChar)
	if not targetPlayer or not targetPart or not targetPart.Parent then
		RestoreFlingCollision(char)
		ZeroRootAndStabilize(char, hrp, hum)
		return false
	end

	if IsTargetFlungIntoVoid(targetPart, nil) then
		RestoreFlingCollision(char)
		ZeroRootAndStabilize(char, hrp, hum)
		return false
	end

	PrepareCharacterForDownwardFling(char, hrp, hum, targetChar, targetPart)
	ApplyDownwardPushAgainstTarget(char, hrp, targetChar, targetPart, dt)
	return ProtectSelfFromPhysicsReset(char, hum, safeAnchor)
end

local function GetGunOriginFromScanner(gunTool, hrp)
	if gunTool then
		local serverScript = gunTool:FindFirstChild("GunServer")
		local attach = (serverScript and serverScript:FindFirstChild("GunRaycastAttachment1", true))
			or gunTool:FindFirstChild("GunRaycastAttachment1", true)
		if attach and attach:IsA("Attachment") then
			return attach.WorldCFrame
		end
		local handle = gunTool:FindFirstChild("Handle")
		if handle and handle:IsA("BasePart") then
			return handle.CFrame
		end
	end
	if hrp and hrp:IsA("BasePart") then
		return hrp.CFrame
	end
	return CFrame.identity
end

Fn.UpdateAimbotState = function(allowEquip)
	if not State.Alive or not State.Aimbot.Enabled then
		DestroyAimbotCrosshair()
		return nil, false
	end

	local gunLocation, gunTool = GetGunState()
	if gunLocation == "None" or not gunTool or not gunTool.Parent then
		DestroyAimbotCrosshair()
		return nil, false
	end

	local char = Player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not char.Parent or not hum or not hum.Parent or hum.Health <= 0 then
		DestroyAimbotCrosshair()
		return nil, false
	end

	if gunLocation == "Backpack" then
		if allowEquip ~= false then
			State.LastEquipTick = tick()
			pcall(function()
				hum:EquipTool(gunTool)
			end)
			if gunTool.Parent ~= char then
				pcall(function()
					gunTool.Parent = char
				end)
			end
		end
		if gunTool.Parent == char then
			gunLocation = "Equipped"
		end
	end

	if gunLocation == "Equipped" and gunTool.Parent == char then
		EnsureAimbotCrosshair()
		local camera = Workspace.CurrentCamera
		local _, targetPart, aimPos = GetMurdererAimTarget()
		if camera and targetPart and targetPart.Parent and aimPos then
			pcall(function()
				if camera.CameraType == Enum.CameraType.Scriptable then
					camera.CameraType = Enum.CameraType.Custom
				end
				camera.CameraSubject = hum
				camera.CFrame = CFrame.lookAt(camera.CFrame.Position, aimPos)
			end)
		end
		return gunTool, true
	end

	DestroyAimbotCrosshair()
	return gunTool, false
end

local function GetSelectedTrollHead()
	local target = State.Troll.TargetPlayer
	if not target then
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= Player and GetPlayerRole(p) == "Murderer" and p.Character then
				target = p
				break
			end
		end
		if not target then
			local knifeTarget = FindPlayerWithKnife()
			target = knifeTarget
		end
	end

	if target and target ~= Player and target.Parent and target.Character then
		local head = target.Character:FindFirstChild("Head")
		if head and head:IsA("BasePart") then
			return head
		end
	end
	return nil
end

local function ApplyStaticModelState(char, hum)
	if not char or not hum then return end
	CaptureInitialCharacterState(char, hum)

	if not State.StaticModelActive then
		State.StaticModelActive = true
		table.clear(State.SavedPartCollisions)
		for _, part in ipairs(char:GetDescendants()) do
			if part:IsA("BasePart") then
				State.SavedPartCollisions[part] = part.CanCollide
				pcall(function()
					part.CanCollide = false
				end)
			end
		end

		local animateScript = char:FindFirstChild("Animate")
		if animateScript and animateScript:IsA("LocalScript") then
			State.SavedAnimateDisabled = animateScript.Disabled
			pcall(function()
				animateScript.Disabled = true
			end)
		end
	end

	pcall(function()
		hum.PlatformStand = true
		hum.AutoRotate = false
	end)

	local animator = hum:FindFirstChildOfClass("Animator")
	if animator then
		for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
			pcall(function()
				track:Stop(0)
			end)
		end
	end
end

Fn.RestoreStaticModelState = function()
	if not State.StaticModelActive then return end
	State.StaticModelActive = false
	State.SmilePhase = 0
	State.EvilPhase = 0

	local char = Player.Character
	if char then
		for part, wasCollidable in pairs(State.SavedPartCollisions) do
			if part and part.Parent then
				pcall(function()
					part.CanCollide = wasCollidable
				end)
			end
		end

		local animateScript = char:FindFirstChild("Animate")
		if animateScript and animateScript:IsA("LocalScript") then
			pcall(function()
				animateScript.Disabled = (State.SavedAnimateDisabled == true) and true or false
			end)
		end

		local hum = char:FindFirstChildOfClass("Humanoid")
		RestoreOriginalState(char, hum)
		StabilizeAndResetCharacterState(char, hum)
	end

	table.clear(State.SavedPartCollisions)
	State.SavedAnimateDisabled = nil
end

local function GetCycleAngularSpeed(speedValue)
	local baseRate = 6.0
	if speedValue <= State.BaseSpeed then
		local ratio = math.clamp(speedValue / State.BaseSpeed, 0.05, 1)
		return baseRate * ratio
	else
		local bonus = (speedValue - State.BaseSpeed) / (State.MaxSpeed - State.BaseSpeed)
		return baseRate * (1 + (bonus * 3.0))
	end
end

local function UpdateTrollModes(dt, advancePhase)
	local anyEnabled = State.Troll.SmileEnabled or State.Troll.EvilSmileEnabled
	if not anyEnabled or not Player.Character then
		if State.StaticModelActive then
			Fn.RestoreStaticModelState()
		end
		return
	end

	local myHRP = Player.Character:FindFirstChild("HumanoidRootPart")
	local myHum = Player.Character:FindFirstChildOfClass("Humanoid")
	local targetHead = GetSelectedTrollHead()
	if not myHRP or not myHum or not targetHead then
		if State.StaticModelActive then
			Fn.RestoreStaticModelState()
		end
		return
	end

	ApplyStaticModelState(Player.Character, myHum)

	local stepDt = math.clamp(dt or (1 / 60), 0, 0.1)
	local activeCFrame = nil

	if State.Troll.EvilSmileEnabled then
		if advancePhase ~= false then
			local evilAngularSpeed = GetCycleAngularSpeed(State.Troll.EvilSpeed)
			State.EvilPhase = (State.EvilPhase + stepDt * evilAngularSpeed) % (math.pi * 2)
		end

		local pullBackOffset = ((1 - math.cos(State.EvilPhase)) * 0.5) * 1.0
		local flatLook = Vector3.new(targetHead.CFrame.LookVector.X, 0, targetHead.CFrame.LookVector.Z)
		if flatLook.Magnitude < 0.001 then
			flatLook = Vector3.new(0, 0, -1)
		else
			flatLook = flatLook.Unit
		end

		local backDirection = -flatLook
		local horizPos = Vector3.new(targetHead.Position.X, 0, targetHead.Position.Z) + (backDirection * (0.55 + pullBackOffset))
		local headLevelPos = Vector3.new(horizPos.X, targetHead.Position.Y + 0.15, horizPos.Z)
		local lookTargetPos = Vector3.new(targetHead.Position.X, headLevelPos.Y, targetHead.Position.Z)
		activeCFrame = CFrame.lookAt(headLevelPos, lookTargetPos)
	elseif State.Troll.SmileEnabled then
		if advancePhase ~= false then
			local smileAngularSpeed = GetCycleAngularSpeed(State.Troll.Speed)
			State.SmilePhase = (State.SmilePhase + stepDt * smileAngularSpeed) % (math.pi * 2)
		end

		local pullOutOffset = ((1 - math.cos(State.SmilePhase)) * 0.5) * 1.0
		local flatLook = Vector3.new(targetHead.CFrame.LookVector.X, 0, targetHead.CFrame.LookVector.Z)
		if flatLook.Magnitude < 0.001 then
			flatLook = Vector3.new(0, 0, -1)
		else
			flatLook = flatLook.Unit
		end

		local horizPos = Vector3.new(targetHead.Position.X, 0, targetHead.Position.Z) + (flatLook * (0.55 + pullOutOffset))
		local headLevelPos = Vector3.new(horizPos.X, targetHead.Position.Y + 0.15, horizPos.Z)
		local lookTargetPos = Vector3.new(targetHead.Position.X, headLevelPos.Y, targetHead.Position.Z)
		activeCFrame = CFrame.lookAt(headLevelPos, lookTargetPos)
	end

	if activeCFrame then
		pcall(function()
			myHRP.AssemblyLinearVelocity = Vector3.zero
			myHRP.AssemblyAngularVelocity = Vector3.zero
			myHRP.CFrame = activeCFrame
		end)
	end
end

local function ZeroCharacterMomentum(char, hrp, includeAllParts)
	if hrp and hrp:IsA("BasePart") then
		pcall(function()
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.AssemblyAngularVelocity = Vector3.zero
		end)
	end
	if includeAllParts and char then
		for _, part in ipairs(char:GetChildren()) do
			if part:IsA("BasePart") then
				pcall(function()
					part.AssemblyLinearVelocity = Vector3.zero
					part.AssemblyAngularVelocity = Vector3.zero
				end)
			end
		end
	end
end

Fn.StopCoinFarmFlight = function()
	CurrentTargetCoinVisual = nil
	State.FlingPhase = 0
	State.KillAllAnchorCFrame = nil
	State.LastKnifeAttackTick = 0
	State.CoinFarmActive = false
	local char = Player.Character
	RestoreFlingCollision(char)
	SetCharacterFlightNoClip(char, false)
	if char then
		local hum = char:FindFirstChildOfClass("Humanoid")
		ZeroCharacterMomentum(char, char:FindFirstChild("HumanoidRootPart"), false)
		RestoreOriginalState(char, hum)
		StabilizeAndResetCharacterState(char, hum)
	else
		pcall(function()
			Workspace.Gravity = State.DefaultGravity
		end)
	end
end

Fn.StopManualKillAll = function()
	State.MurdererCombat.KillAllTriggered = false
	State.ManualKillAllActive = false
	State.ManualKillAllAnchorCFrame = nil
	State.LastKnifeAttackTick = 0
	if not State.Farming.AutoFarmCoin and Fn.StopCoinFarmFlight then
		Fn.StopCoinFarmFlight()
	elseif Player.Character then
		local hum = Player.Character:FindFirstChildOfClass("Humanoid")
		RestoreFlingCollision(Player.Character)
		RestoreOriginalState(Player.Character, hum)
		StabilizeAndResetCharacterState(Player.Character, hum)
	end
end

local function FindFullBagIcon()
	local mainGui = PlayerGui:FindFirstChild("MainGUI")
	if not mainGui then return nil end

	local gameFrame = mainGui:FindFirstChild("Game")
	local coinBags = gameFrame and gameFrame:FindFirstChild("CoinBags")
	if not coinBags then
		coinBags = mainGui:FindFirstChild("CoinBags", true)
	end
	if not coinBags then return nil end

	local coinFolder = coinBags:FindFirstChild("Coin")
	if coinFolder then
		local icon = coinFolder:FindFirstChild("FullBagIcon", true)
		if icon then return icon end
	end

	return coinBags:FindFirstChild("FullBagIcon", true)
end

local function IsGuiObjectTrulyVisible(obj)
	if not obj or not obj.Parent then return false end
	if obj:IsA("GuiObject") and not obj.Visible then
		return false
	end

	local current = obj.Parent
	while current and current ~= PlayerGui do
		if current:IsA("ScreenGui") and not current.Enabled then
			return false
		end
		if current:IsA("GuiObject") and not current.Visible then
			return false
		end
		current = current.Parent
	end

	return true
end

local function IsCoinBagFull()
	local fullBagIcon = FindFullBagIcon()
	if not fullBagIcon then
		return false
	end
	return IsGuiObjectTrulyVisible(fullBagIcon)
end

local function IsKnifeUsable(knifeTool)
	if not knifeTool or not knifeTool:IsA("Tool") or not knifeTool.Parent then
		return false
	end
	if knifeTool:GetAttribute("Disabled") == true then
		return false
	end
	return true
end

local function GetKnifeCooldown(knifeTool)
	local defaultCooldown = 0.25

	if knifeTool then
		for _, attrName in ipairs({ "Cooldown", "AttackCooldown", "KnifeCooldown", "StabCooldown", "SwingCooldown" }) do
			local attrVal = knifeTool:GetAttribute(attrName)
			if type(attrVal) == "number" and attrVal > 0 and attrVal <= 5 then
				defaultCooldown = attrVal
				break
			end
		end

		if defaultCooldown == 0.25 then
			for _, obj in ipairs(knifeTool:GetDescendants()) do
				if (obj:IsA("NumberValue") or obj:IsA("IntValue")) then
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

local function FindUsableKnifeTool()
	local backpack = Player:FindFirstChildOfClass("Backpack")
	if backpack then
		for _, item in ipairs(backpack:GetChildren()) do
			if item:IsA("Tool") and (item.Name == "Knife" or item:GetAttribute("IsKnife") == true) and IsKnifeUsable(item) then
				return item, false
			end
		end
	end

	if Player.Character then
		for _, item in ipairs(Player.Character:GetChildren()) do
			if item:IsA("Tool") and (item.Name == "Knife" or item:GetAttribute("IsKnife") == true) and IsKnifeUsable(item) then
				return item, true
			end
		end
	end

	return nil, false
end

local function TriggerKnifeStab(knifeTool, targetPart)
	if not knifeTool or not targetPart or not IsKnifeUsable(knifeTool) then return end

	pcall(function()
		knifeTool:Activate()
	end)

	local eventsFolder = knifeTool:FindFirstChild("Events")
	local stabEvent = eventsFolder and eventsFolder:FindFirstChild("KnifeStabbed")
		or knifeTool:FindFirstChild("KnifeStabbed", true)
	if stabEvent and stabEvent:IsA("RemoteEvent") then
		pcall(function()
			stabEvent:FireServer()
		end)
	end

	local handleTouchedEvent = eventsFolder and eventsFolder:FindFirstChild("HandleTouched")
		or knifeTool:FindFirstChild("HandleTouched", true)
	if handleTouchedEvent and handleTouchedEvent:IsA("RemoteEvent") then
		pcall(function()
			handleTouchedEvent:FireServer(targetPart)
		end)
	end

	local handle = knifeTool:FindFirstChild("Handle")
	if handle and handle:IsA("BasePart") and typeof(firetouchinterest) == "function" then
		pcall(function()
			firetouchinterest(handle, targetPart, 0)
			firetouchinterest(handle, targetPart, 1)
		end)
	end
end

local function CollectAliveTargets()
	local aliveTargets = {}

	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= Player and p.Parent and p.Character then
			local entry = UI.RoundRolesCache[p.Name]
			local isDeadInRound = entry and entry.Dead == true
			local invalidRoleInActiveRound = next(UI.RoundRolesCache) ~= nil and (not entry or not entry.Role or entry.Role == "")

			if not isDeadInRound and not invalidRoleInActiveRound then
				local hum = p.Character:FindFirstChildOfClass("Humanoid")
				local hrp = p.Character:FindFirstChild("HumanoidRootPart")
				local part = hrp
					or p.Character:FindFirstChild("UpperTorso")
					or p.Character:FindFirstChild("Torso")
					or p.Character:FindFirstChild("Head")

				if hum and hum.Health > 0 and part and part:IsA("BasePart") then
					table.insert(aliveTargets, {
						Player = p,
						Humanoid = hum,
						HRP = hrp,
						Part = part
					})
				end
			end
		end
	end

	return aliveTargets
end

local function IsTargetStillAlive(entry)
	if not entry or not entry.Player or not entry.Player.Parent or not entry.Player.Character then
		return false
	end
	local roleEntry = UI.RoundRolesCache[entry.Player.Name]
	if roleEntry and roleEntry.Dead == true then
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

local function ExecuteKnifeKillAllLoop(char, hrp, hum, anchorCFrame)
	if not char or not hrp or not hrp.Parent or not hum or not anchorCFrame then
		return false, false
	end

	local knifeTool, equipped = FindUsableKnifeTool()
	if not knifeTool then
		return false, false
	end

	local targets = CollectAliveTargets()
	if #targets == 0 then
		pcall(function()
			hrp.CFrame = anchorCFrame
		end)
		ZeroCharacterMomentum(char, hrp, false)
		return false, true
	end

	SetCharacterFlightNoClip(char, false)
	pcall(function()
		hum.AutoRotate = false
		hum.PlatformStand = false
		hum.Sit = false
	end)

	if not equipped then
		if tick() - State.LastKnifeEquipTick >= 0.08 then
			State.LastKnifeEquipTick = tick()
			pcall(function()
				hum:EquipTool(knifeTool)
			end)
		end
		return true, false
	end

	local knifeCooldown = GetKnifeCooldown(knifeTool)
	if tick() - State.LastKnifeAttackTick < knifeCooldown then
		return true, false
	end

	local strikePoint = anchorCFrame.Position + (anchorCFrame.LookVector * 1.8)
	pcall(function()
		hrp.CFrame = CFrame.lookAt(anchorCFrame.Position, strikePoint)
	end)
	ZeroCharacterMomentum(char, hrp, false)

	local handle = knifeTool and knifeTool:FindFirstChild("Handle")
	if handle and handle:IsA("BasePart") and not handle.Anchored then
		pcall(function()
			handle.CFrame = CFrame.lookAt(strikePoint, strikePoint + anchorCFrame.LookVector)
		end)
	end

	local didAttackThisCycle = false

	for _, entry in ipairs(targets) do
		if IsTargetStillAlive(entry) and IsKnifeUsable(knifeTool) then
			local targetPart = entry.Part
			local targetRoot = entry.HRP or targetPart

			pcall(function()
				if targetRoot and targetRoot:IsA("BasePart") and not targetRoot.Anchored then
					targetRoot.CFrame = CFrame.new(strikePoint)
					targetRoot.AssemblyLinearVelocity = Vector3.zero
					targetRoot.AssemblyAngularVelocity = Vector3.zero
				end
			end)

			TriggerKnifeStab(knifeTool, targetPart)
			didAttackThisCycle = true
		end
	end

	if didAttackThisCycle then
		State.LastKnifeAttackTick = tick()
	end

	if #CollectAliveTargets() == 0 then
		pcall(function()
			hrp.CFrame = anchorCFrame
		end)
		ZeroCharacterMomentum(char, hrp, false)
		return false, true
	end

	return true, false
end

local function TryManualKillAll(char, hrp, hum)
	if not State.MurdererCombat.KillAllButtonEnabled or not State.MurdererCombat.KillAllTriggered then
		if State.ManualKillAllActive then
			Fn.StopManualKillAll()
		end
		return false
	end

	local knifeTool = FindUsableKnifeTool()
	if not knifeTool then
		Fn.StopManualKillAll()
		return false
	end

	if not State.ManualKillAllAnchorCFrame then
		State.ManualKillAllAnchorCFrame = hrp.CFrame
	end

	State.ManualKillAllActive = true
	local keepGoing, finishedAll = ExecuteKnifeKillAllLoop(char, hrp, hum, State.ManualKillAllAnchorCFrame)
	if finishedAll or not keepGoing then
		Fn.StopManualKillAll()
		return false
	end

	return true
end

local function TryKillAllWhenFullBag(char, hrp, hum)
	if not State.Farming.KillAllWhenFullBag then
		State.KillAllAnchorCFrame = nil
		return false
	end

	local knifeTool = FindUsableKnifeTool()
	if not knifeTool then
		State.KillAllAnchorCFrame = nil
		State.LastKnifeAttackTick = 0
		return false
	end

	if not State.KillAllAnchorCFrame then
		State.KillAllAnchorCFrame = hrp.CFrame
	end

	local keepGoing, finishedAll = ExecuteKnifeKillAllLoop(char, hrp, hum, State.KillAllAnchorCFrame)
	if finishedAll or not keepGoing then
		State.KillAllAnchorCFrame = nil
		return false
	end

	return true
end

local function FireGunAtHitbox(gunTool, hrp, targetPlayer, targetPart, explicitPos)
	if not gunTool or not gunTool.Parent or not hrp or not hrp.Parent then
		return
	end

	local finalPart, exactPos = GetCurrentExactCoordinates(targetPlayer, nil, targetPart and targetPart.Parent, targetPart)
	if not finalPart or not finalPart.Parent then
		return
	end

	local currentPos = exactPos or finalPart.CFrame.Position or explicitPos
	if not currentPos then
		return
	end

	local originCFrame = GetGunOriginFromScanner(gunTool, hrp)
	if (currentPos - originCFrame.Position).Magnitude < 1e-4 then
		return
	end

	local targetHitCFrame = CFrame.new(currentPos)

	local shootEvent = gunTool:FindFirstChild("Shoot")
	if not (shootEvent and shootEvent:IsA("RemoteEvent")) then
		shootEvent = gunTool:FindFirstChild("Shoot", true)
	end

	if shootEvent and shootEvent:IsA("RemoteEvent") then
		pcall(function()
			shootEvent:FireServer(originCFrame, targetHitCFrame)
		end)
	end
end

local function TryAutoShootMurdererWhenFullBag(char, hrp, hum)
	if not State.Farming.ShootMurdererWhenFullBag then
		return false
	end

	local _, _, foundGun = FindGunTool()
	if not foundGun then
		return false
	end

	local _, targetPart, aimPos = GetMurdererAimTarget()
	if not targetPart or not targetPart.Parent or not aimPos then
		return false
	end

	if tick() - State.LastShootTick < 0.35 then
		return true
	end

	if not Fn.ShootAtMurderer then
		return false
	end

	Fn.ShootAtMurderer()
	return true
end

local function ExtractCoinPart(coinNode)
	if not coinNode or typeof(coinNode) ~= "Instance" or not coinNode.Parent or not coinNode:IsDescendantOf(Workspace) then
		return nil
	end

	local visual = coinNode:FindFirstChild("CoinVisual")
	if visual and visual:IsA("BasePart") and visual.Transparency < 0.98 then
		return visual
	end

	if coinNode:IsA("BasePart") and coinNode.Transparency < 0.98 then
		return coinNode
	end

	return nil
end

local function IsValidCoinVisual(part)
	if not part or typeof(part) ~= "Instance" or not part:IsA("BasePart") then
		return false
	end
	if not part.Parent or not part:IsDescendantOf(Workspace) then
		return false
	end
	if part.Transparency >= 0.98 then
		return false
	end
	return true
end

local function CollectCoinVisuals()
	local list = {}
	local seen = {}

	local function AddContainerCoins(coinContainer)
		if not coinContainer then return end
		for _, child in ipairs(coinContainer:GetChildren()) do
			local coinPart = ExtractCoinPart(child)
			if coinPart and not seen[coinPart] then
				seen[coinPart] = true
				table.insert(list, coinPart)
			end
		end
	end

	AddContainerCoins(Workspace:FindFirstChild("CoinContainer"))

	for _, mapObj in ipairs(Workspace:GetChildren()) do
		local container = mapObj:FindFirstChild("CoinContainer")
		if container then
			AddContainerCoins(container)
		end
	end

	if #list == 0 then
		for _, obj in ipairs(Workspace:GetDescendants()) do
			if obj.Name == "CoinContainer" then
				AddContainerCoins(obj)
			end
		end
	end

	return list
end

local function GetNearestCoinVisual(fromPos)
	local coins = CollectCoinVisuals()
	local nearest = nil
	local bestDist = math.huge

	for _, coin in ipairs(coins) do
		if IsValidCoinVisual(coin) then
			local dist = (coin.Position - fromPos).Magnitude
			if dist < bestDist then
				bestDist = dist
				nearest = coin
			end
		end
	end

	return nearest
end

local function TouchCoinPart(char, hrp, coinPart)
	if not IsValidCoinVisual(coinPart) or not char then
		return
	end
	if typeof(firetouchinterest) == "function" then
		pcall(function()
			local targets = {coinPart}
			local parentObj = coinPart.Parent
			if parentObj and parentObj:IsA("BasePart") and parentObj ~= coinPart then
				table.insert(targets, parentObj)
			end

			for _, target in ipairs(targets) do
				if target and target.Parent then
					if hrp and hrp:IsA("BasePart") then
						firetouchinterest(hrp, target, 0)
						firetouchinterest(hrp, target, 1)
					end
					for _, part in ipairs(char:GetDescendants()) do
						if part:IsA("BasePart") and part.Parent then
							firetouchinterest(part, target, 0)
							firetouchinterest(part, target, 1)
						end
					end
				end
			end
		end)
	end
end

local function UpdateCoinAutoFarm(dt)
	local char = Player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")

	if not State.Farming.AutoFarmCoin
		or not State.Alive
		or not char
		or not hrp
		or not hum
		or hum.Health <= 0 then
		CurrentTargetCoinVisual = nil
		if State.CoinFarmActive then
			SetCharacterFlightNoClip(char, false)
		end
		return
	end

	if State.Troll.SmileEnabled or State.Troll.EvilSmileEnabled or State.FlingAction.Active or State.ManualKillAllActive then
		CurrentTargetCoinVisual = nil
		SetCharacterFlightNoClip(char, false)
		return
	end

	local bagFull = IsCoinBagFull()
	if bagFull and (State.Farming.KillAllWhenFullBag or State.Farming.ShootMurdererWhenFullBag or State.Farming.FlingMurdererWhenFullBag) then
		CurrentTargetCoinVisual = nil
		SetCharacterFlightNoClip(char, false)

		if TryKillAllWhenFullBag(char, hrp, hum) then
			return
		end

		local didShoot = TryAutoShootMurdererWhenFullBag(char, hrp, hum)
		if State.Farming.FlingMurdererWhenFullBag then
			if not didShoot then
				UpdateFlingMurderer(char, hrp, hum, dt)
			end
		end
		return
	end

	local currentPos = hrp.Position

	if not IsValidCoinVisual(CurrentTargetCoinVisual) then
		CurrentTargetCoinVisual = GetNearestCoinVisual(currentPos)
	end

	if not IsValidCoinVisual(CurrentTargetCoinVisual) then
		CurrentTargetCoinVisual = nil
		SetCharacterFlightNoClip(char, false)
		return
	end

	SetCharacterFlightNoClip(char, true)

	local stepDt = math.clamp(dt or (1 / 60), 0.004, 0.05)
	local speed = GetFarmSpeed()
	local maxStep = speed * stepDt
	local yOffset = State.Farming.UndergroundMode and -2.6 or 1.2
	local goalPos = CurrentTargetCoinVisual.Position + Vector3.new(0, yOffset, 0)
	local delta = goalPos - currentPos
	local dist = delta.Magnitude
	local nextPos

	if dist <= math.max(maxStep, 1.2) then
		nextPos = goalPos
	else
		nextPos = currentPos + (delta.Unit * maxStep)
	end

	local flatLook = GetHorizontalLookVector(hrp, hum)
	pcall(function()
		hum.PlatformStand = false
		hum.Sit = false
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.AssemblyAngularVelocity = Vector3.zero
		hrp.CFrame = CFrame.lookAt(nextPos, nextPos + flatLook, Vector3.yAxis)
	end)

	if IsValidCoinVisual(CurrentTargetCoinVisual) and (CurrentTargetCoinVisual.Position - nextPos).Magnitude <= 7.5 then
		TouchCoinPart(char, hrp, CurrentTargetCoinVisual)
	end

	if not IsValidCoinVisual(CurrentTargetCoinVisual) then
		CurrentTargetCoinVisual = GetNearestCoinVisual(hrp.Position)
	end
end

do
	local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes")
	local gameplayFolder = remotesFolder and remotesFolder:FindFirstChild("Gameplay")

	local function IngestRolesTable(data, replaceAll)
		if type(data) ~= "table" then return end

		if replaceAll then
			table.clear(UI.RoundRolesCache)
			table.clear(UI.HeroPlayers)
		end

		for playerName, info in pairs(data) do
			if type(info) == "table" and info.Role then
				local roleStr = tostring(info.Role)
				local isDead = info.Dead == true
				UI.RoundRolesCache[playerName] = {
					Role = roleStr,
					Dead = isDead
				}

				local p = Players:FindFirstChild(playerName)
				if p then
					if isDead or (roleStr ~= "Innocent" and roleStr ~= "Hero") then
						UI.HeroPlayers[p] = nil
					elseif roleStr == "Hero" then
						UI.HeroPlayers[p] = true
					end
				end
			end
		end

		for playerName in pairs(UI.RoundRolesCache) do
			local p = Players:FindFirstChild(playerName)
			if not p then
				UI.RoundRolesCache[playerName] = nil
			end
		end

		SyncHeroStates()

		if Fn.UpdateESP then
			Fn.UpdateESP()
		end
	end

	if gameplayFolder then
		local loadingMapEvent = gameplayFolder:FindFirstChild("LoadingMap")
		if loadingMapEvent and loadingMapEvent:IsA("RemoteEvent") then
			Connect(loadingMapEvent.OnClientEvent, function()
				ResetForNewMap()
			end)
		end

		local fadeEvent = gameplayFolder:FindFirstChild("Fade")
		if fadeEvent and fadeEvent:IsA("RemoteEvent") then
			Connect(fadeEvent.OnClientEvent, function(data)
				IngestRolesTable(data, true)
			end)
		end

		local playerDataChangedEvent = gameplayFolder:FindFirstChild("PlayerDataChanged")
		if playerDataChangedEvent and playerDataChangedEvent:IsA("RemoteEvent") then
			Connect(playerDataChangedEvent.OnClientEvent, function(data)
				IngestRolesTable(data, false)
			end)
		end

		local roundStartEvent = gameplayFolder:FindFirstChild("RoundStart")
		if roundStartEvent and roundStartEvent:IsA("RemoteEvent") then
			Connect(roundStartEvent.OnClientEvent, function(_, data)
				IngestRolesTable(data, true)
			end)
		end

		local roundEndEvent = gameplayFolder:FindFirstChild("RoundEnd")
		if roundEndEvent and roundEndEvent:IsA("RemoteEvent") then
			Connect(roundEndEvent.OnClientEvent, function()
				CurrentTargetCoinVisual = nil
				SetCharacterFlightNoClip(Player.Character, false)
				StabilizeAndResetCharacterState(Player.Character, Player.Character and Player.Character:FindFirstChildOfClass("Humanoid"))
			end)
		end
	end
end

SpawnTracked(function()
	while State.Alive do
		task.wait(0.6)
		if not State.Alive then break end
		local gunDrop = FindGunDrop()
		if gunDrop and not UI.TrackedDrops[gunDrop] then
			UI.TrackedDrops[gunDrop] = true
			Connect(gunDrop.Touched, function(hit)
				if not State.Alive then return end
				local char = hit and hit.Parent
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				if hum and hum.Health > 0 then
					local p = Players:GetPlayerFromCharacter(char)
					local roleEntry = p and UI.RoundRolesCache[p.Name]
					if p and roleEntry and roleEntry.Role == "Innocent" and not roleEntry.Dead then
						if IsSheriffDead() or not HasAnyAliveHero() then
							UI.HeroPlayers[p] = true
							if Fn.UpdateESP then Fn.UpdateESP() end
						end
					end
				end
			end)
		elseif not gunDrop then
			table.clear(UI.TrackedDrops)
		end
		SyncHeroStates()
	end
end)

SpawnTracked(function()
	while State.Alive do
		local gunDrop = FindGunDrop()
		if not gunDrop then
			task.wait(0.25)
		else
			if State.AutoGrab.Enabled and gunDrop.Parent and Player.Character then
				local char = Player.Character
				local hrp = char:FindFirstChild("HumanoidRootPart")
				local hum = char:FindFirstChildOfClass("Humanoid")
				local myRole = GetPlayerRole(Player)
				if hrp and hum and hum.Health > 0 and myRole == "Innocent" and not HasGun(Player) then
					local originalCFrame = hrp.CFrame

					pcall(function()
						hrp.CFrame = gunDrop.CFrame
					end)
					ZeroCharacterMomentum(char, hrp, false)

					if typeof(firetouchinterest) == "function" then
						pcall(function()
							firetouchinterest(hrp, gunDrop, 0)
							firetouchinterest(hrp, gunDrop, 1)
						end)
					end

					RunService.Heartbeat:Wait()

					if State.Alive and hrp and hrp.Parent and hum and hum.Health > 0 and originalCFrame then
						pcall(function()
							hrp.CFrame = originalCFrame
						end)
						ZeroCharacterMomentum(char, hrp, false)
					end

					while State.Alive and gunDrop and gunDrop.Parent and not HasGun(Player) do
						task.wait(0.05)
					end
				end
			end
			task.wait(0.05)
		end
	end
end)

Fn.ShootAtMurderer = function()
	if not State.Alive then
		return
	end

	local char = Player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not char.Parent or not hrp or not hrp.Parent or not hum or hum.Health <= 0 then
		return
	end

	local targetPlayer, targetHum, targetChar = FindMurdererHumanoid()
	local targetPart = targetChar and GetMurdererRootPart(targetHum, targetChar)
	if not targetPlayer or not targetPart then
		return
	end

	local gunTool, equipped = InstantEquipGun(char, hum)
	if not gunTool or not equipped or gunTool.Parent ~= char then
		return
	end

	local freshPart, exactPos = GetCurrentExactCoordinates(targetPlayer, targetHum, targetChar, targetPart)
	if not freshPart or not freshPart.Parent or not exactPos then
		return
	end

	State.LastShootTick = tick()
	FireGunAtHitbox(gunTool, hrp, targetPlayer, freshPart, exactPos)
end

Fn.UpdateESP = function()
	if not State.Alive then return end

	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= Player and p.Character and p.Character:FindFirstChild("HumanoidRootPart") then
			local roleType = GetPlayerRole(p)
			local isEnabledForRole =
				(roleType == "Murderer" and State.ESP.Murderer) or
				(roleType == "Hero" and State.ESP.Hero) or
				(roleType == "Sheriff" and State.ESP.Sheriff) or
				(roleType == "Innocent" and State.ESP.Innocent)

			if isEnabledForRole and roleType then
				local existing = UI.ActiveESPObjects[p]
				if not existing or existing.Role ~= roleType or not existing.Highlight or existing.Highlight.Parent ~= p.Character then
					RemoveESP(p)
					local highlight = Instance.new("Highlight")
					highlight.Adornee = p.Character
					highlight.Parent = p.Character
					highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
					highlight.OutlineColor = Color3.new(1, 1, 1)
					highlight.OutlineTransparency = 0
					highlight.FillTransparency = 0.55

					local billboard = Instance.new("BillboardGui")
					billboard.Size = UDim2.fromOffset(260, 30)
					billboard.StudsOffset = Vector3.new(0, 3, 0)
					billboard.AlwaysOnTop = true
					billboard.Adornee = p.Character:FindFirstChild("Head") or p.Character.HumanoidRootPart
					billboard.Parent = p.Character

					local label = Instance.new("TextLabel")
					label.Size = UDim2.new(1, 0, 1, 0)
					label.BackgroundTransparency = 1
					label.TextSize = 15
					label.Font = Enum.Font.GothamBold
					label.TextStrokeTransparency = 0.2
					label.Parent = billboard

					existing = {
						Highlight = highlight,
						Billboard = billboard,
						Label = label,
						Role = roleType
					}
					UI.ActiveESPObjects[p] = existing
				end

				if existing.Highlight then
					existing.Highlight.OutlineColor = Color3.new(1, 1, 1)
				end

				if roleType == "Murderer" then
					local espColor = State.Colors.Red
					if existing.Highlight then existing.Highlight.FillColor = espColor end
					if existing.Label then
						existing.Label.Text = IsHoldingKnife(p) and "[Murderer equips knife]" or "[Murderer]"
						existing.Label.TextColor3 = espColor
					end
				elseif roleType == "Sheriff" then
					local espColor = State.Colors.Blue
					if existing.Highlight then existing.Highlight.FillColor = espColor end
					if existing.Label then
						existing.Label.Text = "[Sheriff]"
						existing.Label.TextColor3 = espColor
					end
				elseif roleType == "Hero" then
					local espColor = State.Colors.Yellow
					if existing.Highlight then existing.Highlight.FillColor = espColor end
					if existing.Label then
						existing.Label.Text = "[Hero]"
						existing.Label.TextColor3 = espColor
					end
				elseif roleType == "Innocent" then
					local espColor = State.Colors.Green
					if existing.Highlight then existing.Highlight.FillColor = espColor end
					if existing.Label then
						existing.Label.Text = "[Innocent]"
						existing.Label.TextColor3 = espColor
					end
				end
			else
				RemoveESP(p)
			end
		else
			RemoveESP(p)
		end
	end
end

SpawnTracked(function()
	while State.Alive do
		task.wait(0.15)
		if not State.Alive then break end
		Fn.UpdateESP()
	end
end)

Connect(RunService.Stepped, function(_, dt)
	if not State.Alive then return end
	local char = Player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not hrp or not hum or hum.Health <= 0 then
		if State.FlingAction.Active and Fn.StopTargetedFling then
			Fn.StopTargetedFling()
		end
		return
	end

	if State.FlingAction.Active then
		UpdateTargetedFling(char, hrp, hum, dt)
	elseif State.Farming.AutoFarmCoin and State.Farming.FlingMurdererWhenFullBag and IsCoinBagFull() then
		if not State.Farming.KillAllWhenFullBag and not State.Farming.ShootMurdererWhenFullBag then
			UpdateFlingMurderer(char, hrp, hum, dt)
		end
	else
		PreventBodyTiltAndLedgeStuck(char, hrp, hum, dt)
	end
end)

Connect(RunService.Heartbeat, function(dt)
	if not State.Alive then return end

	UpdateSilentMurdererTracking()
	for trackedHum in pairs(MurdererHumanoidTracker) do
		if not trackedHum or not trackedHum.Parent or trackedHum.Health <= 0 then
			MurdererHumanoidTracker[trackedHum] = nil
		end
	end

	UpdateTrollModes(dt, true)

	local char = Player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")

	local isMyFlingActive = State.FlingAction.Active
		or (State.Farming.AutoFarmCoin and State.Farming.FlingMurdererWhenFullBag and IsCoinBagFull())

	if State.Protection.AntiFling and not isMyFlingActive then
		UpdateAntiFling(char, hrp, hum, dt)
	elseif next(AntiFlingConstraints) ~= nil then
		ClearAntiFlingConstraints()
	end

	if State.FlingAction.Active and char and hrp and hum and hum.Health > 0 then
		UpdateTargetedFling(char, hrp, hum, dt)
		return
	end

	local didManualKillAll = false
	if State.MurdererCombat.KillAllButtonEnabled and State.MurdererCombat.KillAllTriggered and char and hrp and hum and hum.Health > 0 then
		didManualKillAll = TryManualKillAll(char, hrp, hum)
	end

	if not didManualKillAll then
		UpdateCoinAutoFarm(dt)
	end
end)

local lastRainbowTick = 0

Connect(RunService.RenderStepped, function(dt)
	if not State.Alive then return end

	UpdateTrollModes(dt, false)

	local nowClock = os.clock()
	if (State.RainbowOutline or State.RainbowTheme) and (nowClock - lastRainbowTick >= 0.05) then
		lastRainbowTick = nowClock
		local rainbow = Color3.fromHSV((tick() * 0.25) % 1, 0.85, 1)
		if State.RainbowOutline and UI.MainStroke then
			UI.MainStroke.Color = rainbow
		end

		if State.RainbowTheme and UI.Main and UI.Body and UI.Header and UI.HeaderCover and UI.Sidebar then
			local darkRainbow = rainbow:Lerp(Color3.fromRGB(15, 15, 20), 0.45)
			local darkerRainbow = rainbow:Lerp(Color3.fromRGB(10, 10, 15), 0.65)

			UI.Main.BackgroundColor3 = darkRainbow
			UI.Body.BackgroundColor3 = darkRainbow
			UI.Header.BackgroundColor3 = rainbow
			UI.HeaderCover.BackgroundColor3 = rainbow
			UI.Sidebar.BackgroundColor3 = darkerRainbow
			if UI.Tabs.Farming then UI.Tabs.Farming.BackgroundColor3 = rainbow end
			if UI.Tabs.ESP then UI.Tabs.ESP.BackgroundColor3 = rainbow end
			if UI.Tabs.Sheriff then UI.Tabs.Sheriff.BackgroundColor3 = rainbow end
			if UI.Tabs.Murderer then UI.Tabs.Murderer.BackgroundColor3 = rainbow end
			if UI.Tabs.Troll then UI.Tabs.Troll.BackgroundColor3 = rainbow end
			if UI.Tabs.Fling then UI.Tabs.Fling.BackgroundColor3 = rainbow end
			if UI.Tabs.Protection then UI.Tabs.Protection.BackgroundColor3 = rainbow end
			if UI.FarmSpeedSliderFill then
				UI.FarmSpeedSliderFill.BackgroundColor3 = rainbow
			end
			if UI.TrollSliderFill then UI.TrollSliderFill.BackgroundColor3 = rainbow end
			if UI.EvilTrollSliderFill then UI.EvilTrollSliderFill.BackgroundColor3 = rainbow end
			if UI.SliderFill then UI.SliderFill.BackgroundColor3 = rainbow end
			if UI.MinimizeButton then UI.MinimizeButton.BackgroundColor3 = darkerRainbow end
			if UI.SettingsButton then UI.SettingsButton.BackgroundColor3 = darkerRainbow end
			if UI.CloseButton then UI.CloseButton.BackgroundColor3 = darkerRainbow end

			for _, rec in ipairs(UI.ActionButtonRecords) do
				if rec.Button then rec.Button.BackgroundColor3 = darkRainbow end
				if rec.Stroke then rec.Stroke.Color = rainbow end
			end

			for _, record in ipairs(UI.ToggleRecords) do
				if record.Row then record.Row.BackgroundColor3 = darkRainbow end
				if record.Button then
					if record.Enabled then
						record.Button.BackgroundColor3 = rainbow
					else
						record.Button.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
					end
				end
				if record.Stroke then
					record.Stroke.Color = Color3.fromRGB(0, 0, 0)
					record.Stroke.Transparency = 0
				end
			end

			for _, record in ipairs(UI.AccordionRecords) do
				if record.Container then record.Container.BackgroundColor3 = darkRainbow end
			end
		end
	end

	Fn.UpdateAimbotState(true)
end)

local function SetupPlayer(p)
	if not p then return end
	Connect(p.CharacterRemoving, function()
		if p == Player then
			ClearAntiFlingConstraints()
			CurrentTargetCoinVisual = nil
			SetCharacterFlightNoClip(p.Character, false)
			RestoreFlingCollision(p.Character)
			if Fn.StopTargetedFling then Fn.StopTargetedFling() end
			if Fn.StopManualKillAll then Fn.StopManualKillAll() end
			if Fn.StopCoinFarmFlight then Fn.StopCoinFarmFlight() end
		end
		MotionTracker[p] = nil
		RemoveESP(p)
		UI.HeroPlayers[p] = nil
	end)
	Connect(p.CharacterAdded, function(newChar)
		if p == Player then
			ClearAntiFlingConstraints()
			CurrentTargetCoinVisual = nil
			SetCharacterFlightNoClip(newChar, false)
			RestoreFlingCollision(newChar)
			if Fn.StopTargetedFling then Fn.StopTargetedFling() end
			if Fn.StopManualKillAll then Fn.StopManualKillAll() end
			if Fn.StopCoinFarmFlight then Fn.StopCoinFarmFlight() end
			DelayTracked(0.15, function()
				if State.Alive and newChar and newChar.Parent then
					local newHum = newChar:FindFirstChildOfClass("Humanoid")
					CaptureInitialCharacterState(newChar, newHum)
					RestoreOriginalState(newChar, newHum)
					StabilizeAndResetCharacterState(newChar, newHum)
				end
			end)
		end
		MotionTracker[p] = nil
		RemoveESP(p)
		UI.HeroPlayers[p] = nil
		DelayTracked(0.1, function()
			if State.Alive and Fn.UpdateESP then Fn.UpdateESP() end
		end)
	end)
end

for _, p in ipairs(Players:GetPlayers()) do SetupPlayer(p) end
Connect(Players.PlayerAdded, function(p) SetupPlayer(p) end)
Connect(Players.PlayerRemoving, function(p)
	MotionTracker[p] = nil
	RemoveESP(p)
	if p then
		UI.RoundRolesCache[p.Name] = nil
		UI.HeroPlayers[p] = nil
	end
end)
