local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local UIS = game:GetService("UserInputService")

local function SafeCall(fn, ...)
	if type(fn) ~= "function" then
		return false, nil
	end
	return pcall(fn, ...)
end

local function SafeGetService(name)
	local ok, svc = pcall(function()
		return game:GetService(name)
	end)
	return ok and svc or nil
end

TweenService = TweenService or SafeGetService("TweenService")
Players = Players or SafeGetService("Players")
RunService = RunService or SafeGetService("RunService")
ReplicatedStorage = ReplicatedStorage or SafeGetService("ReplicatedStorage")
Workspace = Workspace or SafeGetService("Workspace")
UIS = UIS or SafeGetService("UserInputService")

if not Players then
	return
end

local Player = Players.LocalPlayer
if not Player then
	pcall(function()
		Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
		Player = Players.LocalPlayer
	end)
end
if not Player then
	return
end

local PlayerGui = Player:FindFirstChildOfClass("PlayerGui") or Player:FindFirstChild("PlayerGui")
if not PlayerGui then
	pcall(function()
		PlayerGui = Player:WaitForChild("PlayerGui", 10)
	end)
end
if not PlayerGui then
	return
end

pcall(function()
	local LoadingGui = Instance.new("ScreenGui")
	LoadingGui.Name = "MM2LoadingScreen"
	LoadingGui.ResetOnSpawn = false
	LoadingGui.IgnoreGuiInset = true
	LoadingGui.DisplayOrder = 1000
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

	local TrackCorner = Instance.new("UICorner")
	TrackCorner.CornerRadius = UDim.new(1, 0)
	TrackCorner.Parent = Track

	local Fill = Instance.new("Frame")
	Fill.Size = UDim2.new(0.01, 0, 1, 0)
	Fill.BackgroundColor3 = Color3.fromRGB(160, 25, 45)
	Fill.BorderSizePixel = 0
	Fill.Parent = Track

	local FillCorner = Instance.new("UICorner")
	FillCorner.CornerRadius = UDim.new(1, 0)
	FillCorner.Parent = Fill

	local fillTween = nil
	if TweenService then
		local okT, tw = pcall(function()
			return TweenService:Create(
				Fill,
				TweenInfo.new(2, Enum.EasingStyle.Linear),
				{Size = UDim2.new(1, 0, 1, 0)}
			)
		end)
		if okT and tw then
			fillTween = tw
			pcall(function()
				fillTween:Play()
			end)
		end
	end

	local percentThread = task.spawn(function()
		for i = 1, 100 do
			if not LoadingGui or not LoadingGui.Parent then
				break
			end
			pcall(function()
				Percent.Text = i .. "%"
			end)
			task.wait(0.02)
		end
	end)

	if fillTween then
		pcall(function()
			fillTween.Completed:Wait()
		end)
	else
		task.wait(1)
	end

	pcall(task.cancel, percentThread)

	if TweenService and Background and Background.Parent then
		local okF, fade = pcall(function()
			return TweenService:Create(
				Background,
				TweenInfo.new(0.25),
				{BackgroundTransparency = 1}
			)
		end)
		if okF and fade then
			pcall(function()
				fade:Play()
				fade.Completed:Wait()
			end)
		end
	end

	if LoadingGui and LoadingGui.Parent then
		LoadingGui:Destroy()
	end
end)

pcall(function()
	local Old = PlayerGui:FindFirstChild("MM2UltimateUI")
	if Old then
		Old:Destroy()
	end
end)

local GUI
local Connections = {}
local Threads = {}
local Alive = true
local ActiveESPObjects = {}
local RoundRolesCache = {}
local HeroPlayers = {}
local TrackedDrops = {}

local function Connect(signal, callback)
	if not signal or type(callback) ~= "function" then
		return nil
	end
	local ok, connection = pcall(function()
		return signal:Connect(function(...)
			if not Alive then return end
			pcall(callback, ...)
		end)
	end)
	if ok and connection then
		table.insert(Connections, connection)
		return connection
	end
	return nil
end

local function TrackThread(thread)
	if thread then
		table.insert(Threads, thread)
	end
	return thread
end

local function SpawnTracked(fn)
	if type(fn) ~= "function" then return nil end
	local ok, th = pcall(function()
		return task.spawn(function()
			pcall(fn)
		end)
	end)
	return ok and TrackThread(th) or nil
end

local function DelayTracked(delaySeconds, fn)
	if type(fn) ~= "function" then return nil end
	local d = tonumber(delaySeconds) or 0
	local ok, th = pcall(function()
		return task.delay(d, function()
			pcall(fn)
		end)
	end)
	return ok and TrackThread(th) or nil
end

local function SafeTween(instance, tweenInfo, props)
	if not TweenService or not instance or not instance.Parent then
		return
	end
	pcall(function()
		local tw = TweenService:Create(instance, tweenInfo, props)
		if tw then
			tw:Play()
		end
	end)
end

local function GetCharAndParts(p)
	p = p or Player
	if not p then return nil, nil, nil end
	local char = p.Character
	if not char or not char.Parent then return nil, nil, nil end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not (hrp and hrp:IsA("BasePart")) then
		hrp = char:FindFirstChildWhichIsA("BasePart")
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	return char, hrp, hum
end

local function FindGunDrop()
	if not Workspace then return nil end
	local ok, res = pcall(function()
		for _, obj in ipairs(Workspace:GetDescendants()) do
			if obj.Name == "GunDrop" and obj:IsA("BasePart") and obj.Parent then
				return obj
			end
		end
		return nil
	end)
	return ok and res or nil
end

local Colors = {
	Red = Color3.fromRGB(220, 45, 55),
	Blue = Color3.fromRGB(45, 115, 230),
	Green = Color3.fromRGB(50, 190, 105),
	Yellow = Color3.fromRGB(235, 195, 45),
	Purple = Color3.fromRGB(145, 75, 220),
	Pink = Color3.fromRGB(230, 90, 165),
	Orange = Color3.fromRGB(235, 125, 45),
	Cyan = Color3.fromRGB(55, 190, 220),
}

local ColorNames = {
	"Red", "Blue", "Green", "Yellow", "Purple", "Pink", "Orange", "Cyan", "Rainbow"
}

local ColorValues = {
	["Red"] = Colors.Red,
	["Blue"] = Colors.Blue,
	["Green"] = Colors.Green,
	["Yellow"] = Colors.Yellow,
	["Purple"] = Colors.Purple,
	["Pink"] = Colors.Pink,
	["Orange"] = Colors.Orange,
	["Cyan"] = Colors.Cyan,
}

local ThemeColors = {
	["Red"] = Color3.fromRGB(65, 25, 30),
	["Blue"] = Color3.fromRGB(23, 38, 65),
	["Green"] = Color3.fromRGB(24, 53, 39),
	["Yellow"] = Color3.fromRGB(60, 52, 25),
	["Purple"] = Color3.fromRGB(46, 30, 65),
	["Pink"] = Color3.fromRGB(65, 30, 48),
	["Orange"] = Color3.fromRGB(65, 40, 24),
	["Cyan"] = Color3.fromRGB(25, 52, 62),
}

local Accent = Colors.Red
local OutlineColor = Colors.Red

local RainbowOutline = false
local RainbowTheme = false

local ToggleRecords = {}
local AccordionRecords = {}
local ActionButtonRecords = {}

local ESP_Settings = {
	Sheriff = false,
	Murderer = false,
	Innocent = false,
	Hero = false
}

local AimbotSettings = {
	Enabled = false
}

local ShootButtonSettings = {
	Enabled = false
}

local AutoGrabSettings = {
	Enabled = false
}

local MurdererCombatSettings = {
	KillAllButtonEnabled = false,
	KillAllTriggered = false
}

local BASE_SPEED = 16
local MIN_SPEED = 1
local MAX_SPEED = 60

local MIN_FARM_SPEED = 1
local MAX_FARM_SPEED = 45
local UNDERGROUND_Y_OFFSET = -2.2

local DEFAULT_JUMP_POWER = 50
local DEFAULT_JUMP_HEIGHT = 7.2
local savedJumpState = nil

local FarmingSettings = {
	AutoFarmCoin = false,
	UndergroundMode = false,
	FarmSpeed = BASE_SPEED,
	FlingMurdererWhenFullBag = false,
	ShootMurdererWhenFullBag = false,
	KillAllWhenFullBag = false
}

local TrollSettings = {
	TargetPlayer = nil,
	Speed = BASE_SPEED,
	EvilSpeed = BASE_SPEED,
	SmileEnabled = false,
	EvilSmileEnabled = false
}

local FlingActionState = {
	Active = false,
	Mode = nil,
	AnchorCFrame = nil,
	StartedAt = 0,
	Phase = 0
}

GUI = Instance.new("ScreenGui")
GUI.Name = "MM2UltimateUI"
GUI.ResetOnSpawn = false
GUI.IgnoreGuiInset = true
GUI.DisplayOrder = 999
GUI.Parent = PlayerGui

local function CaptureJumpState(hum)
	if not hum or savedJumpState then return end
	pcall(function()
		savedJumpState = {
			UseJumpPower = hum.UseJumpPower,
			JumpPower = (type(hum.JumpPower) == "number" and hum.JumpPower > 0) and hum.JumpPower or DEFAULT_JUMP_POWER,
			JumpHeight = (type(hum.JumpHeight) == "number" and hum.JumpHeight > 0) and hum.JumpHeight or DEFAULT_JUMP_HEIGHT
		}
	end)
end

local function RestoreJumpState(hum)
	if not hum then return end
	local state = savedJumpState
	savedJumpState = nil

	if state then
		pcall(function()
			hum.UseJumpPower = state.UseJumpPower
			hum.JumpPower = state.JumpPower
			hum.JumpHeight = state.JumpHeight
		end)
	else
		pcall(function()
			hum.JumpPower = DEFAULT_JUMP_POWER
			hum.JumpHeight = DEFAULT_JUMP_HEIGHT
		end)
	end

	pcall(function()
		local touchGui = PlayerGui and PlayerGui:FindFirstChild("TouchGui")
		if touchGui and touchGui:IsA("ScreenGui") then
			touchGui.Enabled = true
			local touchControlFrame = touchGui:FindFirstChild("TouchControlFrame")
			local jumpButton = touchControlFrame and touchControlFrame:FindFirstChild("JumpButton")
			if jumpButton and jumpButton:IsA("GuiButton") and not jumpButton.Visible then
				jumpButton.Visible = true
			end
		end
	end)
end

local function RemoveESP(p)
	if not p then return end
	if ActiveESPObjects[p] then
		pcall(function()
			if ActiveESPObjects[p].Highlight then ActiveESPObjects[p].Highlight:Destroy() end
		end)
		pcall(function()
			if ActiveESPObjects[p].Billboard then ActiveESPObjects[p].Billboard:Destroy() end
		end)
		ActiveESPObjects[p] = nil
	end
end

local function ClearAllESP()
	for p, _ in pairs(ActiveESPObjects) do
		RemoveESP(p)
	end
	if not Players then return end
	pcall(function()
		for _, p in ipairs(Players:GetPlayers()) do
			local char = p and p.Character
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
	end)
end

local function ResetForNewMap()
	table.clear(RoundRolesCache)
	table.clear(HeroPlayers)
	table.clear(TrackedDrops)
	ClearAllESP()
end

local function New(class, properties, parent)
	local ok, obj = pcall(function()
		local inst = Instance.new(class)
		if type(properties) == "table" then
			for key, value in pairs(properties) do
				pcall(function()
					inst[key] = value
				end)
			end
		end
		if parent then
			inst.Parent = parent
		end
		return inst
	end)
	return ok and obj or nil
end

local function Corner(parent, radius)
	if not parent then return end
	New("UICorner", {CornerRadius = UDim.new(0, radius)}, parent)
end

local function Stroke(parent, color, thickness)
	if not parent then return nil end
	return New("UIStroke", {
		Color = color,
		Thickness = thickness,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	}, parent)
end

local function CmToPx(cm)
	return math.floor(((tonumber(cm) or 0) * 37.7952755906) + 0.5)
end

local DRAG_THRESHOLD_PX = 8

local function MakeDraggableActionButton(button, onShortClick)
	if not button or not UIS then return end
	pcall(function()
		button.Active = true
		button.Draggable = false
	end)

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
			if not isDragging and delta.Magnitude >= DRAG_THRESHOLD_PX then
				isDragging = true
			end

			if isDragging and buttonStartPos then
				pcall(function()
					button.Position = UDim2.new(
						buttonStartPos.X.Scale,
						buttonStartPos.X.Offset + delta.X,
						buttonStartPos.Y.Scale,
						buttonStartPos.Y.Offset + delta.Y
					)
				end)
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

		if not wasDragging and type(onShortClick) == "function" then
			onShortClick()
		end
	end)
end

local Crosshair = New("Frame", {
	Size = UDim2.fromOffset(8, 8),
	Position = UDim2.new(0.5, -4, 0.5, -4),
	BackgroundColor3 = Color3.fromRGB(220, 45, 55),
	BorderSizePixel = 0,
	Visible = false,
	ZIndex = 1000
}, GUI)
Corner(Crosshair, 50)

local StopCoinFarmFlight
local StopManualKillAll
local ShootAtMurderer
local StopTargetedFling

