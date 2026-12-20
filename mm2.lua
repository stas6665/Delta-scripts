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
local playerGui = player:WaitForChild("PlayerGui")

local CONFIG = {
	DefaultFarmSpeed = 16,
	MinFarmSpeed = 4,
	MaxFarmSpeed = 80,
	ClusterRadius = 17,
	TeleportDelay = 1.6,
	AlternateCooldown = false,
	SecondaryCooldown = 2.0,
	FountainScanDelay = 1.5, -- пауза на якоре перед поиском следующей монеты
	ReturnDelay = 0.08,
	StrictRoundCheck = true,
	CoinScanInterval = 1.0,
	ToggleKey = Enum.KeyCode.RightShift,
	FountainColor = Color3.fromRGB(152, 194, 219),
	FountainTransparency = 0.25,
	InstantTouchRadius = 0, -- без дожима каждые 0.05s во время ожидания
	FootContactInset = 0.08,
	ForefootOffset = 0.55, -- вынос вперёд к носкам стоп
	LockControlsDuringFarm = true,
	DefaultFlySpeed = 36,
	MinFlySpeed = 12,
	MaxFlySpeed = 120,
	NoClipScanRadius = 18,
	AntiKickEnabled = false,
	AntiKickPulseInterval = 45,
	AntiKickCameraJitterRad = 0.001,
	AntiKickUseVirtualUser = false,
	AntiKickUseVirtualInput = false,
	AntiKickDisableDefaultIdled = false,
}

local stateHolder = getgenv and getgenv() or _G
if stateHolder.__WinterFountainFarmCleanup then
	pcall(stateHolder.__WinterFountainFarmCleanup)
end

local connections: { RBXScriptConnection } = {}
local farmingEnabled = false
local farmThread: thread? = nil
local stopAdvancedAntiKick: (() -> ())? = nil
local fountainAnchorCFrame: CFrame? = nil
local cycleIndex = 0
local controlsLocked = false
local collectedCoinIds: { [string]: boolean } = {}
local bagFullByRemote = false
local savedHumanoidState: {
	walkSpeed: number,
	jumpPower: number,
	jumpHeight: number,
	useJumpPower: boolean,
} = {
	walkSpeed = 16,
	jumpPower = 50,
	jumpHeight = 7.2,
	useJumpPower = true,
}

-- Player tab state: NoClip (walls/ceiling) & Fly
local noClipWallsCeilingEnabled = false
local noClipModifiedParts: { [BasePart]: boolean } = {}
local flyEnabled = false
local flySpeed = CONFIG.DefaultFlySpeed
local flyBodyVelocity: BodyVelocity? = nil
local flyBodyGyro: BodyGyro? = nil

local function trackConn(conn: RBXScriptConnection)
	table.insert(connections, conn)
	return conn
end

-- ==================== Gentle Anti-AFK ====================
local function createAdvancedAntiKick(
	targetPlayer: Player,
	trackConnFn: (RBXScriptConnection) -> RBXScriptConnection,
	isAliveState: () -> boolean
)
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
			local angle = flip and CONFIG.AntiKickCameraJitterRad or -CONFIG.AntiKickCameraJitterRad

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
		if thread then
			pcall(task.cancel, thread)
		end
	end
end

-- ==================== NoClip (Walls & Ceiling) + Fly ====================
local function restoreNoClipParts()
	for part in pairs(noClipModifiedParts) do
		if part and part.Parent then
			pcall(function()
				part.CanCollide = true
			end)
		end
		noClipModifiedParts[part] = nil
	end
end

local function isWallOrCeilingCandidate(part: BasePart, feetY: number, headTopY: number, char: Model): boolean
	if part:IsDescendantOf(char) then
		return false
	end
	if not part.CanCollide then
		return false
	end
	if part.Name == "Block" and part.Material == Enum.Material.Ice then
		return false
	end

	local pos = part.Position
	local size = part.Size
	local bottomY = pos.Y - size.Y * 0.5
	local topY = pos.Y + size.Y * 0.5

	-- Потолок / перекрытие над головой
	local isCeiling = bottomY >= headTopY - 0.35 and bottomY <= headTopY + 11.0
	-- Стена / вертикальная преграда на уровне корпуса
	local maxHoriz = math.max(size.X, size.Z)
	local minHoriz = math.min(size.X, size.Z)
	local isVerticalWall = size.Y >= 3.2 and maxHoriz >= 2.2 and minHoriz <= 6.5 and topY > feetY + 1.0

	return isCeiling or isVerticalWall
end

local function stepNoClipWallsAndCeiling()
	if not noClipWallsCeilingEnabled then
		return
	end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not (char and root and root:IsA("BasePart")) then
		return
	end

	local rootPos = root.Position
	local feetY = rootPos.Y - 2.8
	local headTopY = rootPos.Y + 2.2
	local radius = CONFIG.NoClipScanRadius

	-- Восстанавливаем детали, которые ушли далеко от игрока
	for part in pairs(noClipModifiedParts) do
		if not part or not part.Parent or (part.Position - rootPos).Magnitude > radius + 10 then
			if part and part.Parent then
				pcall(function()
					part.CanCollide = true
				end)
			end
			noClipModifiedParts[part] = nil
		end
	end

	local overlapParams = OverlapParams.new()
	overlapParams.FilterType = Enum.RaycastFilterType.Exclude
	overlapParams.FilterDescendantsInstances = { char }

	local parts = workspace:GetPartBoundsInRadius(rootPos, radius, overlapParams)
	for _, part in ipairs(parts) do
		if part:IsA("BasePart") and isWallOrCeilingCandidate(part, feetY, headTopY, char) then
			noClipModifiedParts[part] = true
			part.CanCollide = false
		end
	end
end

local function destroyFlyMovers()
	if flyBodyVelocity then
		flyBodyVelocity:Destroy()
		flyBodyVelocity = nil
	end
	if flyBodyGyro then
		flyBodyGyro:Destroy()
		flyBodyGyro = nil
	end
end

local function setFlyEnabled(enabled: boolean)
	flyEnabled = enabled
	local char = player.Character
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")

	if not enabled then
		destroyFlyMovers()
		if humanoid and not controlsLocked then
			humanoid.PlatformStand = false
		end
		return
	end

	if not (char and humanoid and root and root:IsA("BasePart")) then
		return
	end

	destroyFlyMovers()
	local bv = Instance.new("BodyVelocity")
	bv.Name = "WinterFlyVelocity"
	bv.MaxForce = Vector3.new(1e5, 1e5, 1e5)
	bv.Velocity = Vector3.zero
	bv.Parent = root
	flyBodyVelocity = bv

	local bg = Instance.new("BodyGyro")
	bg.Name = "WinterFlyGyro"
	bg.MaxTorque = Vector3.new(1e5, 1e5, 1e5)
	bg.P = 3000
	bg.CFrame = root.CFrame
	bg.Parent = root
	flyBodyGyro = bg
end

local function getFlyMoveDirection(humanoid: Humanoid): Vector3
	local cam = workspace.CurrentCamera
	local moveDir = humanoid.MoveDirection
	local vertical = 0

	if UserInputService:IsKeyDown(Enum.KeyCode.Space) then
		vertical += 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.C) then
		vertical -= 1
	end

	if moveDir.Magnitude > 0.05 then
		local dir = Vector3.new(moveDir.X, vertical * 0.75, moveDir.Z)
		return if dir.Magnitude > 1 then dir.Unit else dir
	end

	if vertical ~= 0 and cam then
		return Vector3.new(0, vertical, 0)
	end
	return Vector3.zero
end

trackConn(RunService.Stepped:Connect(function()
	if noClipWallsCeilingEnabled then
		stepNoClipWallsAndCeiling()
	end

	if flyEnabled and not farmingEnabled then
		local char = player.Character
		local humanoid = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local cam = workspace.CurrentCamera
		if char and humanoid and root and root:IsA("BasePart") and humanoid.Health > 0 then
			if not flyBodyVelocity or flyBodyVelocity.Parent ~= root then
				setFlyEnabled(true)
			end
			local dir = getFlyMoveDirection(humanoid)
			if flyBodyVelocity then
				flyBodyVelocity.Velocity = dir * flySpeed
			end
			if flyBodyGyro and cam then
				local lookPos = root.Position + cam.CFrame.LookVector
				flyBodyGyro.CFrame = CFrame.lookAt(root.Position, Vector3.new(lookPos.X, root.Position.Y, lookPos.Z))
			end
		end
	end
end))

