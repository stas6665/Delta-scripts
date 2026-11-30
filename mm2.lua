local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local UIS = game:GetService("UserInputService")

local Player = Players.LocalPlayer
local PlayerGui = Player:WaitForChild("PlayerGui")

local S = {
	Alive = true,
	Accent = Color3.fromRGB(220, 45, 55),
	OutlineColor = Color3.fromRGB(220, 45, 55),
	RainbowOutline = false,
	RainbowTheme = false,
	Transparency = 0,
	SettingsOpen = false,
	Minimized = false,
	SavedJump = nil,
	LastEquip = 0,
	LastShoot = 0,
	StaticActive = false,
	StaticCollisions = {},
	StaticAnimate = nil,
	SmilePhase = 0,
	EvilPhase = 0,
	FarmNoClip = false,
	FarmCollisions = {},
	FarmMassless = {},
	FarmAnimate = nil,
	LockedCoin = nil,
	FlingPhase = 0,
	LastKnifeEquip = 0,
	LastKnifeAttack = 0,
	KillAllAnchor = nil,
	ManualKillAllActive = false,
	ManualKillAllAnchor = nil,
	ESP = {Sheriff = false, Murderer = false, Innocent = false, Hero = false},
	Aimbot = {Enabled = false},
	ShootBtn = {Enabled = false},
	AutoGrab = {Enabled = false},
	Murderer = {KillAllButtonEnabled = false, KillAllTriggered = false},
	Farming = {
		AutoFarmCoin = false,
		UndergroundMode = false,
		FarmSpeed = 16,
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
	Fling = {
		Active = false,
		Mode = nil,
		AnchorCFrame = nil,
		StartedAt = 0,
		Phase = 0
	}
}

local Ref = {
	GUI = nil,
	Main = nil,
	MainStroke = nil,
	Header = nil,
	HeaderCover = nil,
	Body = nil,
	Sidebar = nil,
	Crosshair = nil,
	ShootButton = nil,
	KillAllButton = nil,
	FarmSpeedFill = nil,
	TrollFill = nil,
	EvilTrollFill = nil,
	SliderFill = nil,
	Tabs = {},
	Pages = {},
	Layouts = {},
	HeaderBtns = {},
	Connections = {},
	Threads = {},
	ESPObjects = {},
	Roles = {},
	Heroes = {},
	Drops = {},
	Toggles = {},
	Accordions = {},
	ActionBtns = {},
	Fn = {}
}

local Const = {
	BaseSpeed = 16,
	MinSpeed = 1,
	MaxSpeed = 60,
	MinFarmSpeed = 1,
	MaxFarmSpeed = 45,
	UndergroundOffset = -2.2,
	DefaultJumpPower = 50,
	DefaultJumpHeight = 7.2,
	DragThreshold = 8,
	Colors = {
		Red = Color3.fromRGB(220, 45, 55),
		Blue = Color3.fromRGB(45, 115, 230),
		Green = Color3.fromRGB(50, 190, 105),
		Yellow = Color3.fromRGB(235, 195, 45),
		Purple = Color3.fromRGB(145, 75, 220),
		Pink = Color3.fromRGB(230, 90, 165),
		Orange = Color3.fromRGB(235, 125, 45),
		Cyan = Color3.fromRGB(55, 190, 220),
	},
	ColorNames = {"Red", "Blue", "Green", "Yellow", "Purple", "Pink", "Orange", "Cyan", "Rainbow"},
	Themes = {
		Red = Color3.fromRGB(65, 25, 30),
		Blue = Color3.fromRGB(23, 38, 65),
		Green = Color3.fromRGB(24, 53, 39),
		Yellow = Color3.fromRGB(60, 52, 25),
		Purple = Color3.fromRGB(46, 30, 65),
		Pink = Color3.fromRGB(65, 30, 48),
		Orange = Color3.fromRGB(65, 40, 24),
		Cyan = Color3.fromRGB(25, 52, 62),
	}
}

do
	local lg = Instance.new("ScreenGui")
	lg.Name = "MM2LoadingScreen"
	lg.ResetOnSpawn = false
	lg.IgnoreGuiInset = true
	lg.Parent = PlayerGui

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(12, 12, 15)
	bg.BorderSizePixel = 0
	bg.Parent = lg

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, 0, 0, 50)
	title.Position = UDim2.new(0, 0, 0.42, 0)
	title.BackgroundTransparency = 1
	title.Text = "MM2 HUB"
	title.TextColor3 = Color3.fromRGB(220, 220, 220)
	title.TextSize = 30
	title.Font = Enum.Font.GothamBold
	title.Parent = bg

	local pct = Instance.new("TextLabel")
	pct.Size = UDim2.new(1, 0, 0, 30)
	pct.Position = UDim2.new(0, 0, 0.52, 0)
	pct.BackgroundTransparency = 1
	pct.Text = "1%"
	pct.TextColor3 = Color3.fromRGB(255, 255, 255)
	pct.TextSize = 18
	pct.Font = Enum.Font.GothamMedium
	pct.Parent = bg

	local track = Instance.new("Frame")
	track.Size = UDim2.new(0, 300, 0, 8)
	track.Position = UDim2.new(0.5, -150, 0.58, 0)
	track.BackgroundColor3 = Color3.fromRGB(40, 40, 45)
	track.BorderSizePixel = 0
	track.Parent = bg
	Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)

	local fill = Instance.new("Frame")
	fill.Size = UDim2.new(0.01, 0, 1, 0)
	fill.BackgroundColor3 = Color3.fromRGB(160, 25, 45)
	fill.BorderSizePixel = 0
	fill.Parent = track
	Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)

	local tw = TweenService:Create(fill, TweenInfo.new(2, Enum.EasingStyle.Linear), {Size = UDim2.new(1, 0, 1, 0)})
	tw:Play()

	local pThread = task.spawn(function()
		for i = 1, 100 do
			pct.Text = i .. "%"
			task.wait(0.02)
		end
	end)

	tw.Completed:Wait()
	pcall(task.cancel, pThread)

	local fade = TweenService:Create(bg, TweenInfo.new(0.25), {BackgroundTransparency = 1})
	fade:Play()
	fade.Completed:Wait()
	lg:Destroy()
end

local oldGui = PlayerGui:FindFirstChild("MM2UltimateUI")
if oldGui then oldGui:Destroy() end

local function Connect(signal, cb)
	local c = signal:Connect(cb)
	table.insert(Ref.Connections, c)
	return c
end

local function SpawnTracked(fn)
	local t = task.spawn(fn)
	table.insert(Ref.Threads, t)
	return t
end

local function DelayTracked(sec, fn)
	local t = task.delay(sec, fn)
	table.insert(Ref.Threads, t)
	return t
end