local function Cleanup()
	if not Alive then return end
	Alive = false
	FarmingSettings.AutoFarmCoin = false
	FarmingSettings.FlingMurdererWhenFullBag = false
	FarmingSettings.ShootMurdererWhenFullBag = false
	FarmingSettings.KillAllWhenFullBag = false
	MurdererCombatSettings.KillAllButtonEnabled = false
	MurdererCombatSettings.KillAllTriggered = false
	savedJumpState = nil

	if type(StopTargetedFling) == "function" then
		pcall(StopTargetedFling)
	end

	if type(StopManualKillAll) == "function" then
		pcall(StopManualKillAll)
	end

	if type(StopCoinFarmFlight) == "function" then
		pcall(StopCoinFarmFlight)
	end

	if Crosshair then
		pcall(function() Crosshair.Visible = false end)
	end

	for _, thread in ipairs(Threads) do
		if thread then
			pcall(function()
				if coroutine.status(thread) ~= "dead" then
					task.cancel(thread)
				end
			end)
		end
	end
	table.clear(Threads)

	for _, connection in ipairs(Connections) do
		if connection then
			pcall(function()
				if connection.Connected then
					connection:Disconnect()
				end
			end)
		end
	end
	table.clear(Connections)

	pcall(ClearAllESP)

	if GUI then
		pcall(function()
			GUI:Destroy()
		end)
	end
end

local ShootButton = New("TextButton", {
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
}, GUI)
Corner(ShootButton, 10)
Stroke(ShootButton, Color3.fromRGB(220, 45, 55), 3.5)

local killAllBtnW = CmToPx(5)
local killAllBtnH = CmToPx(3)

local KillAllActionButton = New("TextButton", {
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
}, GUI)
Corner(KillAllActionButton, 10)
Stroke(KillAllActionButton, Color3.fromRGB(220, 45, 55), 3.5)

local Main = New("Frame", {
	Name = "MainWindow",
	Size = UDim2.fromOffset(480, 390),
	Position = UDim2.new(0.5, -240, 0.5, -195),
	BackgroundColor3 = Color3.fromRGB(24, 24, 28),
	BackgroundTransparency = 0,
	BorderSizePixel = 0
}, GUI)

Corner(Main, 14)
local MainStroke = Stroke(Main, OutlineColor, 2.5)

local Header = New("Frame", {
	Size = UDim2.new(1, 0, 0, 54),
	BackgroundColor3 = Color3.fromRGB(17, 17, 20),
	BackgroundTransparency = 0,
	BorderSizePixel = 0,
	ZIndex = 5
}, Main)

Corner(Header, 14)

local HeaderCover = New("Frame", {
	Size = UDim2.new(1, 0, 0, 14),
	Position = UDim2.new(0, 0, 1, -14),
	BackgroundColor3 = Header and Header.BackgroundColor3 or Color3.fromRGB(17, 17, 20),
	BorderSizePixel = 0,
	ZIndex = 5
}, Header)

local TitleLabel = New("TextLabel", {
	Size = UDim2.new(1, -150, 1, 0),
	Position = UDim2.fromOffset(16, 0),
	BackgroundTransparency = 1,
	Text = "MM2 Ultimate Hub",
	TextColor3 = Color3.new(1, 1, 1),
	TextSize = 19,
	Font = Enum.Font.GothamBold,
	TextXAlignment = Enum.TextXAlignment.Left,
	ZIndex = 6
}, Header)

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
	}, Header)
	Corner(button, 9)
	return button
end

local MinimizeButton = HeaderButton("−", -126)
local SettingsButton = HeaderButton("⚙", -84)
local CloseButton = HeaderButton("×", -42, Color3.fromRGB(255, 90, 90))

local Body = New("Frame", {
	Name = "Body",
	Position = UDim2.fromOffset(0, 54),
	Size = UDim2.new(1, 0, 1, -54),
	BackgroundColor3 = Main and Main.BackgroundColor3 or Color3.fromRGB(24, 24, 28),
	BackgroundTransparency = 0,
	BorderSizePixel = 0
}, Main)

local Sidebar = New("ScrollingFrame", {
	Size = UDim2.new(0, 130, 1, 0),
	BackgroundColor3 = Color3.fromRGB(19, 19, 23),
	BackgroundTransparency = 0,
	BorderSizePixel = 0,
	ScrollBarThickness = 3,
	CanvasSize = UDim2.new(0, 0, 0, 370)
}, Body)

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
	}, Sidebar)
	Corner(btn, 9)
	return btn
end

local FarmingTab = SidebarButton("Farming", 16)
local EspTab = SidebarButton("ESP", 64)
local SheriffTab = SidebarButton("Sheriff", 112)
local MurdererTab = SidebarButton("Murderer", 160)
local TrollTab = SidebarButton("Troll", 208)
local FlingTab = SidebarButton("Fling", 256)
local SpawnGodlyTab = SidebarButton("Spawn Godly", 304)

local Content = New("Frame", {
	Position = UDim2.fromOffset(130, 0),
	Size = UDim2.new(1, -130, 1, 0),
	BackgroundTransparency = 1
}, Body)

local function Page(name)
	return New("ScrollingFrame", {
		Name = name,
		Size = UDim2.new(1, -16, 1, -16),
		Position = UDim2.fromOffset(8, 8),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = Accent,
		CanvasSize = UDim2.new(0, 0, 0, 0),
		Visible = false,
		CanvasPosition = Vector2.new(0, 0)
	}, Content)
end

local FarmingPage = Page("FarmingPage")
local EspPage = Page("ESP")
local SheriffPage = Page("SheriffPage")
local MurdererPage = Page("MurdererPage")
local TrollPage = Page("TrollPage")
local FlingPage = Page("FlingPage")
local SpawnGodlyPage = Page("SpawnGodlyPage")
local SettingsPage = Page("Settings")
if FarmingPage then
	pcall(function() FarmingPage.Visible = true end)
end

local function AddLayout(page)
	if not page then return nil end
	local layout = New("UIListLayout", {
		Padding = UDim.new(0, 12),
		SortOrder = Enum.SortOrder.LayoutOrder
	}, page)
	if layout then
		Connect(layout:GetPropertyChangedSignal("AbsoluteContentSize"), function()
			pcall(function()
				page.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y + 16)
			end)
		end)
	end
	return layout
end

local FarmingLayout = AddLayout(FarmingPage)
local EspLayout = AddLayout(EspPage)
local SheriffLayout = AddLayout(SheriffPage)
local MurdererLayout = AddLayout(MurdererPage)
local TrollLayout = AddLayout(TrollPage)
local FlingLayout = AddLayout(FlingPage)
local SpawnGodlyLayout = AddLayout(SpawnGodlyPage)
local SettingsLayout = AddLayout(SettingsPage)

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
	local btnStroke = Stroke(btn, Accent, 1.8)

	if btn and btnStroke then
		table.insert(ActionButtonRecords, {
			Button = btn,
			Stroke = btnStroke
		})
	end

	if btn then
		Connect(btn.Activated, function()
			if type(callback) == "function" then
				callback()
			end
		end)
	end

	return btn
end

local function UpdateToggleAppearance(record)
	if not record or not record.Button or not record.Stroke then return end
	pcall(function()
		if RainbowTheme then
			record.Button.BackgroundColor3 = record.Enabled and Accent or Color3.fromRGB(0, 0, 0)
		else
			record.Button.BackgroundColor3 = record.Enabled and Accent or Color3.fromRGB(65, 65, 70)
		end
		record.Stroke.Color = Color3.fromRGB(0, 0, 0)
		record.Stroke.Transparency = 0
	end)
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
	table.insert(ToggleRecords, record)

	if button then
		Connect(button.Activated, function()
			enabled = not enabled
			record.Enabled = enabled
			if knob then
				SafeTween(knob, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
					Position = enabled and UDim2.new(1, -25, 0, 3) or UDim2.fromOffset(3, 3)
				})
			end
			UpdateToggleAppearance(record)
			if type(callback) == "function" then
				callback(enabled)
			end
		end)
	end
	return button
end

local UpdateESP
local FindKnifeMurdererTarget
local GetPlayerRole
local RestoreStaticModelState
local UpdateAimbotState

Label(FarmingPage, "FARMING")
Toggle(FarmingPage, "Auto Farm Coin", function(state)
	FarmingSettings.AutoFarmCoin = state
	if not state and type(StopCoinFarmFlight) == "function" then
		pcall(StopCoinFarmFlight)
	end
end)
Toggle(FarmingPage, "Underground Coin Farm", function(state)
	FarmingSettings.UndergroundMode = state
end)
Toggle(FarmingPage, "Fling Murderer (When Full Bag)", function(state)
	FarmingSettings.FlingMurdererWhenFullBag = state
	if not state and type(StopCoinFarmFlight) == "function" then
		pcall(StopCoinFarmFlight)
	end
end)
Toggle(FarmingPage, "Shoot Murderer (When Full Bag)", function(state)
	FarmingSettings.ShootMurdererWhenFullBag = state
end)
Toggle(FarmingPage, "Kill All (When Full Bag)", function(state)
	FarmingSettings.KillAllWhenFullBag = state
	if not state and type(StopCoinFarmFlight) == "function" then
		pcall(StopCoinFarmFlight)
	end
end)

local FarmSpeedSliderFill
do
	local sliderLabel = Label(FarmingPage, "Farm Speed: " .. FarmingSettings.FarmSpeed)

	local sliderFrame = New("Frame", {
		Size = UDim2.new(1, -6, 0, 10),
		BackgroundColor3 = Color3.fromRGB(55, 55, 60),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ClipsDescendants = false
	}, FarmingPage)
	Corner(sliderFrame, 10)

	local initPercent = (FarmingSettings.FarmSpeed - MIN_FARM_SPEED) / (MAX_FARM_SPEED - MIN_FARM_SPEED)

	FarmSpeedSliderFill = New("Frame", {
		Size = UDim2.new(initPercent, 0, 1, 0),
		BackgroundColor3 = Accent,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ZIndex = 2
	}, sliderFrame)
	Corner(FarmSpeedSliderFill, 10)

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
		if not sliderFrame then return end
		local width = sliderFrame.AbsoluteSize.X
		if width <= 0 then return end
		local percent = math.clamp((x - sliderFrame.AbsolutePosition.X) / width, 0, 1)
		local val = math.clamp(math.floor(MIN_FARM_SPEED + (percent * (MAX_FARM_SPEED - MIN_FARM_SPEED))), MIN_FARM_SPEED, MAX_FARM_SPEED)

		SafeTween(FarmSpeedSliderFill, TweenInfo.new(0.08), {Size = UDim2.new(percent, 0, 1, 0)})
		SafeTween(knobFrame, TweenInfo.new(0.08), {Position = UDim2.new(percent, 0, 0.5, 0)})
		if sliderLabel then
			pcall(function() sliderLabel.Text = "Farm Speed: " .. val end)
		end
		FarmingSettings.FarmSpeed = val
	end

	if hitButton then
		Connect(hitButton.InputBegan, function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging = true
				UpdateFarmSpeed(input.Position.X)
			end
		end)
	end

	if UIS then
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
end

Label(EspPage, "ROLE ESP")
Toggle(EspPage, "ESP Murderer", function(state) ESP_Settings.Murderer = state; if type(UpdateESP) == "function" then pcall(UpdateESP) end end)
Toggle(EspPage, "ESP Sheriff", function(state) ESP_Settings.Sheriff = state; if type(UpdateESP) == "function" then pcall(UpdateESP) end end)
Toggle(EspPage, "ESP Innocent", function(state) ESP_Settings.Innocent = state; if type(UpdateESP) == "function" then pcall(UpdateESP) end end)
Toggle(EspPage, "ESP Hero", function(state) ESP_Settings.Hero = state; if type(UpdateESP) == "function" then pcall(UpdateESP) end end)

Label(SheriffPage, "SHERIFF COMBAT")
Toggle(SheriffPage, "AimBot", function(state)
	AimbotSettings.Enabled = state
	if type(UpdateAimbotState) == "function" then
		pcall(UpdateAimbotState, state)
	elseif Crosshair then
		pcall(function() Crosshair.Visible = false end)
	end
end)
Toggle(SheriffPage, "Shoot Murderer button", function(state)
	ShootButtonSettings.Enabled = state
	if ShootButton then
		pcall(function() ShootButton.Visible = state end)
	end
end)
Toggle(SheriffPage, "Auto Grab Gun", function(state) AutoGrabSettings.Enabled = state end)

Label(MurdererPage, "MURDERER COMBAT")
Toggle(MurdererPage, "Kill all button", function(state)
	MurdererCombatSettings.KillAllButtonEnabled = state
	if KillAllActionButton then
		pcall(function() KillAllActionButton.Visible = state end)
	end
	if not state and type(StopManualKillAll) == "function" then
		pcall(StopManualKillAll)
	end
end)

Label(TrollPage, "TROLL ACTIONS")
Toggle(TrollPage, ":)", function(state)
	TrollSettings.SmileEnabled = state
	if not state and not TrollSettings.EvilSmileEnabled and type(RestoreStaticModelState) == "function" then
		pcall(RestoreStaticModelState)
	end
end)
Toggle(TrollPage, ">:)", function(state)
	TrollSettings.EvilSmileEnabled = state
	if not state and not TrollSettings.SmileEnabled and type(RestoreStaticModelState) == "function" then
		pcall(RestoreStaticModelState)
	end
end)

