local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local UIS = game:GetService("UserInputService")

local Player = Players.LocalPlayer
if not Player then
	Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
	Player = Players.LocalPlayer
end

local PlayerGui = Player:WaitForChild("PlayerGui")

local function SafeDestroy(inst)
	if typeof(inst) == "Instance" and inst.Parent ~= nil then
		pcall(function()
			inst:Destroy()
		end)
	end
end

local function SafeIsA(inst, className)
	return typeof(inst) == "Instance" and inst:IsA(className)
end

local function GetCharParts(p)
	local targetPlayer = p or Player
	if not targetPlayer or targetPlayer.Parent == nil then
		return nil, nil, nil
	end
	local char = targetPlayer.Character
	if not char or char.Parent == nil then
		return nil, nil, nil
	end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not SafeIsA(hrp, "BasePart") then
		hrp = nil
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	return char, hrp, hum
end

local function IsAliveHumanoid(hum)
	return SafeIsA(hum, "Humanoid") and hum.Parent ~= nil and hum.Health > 0
end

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
		if not Percent or Percent.Parent == nil then break end
		Percent.Text = tostring(i) .. "%"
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
SafeDestroy(LoadingGui)

local Old = PlayerGui:FindFirstChild("MM2UltimateUI")
if Old then
	SafeDestroy(Old)
end

local GUI
local Connections = {}
local Threads = {}
local Alive = true
local ActiveESPObjects = {}
local RoundRolesCache = {}
local HeroPlayers = {}
local TrackedDrops = {}