local function New(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do o[k] = v end
	o.Parent = parent
	return o
end

local function Corner(parent, r)
	New("UICorner", {CornerRadius = UDim.new(0, r)}, parent)
end

local function Stroke(parent, color, thick)
	return New("UIStroke", {Color = color, Thickness = thick, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, parent)
end

local function CmToPx(cm)
	return math.floor((cm * 37.7952755906) + 0.5)
end

local function FindGunDrop()
	for _, obj in ipairs(Workspace:GetDescendants()) do
		if obj.Name == "GunDrop" and obj:IsA("BasePart") and obj.Parent then
			return obj
		end
	end
	return nil
end

local function CaptureJumpState(hum)
	if not hum or S.SavedJump then return end
	S.SavedJump = {
		UseJumpPower = hum.UseJumpPower,
		JumpPower = hum.JumpPower > 0 and hum.JumpPower or Const.DefaultJumpPower,
		JumpHeight = hum.JumpHeight > 0 and hum.JumpHeight or Const.DefaultJumpHeight
	}
end

local function RestoreJumpState(hum)
	if not hum then return end
	local st = S.SavedJump
	S.SavedJump = nil
	pcall(function()
		if st then
			hum.UseJumpPower = st.UseJumpPower
			hum.JumpPower = st.JumpPower
			hum.JumpHeight = st.JumpHeight
		else
			hum.JumpPower = Const.DefaultJumpPower
			hum.JumpHeight = Const.DefaultJumpHeight
		end
	end)
	local tg = PlayerGui:FindFirstChild("TouchGui")
	if tg and tg:IsA("ScreenGui") then
		tg.Enabled = true
		local tcf = tg:FindFirstChild("TouchControlFrame")
		local jb = tcf and tcf:FindFirstChild("JumpButton")
		if jb and jb:IsA("GuiButton") and not jb.Visible then jb.Visible = true end
	end
end

local function RemoveESP(p)
	local o = Ref.ESPObjects[p]
	if o then
		if o.Highlight then o.Highlight:Destroy() end
		if o.Billboard then o.Billboard:Destroy() end
		Ref.ESPObjects[p] = nil
	end
end

local function ClearAllESP()
	for p in pairs(Ref.ESPObjects) do RemoveESP(p) end
	for _, p in ipairs(Players:GetPlayers()) do
		local char = p.Character
		if char then
			for _, c in ipairs(char:GetChildren()) do
				if c:IsA("Highlight") then c:Destroy() end
			end
			local head = char:FindFirstChild("Head")
			local hrp = char:FindFirstChild("HumanoidRootPart")
			if head then
				for _, c in ipairs(head:GetChildren()) do
					if c:IsA("BillboardGui") then c:Destroy() end
				end
			end
			if hrp then
				for _, c in ipairs(hrp:GetChildren()) do
					if c:IsA("BillboardGui") then c:Destroy() end
				end
			end
		end
	end
end

local function ResetForNewMap()
	table.clear(Ref.Roles)
	table.clear(Ref.Heroes)
	table.clear(Ref.Drops)
	ClearAllESP()
end

local function Cleanup()
	if not S.Alive then return end
	S.Alive = false
	S.Farming.AutoFarmCoin = false
	S.Farming.FlingMurdererWhenFullBag = false
	S.Farming.ShootMurdererWhenFullBag = false
	S.Farming.KillAllWhenFullBag = false
	S.Murderer.KillAllButtonEnabled = false
	S.Murderer.KillAllTriggered = false
	S.SavedJump = nil

	if Ref.Fn.StopFling then Ref.Fn.StopFling() end
	if Ref.Fn.StopManualKillAll then Ref.Fn.StopManualKillAll() end
	if Ref.Fn.StopFarmFlight then Ref.Fn.StopFarmFlight() end
	if Ref.Crosshair then Ref.Crosshair.Visible = false end

	for _, t in ipairs(Ref.Threads) do
		if coroutine.status(t) ~= "dead" then pcall(task.cancel, t) end
	end
	table.clear(Ref.Threads)

	for _, c in ipairs(Ref.Connections) do
		if c.Connected then c:Disconnect() end
	end
	table.clear(Ref.Connections)

	ClearAllESP()
	if Ref.GUI then Ref.GUI:Destroy() end
end

local function MakeDraggableButton(btn, onShortClick)
	btn.Active = true
	btn.Draggable = false
	local inputObj, startPos, btnPos, dragging = nil, nil, nil, false

	Connect(btn.InputBegan, function(inp)
		if inputObj ~= nil then return end
		if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
			inputObj, startPos, btnPos, dragging = inp, inp.Position, btn.Position, false
		end
	end)

	Connect(UIS.InputChanged, function(inp)
		if inputObj == nil or inp ~= inputObj then return end
		if inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch then
			local d = inp.Position - startPos
			if not dragging and d.Magnitude >= Const.DragThreshold then dragging = true end
			if dragging then
				btn.Position = UDim2.new(btnPos.X.Scale, btnPos.X.Offset + d.X, btnPos.Y.Scale, btnPos.Y.Offset + d.Y)
			end
		end
	end)

	Connect(UIS.InputEnded, function(inp)
		if inputObj == nil or inp ~= inputObj then return end
		local wasDrag = dragging
		inputObj, startPos, btnPos, dragging = nil, nil, nil, false
		if not wasDrag and onShortClick then onShortClick() end
	end)
end

Ref.GUI = New("ScreenGui", {
	Name = "MM2UltimateUI",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 999
}, PlayerGui)

Ref.Crosshair = New("Frame", {
	Size = UDim2.fromOffset(8, 8),
	Position = UDim2.new(0.5, -4, 0.5, -4),
	BackgroundColor3 = Const.Colors.Red,
	BorderSizePixel = 0,
	Visible = false,
	ZIndex = 1000
}, Ref.GUI)
Corner(Ref.Crosshair, 50)

Ref.ShootButton = New("TextButton", {
	Size = UDim2.fromOffset(190, 114),
	Position = UDim2.new(0.8, -95, 0.7, -57),
	BackgroundColor3 = Color3.fromRGB(0, 0, 0),
	Text = "Shoot Murderer",
	TextColor3 = Color3.new(1, 1, 1),
	TextSize = 16,
	Font = Enum.Font.GothamBold,
	Visible = false,
	Active = true,
	ZIndex = 1001
}, Ref.GUI)
Corner(Ref.ShootButton, 10)
Stroke(Ref.ShootButton, Const.Colors.Red, 3.5)

do
	local w, h = CmToPx(5), CmToPx(3)
	Ref.KillAllButton = New("TextButton", {
		Name = "KillAllActionButton",
		Size = UDim2.fromOffset(w, h),
		Position = UDim2.new(0.8, -math.floor(w / 2), 0.5, -math.floor(h / 2)),
		BackgroundColor3 = Color3.fromRGB(0, 0, 0),
		BackgroundTransparency = 0,
		Text = "Kill all",
		TextColor3 = Color3.new(1, 1, 1),
		TextSize = 18,
		Font = Enum.Font.GothamBold,
		BorderSizePixel = 0,
		Visible = false,
		Active = true,
		ZIndex = 1002
	}, Ref.GUI)
	Corner(Ref.KillAllButton, 10)
	Stroke(Ref.KillAllButton, Const.Colors.Red, 3.5)
end

Ref.Main = New("Frame", {
	Name = "MainWindow",
	Size = UDim2.fromOffset(480, 390),
	Position = UDim2.new(0.5, -240, 0.5, -195),
	BackgroundColor3 = Color3.fromRGB(24, 24, 28),
	BackgroundTransparency = 0,
	BorderSizePixel = 0
}, Ref.GUI)
Corner(Ref.Main, 14)
Ref.MainStroke = Stroke(Ref.Main, S.OutlineColor, 2.5)

Ref.Header = New("Frame", {
	Size = UDim2.new(1, 0, 0, 54),
	BackgroundColor3 = Color3.fromRGB(17, 17, 20),
	BackgroundTransparency = 0,
	BorderSizePixel = 0,
	ZIndex = 5
}, Ref.Main)
Corner(Ref.Header, 14)

Ref.HeaderCover = New("Frame", {
	Size = UDim2.new(1, 0, 0, 14),
	Position = UDim2.new(0, 0, 1, -14),
	BackgroundColor3 = Ref.Header.BackgroundColor3,
	BorderSizePixel = 0,
	ZIndex = 5
}, Ref.Header)

New("TextLabel", {
	Size = UDim2.new(1, -150, 1, 0),
	Position = UDim2.fromOffset(16, 0),
	BackgroundTransparency = 1,
	Text = "MM2 Ultimate Hub",
	TextColor3 = Color3.new(1, 1, 1),
	TextSize = 19,
	Font = Enum.Font.GothamBold,
	TextXAlignment = Enum.TextXAlignment.Left,
	ZIndex = 6
}, Ref.Header)

local function MakeHeaderBtn(txt, x, col)
	local b = New("TextButton", {
		Size = UDim2.fromOffset(36, 36),
		Position = UDim2.new(1, x, 0, 9),
		BackgroundColor3 = Color3.fromRGB(38, 38, 43),
		BackgroundTransparency = 0,
		Text = txt,
		TextColor3 = col or Color3.new(1, 1, 1),
		TextSize = 20,
		Font = Enum.Font.GothamBold,
		BorderSizePixel = 0,
		ZIndex = 7
	}, Ref.Header)
	Corner(b, 9)
	table.insert(Ref.HeaderBtns, b)
	return b
end

local btnMin = MakeHeaderBtn("−", -126)
local btnCfg = MakeHeaderBtn("⚙", -84)
local btnCls = MakeHeaderBtn("×", -42, Color3.fromRGB(255, 90, 90))

Ref.Body = New("Frame", {
	Name = "Body",
	Position = UDim2.fromOffset(0, 54),
	Size = UDim2.new(1, 0, 1, -54),
	BackgroundColor3 = Ref.Main.BackgroundColor3,
	BackgroundTransparency = 0,
	BorderSizePixel = 0
}, Ref.Main)

Ref.Sidebar = New("ScrollingFrame", {
	Size = UDim2.new(0, 130, 1, 0),
	BackgroundColor3 = Color3.fromRGB(19, 19, 23),
	BackgroundTransparency = 0,
	BorderSizePixel = 0,
	ScrollBarThickness = 3,
	CanvasSize = UDim2.new(0, 0, 0, 370)
}, Ref.Body)

local function MakeTab(key, labelText, y)
	local b = New("TextButton", {
		Size = UDim2.new(1, -16, 0, 40),
		Position = UDim2.fromOffset(8, y),
		BackgroundColor3 = Color3.fromRGB(28, 28, 34),
		BackgroundTransparency = 0,
		Text = labelText,
		TextColor3 = Color3.new(1, 1, 1),
		TextSize = 15,
		Font = Enum.Font.GothamBold,
		BorderSizePixel = 0
	}, Ref.Sidebar)
	Corner(b, 9)
	Ref.Tabs[key] = b
	return b
end

MakeTab("Farming", "Farming", 16)
MakeTab("ESP", "ESP", 64)
MakeTab("Sheriff", "Sheriff", 112)
MakeTab("Murderer", "Murderer", 160)
MakeTab("Troll", "Troll", 208)
MakeTab("Fling", "Fling", 256)
MakeTab("SpawnGodly", "Spawn Godly", 304)

local content = New("Frame", {
	Position = UDim2.fromOffset(130, 0),
	Size = UDim2.new(1, -130, 1, 0),
	BackgroundTransparency = 1
}, Ref.Body)

local function MakePage(key, name)
	local p = New("ScrollingFrame", {
		Name = name,
		Size = UDim2.new(1, -16, 1, -16),
		Position = UDim2.fromOffset(8, 8),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = S.Accent,
		CanvasSize = UDim2.new(0, 0, 0, 0),
		Visible = false,
		CanvasPosition = Vector2.new(0, 0)
	}, content)
	local l = New("UIListLayout", {Padding = UDim.new(0, 12), SortOrder = Enum.SortOrder.LayoutOrder}, p)
	Connect(l:GetPropertyChangedSignal("AbsoluteContentSize"), function()
		p.CanvasSize = UDim2.new(0, 0, 0, l.AbsoluteContentSize.Y + 16)
	end)
	Ref.Pages[key] = p
	Ref.Layouts[key] = l
	return p
end

MakePage("Farming", "FarmingPage").Visible = true
MakePage("ESP", "ESP")
MakePage("Sheriff", "SheriffPage")
MakePage("Murderer", "MurdererPage")
MakePage("Troll", "TrollPage")
MakePage("Fling", "FlingPage")
MakePage("SpawnGodly", "SpawnGodlyPage")
MakePage("Settings", "Settings")

local function Label(parent, txt)
	return New("TextLabel", {
		Size = UDim2.new(1, -6, 0, 34),
		BackgroundTransparency = 1,
		Text = txt,
		TextColor3 = Color3.fromRGB(235, 235, 235),
		TextSize = 17,
		Font = Enum.Font.GothamBold,
		TextXAlignment = Enum.TextXAlignment.Left
	}, parent)
end

local function ActionBtn(parent, txt, cb)
	local b = New("TextButton", {
		Size = UDim2.new(1, -6, 0, 48),
		BackgroundColor3 = Color3.fromRGB(34, 34, 39),
		BackgroundTransparency = 0,
		Text = txt,
		TextColor3 = Color3.new(1, 1, 1),
		TextSize = 15,
		Font = Enum.Font.GothamBold,
		BorderSizePixel = 0
	}, parent)
	Corner(b, 8)
	local st = Stroke(b, S.Accent, 1.8)
	table.insert(Ref.ActionBtns, {Button = b, Stroke = st})
	Connect(b.Activated, function() if cb then cb() end end)
	return b
end

local function UpdateToggleVisual(rec)
	rec.Button.BackgroundColor3 = rec.Enabled and S.Accent or (S.RainbowTheme and Color3.fromRGB(0, 0, 0) or Color3.fromRGB(65, 65, 70))
	rec.Stroke.Color = Color3.fromRGB(0, 0, 0)
	rec.Stroke.Transparency = 0
end

local function Toggle(parent, txt, cb)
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
		Text = txt,
		TextColor3 = Color3.new(1, 1, 1),
		TextSize = 15,
		Font = Enum.Font.GothamMedium,
		TextXAlignment = Enum.TextXAlignment.Left
	}, row)

	local btn = New("TextButton", {
		Size = UDim2.fromOffset(54, 28),
		Position = UDim2.new(1, -64, 0.5, -14),
		BackgroundColor3 = Color3.fromRGB(65, 65, 70),
		BackgroundTransparency = 0,
		Text = "",
		BorderSizePixel = 0
	}, row)
	Corner(btn, 14)
	local st = Stroke(btn, Color3.fromRGB(0, 0, 0), 1.5)

	local knob = New("Frame", {
		Size = UDim2.fromOffset(22, 22),
		Position = UDim2.fromOffset(3, 3),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0
	}, btn)
	Corner(knob, 12)

	local rec = {Button = btn, Row = row, Stroke = st, Knob = knob, Enabled = false}
	table.insert(Ref.Toggles, rec)

	Connect(btn.Activated, function()
		rec.Enabled = not rec.Enabled
		TweenService:Create(knob, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Position = rec.Enabled and UDim2.new(1, -25, 0, 3) or UDim2.fromOffset(3, 3)
		}):Play()
		UpdateToggleVisual(rec)
		if cb then cb(rec.Enabled) end
	end)
	return btn