local TrollTargetContainer, TrollTargetHead
local RefreshTrollTargetList
do
	local baseHeight = 48
	local itemHeight = 34
	local spacing = 6
	local defaultItems = 1
	local expandedHeight = baseHeight + (defaultItems * itemHeight) + ((defaultItems - 1) * spacing) + 16

	TrollTargetContainer = New("Frame", {
		Size = UDim2.new(1, -6, 0, baseHeight),
		BackgroundColor3 = Color3.fromRGB(34, 34, 39),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ClipsDescendants = true
	}, TrollPage)
	Corner(TrollTargetContainer, 10)

	TrollTargetHead = New("TextButton", {
		Size = UDim2.new(1, 0, 0, baseHeight),
		BackgroundTransparency = 1,
		Text = "Select Target: Auto (Murderer)     ▼",
		TextColor3 = Color3.new(1, 1, 1),
		TextSize = 15,
		Font = Enum.Font.GothamBold
	}, TrollTargetContainer)

	local listFrame = New("Frame", {
		Position = UDim2.fromOffset(12, baseHeight),
		Size = UDim2.new(1, -24, 0, 0),
		BackgroundTransparency = 1
	}, TrollTargetContainer)

	New("UIListLayout", {
		Padding = UDim.new(0, spacing),
		SortOrder = Enum.SortOrder.LayoutOrder
	}, listFrame)

	local open = false
	if TrollTargetContainer and TrollTargetHead then
		table.insert(AccordionRecords, {Container = TrollTargetContainer, Head = TrollTargetHead})
	end

	local function GetHeaderArrow()
		return open and "     ▲" or "     ▼"
	end

	local function UpdateHeaderText()
		if not TrollTargetHead then return end
		local name = (TrollSettings.TargetPlayer and TrollSettings.TargetPlayer.Name) or "Auto (Murderer)"
		pcall(function()
			TrollTargetHead.Text = "Select Target: " .. name .. GetHeaderArrow()
		end)
	end

	RefreshTrollTargetList = function()
		if not Alive or not listFrame or not Players then return end
		pcall(function()
			for _, child in ipairs(listFrame:GetChildren()) do
				if child:IsA("TextButton") then
					pcall(function() child:Destroy() end)
				end
			end
		end)

		local playersList = {}
		pcall(function() playersList = Players:GetPlayers() end)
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
		if autoBtn then
			Connect(autoBtn.Activated, function()
				TrollSettings.TargetPlayer = nil
				UpdateHeaderText()
			end)
		end
		count = count + 1

		for _, p in ipairs(playersList) do
			if p and p ~= Player then
				local pBtn = New("TextButton", {
					Size = UDim2.new(1, 0, 0, itemHeight),
					BackgroundColor3 = Color3.fromRGB(44, 44, 50),
					BackgroundTransparency = 0,
					Text = tostring(p.Name),
					TextColor3 = Color3.new(1, 1, 1),
					TextSize = 14,
					Font = Enum.Font.GothamMedium,
					BorderSizePixel = 0
				}, listFrame)
				Corner(pBtn, 8)
				if pBtn then
					Connect(pBtn.Activated, function()
						TrollSettings.TargetPlayer = p
						UpdateHeaderText()
					end)
				end
				count = count + 1
			end
		end

		expandedHeight = baseHeight + (count * itemHeight) + ((count - 1) * spacing) + 16
		pcall(function()
			listFrame.Size = UDim2.new(1, -24, 0, math.max(0, expandedHeight - baseHeight - 12))
			if open and TrollTargetContainer then
				TrollTargetContainer.Size = UDim2.new(1, -6, 0, expandedHeight)
			end
		end)
		if open and TrollPage and TrollLayout then
			DelayTracked(0, function()
				if not Alive or not TrollPage or not TrollLayout then return end
				pcall(function()
					TrollPage.CanvasSize = UDim2.new(0, 0, 0, TrollLayout.AbsoluteContentSize.Y + 16)
				end)
			end)
		end
	end

	RefreshTrollTargetList()

	if Players then
		Connect(Players.PlayerAdded, function()
			RefreshTrollTargetList()
		end)

		Connect(Players.PlayerRemoving, function(p)
			if TrollSettings.TargetPlayer == p then
				TrollSettings.TargetPlayer = nil
				UpdateHeaderText()
			end
			RefreshTrollTargetList()
		end)
	end

	if TrollTargetHead then
		Connect(TrollTargetHead.Activated, function()
			open = not open
			if open then RefreshTrollTargetList() end
			local targetHeight = open and expandedHeight or baseHeight

			SafeTween(TrollTargetContainer, TweenInfo.new(0.3, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
				Size = UDim2.new(1, -6, 0, targetHeight)
			})

			UpdateHeaderText()
			if TrollPage and TrollLayout then
				DelayTracked(0, function()
					if not Alive or not TrollPage or not TrollLayout then return end
					pcall(function()
						TrollPage.CanvasSize = UDim2.new(0, 0, 0, TrollLayout.AbsoluteContentSize.Y + 16)
					end)
				end)
			end
		end)
	end
end

local function CreateTrollSpeedSlider(labelText, initialValue, onChanged)
	local sliderLabel = Label(TrollPage, labelText .. ": " .. initialValue)

	local sliderFrame = New("Frame", {
		Size = UDim2.new(1, -6, 0, 10),
		BackgroundColor3 = Color3.fromRGB(55, 55, 60),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ClipsDescendants = false
	}, TrollPage)
	Corner(sliderFrame, 10)

	local initPercent = (initialValue - MIN_SPEED) / (MAX_SPEED - MIN_SPEED)

	local fillFrame = New("Frame", {
		Size = UDim2.new(initPercent, 0, 1, 0),
		BackgroundColor3 = Accent,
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
		if not sliderFrame then return end
		local width = sliderFrame.AbsoluteSize.X
		if width <= 0 then return end
		local percent = math.clamp((x - sliderFrame.AbsolutePosition.X) / width, 0, 1)
		local val = math.clamp(math.floor(MIN_SPEED + (percent * (MAX_SPEED - MIN_SPEED))), MIN_SPEED, MAX_SPEED)

		SafeTween(fillFrame, TweenInfo.new(0.08), {Size = UDim2.new(percent, 0, 1, 0)})
		SafeTween(knobFrame, TweenInfo.new(0.08), {Position = UDim2.new(percent, 0, 0.5, 0)})
		if sliderLabel then
			pcall(function() sliderLabel.Text = labelText .. ": " .. val end)
		end
		if type(onChanged) == "function" then
			pcall(onChanged, val)
		end
	end

	if hitButton then
		Connect(hitButton.InputBegan, function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging = true
				UpdateValue(input.Position.X)
			end
		end)
	end

	if UIS then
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
	end

	return fillFrame
end

local TrollSliderFill = CreateTrollSpeedSlider(":) Speed", BASE_SPEED, function(val)
	TrollSettings.Speed = val
end)

local EvilTrollSliderFill = CreateTrollSpeedSlider(">:) Speed", BASE_SPEED, function(val)
	TrollSettings.EvilSpeed = val
end)

local function StartTargetedFling(mode)
	local char, hrp, hum = GetCharAndParts(Player)
	if not char or not hrp or not hum then return end
	local okHp, hp = pcall(function() return hum.Health end)
	if not okHp or (type(hp) == "number" and hp <= 0) then
		return
	end

	if not FlingActionState.Active then
		pcall(function() FlingActionState.AnchorCFrame = hrp.CFrame end)
	end
	FlingActionState.Active = true
	FlingActionState.Mode = mode
	FlingActionState.StartedAt = os.clock()
	FlingActionState.Phase = 0
	pcall(function()
		hrp.AssemblyAngularVelocity = Vector3.new(35000, 35000, 35000)
	end)
end

Label(FlingPage, "FLING OUT OF MAP")
RectangularActionButton(FlingPage, "Fling Sheriff/Hero", function()
	StartTargetedFling("SheriffHero")
end)
RectangularActionButton(FlingPage, "Fling Murderer", function()
	StartTargetedFling("Murderer")
end)

Label(SettingsPage, "GENERAL SETTINGS")
local TransparencyLabel = Label(SettingsPage, "Window Transparency: 0%")

local Slider = New("Frame", {
	Size = UDim2.new(1, -10, 0, 10),
	BackgroundColor3 = Color3.fromRGB(55, 55, 60),
	BackgroundTransparency = 0,
	BorderSizePixel = 0,
	ClipsDescendants = false
}, SettingsPage)
Corner(Slider, 10)

local SliderFill = New("Frame", {
	Size = UDim2.new(0, 0, 1, 0),
	BackgroundColor3 = Accent,
	BackgroundTransparency = 0,
	BorderSizePixel = 0,
	ZIndex = 2
}, Slider)
Corner(SliderFill, 10)

local SliderKnob = New("Frame", {
	Size = UDim2.fromOffset(20, 20),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0, 0, 0.5, 0),
	BackgroundColor3 = Color3.fromRGB(255, 255, 255),
	BackgroundTransparency = 0,
	BorderSizePixel = 0,
	ZIndex = 4
}, Slider)
Corner(SliderKnob, 50)

local SliderButton = New("TextButton", {
	Size = UDim2.new(1, 0, 0, 34),
	Position = UDim2.new(0, 0, 0.5, -17),
	BackgroundTransparency = 1,
	Text = "",
	Active = true,
	ZIndex = 5
}, Slider)

local draggingSlider = false
local transparencyValue = 0

local function ApplyTransparency()
	local transparency = transparencyValue / 100
	pcall(function()
		if Main then Main.BackgroundTransparency = transparency end
		if Body then Body.BackgroundTransparency = transparency end
		if Sidebar then Sidebar.BackgroundTransparency = transparency end
		if Header then Header.BackgroundTransparency = 0 end
		if HeaderCover then HeaderCover.BackgroundTransparency = 0 end
		if MainStroke then MainStroke.Transparency = 0 end
	end)
end

local function ApplyNormalTheme()
	local background = Color3.fromRGB(24, 24, 28)
	pcall(function()
		if Main then Main.BackgroundColor3 = background end
		if Body then Body.BackgroundColor3 = background end
		if Header then Header.BackgroundColor3 = Color3.fromRGB(17, 17, 20) end
		if HeaderCover and Header then HeaderCover.BackgroundColor3 = Header.BackgroundColor3 end
		if Sidebar then Sidebar.BackgroundColor3 = Color3.fromRGB(19, 19, 23) end
	end)
end

local function UpdateTransparency(x)
	if not Slider then return end
	local width = Slider.AbsoluteSize.X
	if width <= 0 then return end
	local percent = math.clamp((x - Slider.AbsolutePosition.X) / width, 0, 1)
	transparencyValue = math.floor(percent * 80)
	SafeTween(SliderFill, TweenInfo.new(0.08), {Size = UDim2.new(percent, 0, 1, 0)})
	SafeTween(SliderKnob, TweenInfo.new(0.08), {Position = UDim2.new(percent, 0, 0.5, 0)})
	if TransparencyLabel then
		pcall(function() TransparencyLabel.Text = "Window Transparency: " .. transparencyValue .. "%" end)
	end
	ApplyTransparency()
end

if SliderButton then
	Connect(SliderButton.InputBegan, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			draggingSlider = true
			UpdateTransparency(input.Position.X)
		end
	end)
end

if UIS then
	Connect(UIS.InputChanged, function(input)
		if draggingSlider and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			UpdateTransparency(input.Position.X)
		end
	end)

	Connect(UIS.InputEnded, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			draggingSlider = false
		end
	end)
end

local function Accordion(parent, title, callback)
	local baseHeight = 48
	local itemHeight = 34
	local spacing = 6
	local totalItems = #ColorNames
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
		Size = UDim2.new(1, -24, 0, math.max(0, expandedHeight - baseHeight - 12)),
		BackgroundTransparency = 1
	}, container)

	New("UIListLayout", {
		Padding = UDim.new(0, spacing),
		SortOrder = Enum.SortOrder.LayoutOrder
	}, list)

	local open = false
	if container and head then
		table.insert(AccordionRecords, {Container = container, Head = head})
	end

	for _, colorName in ipairs(ColorNames) do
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

		if button then
			Connect(button.MouseEnter, function()
				SafeTween(button, TweenInfo.new(0.2), {BackgroundColor3 = Color3.fromRGB(60, 60, 70)})
			end)
			Connect(button.MouseLeave, function()
				SafeTween(button, TweenInfo.new(0.2), {BackgroundColor3 = Color3.fromRGB(44, 44, 50)})
			end)

			Connect(button.Activated, function()
				if type(callback) == "function" then
					pcall(callback, colorName)
				end
			end)
		end
	end

	if head then
		Connect(head.Activated, function()
			open = not open
			local targetHeight = open and expandedHeight or baseHeight

			SafeTween(container, TweenInfo.new(0.3, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
				Size = UDim2.new(1, -6, 0, targetHeight)
			})

			pcall(function()
				head.Text = title .. (open and "     ▲" or "     ▼")
			end)
			if SettingsPage and SettingsLayout then
				DelayTracked(0, function()
					if not Alive or not SettingsPage or not SettingsLayout then return end
					pcall(function()
						SettingsPage.CanvasSize = UDim2.new(0, 0, 0, SettingsLayout.AbsoluteContentSize.Y + 16)
					end)
				end)
			end
		end)
	end