local function Connect(signal, callback)
	if not signal or typeof(callback) ~= "function" then
		return nil
	end
	local ok, connection = pcall(function()
		return signal:Connect(function(...)
			if not Alive then return end
			local s, err = pcall(callback, ...)
			if not s then
				warn("[MM2 Hub Error]:", err)
			end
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
	if typeof(fn) ~= "function" then return nil end
	return TrackThread(task.spawn(function()
		local ok, err = pcall(fn)
		if not ok then
			warn("[MM2 Hub Thread Error]:", err)
		end
	end))
end

local function DelayTracked(delaySeconds, fn)
	if typeof(fn) ~= "function" then return nil end
	return TrackThread(task.delay(math.max(0, tonumber(delaySeconds) or 0), function()
		if not Alive then return end
		local ok, err = pcall(fn)
		if not ok then
			warn("[MM2 Hub Delay Error]:", err)
		end
	end))
end

local function FindGunDrop()
	local ok, result = pcall(function()
		for _, obj in ipairs(Workspace:GetDescendants()) do
			if obj.Name == "GunDrop" and obj:IsA("BasePart") and obj.Parent ~= nil then
				return obj
			end
		end
		return nil
	end)
	return ok and result or nil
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
	if not IsAliveHumanoid(hum) or savedJumpState then return end
	pcall(function()
		savedJumpState = {
			UseJumpPower = hum.UseJumpPower,
			JumpPower = (type(hum.JumpPower) == "number" and hum.JumpPower > 0) and hum.JumpPower or DEFAULT_JUMP_POWER,
			JumpHeight = (type(hum.JumpHeight) == "number" and hum.JumpHeight > 0) and hum.JumpHeight or DEFAULT_JUMP_HEIGHT
		}
	end)
end

local function RestoreJumpState(hum)
	local state = savedJumpState
	savedJumpState = nil

	if IsAliveHumanoid(hum) then
		pcall(function()
			if state then
				hum.UseJumpPower = state.UseJumpPower
				hum.JumpPower = state.JumpPower
				hum.JumpHeight = state.JumpHeight
			else
				hum.JumpPower = DEFAULT_JUMP_POWER
				hum.JumpHeight = DEFAULT_JUMP_HEIGHT
			end
		end)
	end

	pcall(function()
		local currentGui = Player and Player:FindFirstChild("PlayerGui")
		local touchGui = currentGui and currentGui:FindFirstChild("TouchGui")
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
	local entry = ActiveESPObjects[p]
	if entry then
		SafeDestroy(entry.Highlight)
		SafeDestroy(entry.Billboard)
		ActiveESPObjects[p] = nil
	end
end

local function ClearAllESP()
	for p in pairs(ActiveESPObjects) do
		RemoveESP(p)
	end
	pcall(function()
		for _, p in ipairs(Players:GetPlayers()) do
			local char = p and p.Character
			if char and char.Parent ~= nil then
				for _, child in ipairs(char:GetChildren()) do
					if child:IsA("Highlight") then
						SafeDestroy(child)
					end
				end
				local head = char:FindFirstChild("Head")
				local hrp = char:FindFirstChild("HumanoidRootPart")
				if head then
					for _, child in ipairs(head:GetChildren()) do
						if child:IsA("BillboardGui") then
							SafeDestroy(child)
						end
					end
				end
				if hrp then
					for _, child in ipairs(hrp:GetChildren()) do
						if child:IsA("BillboardGui") then
							SafeDestroy(child)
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
	New("UICorner", {CornerRadius = UDim.new(0, radius or 8)}, parent)
end

local function Stroke(parent, color, thickness)
	if not parent then return nil end
	return New("UIStroke", {
		Color = color or Color3.new(1, 1, 1),
		Thickness = thickness or 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	}, parent)
end

local function CmToPx(cm)
	local val = tonumber(cm) or 1
	return math.floor((val * 37.7952755906) + 0.5)
end

local DRAG_THRESHOLD_PX = 8

local function MakeDraggableActionButton(button, onShortClick)
	if not button then return end
	button.Active = true
	button.Draggable = false

	local activeInput = nil
	local dragStartPos = nil
	local buttonStartPos = nil
	local isDragging = false

	Connect(button.InputBegan, function(input)
		if activeInput ~= nil or not input then return end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			activeInput = input
			dragStartPos = input.Position
			buttonStartPos = button.Position
			isDragging = false
		end
	end)

	Connect(UIS.InputChanged, function(input)
		if activeInput == nil or input ~= activeInput or not input then return end
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			if not dragStartPos or not buttonStartPos then return end
			local delta = input.Position - dragStartPos
			if not isDragging and delta.Magnitude >= DRAG_THRESHOLD_PX then
				isDragging = true
			end

			if isDragging and button and button.Parent ~= nil then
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

		if not wasDragging and typeof(onShortClick) == "function" then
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

	if typeof(StopTargetedFling) == "function" then
		pcall(StopTargetedFling)
	end

	if typeof(StopManualKillAll) == "function" then
		pcall(StopManualKillAll)
	end

	if typeof(StopCoinFarmFlight) == "function" then
		pcall(StopCoinFarmFlight)
	end

	if Crosshair then
		Crosshair.Visible = false
	end

	for _, thread in ipairs(Threads) do
		if thread and coroutine.status(thread) ~= "dead" then
			pcall(task.cancel, thread)
		end
	end
	table.clear(Threads)

	for _, connection in ipairs(Connections) do
		if connection and connection.Connected then
			pcall(function()
				connection:Disconnect()
			end)
		end
	end
	table.clear(Connections)

	ClearAllESP()
	SafeDestroy(GUI)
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
	return New("TextButton", {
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
end

local MinimizeButton = HeaderButton("−", -126)
Corner(MinimizeButton, 9)

local SettingsButton = HeaderButton("⚙", -84)
Corner(SettingsButton, 9)

local CloseButton = HeaderButton("×", -42, Color3.fromRGB(255, 90, 90))
Corner(CloseButton, 9)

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
	FarmingPage.Visible = true
end

local function AddLayout(page)
	if not page then return nil end
	local layout = New("UIListLayout", {
		Padding = UDim.new(0, 12),
		SortOrder = Enum.SortOrder.LayoutOrder
	}, page)
	if layout then
		Connect(layout:GetPropertyChangedSignal("AbsoluteContentSize"), function()
			if page and page.Parent ~= nil and layout then
				page.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y + 16)
			end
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
	if not parent then return nil end
	return New("TextLabel", {
		Size = UDim2.new(1, -6, 0, 34),
		BackgroundTransparency = 1,
		Text = tostring(text or ""),
		TextColor3 = Color3.fromRGB(235, 235, 235),
		TextSize = 17,
		Font = Enum.Font.GothamBold,
		TextXAlignment = Enum.TextXAlignment.Left
	}, parent)
end

local function RectangularActionButton(parent, name, callback)
	if not parent then return nil end
	local btn = New("TextButton", {
		Size = UDim2.new(1, -6, 0, 48),
		BackgroundColor3 = Color3.fromRGB(34, 34, 39),
		BackgroundTransparency = 0,
		Text = tostring(name or ""),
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
			if typeof(callback) == "function" then
				callback()
			end
		end)
	end

	return btn
end

local function UpdateToggleAppearance(record)
	if not record or not record.Button or not record.Stroke then return end
	if RainbowTheme then
		record.Button.BackgroundColor3 = record.Enabled and Accent or Color3.fromRGB(0, 0, 0)
	else
		record.Button.BackgroundColor3 = record.Enabled and Accent or Color3.fromRGB(65, 65, 70)
	end
	record.Stroke.Color = Color3.fromRGB(0, 0, 0)
	record.Stroke.Transparency = 0
end

local function Toggle(parent, name, callback)
	if not parent then return nil end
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
		Text = tostring(name or ""),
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
				TweenService:Create(knob, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
					Position = enabled and UDim2.new(1, -25, 0, 3) or UDim2.fromOffset(3, 3)
				}):Play()
			end
			UpdateToggleAppearance(record)
			if typeof(callback) == "function" then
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
	if not state and typeof(StopCoinFarmFlight) == "function" then
		StopCoinFarmFlight()
	end
end)
Toggle(FarmingPage, "Underground Coin Farm", function(state)
	FarmingSettings.UndergroundMode = state
end)
Toggle(FarmingPage, "Fling Murderer (When Full Bag)", function(state)
	FarmingSettings.FlingMurdererWhenFullBag = state
	if not state and typeof(StopCoinFarmFlight) == "function" then
		StopCoinFarmFlight()
	end
end)
Toggle(FarmingPage, "Shoot Murderer (When Full Bag)", function(state)
	FarmingSettings.ShootMurdererWhenFullBag = state
end)
Toggle(FarmingPage, "Kill All (When Full Bag)", function(state)
	FarmingSettings.KillAllWhenFullBag = state
	if not state and typeof(StopCoinFarmFlight) == "function" then
		StopCoinFarmFlight()
	end
end)

local FarmSpeedSliderFill
do
	local sliderLabel = Label(FarmingPage, "Farm Speed: " .. tostring(FarmingSettings.FarmSpeed))

	local sliderFrame = New("Frame", {
		Size = UDim2.new(1, -6, 0, 10),
		BackgroundColor3 = Color3.fromRGB(55, 55, 60),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ClipsDescendants = false
	}, FarmingPage)
	Corner(sliderFrame, 10)

	local initPercent = math.clamp((FarmingSettings.FarmSpeed - MIN_FARM_SPEED) / (MAX_FARM_SPEED - MIN_FARM_SPEED), 0, 1)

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
		if not sliderFrame or sliderFrame.Parent == nil then return end
		local width = sliderFrame.AbsoluteSize.X
		if width <= 0 then return end
		local percent = math.clamp((x - sliderFrame.AbsolutePosition.X) / width, 0, 1)
		local val = math.clamp(math.floor(MIN_FARM_SPEED + (percent * (MAX_FARM_SPEED - MIN_FARM_SPEED))), MIN_FARM_SPEED, MAX_FARM_SPEED)

		if FarmSpeedSliderFill then
			TweenService:Create(FarmSpeedSliderFill, TweenInfo.new(0.08), {Size = UDim2.new(percent, 0, 1, 0)}):Play()
		end
		if knobFrame then
			TweenService:Create(knobFrame, TweenInfo.new(0.08), {Position = UDim2.new(percent, 0, 0.5, 0)}):Play()
		end
		if sliderLabel then
			sliderLabel.Text = "Farm Speed: " .. tostring(val)
		end
		FarmingSettings.FarmSpeed = val
	end

	if hitButton then
		Connect(hitButton.InputBegan, function(input)
			if input and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
				dragging = true
				UpdateFarmSpeed(input.Position.X)
			end
		end)
	end

	Connect(UIS.InputChanged, function(input)
		if dragging and input and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			UpdateFarmSpeed(input.Position.X)
		end
	end)

	Connect(UIS.InputEnded, function(input)
		if input and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
			dragging = false
		end
	end)
end

Label(EspPage, "ROLE ESP")
Toggle(EspPage, "ESP Murderer", function(state)
	ESP_Settings.Murderer = state
	if typeof(UpdateESP) == "function" then UpdateESP() end
end)
Toggle(EspPage, "ESP Sheriff", function(state)
	ESP_Settings.Sheriff = state
	if typeof(UpdateESP) == "function" then UpdateESP() end
end)
Toggle(EspPage, "ESP Innocent", function(state)
	ESP_Settings.Innocent = state
	if typeof(UpdateESP) == "function" then UpdateESP() end
end)
Toggle(EspPage, "ESP Hero", function(state)
	ESP_Settings.Hero = state
	if typeof(UpdateESP) == "function" then UpdateESP() end
end)

Label(SheriffPage, "SHERIFF COMBAT")
Toggle(SheriffPage, "AimBot", function(state)
	AimbotSettings.Enabled = state
	if typeof(UpdateAimbotState) == "function" then
		UpdateAimbotState(state)
	elseif Crosshair then
		Crosshair.Visible = false
	end
end)
Toggle(SheriffPage, "Shoot Murderer button", function(state)
	ShootButtonSettings.Enabled = state
	if ShootButton then
		ShootButton.Visible = state
	end
end)
Toggle(SheriffPage, "Auto Grab Gun", function(state)
	AutoGrabSettings.Enabled = state
end)

Label(MurdererPage, "MURDERER COMBAT")
Toggle(MurdererPage, "Kill all button", function(state)
	MurdererCombatSettings.KillAllButtonEnabled = state
	if KillAllActionButton then
		KillAllActionButton.Visible = state
	end
	if not state and typeof(StopManualKillAll) == "function" then
		StopManualKillAll()
	end
end)

Label(TrollPage, "TROLL ACTIONS")
Toggle(TrollPage, ":)", function(state)
	TrollSettings.SmileEnabled = state
	if not state and not TrollSettings.EvilSmileEnabled and typeof(RestoreStaticModelState) == "function" then
		RestoreStaticModelState()
	end
end)
Toggle(TrollPage, ">:)", function(state)
	TrollSettings.EvilSmileEnabled = state
	if not state and not TrollSettings.SmileEnabled and typeof(RestoreStaticModelState) == "function" then
		RestoreStaticModelState()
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
		TrollTargetHead.Text = "Select Target: " .. tostring(name) .. GetHeaderArrow()
	end

	RefreshTrollTargetList = function()
		if not Alive or not listFrame or listFrame.Parent == nil then return end
		for _, child in ipairs(listFrame:GetChildren()) do
			if child:IsA("TextButton") then
				SafeDestroy(child)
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
		if autoBtn then
			Connect(autoBtn.Activated, function()
				TrollSettings.TargetPlayer = nil
				UpdateHeaderText()
			end)
		end
		count = count + 1

		for _, p in ipairs(playersList) do
			if p and p ~= Player and p.Name then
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
		listFrame.Size = UDim2.new(1, -24, 0, math.max(0, expandedHeight - baseHeight - 12))
		if open and TrollTargetContainer then
			TrollTargetContainer.Size = UDim2.new(1, -6, 0, expandedHeight)
			DelayTracked(0, function()
				if not Alive or not TrollPage or not TrollLayout then return end
				TrollPage.CanvasSize = UDim2.new(0, 0, 0, TrollLayout.AbsoluteContentSize.Y + 16)
			end)
		end
	end

	RefreshTrollTargetList()

	Connect(Players.PlayerAdded, function()
		RefreshTrollTargetList()
	end)

	Connect(Players.PlayerRemoving, function(removedPlayer)
		if TrollSettings.TargetPlayer == removedPlayer then
			TrollSettings.TargetPlayer = nil
			UpdateHeaderText()
		end
		RefreshTrollTargetList()
	end)

	if TrollTargetHead then
		Connect(TrollTargetHead.Activated, function()
			open = not open
			if open then RefreshTrollTargetList() end
			local targetHeight = open and expandedHeight or baseHeight

			if TrollTargetContainer then
				TweenService:Create(TrollTargetContainer, TweenInfo.new(0.3, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
					Size = UDim2.new(1, -6, 0, targetHeight)
				}):Play()
			end

			UpdateHeaderText()
			DelayTracked(0, function()
				if not Alive or not TrollPage or not TrollLayout then return end
				TrollPage.CanvasSize = UDim2.new(0, 0, 0, TrollLayout.AbsoluteContentSize.Y + 16)
			end)
		end)
	end
end

local function CreateTrollSpeedSlider(labelText, initialValue, onChanged)
	local sliderLabel = Label(TrollPage, tostring(labelText or "Speed") .. ": " .. tostring(initialValue or BASE_SPEED))

	local sliderFrame = New("Frame", {
		Size = UDim2.new(1, -6, 0, 10),
		BackgroundColor3 = Color3.fromRGB(55, 55, 60),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ClipsDescendants = false
	}, TrollPage)
	Corner(sliderFrame, 10)

	local initPercent = math.clamp(((tonumber(initialValue) or BASE_SPEED) - MIN_SPEED) / (MAX_SPEED - MIN_SPEED), 0, 1)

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
		if not sliderFrame or sliderFrame.Parent == nil then return end
		local width = sliderFrame.AbsoluteSize.X
		if width <= 0 then return end
		local percent = math.clamp((x - sliderFrame.AbsolutePosition.X) / width, 0, 1)
		local val = math.clamp(math.floor(MIN_SPEED + (percent * (MAX_SPEED - MIN_SPEED))), MIN_SPEED, MAX_SPEED)

		if fillFrame then
			TweenService:Create(fillFrame, TweenInfo.new(0.08), {Size = UDim2.new(percent, 0, 1, 0)}):Play()
		end
		if knobFrame then
			TweenService:Create(knobFrame, TweenInfo.new(0.08), {Position = UDim2.new(percent, 0, 0.5, 0)}):Play()
		end
		if sliderLabel then
			sliderLabel.Text = tostring(labelText or "Speed") .. ": " .. tostring(val)
		end
		if typeof(onChanged) == "function" then
			onChanged(val)
		end
	end

	if hitButton then
		Connect(hitButton.InputBegan, function(input)
			if input and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
				dragging = true
				UpdateValue(input.Position.X)
			end
		end)
	end

	Connect(UIS.InputChanged, function(input)
		if dragging and input and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			UpdateValue(input.Position.X)
		end
	end)

	Connect(UIS.InputEnded, function(input)
		if input and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
			dragging = false
		end
	end)

	return fillFrame
end

local TrollSliderFill = CreateTrollSpeedSlider(":) Speed", BASE_SPEED, function(val)
	TrollSettings.Speed = val
end)

local EvilTrollSliderFill = CreateTrollSpeedSlider(">:) Speed", BASE_SPEED, function(val)
	TrollSettings.EvilSpeed = val
end)

local function StartTargetedFling(mode)
	local char, hrp, hum = GetCharParts(Player)
	if not char or not hrp or not IsAliveHumanoid(hum) then
		return
	end

	if not FlingActionState.Active then
		FlingActionState.AnchorCFrame = hrp.CFrame
	end
	FlingActionState.Active = true
	FlingActionState.Mode = mode
	FlingActionState.StartedAt = tick()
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
	local transparency = math.clamp((transparencyValue or 0) / 100, 0, 0.95)
	if Main then Main.BackgroundTransparency = transparency end
	if Body then Body.BackgroundTransparency = transparency end
	if Sidebar then Sidebar.BackgroundTransparency = transparency end
	if Header then Header.BackgroundTransparency = 0 end
	if HeaderCover then HeaderCover.BackgroundTransparency = 0 end
	if MainStroke then MainStroke.Transparency = 0 end
end

local function ApplyNormalTheme()
	local background = Color3.fromRGB(24, 24, 28)
	if Main then Main.BackgroundColor3 = background end
	if Body then Body.BackgroundColor3 = background end
	if Header then Header.BackgroundColor3 = Color3.fromRGB(17, 17, 20) end
	if HeaderCover and Header then HeaderCover.BackgroundColor3 = Header.BackgroundColor3 end
	if Sidebar then Sidebar.BackgroundColor3 = Color3.fromRGB(19, 19, 23) end
end

local function UpdateTransparency(x)
	if not Slider or Slider.Parent == nil then return end
	local width = Slider.AbsoluteSize.X
	if width <= 0 then return end
	local percent = math.clamp((x - Slider.AbsolutePosition.X) / width, 0, 1)
	transparencyValue = math.floor(percent * 80)
	if SliderFill then
		TweenService:Create(SliderFill, TweenInfo.new(0.08), {Size = UDim2.new(percent, 0, 1, 0)}):Play()
	end
	if SliderKnob then
		TweenService:Create(SliderKnob, TweenInfo.new(0.08), {Position = UDim2.new(percent, 0, 0.5, 0)}):Play()
	end
	if TransparencyLabel then
		TransparencyLabel.Text = "Window Transparency: " .. tostring(transparencyValue) .. "%"
	end
	ApplyTransparency()
end

if SliderButton then
	Connect(SliderButton.InputBegan, function(input)
		if input and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
			draggingSlider = true
			UpdateTransparency(input.Position.X)
		end
	end)
end

Connect(UIS.InputChanged, function(input)
	if draggingSlider and input and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		UpdateTransparency(input.Position.X)
	end
end)

Connect(UIS.InputEnded, function(input)
	if input and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
		draggingSlider = false
	end
end)

local function Accordion(parent, title, callback)
	if not parent then return nil end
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
		Text = tostring(title or "") .. "     ▼",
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
				if button and button.Parent ~= nil then
					TweenService:Create(button, TweenInfo.new(0.2), {BackgroundColor3 = Color3.fromRGB(60, 60, 70)}):Play()
				end
			end)
			Connect(button.MouseLeave, function()
				if button and button.Parent ~= nil then
					TweenService:Create(button, TweenInfo.new(0.2), {BackgroundColor3 = Color3.fromRGB(44, 44, 50)}):Play()
				end
			end)
			Connect(button.Activated, function()
				if typeof(callback) == "function" then
					callback(colorName)
				end
			end)
		end
	end

	if head then
		Connect(head.Activated, function()
			open = not open
			local targetHeight = open and expandedHeight or baseHeight

			if container then
				TweenService:Create(container, TweenInfo.new(0.3, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
					Size = UDim2.new(1, -6, 0, targetHeight)
				}):Play()
			end

			head.Text = tostring(title or "") .. (open and "     ▲" or "     ▼")
			DelayTracked(0, function()
				if not Alive or not SettingsPage or not SettingsLayout then return end
				SettingsPage.CanvasSize = UDim2.new(0, 0, 0, SettingsLayout.AbsoluteContentSize.Y + 16)
			end)
		end)
	end

	return container
end

Accordion(SettingsPage, "Outline Color", function(colorName)
	if colorName == "Rainbow" then
		RainbowOutline = true
	else
		RainbowOutline = false
		local chosen = ColorValues[colorName]
		if chosen then
			OutlineColor = chosen
			if MainStroke then
				MainStroke.Color = OutlineColor
			end
		end
	end
end)

Accordion(SettingsPage, "Window Theme", function(colorName)
	if colorName == "Rainbow" then
		RainbowTheme = true
	else
		RainbowTheme = false
		local chosenAccent = ColorValues[colorName]
		if chosenAccent then
			Accent = chosenAccent
		end
		ApplyNormalTheme()

		local background = ThemeColors[colorName] or Color3.fromRGB(24, 24, 28)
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

		if MainStroke then
			MainStroke.Color = OutlineColor
		end
		ApplyTransparency()
	end
end)

local function ShowPage(pageName)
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

	local tabMap = {
		[FarmingTab] = "Farming",
		[EspTab] = "ESP",
		[SheriffTab] = "Sheriff",
		[MurdererTab] = "Murderer",
		[TrollTab] = "Troll",
		[FlingTab] = "Fling",
		[SpawnGodlyTab] = "SpawnGodly",
	}
	for btn, expectedName in pairs(tabMap) do
		if btn then
			TweenService:Create(btn, TweenInfo.new(0.2), {
				BackgroundColor3 = (pageName == expectedName) and Accent or Color3.fromRGB(28, 28, 34)
			}):Play()
		end
	end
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
	minimized = not not state
	if not Main then return end
	if minimized then
		if Body then Body.Visible = true end
		TweenService:Create(Main, TweenInfo.new(0.35, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
			Size = UDim2.fromOffset(480, 54)
		}):Play()
		DelayTracked(0.25, function()
			if Alive and minimized and Body then
				Body.Visible = false
			end
		end)
	else
		if Body then Body.Visible = true end
		TweenService:Create(Main, TweenInfo.new(0.35, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
			Size = UDim2.fromOffset(480, 390)
		}):Play()
	end
end

if MinimizeButton then
	Connect(MinimizeButton.Activated, function()
		SetMinimized(not minimized)
	end)
end

local function IsKnifeTool(item)
	if not SafeIsA(item, "Tool") or item.Parent == nil then return false end
	return item.Name == "Knife" or item:GetAttribute("IsKnife") == true
end

local function IsGunTool(item)
	if not SafeIsA(item, "Tool") or item.Parent == nil then return false end
	return item.Name == "Gun" or item:GetAttribute("IsGun") == true
end

local function PlayerHasKnife(p)
	if not p or p.Parent == nil then return false end
	local char = p.Character
	if char and char.Parent ~= nil then
		for _, item in ipairs(char:GetChildren()) do
			if IsKnifeTool(item) then
				return true
			end
		end
	end
	local backpack = p:FindFirstChildOfClass("Backpack")
	if backpack then
		for _, item in ipairs(backpack:GetChildren()) do
			if IsKnifeTool(item) then
				return true
			end
		end
	end
	return false
end

local function GetGunState()
	local char = Player and Player.Character
	if char and char.Parent ~= nil then
		for _, item in ipairs(char:GetChildren()) do
			if IsGunTool(item) then
				return "Equipped", item
			end
		end
	end

	local backpack = Player and Player:FindFirstChildOfClass("Backpack")
	if backpack then
		for _, item in ipairs(backpack:GetChildren()) do
			if IsGunTool(item) then
				return "Backpack", item
			end
		end
	end

	return "None", nil
end

local function FindGunTool()
	local char = Player and Player.Character
	if char and char.Parent ~= nil then
		for _, item in ipairs(char:GetChildren()) do
			if IsGunTool(item) then
				return item, true
			end
		end
	end

	local backpack = Player and Player:FindFirstChildOfClass("Backpack")
	if backpack then
		for _, item in ipairs(backpack:GetChildren()) do
			if IsGunTool(item) then
				return item, false
			end
		end
	end

	return nil, false
end

local function HasGun(p)
	if not p or p.Parent == nil then return false end
	local char = p.Character
	if char and char.Parent ~= nil then
		for _, item in ipairs(char:GetChildren()) do
			if IsGunTool(item) then
				return true
			end
		end
	end
	local backpack = p:FindFirstChildOfClass("Backpack")
	if backpack then
		for _, item in ipairs(backpack:GetChildren()) do
			if IsGunTool(item) then
				return true
			end
		end
	end
	return false
end

local function IsHoldingKnife(p)
	if not p or p.Parent == nil then return false end
	local char = p.Character
	if not char or char.Parent == nil then return false end
	for _, item in ipairs(char:GetChildren()) do
		if IsKnifeTool(item) then
			return true
		end
	end
	return false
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
	for p in pairs(HeroPlayers) do
		if p and p.Parent ~= nil and p.Name then
			local entry = RoundRolesCache[p.Name]
			if entry and not entry.Dead and (entry.Role == "Innocent" or entry.Role == "Hero") then
				local _, _, hum = GetCharParts(p)
				if not hum or hum.Health > 0 then
					return true
				end
			end
		end
	end
	return false
end

local function SyncHeroStates()
	for p in pairs(HeroPlayers) do
		if not p or p.Parent == nil or not p.Name then
			HeroPlayers[p] = nil
		else
			local entry = RoundRolesCache[p.Name]
			local _, _, hum = GetCharParts(p)
			local isDeadChar = hum and hum.Health <= 0
			if not entry or entry.Dead or isDeadChar or (entry.Role ~= "Innocent" and entry.Role ~= "Hero") then
				HeroPlayers[p] = nil
			end
		end
	end

	if IsSheriffDead() and not HasAnyAliveHero() then
		for _, p in ipairs(Players:GetPlayers()) do
			if p and p.Parent ~= nil and p.Name then
				local entry = RoundRolesCache[p.Name]
				if entry and not entry.Dead and entry.Role == "Innocent" and HasGun(p) then
					local _, _, hum = GetCharParts(p)
					if not hum or hum.Health > 0 then
						HeroPlayers[p] = true
						break
					end
				end
			end
		end
	end
end

GetPlayerRole = function(p)
	if not p or not p.Name then return nil end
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
	if not Player or not Player.Name then return false end
	local entry = RoundRolesCache[Player.Name]
	if not entry or entry.Dead == true then
		return false
	end
	return type(entry.Role) == "string" and entry.Role ~= ""
end

FindKnifeMurdererTarget = function()
	for _, p in ipairs(Players:GetPlayers()) do
		if p and p ~= Player and p.Parent ~= nil and PlayerHasKnife(p) then
			local char, hrp, hum = GetCharParts(p)
			if char and (not hum or hum.Health > 0) then
				local targetPart = hrp or char:FindFirstChild("Head")
				if SafeIsA(targetPart, "BasePart") and targetPart.Parent ~= nil then
					return p, targetPart
				end
			end
		end
	end
	return nil, nil
end

local function GetMurdererAimPart(char)
	if not char or char.Parent == nil then return nil end
	local part = char:FindFirstChild("UpperTorso")
		or char:FindFirstChild("Torso")
		or char:FindFirstChild("HumanoidRootPart")
		or char:FindFirstChild("Head")
	return SafeIsA(part, "BasePart") and part or nil
end

local function FindMurdererShootTarget()
	for _, p in ipairs(Players:GetPlayers()) do
		if p and p ~= Player and p.Parent ~= nil and GetPlayerRole(p) == "Murderer" then
			local char, _, hum = GetCharParts(p)
			if char and (not hum or hum.Health > 0) then
				local targetPart = GetMurdererAimPart(char)
				if targetPart and targetPart.Parent ~= nil then
					return p, targetPart
				end
			end
		end
	end

	return FindKnifeMurdererTarget()
end

local function FindSheriffOrHeroTarget()
	for _, p in ipairs(Players:GetPlayers()) do
		if p and p ~= Player and p.Parent ~= nil then
			local role = GetPlayerRole(p)
			if role == "Sheriff" or role == "Hero" then
				local char, hrp, hum = GetCharParts(p)
				if char and (not hum or hum.Health > 0) then
					local targetPart = hrp
						or char:FindFirstChild("UpperTorso")
						or char:FindFirstChild("Torso")
						or char:FindFirstChild("Head")
					if SafeIsA(targetPart, "BasePart") and targetPart.Parent ~= nil then
						return p, targetPart
					end
				end
			end
		end
	end

	for _, p in ipairs(Players:GetPlayers()) do
		if p and p ~= Player and p.Parent ~= nil and p.Name and HasGun(p) then
			local entry = RoundRolesCache[p.Name]
			if not entry or entry.Dead ~= true then
				local char, hrp, hum = GetCharParts(p)
				if char and (not hum or hum.Health > 0) then
					local targetPart = hrp or char:FindFirstChild("Head")
					if SafeIsA(targetPart, "BasePart") and targetPart.Parent ~= nil then
						return p, targetPart
					end
				end
			end
		end
	end

	return nil, nil
end

local function ComputePredictedTargetPosition(targetPart, originPos)
	if not SafeIsA(targetPart, "BasePart") or targetPart.Parent == nil then
		return originPos or Vector3.zero
	end
	local basePos = targetPart.Position
	local vel = Vector3.zero
	pcall(function()
		vel = targetPart.AssemblyLinearVelocity or Vector3.zero
	end)
	local dist = (basePos - (originPos or basePos)).Magnitude
	local leadTime = math.clamp(dist / 160, 0, 0.16)
	return basePos + (vel * leadTime)
end

local function FindMurdererFlingTarget()
	for _, p in ipairs(Players:GetPlayers()) do
		if p and p ~= Player and p.Parent ~= nil and GetPlayerRole(p) == "Murderer" then
			local char, hrp, hum = GetCharParts(p)
			if char and (not hum or hum.Health > 0) then
				local targetPart = hrp
					or char:FindFirstChild("Torso")
					or char:FindFirstChild("UpperTorso")
					or char:FindFirstChild("Head")
				if SafeIsA(targetPart, "BasePart") and targetPart.Parent ~= nil then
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
	if not character or character.Parent == nil then return nil end
	local hrp = character:FindFirstChild("HumanoidRootPart")
	if SafeIsA(hrp, "BasePart") then
		return hrp
	end
	local fallback = character:FindFirstChild("UpperTorso")
		or character:FindFirstChild("Torso")
		or character:FindFirstChild("Head")
	return SafeIsA(fallback, "BasePart") and fallback or nil
end

local function PulseTouchWithTarget(char, targetChar)
	if typeof(firetouchinterest) ~= "function" or not char or not targetChar then
		return
	end
	local myRoot = char:FindFirstChild("HumanoidRootPart") or char:FindFirstChildWhichIsA("BasePart")
	local enemyRoot = targetChar:FindFirstChild("HumanoidRootPart") or targetChar:FindFirstChildWhichIsA("BasePart")
	if SafeIsA(myRoot, "BasePart") and SafeIsA(enemyRoot, "BasePart") then
		pcall(function()
			firetouchinterest(myRoot, enemyRoot, 0)
			firetouchinterest(myRoot, enemyRoot, 1)
		end)
	end
end

local function GetGunRaycastOrigin(gunTool, hrp)
	if gunTool and gunTool.Parent ~= nil then
		local attach = gunTool:FindFirstChild("GunRaycastAttachment", true)
		if SafeIsA(attach, "Attachment") then
			local ok, cf = pcall(function()
				return attach.WorldCFrame
			end)
			if ok and typeof(cf) == "CFrame" then
				return cf
			end
		end
	end
	if SafeIsA(hrp, "BasePart") and hrp.Parent ~= nil then
		return hrp.CFrame
	end
	return CFrame.identity
end

local lastEquipTick = 0
local lastShootTick = 0

UpdateAimbotState = function(allowEquip)
	if not Alive or not Crosshair or Crosshair.Parent == nil then return nil, false end

	if not AimbotSettings.Enabled then
		Crosshair.Visible = false
		return nil, false
	end

	local gunLocation, gunTool = GetGunState()
	if gunLocation == "Equipped" then
		Crosshair.Visible = true
		return gunTool, true
	elseif gunLocation == "Backpack" then
		Crosshair.Visible = false
		if allowEquip and gunTool and gunTool.Parent ~= nil then
			local _, _, hum = GetCharParts(Player)
			if IsAliveHumanoid(hum) and (tick() - lastEquipTick >= 0.35) then
				lastEquipTick = tick()
				pcall(function()
					hum:EquipTool(gunTool)
				end)
			end
		end
		return gunTool, false
	else
		Crosshair.Visible = false
		return nil, false
	end
end

local function GetSelectedTrollHead()
	local target = TrollSettings.TargetPlayer
	if not target or target.Parent == nil then
		target = nil
		for _, p in ipairs(Players:GetPlayers()) do
			if p and p ~= Player and p.Parent ~= nil and GetPlayerRole(p) == "Murderer" then
				target = p
				break
			end
		end
		if not target then
			local knifeTarget = FindKnifeMurdererTarget()
			target = knifeTarget
		end
	end

	if target and target ~= Player and target.Parent ~= nil then
		local char = target.Character
		local head = char and char:FindFirstChild("Head")
		if SafeIsA(head, "BasePart") and head.Parent ~= nil then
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
	if not char or char.Parent == nil or not IsAliveHumanoid(hum) then return end
	CaptureJumpState(hum)

	if not staticModelActive then
		staticModelActive = true
		table.clear(savedPartCollisions)
		for _, part in ipairs(char:GetDescendants()) do
			if part:IsA("BasePart") then
				savedPartCollisions[part] = part.CanCollide
				pcall(function()
					part.CanCollide = false
				end)
			end
		end

		local animateScript = char:FindFirstChild("Animate")
		if animateScript and animateScript:IsA("LocalScript") then
			savedAnimateDisabled = animateScript.Disabled
			pcall(function()
				animateScript.Disabled = true
			end)
		end
	end

	pcall(function()
		hum.PlatformStand = true
		hum.AutoRotate = false
		hum.WalkSpeed = 0
		hum.JumpPower = 0
		hum.JumpHeight = 0

		local animator = hum:FindFirstChildOfClass("Animator")
		if animator then
			for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
				pcall(function()
					track:Stop(0)
				end)
			end
		end
	end)
end

RestoreStaticModelState = function()
	if not staticModelActive then return end
	staticModelActive = false
	smilePhase = 0
	evilPhase = 0

	local char, _, hum = GetCharParts(Player)
	if char and char.Parent ~= nil then
		for part, wasCollidable in pairs(savedPartCollisions) do
			if part and part.Parent ~= nil then
				pcall(function()
					part.CanCollide = wasCollidable
				end)
			end
		end

		local animateScript = char:FindFirstChild("Animate")
		if animateScript and animateScript:IsA("LocalScript") and savedAnimateDisabled ~= nil then
			pcall(function()
				animateScript.Disabled = savedAnimateDisabled
			end)
		end

		if hum and hum.Parent ~= nil then
			pcall(function()
				hum.PlatformStand = false
				hum.AutoRotate = true
				hum.WalkSpeed = BASE_SPEED
			end)
			RestoreJumpState(hum)
		end
	end

	table.clear(savedPartCollisions)
	savedAnimateDisabled = nil
end

local function GetCycleAngularSpeed(speedValue)
	local val = tonumber(speedValue) or BASE_SPEED
	local baseRate = 6.0
	if val <= BASE_SPEED then
		local ratio = math.clamp(val / BASE_SPEED, 0.05, 1)
		return baseRate * ratio
	else
		local bonus = (val - BASE_SPEED) / (MAX_SPEED - BASE_SPEED)
		return baseRate * (1 + (bonus * 3.0))
	end
end

local function UpdateTrollModes(dt, advancePhase)
	local anyEnabled = TrollSettings.SmileEnabled or TrollSettings.EvilSmileEnabled
	local char, myHRP, myHum = GetCharParts(Player)
	if not anyEnabled or not char or not myHRP or not IsAliveHumanoid(myHum) then
		if staticModelActive then
			RestoreStaticModelState()
		end
		return
	end

	local targetHead = GetSelectedTrollHead()
	if not targetHead or targetHead.Parent == nil then
		if staticModelActive then
			RestoreStaticModelState()
		end
		return
	end

	ApplyStaticModelState(char, myHum)

	local stepDt = math.clamp(tonumber(dt) or (1 / 60), 0, 0.1)
	local activeCFrame = nil

	if TrollSettings.EvilSmileEnabled then
		if advancePhase ~= false then
			local evilAngularSpeed = GetCycleAngularSpeed(TrollSettings.EvilSpeed)
			evilPhase = (evilPhase + stepDt * evilAngularSpeed) % (math.pi * 2)
		end

		local pullBackOffset = ((1 - math.cos(evilPhase)) * 0.5) * 1.0
		local lookVec = targetHead.CFrame.LookVector
		local flatLook = Vector3.new(lookVec.X, 0, lookVec.Z)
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
		local lookVec = targetHead.CFrame.LookVector
		local flatLook = Vector3.new(lookVec.X, 0, lookVec.Z)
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

	if activeCFrame and myHRP and myHRP.Parent ~= nil then
		pcall(function()
			myHRP.AssemblyLinearVelocity = Vector3.zero
			myHRP.AssemblyAngularVelocity = Vector3.zero
			myHRP.CFrame = activeCFrame
		end)
	end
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
	if not SafeIsA(hum, "Humanoid") then return end
	pcall(function()
		local animator = hum:FindFirstChildOfClass("Animator")
		if animator then
			for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
				pcall(function()
					track:Stop(0)
				end)
			end
		end
	end)
end

local function ZeroCharacterMomentum(char, hrp)
	if SafeIsA(hrp, "BasePart") and hrp.Parent ~= nil then
		pcall(function()
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.AssemblyAngularVelocity = Vector3.zero
		end)
	end
	if char and char.Parent ~= nil then
		for _, part in ipairs(char:GetDescendants()) do
			if part:IsA("BasePart") then
				pcall(function()
					part.AssemblyLinearVelocity = Vector3.zero
					part.AssemblyAngularVelocity = Vector3.zero
				end)
			end
		end
	end
end

local function ApplyCoinFlightBodyNoClip(char)
	if not char or char.Parent == nil then return end
	if not coinFlightNoClipActive then
		coinFlightNoClipActive = true
		table.clear(coinFlightCollisions)
		table.clear(coinFlightMassless)

		local animateScript = char:FindFirstChild("Animate")
		if animateScript and animateScript:IsA("LocalScript") then
			coinFlightAnimateState = animateScript.Disabled
			pcall(function()
				animateScript.Disabled = true
			end)
		end
	end

	for _, part in ipairs(char:GetDescendants()) do
		if part:IsA("BasePart") then
			if coinFlightCollisions[part] == nil then
				coinFlightCollisions[part] = part.CanCollide
			end
			pcall(function()
				part.CanCollide = false
			end)
			if part.Name ~= "HumanoidRootPart" and coinFlightMassless[part] == nil then
				coinFlightMassless[part] = part.Massless
				pcall(function()
					part.Massless = true
				end)
			end
		end
	end
end

local function RestoreCoinFlightBodyCollision(char)
	if not coinFlightNoClipActive then return end
	coinFlightNoClipActive = false

	if char and char.Parent ~= nil then
		for part, wasCollidable in pairs(coinFlightCollisions) do
			if part and part.Parent ~= nil then
				pcall(function()
					part.CanCollide = wasCollidable
				end)
			end
		end

		for part, wasMassless in pairs(coinFlightMassless) do
			if part and part.Parent ~= nil then
				pcall(function()
					part.Massless = wasMassless
				end)
			end
		end

		local animateScript = char:FindFirstChild("Animate")
		if animateScript and animateScript:IsA("LocalScript") and coinFlightAnimateState ~= nil then
			pcall(function()
				animateScript.Disabled = coinFlightAnimateState
			end)
		end
	end

	table.clear(coinFlightCollisions)
	table.clear(coinFlightMassless)
	coinFlightAnimateState = nil
end

local function LockCharacterPhysicsForFlight(char, hrp, hum)
	if IsAliveHumanoid(hum) then
		CaptureJumpState(hum)
		pcall(function()
			hum.AutoRotate = false
			hum.PlatformStand = false
			hum.Sit = false
			hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
			hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
			hum:SetStateEnabled(Enum.HumanoidStateType.GettingUp, false)
			hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
		end)
		StopCoinAnimations(hum)
	end
	ZeroCharacterMomentum(char, hrp)
end

local function RestoreCharacterPhysicsAfterFlight(char, hum)
	RestoreCoinFlightBodyCollision(char)
	if IsAliveHumanoid(hum) then
		pcall(function()
			hum.AutoRotate = true
			hum.PlatformStand = false
			hum.WalkSpeed = BASE_SPEED
		end)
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
	end
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	ZeroCharacterMomentum(char, hrp)
end

StopTargetedFling = function()
	local anchor = FlingActionState.AnchorCFrame
	FlingActionState.Active = false
	FlingActionState.Mode = nil
	FlingActionState.AnchorCFrame = nil
	FlingActionState.StartedAt = 0
	FlingActionState.Phase = 0

	local char, hrp, hum = GetCharParts(Player)
	if typeof(anchor) == "CFrame" and hrp and hrp.Parent ~= nil then
		pcall(function()
			hrp.CFrame = anchor
		end)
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

	local elapsed = tick() - (FlingActionState.StartedAt or tick())
	if elapsed > 1.9 then
		StopTargetedFling()
		return false
	end

	local targetPlayer
	if FlingActionState.Mode == "SheriffHero" then
		targetPlayer = FindSheriffOrHeroTarget()
	elseif FlingActionState.Mode == "Murderer" then
		targetPlayer = FindMurdererFlingTarget()
	end

	local targetChar = targetPlayer and targetPlayer.Character
	local targetPart = GetFlingRootPart(targetChar)
	local targetHum = targetChar and targetChar:FindFirstChildOfClass("Humanoid")

	if not targetPlayer or not targetPart or targetPart.Parent == nil or (targetHum and targetHum.Health <= 0) then
		if elapsed > 0.25 then
			StopTargetedFling()
		end
		return false
	end

	local stepDt = math.clamp(tonumber(dt) or (1 / 60), 0, 0.1)
	FlingActionState.Phase = ((FlingActionState.Phase or 0) + stepDt * 180) % (math.pi * 2)

	RestoreCoinFlightBodyCollision(char)
	if char and char.Parent ~= nil then
		for _, part in ipairs(char:GetDescendants()) do
			if part:IsA("BasePart") then
				pcall(function()
					part.CanCollide = true
				end)
			end
		end
	end

	if IsAliveHumanoid(hum) then
		pcall(function()
			hum.AutoRotate = false
			hum.PlatformStand = false
		end)
		StopCoinAnimations(hum)
	end

	local targetVel = Vector3.zero
	pcall(function()
		targetVel = targetPart.AssemblyLinearVelocity or Vector3.zero
	end)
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
	if hrp and hrp.Parent ~= nil then
		pcall(function()
			hrp.CFrame = CFrame.new(leadPos + strikeOffset)
				* CFrame.Angles(angle * 8, angle * 9, angle * 8)
			hrp.AssemblyAngularVelocity = Vector3.new(35000, 35000, 35000)
			hrp.AssemblyLinearVelocity = strikeVelocity
		end)
	end

	PulseTouchWithTarget(char, targetChar)

	return true
end

StopCoinFarmFlight = function()
	ClearLockedCoin()
	flingPhase = 0
	killAllAnchorCFrame = nil
	lastKnifeAttackTick = 0
	local char, _, hum = GetCharParts(Player)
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
	if not FarmingSettings.AutoFarmCoin and typeof(StopCoinFarmFlight) == "function" then
		StopCoinFarmFlight()
	end
end

local function FindFullBagIcon()
	local currentGui = Player and Player:FindFirstChild("PlayerGui")
	local mainGui = currentGui and currentGui:FindFirstChild("MainGUI")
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
	if not obj or obj.Parent == nil then return false end
	if obj:IsA("GuiObject") and not obj.Visible then
		return false
	end

	local currentGui = Player and Player:FindFirstChild("PlayerGui")
	local current = obj.Parent
	while current and current ~= currentGui do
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
	if not IsKnifeTool(knifeTool) then
		return false
	end
	if knifeTool:GetAttribute("Disabled") == true then
		return false
	end
	return true
end

local function GetKnifeCooldown(knifeTool)
	local defaultCooldown = 0.25

	if IsKnifeTool(knifeTool) then
		for _, attrName in ipairs({ "Cooldown", "AttackCooldown", "KnifeCooldown", "StabCooldown", "SwingCooldown" }) do
			local attrVal = knifeTool:GetAttribute(attrName)
			if type(attrVal) == "number" and attrVal > 0 and attrVal <= 5 then
				defaultCooldown = attrVal
				break
			end
		end

		if defaultCooldown == 0.25 then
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

local function FindUsableKnifeTool()
	local backpack = Player and Player:FindFirstChildOfClass("Backpack")
	if backpack then
		for _, item in ipairs(backpack:GetChildren()) do
			if IsKnifeTool(item) and IsKnifeUsable(item) then
				return item, false
			end
		end
	end

	local char = Player and Player.Character
	if char and char.Parent ~= nil then
		for _, item in ipairs(char:GetChildren()) do
			if IsKnifeTool(item) and IsKnifeUsable(item) then
				return item, true
			end
		end
	end

	return nil, false
end

local function TriggerKnifeStab(knifeTool, targetPart)
	if not IsKnifeUsable(knifeTool) or not SafeIsA(targetPart, "BasePart") or targetPart.Parent == nil then
		return
	end

	pcall(function()
		knifeTool:Activate()
	end)

	local eventsFolder = knifeTool:FindFirstChild("Events")
	local stabEvent = (eventsFolder and eventsFolder:FindFirstChild("KnifeStabbed"))
		or knifeTool:FindFirstChild("KnifeStabbed", true)
	if SafeIsA(stabEvent, "RemoteEvent") then
		pcall(function()
			stabEvent:FireServer()
		end)
	end

	local handleTouchedEvent = (eventsFolder and eventsFolder:FindFirstChild("HandleTouched"))
		or knifeTool:FindFirstChild("HandleTouched", true)
	if SafeIsA(handleTouchedEvent, "RemoteEvent") then
		pcall(function()
			handleTouchedEvent:FireServer(targetPart)
		end)
	end

	local handle = knifeTool:FindFirstChild("Handle")
	if SafeIsA(handle, "BasePart") and handle.Parent ~= nil and typeof(firetouchinterest) == "function" then
		pcall(function()
			firetouchinterest(handle, targetPart, 0)
			firetouchinterest(handle, targetPart, 1)
		end)
	end
end

local function CollectAliveTargets()
	local aliveTargets = {}

	for _, p in ipairs(Players:GetPlayers()) do
		if p and p ~= Player and p.Parent ~= nil and p.Name then
			local char, hrp, hum = GetCharParts(p)
			if char then
				local entry = RoundRolesCache[p.Name]
				local isDeadInRound = entry and entry.Dead == true
				local invalidRoleInActiveRound = next(RoundRolesCache) ~= nil and (not entry or not entry.Role or entry.Role == "")

				if not isDeadInRound and not invalidRoleInActiveRound then
					local part = hrp
						or char:FindFirstChild("UpperTorso")
						or char:FindFirstChild("Torso")
						or char:FindFirstChild("Head")

					if IsAliveHumanoid(hum) and SafeIsA(part, "BasePart") and part.Parent ~= nil then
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
	end

	return aliveTargets
end

local function IsTargetStillAlive(entry)
	if type(entry) ~= "table" or not entry.Player or entry.Player.Parent == nil or not entry.Player.Name then
		return false
	end
	local char = entry.Player.Character
	if not char or char.Parent == nil then
		return false
	end
	local roleEntry = RoundRolesCache[entry.Player.Name]
	if roleEntry and roleEntry.Dead == true then
		return false
	end
	if not IsAliveHumanoid(entry.Humanoid) then
		return false
	end
	if not SafeIsA(entry.Part, "BasePart") or entry.Part.Parent == nil then
		return false
	end
	return true
end

local function ExecuteKnifeKillAllLoop(char, hrp, hum, anchorCFrame)
	if not char or not hrp or not IsAliveHumanoid(hum) or typeof(anchorCFrame) ~= "CFrame" then
		return false, false
	end

	local knifeTool, equipped = FindUsableKnifeTool()
	if not knifeTool then
		return false, false
	end

	local targets = CollectAliveTargets()
	if #targets == 0 then
		if hrp and hrp.Parent ~= nil then
			pcall(function()
				hrp.CFrame = anchorCFrame
			end)
			ZeroCharacterMomentum(char, hrp)
		end
		return false, true
	end

	RestoreCoinFlightBodyCollision(char)
	LockCharacterPhysicsForFlight(char, hrp, hum)

	if not equipped then
		if tick() - lastKnifeEquipTick >= 0.08 then
			lastKnifeEquipTick = tick()
			pcall(function()
				hum:EquipTool(knifeTool)
			end)
		end
		return true, false
	end

	local knifeCooldown = GetKnifeCooldown(knifeTool)
	if tick() - lastKnifeAttackTick < knifeCooldown then
		return true, false
	end

	local strikePoint = anchorCFrame.Position + (anchorCFrame.LookVector * 1.8)
	if hrp and hrp.Parent ~= nil then
		pcall(function()
			hrp.CFrame = CFrame.lookAt(anchorCFrame.Position, strikePoint)
		end)
		ZeroCharacterMomentum(char, hrp)
	end

	local handle = knifeTool and knifeTool:FindFirstChild("Handle")
	if SafeIsA(handle, "BasePart") and handle.Parent ~= nil and not handle.Anchored then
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
				if SafeIsA(targetRoot, "BasePart") and targetRoot.Parent ~= nil and not targetRoot.Anchored then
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
		lastKnifeAttackTick = tick()
	end

	if #CollectAliveTargets() == 0 and hrp and hrp.Parent ~= nil then
		pcall(function()
			hrp.CFrame = anchorCFrame
		end)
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

	if not char or not hrp or not IsAliveHumanoid(hum) then
		return false
	end

	local knifeTool = FindUsableKnifeTool()
	if not knifeTool then
		StopManualKillAll()
		return false
	end

	if not manualKillAllAnchorCFrame then
		manualKillAllAnchorCFrame = hrp.CFrame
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

	if not char or not hrp or not IsAliveHumanoid(hum) then
		return false
	end

	local knifeTool = FindUsableKnifeTool()
	if not knifeTool then
		killAllAnchorCFrame = nil
		lastKnifeAttackTick = 0
		return false
	end

	if not killAllAnchorCFrame then
		killAllAnchorCFrame = hrp.CFrame
	end

	local keepGoing, finishedAll = ExecuteKnifeKillAllLoop(char, hrp, hum, killAllAnchorCFrame)
	if finishedAll or not keepGoing then
		killAllAnchorCFrame = nil
		return false
	end

	return true
end

local function FireGunAtPosition(gunTool, hrp, aimPos)
	if not IsGunTool(gunTool) or typeof(aimPos) ~= "Vector3" then return end
	local originCFrame = GetGunRaycastOrigin(gunTool, hrp)
	local targetCFrame = CFrame.new(aimPos)

	local shootEvent = gunTool:FindFirstChild("Shoot", true)
	if SafeIsA(shootEvent, "RemoteEvent") then
		pcall(function()
			shootEvent:FireServer(originCFrame, targetCFrame)
		end)
	else
		pcall(function()
			gunTool:Activate()
		end)
	end
end

local function TryAutoShootMurdererWhenFullBag(char, hrp, hum)
	if not FarmingSettings.ShootMurdererWhenFullBag then
		return false
	end

	if not char or not hrp or not IsAliveHumanoid(hum) then
		return false
	end

	local _, targetPart = FindMurdererShootTarget()
	if not SafeIsA(targetPart, "BasePart") or targetPart.Parent == nil then
		return false
	end

	local gunTool, equipped = FindGunTool()
	if not gunTool then
		return false
	end

	if not equipped then
		if tick() - lastEquipTick >= 0.2 then
			lastEquipTick = tick()
			pcall(function()
				hum:EquipTool(gunTool)
			end)
		end
		return true
	end

	if tick() - lastShootTick < 0.35 then
		return true
	end

	if typeof(ShootAtMurderer) ~= "function" then
		return false
	end

	local savedCFrame = hrp.CFrame
	pcall(function()
		hrp.CFrame = CFrame.new(targetPart.Position)
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.AssemblyAngularVelocity = Vector3.zero
	end)

	ShootAtMurderer()

	if savedCFrame and hrp and hrp.Parent ~= nil then
		SpawnTracked(function()
			RunService.Heartbeat:Wait()
			if Alive and hrp and hrp.Parent ~= nil and savedCFrame then
				pcall(function()
					hrp.CFrame = savedCFrame
					hrp.AssemblyLinearVelocity = Vector3.zero
					hrp.AssemblyAngularVelocity = Vector3.zero
				end)
			end
		end)
	end

	return true
end

local function UpdateFlingMurderer(char, hrp, hum, dt)
	local targetPlayer, targetPart = FindMurdererFlingTarget()
	if not targetPlayer or not SafeIsA(targetPart, "BasePart") or targetPart.Parent == nil then
		return false
	end

	local stepDt = math.clamp(tonumber(dt) or (1 / 60), 0, 0.1)
	flingPhase = ((flingPhase or 0) + stepDt * 40) % (math.pi * 2)

	RestoreCoinFlightBodyCollision(char)
	if char and char.Parent ~= nil then
		for _, part in ipairs(char:GetDescendants()) do
			if part:IsA("BasePart") then
				pcall(function()
					part.CanCollide = true
				end)
			end
		end
	end

	if IsAliveHumanoid(hum) then
		pcall(function()
			hum.AutoRotate = false
			hum.PlatformStand = false
		end)
		StopCoinAnimations(hum)
	end

	local targetHRP = targetPlayer.Character and targetPlayer.Character:FindFirstChild("HumanoidRootPart")
	local targetVel = Vector3.zero
	if SafeIsA(targetHRP, "BasePart") then
		pcall(function()
			targetVel = targetHRP.AssemblyLinearVelocity or Vector3.zero
		end)
	end

	local leadPos = targetPart.Position + (targetVel * 0.08)
	local offset = Vector3.new(
		math.cos(flingPhase) * 0.9,
		math.sin(flingPhase * 2) * 0.35,
		math.sin(flingPhase) * 0.9
	)

	if hrp and hrp.Parent ~= nil then
		pcall(function()
			hrp.CFrame = CFrame.lookAt(leadPos + offset, targetPart.Position)
			hrp.AssemblyAngularVelocity = Vector3.new(2500, 2500, 2500)
			hrp.AssemblyLinearVelocity = Vector3.new(
				math.cos(flingPhase) * 180,
				120,
				math.sin(flingPhase) * 180
			)
		end)
	end

	return true
end

local function IsValidCoinVisual(visual)
	return SafeIsA(visual, "BasePart")
		and visual.Parent ~= nil
		and visual:IsDescendantOf(Workspace)
end

local function FindCoinVisualPart(entry)
	if not entry or entry.Parent == nil or not entry:IsDescendantOf(Workspace) then
		return nil
	end

	if entry:IsA("BasePart") and entry.Name == "CoinVisual" then
		return entry
	end

	local visual = entry:FindFirstChild("CoinVisual", true)
	if IsValidCoinVisual(visual) then
		return visual
	end

	return nil
end

local function GetSortedCoinVisuals(fromPos)
	local entries = {}
	local seen = {}
	local origin = typeof(fromPos) == "Vector3" and fromPos or Vector3.zero

	local function AddVisual(visual)
		if IsValidCoinVisual(visual) and not seen[visual] then
			seen[visual] = true
			table.insert(entries, {
				Part = visual,
				Dist = (visual.Position - origin).Magnitude
			})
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
		return a.Dist < b.Dist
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

	local char, hrp, hum = GetCharParts(Player)
	if not char or not hrp or not IsAliveHumanoid(hum) then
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
		local sortedCoins = GetSortedCoinVisuals(hrp.Position)
		local targetEntry = sortedCoins[1]
		lockedCoinVisual = targetEntry and targetEntry.Part or nil
	end

	if not IsValidCoinVisual(lockedCoinVisual) then
		ClearLockedCoin()
		RestoreCoinFlightBodyCollision(char)
		return
	end

	ApplyCoinFlightBodyNoClip(char)
	LockCharacterPhysicsForFlight(char, hrp, hum)

	local stepDt = math.clamp(tonumber(dt) or (1 / 60), 0, 0.1)
	local currentPos = hrp.Position
	local baseCoinPos = lockedCoinVisual.Position
	local targetPos = FarmingSettings.UndergroundMode
		and (baseCoinPos + Vector3.new(0, UNDERGROUND_Y_OFFSET, 0))
		or baseCoinPos

	local delta = targetPos - currentPos
	local distance = delta.Magnitude

	local flightSpeed = tonumber(FarmingSettings.FarmSpeed) or BASE_SPEED
	pcall(function()
		hum.WalkSpeed = flightSpeed
	end)
	local stepDist = flightSpeed * stepDt

	local reachedCoin = false
	local nextPos
	local touchRadius = FarmingSettings.UndergroundMode and 1.8 or 1.5
	if distance <= touchRadius or distance <= stepDist or distance < 0.001 then
		nextPos = FarmingSettings.UndergroundMode and baseCoinPos or targetPos
		reachedCoin = true
	else
		nextPos = currentPos + (delta.Unit * stepDist)
	end

	if hrp and hrp.Parent ~= nil then
		pcall(function()
			if FarmingSettings.UndergroundMode then
				local lookAhead = nextPos + Vector3.new(0, 1, 0)
				hrp.CFrame = CFrame.lookAt(nextPos, lookAhead)
			else
				local moveDir = baseCoinPos - nextPos
				if moveDir.Magnitude > 0.001 then
					hrp.CFrame = CFrame.lookAt(nextPos, nextPos + moveDir.Unit)
				else
					hrp.CFrame = CFrame.new(nextPos)
				end
			end
		end)
	end

	ZeroCharacterMomentum(char, hrp)

	if reachedCoin then
		ClearLockedCoin()
		RestoreCoinFlightBodyCollision(char)
	end
end

local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes")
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

			local p = Players:FindFirstChild(playerName)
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
		local p = Players:FindFirstChild(playerName)
		if not p then
			RoundRolesCache[playerName] = nil
		end
	end

	SyncHeroStates()

	if typeof(UpdateESP) == "function" then
		UpdateESP()
	end
end

if gameplayFolder then
	local loadingMapEvent = gameplayFolder:FindFirstChild("LoadingMap")
	if SafeIsA(loadingMapEvent, "RemoteEvent") then
		Connect(loadingMapEvent.OnClientEvent, function()
			ResetForNewMap()
		end)
	end

	local fadeEvent = gameplayFolder:FindFirstChild("Fade")
	if SafeIsA(fadeEvent, "RemoteEvent") then
		Connect(fadeEvent.OnClientEvent, function(data)
			IngestRolesTable(data, true)
		end)
	end

	local playerDataChangedEvent = gameplayFolder:FindFirstChild("PlayerDataChanged")
	if SafeIsA(playerDataChangedEvent, "RemoteEvent") then
		Connect(playerDataChangedEvent.OnClientEvent, function(data)
			IngestRolesTable(data, false)
		end)
	end

	local roundStartEvent = gameplayFolder:FindFirstChild("RoundStart")
	if SafeIsA(roundStartEvent, "RemoteEvent") then
		Connect(roundStartEvent.OnClientEvent, function(_, data)
			IngestRolesTable(data, true)
		end)
	end
end

SpawnTracked(function()
	while Alive do
		task.wait(0.5)
		if not Alive then break end

		local hasAnyGunDrop = false
		pcall(function()
			for _, obj in ipairs(Workspace:GetDescendants()) do
				if obj.Name == "GunDrop" and obj:IsA("BasePart") and obj.Parent ~= nil then
					hasAnyGunDrop = true
					if not TrackedDrops[obj] then
						TrackedDrops[obj] = true
						Connect(obj.Touched, function(hit)
							if not Alive or not hit or hit.Parent == nil then return end
							local char = hit.Parent
							local hum = char:FindFirstChildOfClass("Humanoid")
							if IsAliveHumanoid(hum) then
								local p = Players:GetPlayerFromCharacter(char)
								local roleEntry = (p and p.Name) and RoundRolesCache[p.Name] or nil
								if p and roleEntry and roleEntry.Role == "Innocent" and not roleEntry.Dead then
									if IsSheriffDead() or not HasAnyAliveHero() then
										HeroPlayers[p] = true
										if typeof(UpdateESP) == "function" then
											UpdateESP()
										end
									end
								end
							end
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
		if not gunDrop or gunDrop.Parent == nil then
			task.wait(0.2)
		else
			local char, hrp, hum = GetCharParts(Player)
			if AutoGrabSettings.Enabled and gunDrop and gunDrop.Parent ~= nil and char and hrp and IsAliveHumanoid(hum) then
				local myRole = GetPlayerRole(Player)
				if myRole == "Innocent" and not HasGun(Player) then
					local originalCFrame = hrp.CFrame

					pcall(function()
						hrp.CFrame = gunDrop.CFrame + Vector3.new(0, 2, 0)
					end)

					DelayTracked(0.1, function()
						local _, currentHRP = GetCharParts(Player)
						if Alive and currentHRP and currentHRP.Parent ~= nil and originalCFrame then
							pcall(function()
								currentHRP.CFrame = originalCFrame
							end)
						end
					end)

					while Alive and gunDrop and gunDrop.Parent ~= nil do
						task.wait(0.1)
					end
				end
			end
			task.wait(0.1)
		end
	end
end)

ShootAtMurderer = function()
	if tick() - lastShootTick < 0.35 then return end

	local char, hrp, hum = GetCharParts(Player)
	if not char or not hrp or not IsAliveHumanoid(hum) then return end

	local gunTool, equipped = FindGunTool()
	if not gunTool then return end

	if not equipped then
		if tick() - lastEquipTick >= 0.2 then
			lastEquipTick = tick()
			pcall(function()
				hum:EquipTool(gunTool)
			end)
		end
		task.wait(0.1)
		if not Alive then return end
		char, hrp, hum = GetCharParts(Player)
		if not char or not hrp or not IsAliveHumanoid(hum) then return end
		gunTool, equipped = FindGunTool()
		if not gunTool or not equipped then return end
	end

	local _, targetPart = FindMurdererShootTarget()
	if not SafeIsA(targetPart, "BasePart") or targetPart.Parent == nil then return end

	lastShootTick = tick()
	local originPos = GetGunRaycastOrigin(gunTool, hrp).Position
	local predictedAimPos = ComputePredictedTargetPosition(targetPart, originPos)
	FireGunAtPosition(gunTool, hrp, predictedAimPos)
end

MakeDraggableActionButton(KillAllActionButton, function()
	if not MurdererCombatSettings.KillAllButtonEnabled then return end
	MurdererCombatSettings.KillAllTriggered = true
end)

MakeDraggableActionButton(ShootButton, function()
	ShootAtMurderer()
end)

UpdateESP = function()
	if not Alive then return end

	for _, p in ipairs(Players:GetPlayers()) do
		if p and p ~= Player and p.Parent ~= nil then
			local char, hrp = GetCharParts(p)
			if char and hrp then
				local roleType = GetPlayerRole(p)
				local isEnabledForRole =
					(roleType == "Murderer" and ESP_Settings.Murderer) or
					(roleType == "Hero" and ESP_Settings.Hero) or
					(roleType == "Sheriff" and ESP_Settings.Sheriff) or
					(roleType == "Innocent" and ESP_Settings.Innocent)

				if isEnabledForRole and roleType then
					local existing = ActiveESPObjects[p]
					local needsRebuild = not existing
						or existing.Role ~= roleType
						or not existing.Highlight
						or existing.Highlight.Parent ~= char
						or not existing.Billboard
						or existing.Billboard.Parent ~= char
						or not existing.Label

					if needsRebuild then
						RemoveESP(p)
						local highlight = Instance.new("Highlight")
						highlight.Adornee = char
						highlight.Parent = char
						highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
						highlight.OutlineColor = Color3.new(1, 1, 1)
						highlight.OutlineTransparency = 0
						highlight.FillTransparency = 0.55

						local billboard = Instance.new("BillboardGui")
						billboard.Size = UDim2.fromOffset(260, 30)
						billboard.StudsOffset = Vector3.new(0, 3, 0)
						billboard.AlwaysOnTop = true
						billboard.Adornee = char:FindFirstChild("Head") or hrp
						billboard.Parent = char

						local label = Instance.new("TextLabel")
						label.Size = UDim2.new(1, 0, 1, 0)
						label.BackgroundTransparency = 1
						label.TextSize = 15
						label.Font = Enum.Font.GothamBold
						label.TextStrokeTransparency = 0.2
						label.Parent = billboard

						ActiveESPObjects[p] = {
							Highlight = highlight,
							Billboard = billboard,
							Label = label,
							Role = roleType
						}
					end

					local espData = ActiveESPObjects[p]
					if espData and espData.Highlight and espData.Label then
						espData.Highlight.OutlineColor = Color3.new(1, 1, 1)

						if roleType == "Murderer" then
							local espColor = Colors.Red
							espData.Highlight.FillColor = espColor
							espData.Label.Text = IsHoldingKnife(p) and "[Murderer equips knife]" or "[Murderer]"
							espData.Label.TextColor3 = espColor
						elseif roleType == "Sheriff" then
							local espColor = Colors.Blue
							espData.Highlight.FillColor = espColor
							espData.Label.Text = "[Sheriff]"
							espData.Label.TextColor3 = espColor
						elseif roleType == "Hero" then
							local espColor = Colors.Yellow
							espData.Highlight.FillColor = espColor
							espData.Label.Text = "[Hero]"
							espData.Label.TextColor3 = espColor
						elseif roleType == "Innocent" then
							local espColor = Colors.Green
							espData.Highlight.FillColor = espColor
							espData.Label.Text = "[Innocent]"
							espData.Label.TextColor3 = espColor
						end
					end
				else
					RemoveESP(p)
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
	while Alive do
		task.wait(0.15)
		if not Alive then break end
		if typeof(UpdateESP) == "function" then
			UpdateESP()
		end
	end
end)

Connect(RunService.Heartbeat, function(dt)
	if not Alive then return end
	UpdateTrollModes(dt, true)

	local char, hrp, hum = GetCharParts(Player)
	if not char or not hrp or not IsAliveHumanoid(hum) then
		return
	end

	if FlingActionState.Active then
		UpdateTargetedFling(char, hrp, hum, dt)
		return
	end

	local didManualKillAll = false
	if MurdererCombatSettings.KillAllButtonEnabled and MurdererCombatSettings.KillAllTriggered then
		didManualKillAll = TryManualKillAll(char, hrp, hum)
	end

	if not didManualKillAll then
		UpdateCoinAutoFarm(dt)
	end
end)

Connect(RunService.RenderStepped, function(dt)
	if not Alive then return end

	UpdateTrollModes(dt, false)

	local rainbow = Color3.fromHSV((tick() * 0.25) % 1, 0.85, 1)
	if RainbowOutline and MainStroke then
		MainStroke.Color = rainbow
	end

	if RainbowTheme then
		local darkRainbow = rainbow:Lerp(Color3.fromRGB(15, 15, 20), 0.45)
		local darkerRainbow = rainbow:Lerp(Color3.fromRGB(10, 10, 15), 0.65)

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
			if rec and rec.Button and rec.Stroke then
				rec.Button.BackgroundColor3 = darkRainbow
				rec.Stroke.Color = rainbow
			end
		end

		for _, record in ipairs(ToggleRecords) do
			if record and record.Row and record.Button and record.Stroke then
				record.Row.BackgroundColor3 = darkRainbow
				if record.Enabled then
					record.Button.BackgroundColor3 = rainbow
				else
					record.Button.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
				end
				record.Stroke.Color = Color3.fromRGB(0, 0, 0)
				record.Stroke.Transparency = 0
			end
		end

		for _, record in ipairs(AccordionRecords) do
			if record and record.Container then
				record.Container.BackgroundColor3 = darkRainbow
			end
		end
	end

	local currentCamera = Workspace.CurrentCamera
	local _, hasGunInHand = UpdateAimbotState(true)
	local char, hrp = GetCharParts(Player)
	if AimbotSettings.Enabled and hasGunInHand and char and hrp and currentCamera and currentCamera.Parent ~= nil then
		local _, targetPart = FindMurdererShootTarget()
		if SafeIsA(targetPart, "BasePart") and targetPart.Parent ~= nil then
			pcall(function()
				currentCamera.CFrame = CFrame.new(currentCamera.CFrame.Position, targetPart.Position)
			end)
		end
	end
end)

local dragging = false
local dragStart
local startPosition
local dragInput

if Header then
	Connect(Header.InputBegan, function(input)
		if input and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) and Main then
			dragging = true
			dragStart = input.Position
			startPosition = Main.Position
			dragInput = input
		end
	end)
end

Connect(UIS.InputChanged, function(input)
	if dragging and input and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) and Main and dragStart and startPosition then
		local delta = input.Position - dragStart
		Main.Position = UDim2.new(
			startPosition.X.Scale, startPosition.X.Offset + delta.X,
			startPosition.Y.Scale, startPosition.Y.Offset + delta.Y
		)
	end
end)

Connect(UIS.InputEnded, function(input)
	if input and (input == dragInput or input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
		dragging = false
		dragInput = nil
	end
end)

local function SetupPlayer(p)
	if not p then return end
	Connect(p.CharacterRemoving, function()
		if p == Player then
			savedJumpState = nil
			if typeof(StopTargetedFling) == "function" then pcall(StopTargetedFling) end
			if typeof(StopManualKillAll) == "function" then pcall(StopManualKillAll) end
			if typeof(StopCoinFarmFlight) == "function" then pcall(StopCoinFarmFlight) end
		end
		RemoveESP(p)
		HeroPlayers[p] = nil
	end)
	Connect(p.CharacterAdded, function()
		if p == Player then
			savedJumpState = nil
			if typeof(StopTargetedFling) == "function" then pcall(StopTargetedFling) end
			if typeof(StopManualKillAll) == "function" then pcall(StopManualKillAll) end
			if typeof(StopCoinFarmFlight) == "function" then pcall(StopCoinFarmFlight) end
		end
		RemoveESP(p)
		HeroPlayers[p] = nil
		DelayTracked(0.1, function()
			if Alive and typeof(UpdateESP) == "function" then
				UpdateESP()
			end
		end)
	end)
end

for _, p in ipairs(Players:GetPlayers()) do
	SetupPlayer(p)
end

Connect(Players.PlayerAdded, function(p)
	SetupPlayer(p)
end)

Connect(Players.PlayerRemoving, function(p)
	if not p then return end
	RemoveESP(p)
	if p.Name then
		RoundRolesCache[p.Name] = nil
	end
	HeroPlayers[p] = nil
end)

if CloseButton then
	Connect(CloseButton.Activated, function()
		Cleanup()
	end)
end

ApplyTransparency()
ApplyNormalTheme()