end

local function MakeSlider(parent, lblText, minV, maxV, initV, onVal)
	local lbl = Label(parent, lblText .. ": " .. initV)
	local bar = New("Frame", {
		Size = UDim2.new(1, -6, 0, 10),
		BackgroundColor3 = Color3.fromRGB(55, 55, 60),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ClipsDescendants = false
	}, parent)
	Corner(bar, 10)

	local pct = (initV - minV) / (maxV - minV)
	local fill = New("Frame", {
		Size = UDim2.new(pct, 0, 1, 0),
		BackgroundColor3 = S.Accent,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ZIndex = 2
	}, bar)
	Corner(fill, 10)

	local knob = New("Frame", {
		Size = UDim2.fromOffset(20, 20),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(pct, 0, 0.5, 0),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ZIndex = 4
	}, bar)
	Corner(knob, 50)

	local hit = New("TextButton", {
		Size = UDim2.new(1, 0, 0, 34),
		Position = UDim2.new(0, 0, 0.5, -17),
		BackgroundTransparency = 1,
		Text = "",
		Active = true,
		ZIndex = 5
	}, bar)

	local drag = false
	local function setX(x)
		local w = bar.AbsoluteSize.X
		if w <= 0 then return end
		local p = math.clamp((x - bar.AbsolutePosition.X) / w, 0, 1)
		local v = math.clamp(math.floor(minV + (p * (maxV - minV))), minV, maxV)
		TweenService:Create(fill, TweenInfo.new(0.08), {Size = UDim2.new(p, 0, 1, 0)}):Play()
		TweenService:Create(knob, TweenInfo.new(0.08), {Position = UDim2.new(p, 0, 0.5, 0)}):Play()
		lbl.Text = lblText .. ": " .. v
		if onVal then onVal(v) end
	end

	Connect(hit.InputBegan, function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
			drag = true
			setX(inp.Position.X)
		end
	end)
	Connect(UIS.InputChanged, function(inp)
		if drag and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
			setX(inp.Position.X)
		end
	end)
	Connect(UIS.InputEnded, function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
			drag = false
		end
	end)

	return fill, lbl
end

do
	local fp = Ref.Pages.Farming
	Label(fp, "FARMING")
	Toggle(fp, "Auto Farm Coin", function(st)
		S.Farming.AutoFarmCoin = st
		if not st and Ref.Fn.StopFarmFlight then Ref.Fn.StopFarmFlight() end
	end)
	Toggle(fp, "Underground Coin Farm", function(st) S.Farming.UndergroundMode = st end)
	Toggle(fp, "Fling Murderer (When Full Bag)", function(st)
		S.Farming.FlingMurdererWhenFullBag = st
		if not st and Ref.Fn.StopFarmFlight then Ref.Fn.StopFarmFlight() end
	end)
	Toggle(fp, "Shoot Murderer (When Full Bag)", function(st) S.Farming.ShootMurdererWhenFullBag = st end)
	Toggle(fp, "Kill All (When Full Bag)", function(st)
		S.Farming.KillAllWhenFullBag = st
		if not st and Ref.Fn.StopFarmFlight then Ref.Fn.StopFarmFlight() end
	end)
	Ref.FarmSpeedFill = MakeSlider(fp, "Farm Speed", Const.MinFarmSpeed, Const.MaxFarmSpeed, S.Farming.FarmSpeed, function(v)
		S.Farming.FarmSpeed = v
	end)
end

do
	local ep = Ref.Pages.ESP
	Label(ep, "ROLE ESP")
	Toggle(ep, "ESP Murderer", function(st) S.ESP.Murderer = st; if Ref.Fn.UpdateESP then Ref.Fn.UpdateESP() end end)
	Toggle(ep, "ESP Sheriff", function(st) S.ESP.Sheriff = st; if Ref.Fn.UpdateESP then Ref.Fn.UpdateESP() end end)
	Toggle(ep, "ESP Innocent", function(st) S.ESP.Innocent = st; if Ref.Fn.UpdateESP then Ref.Fn.UpdateESP() end end)
	Toggle(ep, "ESP Hero", function(st) S.ESP.Hero = st; if Ref.Fn.UpdateESP then Ref.Fn.UpdateESP() end end)
end

do
	local sp = Ref.Pages.Sheriff
	Label(sp, "SHERIFF COMBAT")
	Toggle(sp, "AimBot", function(st)
		S.Aimbot.Enabled = st
		if Ref.Fn.UpdateAimbot then Ref.Fn.UpdateAimbot(st) else Ref.Crosshair.Visible = false end
	end)
	Toggle(sp, "Shoot Murderer button", function(st) S.ShootBtn.Enabled = st; Ref.ShootButton.Visible = st end)
	Toggle(sp, "Auto Grab Gun", function(st) S.AutoGrab.Enabled = st end)
end

do
	local mp = Ref.Pages.Murderer
	Label(mp, "MURDERER COMBAT")
	Toggle(mp, "Kill all button", function(st)
		S.Murderer.KillAllButtonEnabled = st
		Ref.KillAllButton.Visible = st
		if not st and Ref.Fn.StopManualKillAll then Ref.Fn.StopManualKillAll() end
	end)
end

do
	local tp = Ref.Pages.Troll
	Label(tp, "TROLL ACTIONS")
	Toggle(tp, ":)", function(st)
		S.Troll.SmileEnabled = st
		if not st and not S.Troll.EvilSmileEnabled and Ref.Fn.RestoreStatic then Ref.Fn.RestoreStatic() end
	end)
	Toggle(tp, ">:)", function(st)
		S.Troll.EvilSmileEnabled = st
		if not st and not S.Troll.SmileEnabled and Ref.Fn.RestoreStatic then Ref.Fn.RestoreStatic() end
	end)

	local baseH, itemH, gap = 48, 34, 6
	local expH = baseH + itemH + 16
	local box = New("Frame", {
		Size = UDim2.new(1, -6, 0, baseH),
		BackgroundColor3 = Color3.fromRGB(34, 34, 39),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ClipsDescendants = true
	}, tp)
	Corner(box, 10)

	local head = New("TextButton", {
		Size = UDim2.new(1, 0, 0, baseH),
		BackgroundTransparency = 1,
		Text = "Select Target: Auto (Murderer)     ▼",
		TextColor3 = Color3.new(1, 1, 1),
		TextSize = 15,
		Font = Enum.Font.GothamBold
	}, box)

	local list = New("Frame", {
		Position = UDim2.fromOffset(12, baseH),
		Size = UDim2.new(1, -24, 0, 0),
		BackgroundTransparency = 1
	}, box)
	New("UIListLayout", {Padding = UDim.new(0, gap), SortOrder = Enum.SortOrder.LayoutOrder}, list)

	local open = false
	table.insert(Ref.Accordions, {Container = box, Head = head})

	local function refreshText()
		local nm = S.Troll.TargetPlayer and S.Troll.TargetPlayer.Name or "Auto (Murderer)"
		head.Text = "Select Target: " .. nm .. (open and "     ▲" or "     ▼")
	end

	local function rebuild()
		if not S.Alive then return end
		for _, c in ipairs(list:GetChildren()) do
			if c:IsA("TextButton") then c:Destroy() end
		end
		local cnt = 0
		local function addBtn(txt, pObj)
			local b = New("TextButton", {
				Size = UDim2.new(1, 0, 0, itemH),
				BackgroundColor3 = Color3.fromRGB(44, 44, 50),
				BackgroundTransparency = 0,
				Text = txt,
				TextColor3 = Color3.new(1, 1, 1),
				TextSize = 14,
				Font = Enum.Font.GothamMedium,
				BorderSizePixel = 0
			}, list)
			Corner(b, 8)
			Connect(b.Activated, function()
				S.Troll.TargetPlayer = pObj
				refreshText()
			end)
			cnt = cnt + 1
		end
		addBtn("Auto (Murderer)", nil)
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= Player then addBtn(p.Name, p) end
		end
		expH = baseH + (cnt * itemH) + ((cnt - 1) * gap) + 16
		list.Size = UDim2.new(1, -24, 0, expH - baseH - 12)
		if open then
			box.Size = UDim2.new(1, -6, 0, expH)
			DelayTracked(0, function()
				if S.Alive then tp.CanvasSize = UDim2.new(0, 0, 0, Ref.Layouts.Troll.AbsoluteContentSize.Y + 16) end
			end)
		end
	end

	rebuild()
	Connect(Players.PlayerAdded, rebuild)
	Connect(Players.PlayerRemoving, rebuild)
	Connect(head.Activated, function()
		open = not open
		if open then rebuild() end
		TweenService:Create(box, TweenInfo.new(0.3, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
			Size = UDim2.new(1, -6, 0, open and expH or baseH)
		}):Play()
		refreshText()
		DelayTracked(0, function()
			if S.Alive then tp.CanvasSize = UDim2.new(0, 0, 0, Ref.Layouts.Troll.AbsoluteContentSize.Y + 16) end
		end)
	end)

	Ref.TrollFill = MakeSlider(tp, ":) Speed", Const.MinSpeed, Const.MaxSpeed, S.Troll.Speed, function(v) S.Troll.Speed = v end)
	Ref.EvilTrollFill = MakeSlider(">:) Speed", Const.MinSpeed, Const.MaxSpeed, S.Troll.EvilSpeed, function(v) S.Troll.EvilSpeed = v end)