end

Accordion(SettingsPage, "Outline Color", function(colorName)
	if colorName == "Rainbow" then
		RainbowOutline = true
	else
		RainbowOutline = false
		OutlineColor = ColorValues[colorName] or Colors.Red
		if MainStroke then
			pcall(function() MainStroke.Color = OutlineColor end)
		end
	end
end)

Accordion(SettingsPage, "Window Theme", function(colorName)
	if colorName == "Rainbow" then
		RainbowTheme = true
	else
		RainbowTheme = false
		Accent = ColorValues[colorName] or Colors.Red
		ApplyNormalTheme()

		local background = ThemeColors[colorName] or Color3.fromRGB(24, 24, 28)
		pcall(function()
			if Main then Main.BackgroundColor3 = background end
			if Body then Body.BackgroundColor3 = background end
			if FarmingTab then FarmingTab.BackgroundColor3 = Accent end
			if EspTab then EspTab.BackgroundColor3 = Color3.fromRGB(28, 28, 34) end
			if SheriffTab then SheriffTab.BackgroundColor3 = Color3.fromRGB(28, 28, 34) end
			if MurdererTab then MurdererTab.BackgroundColor3 = Color3.fromRGB(28, 28, 34) end
			if TrollTab then TrollTab.BackgroundColor3 = Color3.fromRGB(28, 28, 34) end
			if FlingTab then FlingTab.BackgroundColor3 = Color3.fromRGB(28, 28, 34) end
			if SpawnGodlyTab then SpawnGodlyTab.BackgroundColor3 = Color3.fromRGB(28, 28, 34) end
			if FarmSpeedSliderFill then FarmSpeedSliderFill.BackgroundColor3 = Accent end
			if TrollSliderFill then TrollSliderFill.BackgroundColor3 = Accent end
			if EvilTrollSliderFill then EvilTrollSliderFill.BackgroundColor3 = Accent end
			if SliderFill then SliderFill.BackgroundColor3 = Accent end

			for _, rec in ipairs(ActionButtonRecords) do
				if rec and rec.Stroke then
					rec.Stroke.Color = Accent
				end
			end

			for _, record in ipairs(ToggleRecords) do
				UpdateToggleAppearance(record)
			end

			for _, record in ipairs(AccordionRecords) do
				if record and record.Head then
					record.Head.TextColor3 = Color3.new(1, 1, 1)
				end
			end

			if MainStroke then MainStroke.Color = OutlineColor end
		end)
		ApplyTransparency()
	end
end)

local function ShowPage(pageName)
	pcall(function()
		if FarmingPage then FarmingPage.Visible = (pageName == "Farming") end
		if EspPage then EspPage.Visible = (pageName == "ESP") end
		if SheriffPage then SheriffPage.Visible = (pageName == "Sheriff") end
		if MurdererPage then MurdererPage.Visible = (pageName == "Murderer") end
		if TrollPage then TrollPage.Visible = (pageName == "Troll") end
		if FlingPage then FlingPage.Visible = (pageName == "Fling") end
		if SpawnGodlyPage then SpawnGodlyPage.Visible = (pageName == "SpawnGodly") end
		if SettingsPage then SettingsPage.Visible = (pageName == "Settings") end

		if Sidebar then Sidebar.Visible = true end
		if Content then
			Content.Position = UDim2.fromOffset(130, 0)
			Content.Size = UDim2.new(1, -130, 1, 0)
		end
	end)

	SafeTween(FarmingTab, TweenInfo.new(0.2), {BackgroundColor3 = (pageName == "Farming") and Accent or Color3.fromRGB(28, 28, 34)})
	SafeTween(EspTab, TweenInfo.new(0.2), {BackgroundColor3 = (pageName == "ESP") and Accent or Color3.fromRGB(28, 28, 34)})
	SafeTween(SheriffTab, TweenInfo.new(0.2), {BackgroundColor3 = (pageName == "Sheriff") and Accent or Color3.fromRGB(28, 28, 34)})
	SafeTween(MurdererTab, TweenInfo.new(0.2), {BackgroundColor3 = (pageName == "Murderer") and Accent or Color3.fromRGB(28, 28, 34)})
	SafeTween(TrollTab, TweenInfo.new(0.2), {BackgroundColor3 = (pageName == "Troll") and Accent or Color3.fromRGB(28, 28, 34)})
	SafeTween(FlingTab, TweenInfo.new(0.2), {BackgroundColor3 = (pageName == "Fling") and Accent or Color3.fromRGB(28, 28, 34)})
	SafeTween(SpawnGodlyTab, TweenInfo.new(0.2), {BackgroundColor3 = (pageName == "SpawnGodly") and Accent or Color3.fromRGB(28, 28, 34)})
end

if FarmingTab then Connect(FarmingTab.Activated, function() ShowPage("Farming") end) end
if EspTab then Connect(EspTab.Activated, function() ShowPage("ESP") end) end
if SheriffTab then Connect(SheriffTab.Activated, function() ShowPage("Sheriff") end) end
if MurdererTab then Connect(MurdererTab.Activated, function() ShowPage("Murderer") end) end
if TrollTab then Connect(TrollTab.Activated, function() ShowPage("Troll") end) end
if FlingTab then Connect(FlingTab.Activated, function() ShowPage("Fling") end) end
if SpawnGodlyTab then Connect(SpawnGodlyTab.Activated, function() ShowPage("SpawnGodly") end) end

local settingsOpen = false
if SettingsButton then
	Connect(SettingsButton.Activated, function()
		settingsOpen = not settingsOpen
		if settingsOpen then
			ShowPage("Settings")
		else
			ShowPage("Farming")
		end
	end)
end

local minimized = false
local function SetMinimized(state)
	minimized = state
	if minimized then
		if Body then pcall(function() Body.Visible = true end) end
		SafeTween(Main, TweenInfo.new(0.35, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
			Size = UDim2.fromOffset(480, 54)
		})
		DelayTracked(0.25, function()
			if Alive and minimized and Body then
				pcall(function() Body.Visible = false end)
			end
		end)
	else
		if Body then pcall(function() Body.Visible = true end) end
		SafeTween(Main, TweenInfo.new(0.35, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
			Size = UDim2.fromOffset(480, 390)
		})
	end
end

if MinimizeButton then
	Connect(MinimizeButton.Activated, function()
		SetMinimized(not minimized)
	end)
end

local function IsKnifeItem(item)
	if not item then return false end
	local okTool, isTool = pcall(function() return item:IsA("Tool") end)
	if not okTool or not isTool then return false end
	if item.Name == "Knife" then return true end
	local ok, attr = pcall(function() return item:GetAttribute("IsKnife") end)
	return ok and attr == true
end

local function IsGunItem(item)
	if not item then return false end
	local okTool, isTool = pcall(function() return item:IsA("Tool") end)
	if not okTool or not isTool then return false end
	if item.Name == "Gun" then return true end
	local ok, attr = pcall(function() return item:GetAttribute("IsGun") end)
	return ok and attr == true
end

local function PlayerHasKnife(p)
	if not p then return false end
	local ok, found = pcall(function()
		if p.Character then
			for _, item in ipairs(p.Character:GetChildren()) do
				if IsKnifeItem(item) then
					return true
				end
			end
		end
		local backpack = p:FindFirstChildOfClass("Backpack")
		if backpack then
			for _, item in ipairs(backpack:GetChildren()) do
				if IsKnifeItem(item) then
					return true
				end
			end
		end
		return false
	end)
	return ok and found == true
end

local function GetGunState()
	if not Player then return "None", nil end
	local ok, state, tool = pcall(function()
		if Player.Character then
			for _, item in ipairs(Player.Character:GetChildren()) do
				if IsGunItem(item) then
					return "Equipped", item
				end
			end
		end
		local backpack = Player:FindFirstChildOfClass("Backpack")
		if backpack then
			for _, item in ipairs(backpack:GetChildren()) do
				if IsGunItem(item) then
					return "Backpack", item
				end
			end
		end
		return "None", nil
	end)
	if ok then
		return state or "None", tool
	end
	return "None", nil
end

local function FindGunTool()
	if not Player or not Player.Character then return nil, false end
	local ok, tool, equipped = pcall(function()
		for _, item in ipairs(Player.Character:GetChildren()) do
			if IsGunItem(item) then
				return item, true
			end
		end
		local backpack = Player:FindFirstChildOfClass("Backpack")
		if backpack then
			for _, item in ipairs(backpack:GetChildren()) do
				if IsGunItem(item) then
					return item, false
				end
			end
		end
		return nil, false
	end)
	return ok and tool or nil, ok and equipped == true
end

local function HasGun(p)
	if not p then return false end
	local ok, found = pcall(function()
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
	end)
	return ok and found == true
end

local function IsHoldingKnife(p)
	if not p or not p.Character then return false end
	local ok, found = pcall(function()
		for _, item in ipairs(p.Character:GetChildren()) do
			if IsKnifeItem(item) then
				return true
			end
		end
		return false
	end)
	return ok and found == true
end

local function IsSheriffDead()
	for _, entry in pairs(RoundRolesCache) do
		if type(entry) == "table" and entry.Role == "Sheriff" and entry.Dead then
			return true
		end
	end
	return false
end

local function HasAnyAliveHero()
	for p, _ in pairs(HeroPlayers) do
		if p and p.Parent then
			local entry = RoundRolesCache[p.Name]
			if entry and not entry.Dead and (entry.Role == "Innocent" or entry.Role == "Hero") then
				local _, _, hum = GetCharAndParts(p)
				if not hum then
					return true
				end
				local ok, hp = pcall(function() return hum.Health end)
				if not ok or (type(hp) == "number" and hp > 0) then
					return true
				end
			end
		end
	end
	return false
end

local function SyncHeroStates()
	for p, _ in pairs(HeroPlayers) do
		if not p or not p.Parent then
			HeroPlayers[p] = nil
		else
			local entry = RoundRolesCache[p.Name]
			local _, _, hum = GetCharAndParts(p)
			local isDeadChar = false
			if hum then
				local ok, hp = pcall(function() return hum.Health end)
				if ok and type(hp) == "number" and hp <= 0 then
					isDeadChar = true
				end
			end
			if not entry or entry.Dead or isDeadChar or (entry.Role ~= "Innocent" and entry.Role ~= "Hero") then
				HeroPlayers[p] = nil
			end
		end
	end

	if IsSheriffDead() and not HasAnyAliveHero() and Players then
		local list = {}
		pcall(function() list = Players:GetPlayers() end)
		for _, p in ipairs(list) do
			if p then
				local entry = RoundRolesCache[p.Name]
				if entry and not entry.Dead and entry.Role == "Innocent" and HasGun(p) then
					local _, _, hum = GetCharAndParts(p)
					local alive = true
					if hum then
						local ok, hp = pcall(function() return hum.Health end)
						if ok and type(hp) == "number" and hp <= 0 then
							alive = false
						end
					end
					if alive then
						HeroPlayers[p] = true
						break
					end
				end
			end
		end
	end
end

GetPlayerRole = function(p)
	if not p then return nil end
	local entry = RoundRolesCache[p.Name]
	if entry and entry.Dead then
		HeroPlayers[p] = nil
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
			if HeroPlayers[p] or (IsSheriffDead() and HasGun(p)) then
				return "Hero"
			end
			return "Innocent"
		end
	end

	return nil
end

local function IsPlayerAliveInRound()
	if not Player then return false end
	local entry = RoundRolesCache[Player.Name]
	if not entry then
		return false
	end
	if entry.Dead == true then
		return false
	end
	return entry.Role ~= nil and entry.Role ~= ""
end

local function IsHumanoidAlive(hum)
	if not hum then return true end
	local ok, hp = pcall(function() return hum.Health end)
	if not ok then return true end
	return type(hp) ~= "number" or hp > 0
end

local function SafeIsBasePart(part)
	if not part then return false end
	local ok, res = pcall(function() return part:IsA("BasePart") end)
	return ok and res == true
end

FindKnifeMurdererTarget = function()
	if not Players then return nil, nil end
	local list = {}
	pcall(function() list = Players:GetPlayers() end)
	for _, p in ipairs(list) do
		if p and p ~= Player and p.Character and PlayerHasKnife(p) then
			local _, hrp, hum = GetCharAndParts(p)
			if IsHumanoidAlive(hum) then
				local targetPart = hrp or p.Character:FindFirstChild("Head")
				if SafeIsBasePart(targetPart) then
					return p, targetPart
				end
			end
		end
	end
	return nil, nil
end

local function GetMurdererAimPart(char)
	if not char then return nil end
	return char:FindFirstChild("UpperTorso")
		or char:FindFirstChild("Torso")
		or char:FindFirstChild("HumanoidRootPart")
		or char:FindFirstChild("Head")
end

local function FindMurdererShootTarget()
	if not Players then return FindKnifeMurdererTarget() end
	local list = {}
	pcall(function() list = Players:GetPlayers() end)
	for _, p in ipairs(list) do
		if p and p ~= Player and p.Character and GetPlayerRole(p) == "Murderer" then
			local _, _, hum = GetCharAndParts(p)
			if IsHumanoidAlive(hum) then
				local targetPart = GetMurdererAimPart(p.Character)
				if SafeIsBasePart(targetPart) then
					return p, targetPart
				end
			end
		end
	end

	return FindKnifeMurdererTarget()