-- ==================== Процедурное рисование декора ====================
local function drawCandyCane(parent: Instance, pos: UDim2, rotation: number, scale: number, zIndex: number)
	local holder = Instance.new("Frame")
	holder.Size = UDim2.fromOffset(30 * scale, 48 * scale)
	holder.Position = pos
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.BackgroundTransparency = 1
	holder.Rotation = rotation
	holder.ZIndex = zIndex
	holder.Parent = parent

	local stem = Instance.new("Frame")
	stem.Size = UDim2.fromOffset(10 * scale, 34 * scale)
	stem.Position = UDim2.fromOffset(16 * scale, 12 * scale)
	stem.BackgroundColor3 = Color3.fromRGB(255, 250, 245)
	stem.BorderSizePixel = 0
	stem.ClipsDescendants = true
	stem.ZIndex = zIndex
	stem.Parent = holder
	Instance.new("UICorner", stem).CornerRadius = UDim.new(1, 0)

	for i = 0, 5 do
		local stripe = Instance.new("Frame")
		stripe.Size = UDim2.fromOffset(18 * scale, 4 * scale)
		stripe.Position = UDim2.fromOffset(-4 * scale, (i * 6 + 1) * scale)
		stripe.Rotation = -28
		stripe.BackgroundColor3 = Color3.fromRGB(228, 34, 48)
		stripe.BorderSizePixel = 0
		stripe.ZIndex = zIndex + 1
		stripe.Parent = stem
	end

	local hook = Instance.new("Frame")
	hook.Size = UDim2.fromOffset(22 * scale, 18 * scale)
	hook.Position = UDim2.fromOffset(4 * scale, 2 * scale)
	hook.BackgroundTransparency = 1
	hook.ZIndex = zIndex
	hook.Parent = holder

	local hookOuter = Instance.new("Frame")
	hookOuter.Size = UDim2.fromOffset(22 * scale, 20 * scale)
	hookOuter.BackgroundColor3 = Color3.fromRGB(255, 250, 245)
	hookOuter.BorderSizePixel = 0
	hookOuter.ZIndex = zIndex
	hookOuter.Parent = hook
	Instance.new("UICorner", hookOuter).CornerRadius = UDim.new(1, 0)

	local hookHole = Instance.new("Frame")
	hookHole.Size = UDim2.fromOffset(9 * scale, 10 * scale)
	hookHole.Position = UDim2.fromOffset(6.5 * scale, 6 * scale)
	hookHole.BackgroundColor3 = Color3.fromRGB(16, 30, 42)
	hookHole.BackgroundTransparency = 0.05
	hookHole.BorderSizePixel = 0
	hookHole.ZIndex = zIndex + 1
	hookHole.Parent = hookOuter
	Instance.new("UICorner", hookHole).CornerRadius = UDim.new(1, 0)

	local hookStripe = Instance.new("Frame")
	hookStripe.Size = UDim2.fromOffset(6 * scale, 8 * scale)
	hookStripe.Position = UDim2.fromOffset(8 * scale, 0)
	hookStripe.Rotation = 15
	hookStripe.BackgroundColor3 = Color3.fromRGB(228, 34, 48)
	hookStripe.BorderSizePixel = 0
	hookStripe.ZIndex = zIndex + 1
	hookStripe.Parent = hookOuter
	Instance.new("UICorner", hookStripe).CornerRadius = UDim.new(0, 2)
end

local function drawGingerbread(parent: Instance, pos: UDim2, scale: number, zIndex: number)
	local cookieColor = Color3.fromRGB(178, 108, 52)
	local cookieStroke = Color3.fromRGB(122, 68, 28)

	local holder = Instance.new("Frame")
	holder.Size = UDim2.fromOffset(48 * scale, 56 * scale)
	holder.Position = pos
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.BackgroundTransparency = 1
	holder.ZIndex = zIndex
	holder.Parent = parent

	local arms = Instance.new("Frame")
	arms.Size = UDim2.fromOffset(40 * scale, 11 * scale)
	arms.Position = UDim2.fromOffset(4 * scale, 22 * scale)
	arms.BackgroundColor3 = cookieColor
	arms.BorderSizePixel = 0
	arms.ZIndex = zIndex
	arms.Parent = holder
	Instance.new("UICorner", arms).CornerRadius = UDim.new(1, 0)

	for _, xPos in ipairs({ 13, 25 }) do
		local leg = Instance.new("Frame")
		leg.Size = UDim2.fromOffset(10 * scale, 18 * scale)
		leg.Position = UDim2.fromOffset(xPos * scale, 36 * scale)
		leg.BackgroundColor3 = cookieColor
		leg.BorderSizePixel = 0
		leg.ZIndex = zIndex
		leg.Parent = holder
		Instance.new("UICorner", leg).CornerRadius = UDim.new(1, 0)
	end

	local body = Instance.new("Frame")
	body.Size = UDim2.fromOffset(22 * scale, 22 * scale)
	body.Position = UDim2.fromOffset(13 * scale, 20 * scale)
	body.BackgroundColor3 = cookieColor
	body.BorderSizePixel = 0
	body.ZIndex = zIndex + 1
	body.Parent = holder
	Instance.new("UICorner", body).CornerRadius = UDim.new(0, 8 * scale)

	local bodyStroke = Instance.new("UIStroke")
	bodyStroke.Color = cookieStroke
	bodyStroke.Thickness = 1
	bodyStroke.Parent = body

	local head = Instance.new("Frame")
	head.Size = UDim2.fromOffset(22 * scale, 22 * scale)
	head.Position = UDim2.fromOffset(13 * scale, 2 * scale)
	head.BackgroundColor3 = cookieColor
	head.BorderSizePixel = 0
	head.ZIndex = zIndex + 2
	head.Parent = holder
	Instance.new("UICorner", head).CornerRadius = UDim.new(1, 0)

	local headStroke = Instance.new("UIStroke")
	headStroke.Color = cookieStroke
	headStroke.Thickness = 1
	headStroke.Parent = head

	for _, xEye in ipairs({ 6, 13 }) do
		local eye = Instance.new("Frame")
		eye.Size = UDim2.fromOffset(3.5 * scale, 3.5 * scale)
		eye.Position = UDim2.fromOffset(xEye * scale, 7 * scale)
		eye.BackgroundColor3 = Color3.fromRGB(255, 250, 245)
		eye.BorderSizePixel = 0
		eye.ZIndex = zIndex + 3
		eye.Parent = head
		Instance.new("UICorner", eye).CornerRadius = UDim.new(1, 0)
	end

	local smile = Instance.new("Frame")
	smile.Size = UDim2.fromOffset(9 * scale, 3 * scale)
	smile.Position = UDim2.fromOffset(6.5 * scale, 14 * scale)
	smile.BackgroundColor3 = Color3.fromRGB(255, 240, 235)
	smile.BorderSizePixel = 0
	smile.ZIndex = zIndex + 3
	smile.Parent = head
	Instance.new("UICorner", smile).CornerRadius = UDim.new(1, 0)

	local btnColors = { Color3.fromRGB(235, 48, 62), Color3.fromRGB(64, 212, 128) }
	for i, c in ipairs(btnColors) do
		local btn = Instance.new("Frame")
		btn.Size = UDim2.fromOffset(5 * scale, 5 * scale)
		btn.Position = UDim2.fromOffset(8.5 * scale, (4 + (i - 1) * 8) * scale)
		btn.BackgroundColor3 = c
		btn.BorderSizePixel = 0
		btn.ZIndex = zIndex + 3
		btn.Parent = body
		Instance.new("UICorner", btn).CornerRadius = UDim.new(1, 0)
	end

	for _, xIce in ipairs({ 6, 39 }) do
		local icing = Instance.new("Frame")
		icing.Size = UDim2.fromOffset(3 * scale, 9 * scale)
		icing.Position = UDim2.fromOffset(xIce * scale, 23 * scale)
		icing.BackgroundColor3 = Color3.fromRGB(255, 250, 245)
		icing.BorderSizePixel = 0
		icing.ZIndex = zIndex + 3
		icing.Parent = holder
		Instance.new("UICorner", icing).CornerRadius = UDim.new(1, 0)
	end