end

do
	local flp = Ref.Pages.Fling
	Label(flp, "FLING OUT OF MAP")
	ActionBtn(flp, "Fling Sheriff/Hero", function()
		if Ref.Fn.StartFling then Ref.Fn.StartFling("SheriffHero") end
	end)
	ActionBtn(flp, "Fling Murderer", function()
		if Ref.Fn.StartFling then Ref.Fn.StartFling("Murderer") end
	end)
end

local function ApplyTransparency()
	local tr = S.Transparency / 100
	Ref.Main.BackgroundTransparency = tr
	Ref.Body.BackgroundTransparency = tr
	Ref.Sidebar.BackgroundTransparency = tr
	Ref.Header.BackgroundTransparency = 0
	Ref.HeaderCover.BackgroundTransparency = 0
	Ref.MainStroke.Transparency = 0
end

local function ApplyNormalTheme()
	local bg = Color3.fromRGB(24, 24, 28)
	Ref.Main.BackgroundColor3 = bg
	Ref.Body.BackgroundColor3 = bg
	Ref.Header.BackgroundColor3 = Color3.fromRGB(17, 17, 20)
	Ref.HeaderCover.BackgroundColor3 = Ref.Header.BackgroundColor3
	Ref.Sidebar.BackgroundColor3 = Color3.fromRGB(19, 19, 23)
end