end

local function FindSheriffOrHeroTarget()
	if not Players then return nil, nil end
	local list = {}
	pcall(function() list = Players:GetPlayers() end)
	for _, p in ipairs(list) do
		if p and p ~= Player and p.Character then
			local role = GetPlayerRole(p)
			if role == "Sheriff" or role == "Hero" then
				local _, _, hum = GetCharAndParts(p)
				if IsHumanoidAlive(hum) then
					local targetPart = p.Character:FindFirstChild("HumanoidRootPart")
						or p.Character:FindFirstChild("UpperTorso")
						or p.Character:FindFirstChild("Torso")
						or p.Character:FindFirstChild("Head")
					if SafeIsBasePart(targetPart) then
						return p, targetPart
					end
				end
			end
		end
	end

	for _, p in ipairs(list) do
		if p and p ~= Player and p.Character and HasGun(p) then
			local entry = RoundRolesCache[p.Name]
			if not entry or entry.Dead ~= true then
				local _, _, hum = GetCharAndParts(p)
				if IsHumanoidAlive(hum) then
					local targetPart = p.Character:FindFirstChild("HumanoidRootPart")
						or p.Character:FindFirstChild("Head")
					if SafeIsBasePart(targetPart) then
						return p, targetPart
					end
				end
			end
		end
	end

	return nil, nil
end

local function ComputePredictedTargetPosition(targetPart, originPos)
	if not targetPart then return originPos or Vector3.zero end
	local ok, pos = pcall(function()
		local basePos = targetPart.Position
		local vel = targetPart.AssemblyLinearVelocity or Vector3.zero
		local dist = (basePos - (originPos or basePos)).Magnitude
		local leadTime = math.clamp(dist / 160, 0, 0.16)
		return basePos + (vel * leadTime)
	end)
	return ok and pos or Vector3.zero
end

local function FindMurdererFlingTarget()
	if not Players then return FindKnifeMurdererTarget() end
	local list = {}
	pcall(function() list = Players:GetPlayers() end)
	for _, p in ipairs(list) do
		if p and p ~= Player and p.Character and GetPlayerRole(p) == "Murderer" then
			local _, _, hum = GetCharAndParts(p)
			if IsHumanoidAlive(hum) then
				local targetPart = p.Character:FindFirstChild("HumanoidRootPart")
					or p.Character:FindFirstChild("Torso")
					or p.Character:FindFirstChild("UpperTorso")
					or p.Character:FindFirstChild("Head")
				if SafeIsBasePart(targetPart) then
					return p, targetPart
				end
			end
		end
	end

	local knifePlayer, knifePart = FindKnifeMurdererTarget()
	if knifePlayer and knifePart then
		return knifePlayer, knifePart
	end

	return nil, nil
end

local function GetFlingRootPart(character)
	if not character then return nil end
	local hrp = character:FindFirstChild("HumanoidRootPart")
	if SafeIsBasePart(hrp) then
		return hrp
	end
	return character:FindFirstChild("UpperTorso")
		or character:FindFirstChild("Torso")
		or character:FindFirstChild("Head")
end

local function SafeFireTouchInterest(partA, partB)
	if not SafeIsBasePart(partA) or not SafeIsBasePart(partB) then return end
	local fti = nil
	pcall(function()
		fti = rawget(_G, "firetouchinterest")
		if type(fti) ~= "function" then
			fti = firetouchinterest
		end
	end)
	if type(fti) == "function" then
		pcall(fti, partA, partB, 0)
		pcall(fti, partA, partB, 1)
	end
end

local function PulseTouchWithTarget(char, targetChar)
	if not char or not targetChar then
		return
	end
	local myRoot = char:FindFirstChild("HumanoidRootPart") or char:FindFirstChildWhichIsA("BasePart")
	local enemyRoot = targetChar:FindFirstChild("HumanoidRootPart") or targetChar:FindFirstChildWhichIsA("BasePart")
	SafeFireTouchInterest(myRoot, enemyRoot)
end

local function GetGunRaycastOrigin(gunTool, hrp)
	if gunTool then
		local ok, cf = pcall(function()
			local attach = gunTool:FindFirstChild("GunRaycastAttachment", true)
			if attach and attach:IsA("Attachment") then
				return attach.WorldCFrame
			end
			return nil
		end)
		if ok and cf then return cf end
	end
	if hrp then
		local ok, cf = pcall(function() return hrp.CFrame end)
		if ok and cf then return cf end
	end
	return CFrame.identity
end

local lastEquipTick = 0
local lastShootTick = 0

UpdateAimbotState = function(allowEquip)
	if not Alive or not Crosshair then return nil, false end

	if not AimbotSettings.Enabled then
		pcall(function() Crosshair.Visible = false end)
		return nil, false
	end

	local gunLocation, gunTool = GetGunState()
	if gunLocation == "Equipped" then
		pcall(function() Crosshair.Visible = true end)
		return gunTool, true
	elseif gunLocation == "Backpack" then
		pcall(function() Crosshair.Visible = false end)
		if allowEquip and gunTool and Player then
			local _, _, hum = GetCharAndParts(Player)
			if hum and IsHumanoidAlive(hum) and (os.clock() - lastEquipTick >= 0.35) then
				lastEquipTick = os.clock()
				pcall(function() hum:EquipTool(gunTool) end)
			end
		end
		return gunTool, false
	else
		pcall(function() Crosshair.Visible = false end)
		return nil, false
	end
end

local function GetSelectedTrollHead()
	local target = TrollSettings.TargetPlayer
	if not target and Players then
		local list = {}
		pcall(function() list = Players:GetPlayers() end)
		for _, p in ipairs(list) do
			if p and p ~= Player and GetPlayerRole(p) == "Murderer" and p.Character then
				target = p
				break
			end
		end
		if not target then
			local knifeTarget = FindKnifeMurdererTarget()
			target = knifeTarget
		end
	end

	if target and target ~= Player and target.Parent and target.Character then
		local head = target.Character:FindFirstChild("Head")
		if SafeIsBasePart(head) then
			return head
		end
	end
	return nil
end

local staticModelActive = false
local savedPartCollisions = {}
local savedAnimateDisabled = nil
local smilePhase = 0
local evilPhase = 0

local function ApplyStaticModelState(char, hum)
	if not char or not hum then return end
	CaptureJumpState(hum)

	if not staticModelActive then
		staticModelActive = true
		table.clear(savedPartCollisions)
		pcall(function()
			for _, part in ipairs(char:GetDescendants()) do
				if SafeIsBasePart(part) then
					savedPartCollisions[part] = part.CanCollide
					pcall(function() part.CanCollide = false end)
				end
			end

			local animateScript = char:FindFirstChild("Animate")
			if animateScript then
				pcall(function()
					if animateScript:IsA("LocalScript") then
						savedAnimateDisabled = animateScript.Disabled
						animateScript.Disabled = true
					end
				end)
			end
		end)
	end

	pcall(function()
		pcall(function() hum.PlatformStand = true end)
		pcall(function() hum.AutoRotate = false end)
		pcall(function() hum.WalkSpeed = 0 end)
		pcall(function() hum.JumpPower = 0 end)
		pcall(function() hum.JumpHeight = 0 end)

		local animator = hum:FindFirstChildOfClass("Animator")
		if animator then
			for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
				pcall(function() track:Stop(0) end)
			end
		end
	end)
end

RestoreStaticModelState = function()
	if not staticModelActive then return end
	staticModelActive = false
	smilePhase = 0
	evilPhase = 0

	local char, _, hum = GetCharAndParts(Player)
	if char then
		pcall(function()
			for part, wasCollidable in pairs(savedPartCollisions) do
				if part and part.Parent then
					pcall(function() part.CanCollide = wasCollidable end)
				end
			end

			local animateScript = char:FindFirstChild("Animate")
			if animateScript and savedAnimateDisabled ~= nil then
				pcall(function()
					if animateScript:IsA("LocalScript") then
						animateScript.Disabled = savedAnimateDisabled
					end
				end)
			end

			if hum then
				pcall(function() hum.PlatformStand = false end)
				pcall(function() hum.AutoRotate = true end)
				pcall(function() hum.WalkSpeed = BASE_SPEED end)
				RestoreJumpState(hum)
			end
		end)
	end

	table.clear(savedPartCollisions)
	savedAnimateDisabled = nil
end

local function GetCycleAngularSpeed(speedValue)
	local s = tonumber(speedValue) or BASE_SPEED
	local baseRate = 6.0
	if s <= BASE_SPEED then
		local ratio = math.clamp(s / BASE_SPEED, 0.05, 1)
		return baseRate * ratio
	else
		local bonus = (s - BASE_SPEED) / (MAX_SPEED - BASE_SPEED)
		return baseRate * (1 + (bonus * 3.0))
	end
end

local function UpdateTrollModes(dt, advancePhase)
	local anyEnabled = TrollSettings.SmileEnabled or TrollSettings.EvilSmileEnabled
	local char, myHRP, myHum = GetCharAndParts(Player)
	if not anyEnabled or not char or not myHRP or not myHum then
		if staticModelActive then
			RestoreStaticModelState()
		end
		return
	end

	local targetHead = GetSelectedTrollHead()
	if not targetHead then
		if staticModelActive then
			RestoreStaticModelState()
		end
		return
	end

	ApplyStaticModelState(char, myHum)

	local stepDt = math.clamp(tonumber(dt) or (1 / 60), 0, 0.1)
	local activeCFrame = nil

	pcall(function()
		if TrollSettings.EvilSmileEnabled then
			if advancePhase ~= false then
				local evilAngularSpeed = GetCycleAngularSpeed(TrollSettings.EvilSpeed)
				evilPhase = (evilPhase + stepDt * evilAngularSpeed) % (math.pi * 2)
			end

			local pullBackOffset = ((1 - math.cos(evilPhase)) * 0.5) * 1.0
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
		elseif TrollSettings.SmileEnabled then
			if advancePhase ~= false then
				local smileAngularSpeed = GetCycleAngularSpeed(TrollSettings.Speed)
				smilePhase = (smilePhase + stepDt * smileAngularSpeed) % (math.pi * 2)
			end

			local pullOutOffset = ((1 - math.cos(smilePhase)) * 0.5) * 1.0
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
			pcall(function() myHRP.AssemblyLinearVelocity = Vector3.zero end)
			pcall(function() myHRP.AssemblyAngularVelocity = Vector3.zero end)
			pcall(function() myHRP.CFrame = activeCFrame end)
		end
	end)
end

local coinFlightNoClipActive = false
local coinFlightCollisions = {}
local coinFlightMassless = {}
local coinFlightAnimateState = nil
local lockedCoinVisual = nil
local flingPhase = 0

local lastKnifeEquipTick = 0
local lastKnifeAttackTick = 0
local killAllAnchorCFrame = nil
local manualKillAllActive = false
local manualKillAllAnchorCFrame = nil

local function ClearLockedCoin()
	lockedCoinVisual = nil
end

local function StopCoinAnimations(hum)
	if not hum then return end
	pcall(function()
		local animator = hum:FindFirstChildOfClass("Animator")
		if animator then
			for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
				pcall(function() track:Stop(0) end)
			end
		end
	end)
end

local function ZeroCharacterMomentum(char, hrp)
	pcall(function()
		if SafeIsBasePart(hrp) then
			pcall(function() hrp.AssemblyLinearVelocity = Vector3.zero end)
			pcall(function() hrp.AssemblyAngularVelocity = Vector3.zero end)
		end
		if char then
			for _, part in ipairs(char:GetDescendants()) do
				if SafeIsBasePart(part) then
					pcall(function() part.AssemblyLinearVelocity = Vector3.zero end)
					pcall(function() part.AssemblyAngularVelocity = Vector3.zero end)
				end
			end
		end
	end)
end

local function ApplyCoinFlightBodyNoClip(char)
	if not char then return end
	if not coinFlightNoClipActive then
		coinFlightNoClipActive = true
		table.clear(coinFlightCollisions)
		table.clear(coinFlightMassless)

		pcall(function()
			local animateScript = char:FindFirstChild("Animate")
			if animateScript then
				pcall(function()
					if animateScript:IsA("LocalScript") then
						coinFlightAnimateState = animateScript.Disabled
						animateScript.Disabled = true
					end
				end)
			end
		end)
	end

	pcall(function()
		for _, part in ipairs(char:GetDescendants()) do
			if SafeIsBasePart(part) then
				if coinFlightCollisions[part] == nil then
					coinFlightCollisions[part] = part.CanCollide
				end
				pcall(function() part.CanCollide = false end)
				if part.Name ~= "HumanoidRootPart" and coinFlightMassless[part] == nil then
					coinFlightMassless[part] = part.Massless
					pcall(function()
						part.Massless = true
					end)
				end
			end
		end
	end)
end

local function RestoreCoinFlightBodyCollision(char)
	if not coinFlightNoClipActive then return end
	coinFlightNoClipActive = false

	if char then
		pcall(function()
			for part, wasCollidable in pairs(coinFlightCollisions) do
				if part and part.Parent then
					pcall(function() part.CanCollide = wasCollidable end)
				end
			end

			for part, wasMassless in pairs(coinFlightMassless) do
				if part and part.Parent then
					pcall(function()
						part.Massless = wasMassless
					end)
				end
			end

			local animateScript = char:FindFirstChild("Animate")
			if animateScript and coinFlightAnimateState ~= nil then
				pcall(function()
					if animateScript:IsA("LocalScript") then
						animateScript.Disabled = coinFlightAnimateState
					end
				end)
			end
		end)
	end

	table.clear(coinFlightCollisions)
	table.clear(coinFlightMassless)
	coinFlightAnimateState = nil