end

local function drawOrnament(parent: Instance, pos: UDim2, sizePx: number, color: Color3, stringLen: number, zIndex: number)
	local holder = Instance.new("Frame")
	holder.Size = UDim2.fromOffset(sizePx + 4, sizePx + stringLen + 8)
	holder.Position = pos
	holder.AnchorPoint = Vector2.new(0.5, 0)
	holder.BackgroundTransparency = 1
	holder.ZIndex = zIndex
	holder.Parent = parent

	local wire = Instance.new("Frame")
	wire.Size = UDim2.fromOffset(2, stringLen)
	wire.Position = UDim2.new(0.5, -1, 0, 0)
	wire.BackgroundColor3 = Color3.fromRGB(246, 214, 134)
	wire.BorderSizePixel = 0
	wire.ZIndex = zIndex
	wire.Parent = holder

	local cap = Instance.new("Frame")
	cap.Size = UDim2.fromOffset(sizePx * 0.36, 6)
	cap.Position = UDim2.new(0.5, 0, 0, stringLen - 1)
	cap.AnchorPoint = Vector2.new(0.5, 0)
	cap.BackgroundColor3 = Color3.fromRGB(246, 208, 112)
	cap.BorderSizePixel = 0
	cap.ZIndex = zIndex + 1
	cap.Parent = holder
	Instance.new("UICorner", cap).CornerRadius = UDim.new(0, 2)

	local ball = Instance.new("Frame")
	ball.Size = UDim2.fromOffset(sizePx, sizePx)
	ball.Position = UDim2.new(0.5, 0, 0, stringLen + 4)
	ball.AnchorPoint = Vector2.new(0.5, 0)
	ball.BackgroundColor3 = color
	ball.BorderSizePixel = 0
	ball.ZIndex = zIndex + 1
	ball.Parent = holder
	Instance.new("UICorner", ball).CornerRadius = UDim.new(1, 0)

	local grad = Instance.new("UIGradient")
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, color:Lerp(Color3.new(1, 1, 1), 0.38)),
		ColorSequenceKeypoint.new(0.65, color),
		ColorSequenceKeypoint.new(1, color:Lerp(Color3.new(0, 0, 0), 0.35)),
	})
	grad.Rotation = 35
	grad.Parent = ball

	local shine = Instance.new("Frame")
	shine.Size = UDim2.fromOffset(sizePx * 0.28, sizePx * 0.28)
	shine.Position = UDim2.fromScale(0.24, 0.22)
	shine.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	shine.BackgroundTransparency = 0.45
	shine.BorderSizePixel = 0
	shine.ZIndex = zIndex + 2
	shine.Parent = ball
	Instance.new("UICorner", shine).CornerRadius = UDim.new(1, 0)

	local belt = Instance.new("Frame")
	belt.Size = UDim2.new(1, 0, 0, 2)
	belt.Position = UDim2.fromScale(0, 0.5)
	belt.AnchorPoint = Vector2.new(0, 0.5)
	belt.BackgroundColor3 = Color3.fromRGB(255, 232, 160)
	belt.BackgroundTransparency = 0.35
	belt.BorderSizePixel = 0
	belt.ZIndex = zIndex + 2
	belt.Parent = ball
end