do
	local cfg = Ref.Pages.Settings
	Label(cfg, "GENERAL SETTINGS")
	local _, tLbl = MakeSlider(cfg, "Window Transparency", 0, 80, 0, function(v)
		S.Transparency = v
		ApplyTransparency()
	end)
	tLbl.Text = "Window Transparency: 0%"

	local function MakeAccordion(titleTxt, onPick)
		local baseH, itemH, gap = 48, 34, 6
		local expH = baseH + (#Const.ColorNames * itemH) + ((#Const.ColorNames - 1) * gap) + 16
		local box = New("Frame", {
			Size = UDim2.new(1, -6, 0, baseH),
			BackgroundColor3 = Color3.fromRGB(34, 34, 39),
			BackgroundTransparency = 0,
			BorderSizePixel = 0,
			ClipsDescendants = true
		}, cfg)
		Corner(box, 10)

		local head = New("TextButton", {
			Size = UDim2.new(1, 0, 0, baseH),
			BackgroundTransparency = 1,
			Text = titleTxt .. "     ▼",
			TextColor3 = Color3.new(1, 1, 1),
			TextSize = 15,
			Font = Enum.Font.GothamBold
		}, box)

		local list = New("Frame", {
			Position = UDim2.fromOffset(12, baseH),
			Size = UDim2.new(1, -24, 0, expH - baseH - 12),
			BackgroundTransparency = 1
		}, box)
		New("UIListLayout", {Padding = UDim.new(0, gap), SortOrder = Enum.SortOrder.LayoutOrder}, list)

		local open = false
		table.insert(Ref.Accordions, {Container = box, Head = head})

		for _, cName in ipairs(Const.ColorNames) do
			local b = New("TextButton", {
				Size = UDim2.new(1, 0, 0, itemH),
				BackgroundColor3 = Color3.fromRGB(44, 44, 50),
				BackgroundTransparency = 0,
				Text = cName,
				TextColor3 = Color3.new(1, 1, 1),
				TextSize = 14,
				Font = Enum.Font.GothamMedium,
				BorderSizePixel = 0
			}, list)
			Corner(b, 8)
			Connect(b.MouseEnter, function()
				TweenService:Create(b, TweenInfo.new(0.2), {BackgroundColor3 = Color3.fromRGB(60, 60, 70)}):Play()
			end)
			Connect(b.MouseLeave, function()
				TweenService:Create(b, TweenInfo.new(0.2), {BackgroundColor3 = Color3.fromRGB(44, 44, 50)}):Play()
			end)
			Connect(b.Activated, function() onPick(cName) end)
		end

		Connect(head.Activated, function()
			open = not open
			TweenService:Create(box, TweenInfo.new(0.3, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
				Size = UDim2.new(1, -6, 0, open and expH or baseH)
			}):Play()
			head.Text = titleTxt .. (open and "     ▲" or "     ▼")
			DelayTracked(0, function()
				if S.Alive then cfg.CanvasSize = UDim2.new(0, 0, 0, Ref.Layouts.Settings.AbsoluteContentSize.Y + 16) end
			end)
		end)
	end

	MakeAccordion("Outline Color", function(cName)
		if cName == "Rainbow" then
			S.RainbowOutline = true
		else
			S.RainbowOutline = false
			S.OutlineColor = Const.Colors[cName]
			Ref.MainStroke.Color = S.OutlineColor
		end
	end)

	MakeAccordion("Window Theme", function(cName)
		if cName == "Rainbow" then
			S.RainbowTheme = true
		else
			S.RainbowTheme = false
			S.Accent = Const.Colors[cName]
			ApplyNormalTheme()
			local bg = Const.Themes[cName]
			Ref.Main.BackgroundColor3 = bg
			Ref.Body.BackgroundColor3 = bg
			for k, tab in pairs(Ref.Tabs) do
				tab.BackgroundColor3 = (k == "Farming") and S.Accent or Color3.fromRGB(28, 28, 34)
			end
			if Ref.FarmSpeedFill then Ref.FarmSpeedFill.BackgroundColor3 = S.Accent end
			if Ref.TrollFill then Ref.TrollFill.BackgroundColor3 = S.Accent end
			if Ref.EvilTrollFill then Ref.EvilTrollFill.BackgroundColor3 = S.Accent end
			if Ref.SliderFill then Ref.SliderFill.BackgroundColor3 = S.Accent end
			for _, r in ipairs(Ref.ActionBtns) do r.Stroke.Color = S.Accent end
			for _, r in ipairs(Ref.Toggles) do UpdateToggleVisual(r) end
			for _, r in ipairs(Ref.Accordions) do r.Head.TextColor3 = Color3.new(1, 1, 1) end
			Ref.MainStroke.Color = S.OutlineColor
			ApplyTransparency()
		end
	end)
end

local function ShowPage(pageName)
	for k, p in pairs(Ref.Pages) do p.Visible = (k == pageName) end
	Ref.Sidebar.Visible = true
	content.Position = UDim2.fromOffset(130, 0)
	content.Size = UDim2.new(1, -130, 1, 0)
	for k, tab in pairs(Ref.Tabs) do
		TweenService:Create(tab, TweenInfo.new(0.2), {
			BackgroundColor3 = (k == pageName) and S.Accent or Color3.fromRGB(28, 28, 34)
		}):Play()
	end
end

for k, tab in pairs(Ref.Tabs) do
	Connect(tab.Activated, function() ShowPage(k) end)
end

Connect(btnCfg.Activated, function()
	S.SettingsOpen = not S.SettingsOpen
	ShowPage(S.SettingsOpen and "Settings" or "Farming")
end)

Connect(btnMin.Activated, function()
	S.Minimized = not S.Minimized
	Ref.Body.Visible = true
	TweenService:Create(Ref.Main, TweenInfo.new(0.35, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
		Size = UDim2.fromOffset(480, S.Minimized and 54 or 390)
	}):Play()
	if S.Minimized then
		DelayTracked(0.25, function()
			if S.Alive and S.Minimized then Ref.Body.Visible = false end
		end)
	end
end)

local function HasItem(p, kind, equippedOnly)
	local attr = (kind == "Knife") and "IsKnife" or "IsGun"
	if p.Character then
		for _, it in ipairs(p.Character:GetChildren()) do
			if it:IsA("Tool") and (it.Name == kind or it:GetAttribute(attr) == true) then
				return true, it, true
			end
		end
	end
	if not equippedOnly then
		local bp = p:FindFirstChildOfClass("Backpack")
		if bp then
			for _, it in ipairs(bp:GetChildren()) do
				if it:IsA("Tool") and (it.Name == kind or it:GetAttribute(attr) == true) then
					return true, it, false
				end
			end
		end
	end
	return false, nil, false
end

local function IsSheriffDead()
	for _, e in pairs(Ref.Roles) do
		if e.Role == "Sheriff" and e.Dead then return true end
	end
	return false
end

local function HasAliveHero()
	for p in pairs(Ref.Heroes) do
		local e = Ref.Roles[p.Name]
		if p and p.Parent and e and not e.Dead and (e.Role == "Innocent" or e.Role == "Hero") then
			local h = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
			if not h or h.Health > 0 then return true end
		end
	end
	return false
end

local function SyncHeroes()
	for p in pairs(Ref.Heroes) do
		local e = Ref.Roles[p.Name]
		local h = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
		if not p.Parent or not e or e.Dead or (h and h.Health <= 0) or (e.Role ~= "Innocent" and e.Role ~= "Hero") then
			Ref.Heroes[p] = nil
		end
	end
	if IsSheriffDead() and not HasAliveHero() then
		for _, p in ipairs(Players:GetPlayers()) do
			local e = Ref.Roles[p.Name]
			if e and not e.Dead and e.Role == "Innocent" and HasItem(p, "Gun", false) then
				local h = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
				if not h or h.Health > 0 then
					Ref.Heroes[p] = true
					break
				end
			end
		end
	end
end

local function GetRole(p)
	local e = Ref.Roles[p.Name]
	if e and e.Dead then
		Ref.Heroes[p] = nil
		return nil
	end
	if e and e.Role then
		if e.Role == "Innocent" then
			return (Ref.Heroes[p] or (IsSheriffDead() and HasItem(p, "Gun", false))) and "Hero" or "Innocent"
		end
		return e.Role
	end
	return nil
end

local function IsAliveInRound()
	local e = Ref.Roles[Player.Name]
	return e ~= nil and e.Dead ~= true and e.Role ~= nil and e.Role ~= ""
end

local function FindKnifeMurderer()
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= Player and p.Character and HasItem(p, "Knife", false) then
			local h = p.Character:FindFirstChildOfClass("Humanoid")
			if not h or h.Health > 0 then
				local part = p.Character:FindFirstChild("HumanoidRootPart") or p.Character:FindFirstChild("Head")
				if part and part:IsA("BasePart") then return p, part end
			end
		end
	end
	return nil, nil
end

local function FindMurdererShootTarget()
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= Player and p.Character and GetRole(p) == "Murderer" then
			local h = p.Character:FindFirstChildOfClass("Humanoid")
			if not h or h.Health > 0 then
				local part = p.Character:FindFirstChild("UpperTorso")
					or p.Character:FindFirstChild("Torso")
					or p.Character:FindFirstChild("HumanoidRootPart")
					or p.Character:FindFirstChild("Head")
				if part and part:IsA("BasePart") then return p, part end
			end
		end
	end
	return FindKnifeMurderer()
end

local function FindSheriffOrHero()
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= Player and p.Character then
			local r = GetRole(p)
			if r == "Sheriff" or r == "Hero" then
				local h = p.Character:FindFirstChildOfClass("Humanoid")
				if not h or h.Health > 0 then
					local part = p.Character:FindFirstChild("HumanoidRootPart")
						or p.Character:FindFirstChild("UpperTorso")
						or p.Character:FindFirstChild("Torso")
						or p.Character:FindFirstChild("Head")
					if part and part:IsA("BasePart") then return p, part end
				end
			end
		end
	end
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= Player and p.Character and HasItem(p, "Gun", false) then
			local e = Ref.Roles[p.Name]
			if not e or e.Dead ~= true then
				local h = p.Character:FindFirstChildOfClass("Humanoid")
				if not h or h.Health > 0 then
					local part = p.Character:FindFirstChild("HumanoidRootPart") or p.Character:FindFirstChild("Head")
					if part and part:IsA("BasePart") then return p, part end
				end
			end
		end
	end
	return nil, nil
end

local function FindMurdererFling()
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= Player and p.Character and GetRole(p) == "Murderer" then
			local h = p.Character:FindFirstChildOfClass("Humanoid")
			if not h or h.Health > 0 then
				local part = p.Character:FindFirstChild("HumanoidRootPart")
					or p.Character:FindFirstChild("Torso")
					or p.Character:FindFirstChild("UpperTorso")
					or p.Character:FindFirstChild("Head")
				if part and part:IsA("BasePart") then return p, part end
			end
		end
	end
	return FindKnifeMurderer()
end

local function GetFlingPart(char)
	if not char then return nil end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then return hrp end
	return char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso") or char:FindFirstChild("Head")
end

local function PulseTouch(char, tChar)
	if typeof(firetouchinterest) ~= "function" or not char or not tChar then return end
	local r1 = char:FindFirstChild("HumanoidRootPart") or char:FindFirstChildWhichIsA("BasePart")
	local r2 = tChar:FindFirstChild("HumanoidRootPart") or tChar:FindFirstChildWhichIsA("BasePart")
	if r1 and r2 then
		pcall(function()
			firetouchinterest(r1, r2, 0)
			firetouchinterest(r1, r2, 1)
		end)
	end
end

local function StopAnims(hum)
	if not hum then return end
	local anim = hum:FindFirstChildOfClass("Animator")
	if anim then
		for _, tr in ipairs(anim:GetPlayingAnimationTracks()) do tr:Stop(0) end
	end
end

local function ZeroVel(char, hrp)
	if hrp and hrp:IsA("BasePart") then
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.AssemblyAngularVelocity = Vector3.zero
	end
	if char then
		for _, p in ipairs(char:GetDescendants()) do
			if p:IsA("BasePart") then
				p.AssemblyLinearVelocity = Vector3.zero
				p.AssemblyAngularVelocity = Vector3.zero
			end
		end
	end
end

local function SetFarmNoClip(char, enable)
	if enable then
		if not S.FarmNoClip then
			S.FarmNoClip = true
			table.clear(S.FarmCollisions)
			table.clear(S.FarmMassless)
			local an = char:FindFirstChild("Animate")
			if an and an:IsA("LocalScript") then
				S.FarmAnimate = an.Disabled
				an.Disabled = true
			end
		end
		for _, part in ipairs(char:GetDescendants()) do
			if part:IsA("BasePart") then
				if S.FarmCollisions[part] == nil then S.FarmCollisions[part] = part.CanCollide end
				part.CanCollide = false
				if part.Name ~= "HumanoidRootPart" and S.FarmMassless[part] == nil then
					S.FarmMassless[part] = part.Massless
					pcall(function() part.Massless = true end)
				end
			end
		end
	elseif S.FarmNoClip then
		S.FarmNoClip = false
		if char then
			for part, col in pairs(S.FarmCollisions) do
				if part and part.Parent then part.CanCollide = col end
			end
			for part, ml in pairs(S.FarmMassless) do
				if part and part.Parent then pcall(function() part.Massless = ml end) end
			end
			local an = char:FindFirstChild("Animate")
			if an and an:IsA("LocalScript") and S.FarmAnimate ~= nil then an.Disabled = S.FarmAnimate end
		end
		table.clear(S.FarmCollisions)
		table.clear(S.FarmMassless)
		S.FarmAnimate = nil
	end
end

local function LockFlight(char, hrp, hum)
	if hum then
		CaptureJumpState(hum)
		hum.AutoRotate = false
		hum.PlatformStand = false
		hum.Sit = false
		pcall(function()
			hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
			hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
			hum:SetStateEnabled(Enum.HumanoidStateType.GettingUp, false)
			hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
		end)
		StopAnims(hum)
	end
	ZeroVel(char, hrp)
end

local function UnlockFlight(char, hum)
	if char then SetFarmNoClip(char, false) end
	if hum then
		hum.AutoRotate = true
		hum.PlatformStand = false
		hum.WalkSpeed = Const.BaseSpeed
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
	ZeroVel(char, char and char:FindFirstChild("HumanoidRootPart"))
end

Ref.Fn.StopFarmFlight = function()
	S.LockedCoin = nil
	S.FlingPhase = 0
	S.KillAllAnchor = nil
	S.LastKnifeAttack = 0
	local char = Player.Character
	UnlockFlight(char, char and char:FindFirstChildOfClass("Humanoid"))
end

Ref.Fn.StopManualKillAll = function()
	S.Murderer.KillAllTriggered = false
	S.ManualKillAllActive = false
	S.ManualKillAllAnchor = nil
	S.LastKnifeAttack = 0
	if not S.Farming.AutoFarmCoin and Ref.Fn.StopFarmFlight then Ref.Fn.StopFarmFlight() end
end

Ref.Fn.StartFling = function(mode)
	local char = Player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not hrp or not hum or hum.Health <= 0 then return end
	if not S.Fling.Active then S.Fling.AnchorCFrame = hrp.CFrame end
	S.Fling.Active, S.Fling.Mode, S.Fling.StartedAt, S.Fling.Phase = true, mode, tick(), 0
	hrp.AssemblyAngularVelocity = Vector3.new(35000, 35000, 35000)
end

Ref.Fn.StopFling = function()
	local anc = S.Fling.AnchorCFrame
	S.Fling.Active, S.Fling.Mode, S.Fling.AnchorCFrame, S.Fling.StartedAt, S.Fling.Phase = false, nil, nil, 0, 0
	local char = Player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if anc and hrp and hrp.Parent then
		hrp.CFrame = anc
		ZeroVel(char, hrp)
	end
	UnlockFlight(char, hum)
end

local function UpdateTargetedFling(char, hrp, hum, dt)
	if not S.Fling.Active then return false end
	local el = tick() - S.Fling.StartedAt
	if el > 1.9 then Ref.Fn.StopFling(); return false end

	local tp = (S.Fling.Mode == "SheriffHero") and FindSheriffOrHero() or FindMurdererFling()
	local tChar = tp and tp.Character
	local tPart = GetFlingPart(tChar)
	local tHum = tChar and tChar:FindFirstChildOfClass("Humanoid")
	if not tp or not tPart or not tPart.Parent or (tHum and tHum.Health <= 0) then
		if el > 0.25 then Ref.Fn.StopFling() end
		return false
	end

	S.Fling.Phase = (S.Fling.Phase + math.clamp(dt or (1/60), 0, 0.1) * 180) % (math.pi * 2)
	SetFarmNoClip(char, false)
	for _, p in ipairs(char:GetDescendants()) do
		if p:IsA("BasePart") then p.CanCollide = true end
	end
	hum.AutoRotate = false
	hum.PlatformStand = false
	StopAnims(hum)

	local lead = tPart.Position + ((tPart.AssemblyLinearVelocity or Vector3.zero) * 0.06)
	local step = math.floor(el * 32) % 4
	local off, vel, sp = Vector3.zero, Vector3.zero, 750
	if step == 0 then off, vel = Vector3.new(-0.85, 0, 0), Vector3.new(sp, 80, 0)
	elseif step == 1 then off, vel = Vector3.new(0, 1.35, 0), Vector3.new(0, -sp, 0)
	elseif step == 2 then off, vel = Vector3.new(0.85, 0, 0), Vector3.new(-sp, 80, 0)
	else off, vel = Vector3.new(0, 1.35, 0), Vector3.new(sp * 0.35, -sp, 0) end

	local a = S.Fling.Phase
	hrp.CFrame = CFrame.new(lead + off) * CFrame.Angles(a * 8, a * 9, a * 8)
	hrp.AssemblyAngularVelocity = Vector3.new(35000, 35000, 35000)
	hrp.AssemblyLinearVelocity = vel
	PulseTouch(char, tChar)
	return true
end

Ref.Fn.RestoreStatic = function()
	if not S.StaticActive then return end
	S.StaticActive, S.SmilePhase, S.EvilPhase = false, 0, 0
	local char = Player.Character
	if char then
		for part, col in pairs(S.StaticCollisions) do
			if part and part.Parent then part.CanCollide = col end
		end
		local an = char:FindFirstChild("Animate")
		if an and an:IsA("LocalScript") and S.StaticAnimate ~= nil then an.Disabled = S.StaticAnimate end
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.PlatformStand = false
			hum.AutoRotate = true
			hum.WalkSpeed = Const.BaseSpeed
			RestoreJumpState(hum)
		end
	end
	table.clear(S.StaticCollisions)
	S.StaticAnimate = nil
end

local function UpdateTroll(dt, adv)
	local any = S.Troll.SmileEnabled or S.Troll.EvilSmileEnabled
	if not any or not Player.Character then
		if S.StaticActive then Ref.Fn.RestoreStatic() end
		return
	end
	local hrp = Player.Character:FindFirstChild("HumanoidRootPart")
	local hum = Player.Character:FindFirstChildOfClass("Humanoid")
	local tgt = S.Troll.TargetPlayer
	if not tgt then
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= Player and GetRole(p) == "Murderer" and p.Character then tgt = p; break end
		end
		if not tgt then tgt = FindKnifeMurderer() end
	end
	local head = (tgt and tgt ~= Player and tgt.Parent and tgt.Character) and tgt.Character:FindFirstChild("Head")
	if not hrp or not hum or not head or not head:IsA("BasePart") then
		if S.StaticActive then Ref.Fn.RestoreStatic() end
		return
	end

	if not S.StaticActive then
		S.StaticActive = true
		table.clear(S.StaticCollisions)
		for _, p in ipairs(Player.Character:GetDescendants()) do
			if p:IsA("BasePart") then
				S.StaticCollisions[p] = p.CanCollide
				p.CanCollide = false
			end
		end
		local an = Player.Character:FindFirstChild("Animate")
		if an and an:IsA("LocalScript") then
			S.StaticAnimate = an.Disabled
			an.Disabled = true
		end
	end
	CaptureJumpState(hum)
	hum.PlatformStand, hum.AutoRotate, hum.WalkSpeed, hum.JumpPower, hum.JumpHeight = true, false, 0, 0, 0
	StopAnims(hum)

	local stepDt = math.clamp(dt or (1/60), 0, 0.1)
	local flat = Vector3.new(head.CFrame.LookVector.X, 0, head.CFrame.LookVector.Z)
	flat = (flat.Magnitude < 0.001) and Vector3.new(0, 0, -1) or flat.Unit

	local cf
	if S.Troll.EvilSmileEnabled then
		if adv ~= false then
			local rate = (S.Troll.EvilSpeed <= Const.BaseSpeed) and (6 * math.clamp(S.Troll.EvilSpeed / Const.BaseSpeed, 0.05, 1))
				or (6 * (1 + ((S.Troll.EvilSpeed - Const.BaseSpeed) / (Const.MaxSpeed - Const.BaseSpeed)) * 3))
			S.EvilPhase = (S.EvilPhase + stepDt * rate) % (math.pi * 2)
		end
		local hPos = Vector3.new(head.Position.X, 0, head.Position.Z) + (-flat * (0.55 + ((1 - math.cos(S.EvilPhase)) * 0.5)))
		local ePos = Vector3.new(hPos.X, head.Position.Y + 0.15, hPos.Z)
		cf = CFrame.lookAt(ePos, Vector3.new(head.Position.X, ePos.Y, head.Position.Z))
	else
		if adv ~= false then
			local rate = (S.Troll.Speed <= Const.BaseSpeed) and (6 * math.clamp(S.Troll.Speed / Const.BaseSpeed, 0.05, 1))
				or (6 * (1 + ((S.Troll.Speed - Const.BaseSpeed) / (Const.MaxSpeed - Const.BaseSpeed)) * 3))
			S.SmilePhase = (S.SmilePhase + stepDt * rate) % (math.pi * 2)
		end
		local hPos = Vector3.new(head.Position.X, 0, head.Position.Z) + (flat * (0.55 + ((1 - math.cos(S.SmilePhase)) * 0.5)))
		local ePos = Vector3.new(hPos.X, head.Position.Y + 0.15, hPos.Z)
		cf = CFrame.lookAt(ePos, Vector3.new(head.Position.X, ePos.Y, head.Position.Z))
	end

	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.AssemblyAngularVelocity = Vector3.zero
	hrp.CFrame = cf
end

local function IsBagFull()
	local mg = PlayerGui:FindFirstChild("MainGUI")
	local cb = mg and ((mg:FindFirstChild("Game") and mg.Game:FindFirstChild("CoinBags")) or mg:FindFirstChild("CoinBags", true))
	local icon = cb and ((cb:FindFirstChild("Coin") and cb.Coin:FindFirstChild("FullBagIcon", true)) or cb:FindFirstChild("FullBagIcon", true))
	if not icon then return false end
	local cur = icon
	while cur and cur ~= PlayerGui do
		if (cur:IsA("ScreenGui") and not cur.Enabled) or (cur:IsA("GuiObject") and not cur.Visible) then return false end
		cur = cur.Parent
	end
	return true
end

local function FindUsableKnife()
	local function okKnife(it)
		return it:IsA("Tool") and (it.Name == "Knife" or it:GetAttribute("IsKnife") == true) and it:GetAttribute("Disabled") ~= true
	end
	local bp = Player:FindFirstChildOfClass("Backpack")
	if bp then
		for _, it in ipairs(bp:GetChildren()) do
			if okKnife(it) then return it, false end
		end
	end
	if Player.Character then
		for _, it in ipairs(Player.Character:GetChildren()) do
			if okKnife(it) then return it, true end
		end
	end
	return nil, false
end

local function GetKnifeCd(knife)
	local cd = 0.25
	if knife then
		for _, n in ipairs({"Cooldown", "AttackCooldown", "KnifeCooldown", "StabCooldown", "SwingCooldown"}) do
			local v = knife:GetAttribute(n)
			if type(v) == "number" and v > 0 and v <= 5 then cd = v; break end
		end
		if cd == 0.25 then
			for _, o in ipairs(knife:GetDescendants()) do
				if (o:IsA("NumberValue") or o:IsA("IntValue")) and o.Value > 0 and o.Value <= 5 then
					local ln = string.lower(o.Name)
					if string.find(ln, "cooldown") or string.find(ln, "delay") then cd = o.Value; break end
				end
			end
		end
		if knife:GetAttribute("EquippedPerk") == "Sleight" then cd = math.max(0.12, cd * 0.7) end
	end
	return math.clamp(cd, 0.08, 3)
end

local function CollectAlive()
	local out = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= Player and p.Parent and p.Character then
			local e = Ref.Roles[p.Name]
			local dead = e and e.Dead == true
			local badRole = next(Ref.Roles) ~= nil and (not e or not e.Role or e.Role == "")
			if not dead and not badRole then
				local h = p.Character:FindFirstChildOfClass("Humanoid")
				local hrp = p.Character:FindFirstChild("HumanoidRootPart")
				local part = hrp or p.Character:FindFirstChild("UpperTorso") or p.Character:FindFirstChild("Torso") or p.Character:FindFirstChild("Head")
				if h and h.Health > 0 and part and part:IsA("BasePart") then
					table.insert(out, {Player = p, Humanoid = h, HRP = hrp, Part = part})
				end
			end
		end
	end
	return out
end

local function StabTarget(knife, tPart)
	if not knife or not tPart or not knife.Parent or knife:GetAttribute("Disabled") == true then return end
	knife:Activate()
	local ev = knife:FindFirstChild("Events")
	local s1 = (ev and ev:FindFirstChild("KnifeStabbed")) or knife:FindFirstChild("KnifeStabbed", true)
	if s1 and s1:IsA("RemoteEvent") then pcall(function() s1:FireServer() end) end
	local s2 = (ev and ev:FindFirstChild("HandleTouched")) or knife:FindFirstChild("HandleTouched", true)
	if s2 and s2:IsA("RemoteEvent") then pcall(function() s2:FireServer(tPart) end) end
	local hd = knife:FindFirstChild("Handle")
	if hd and hd:IsA("BasePart") and typeof(firetouchinterest) == "function" then
		pcall(function() firetouchinterest(hd, tPart, 0); firetouchinterest(hd, tPart, 1) end)
	end
end

local function RunKillAll(char, hrp, hum, anchor)
	local knife, eq = FindUsableKnife()
	if not knife then return false, false end
	local list = CollectAlive()
	if #list == 0 then
		if anchor and hrp and hrp.Parent then hrp.CFrame = anchor; ZeroVel(char, hrp) end
		return false, true
	end
	SetFarmNoClip(char, false)
	LockFlight(char, hrp, hum)
	if not eq then
		if tick() - S.LastKnifeEquip >= 0.08 then S.LastKnifeEquip = tick(); hum:EquipTool(knife) end
		return true, false
	end
	if tick() - S.LastKnifeAttack < GetKnifeCd(knife) then return true, false end

	local pt = anchor.Position + (anchor.LookVector * 1.8)
	hrp.CFrame = CFrame.lookAt(anchor.Position, pt)
	ZeroVel(char, hrp)
	local hd = knife:FindFirstChild("Handle")
	if hd and hd:IsA("BasePart") and not hd.Anchored then
		hd.CFrame = CFrame.lookAt(pt, pt + anchor.LookVector)
	end

	local hitAny = false
	for _, entry in ipairs(list) do
		local p = entry.Player
		local re = p and Ref.Roles[p.Name]
		if p and p.Parent and p.Character and not (re and re.Dead == true) and entry.Humanoid.Health > 0 and entry.Part.Parent then
			local root = entry.HRP or entry.Part
			pcall(function()
				if root and root:IsA("BasePart") and not root.Anchored then
					root.CFrame = CFrame.new(pt)
					root.AssemblyLinearVelocity = Vector3.zero
					root.AssemblyAngularVelocity = Vector3.zero
				end
			end)
			StabTarget(knife, entry.Part)
			hitAny = true
		end
	end
	if hitAny then S.LastKnifeAttack = tick() end
	if #CollectAlive() == 0 and anchor then
		hrp.CFrame = anchor
		ZeroVel(char, hrp)
		return false, true
	end
	return true, false
end

Ref.Fn.Shoot = function()
	if tick() - S.LastShoot < 0.35 or not Player.Character then return end
	local char = Player.Character
	local hrp = char:FindFirstChild("HumanoidRootPart")
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hrp or not hum or hum.Health <= 0 then return end

	local okGun, gun, eq = HasItem(Player, "Gun", false)
	if not okGun or not gun then return end
	if not eq then
		if tick() - S.LastEquip >= 0.2 then S.LastEquip = tick(); hum:EquipTool(gun) end
		task.wait(0.1)
		okGun, gun, eq = HasItem(Player, "Gun", false)
		if not okGun or not gun or not eq then return end
	end

	local _, tPart = FindMurdererShootTarget()
	if not tPart then return end

	S.LastShoot = tick()
	local att = gun:FindFirstChild("GunRaycastAttachment", true)
	local origCf = (att and att:IsA("Attachment")) and att.WorldCFrame or hrp.CFrame
	local dist = (tPart.Position - origCf.Position).Magnitude
	local aimPos = tPart.Position + ((tPart.AssemblyLinearVelocity or Vector3.zero) * math.clamp(dist / 160, 0, 0.16))
	local ev = gun:FindFirstChild("Shoot", true)
	if ev and ev:IsA("RemoteEvent") then ev:FireServer(origCf, CFrame.new(aimPos)) else gun:Activate() end
end

local function GetCoins(fromPos)
	local list, seen = {}, {}
	local function add(obj)
		if not obj or not obj.Parent or not obj:IsDescendantOf(Workspace) then return end
		local v = (obj:IsA("BasePart") and obj.Name == "CoinVisual") and obj or obj:FindFirstChild("CoinVisual", true)
		if v and v:IsA("BasePart") and v.Parent and v:IsDescendantOf(Workspace) and not seen[v] then
			seen[v] = true
			table.insert(list, {Part = v, Dist = (v.Position - fromPos).Magnitude})
		end
	end
	for _, o in ipairs(Workspace:GetDescendants()) do
		if o.Name == "CoinContainer" then
			for _, c in ipairs(o:GetChildren()) do
				if c.Name == "Coin_Server" or c:FindFirstChild("CoinVisual", true) then add(c) end
			end
		elseif o.Name == "Coin_Server" then
			add(o)
		end
	end
	table.sort(list, function(a, b) return a.Dist < b.Dist end)
	return list
end

local function UpdateFarm(dt)
	if not S.Farming.AutoFarmCoin or not S.Alive or not Player.Character or S.Troll.SmileEnabled or S.Troll.EvilSmileEnabled or not IsAliveInRound() then
		Ref.Fn.StopFarmFlight()
		return
	end
	local char = Player.Character
	local hrp = char:FindFirstChild("HumanoidRootPart")
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hrp or not hum or hum.Health <= 0 then Ref.Fn.StopFarmFlight(); return end

	if IsBagFull() then
		S.LockedCoin = nil
		SetFarmNoClip(char, false)
		if S.Farming.KillAllWhenFullBag then
			if not S.KillAllAnchor then S.KillAllAnchor = hrp.CFrame end
			local keep, done = RunKillAll(char, hrp, hum, S.KillAllAnchor)
			if done or not keep then S.KillAllAnchor = nil end
			if keep then return end
		end
		if S.Farming.ShootMurdererWhenFullBag then
			local _, tp = FindMurdererShootTarget()
			local okG, _, eqG = HasItem(Player, "Gun", false)
			if tp and okG then
				if not eqG then
					if tick() - S.LastEquip >= 0.2 then S.LastEquip = tick(); hum:EquipTool(gun or select(2, HasItem(Player, "Gun", false))) end
					return
				end
				if tick() - S.LastShoot >= 0.35 then
					local saved = hrp.CFrame
					hrp.CFrame = CFrame.new(tp.Position)
					ZeroVel(char, hrp)
					Ref.Fn.Shoot()
					SpawnTracked(function()
						RunService.Heartbeat:Wait()
						if S.Alive and hrp and hrp.Parent then
							hrp.CFrame = saved
							ZeroVel(char, hrp)
						end
					end)
					return
				end
			end
		end
		if S.Farming.FlingMurdererWhenFullBag then
			local mp, mPart = FindMurdererFling()
			if mp and mPart then
				S.FlingPhase = (S.FlingPhase + math.clamp(dt or (1/60), 0, 0.1) * 40) % (math.pi * 2)
				SetFarmNoClip(char, false)
				for _, p in ipairs(char:GetDescendants()) do if p:IsA("BasePart") then p.CanCollide = true end end
				hum.AutoRotate, hum.PlatformStand = false, false
				StopAnims(hum)
				local mHrp = mp.Character and mp.Character:FindFirstChild("HumanoidRootPart")
				local lead = mPart.Position + ((mHrp and mHrp.AssemblyLinearVelocity or Vector3.zero) * 0.08)
				local off = Vector3.new(math.cos(S.FlingPhase) * 0.9, math.sin(S.FlingPhase * 2) * 0.35, math.sin(S.FlingPhase) * 0.9)
				hrp.CFrame = CFrame.lookAt(lead + off, mPart.Position)
				hrp.AssemblyAngularVelocity = Vector3.new(2500, 2500, 2500)
				hrp.AssemblyLinearVelocity = Vector3.new(math.cos(S.FlingPhase) * 180, 120, math.sin(S.FlingPhase) * 180)
				return
			end
		end
		Ref.Fn.StopFarmFlight()
		return
	end

	S.FlingPhase = 0
	S.KillAllAnchor = nil

	local coin = S.LockedCoin
	if not (coin and coin.Parent and coin:IsDescendantOf(Workspace)) then
		local cList = GetCoins(hrp.Position)
		coin = cList[1] and cList[1].Part or nil
		S.LockedCoin = coin
	end
	if not coin then S.LockedCoin = nil; SetFarmNoClip(char, false); return end

	SetFarmNoClip(char, true)
	LockFlight(char, hrp, hum)

	local stepDt = math.clamp(dt or (1/60), 0, 0.1)
	local curPos = hrp.Position
	local basePos = coin.Position
	local tgtPos = S.Farming.UndergroundMode and (basePos + Vector3.new(0, Const.UndergroundOffset, 0)) or basePos
	local delta = tgtPos - curPos
	local dist = delta.Magnitude
	local spd = S.Farming.FarmSpeed or Const.BaseSpeed
	hum.WalkSpeed = spd
	local stepDist = spd * stepDt

	local reached = false
	local nextPos
	if dist <= (S.Farming.UndergroundMode and 1.8 or 1.5) or dist <= stepDist then
		nextPos = S.Farming.UndergroundMode and basePos or tgtPos
		reached = true
	else
		nextPos = curPos + (delta.Unit * stepDist)
	end

	if S.Farming.UndergroundMode then
		hrp.CFrame = CFrame.lookAt(nextPos, nextPos + Vector3.new(0, 1, 0))
	else
		local dir = basePos - nextPos
		hrp.CFrame = (dir.Magnitude > 0.001) and CFrame.lookAt(nextPos, nextPos + dir.Unit) or CFrame.new(nextPos)
	end
	ZeroVel(char, hrp)
	if reached then S.LockedCoin = nil; SetFarmNoClip(char, false) end
end

local function IngestRoles(data, replaceAll)
	if type(data) ~= "table" then return end
	if replaceAll then table.clear(Ref.Roles); table.clear(Ref.Heroes) end
	for name, info in pairs(data) do
		if type(info) == "table" and info.Role then
			local rStr = tostring(info.Role)
			local dead = info.Dead == true
			Ref.Roles[name] = {Role = rStr, Dead = dead}
			local p = Players:FindFirstChild(name)
			if p then
				if dead or (rStr ~= "Innocent" and rStr ~= "Hero") then Ref.Heroes[p] = nil
				elseif rStr == "Hero" then Ref.Heroes[p] = true end
			end
		end
	end
	for name in pairs(Ref.Roles) do
		if not Players:FindFirstChild(name) then Ref.Roles[name] = nil end
	end
	SyncHeroes()
	if Ref.Fn.UpdateESP then Ref.Fn.UpdateESP() end
end

do
	local gp = ReplicatedStorage:FindFirstChild("Remotes")
	gp = gp and gp:FindFirstChild("Gameplay")
	if gp then
		local lm = gp:FindFirstChild("LoadingMap")
		if lm and lm:IsA("RemoteEvent") then Connect(lm.OnClientEvent, ResetForNewMap) end
		local fd = gp:FindFirstChild("Fade")
		if fd and fd:IsA("RemoteEvent") then Connect(fd.OnClientEvent, function(d) IngestRoles(d, true) end) end
		local pc = gp:FindFirstChild("PlayerDataChanged")
		if pc and pc:IsA("RemoteEvent") then Connect(pc.OnClientEvent, function(d) IngestRoles(d, false) end) end
		local rs = gp:FindFirstChild("RoundStart")
		if rs and rs:IsA("RemoteEvent") then Connect(rs.OnClientEvent, function(_, d) IngestRoles(d, true) end) end
	end
end

Ref.Fn.UpdateAimbot = function(allowEquip)
	if not S.Alive or not Ref.Crosshair then return nil, false end
	if not S.Aimbot.Enabled then Ref.Crosshair.Visible = false; return nil, false end
	local okG, gun, eq = HasItem(Player, "Gun", false)
	if okG and eq then
		Ref.Crosshair.Visible = true
		return gun, true
	elseif okG then
		Ref.Crosshair.Visible = false
		if allowEquip and gun and Player.Character then
			local h = Player.Character:FindFirstChildOfClass("Humanoid")
			if h and h.Health > 0 and (tick() - S.LastEquip >= 0.35) then S.LastEquip = tick(); h:EquipTool(gun) end
		end
		return gun, false
	end
	Ref.Crosshair.Visible = false
	return nil, false
end

Ref.Fn.UpdateESP = function()
	if not S.Alive then return end
	local map = {
		Murderer = {en = S.ESP.Murderer, col = Const.Colors.Red},
		Sheriff = {en = S.ESP.Sheriff, col = Const.Colors.Blue},
		Hero = {en = S.ESP.Hero, col = Const.Colors.Yellow},
		Innocent = {en = S.ESP.Innocent, col = Const.Colors.Green},
	}
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= Player and p.Character and p.Character:FindFirstChild("HumanoidRootPart") then
			local r = GetRole(p)
			local cfg = r and map[r]
			if cfg and cfg.en then
				local o = Ref.ESPObjects[p]
				if not o or o.Role ~= r or o.Highlight.Parent ~= p.Character then
					RemoveESP(p)
					local hl = New("Highlight", {
						Adornee = p.Character,
						DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
						OutlineColor = Color3.new(1, 1, 1),
						OutlineTransparency = 0,
						FillTransparency = 0.55
					}, p.Character)
					local bb = New("BillboardGui", {
						Size = UDim2.fromOffset(260, 30),
						StudsOffset = Vector3.new(0, 3, 0),
						AlwaysOnTop = true,
						Adornee = p.Character:FindFirstChild("Head") or p.Character.HumanoidRootPart
					}, p.Character)
					local lb = New("TextLabel", {
						Size = UDim2.new(1, 0, 1, 0),
						BackgroundTransparency = 1,
						TextSize = 15,
						Font = Enum.Font.GothamBold,
						TextStrokeTransparency = 0.2
					}, bb)
					o = {Highlight = hl, Billboard = bb, Label = lb, Role = r}
					Ref.ESPObjects[p] = o
				end
				o.Highlight.OutlineColor = Color3.new(1, 1, 1)
				o.Highlight.FillColor = cfg.col
				o.Label.TextColor3 = cfg.col
				o.Label.Text = (r == "Murderer" and HasItem(p, "Knife", true)) and "[Murderer equips knife]" or ("[" .. r .. "]")
			else
				RemoveESP(p)
			end
		else
			RemoveESP(p)
		end
	end
end

MakeDraggableButton(Ref.KillAllButton, function()
	if S.Murderer.KillAllButtonEnabled then S.Murderer.KillAllTriggered = true end
end)

MakeDraggableButton(Ref.ShootButton, function()
	Ref.Fn.Shoot()
end)

SpawnTracked(function()
	while S.Alive do
		task.wait(0.5)
		local anyDrop = false
		for _, obj in ipairs(Workspace:GetDescendants()) do
			if obj.Name == "GunDrop" and obj:IsA("BasePart") and obj.Parent then
				anyDrop = true
				if not Ref.Drops[obj] then
					Ref.Drops[obj] = true
					Connect(obj.Touched, function(hit)
						if not S.Alive then return end
						local ch = hit.Parent
						local h = ch and ch:FindFirstChildOfClass("Humanoid")
						if h and h.Health > 0 then
							local p = Players:GetPlayerFromCharacter(ch)
							local re = p and Ref.Roles[p.Name]
							if p and re and re.Role == "Innocent" and not re.Dead and (IsSheriffDead() or not HasAliveHero()) then
								Ref.Heroes[p] = true
								if Ref.Fn.UpdateESP then Ref.Fn.UpdateESP() end
							end
						end
					end)
				end
			end
		end
		if not anyDrop then table.clear(Ref.Drops) end
		SyncHeroes()
	end
end)

SpawnTracked(function()
	while S.Alive do
		local gd = FindGunDrop()
		if not gd then
			task.wait(0.2)
		else
			if S.AutoGrab.Enabled and gd.Parent and Player.Character and Player.Character:FindFirstChild("HumanoidRootPart") then
				if GetRole(Player) == "Innocent" and not HasItem(Player, "Gun", false) then
					local hrp = Player.Character.HumanoidRootPart
					local orig = hrp.CFrame
					hrp.CFrame = gd.CFrame + Vector3.new(0, 2, 0)
					DelayTracked(0.1, function()
						if S.Alive and hrp and hrp.Parent then hrp.CFrame = orig end
					end)
					while S.Alive and gd and gd.Parent do task.wait(0.1) end
				end
			end
			task.wait(0.1)
		end
	end
end)

SpawnTracked(function()
	while S.Alive do
		task.wait(0.15)
		if Ref.Fn.UpdateESP then Ref.Fn.UpdateESP() end
	end
end)

Connect(RunService.Heartbeat, function(dt)
	if not S.Alive then return end
	UpdateTroll(dt, true)
	local char = Player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not hrp or not hum or hum.Health <= 0 then return end

	if S.Fling.Active then UpdateTargetedFling(char, hrp, hum, dt); return end

	local didManual = false
	if S.Murderer.KillAllButtonEnabled and S.Murderer.KillAllTriggered then
		if not FindUsableKnife() then
			Ref.Fn.StopManualKillAll()
		else
			if not S.ManualKillAllAnchor then S.ManualKillAllAnchor = hrp.CFrame end
			S.ManualKillAllActive = true
			local keep, done = RunKillAll(char, hrp, hum, S.ManualKillAllAnchor)
			if done or not keep then Ref.Fn.StopManualKillAll() else didManual = true end
		end
	elseif S.ManualKillAllActive then
		Ref.Fn.StopManualKillAll()
	end

	if not didManual then UpdateFarm(dt) end
end)

Connect(RunService.RenderStepped, function(dt)
	if not S.Alive then return end
	UpdateTroll(dt, false)

	local rb = Color3.fromHSV((tick() * 0.25) % 1, 0.85, 1)
	if S.RainbowOutline then Ref.MainStroke.Color = rb end
	if S.RainbowTheme then
		local dk = rb:Lerp(Color3.fromRGB(15, 15, 20), 0.45)
		local dkr = rb:Lerp(Color3.fromRGB(10, 10, 15), 0.65)
		Ref.Main.BackgroundColor3, Ref.Body.BackgroundColor3 = dk, dk
		Ref.Header.BackgroundColor3, Ref.HeaderCover.BackgroundColor3 = rb, rb
		Ref.Sidebar.BackgroundColor3 = dkr
		for _, tab in pairs(Ref.Tabs) do tab.BackgroundColor3 = rb end
		if Ref.FarmSpeedFill then Ref.FarmSpeedFill.BackgroundColor3 = rb end
		if Ref.TrollFill then Ref.TrollFill.BackgroundColor3 = rb end
		if Ref.EvilTrollFill then Ref.EvilTrollFill.BackgroundColor3 = rb end
		if Ref.SliderFill then Ref.SliderFill.BackgroundColor3 = rb end
		for _, b in ipairs(Ref.HeaderBtns) do b.BackgroundColor3 = dkr end
		for _, r in ipairs(Ref.ActionBtns) do r.Button.BackgroundColor3, r.Stroke.Color = dk, rb end
		for _, r in ipairs(Ref.Toggles) do
			r.Row.BackgroundColor3 = dk
			r.Button.BackgroundColor3 = r.Enabled and rb or Color3.fromRGB(0, 0, 0)
			r.Stroke.Color, r.Stroke.Transparency = Color3.fromRGB(0, 0, 0), 0
		end
		for _, r in ipairs(Ref.Accordions) do r.Container.BackgroundColor3 = dk end
	end

	local cam = Workspace.CurrentCamera
	local _, inHand = Ref.Fn.UpdateAimbot(true)
	if S.Aimbot.Enabled and inHand and Player.Character and Player.Character:FindFirstChild("HumanoidRootPart") and cam then
		local _, tp = FindMurdererShootTarget()
		if tp then cam.CFrame = CFrame.new(cam.CFrame.Position, tp.Position) end
	end
end)

do
	local drag, startP, winP, inpObj = false, nil, nil, nil
	Connect(Ref.Header.InputBegan, function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
			drag, startP, winP, inpObj = true, inp.Position, Ref.Main.Position, inp
		end
	end)
	Connect(UIS.InputChanged, function(inp)
		if drag and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
			local d = inp.Position - startP
			Ref.Main.Position = UDim2.new(winP.X.Scale, winP.X.Offset + d.X, winP.Y.Scale, winP.Y.Offset + d.Y)
		end
	end)
	Connect(UIS.InputEnded, function(inp)
		if inp == inpObj or inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
			drag, inpObj = false, nil
		end
	end)
end

local function HookPlayer(p)
	local function onChar()
		if p == Player then
			S.SavedJump = nil
			if Ref.Fn.StopFling then Ref.Fn.StopFling() end
			if Ref.Fn.StopManualKillAll then Ref.Fn.StopManualKillAll() end
			if Ref.Fn.StopFarmFlight then Ref.Fn.StopFarmFlight() end
		end
		RemoveESP(p)
		Ref.Heroes[p] = nil
		DelayTracked(0.1, function()
			if S.Alive and Ref.Fn.UpdateESP then Ref.Fn.UpdateESP() end
		end)
	end
	Connect(p.CharacterRemoving, onChar)
	Connect(p.CharacterAdded, onChar)
end

for _, p in ipairs(Players:GetPlayers()) do HookPlayer(p) end
Connect(Players.PlayerAdded, HookPlayer)
Connect(Players.PlayerRemoving, function(p)
	RemoveESP(p)
	Ref.Roles[p.Name] = nil
	Ref.Heroes[p] = nil
end)

Connect(btnCls.Activated, Cleanup)
ApplyTransparency()
ApplyNormalTheme()