end

local function LockCharacterPhysicsForFlight(char, hrp, hum)
	if hum then
		CaptureJumpState(hum)
		pcall(function()
			pcall(function() hum.AutoRotate = false end)
			pcall(function() hum.PlatformStand = false end)
			pcall(function() hum.Sit = false end)
			pcall(function()
				hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
				hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
				hum:SetStateEnabled(Enum.HumanoidStateType.GettingUp, false)
				hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
			end)
		end)
		StopCoinAnimations(hum)
	end
	ZeroCharacterMomentum(char, hrp)
end

local function RestoreCharacterPhysicsAfterFlight(char, hum)
	RestoreCoinFlightBodyCollision(char)
	if hum then
		pcall(function()
			pcall(function() hum.AutoRotate = true end)
			pcall(function() hum.PlatformStand = false end)
			pcall(function() hum.WalkSpeed = BASE_SPEED end)
			RestoreJumpState(hum)
			pcall(function()
				hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true)
				hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, true)
				hum:SetStateEnabled(Enum.HumanoidStateType.GettingUp, true)
				hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, true)
				if hum:GetState() == Enum.HumanoidStateType.Physics then
					hum:ChangeState(Enum.HumanoidStateType.Running)
				end
			end)
		end)
	end
	local _, hrp = GetCharAndParts(Player)
	ZeroCharacterMomentum(char, hrp)
end

StopTargetedFling = function()
	local anchor = FlingActionState.AnchorCFrame
	FlingActionState.Active = false
	FlingActionState.Mode = nil
	FlingActionState.AnchorCFrame = nil
	FlingActionState.StartedAt = 0
	FlingActionState.Phase = 0

	local char, hrp, hum = GetCharAndParts(Player)
	if anchor and hrp and hrp.Parent then
		pcall(function() hrp.CFrame = anchor end)
		ZeroCharacterMomentum(char, hrp)
	end
	if char and hum then
		RestoreCharacterPhysicsAfterFlight(char, hum)
	end
end

local function UpdateTargetedFling(char, hrp, hum, dt)
	if not FlingActionState.Active then
		return false
	end

	local elapsed = os.clock() - (FlingActionState.StartedAt or os.clock())
	if elapsed > 1.9 then
		StopTargetedFling()
		return false
	end

	local targetPlayer, _
	if FlingActionState.Mode == "SheriffHero" then
		targetPlayer, _ = FindSheriffOrHeroTarget()
	elseif FlingActionState.Mode == "Murderer" then
		targetPlayer, _ = FindMurdererFlingTarget()
	end

	local targetChar = targetPlayer and targetPlayer.Character
	local targetPart = GetFlingRootPart(targetChar)
	local _, _, targetHum = GetCharAndParts(targetPlayer)

	if not targetPlayer or not targetPart or not targetPart.Parent or (targetHum and not IsHumanoidAlive(targetHum)) then
		if elapsed > 0.25 then
			StopTargetedFling()
		end
		return false
	end

	local stepDt = math.clamp(tonumber(dt) or (1 / 60), 0, 0.1)
	FlingActionState.Phase = (FlingActionState.Phase + stepDt * 180) % (math.pi * 2)

	RestoreCoinFlightBodyCollision(char)
	pcall(function()
		for _, part in ipairs(char:GetDescendants()) do
			if SafeIsBasePart(part) then
				pcall(function() part.CanCollide = true end)
			end
		end

		pcall(function() hum.AutoRotate = false end)
		pcall(function() hum.PlatformStand = false end)
	end)
	StopCoinAnimations(hum)

	pcall(function()
		local targetVel = targetPart.AssemblyLinearVelocity or Vector3.zero
		local leadPos = targetPart.Position + (targetVel * 0.06)

		local strikeStep = math.floor(elapsed * 32) % 4
		local strikeOffset = Vector3.zero
		local strikeVelocity = Vector3.zero
		local strikeSpeed = 750

		if strikeStep == 0 then
			strikeOffset = Vector3.new(-0.85, 0, 0)
			strikeVelocity = Vector3.new(strikeSpeed, 80, 0)
		elseif strikeStep == 1 then
			strikeOffset = Vector3.new(0, 1.35, 0)
			strikeVelocity = Vector3.new(0, -strikeSpeed, 0)
		elseif strikeStep == 2 then
			strikeOffset = Vector3.new(0.85, 0, 0)
			strikeVelocity = Vector3.new(-strikeSpeed, 80, 0)
		else
			strikeOffset = Vector3.new(0, 1.35, 0)
			strikeVelocity = Vector3.new(strikeSpeed * 0.35, -strikeSpeed, 0)
		end

		local angle = FlingActionState.Phase
		pcall(function()
			hrp.CFrame = CFrame.new(leadPos + strikeOffset)
				* CFrame.Angles(angle * 8, angle * 9, angle * 8)
		end)
		pcall(function() hrp.AssemblyAngularVelocity = Vector3.new(35000, 35000, 35000) end)
		pcall(function() hrp.AssemblyLinearVelocity = strikeVelocity end)
	end)

	PulseTouchWithTarget(char, targetChar)

	return true
end

StopCoinFarmFlight = function()
	ClearLockedCoin()
	flingPhase = 0
	killAllAnchorCFrame = nil
	lastKnifeAttackTick = 0
	local char, _, hum = GetCharAndParts(Player)
	if char then
		RestoreCharacterPhysicsAfterFlight(char, hum)
	else
		RestoreCoinFlightBodyCollision(nil)
	end
end

StopManualKillAll = function()
	MurdererCombatSettings.KillAllTriggered = false
	manualKillAllActive = false
	manualKillAllAnchorCFrame = nil
	lastKnifeAttackTick = 0
	if not FarmingSettings.AutoFarmCoin and type(StopCoinFarmFlight) == "function" then
		pcall(StopCoinFarmFlight)
	end
end

local function FindFullBagIcon()
	if not PlayerGui then return nil end
	local ok, icon = pcall(function()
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
			local found = coinFolder:FindFirstChild("FullBagIcon", true)
			if found then return found end
		end

		return coinBags:FindFirstChild("FullBagIcon", true)
	end)
	return ok and icon or nil
end

local function IsGuiObjectTrulyVisible(obj)
	if not obj or not obj.Parent or not PlayerGui then return false end
	local ok, vis = pcall(function()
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
	end)
	return ok and vis == true
end

local function IsCoinBagFull()
	local fullBagIcon = FindFullBagIcon()
	if not fullBagIcon then
		return false
	end
	return IsGuiObjectTrulyVisible(fullBagIcon)
end

local function IsKnifeUsable(knifeTool)
	if not knifeTool or not knifeTool.Parent then
		return false
	end
	local okTool, isTool = pcall(function() return knifeTool:IsA("Tool") end)
	if not okTool or not isTool then return false end
	local ok, disabled = pcall(function() return knifeTool:GetAttribute("Disabled") end)
	if ok and disabled == true then
		return false
	end
	return true
end

local function GetKnifeCooldown(knifeTool)
	local defaultCooldown = 0.25

	if knifeTool then
		pcall(function()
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
		end)
	end

	return math.clamp(defaultCooldown, 0.08, 3)
end

local function FindUsableKnifeTool()
	if not Player then return nil, false end
	local ok, tool, equipped = pcall(function()
		local backpack = Player:FindFirstChildOfClass("Backpack")
		if backpack then
			for _, item in ipairs(backpack:GetChildren()) do
				if IsKnifeItem(item) and IsKnifeUsable(item) then
					return item, false
				end
			end
		end

		if Player.Character then
			for _, item in ipairs(Player.Character:GetChildren()) do
				if IsKnifeItem(item) and IsKnifeUsable(item) then
					return item, true
				end
			end
		end

		return nil, false
	end)
	return ok and tool or nil, ok and equipped == true
end

local function TriggerKnifeStab(knifeTool, targetPart)
	if not knifeTool or not targetPart or not IsKnifeUsable(knifeTool) then return end

	pcall(function()
		if type(knifeTool.Activate) == "function" then
			knifeTool:Activate()
		end
	end)

	pcall(function()
		local eventsFolder = knifeTool:FindFirstChild("Events")
		local stabEvent = (eventsFolder and eventsFolder:FindFirstChild("KnifeStabbed"))
			or knifeTool:FindFirstChild("KnifeStabbed", true)
		if stabEvent and stabEvent:IsA("RemoteEvent") and type(stabEvent.FireServer) == "function" then
			pcall(function()
				stabEvent:FireServer()
			end)
		end

		local handleTouchedEvent = (eventsFolder and eventsFolder:FindFirstChild("HandleTouched"))
			or knifeTool:FindFirstChild("HandleTouched", true)
		if handleTouchedEvent and handleTouchedEvent:IsA("RemoteEvent") and type(handleTouchedEvent.FireServer) == "function" then
			pcall(function()
				handleTouchedEvent:FireServer(targetPart)
			end)
		end

		local handle = knifeTool:FindFirstChild("Handle")
		SafeFireTouchInterest(handle, targetPart)
	end)
end

local function CollectAliveTargets()
	local aliveTargets = {}
	if not Players then return aliveTargets end
	local list = {}
	pcall(function() list = Players:GetPlayers() end)

	for _, p in ipairs(list) do
		if p and p ~= Player and p.Parent and p.Character then
			local entry = RoundRolesCache[p.Name]
			local isDeadInRound = entry and entry.Dead == true
			local invalidRoleInActiveRound = next(RoundRolesCache) ~= nil and (not entry or not entry.Role or entry.Role == "")

			if not isDeadInRound and not invalidRoleInActiveRound then
				local _, hrp, hum = GetCharAndParts(p)
				local part = hrp
					or p.Character:FindFirstChild("UpperTorso")
					or p.Character:FindFirstChild("Torso")
					or p.Character:FindFirstChild("Head")

				if IsHumanoidAlive(hum) and SafeIsBasePart(part) then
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
	local roleEntry = RoundRolesCache[entry.Player.Name]
	if roleEntry and roleEntry.Dead == true then
		return false
	end
	if entry.Humanoid and not IsHumanoidAlive(entry.Humanoid) then
		return false
	end
	if not entry.Part or not entry.Part.Parent then
		return false
	end
	return true
end

local function ExecuteKnifeKillAllLoop(char, hrp, hum, anchorCFrame)
	local knifeTool, equipped = FindUsableKnifeTool()
	if not knifeTool then
		return false, false
	end

	local targets = CollectAliveTargets()
	if #targets == 0 then
		if anchorCFrame and hrp and hrp.Parent then
			pcall(function() hrp.CFrame = anchorCFrame end)
			ZeroCharacterMomentum(char, hrp)
		end
		return false, true
	end

	RestoreCoinFlightBodyCollision(char)
	LockCharacterPhysicsForFlight(char, hrp, hum)

	if not equipped then
		if os.clock() - lastKnifeEquipTick >= 0.08 then
			lastKnifeEquipTick = os.clock()
			if hum and type(hum.EquipTool) == "function" then
				pcall(function() hum:EquipTool(knifeTool) end)
			end
		end
		return true, false
	end

	local knifeCooldown = GetKnifeCooldown(knifeTool)
	if os.clock() - lastKnifeAttackTick < knifeCooldown then
		return true, false
	end

	local baseAnchor = anchorCFrame or (hrp and hrp.CFrame) or CFrame.identity
	local strikePoint = baseAnchor.Position + (baseAnchor.LookVector * 1.8)
	pcall(function()
		hrp.CFrame = CFrame.lookAt(baseAnchor.Position, strikePoint)
	end)
	ZeroCharacterMomentum(char, hrp)

	pcall(function()
		local handle = knifeTool and knifeTool:FindFirstChild("Handle")
		if SafeIsBasePart(handle) and not handle.Anchored then
			pcall(function()
				handle.CFrame = CFrame.lookAt(strikePoint, strikePoint + baseAnchor.LookVector)
			end)
		end
	end)

	local didAttackThisCycle = false

	for _, entry in ipairs(targets) do
		if IsTargetStillAlive(entry) and IsKnifeUsable(knifeTool) then
			local targetPart = entry.Part
			local targetRoot = entry.HRP or targetPart

			pcall(function()
				if SafeIsBasePart(targetRoot) and not targetRoot.Anchored then
					pcall(function() targetRoot.CFrame = CFrame.new(strikePoint) end)
					pcall(function() targetRoot.AssemblyLinearVelocity = Vector3.zero end)
					pcall(function() targetRoot.AssemblyAngularVelocity = Vector3.zero end)
				end
			end)

			TriggerKnifeStab(knifeTool, targetPart)
			didAttackThisCycle = true
		end
	end

	if didAttackThisCycle then
		lastKnifeAttackTick = os.clock()
	end

	if #CollectAliveTargets() == 0 and anchorCFrame and hrp and hrp.Parent then
		pcall(function() hrp.CFrame = anchorCFrame end)
		ZeroCharacterMomentum(char, hrp)
		return false, true
	end

	return true, false
end