local function makeSwitchCard(
	parent: Instance,
	posY: number,
	titleText: string,
	subtitleText: string,
	initialState: boolean,
	onToggle: (boolean) -> ()
)
	local card = Instance.new("Frame")
	card.Size = UDim2.new(1, -20, 0, 72)
	card.Position = UDim2.fromOffset(10, posY)
	card.BackgroundColor3 = Color3.fromRGB(22, 48, 56)
	card.BackgroundTransparency = 0.14
	card.BorderSizePixel = 0
	card.ZIndex = 3
	card.Parent = parent
	Instance.new("UICorner", card).CornerRadius = UDim.new(0, 13)

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, -86, 0, 24)
	label.Position = UDim2.fromOffset(14, 11)
	label.BackgroundTransparency = 1
	label.Text = titleText
	label.TextColor3 = Color3.fromRGB(246, 252, 255)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 14
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.ZIndex = 4
	label.Parent = card

	local subLabel = Instance.new("TextLabel")
	subLabel.Size = UDim2.new(1, -86, 0, 20)
	subLabel.Position = UDim2.fromOffset(14, 36)
	subLabel.BackgroundTransparency = 1
	subLabel.Text = subtitleText
	subLabel.TextColor3 = Color3.fromRGB(182, 218, 234)
	subLabel.Font = Enum.Font.Gotham
	subLabel.TextSize = 11
	subLabel.TextXAlignment = Enum.TextXAlignment.Left
	subLabel.ZIndex = 4
	subLabel.Parent = card

	local btn = Instance.new("TextButton")
	btn.Size = UDim2.fromOffset(58, 30)
	btn.Position = UDim2.new(1, -14, 0.5, 0)
	btn.AnchorPoint = Vector2.new(1, 0.5)
	btn.BackgroundColor3 = initialState and Color3.fromRGB(46, 185, 115) or Color3.fromRGB(54, 70, 82)
	btn.Text = ""
	btn.ZIndex = 4
	btn.Parent = card
	Instance.new("UICorner", btn).CornerRadius = UDim.new(1, 0)

	local knob = Instance.new("Frame")
	knob.Size = UDim2.fromOffset(24, 24)
	knob.Position = initialState and UDim2.fromOffset(31, 3) or UDim2.fromOffset(3, 3)
	knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	knob.BorderSizePixel = 0
	knob.ZIndex = 5
	knob.Parent = btn
	Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

	local state = initialState
	local function setVisual(s: boolean)
		TweenService:Create(btn, TweenInfo.new(0.18), {
			BackgroundColor3 = s and Color3.fromRGB(46, 185, 115) or Color3.fromRGB(54, 70, 82),
		}):Play()
		TweenService:Create(knob, TweenInfo.new(0.18), {
			Position = s and UDim2.fromOffset(31, 3) or UDim2.fromOffset(3, 3),
		}):Play()
	end

	trackConn(btn.MouseButton1Click:Connect(function()
		state = not state
		setVisual(state)
		onToggle(state)
	end))

	return {
		button = btn,
		knob = knob,
		setState = function(s: boolean)
			state = s
			setVisual(s)
		end,
	}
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

	local baseW, baseH = 486, 362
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

	local snowLayer = Instance.new("Frame")
	snowLayer.Name = "SnowLayer"
	snowLayer.Size = UDim2.fromScale(1, 1)
	snowLayer.BackgroundTransparency = 1
	snowLayer.ClipsDescendants = true
	snowLayer.ZIndex = 1
	snowLayer.Parent = main

	type Flake = { label: TextLabel, x: number, y: number, speed: number, swayAmp: number, swayFreq: number, phase: number }
	local flakes: { Flake } = {}
	local rng = Random.new()

	for i = 1, 16 do
		local flake = Instance.new("TextLabel")
		flake.BackgroundTransparency = 1
		flake.Text = (i % 3 == 0) and "❄" or "•"
		flake.TextColor3 = Color3.fromRGB(238, 249, 255)
		flake.TextTransparency = rng:NextNumber(0.35, 0.78)
		flake.Font = Enum.Font.GothamBold
		flake.TextSize = (i % 3 == 0) and rng:NextInteger(10, 15) or rng:NextInteger(12, 18)
		flake.Size = UDim2.fromOffset(18, 18)
		flake.AnchorPoint = Vector2.new(0.5, 0.5)
		flake.ZIndex = 1
		flake.Parent = snowLayer

		table.insert(flakes, {
			label = flake,
			x = rng:NextNumber(0.03, 0.97),
			y = rng:NextNumber(0, 1),
			speed = rng:NextNumber(0.06, 0.16),
			swayAmp = rng:NextNumber(0.008, 0.025),
			swayFreq = rng:NextNumber(1.2, 2.8),
			phase = rng:NextNumber(0, math.pi * 2),
		})
	end

	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, collapsedH)
	header.BackgroundColor3 = Color3.fromRGB(142, 24, 38)
	header.BorderSizePixel = 0
	header.ZIndex = 3
	header.Parent = main

	local headerGrad = Instance.new("UIGradient")
	headerGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(168, 28, 44)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(128, 20, 34)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(24, 82, 56)),
	})
	headerGrad.Rotation = 10
	headerGrad.Parent = header

	local headerLine = Instance.new("Frame")
	headerLine.Size = UDim2.new(1, 0, 0, 2)
	headerLine.Position = UDim2.new(0, 0, 1, -2)
	headerLine.BackgroundColor3 = Color3.fromRGB(246, 208, 122)
	headerLine.BorderSizePixel = 0
	headerLine.ZIndex = 4
	headerLine.Parent = header

	local snowOffsets = { 0.06, 0.16, 0.28, 0.4, 0.52, 0.64, 0.76, 0.88, 0.96 }
	for _, xScale in ipairs(snowOffsets) do
		local puff = Instance.new("Frame")
		puff.Size = UDim2.fromOffset(rng:NextInteger(38, 62), rng:NextInteger(8, 12))
		puff.Position = UDim2.new(xScale, 0, 0, 0)
		puff.AnchorPoint = Vector2.new(0.5, 0.35)
		puff.BackgroundColor3 = Color3.fromRGB(244, 251, 255)
		puff.BackgroundTransparency = 0.08
		puff.BorderSizePixel = 0
		puff.ZIndex = 5
		puff.Parent = header
		Instance.new("UICorner", puff).CornerRadius = UDim.new(1, 0)
	end

	local decorContainer = Instance.new("Frame")
	decorContainer.Name = "Decor"
	decorContainer.Size = UDim2.fromScale(1, 1)
	decorContainer.BackgroundTransparency = 1
	decorContainer.ZIndex = 4
	decorContainer.Parent = main

	local garland = Instance.new("Frame")
	garland.Size = UDim2.new(1, -20, 0, 28)
	garland.Position = UDim2.fromOffset(10, 46)
	garland.BackgroundTransparency = 1
	garland.ZIndex = 4
	garland.Parent = decorContainer

	local bulbColors = {
		Color3.fromRGB(255, 76, 96),
		Color3.fromRGB(255, 222, 92),
		Color3.fromRGB(84, 242, 168),
		Color3.fromRGB(108, 212, 255),
		Color3.fromRGB(255, 148, 72),
	}
	local bulbs: { { core: Frame, glow: Frame, phase: number } } = {}
	local segments = 15
	for i = 1, segments do
		local xScale = (i - 1) / (segments - 1)
		local dip = math.sin(xScale * math.pi) * 9

		if i < segments then
			local nextX = i / (segments - 1)
			local nextDip = math.sin(nextX * math.pi) * 9
			local seg = Instance.new("Frame")
			seg.Size = UDim2.new(1 / (segments - 1), 2, 0, 2)
			seg.Position = UDim2.new(xScale, 0, 0, dip + 4)
			seg.BackgroundColor3 = Color3.fromRGB(36, 48, 42)
			seg.BorderSizePixel = 0
			seg.Rotation = math.deg(math.atan2(nextDip - dip, 466 / (segments - 1)))
			seg.ZIndex = 4
			seg.Parent = garland
		end

		local c = bulbColors[(i % #bulbColors) + 1]

		local socket = Instance.new("Frame")
		socket.Size = UDim2.fromOffset(5, 4)
		socket.Position = UDim2.new(xScale, 0, 0, dip + 4)
		socket.AnchorPoint = Vector2.new(0.5, 0)
		socket.BackgroundColor3 = Color3.fromRGB(48, 62, 54)
		socket.BorderSizePixel = 0
		socket.ZIndex = 5
		socket.Parent = garland

		local glow = Instance.new("Frame")
		glow.Size = UDim2.fromOffset(20, 20)
		glow.Position = UDim2.new(xScale, 0, 0, dip + 11)
		glow.AnchorPoint = Vector2.new(0.5, 0.5)
		glow.BackgroundColor3 = c
		glow.BackgroundTransparency = 0.72
		glow.BorderSizePixel = 0
		glow.ZIndex = 4
		glow.Parent = garland
		Instance.new("UICorner", glow).CornerRadius = UDim.new(1, 0)

		local core = Instance.new("Frame")
		core.Size = UDim2.fromOffset(9, 11)
		core.Position = UDim2.new(xScale, 0, 0, dip + 11)
		core.AnchorPoint = Vector2.new(0.5, 0.5)
		core.BackgroundColor3 = c
		core.BorderSizePixel = 0
		core.ZIndex = 6
		core.Parent = garland
		Instance.new("UICorner", core).CornerRadius = UDim.new(1, 0)

		table.insert(bulbs, { core = core, glow = glow, phase = i * 0.5 })
	end

	drawOrnament(decorContainer, UDim2.fromOffset(44, 54), 18, Color3.fromRGB(228, 42, 62), 10, 5)
	drawOrnament(decorContainer, UDim2.new(1, -44, 0, 54), 18, Color3.fromRGB(46, 178, 128), 10, 5)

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
	sidebar.Size = UDim2.fromOffset(132, 266)
	sidebar.Position = UDim2.fromOffset(14, 28)
	sidebar.BackgroundColor3 = Color3.fromRGB(10, 22, 30)
	sidebar.BackgroundTransparency = 0.25
	sidebar.BorderSizePixel = 0
	sidebar.ZIndex = 2
	sidebar.Parent = bodyContainer
	Instance.new("UICorner", sidebar).CornerRadius = UDim.new(0, 14)

	local farmingTab = Instance.new("TextButton")
	farmingTab.Size = UDim2.new(1, -14, 0, 38)
	farmingTab.Position = UDim2.fromOffset(7, 8)
	farmingTab.BackgroundColor3 = Color3.fromRGB(188, 38, 54)
	farmingTab.Text = "❄️ Farming"
	farmingTab.TextColor3 = Color3.fromRGB(255, 250, 240)
	farmingTab.Font = Enum.Font.GothamBold
	farmingTab.TextSize = 13
	farmingTab.ZIndex = 3
	farmingTab.Parent = sidebar
	Instance.new("UICorner", farmingTab).CornerRadius = UDim.new(0, 11)

	local playerTab = Instance.new("TextButton")
	playerTab.Size = UDim2.new(1, -14, 0, 38)
	playerTab.Position = UDim2.fromOffset(7, 52)
	playerTab.BackgroundColor3 = Color3.fromRGB(24, 42, 54)
	playerTab.Text = "🧍 Player"
	playerTab.TextColor3 = Color3.fromRGB(190, 216, 230)
	playerTab.Font = Enum.Font.GothamBold
	playerTab.TextSize = 13
	playerTab.ZIndex = 3
	playerTab.Parent = sidebar
	Instance.new("UICorner", playerTab).CornerRadius = UDim.new(0, 11)

	local artBox = Instance.new("Frame")
	artBox.Size = UDim2.new(1, -14, 0, 162)
	artBox.Position = UDim2.fromOffset(7, 98)
	artBox.BackgroundColor3 = Color3.fromRGB(18, 38, 36)
	artBox.BackgroundTransparency = 0.35
	artBox.BorderSizePixel = 0
	artBox.ZIndex = 3
	artBox.Parent = sidebar
	Instance.new("UICorner", artBox).CornerRadius = UDim.new(0, 12)

	drawCandyCane(artBox, UDim2.fromOffset(24, 34), -18, 0.8, 4)
	drawCandyCane(artBox, UDim2.fromOffset(94, 34), 18, 0.8, 4)
	drawGingerbread(artBox, UDim2.fromScale(0.5, 0.54), 0.9, 5)

	local wishLabel = Instance.new("TextLabel")
	wishLabel.Size = UDim2.new(1, 0, 0, 22)
	wishLabel.Position = UDim2.new(0, 0, 1, -24)
	wishLabel.BackgroundTransparency = 1
	wishLabel.Text = "Happy New Year!"
	wishLabel.TextColor3 = Color3.fromRGB(255, 232, 168)
	wishLabel.Font = Enum.Font.GothamBold
	wishLabel.TextSize = 11
	wishLabel.ZIndex = 5
	wishLabel.Parent = artBox

	-- ==================== Farming Page ====================
	local farmingPage = Instance.new("Frame")
	farmingPage.Name = "FarmingPage"
	farmingPage.Size = UDim2.new(1, -172, 0, 266)
	farmingPage.Position = UDim2.fromOffset(158, 28)
	farmingPage.BackgroundColor3 = Color3.fromRGB(12, 24, 34)
	farmingPage.BackgroundTransparency = 0.22
	farmingPage.BorderSizePixel = 0
	farmingPage.ZIndex = 2
	farmingPage.Parent = bodyContainer
	Instance.new("UICorner", farmingPage).CornerRadius = UDim.new(0, 14)

	local card = Instance.new("Frame")
	card.Size = UDim2.new(1, -20, 0, 76)
	card.Position = UDim2.fromOffset(10, 12)
	card.BackgroundColor3 = Color3.fromRGB(22, 48, 56)
	card.BackgroundTransparency = 0.14
	card.BorderSizePixel = 0
	card.ZIndex = 3
	card.Parent = farmingPage
	Instance.new("UICorner", card).CornerRadius = UDim.new(0, 13)

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, -86, 0, 26)
	label.Position = UDim2.fromOffset(14, 12)
	label.BackgroundTransparency = 1
	label.Text = "Fountain TP Farm ❄️"
	label.TextColor3 = Color3.fromRGB(246, 252, 255)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 14
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.ZIndex = 4
	label.Parent = card

	local subLabel = Instance.new("TextLabel")
	subLabel.Size = UDim2.new(1, -86, 0, 22)
	subLabel.Position = UDim2.fromOffset(14, 38)
	subLabel.BackgroundTransparency = 1
	subLabel.Text = "Forefoot Touch → Full CD • Anchor"
	subLabel.TextColor3 = Color3.fromRGB(182, 218, 234)
	subLabel.Font = Enum.Font.Gotham
	subLabel.TextSize = 11
	subLabel.TextXAlignment = Enum.TextXAlignment.Left
	subLabel.ZIndex = 4
	subLabel.Parent = card

	local toggleBtn = Instance.new("TextButton")
	toggleBtn.Size = UDim2.fromOffset(58, 30)
	toggleBtn.Position = UDim2.new(1, -14, 0.5, 0)
	toggleBtn.AnchorPoint = Vector2.new(1, 0.5)
	toggleBtn.BackgroundColor3 = Color3.fromRGB(54, 70, 82)
	toggleBtn.Text = ""
	toggleBtn.ZIndex = 4
	toggleBtn.Parent = card
	Instance.new("UICorner", toggleBtn).CornerRadius = UDim.new(1, 0)

	local knob = Instance.new("Frame")
	knob.Size = UDim2.fromOffset(24, 24)
	knob.Position = UDim2.fromOffset(3, 3)
	knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	knob.BorderSizePixel = 0
	knob.ZIndex = 5
	knob.Parent = toggleBtn
	Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

	local sliderCard = Instance.new("Frame")
	sliderCard.Size = UDim2.new(1, -20, 0, 76)
	sliderCard.Position = UDim2.fromOffset(10, 98)
	sliderCard.BackgroundColor3 = Color3.fromRGB(22, 48, 56)
	sliderCard.BackgroundTransparency = 0.14
	sliderCard.BorderSizePixel = 0
	sliderCard.ZIndex = 3
	sliderCard.Parent = farmingPage
	Instance.new("UICorner", sliderCard).CornerRadius = UDim.new(0, 13)

	local sliderTitle = Instance.new("TextLabel")
	sliderTitle.Size = UDim2.new(0.65, -14, 0, 24)
	sliderTitle.Position = UDim2.fromOffset(14, 9)
	sliderTitle.BackgroundTransparency = 1
	sliderTitle.Text = "TP Cooldown"
	sliderTitle.TextColor3 = Color3.fromRGB(246, 252, 255)
	sliderTitle.Font = Enum.Font.GothamBold
	sliderTitle.TextSize = 13
	sliderTitle.TextXAlignment = Enum.TextXAlignment.Left
	sliderTitle.ZIndex = 4
	sliderTitle.Parent = sliderCard

	local sliderValue = Instance.new("TextLabel")
	sliderValue.Size = UDim2.new(0.35, -14, 0, 24)
	sliderValue.Position = UDim2.new(0.65, 0, 0, 9)
	sliderValue.BackgroundTransparency = 1
	sliderValue.Text = ("%.1fs"):format(CONFIG.TeleportDelay)
	sliderValue.TextColor3 = Color3.fromRGB(255, 226, 138)
	sliderValue.Font = Enum.Font.GothamBold
	sliderValue.TextSize = 13
	sliderValue.TextXAlignment = Enum.TextXAlignment.Right
	sliderTitle.ZIndex = 4
	sliderValue.ZIndex = 4
	sliderValue.Parent = sliderCard

	local track = Instance.new("TextButton")
	track.Size = UDim2.new(1, -28, 0, 10)
	track.Position = UDim2.fromOffset(14, 47)
	track.BackgroundColor3 = Color3.fromRGB(11, 22, 32)
	track.Text = ""
	track.AutoButtonColor = false
	track.ZIndex = 4
	track.Parent = sliderCard
	Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)

	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = Color3.fromRGB(218, 52, 68)
	fill.BorderSizePixel = 0
	fill.ZIndex = 5
	fill.Parent = track
	Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)

	local thumb = Instance.new("Frame")
	thumb.Size = UDim2.fromOffset(18, 18)
	thumb.Position = UDim2.fromScale(0, 0.5)
	thumb.AnchorPoint = Vector2.new(0.5, 0.5)
	thumb.BackgroundColor3 = Color3.fromRGB(255, 248, 224)
	thumb.BorderSizePixel = 0
	thumb.ZIndex = 6
	thumb.Parent = track
	Instance.new("UICorner", thumb).CornerRadius = UDim.new(1, 0)

	local draggingSlider = false

	local function setDelayValue(sec: number)
		local clamped = math.clamp(math.round(sec * 10) / 10, 0.5, 3.0)
		CONFIG.TeleportDelay = clamped
		local alpha = (clamped - 0.5) / 2.5
		fill.Size = UDim2.fromScale(alpha, 1)
		thumb.Position = UDim2.fromScale(alpha, 0.5)
		sliderValue.Text = ("%.1fs"):format(clamped)
	end

	local function updateSliderFromX(inputX: number)
		local s = math.max(uiScale.Scale, 0.01)
		local absPos = track.AbsolutePosition.X
		local absSize = math.max(track.AbsoluteSize.X, 1)
		local alpha = math.clamp(((inputX - absPos) / s) / (absSize / s), 0, 1)
		setDelayValue(0.5 + alpha * 2.5)
	end

	trackConn(track.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			draggingSlider = true
			updateSliderFromX(input.Position.X)
		end
	end))

	trackConn(UserInputService.InputChanged:Connect(function(input)
		if draggingSlider and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			updateSliderFromX(input.Position.X)
		end
	end))

	trackConn(UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			draggingSlider = false
		end
	end))

	setDelayValue(CONFIG.TeleportDelay)

	local statusLabel = Instance.new("TextLabel")
	statusLabel.Size = UDim2.new(1, -20, 0, 42)
	statusLabel.Position = UDim2.fromOffset(10, 186)
	statusLabel.BackgroundColor3 = Color3.fromRGB(10, 20, 28)
	statusLabel.BackgroundTransparency = 0.2
	statusLabel.Text = "Status: Idle"
	statusLabel.TextColor3 = Color3.fromRGB(224, 242, 252)
	statusLabel.Font = Enum.Font.GothamMedium
	statusLabel.TextSize = 12
	statusLabel.ZIndex = 3
	statusLabel.Parent = farmingPage
	Instance.new("UICorner", statusLabel).CornerRadius = UDim.new(0, 11)

	local speedLabel = Instance.new("TextLabel")
	speedLabel.Size = UDim2.new(1, -20, 0, 22)
	speedLabel.Position = UDim2.fromOffset(10, 236)
	speedLabel.BackgroundTransparency = 1
	speedLabel.Text = ("Toggle UI: %s  |  Anchor Scan: %.1fs"):format(CONFIG.ToggleKey.Name, CONFIG.FountainScanDelay)
	speedLabel.TextColor3 = Color3.fromRGB(168, 200, 214)
	speedLabel.Font = Enum.Font.Gotham
	speedLabel.TextSize = 11
	speedLabel.ZIndex = 3
	speedLabel.Parent = farmingPage

	-- ==================== Player Page ====================
	local playerPage = Instance.new("Frame")
	playerPage.Name = "PlayerPage"
	playerPage.Size = UDim2.new(1, -172, 0, 266)
	playerPage.Position = UDim2.fromOffset(158, 28)
	playerPage.BackgroundColor3 = Color3.fromRGB(12, 24, 34)
	playerPage.BackgroundTransparency = 0.22
	playerPage.BorderSizePixel = 0
	playerPage.Visible = false
	playerPage.ZIndex = 2
	playerPage.Parent = bodyContainer
	Instance.new("UICorner", playerPage).CornerRadius = UDim.new(0, 14)

	makeSwitchCard(
		playerPage,
		12,
		"NoClip (Walls & Ceiling)",
		"Pass through walls & ceilings (floor kept)",
		false,
		function(state)
			noClipWallsCeilingEnabled = state
			if state then
				stepNoClipWallsAndCeiling()
			else
				restoreNoClipParts()
			end
		end
	)

	makeSwitchCard(
		playerPage,
		92,
		"Fly",
		"Mobile joystick + WASD / Space / Ctrl",
		false,
		function(state)
			setFlyEnabled(state)
		end
	)

	local flySpeedCard = Instance.new("Frame")
	flySpeedCard.Size = UDim2.new(1, -20, 0, 74)
	flySpeedCard.Position = UDim2.fromOffset(10, 174)
	flySpeedCard.BackgroundColor3 = Color3.fromRGB(22, 48, 56)
	flySpeedCard.BackgroundTransparency = 0.14
	flySpeedCard.BorderSizePixel = 0
	flySpeedCard.ZIndex = 3
	flySpeedCard.Parent = playerPage
	Instance.new("UICorner", flySpeedCard).CornerRadius = UDim.new(0, 13)

	local flySpeedTitle = Instance.new("TextLabel")
	flySpeedTitle.Size = UDim2.new(0.65, -14, 0, 24)
	flySpeedTitle.Position = UDim2.fromOffset(14, 9)
	flySpeedTitle.BackgroundTransparency = 1
	flySpeedTitle.Text = "Fly Speed"
	flySpeedTitle.TextColor3 = Color3.fromRGB(246, 252, 255)
	flySpeedTitle.Font = Enum.Font.GothamBold
	flySpeedTitle.TextSize = 13
	flySpeedTitle.TextXAlignment = Enum.TextXAlignment.Left
	flySpeedTitle.ZIndex = 4
	flySpeedTitle.Parent = flySpeedCard

	local flySpeedValue = Instance.new("TextLabel")
	flySpeedValue.Size = UDim2.new(0.35, -14, 0, 24)
	flySpeedValue.Position = UDim2.new(0.65, 0, 0, 9)
	flySpeedValue.BackgroundTransparency = 1
	flySpeedValue.Text = ("%d"):format(flySpeed)
	flySpeedValue.TextColor3 = Color3.fromRGB(255, 226, 138)
	flySpeedValue.Font = Enum.Font.GothamBold
	flySpeedValue.TextSize = 13
	flySpeedValue.TextXAlignment = Enum.TextXAlignment.Right
	flySpeedValue.ZIndex = 4
	flySpeedValue.Parent = flySpeedCard

	local flyTrack = Instance.new("TextButton")
	flyTrack.Size = UDim2.new(1, -28, 0, 10)
	flyTrack.Position = UDim2.fromOffset(14, 46)
	flyTrack.BackgroundColor3 = Color3.fromRGB(11, 22, 32)
	flyTrack.Text = ""
	flyTrack.AutoButtonColor = false
	flyTrack.ZIndex = 4
	flyTrack.Parent = flySpeedCard
	Instance.new("UICorner", flyTrack).CornerRadius = UDim.new(1, 0)

	local flyFill = Instance.new("Frame")
	flyFill.Size = UDim2.fromScale(0, 1)
	flyFill.BackgroundColor3 = Color3.fromRGB(72, 188, 152)
	flyFill.BorderSizePixel = 0
	flyFill.ZIndex = 5
	flyFill.Parent = flyTrack
	Instance.new("UICorner", flyFill).CornerRadius = UDim.new(1, 0)

	local flyThumb = Instance.new("Frame")
	flyThumb.Size = UDim2.fromOffset(18, 18)
	flyThumb.Position = UDim2.fromScale(0, 0.5)
	flyThumb.AnchorPoint = Vector2.new(0.5, 0.5)
	flyThumb.BackgroundColor3 = Color3.fromRGB(255, 248, 224)
	flyThumb.BorderSizePixel = 0
	flyThumb.ZIndex = 6
	flyThumb.Parent = flyTrack
	Instance.new("UICorner", flyThumb).CornerRadius = UDim.new(1, 0)

	local draggingFlySlider = false

	local function setFlySpeedValue(spd: number)
		local clamped = math.clamp(math.round(spd), CONFIG.MinFlySpeed, CONFIG.MaxFlySpeed)
		flySpeed = clamped
		local alpha = (clamped - CONFIG.MinFlySpeed) / (CONFIG.MaxFlySpeed - CONFIG.MinFlySpeed)
		flyFill.Size = UDim2.fromScale(alpha, 1)
		flyThumb.Position = UDim2.fromScale(alpha, 0.5)
		flySpeedValue.Text = ("%d"):format(clamped)
	end

	local function updateFlySliderFromX(inputX: number)
		local s = math.max(uiScale.Scale, 0.01)
		local absPos = flyTrack.AbsolutePosition.X
		local absSize = math.max(flyTrack.AbsoluteSize.X, 1)
		local alpha = math.clamp(((inputX - absPos) / s) / (absSize / s), 0, 1)
		setFlySpeedValue(CONFIG.MinFlySpeed + alpha * (CONFIG.MaxFlySpeed - CONFIG.MinFlySpeed))
	end

	trackConn(flyTrack.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			draggingFlySlider = true
			updateFlySliderFromX(input.Position.X)
		end
	end))

	trackConn(UserInputService.InputChanged:Connect(function(input)
		if draggingFlySlider and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			updateFlySliderFromX(input.Position.X)
		end
	end))

	trackConn(UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			draggingFlySlider = false
		end
	end))

	setFlySpeedValue(flySpeed)

	local function selectTab(tabName: "farming" | "player")
		local isFarming = tabName == "farming"
		farmingPage.Visible = isFarming
		playerPage.Visible = not isFarming
		farmingTab.BackgroundColor3 = isFarming and Color3.fromRGB(188, 38, 54) or Color3.fromRGB(24, 42, 54)
		farmingTab.TextColor3 = isFarming and Color3.fromRGB(255, 250, 240) or Color3.fromRGB(190, 216, 230)
		playerTab.BackgroundColor3 = (not isFarming) and Color3.fromRGB(188, 38, 54) or Color3.fromRGB(24, 42, 54)
		playerTab.TextColor3 = (not isFarming) and Color3.fromRGB(255, 250, 240) or Color3.fromRGB(190, 216, 230)
	end

	trackConn(farmingTab.MouseButton1Click:Connect(function()
		selectTab("farming")
	end))

	trackConn(playerTab.MouseButton1Click:Connect(function()
		selectTab("player")
	end))

	local collapsed = false
	trackConn(collapseBtn.MouseButton1Click:Connect(function()
		collapsed = not collapsed
		bodyContainer.Visible = not collapsed
		decorContainer.Visible = not collapsed
		collapseBtn.Text = collapsed and "+" or "−"
		TweenService:Create(main, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = UDim2.fromOffset(baseW, collapsed and collapsedH or baseH),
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

	local elapsed = 0
	local visualAccum = 0
	trackConn(RunService.RenderStepped:Connect(function(dt)
		if not main.Visible or collapsed then
			return
		end
		elapsed += dt
		visualAccum += dt
		if visualAccum < 0.05 then
			return
		end
		local stepDt = visualAccum
		visualAccum = 0

		for _, flake in ipairs(flakes) do
			flake.y += flake.speed * stepDt
			if flake.y > 1.06 then
				flake.y = -0.06
				flake.x = rng:NextNumber(0.03, 0.97)
			end
			local swayX = math.sin(elapsed * flake.swayFreq + flake.phase) * flake.swayAmp
			flake.label.Position = UDim2.fromScale(flake.x + swayX, flake.y)
		end

		for _, bulb in ipairs(bulbs) do
			local wave = (math.sin(elapsed * 3.4 + bulb.phase) + 1) * 0.5
			bulb.glow.BackgroundTransparency = 0.55 + (1 - wave) * 0.36
			bulb.core.BackgroundTransparency = 0.05 + (1 - wave) * 0.3
		end
	end))

	return {
		screenGui = screenGui,
		main = main,
		toggleBtn = toggleBtn,
		knob = knob,
		statusLabel = statusLabel,
	}
end

local ui = createChristmasGui()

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

local function canFarmThisRound(): (boolean, string)
	local myRole, isDead = getMyRoleAndDead()

	if isDead then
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

local function resetForNewMap()
	table.clear(roundRolesCache)
	table.clear(collectedCoinIds)
	bagFullByRemote = false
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
			trackConn(coinsStartedEvent.OnClientEvent:Connect(function()
				table.clear(collectedCoinIds)
				bagFullByRemote = false
			end))
		end

		local coinCollectedEvent = gameplayFolder:FindFirstChild("CoinCollected")
		if coinCollectedEvent and coinCollectedEvent:IsA("RemoteEvent") then
			trackConn(coinCollectedEvent.OnClientEvent:Connect(function(bagOrCoinId, currentCoins, maxCoins)
				if type(currentCoins) == "number" and type(maxCoins) == "number" then
					if maxCoins <= currentCoins then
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

trackConn(Players.PlayerRemoving:Connect(function(p)
	if p then
		roundRolesCache[p.Name] = nil
	end
end))

-- ==================== Кэш монет (CollectionService + CoinContainer) ====================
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

trackConn(workspace.ChildAdded:Connect(function(child)
	if child:FindFirstChild("CoinContainer") then
		refreshCoinContainers()
	end
end))

trackConn(workspace.ChildRemoved:Connect(function()
	refreshCoinContainers()
end))

refreshCoinContainers()

local function isValidCoinVisual(part: Instance?): boolean
	if not part or not part:IsA("BasePart") then
		return false
	end
	if not part.Parent or not part:IsDescendantOf(workspace) then
		return false
	end
	if part:GetAttribute("Delete") == true or part:GetAttribute("Collected") == true then
		return false
	end
	local coinId = part:GetAttribute("CoinID")
	if coinId ~= nil and collectedCoinIds[tostring(coinId)] then
		return false
	end
	if part.Transparency >= 0.99 then
		return false
	end
	return true
end

local function isCoinStillAvailable(coinPart: BasePart?): boolean
	return isValidCoinVisual(coinPart)
end

local function considerCoinCandidate(
	part: Instance?,
	rootPos: Vector3,
	seen: { [BasePart]: boolean },
	bestCluster: { part: BasePart?, dist: number },
	bestAny: { part: BasePart?, dist: number }
)
	if not isCoinStillAvailable(part :: BasePart?) then
		return
	end
	local basePart = part :: BasePart
	if seen[basePart] then
		return
	end
	seen[basePart] = true

	local dist = (basePart.Position - rootPos).Magnitude
	if dist < bestAny.dist then
		bestAny.dist = dist
		bestAny.part = basePart
	end
	if dist <= CONFIG.ClusterRadius and dist < bestCluster.dist then
		bestCluster.dist = dist
		bestCluster.part = basePart
	end
end

local function pickNextTarget(rootPos: Vector3): BasePart?
	if os.clock() - lastContainerScan >= CONFIG.CoinScanInterval then
		refreshCoinContainers()
	end

	local seen: { [BasePart]: boolean } = {}
	local bestCluster = { part = nil :: BasePart?, dist = math.huge }
	local bestAny = { part = nil :: BasePart?, dist = math.huge }

	for _, tagged in ipairs(CollectionService:GetTagged("CoinVisual")) do
		considerCoinCandidate(tagged, rootPos, seen, bestCluster, bestAny)
	end

	for _, container in ipairs(cachedCoinContainers) do
		if container.Parent then
			for _, coinServer in ipairs(container:GetChildren()) do
				if coinServer.Name == "Coin_Server" then
					considerCoinCandidate(coinServer:FindFirstChild("CoinVisual"), rootPos, seen, bestCluster, bestAny)
				end
			end
		end
	end

	return bestCluster.part or bestAny.part
end

-- ==================== Bag & Fountain Anchor Helpers ====================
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
	return bagFullByRemote
end

local function getFeetOffset(character: Model, root: BasePart): number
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

local function getForefootForwardOffset(character: Model): number
	local leftFoot = character:FindFirstChild("LeftFoot")
	local rightFoot = character:FindFirstChild("RightFoot")
	local footDepth = 0
	if leftFoot and leftFoot:IsA("BasePart") then
		footDepth = math.max(footDepth, leftFoot.Size.Z)
	end
	if rightFoot and rightFoot:IsA("BasePart") then
		footDepth = math.max(footDepth, rightFoot.Size.Z)
	end
	if footDepth > 0 then
		return (footDepth * 0.5) + (CONFIG.ForefootOffset * 0.35)
	end
	return CONFIG.ForefootOffset
end

local function getCoinForefootContactCFrame(character: Model, root: BasePart, coinPart: BasePart): CFrame
	local feetOffset = getFeetOffset(character, root)
	local topOfCoinY = coinPart.Position.Y + (coinPart.Size.Y * 0.5) - CONFIG.FootContactInset
	local flatDir = Vector3.new(coinPart.Position.X - root.Position.X, 0, coinPart.Position.Z - root.Position.Z)
	local forwardDir = if flatDir.Magnitude > 1e-4 then flatDir.Unit else Vector3.new(0, 0, -1)

	local forefootReach = getForefootForwardOffset(character)
	local footContactPos = coinPart.Position - (forwardDir * forefootReach)
	local rootPos = Vector3.new(footContactPos.X, topOfCoinY + feetOffset, footContactPos.Z)

	return CFrame.lookAt(rootPos, Vector3.new(coinPart.Position.X, rootPos.Y, coinPart.Position.Z))
end

local function fireCoinTouchIfAvailable(character: Model, coinPart: BasePart)
	if typeof(firetouchinterest) ~= "function" then
		return
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return
	end
	pcall(function()
		firetouchinterest(root, coinPart, 0)
		firetouchinterest(root, coinPart, 1)
	end)
end

local function colorDistance(a: Color3, b: Color3): number
	local dr = a.R - b.R
	local dg = a.G - b.G
	local db = a.B - b.B
	return math.sqrt(dr * dr + dg * dg + db * db)
end

local function findFountainIceAnchor(origin: Vector3): CFrame?
	local bestPart: BasePart? = nil
	local bestScore = math.huge

	for _, obj in ipairs(workspace:GetDescendants()) do
		if obj:IsA("BasePart") and obj.Name == "Block" and obj.Material == Enum.Material.Ice then
			local transpDiff = math.abs(obj.Transparency - CONFIG.FountainTransparency)
			local colDiff = colorDistance(obj.Color, CONFIG.FountainColor)
			if transpDiff <= 0.12 and colDiff <= 0.25 then
				local dist = (obj.Position - origin).Magnitude
				local score = dist + colDiff * 20
				if score < bestScore then
					bestScore = score
					bestPart = obj
				end
			end
		end
	end

	if bestPart then
		local topY = bestPart.Position.Y + (bestPart.Size.Y * 0.5) + 3.0
		return CFrame.new(bestPart.Position.X, topY, bestPart.Position.Z)
	end
	return nil
end

local function setManualControlsLocked(locked: boolean)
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
				ContextActionService:BindActionAtPriority(
					"WinterFarmBlockJump",
					function()
						return Enum.ContextActionResult.Sink
					end,
					false,
					Enum.ContextActionPriority.High.Value + 50,
					Enum.PlayerActions.CharacterJump
				)
			end)
			pcall(function()
				ContextActionService:BindActionAtPriority(
					"WinterFarmBlockMove",
					function()
						return Enum.ContextActionResult.Sink
					end,
					false,
					Enum.ContextActionPriority.High.Value + 50,
					Enum.PlayerActions.CharacterForward,
					Enum.PlayerActions.CharacterBackward,
					Enum.PlayerActions.CharacterLeft,
					Enum.PlayerActions.CharacterRight
				)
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
			end)
			pcall(function()
				ContextActionService:UnbindAction("WinterFarmBlockMove")
			end)
		end

		if humanoid then
			humanoid.AutoRotate = true
			humanoid.WalkSpeed = savedHumanoidState.walkSpeed > 0 and savedHumanoidState.walkSpeed or CONFIG.DefaultFarmSpeed
			humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
			humanoid.UseJumpPower = savedHumanoidState.useJumpPower
			if savedHumanoidState.useJumpPower then
				humanoid.JumpPower = savedHumanoidState.jumpPower > 0 and savedHumanoidState.jumpPower or 50
			else
				humanoid.JumpHeight = savedHumanoidState.jumpHeight > 0 and savedHumanoidState.jumpHeight or 7.2
			end
		end
	end
end

local function lockCharacterOrientation(character: Model, humanoid: Humanoid, locked: boolean)
	humanoid.AutoRotate = not locked
	if locked then
		humanoid.WalkSpeed = 0
		humanoid.JumpPower = 0
		humanoid.JumpHeight = 0
		humanoid:Move(Vector3.zero, false)
	end
	for _, desc in ipairs(character:GetDescendants()) do
		if desc:IsA("BasePart") then
			desc.AssemblyLinearVelocity = Vector3.zero
			desc.AssemblyAngularVelocity = Vector3.zero
		end
	end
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
	lockCharacterOrientation(char, humanoid, true)
	humanoid.PlatformStand = false
	root.Anchored = false
	char:PivotTo(targetCf)
	lockCharacterOrientation(char, humanoid, true)
end

local function getCycleCooldown(): number
	cycleIndex += 1
	if CONFIG.AlternateCooldown and CONFIG.TeleportDelay <= 1.0 then
		return if (cycleIndex % 2 == 0) then 0.8 else CONFIG.SecondaryCooldown
	end
	return CONFIG.TeleportDelay
end

local function setToggleVisual(state: boolean)
	if not ui or not ui.toggleBtn or not ui.knob then
		return
	end
	TweenService:Create(ui.toggleBtn, TweenInfo.new(0.18), {
		BackgroundColor3 = state and Color3.fromRGB(46, 185, 115) or Color3.fromRGB(54, 70, 82),
	}):Play()
	TweenService:Create(ui.knob, TweenInfo.new(0.18), {
		Position = state and UDim2.fromOffset(31, 3) or UDim2.fromOffset(3, 3),
	}):Play()
end

local function releaseCharacterIfIdle()
	setManualControlsLocked(false)
end

local function stopFarming(reason: string?)
	farmingEnabled = false
	farmThread = nil
	setToggleVisual(false)
	setManualControlsLocked(false)

	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
	end
	if ui and ui.statusLabel then
		ui.statusLabel.Text = reason or "Status: Stopped"
	end
end

local function waitWithRoundChecks(duration: number, char: Model, humanoid: Humanoid): boolean
	local waited = 0
	while farmingEnabled and waited < duration do
		if isBagFull() then
			releaseCharacterIfIdle()
			if ui and ui.statusLabel then
				ui.statusLabel.Text = "Status: Bag FULL — waiting next round 🎒"
			end
			return false
		end
		local ok, reason = canFarmThisRound()
		if not ok then
			releaseCharacterIfIdle()
			if ui and ui.statusLabel then
				ui.statusLabel.Text = reason
			end
			return false
		end
		local step = math.min(0.1, duration - waited)
		task.wait(step)
		waited += step
		if farmingEnabled and char.Parent and humanoid.Health > 0 then
			setManualControlsLocked(true)
			lockCharacterOrientation(char, humanoid, true)
		end
	end
	return farmingEnabled
end

local function returnToAnchorNow(anchorCf: CFrame, reason: string?)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	if char and root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 then
		teleportFeetToFrame(anchorCf, nil)
	end
	if reason and ui and ui.statusLabel then
		ui.statusLabel.Text = reason
	end
end

local function runFountainTeleportLoop()
	while farmingEnabled do
		local roundOk, roundReason = canFarmThisRound()
		if not roundOk then
			releaseCharacterIfIdle()
			if ui and ui.statusLabel then
				ui.statusLabel.Text = roundReason
			end
			task.wait(0.5)
			continue
		end

		if isBagFull() then
			releaseCharacterIfIdle()
			if ui and ui.statusLabel then
				ui.statusLabel.Text = "Status: Bag FULL — waiting next round 🎒"
			end
			task.wait(0.75)
			continue
		end

		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local humanoid = char and char:FindFirstChildOfClass("Humanoid")
		if not (char and root and root:IsA("BasePart") and humanoid and humanoid.Health > 0) then
			task.wait(0.5)
			continue
		end

		setManualControlsLocked(true)

		if not fountainAnchorCFrame then
			fountainAnchorCFrame = findFountainIceAnchor(root.Position)
		end
		if not fountainAnchorCFrame then
			if ui and ui.statusLabel then
				ui.statusLabel.Text = "Status: Fountain Ice Block not found"
			end
			task.wait(0.5)
			continue
		end
		local anchorCf = fountainAnchorCFrame :: CFrame

		local target = pickNextTarget(root.Position)
		if not isCoinStillAvailable(target) then
			returnToAnchorNow(anchorCf, "Status: At Anchor — waiting CoinVisual...")
			waitWithRoundChecks(math.max(CONFIG.FountainScanDelay, 0.5), char, humanoid)
			continue
		end

		local coinPart = target :: BasePart
		local coinFeetCf = getCoinForefootContactCFrame(char, root, coinPart)
		local cooldown = getCycleCooldown()

		if ui and ui.statusLabel then
			ui.statusLabel.Text = ("Status: Forefoot Touch → Wait %.1fs"):format(cooldown)
		end
		teleportFeetToFrame(coinFeetCf, coinPart.Position)
		fireCoinTouchIfAvailable(char, coinPart)

		local cooldownOk = waitWithRoundChecks(cooldown, char, humanoid)
		returnToAnchorNow(
			anchorCf,
			cooldownOk and "Status: Returned to Anchor — cooldown..." or "Status: Returned to Anchor (paused)"
		)

		if not farmingEnabled then
			setManualControlsLocked(false)
			return
		end
		if not cooldownOk then
			task.wait(0.5)
			continue
		end

		if CONFIG.FountainScanDelay > 0 then
			refreshCoinContainers()
			waitWithRoundChecks(CONFIG.FountainScanDelay, char, humanoid)
		end
	end

	setManualControlsLocked(false)
end

if ui and ui.toggleBtn then
	trackConn(ui.toggleBtn.MouseButton1Click:Connect(function()
		if farmingEnabled then
			stopFarming("Status: Stopped by user")
			return
		end

		farmingEnabled = true
		cycleIndex = 0
		setToggleVisual(true)
		setManualControlsLocked(true)

		local roundOk, roundReason = canFarmThisRound()
		if ui and ui.statusLabel then
			if roundOk then
				ui.statusLabel.Text = roundReason
			else
				ui.statusLabel.Text = "Status: Armed — " .. roundReason:gsub("^Status:%s*", "")
			end
		end

		if not farmThread then
			farmThread = task.spawn(runFountainTeleportLoop)
		end
	end))
end

trackConn(player.CharacterAdded:Connect(function()
	fountainAnchorCFrame = nil
	controlsLocked = false
	destroyFlyMovers()
	if flyEnabled then
		task.wait(0.4)
		setFlyEnabled(true)
	end
	if farmingEnabled then
		task.wait(0.6)
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if farmingEnabled and root and root:IsA("BasePart") then
			setManualControlsLocked(true)
			fountainAnchorCFrame = findFountainIceAnchor(root.Position)
		end
	end
end))

if CONFIG.AntiKickEnabled then
	stopAdvancedAntiKick = createAdvancedAntiKick(player, trackConn, function()
		return stateHolder.__WinterFountainFarmCleanup ~= nil
	end)
end

stateHolder.__WinterFountainFarmCleanup = function()
	farmingEnabled = false
	farmThread = nil
	noClipWallsCeilingEnabled = false
	flyEnabled = false
	restoreNoClipParts()
	destroyFlyMovers()
	setManualControlsLocked(false)
	if stopAdvancedAntiKick then
		pcall(stopAdvancedAntiKick)
		stopAdvancedAntiKick = nil
	end
	for _, conn in ipairs(connections) do
		conn:Disconnect()
	end
	table.clear(connections)
	if ui and ui.screenGui then
		ui.screenGui:Destroy()
	end
end