local function TryManualKillAll(char, hrp, hum)
	if not MurdererCombatSettings.KillAllButtonEnabled or not MurdererCombatSettings.KillAllTriggered then
		if manualKillAllActive then
			StopManualKillAll()
		end
		return false
	end

	local knifeTool = FindUsableKnifeTool()
	if not knifeTool then
		StopManualKillAll()
		return false
	end

	if not manualKillAllAnchorCFrame and hrp then
		pcall(function() manualKillAllAnchorCFrame = hrp.CFrame end)
	end

	manualKillAllActive = true
	local keepGoing, finishedAll = ExecuteKnifeKillAllLoop(char, hrp, hum, manualKillAllAnchorCFrame)
	if finishedAll or not keepGoing then
		StopManualKillAll()
		return false
	end

	return true
end

local function TryKillAllWhenFullBag(char, hrp, hum)
	if not FarmingSettings.KillAllWhenFullBag then
		killAllAnchorCFrame = nil
		return false
	end

	local knifeTool = FindUsableKnifeTool()
	if not knifeTool then
		killAllAnchorCFrame = nil
		lastKnifeAttackTick = 0
		return false
	end

	if not killAllAnchorCFrame and hrp then
		pcall(function() killAllAnchorCFrame = hrp.CFrame end)
	end

	local keepGoing, finishedAll = ExecuteKnifeKillAllLoop(char, hrp, hum, killAllAnchorCFrame)
	if finishedAll or not keepGoing then
		killAllAnchorCFrame = nil
		return false
	end

	return true
end

local function FireGunAtPosition(gunTool, hrp, aimPos)
	local originCFrame = GetGunRaycastOrigin(gunTool, hrp)
	local targetCFrame = CFrame.new(aimPos or Vector3.zero)

	local fired = false
	if gunTool then
		pcall(function()
			local shootEvent = gunTool:FindFirstChild("Shoot", true)
			if shootEvent and shootEvent:IsA("RemoteEvent") and type(shootEvent.FireServer) == "function" then
				shootEvent:FireServer(originCFrame, targetCFrame)
				fired = true
			end
		end)
		if not fired then
			pcall(function()
				if type(gunTool.Activate) == "function" then
					gunTool:Activate()
				end
			end)
		end
	end
end

local function TryAutoShootMurdererWhenFullBag(char, hrp, hum)
	if not FarmingSettings.ShootMurdererWhenFullBag then
		return false
	end

	local _, targetPart = FindMurdererShootTarget()
	if not targetPart then
		return false
	end

	local gunTool, equipped = FindGunTool()
	if not gunTool then
		return false
	end

	if not equipped then
		if os.clock() - lastEquipTick >= 0.2 then
			lastEquipTick = os.clock()
			if hum and type(hum.EquipTool) == "function" then
				pcall(function() hum:EquipTool(gunTool) end)
			end
		end
		return true
	end

	if os.clock() - lastShootTick < 0.35 then
		return true
	end

	if type(ShootAtMurderer) ~= "function" then
		return false
	end

	local savedCFrame = nil
	if SafeIsBasePart(hrp) then
		pcall(function()
			savedCFrame = hrp.CFrame
			pcall(function() hrp.CFrame = CFrame.new(targetPart.Position) end)
			pcall(function() hrp.AssemblyLinearVelocity = Vector3.zero end)
			pcall(function() hrp.AssemblyAngularVelocity = Vector3.zero end)
		end)
	end

	pcall(ShootAtMurderer)

	if savedCFrame and hrp and hrp.Parent and RunService then
		SpawnTracked(function()
			pcall(function()
				if RunService.Heartbeat then
					RunService.Heartbeat:Wait()
				end
			end)
			if Alive and hrp and hrp.Parent and savedCFrame then
				pcall(function()
					pcall(function() hrp.CFrame = savedCFrame end)
					pcall(function() hrp.AssemblyLinearVelocity = Vector3.zero end)
					pcall(function() hrp.AssemblyAngularVelocity = Vector3.zero end)
				end)
			end
		end)
	end

	return true
end

local function UpdateFlingMurderer(char, hrp, hum, dt)
	local targetPlayer, targetPart = FindMurdererFlingTarget()
	if not targetPlayer or not targetPart then
		return false
	end

	local stepDt = math.clamp(tonumber(dt) or (1 / 60), 0, 0.1)
	flingPhase = (flingPhase + stepDt * 40) % (math.pi * 2)

	RestoreCoinFlightBodyCollision(char)
	pcall(function()
		for _, part in ipairs(char:GetDescendants()) do
			if SafeIsBasePart(part) then
				pcall(function() part.CanCollide = true end)
			end
		end

		pcall(function() hum.AutoRotate = false end)
		pcall(function() hum.PlatformStand = false end)
	end)
	StopCoinAnimations(hum)

	pcall(function()
		local targetHRP = targetPlayer.Character and targetPlayer.Character:FindFirstChild("HumanoidRootPart")
		local targetVel = (targetHRP and targetHRP.AssemblyLinearVelocity) or Vector3.zero

		local leadPos = targetPart.Position + (targetVel * 0.08)
		local offset = Vector3.new(
			math.cos(flingPhase) * 0.9,
			math.sin(flingPhase * 2) * 0.35,
			math.sin(flingPhase) * 0.9
		)

		pcall(function() hrp.CFrame = CFrame.lookAt(leadPos + offset, targetPart.Position) end)
		pcall(function() hrp.AssemblyAngularVelocity = Vector3.new(2500, 2500, 2500) end)
		pcall(function()
			hrp.AssemblyLinearVelocity = Vector3.new(
				math.cos(flingPhase) * 180,
				120,
				math.sin(flingPhase) * 180
			)
		end)
	end)

	return true
end

local function IsValidCoinVisual(visual)
	if not visual or not Workspace then return false end
	local ok, valid = pcall(function()
		return typeof(visual) == "Instance"
			and visual:IsA("BasePart")
			and visual.Parent ~= nil
			and visual:IsDescendantOf(Workspace)
	end)
	return ok and valid == true
end

local function FindCoinVisualPart(entry)
	if not entry or not Workspace then return nil end
	local ok, part = pcall(function()
		if not entry.Parent or not entry:IsDescendantOf(Workspace) then
			return nil
		end

		if entry:IsA("BasePart") and entry.Name == "CoinVisual" then
			return entry
		end

		local visual = entry:FindFirstChild("CoinVisual", true)
		if visual and visual:IsA("BasePart") and visual.Parent and visual:IsDescendantOf(Workspace) then
			return visual
		end

		return nil
	end)
	return ok and part or nil
end

local function GetSortedCoinVisuals(fromPos)
	local entries = {}
	if not Workspace then return entries end
	local seen = {}

	local function AddVisual(visual)
		if IsValidCoinVisual(visual) and not seen[visual] then
			seen[visual] = true
			pcall(function()
				table.insert(entries, {
					Part = visual,
					Dist = (visual.Position - fromPos).Magnitude
				})
			end)
		end
	end

	pcall(function()
		for _, obj in ipairs(Workspace:GetDescendants()) do
			if obj.Name == "CoinContainer" then
				for _, child in ipairs(obj:GetChildren()) do
					if child.Name == "Coin_Server" or child:FindFirstChild("CoinVisual", true) then
						AddVisual(FindCoinVisualPart(child))
					end
				end
			elseif obj.Name == "Coin_Server" then
				AddVisual(FindCoinVisualPart(obj))
			end
		end
	end)

	table.sort(entries, function(a, b)
		return (a.Dist or 0) < (b.Dist or 0)
	end)

	return entries
end

local function UpdateCoinAutoFarm(dt)
	if not FarmingSettings.AutoFarmCoin or not Alive then
		StopCoinFarmFlight()
		return
	end

	if TrollSettings.SmileEnabled or TrollSettings.EvilSmileEnabled then
		StopCoinFarmFlight()
		return
	end

	if not IsPlayerAliveInRound() then
		StopCoinFarmFlight()
		return
	end

	local char, hrp, hum = GetCharAndParts(Player)
	if not char or not hrp or not hum or not IsHumanoidAlive(hum) then
		StopCoinFarmFlight()
		return
	end

	if IsCoinBagFull() then
		ClearLockedCoin()
		RestoreCoinFlightBodyCollision(char)
		local didKillAll = TryKillAllWhenFullBag(char, hrp, hum)
		if didKillAll then
			return
		end

		local didShoot = TryAutoShootMurdererWhenFullBag(char, hrp, hum)
		if FarmingSettings.FlingMurdererWhenFullBag then
			if not didShoot and not UpdateFlingMurderer(char, hrp, hum, dt) then
				StopCoinFarmFlight()
			end
		elseif not didShoot then
			StopCoinFarmFlight()
		end
		return
	end

	flingPhase = 0
	killAllAnchorCFrame = nil

	if not IsValidCoinVisual(lockedCoinVisual) then
		local okPos, hrpPos = pcall(function() return hrp.Position end)
		if okPos and hrpPos then
			local sortedCoins = GetSortedCoinVisuals(hrpPos)
			local targetEntry = sortedCoins[1]
			lockedCoinVisual = targetEntry and targetEntry.Part or nil
		end
	end

	if not IsValidCoinVisual(lockedCoinVisual) then
		ClearLockedCoin()
		RestoreCoinFlightBodyCollision(char)
		return
	end

	ApplyCoinFlightBodyNoClip(char)
	LockCharacterPhysicsForFlight(char, hrp, hum)

	local reachedCoin = false
	pcall(function()
		local stepDt = math.clamp(tonumber(dt) or (1 / 60), 0, 0.1)
		local currentPos = hrp.Position
		local baseCoinPos = lockedCoinVisual.Position
		local targetPos = FarmingSettings.UndergroundMode
			and (baseCoinPos + Vector3.new(0, UNDERGROUND_Y_OFFSET, 0))
			or baseCoinPos

		local delta = targetPos - currentPos
		local distance = delta.Magnitude

		local flightSpeed = FarmingSettings.FarmSpeed or BASE_SPEED
		pcall(function() hum.WalkSpeed = flightSpeed end)
		local stepDist = flightSpeed * stepDt

		local nextPos
		local touchRadius = FarmingSettings.UndergroundMode and 1.8 or 1.5
		if distance <= touchRadius or distance <= stepDist then
			nextPos = FarmingSettings.UndergroundMode and baseCoinPos or targetPos
			reachedCoin = true
		else
			nextPos = currentPos + (delta.Unit * stepDist)
		end

		if FarmingSettings.UndergroundMode then
			local lookAhead = nextPos + Vector3.new(0, 1, 0)
			pcall(function() hrp.CFrame = CFrame.lookAt(nextPos, lookAhead) end)
		else
			local moveDir = baseCoinPos - nextPos
			if moveDir.Magnitude > 0.001 then
				pcall(function() hrp.CFrame = CFrame.lookAt(nextPos, nextPos + moveDir.Unit) end)
			else
				pcall(function() hrp.CFrame = CFrame.new(nextPos) end)
			end
		end
	end)

	ZeroCharacterMomentum(char, hrp)

	if reachedCoin then
		ClearLockedCoin()
		RestoreCoinFlightBodyCollision(char)
	end
end

local remotesFolder = ReplicatedStorage and ReplicatedStorage:FindFirstChild("Remotes")
local gameplayFolder = remotesFolder and remotesFolder:FindFirstChild("Gameplay")

local function IngestRolesTable(data, replaceAll)
	if type(data) ~= "table" then return end

	if replaceAll then
		table.clear(RoundRolesCache)
		table.clear(HeroPlayers)
	end

	for playerName, info in pairs(data) do
		if type(playerName) == "string" and type(info) == "table" and info.Role ~= nil then
			local roleStr = tostring(info.Role)
			local isDead = info.Dead == true
			RoundRolesCache[playerName] = {
				Role = roleStr,
				Dead = isDead
			}

			local p = Players and Players:FindFirstChild(playerName)
			if p then
				if isDead or (roleStr ~= "Innocent" and roleStr ~= "Hero") then
					HeroPlayers[p] = nil
				elseif roleStr == "Hero" then
					HeroPlayers[p] = true
				end
			end
		end
	end

	for playerName in pairs(RoundRolesCache) do
		local p = Players and Players:FindFirstChild(playerName)
		if not p then
			RoundRolesCache[playerName] = nil
		end
	end

	SyncHeroStates()

	if type(UpdateESP) == "function" then
		pcall(UpdateESP)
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
end

SpawnTracked(function()
	while Alive do
		task.wait(0.5)
		if not Alive then break end
		if not Workspace then continue end
		local hasAnyGunDrop = false
		pcall(function()
			for _, obj in ipairs(Workspace:GetDescendants()) do
				if obj.Name == "GunDrop" and SafeIsBasePart(obj) and obj.Parent then
					hasAnyGunDrop = true
					if not TrackedDrops[obj] then
						TrackedDrops[obj] = true
						Connect(obj.Touched, function(hit)
							if not Alive or not hit or not Players then return end
							pcall(function()
								local char = hit.Parent
								local hum = char and char:FindFirstChildOfClass("Humanoid")
								if IsHumanoidAlive(hum) then
									local p = Players:GetPlayerFromCharacter(char)
									local roleEntry = p and RoundRolesCache[p.Name]
									if p and roleEntry and roleEntry.Role == "Innocent" and not roleEntry.Dead then
										if IsSheriffDead() or not HasAnyAliveHero() then
											HeroPlayers[p] = true
											if type(UpdateESP) == "function" then pcall(UpdateESP) end
										end
									end
								end
							end)
						end)
					end
				end
			end
		end)

		if not hasAnyGunDrop then
			table.clear(TrackedDrops)
		end
		SyncHeroStates()
	end
end)

SpawnTracked(function()
	while Alive do
		local gunDrop = FindGunDrop()
		if not gunDrop then
			task.wait(0.2)
		else
			if AutoGrabSettings.Enabled and gunDrop.Parent and Player then
				local char, hrp, hum = GetCharAndParts(Player)
				if char and hrp and IsHumanoidAlive(hum) then
					local myRole = GetPlayerRole(Player)
					if myRole == "Innocent" and not HasGun(Player) then
						local originalCFrame = nil
						pcall(function()
							originalCFrame = hrp.CFrame
							pcall(function() hrp.CFrame = gunDrop.CFrame + Vector3.new(0, 2, 0) end)
						end)

						if originalCFrame then
							DelayTracked(0.1, function()
								if Alive and hrp and hrp.Parent and originalCFrame then
									pcall(function() hrp.CFrame = originalCFrame end)
								end
							end)
						end

						while Alive and gunDrop and gunDrop.Parent do
							task.wait(0.1)
						end
					end
				end
			end
			task.wait(0.1)
		end
	end
end)

ShootAtMurderer = function()
	if os.clock() - lastShootTick < 0.35 then return end

	local char, hrp, hum = GetCharAndParts(Player)
	if not char or not hrp or not hum or not IsHumanoidAlive(hum) then return end

	local gunTool, equipped = FindGunTool()
	if not gunTool then return end

	if not equipped then
		if os.clock() - lastEquipTick >= 0.2 then
			lastEquipTick = os.clock()
			if type(hum.EquipTool) == "function" then
				pcall(function() hum:EquipTool(gunTool) end)
			end
		end
		task.wait(0.1)
		gunTool, equipped = FindGunTool()
		if not gunTool or not equipped then return end
	end

	local _, targetPart = FindMurdererShootTarget()
	if not targetPart then return end

	lastShootTick = os.clock()
	local originPos = GetGunRaycastOrigin(gunTool, hrp).Position
	local predictedAimPos = ComputePredictedTargetPosition(targetPart, originPos)
	FireGunAtPosition(gunTool, hrp, predictedAimPos)
end

if KillAllActionButton then
	MakeDraggableActionButton(KillAllActionButton, function()
		if not MurdererCombatSettings.KillAllButtonEnabled then return end
		MurdererCombatSettings.KillAllTriggered = true
	end)
end

if ShootButton then
	MakeDraggableActionButton(ShootButton, function()
		pcall(ShootAtMurderer)
	end)
end

UpdateESP = function()
	if not Alive or not Players then return end
	local list = {}
	pcall(function() list = Players:GetPlayers() end)

	for _, p in ipairs(list) do
		if p and p ~= Player and p.Character then
			local hrp = p.Character:FindFirstChild("HumanoidRootPart")
			if SafeIsBasePart(hrp) then
				local roleType = GetPlayerRole(p)
				local isEnabledForRole =
					(roleType == "Murderer" and ESP_Settings.Murderer) or
					(roleType == "Hero" and ESP_Settings.Hero) or
					(roleType == "Sheriff" and ESP_Settings.Sheriff) or
					(roleType == "Innocent" and ESP_Settings.Innocent)

				if isEnabledForRole and roleType then
					local needsCreate = false
					if not ActiveESPObjects[p] or ActiveESPObjects[p].Role ~= roleType then
						needsCreate = true
					else
						local okPar, par = pcall(function() return ActiveESPObjects[p].Highlight and ActiveESPObjects[p].Highlight.Parent end)
						if not okPar or par ~= p.Character then
							needsCreate = true
						end
					end

					if needsCreate then
						RemoveESP(p)
						local highlight = New("Highlight", {
							Adornee = p.Character,
							DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
							OutlineColor = Color3.new(1, 1, 1),
							OutlineTransparency = 0,
							FillTransparency = 0.55
						}, p.Character)

						local billboard = New("BillboardGui", {
							Size = UDim2.fromOffset(260, 30),
							StudsOffset = Vector3.new(0, 3, 0),
							AlwaysOnTop = true,
							Adornee = p.Character:FindFirstChild("Head") or hrp
						}, p.Character)

						local label = New("TextLabel", {
							Size = UDim2.new(1, 0, 1, 0),
							BackgroundTransparency = 1,
							TextSize = 15,
							Font = Enum.Font.GothamBold,
							TextStrokeTransparency = 0.2
						}, billboard)

						if highlight and billboard and label then
							ActiveESPObjects[p] = {
								Highlight = highlight,
								Billboard = billboard,
								Label = label,
								Role = roleType
							}
						end
					end

					local espData = ActiveESPObjects[p]
					if espData then
						pcall(function()
							if espData.Highlight then
								pcall(function() espData.Highlight.OutlineColor = Color3.new(1, 1, 1) end)
							end

							if roleType == "Murderer" then
								local espColor = Colors.Red
								if espData.Highlight then pcall(function() espData.Highlight.FillColor = espColor end) end
								if espData.Label then
									pcall(function()
										espData.Label.Text = IsHoldingKnife(p) and "[Murderer equips knife]" or "[Murderer]"
										espData.Label.TextColor3 = espColor
									end)
								end
							elseif roleType == "Sheriff" then
								local espColor = Colors.Blue
								if espData.Highlight then pcall(function() espData.Highlight.FillColor = espColor end) end
								if espData.Label then
									pcall(function()
										espData.Label.Text = "[Sheriff]"
										espData.Label.TextColor3 = espColor
									end)
								end
							elseif roleType == "Hero" then
								local espColor = Colors.Yellow
								if espData.Highlight then pcall(function() espData.Highlight.FillColor = espColor end) end
								if espData.Label then
									pcall(function()
										espData.Label.Text = "[Hero]"
										espData.Label.TextColor3 = espColor
									end)
								end
							elseif roleType == "Innocent" then
								local espColor = Colors.Green
								if espData.Highlight then pcall(function() espData.Highlight.FillColor = espColor end) end
								if espData.Label then
									pcall(function()
										espData.Label.Text = "[Innocent]"
										espData.Label.TextColor3 = espColor
									end)
								end
							end
						end)
					end
				else
					RemoveESP(p)
				end
			else
				RemoveESP(p)
			end
		elseif p then
			RemoveESP(p)
		end
	end
end

SpawnTracked(function()
	while Alive do
		task.wait(0.15)
		if not Alive then break end
		pcall(UpdateESP)
	end
end)

if RunService then
	Connect(RunService.Heartbeat, function(dt)
		if not Alive then return end
		pcall(UpdateTrollModes, dt, true)

		local char, hrp, hum = GetCharAndParts(Player)
		if char and hrp and hum and IsHumanoidAlive(hum) then
			if FlingActionState.Active then
				pcall(UpdateTargetedFling, char, hrp, hum, dt)
				return
			end

			local didManualKillAll = false
			if MurdererCombatSettings.KillAllButtonEnabled and MurdererCombatSettings.KillAllTriggered then
				local okK, resK = pcall(TryManualKillAll, char, hrp, hum)
				didManualKillAll = okK and resK == true
			end

			if not didManualKillAll then
				pcall(UpdateCoinAutoFarm, dt)
			end
		end
	end)

	Connect(RunService.RenderStepped, function(dt)
		if not Alive then return end

		pcall(UpdateTrollModes, dt, false)

		local rainbow = Color3.fromHSV((os.clock() * 0.25) % 1, 0.85, 1)
		if RainbowOutline and MainStroke then
			pcall(function() MainStroke.Color = rainbow end)
		end

		if RainbowTheme then
			local darkRainbow = rainbow:Lerp(Color3.fromRGB(15, 15, 20), 0.45)
			local darkerRainbow = rainbow:Lerp(Color3.fromRGB(10, 10, 15), 0.65)

			pcall(function()
				if Main then Main.BackgroundColor3 = darkRainbow end
				if Body then Body.BackgroundColor3 = darkRainbow end
				if Header then Header.BackgroundColor3 = rainbow end
				if HeaderCover then HeaderCover.BackgroundColor3 = rainbow end
				if Sidebar then Sidebar.BackgroundColor3 = darkerRainbow end
				if FarmingTab then FarmingTab.BackgroundColor3 = rainbow end
				if EspTab then EspTab.BackgroundColor3 = rainbow end
				if SheriffTab then SheriffTab.BackgroundColor3 = rainbow end
				if MurdererTab then MurdererTab.BackgroundColor3 = rainbow end
				if TrollTab then TrollTab.BackgroundColor3 = rainbow end
				if FlingTab then FlingTab.BackgroundColor3 = rainbow end
				if SpawnGodlyTab then SpawnGodlyTab.BackgroundColor3 = rainbow end
				if FarmSpeedSliderFill then FarmSpeedSliderFill.BackgroundColor3 = rainbow end
				if TrollSliderFill then TrollSliderFill.BackgroundColor3 = rainbow end
				if EvilTrollSliderFill then EvilTrollSliderFill.BackgroundColor3 = rainbow end
				if SliderFill then SliderFill.BackgroundColor3 = rainbow end
				if MinimizeButton then MinimizeButton.BackgroundColor3 = darkerRainbow end
				if SettingsButton then SettingsButton.BackgroundColor3 = darkerRainbow end
				if CloseButton then CloseButton.BackgroundColor3 = darkerRainbow end

				for _, rec in ipairs(ActionButtonRecords) do
					if rec then
						if rec.Button then rec.Button.BackgroundColor3 = darkRainbow end
						if rec.Stroke then rec.Stroke.Color = rainbow end
					end
				end

				for _, record in ipairs(ToggleRecords) do
					if record then
						if record.Row then record.Row.BackgroundColor3 = darkRainbow end
						if record.Button then
							record.Button.BackgroundColor3 = record.Enabled and rainbow or Color3.fromRGB(0, 0, 0)
						end
						if record.Stroke then
							record.Stroke.Color = Color3.fromRGB(0, 0, 0)
							record.Stroke.Transparency = 0
						end
					end
				end

				for _, record in ipairs(AccordionRecords) do
					if record and record.Container then
						record.Container.BackgroundColor3 = darkRainbow
					end
				end
			end)
		end

		local currentCamera = Workspace and Workspace.CurrentCamera
		local okAim, _, hasGunInHand = pcall(UpdateAimbotState, true)
		if okAim and AimbotSettings.Enabled and hasGunInHand and Player and Player.Character and Player.Character:FindFirstChild("HumanoidRootPart") and currentCamera then
			local _, targetPart = FindMurdererShootTarget()
			if SafeIsBasePart(targetPart) then
				pcall(function()
					currentCamera.CFrame = CFrame.new(currentCamera.CFrame.Position, targetPart.Position)
				end)
			end
		end
	end)
end

local dragging = false
local dragStart
local startPosition
local dragInput

if Header and Main then
	Connect(Header.InputBegan, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPosition = Main.Position
			dragInput = input
		end
	end)
end

if UIS then
	Connect(UIS.InputChanged, function(input)
		if dragging and Main and startPosition and dragStart and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = input.Position - dragStart
			pcall(function()
				Main.Position = UDim2.new(
					startPosition.X.Scale, startPosition.X.Offset + delta.X,
					startPosition.Y.Scale, startPosition.Y.Offset + delta.Y
				)
			end)
		end
	end)

	Connect(UIS.InputEnded, function(input)
		if input == dragInput or input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
			dragInput = nil
		end
	end)
end

local function SetupPlayer(p)
	if not p then return end
	Connect(p.CharacterRemoving, function()
		if p == Player then
			savedJumpState = nil
			if type(StopTargetedFling) == "function" then pcall(StopTargetedFling) end
			if type(StopManualKillAll) == "function" then pcall(StopManualKillAll) end
			if type(StopCoinFarmFlight) == "function" then pcall(StopCoinFarmFlight) end
		end
		RemoveESP(p)
		HeroPlayers[p] = nil
	end)
	Connect(p.CharacterAdded, function()
		if p == Player then
			savedJumpState = nil
			if type(StopTargetedFling) == "function" then pcall(StopTargetedFling) end
			if type(StopManualKillAll) == "function" then pcall(StopManualKillAll) end
			if type(StopCoinFarmFlight) == "function" then pcall(StopCoinFarmFlight) end
		end
		RemoveESP(p)
		HeroPlayers[p] = nil
		DelayTracked(0.1, function()
			if Alive and type(UpdateESP) == "function" then pcall(UpdateESP) end
		end)
	end)
end

if Players then
	local initialPlayers = {}
	pcall(function() initialPlayers = Players:GetPlayers() end)
	for _, p in ipairs(initialPlayers) do SetupPlayer(p) end
	Connect(Players.PlayerAdded, function(p) SetupPlayer(p) end)
	Connect(Players.PlayerRemoving, function(p)
		RemoveESP(p)
		if p then
			RoundRolesCache[p.Name] = nil
			HeroPlayers[p] = nil
		end
	end)
end

if CloseButton then
	Connect(CloseButton.Activated, function() Cleanup() end)
end

ApplyTransparency()
ApplyNormalTheme()
