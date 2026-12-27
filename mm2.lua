-- Окно Christmas2026 + счётчик Snow Token + счётчик сумки + AutoFarm MM2 (Fast/Teleport/Underground)
-- + Shoot Murderer + Snow Token ESP + Tracer ESP + Drag/Minimize/Shutdown (Delta Android)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")
local Stats = game:GetService("Stats")

local player = Players.LocalPlayer
local LocalPlayer = player
local PlayerGui = player:WaitForChild("PlayerGui")

local OLD = PlayerGui:FindFirstChild("Christmas2026_TokenHUD")
if OLD then OLD:Destroy() end

local function safeRequire(inst)
	if not inst or not inst:IsA("ModuleScript") then return nil end
	local ok, mod = pcall(require, inst)
	return ok and mod or nil
end

local SharedServices = ReplicatedStorage:FindFirstChild("SharedServices")
local ModulesFolder = ReplicatedStorage:FindFirstChild("Modules")
local ClientServices = ReplicatedStorage:FindFirstChild("ClientServices")
local DatabaseFolder = ReplicatedStorage:FindFirstChild("Database")

local EventInfoService = safeRequire(SharedServices and SharedServices:FindFirstChild("EventInfoService"))
local ProfileData = safeRequire(ModulesFolder and ModulesFolder:FindFirstChild("ProfileData"))
local ItemService = safeRequire(ClientServices and ClientServices:FindFirstChild("ItemService"))
local DatabaseSync = safeRequire(DatabaseFolder and DatabaseFolder:FindFirstChild("Sync"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes", 10)
local InventoryRemotes = Remotes and Remotes:FindFirstChild("Inventory")
local GameplayRemotes = Remotes and Remotes:FindFirstChild("Gameplay")
local CoinCollectedRemote = GameplayRemotes and GameplayRemotes:FindFirstChild("CoinCollected")
local CoinsStartedRemote = GameplayRemotes and GameplayRemotes:FindFirstChild("CoinsStarted")

local CurrencyName = "SnowToken"
if EventInfoService and type(EventInfoService.WaitForInitializedAsync) == "function" then
	pcall(function()
		local mainEvent = EventInfoService:WaitForInitializedAsync():GetMainEvent()
		local cName = mainEvent and mainEvent.EventStartInfo and mainEvent.EventStartInfo.CurrencyName
		if type(cName) == "string" and cName ~= "" then CurrencyName = cName end
	end)
end

local CONFIG = {
	StrictRoundCheck = true,
	FarmSpeedDefault = 16,
	FarmSpeedMin = 1,
	FarmSpeedMax = 30,
	ClusterRadius = 16,
	ArrivalRadius = 1.25,
	CoinTimeout = 6.0,
	CoinBlacklistTTL = 4.0,
	MurdererEscapeRadius = 9,
	MurdererSafeRadius = 15,
	EscapeSpeed = 38,
	MurdererScanInterval = 0.12,
	LiveStateCheckInterval = 0.15,
	RoleCacheTTL = 90,
	ContainerSearchCooldown = 0.35,
	TeleportCooldown = 2.5,
	TeleportCooldownMin = 0.5,
	TeleportCooldownMax = 5,
	TeleportHoldTime = 0.5,
	UndergroundMargin = 0.15,
	TargetCoins = 100000,
	GingersprayImage = "rbxassetid://11314183959",
	FallbackSnowTokenIcon = "rbxassetid://11314183959",
	SoundClick = "rbxassetid://6895079853",
	BarColor = Color3.fromRGB(95, 140, 170),
	SwitchOff = Color3.fromRGB(84, 110, 138),
	SwitchOn = Color3.fromRGB(58, 158, 108),
	KnobOff = UDim2.new(0, 3, 0.5, -9),
	KnobOn = UDim2.new(1, -21, 0.5, -9),
	MethodActive = Color3.fromRGB(58, 158, 108),
	MethodInactive = Color3.fromRGB(84, 110, 138),
	EspColor = Color3.fromRGB(45, 145, 255),
}

local S = {
	farmSpeed = CONFIG.FarmSpeedDefault,
	autoFarmEnabled = false,
	avoidMurdererEnabled = true,
	fullBagActionActive = false,
	farmMethod = "Fast",
	teleportReturnCFrame = nil,
	teleportCooldown = CONFIG.TeleportCooldown,
	espSnowTokenEnabled = false,
	espTracerEnabled = false,
	roundEpoch = 0,
	hasReceivedRoleData = false,
	roundActive = false,
	roundRolesCache = {},
	activeCoinContainerRef = nil,
	lastLiveStateSignature = "",
	farmSessionId = 0,
	farmRunId = 0,
	collectedCoins = {},
	cachedCoinContainer = nil,
	containerRemovingConn = nil,
	lastContainerSearchTime = 0,
	liveMurdererPositions = {},
	isClosed = false,
	playerRoundData = {},
	noclipParts = {},
	noclipSnapshot = {},
	noclipActive = false,
	noclipConn = nil,
	charDescAddedConn = nil,
	manualControlsLocked = false,
	cachedControls = nil,
	animDisabled = false,
	savedAnimTracks = {},
	animPlayedConn = nil,
	savedAnimateEnabled = nil,
	savedPlatformStand = nil,
	alignOrientation = nil,
	alignVelocity = nil,
	alignAttachment = nil,
	bagMax = nil,
	currentBagCoins = 0,
	resolvedSnowTokenImg = "",
	activeTargetCoin = nil,
	activeTargetPos = nil,
	manualAnchorCFrame = nil,
	autoAnchorCFrame = nil,
	anchorSearching = false,
	anchorSearchDone = false,
	lastTeleportTick = 0,
	teleportLastCoinPos = nil,
	lastShotT = 0,
	shootingBusy = false,
	shootDataConn = nil,
	shootEnabled = false,
	shootRunId = 0,
	aimPart = nil,
	aimSamples = {},
	aimTeleportUntil = 0,
	murdererTrackConn = nil,
	lobbyCheckCache = false,
	lobbyCheckTime = -math.huge,
	roundConnections = {},
	playerDynamicConns = {},
	espHighlights = {},
	tracer = {},
	conns = {},
	dragging = false,
	dragTarget = nil,
	dragStart = Vector3.zero,
	startPos = UDim2.new(),
	pillDragged = false,
	slidingSpeed = false,
	slidingTeleportSpeed = false,
}

local UI = {}
local F = {}

local function playUiSound(sound)
	if not sound or S.isClosed then return end
	pcall(function()
		if not sound.Parent then sound.Parent = UI.ScreenGui end
		sound.TimePosition = 0
		sound:Play()
	end)
end

local function setStatusText(text)
	if not S.isClosed and UI.StatusLabel and UI.StatusLabel.Parent then
		UI.StatusLabel.Text = text
	end
end

local function setSwitchVisual(sw, knob, on)
	sw.BackgroundColor3 = on and CONFIG.SwitchOn or CONFIG.SwitchOff
	TweenService:Create(knob, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = on and CONFIG.KnobOn or CONFIG.KnobOff,
	}):Play()
end

-- === 1. UI ===
(function()
	local function makeSwitchRow(parent, name, labelText, order, initialOn)
		local row = Instance.new("Frame")
		row.Name = name .. "Row"; row.LayoutOrder = order; row.Size = UDim2.new(1, -16, 0, 32)
		row.BackgroundTransparency = 1; row.ZIndex = 5; row.Parent = parent

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, -64, 1, 0); lbl.BackgroundTransparency = 1; lbl.Text = labelText
		lbl.AutoLocalize = false; lbl.Font = Enum.Font.GothamBold; lbl.TextColor3 = Color3.fromRGB(255, 255, 255)
		lbl.TextScaled = true; lbl.TextXAlignment = Enum.TextXAlignment.Left; lbl.ZIndex = 5; lbl.Parent = row
		Instance.new("UIStroke", lbl).Thickness = 1.5

		local sw = Instance.new("TextButton")
		sw.Size = UDim2.new(0, 50, 0, 24); sw.Position = UDim2.new(1, -50, 0.5, -12)
		sw.BackgroundColor3 = initialOn and CONFIG.SwitchOn or CONFIG.SwitchOff; sw.Text = ""
		sw.AutoLocalize = false; sw.AutoButtonColor = false; sw.BorderSizePixel = 0; sw.ZIndex = 5; sw.Parent = row
		Instance.new("UICorner", sw).CornerRadius = UDim.new(0, 12)

		local knob = Instance.new("Frame")
		knob.Size = UDim2.new(0, 18, 0, 18); knob.Position = initialOn and CONFIG.KnobOn or CONFIG.KnobOff
		knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255); knob.BorderSizePixel = 0; knob.ZIndex = 6; knob.Parent = sw
		Instance.new("UICorner", knob).CornerRadius = UDim.new(0, 9)
		return row, sw, knob
	end

	local function stylePanelButton(btn, bg)
		btn.Font = Enum.Font.GothamBold; btn.BackgroundColor3 = bg
		Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 10)
		local st = Instance.new("UIStroke"); st.Color = Color3.fromRGB(36, 56, 78); st.Thickness = 1.5; st.Parent = btn
	end

	local sg = Instance.new("ScreenGui")
	sg.Name = "Christmas2026_TokenHUD"; sg.AutoLocalize = false; sg.ResetOnSpawn = false
	sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling; sg.IgnoreGuiInset = true; sg.Parent = PlayerGui
	UI.ScreenGui = sg

	local snd = Instance.new("Sound")
	snd.Name = "UI_Click"; snd.SoundId = CONFIG.SoundClick; snd.Volume = 0.35
	snd.RollOffMode = Enum.RollOffMode.Linear; snd.Parent = SoundService
	UI.ClickSound = snd

	local th = Instance.new("Frame")
	th.Name = "CoinToastHolder"; th.AnchorPoint = Vector2.new(0.5, 0); th.Position = UDim2.new(0.5, 0, 0.08, 0)
	th.Size = UDim2.new(0, 150, 0, 220); th.BackgroundTransparency = 1; th.ZIndex = 20; th.Parent = sg
	local tl = Instance.new("UIListLayout"); tl.HorizontalAlignment = Enum.HorizontalAlignment.Center; tl.Padding = UDim.new(0, 6); tl.Parent = th
	UI.ToastHolder = th

	local SIDEBAR_SCALE = 0.13
	local win = Instance.new("Frame")
	win.Name = "Window"; win.Size = UDim2.fromScale(0.56, 0.56); win.Position = UDim2.new(0.22, 0, 0.14, 0)
	win.BackgroundColor3 = Color3.new(1, 1, 1); win.BorderSizePixel = 0; win.ClipsDescendants = true; win.Active = true; win.Parent = sg
	Instance.new("UICorner", win).CornerRadius = UDim.new(0, 12)
	local aspect = Instance.new("UIAspectRatioConstraint"); aspect.AspectRatio = 1.65; aspect.DominantAxis = Enum.DominantAxis.Width; aspect.Parent = win
	local sz = Instance.new("UISizeConstraint"); sz.MinSize = Vector2.new(540, 340); sz.MaxSize = Vector2.new(860, 560); sz.Parent = win
	local grad = Instance.new("UIGradient"); grad.Rotation = 90; grad.Color = ColorSequence.new(Color3.fromRGB(210, 238, 255), Color3.fromRGB(95, 165, 205)); grad.Parent = win
	local stroke = Instance.new("UIStroke"); stroke.Color = Color3.fromRGB(48, 76, 108); stroke.Thickness = 2.5; stroke.Parent = win
	UI.Window = win

	local side = Instance.new("Frame")
	side.Position = UDim2.fromScale(0.02, 0.15); side.Size = UDim2.fromScale(SIDEBAR_SCALE, 0.80)
	side.BackgroundColor3 = CONFIG.BarColor; side.BackgroundTransparency = 0.15; side.BorderSizePixel = 0; side.ZIndex = 4; side.Parent = win
	Instance.new("UICorner", side).CornerRadius = UDim.new(0, 12)
	local pad = Instance.new("UIPadding"); pad.PaddingTop = UDim.new(0, 8); pad.PaddingBottom = UDim.new(0, 8); pad.PaddingLeft = UDim.new(0, 6); pad.PaddingRight = UDim.new(0, 6); pad.Parent = side
	local ll = Instance.new("UIListLayout"); ll.HorizontalAlignment = Enum.HorizontalAlignment.Center; ll.SortOrder = Enum.SortOrder.LayoutOrder; ll.Padding = UDim.new(0, 8); ll.Parent = side

	local function makeTab(name, text, order)
		local b = Instance.new("TextButton")
		b.Name = name; b.LayoutOrder = order; b.Size = UDim2.new(1, 0, 0, 38); b.BackgroundColor3 = CONFIG.SwitchOff
		b.Text = text; b.AutoLocalize = false; b.Font = Enum.Font.GothamBold; b.TextColor3 = Color3.fromRGB(255, 255, 255)
		b.TextScaled = true; b.AutoButtonColor = false; b.BorderSizePixel = 0; b.ZIndex = 5; b.Parent = side
		Instance.new("UICorner", b).CornerRadius = UDim.new(0, 10)
		return b
	end
	UI.FarmTabBtn = makeTab("TabFarm", "Farm", 1)
	UI.EspTabBtn = makeTab("TabESP", "ESP", 2)

	local pagePos = UDim2.fromScale(SIDEBAR_SCALE + 0.035, 0)
	local pageSize = UDim2.fromScale(1 - (SIDEBAR_SCALE + 0.035), 1)
	UI.FarmTab = Instance.new("Frame"); UI.FarmTab.Position = pagePos; UI.FarmTab.Size = pageSize; UI.FarmTab.BackgroundTransparency = 1; UI.FarmTab.ZIndex = 3; UI.FarmTab.Parent = win
	UI.EspTab = Instance.new("Frame"); UI.EspTab.Position = pagePos; UI.EspTab.Size = pageSize; UI.EspTab.BackgroundTransparency = 1; UI.EspTab.Visible = false; UI.EspTab.ZIndex = 3; UI.EspTab.Parent = win

	local minBtn = Instance.new("TextButton"); minBtn.Size = UDim2.fromScale(0.065, 0.105); minBtn.Position = UDim2.fromScale(0.835, 0.03); minBtn.BackgroundColor3 = CONFIG.BarColor; minBtn.Text = "-"; minBtn.Font = Enum.Font.GothamBold; minBtn.TextColor3 = Color3.fromRGB(255, 255, 255); minBtn.TextScaled = true; minBtn.BorderSizePixel = 0; minBtn.ZIndex = 5; minBtn.Parent = win; Instance.new("UICorner", minBtn).CornerRadius = UDim.new(0, 12); UI.MinimizeBtn = minBtn
	local clsBtn = Instance.new("TextButton"); clsBtn.Size = UDim2.fromScale(0.065, 0.105); clsBtn.Position = UDim2.fromScale(0.912, 0.03); clsBtn.BackgroundColor3 = Color3.fromRGB(200, 50, 55); clsBtn.Text = "X"; clsBtn.Font = Enum.Font.GothamBold; clsBtn.TextColor3 = Color3.fromRGB(255, 255, 255); clsBtn.TextScaled = true; clsBtn.BorderSizePixel = 0; clsBtn.ZIndex = 5; clsBtn.Parent = win; Instance.new("UICorner", clsBtn).CornerRadius = UDim.new(0, 12); UI.CloseBtn = clsBtn
	local title = Instance.new("TextLabel"); title.Size = UDim2.fromScale(0.45, 0.10); title.Position = UDim2.fromScale(0.28, 0.03); title.BackgroundTransparency = 1; title.Text = "Рождество Hub"; title.Font = Enum.Font.GothamBold; title.TextScaled = true; title.TextColor3 = Color3.fromRGB(255, 255, 255); title.ZIndex = 4; title.Parent = win; Instance.new("UIStroke", title).Thickness = 2

	local christmasGui = PlayerGui:FindFirstChild("CrossPlatform") and PlayerGui.CrossPlatform:FindFirstChild("Christmas2026")
	local origTokens = christmasGui and christmasGui:FindFirstChild("MainEvent") and christmasGui.MainEvent:FindFirstChild("Main")
		and ((christmasGui.MainEvent.Main:FindFirstChild("BattlePass") and christmasGui.MainEvent.Main.BattlePass:FindFirstChild("Title") and christmasGui.MainEvent.Main.BattlePass.Title:FindFirstChild("Tokens"))
			or (christmasGui.MainEvent.Main:FindFirstChild("ShopBundles") and christmasGui.MainEvent.Main.ShopBundles:FindFirstChild("Title") and christmasGui.MainEvent.Main.ShopBundles.Title:FindFirstChild("Tokens")))
	if origTokens then
		local okC, cloned = pcall(function() return origTokens:Clone() end)
		if okC and cloned then
			for _, d in ipairs(cloned:GetDescendants()) do if d:IsA("LuaSourceContainer") then d:Destroy() end end
			cloned.Name = "Tokens"; cloned.Position = UDim2.fromScale(0.02, 0.15); cloned.Size = UDim2.fromScale(0.63, 0.12); cloned.Visible = true; cloned.ZIndex = 4; cloned.Parent = UI.FarmTab
			UI.BalanceLabel = cloned:FindFirstChild("TextLabel", true); UI.TokenIconImage = cloned:FindFirstChild("Icon", true)
		end
	end
	if not UI.BalanceLabel then
		local tokFrame = Instance.new("Frame"); tokFrame.Position = UDim2.fromScale(0.02, 0.15); tokFrame.Size = UDim2.fromScale(0.63, 0.12); tokFrame.BackgroundColor3 = CONFIG.BarColor; tokFrame.BackgroundTransparency = 0.12; tokFrame.BorderSizePixel = 0; tokFrame.ZIndex = 4; tokFrame.Parent = UI.FarmTab; Instance.new("UICorner", tokFrame).CornerRadius = UDim.new(1, 0)
		local tokIcon = Instance.new("ImageLabel"); tokIcon.Size = UDim2.fromScale(0.12, 0.9); tokIcon.Position = UDim2.fromScale(0.01, 0.05); tokIcon.BackgroundTransparency = 1; tokIcon.ScaleType = Enum.ScaleType.Fit; tokIcon.Parent = tokFrame; UI.TokenIconImage = tokIcon
		local bal = Instance.new("TextLabel"); bal.Size = UDim2.fromScale(0.84, 1); bal.Position = UDim2.fromScale(0.15, 0); bal.BackgroundTransparency = 1; bal.Font = Enum.Font.GothamBold; bal.TextColor3 = Color3.fromRGB(255, 255, 255); bal.TextScaled = true; bal.TextXAlignment = Enum.TextXAlignment.Left; bal.Text = "0"; bal.Parent = tokFrame; Instance.new("UIStroke", bal).Thickness = 2; UI.BalanceLabel = bal
	end

	local bagFrame = Instance.new("Frame"); bagFrame.Position = UDim2.fromScale(0.02, 0.29); bagFrame.Size = UDim2.fromScale(0.63, 0.13); bagFrame.BackgroundColor3 = CONFIG.BarColor; bagFrame.BackgroundTransparency = 0.12; bagFrame.BorderSizePixel = 0; bagFrame.ZIndex = 4; bagFrame.Parent = UI.FarmTab; Instance.new("UICorner", bagFrame).CornerRadius = UDim.new(0, 12)
	local bagCap = Instance.new("TextLabel"); bagCap.Size = UDim2.fromScale(0.42, 0.85); bagCap.Position = UDim2.fromScale(0.03, 0.075); bagCap.BackgroundTransparency = 1; bagCap.Text = "В сумке"; bagCap.Font = Enum.Font.GothamBold; bagCap.TextScaled = true; bagCap.TextXAlignment = Enum.TextXAlignment.Left; bagCap.TextColor3 = Color3.fromRGB(255, 255, 255); bagCap.ZIndex = 5; bagCap.Parent = bagFrame; UI.BagCaption = bagCap
	local bagCnt = Instance.new("TextLabel"); bagCnt.Size = UDim2.fromScale(0.38, 0.8); bagCnt.Position = UDim2.fromScale(0.46, 0.1); bagCnt.BackgroundTransparency = 1; bagCnt.Text = "0"; bagCnt.Font = Enum.Font.GothamBold; bagCnt.TextScaled = true; bagCnt.TextXAlignment = Enum.TextXAlignment.Right; bagCnt.TextColor3 = Color3.fromRGB(255, 255, 255); bagCnt.ZIndex = 6; bagCnt.Parent = bagFrame; UI.BagCountLabel = bagCnt
	local bagIco = Instance.new("ImageLabel"); bagIco.Size = UDim2.fromScale(0.11, 0.7); bagIco.Position = UDim2.fromScale(0.86, 0.15); bagIco.BackgroundTransparency = 1; bagIco.ScaleType = Enum.ScaleType.Fit; bagIco.ZIndex = 6; bagIco.Parent = bagFrame; UI.BagSnowIcon = bagIco

	local origBagCont = ReplicatedStorage:FindFirstChild("MainGUI") and ReplicatedStorage.MainGUI:FindFirstChild("Game") and ReplicatedStorage.MainGUI.Game:FindFirstChild("CoinBags") and ReplicatedStorage.MainGUI.Game.CoinBags:FindFirstChild("Container")
	UI.OrigBagIconImage = ""
	if origBagCont then
		for _, ch in ipairs(origBagCont:GetChildren()) do
			local ic = ch:FindFirstChild("CurrencyFrame") and ch.CurrencyFrame:FindFirstChild("Icon")
			if ic and ic:IsA("ImageLabel") and ic.Image ~= "" then UI.OrigBagIconImage = ic.Image; break end
		end
	end

	local fp = Instance.new("ScrollingFrame"); fp.Position = UDim2.fromScale(0.02, 0.44); fp.Size = UDim2.fromScale(0.63, 0.51); fp.BackgroundColor3 = CONFIG.BarColor; fp.BackgroundTransparency = 0.12; fp.BorderSizePixel = 0; fp.ScrollBarThickness = 4; fp.CanvasSize = UDim2.new(0, 0, 0, 0); fp.AutomaticCanvasSize = Enum.AutomaticSize.Y; fp.ZIndex = 4; fp.Parent = UI.FarmTab; Instance.new("UICorner", fp).CornerRadius = UDim.new(0, 12); UI.FarmPanel = fp
	local fpad = Instance.new("UIPadding"); fpad.PaddingTop = UDim.new(0, 8); fpad.PaddingBottom = UDim.new(0, 8); fpad.Parent = fp
	local fl = Instance.new("UIListLayout"); fl.HorizontalAlignment = Enum.HorizontalAlignment.Center; fl.SortOrder = Enum.SortOrder.LayoutOrder; fl.Padding = UDim.new(0, 6); fl.Parent = fp

	_, UI.AutoFarmSwitch, UI.AutoFarmKnob = makeSwitchRow(fp, "AutoFarm", "Auto Farm", 1, false)
	local sh = Instance.new("TextLabel"); sh.LayoutOrder = 2; sh.Size = UDim2.new(1, -16, 0, 22); sh.BackgroundTransparency = 1; sh.Text = ("Farm Speed: %d studs/s"):format(S.farmSpeed); sh.Font = Enum.Font.GothamBold; sh.TextColor3 = Color3.fromRGB(255, 255, 255); sh.TextScaled = true; sh.TextXAlignment = Enum.TextXAlignment.Left; sh.ZIndex = 5; sh.Parent = fp; UI.SpeedHeader = sh
	local st = Instance.new("Frame"); st.LayoutOrder = 3; st.Size = UDim2.new(1, -18, 0, 22); st.BackgroundColor3 = Color3.fromRGB(54, 82, 110); st.BorderSizePixel = 0; st.Active = true; st.ZIndex = 5; st.Parent = fp; Instance.new("UICorner", st).CornerRadius = UDim.new(0, 8); UI.SliderTrack = st
	local sf = Instance.new("Frame"); sf.Size = UDim2.new((S.farmSpeed - CONFIG.FarmSpeedMin) / (CONFIG.FarmSpeedMax - CONFIG.FarmSpeedMin), 0, 1, 0); sf.BackgroundColor3 = Color3.fromRGB(130, 206, 255); sf.BorderSizePixel = 0; sf.ZIndex = 6; sf.Parent = st; Instance.new("UICorner", sf).CornerRadius = UDim.new(0, 8); UI.SliderFill = sf
	_, UI.AvoidMurdererSwitch, UI.AvoidMurdererKnob = makeSwitchRow(fp, "AvoidMurderer", "Avoid Murderer", 4, true)
	local stl = Instance.new("TextLabel"); stl.LayoutOrder = 5; stl.Size = UDim2.new(1, -16, 0, 30); stl.BackgroundTransparency = 1; stl.Text = "Status: Idle"; stl.Font = Enum.Font.GothamBold; stl.TextColor3 = Color3.fromRGB(235, 248, 255); stl.TextScaled = true; stl.TextXAlignment = Enum.TextXAlignment.Left; stl.ZIndex = 5; stl.Parent = fp; UI.StatusLabel = stl
	_, UI.ShootSwitch, UI.ShootKnob = makeSwitchRow(fp, "ShootMurderer", "Shoot Murderer (bag full)", 6, false)

	local mh = Instance.new("TextButton"); mh.LayoutOrder = 7; mh.Size = UDim2.new(1, -16, 0, 30); mh.Text = "Farm method: Fast  [+]"; mh.TextColor3 = Color3.fromRGB(255, 255, 255); mh.TextScaled = true; mh.BorderSizePixel = 0; mh.ZIndex = 5; mh.Parent = fp; stylePanelButton(mh, Color3.fromRGB(64, 112, 152)); UI.MethodHeader = mh
	local mb = Instance.new("Frame"); mb.LayoutOrder = 8; mb.Size = UDim2.new(1, -16, 0, 200); mb.BackgroundTransparency = 1; mb.Visible = false; mb.ZIndex = 5; mb.Parent = fp; UI.MethodBody = mb
	UI.MethodButtons = {}
	local names = { "Fast", "Teleport", "Underground" }
	local labels = { Fast = "Fast (normal)", Teleport = "Teleport (fountain)", Underground = "Underground" }
	for i, n in ipairs(names) do
		local b = Instance.new("TextButton"); b.Position = UDim2.new(0, 0, 0, (i - 1) * 34); b.Size = UDim2.new(1, 0, 0, 30); b.Text = labels[n]; b.TextColor3 = Color3.fromRGB(255, 255, 255); b.TextScaled = true; b.BorderSizePixel = 0; b.ZIndex = 6; b.Parent = mb
		stylePanelButton(b, n == "Fast" and CONFIG.MethodActive or CONFIG.MethodInactive); UI.MethodButtons[n] = b
	end
	local anc = Instance.new("TextButton"); anc.Position = UDim2.new(0, 0, 0, 102); anc.Size = UDim2.new(1, 0, 0, 30); anc.Text = "Set Anchor Here (Teleport)"; anc.TextColor3 = Color3.fromRGB(255, 255, 255); anc.TextScaled = true; anc.BorderSizePixel = 0; anc.ZIndex = 6; anc.Parent = mb; stylePanelButton(anc, Color3.fromRGB(78, 118, 156)); UI.SetAnchorBtn = anc
	local tsh = Instance.new("TextLabel"); tsh.Position = UDim2.new(0, 0, 0, 138); tsh.Size = UDim2.new(1, 0, 0, 22); tsh.BackgroundTransparency = 1; tsh.Text = ("Teleport Cooldown: %.1f s"):format(S.teleportCooldown); tsh.Font = Enum.Font.GothamBold; tsh.TextColor3 = Color3.fromRGB(255, 255, 255); tsh.TextScaled = true; tsh.TextXAlignment = Enum.TextXAlignment.Left; tsh.ZIndex = 6; tsh.Parent = mb; UI.TeleportSpeedHeader = tsh
	local tst = Instance.new("Frame"); tst.Position = UDim2.new(0, 0, 0, 164); tst.Size = UDim2.new(1, -4, 0, 22); tst.BackgroundColor3 = Color3.fromRGB(54, 82, 110); tst.BorderSizePixel = 0; tst.Active = true; tst.ZIndex = 6; tst.Parent = mb; Instance.new("UICorner", tst).CornerRadius = UDim.new(0, 8); UI.TeleportSliderTrack = tst
	local tsf = Instance.new("Frame"); tsf.Size = UDim2.new((S.teleportCooldown - CONFIG.TeleportCooldownMin) / (CONFIG.TeleportCooldownMax - CONFIG.TeleportCooldownMin), 0, 1, 0); tsf.BackgroundColor3 = Color3.fromRGB(130, 206, 255); tsf.BorderSizePixel = 0; tsf.ZIndex = 7; tsf.Parent = tst; Instance.new("UICorner", tsf).CornerRadius = UDim.new(0, 8); UI.TeleportSliderFill = tsf

	local sp = Instance.new("Frame"); sp.Size = UDim2.fromScale(0.31, 0.80); sp.Position = UDim2.fromScale(0.67, 0.15); sp.BackgroundColor3 = CONFIG.BarColor; sp.BackgroundTransparency = 0.12; sp.BorderSizePixel = 0; sp.ZIndex = 4; sp.Parent = UI.FarmTab; Instance.new("UICorner", sp).CornerRadius = UDim.new(0, 12)
	local img = Instance.new("ImageLabel"); img.Size = UDim2.fromScale(0.76, 0.54); img.Position = UDim2.fromScale(0.12, 0.16); img.BackgroundColor3 = Color3.fromRGB(82, 114, 146); img.BackgroundTransparency = 0.25; img.Image = CONFIG.GingersprayImage; img.ScaleType = Enum.ScaleType.Fit; img.ZIndex = 5; img.Parent = sp; Instance.new("UICorner", img).CornerRadius = UDim.new(0, 12)
	local gr = Instance.new("Frame"); gr.Size = UDim2.fromScale(0.9, 0.16); gr.Position = UDim2.fromScale(0.05, 0.78); gr.BackgroundColor3 = Color3.fromRGB(82, 114, 146); gr.BackgroundTransparency = 0.25; gr.BorderSizePixel = 0; gr.ZIndex = 5; gr.Parent = sp; Instance.new("UICorner", gr).CornerRadius = UDim.new(0, 10)
	local gt = Instance.new("TextLabel"); gt.Size = UDim2.fromScale(0.76, 0.85); gt.Position = UDim2.fromScale(0.04, 0.075); gt.BackgroundTransparency = 1; gt.Text = tostring(CONFIG.TargetCoins) .. "/0"; gt.Font = Enum.Font.GothamBold; gt.TextColor3 = Color3.fromRGB(255, 255, 255); gt.TextScaled = true; gt.TextXAlignment = Enum.TextXAlignment.Right; gt.ZIndex = 6; gt.Parent = gr; UI.GoalText = gt
	local gi = Instance.new("ImageLabel"); gi.Size = UDim2.fromScale(0.16, 0.75); gi.Position = UDim2.fromScale(0.82, 0.125); gi.BackgroundTransparency = 1; gi.Image = CONFIG.FallbackSnowTokenIcon; gi.ScaleType = Enum.ScaleType.Fit; gi.ZIndex = 6; gi.Parent = gr; UI.GoalTokenIcon = gi

	local ep = Instance.new("Frame"); ep.Position = UDim2.fromScale(0.02, 0.15); ep.Size = UDim2.fromScale(0.96, 0.80); ep.BackgroundColor3 = CONFIG.BarColor; ep.BackgroundTransparency = 0.12; ep.BorderSizePixel = 0; ep.ZIndex = 4; ep.Parent = UI.EspTab; Instance.new("UICorner", ep).CornerRadius = UDim.new(0, 12); UI.EspPanel = ep
	local epad = Instance.new("UIPadding"); epad.PaddingTop = UDim.new(0, 12); epad.PaddingBottom = UDim.new(0, 12); epad.PaddingLeft = UDim.new(0, 12); epad.PaddingRight = UDim.new(0, 12); epad.Parent = ep
	local el = Instance.new("UIListLayout"); el.HorizontalAlignment = Enum.HorizontalAlignment.Center; el.SortOrder = Enum.SortOrder.LayoutOrder; el.Padding = UDim.new(0, 10); el.Parent = ep
	_, UI.EspSnowTokenSwitch, UI.EspSnowTokenKnob = makeSwitchRow(ep, "EspSnowToken", "Snow Token ESP", 2, false)
	_, UI.CoinTracerSwitch, UI.CoinTracerKnob = makeSwitchRow(ep, "CoinTracerESP", "Tracer ESP", 3, false)

	local pill = Instance.new("TextButton"); pill.AnchorPoint = Vector2.new(0.5, 0.5); pill.Size = UDim2.fromOffset(220, 42); pill.Position = UDim2.fromScale(0.5, 0.15); pill.BackgroundColor3 = Color3.fromRGB(95, 165, 205); pill.Text = "Рождество Hub"; pill.Font = Enum.Font.GothamBold; pill.TextColor3 = Color3.fromRGB(255, 255, 255); pill.TextScaled = true; pill.Visible = false; pill.Active = true; pill.ZIndex = 12; pill.Parent = sg; Instance.new("UICorner", pill).CornerRadius = UDim.new(0, 21); UI.MiniPill = pill
end)()

-- === 2. Базовые хелперы, валюта, тосты, раунд ===
(function()
	function F.isAliveCharacter(char)
		if not char or not char.Parent or char:GetAttribute("Dead") == true then return false end
		local hum = char:FindFirstChildOfClass("Humanoid")
		if not hum or hum.Health <= 0 or hum:GetState() == Enum.HumanoidStateType.Dead then return false end
		return (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")) ~= nil
	end

	function F.isValidCoinContainer(inst)
		return inst ~= nil and inst.Parent ~= nil and inst.Name == "CoinContainer" and inst:IsDescendantOf(workspace)
	end

	function F.invalidateFarmSession(reasonText)
		S.farmSessionId += 1
		F.cleanupFlightState(player.Character)
		if reasonText then setStatusText(reasonText) end
	end

	function F.bindCoinContainer(cc)
		if S.isClosed or (S.activeCoinContainerRef == cc and S.cachedCoinContainer == cc) then return end
		if S.containerRemovingConn then S.containerRemovingConn:Disconnect(); S.containerRemovingConn = nil end
		S.activeCoinContainerRef = cc; S.cachedCoinContainer = cc; S.roundEpoch += 1; S.roundActive = true
		table.clear(S.collectedCoins)
		S.containerRemovingConn = cc.AncestryChanged:Connect(function(_, parent)
			if not parent and S.cachedCoinContainer == cc then
				S.cachedCoinContainer = nil; S.activeCoinContainerRef = nil; S.roundActive = false
				F.invalidateFarmSession("Status: CoinContainer removed — waiting")
			end
		end)
	end

	function F.getCoinContainer(allowSearch)
		if F.isValidCoinContainer(S.cachedCoinContainer) then return S.cachedCoinContainer end
		S.cachedCoinContainer = nil
		if allowSearch == false then return nil end
		local now = os.clock()
		if now - S.lastContainerSearchTime < CONFIG.ContainerSearchCooldown then return nil end
		S.lastContainerSearchTime = now
		local map = workspace:FindFirstChild("Map")
		local cc = map and map:FindFirstChild("CoinContainer")
		if cc then F.bindCoinContainer(cc); return cc end
		for _, ch in ipairs(workspace:GetChildren()) do
			if ch:IsA("Model") or ch:IsA("Folder") then
				local c2 = ch:FindFirstChild("CoinContainer")
				if c2 then F.bindCoinContainer(c2); return c2 end
			end
		end
		return nil
	end

	function F.updateCurrencyIcons()
		local ok, info = pcall(function() return ItemService and ItemService:GetDisplayInfo(CurrencyName, "Materials") end)
		local img = (ok and info and info.Image) or (DatabaseSync and DatabaseSync.Materials and DatabaseSync.Materials[CurrencyName] and DatabaseSync.Materials[CurrencyName].Image) or UI.OrigBagIconImage or CONFIG.FallbackSnowTokenIcon
		S.resolvedSnowTokenImg = img
		if UI.TokenIconImage and UI.TokenIconImage:IsA("ImageLabel") then UI.TokenIconImage.Image = img end
		UI.BagSnowIcon.Image = img; UI.GoalTokenIcon.Image = img
	end

	function F.getProfileCoinsCount()
		local ls = player:FindFirstChild("leaderstats")
		if ls then
			for _, n in ipairs({ "SnowTokens", "Snow Token", "SnowToken", "Tokens", "Coins" }) do
				local st = ls:FindFirstChild(n)
				if st and (st:IsA("IntValue") or st:IsA("NumberValue")) then return math.max(0, tonumber(st.Value) or 0) end
			end
		end
		local owned = ProfileData and ProfileData.Materials and ProfileData.Materials.Owned and ProfileData.Materials.Owned[CurrencyName]
		return math.max(0, tonumber(owned) or 0)
	end

	function F.showCoinToast(delta)
		if delta <= 0 or S.isClosed or not UI.ToastHolder.Parent then return end
		local toast = Instance.new("Frame"); toast.Size = UDim2.new(0, 96, 0, 34); toast.BackgroundColor3 = CONFIG.BarColor; toast.BackgroundTransparency = 0.12; toast.BorderSizePixel = 0; toast.ZIndex = 21; toast.Parent = UI.ToastHolder; Instance.new("UICorner", toast).CornerRadius = UDim.new(0, 10)
		local stroke = Instance.new("UIStroke"); stroke.Color = Color3.fromRGB(48, 76, 108); stroke.Thickness = 2; stroke.Parent = toast
		local lay = Instance.new("UIListLayout"); lay.FillDirection = Enum.FillDirection.Horizontal; lay.HorizontalAlignment = Enum.HorizontalAlignment.Center; lay.VerticalAlignment = Enum.VerticalAlignment.Center; lay.Padding = UDim.new(0, 6); lay.Parent = toast
		local lbl = Instance.new("TextLabel"); lbl.Size = UDim2.new(0, 36, 0, 24); lbl.BackgroundTransparency = 1; lbl.Text = ("+%d"):format(delta); lbl.Font = Enum.Font.GothamBold; lbl.TextScaled = true; lbl.TextColor3 = Color3.fromRGB(255, 255, 255); lbl.ZIndex = 22; lbl.Parent = toast
		local ico = Instance.new("ImageLabel"); ico.Size = UDim2.new(0, 24, 0, 24); ico.BackgroundTransparency = 1; ico.ScaleType = Enum.ScaleType.Fit; ico.Image = S.resolvedSnowTokenImg ~= "" and S.resolvedSnowTokenImg or CONFIG.FallbackSnowTokenIcon; ico.ZIndex = 22; ico.Parent = toast
		task.spawn(function()
			task.wait(0.9)
			if S.isClosed or not toast.Parent then return end
			local ti = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			TweenService:Create(toast, ti, { BackgroundTransparency = 1 }):Play(); TweenService:Create(stroke, ti, { Transparency = 1 }):Play(); TweenService:Create(lbl, ti, { TextTransparency = 1 }):Play(); TweenService:Create(ico, ti, { ImageTransparency = 1 }):Play()
			task.wait(0.4); if toast.Parent then toast:Destroy() end
		end)
	end

	function F.updateCurrencyLabels()
		local owned = (ProfileData and ProfileData.Materials and ProfileData.Materials.Owned and ProfileData.Materials.Owned[CurrencyName]) or 0
		if UI.BalanceLabel and UI.BalanceLabel.Parent then
			local ok, fmt = pcall(function() return ItemService and ItemService:CommaNumber(owned) end)
			UI.BalanceLabel.Text = (ok and fmt ~= nil) and tostring(fmt) or tostring(owned)
		end
		local pc = math.floor(F.getProfileCoinsCount())
		UI.GoalText.Text = ("%d/%d"):format(CONFIG.TargetCoins, pc)
		UI.MiniPill.Text = ("Рождество Hub  •  %d"):format(pc)
	end

	function F.isBagFull()
		if S.fullBagActionActive then return true end
		return type(S.bagMax) == "number" and S.bagMax > 0 and S.currentBagCoins >= S.bagMax
	end

	function F.setBagCount(amount, maxAmount)
		local numMax = tonumber(maxAmount)
		if numMax and numMax > 0 then S.bagMax = numMax end
		S.currentBagCoins = math.max(0, tonumber(amount) or 0)
		UI.BagCountLabel.Text = (S.bagMax and S.bagMax > 0) and (tostring(S.currentBagCoins) .. "/" .. tostring(S.bagMax)) or tostring(S.currentBagCoins)
		if S.bagMax and S.bagMax > 0 and S.currentBagCoins < S.bagMax and UI.BagCaption.Text == "FULL!" then UI.BagCaption.Text = "В сумке" end
	end

	function F.pruneExpiredRoles(now)
		for k, e in pairs(S.roundRolesCache) do if (now - e.updatedAt) > CONFIG.RoleCacheTTL then S.roundRolesCache[k] = nil end end
	end

	function F.setCachedPlayerRole(plrName, role, dead)
		if type(plrName) ~= "string" or plrName == "" then return end
		local prev = S.roundRolesCache[plrName]
		local nextRole = (type(role) == "string" and role ~= "") and role or (prev and prev.Role or "")
		local nextDead = (dead ~= nil) and (dead == true) or (prev ~= nil and prev.Dead == true)
		if nextRole == "" and not nextDead then S.roundRolesCache[plrName] = nil; return end
		S.roundRolesCache[plrName] = { Role = nextRole, Dead = nextDead, updatedAt = os.clock() }
	end

	function F.isLobbyOrWaitingGui()
		local now = os.clock()
		if now - S.lobbyCheckTime < 0.5 then return S.lobbyCheckCache end
		S.lobbyCheckTime = now
		local mainGui = PlayerGui:FindFirstChild("MainGUI")
		local lobby = mainGui and mainGui:FindFirstChild("Lobby")
		local res = lobby and lobby:IsA("GuiObject") and lobby.Visible or false
		S.lobbyCheckCache = res
		return res
	end

	function F.getMyRoleAndDead()
		F.pruneExpiredRoles(os.clock())
		local alive = F.isAliveCharacter(player.Character)
		if F.isLobbyOrWaitingGui() then return "", true end
		local attrRole = player:GetAttribute("Role")
		local attrDead = player:GetAttribute("Dead")
		local entry = S.roundRolesCache[player.Name]
		local role = (type(attrRole) == "string" and attrRole ~= "") and attrRole or ((entry and not entry.Dead and entry.Role) or "")
		if role ~= "Murderer" and role ~= "Sheriff" and role ~= "Innocent" then role = "" end
		return role, (not alive) or (attrDead == true) or (entry and entry.Dead == true) or false
	end

	function F.canFarmThisRound()
		local role, dead = F.getMyRoleAndDead()
		local cc = F.getCoinContainer(true)
		local inMap = cc and workspace:FindFirstChild("Map") and cc:IsDescendantOf(workspace.Map)
		local going = cc ~= nil and (inMap or S.roundActive or S.hasReceivedRoleData)
		if CONFIG.StrictRoundCheck and F.isLobbyOrWaitingGui() then going = false end
		local ok = (not dead) and role ~= "" and (not CONFIG.StrictRoundCheck or going)
		local reason = F.isLobbyOrWaitingGui() and "Status: Waiting for round — idle" or dead and "Status: You are DEAD — waiting" or role == "" and "Status: No role assigned — waiting" or (not cc and "Status: Waiting CoinContainer..." or ("Status: Farming (%s)..."):format(role))
		return ok, reason, table.concat({ role, dead and "1" or "0", going and "1" or "0", cc and "1" or "0", ok and "1" or "0" }, "|")
	end

	function F.refreshMurdererPositions()
		table.clear(S.liveMurdererPositions)
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr ~= player then
				local ce = S.roundRolesCache[plr.Name]
				local isM = (ce and ce.Role == "Murderer" and not ce.Dead) or (plr:GetAttribute("Role") == "Murderer" and plr:GetAttribute("Dead") ~= true)
				local c = plr.Character
				local hrp = c and c:FindFirstChild("HumanoidRootPart")
				if isM and hrp and F.isAliveCharacter(c) then table.insert(S.liveMurdererPositions, hrp.Position) end
			end
		end
	end

	function F.syncLiveStateNow(force)
		if S.isClosed then return end
		F.updateCurrencyLabels()
		local ok, reason, sig = F.canFarmThisRound()
		if sig ~= S.lastLiveStateSignature or force then
			S.lastLiveStateSignature = sig; S.roundEpoch += 1; F.refreshMurdererPositions()
			if S.autoFarmEnabled then
				if not ok or force then F.invalidateFarmSession(reason) else setStatusText(reason) end
			else
				setStatusText(reason)
			end
		end
	end
end)()

-- === 3. Полёт, NoClip, ESP, Tracer ===
(function()
	function F.cleanupFlightState(char)
		if S.charDescAddedConn then S.charDescAddedConn:Disconnect(); S.charDescAddedConn = nil end
		if S.noclipConn then S.noclipConn:Disconnect(); S.noclipConn = nil end
		for p, prev in pairs(S.noclipSnapshot) do if typeof(p) == "Instance" and p.Parent then pcall(function() p.CanCollide = prev end) end end
		table.clear(S.noclipSnapshot); table.clear(S.noclipParts); S.noclipActive = false
		if S.alignVelocity then pcall(function() S.alignVelocity:Destroy() end); S.alignVelocity = nil end
		if S.alignOrientation then pcall(function() S.alignOrientation:Destroy() end); S.alignOrientation = nil end
		if S.alignAttachment then pcall(function() S.alignAttachment:Destroy() end); S.alignAttachment = nil end
		if S.animPlayedConn then S.animPlayedConn:Disconnect(); S.animPlayedConn = nil end
		local c = char or player.Character
		local hum = c and c:FindFirstChildOfClass("Humanoid")
		if hum and S.savedPlatformStand ~= nil then pcall(function() hum.PlatformStand = S.savedPlatformStand end); S.savedPlatformStand = nil end
		if c then local anim = c:FindFirstChild("Animate"); if anim and anim:IsA("LocalScript") and S.savedAnimateEnabled ~= nil then pcall(function() anim.Enabled = S.savedAnimateEnabled end) end end
		S.savedAnimateEnabled = nil; S.animDisabled = false
		if S.cachedControls and S.manualControlsLocked then pcall(function() S.cachedControls:Enable() end); S.manualControlsLocked = false end
	end

	function F.beginFlight(char, hum, hrp)
		if not S.noclipActive then
			for _, d in ipairs(char:GetDescendants()) do if d:IsA("BasePart") and S.noclipSnapshot[d] == nil then S.noclipSnapshot[d] = d.CanCollide; table.insert(S.noclipParts, d); d.CanCollide = false end end
			S.charDescAddedConn = char.DescendantAdded:Connect(function(d) if S.noclipActive and d:IsA("BasePart") and S.noclipSnapshot[d] == nil then S.noclipSnapshot[d] = d.CanCollide; table.insert(S.noclipParts, d); d.CanCollide = false end end)
			S.noclipConn = RunService.Stepped:Connect(function() for i = #S.noclipParts, 1, -1 do local p = S.noclipParts[i]; if p and p.Parent then p.CanCollide = false else table.remove(S.noclipParts, i) end end end)
			S.noclipActive = true
		end
		if not S.manualControlsLocked then
			if not S.cachedControls then
				local pm = player:FindFirstChild("PlayerScripts") and player.PlayerScripts:FindFirstChild("PlayerModule")
				local ok, mod = pcall(require, pm); local okC, ctrl = ok and mod and pcall(mod.GetControls, mod)
				if okC and ctrl then S.cachedControls = ctrl end
			end
			if S.cachedControls then pcall(function() S.cachedControls:Disable() end); S.manualControlsLocked = true end
		end
		if S.savedPlatformStand == nil then S.savedPlatformStand = hum.PlatformStand end
		hum.PlatformStand = true
		if not S.alignAttachment then local a = Instance.new("Attachment"); a.Parent = hrp; S.alignAttachment = a end
		if not S.alignOrientation then local ao = Instance.new("AlignOrientation"); ao.Mode = Enum.OrientationAlignmentMode.OneAttachment; ao.Attachment0 = S.alignAttachment; ao.RigidityEnabled = true; ao.MaxTorque = math.huge; ao.Responsiveness = 200; ao.CFrame = hrp.CFrame; ao.Parent = hrp; S.alignOrientation = ao end
		if not S.alignVelocity then local lv = Instance.new("LinearVelocity"); lv.Attachment0 = S.alignAttachment; lv.RelativeTo = Enum.ActuatorRelativeTo.World; lv.MaxForce = math.huge; lv.VectorVelocity = Vector3.zero; lv.Parent = hrp; S.alignVelocity = lv end
		if not S.animDisabled then
			local anim = char:FindFirstChild("Animate")
			if anim and anim:IsA("LocalScript") then S.savedAnimateEnabled = anim.Enabled; anim.Enabled = false end
			local animator = hum:FindFirstChildOfClass("Animator")
			if animator then
				for _, t in ipairs(animator:GetPlayingAnimationTracks()) do pcall(function() t:Stop(0.02) end) end
				S.animPlayedConn = animator.AnimationPlayed:Connect(function(t) if S.animDisabled and not S.isClosed then pcall(function() t:Stop(0) end) end end)
			end
			S.animDisabled = true
		end
	end

	function F.stepFlight(hrp, hum, lookPos, vel)
		F.beginFlight(hrp.Parent, hum, hrp)
		if S.alignVelocity then S.alignVelocity.VectorVelocity = vel end
		if S.alignOrientation then local flat = Vector3.new(lookPos.X, hrp.Position.Y, lookPos.Z); if (flat - hrp.Position).Magnitude > 0.05 then S.alignOrientation.CFrame = CFrame.lookAt(hrp.Position, flat) end end
		hrp.AssemblyAngularVelocity = Vector3.zero
	end

	function F.resolveCoin(entry)
		if not entry or not entry.Parent then return nil, nil end
		local vis = entry.Name == "Coin_Server" and entry:FindFirstChild("CoinVisual") or (entry.Name == "CoinVisual" and entry or nil)
		if not vis then return nil, nil end
		local pos = vis:IsA("BasePart") and vis.Position or (vis:IsA("Model") and vis:GetPivot().Position or nil)
		return pos and vis or nil, pos
	end

	function F.clearEsp()
		for k, hl in pairs(S.espHighlights) do if hl and hl.Parent then pcall(function() hl:Destroy() end) end; S.espHighlights[k] = nil end
	end

	function F.refreshEsp()
		if S.isClosed or not S.espSnowTokenEnabled then F.clearEsp(); return end
		local desired, cc = {}, F.getCoinContainer(true)
		if cc then for _, d in ipairs(cc:GetDescendants()) do if d.Name == "CoinVisual" and (d:IsA("BasePart") or d:IsA("Model")) then desired[d] = true end end end
		for k, hl in pairs(S.espHighlights) do if not desired[k] or not k.Parent then pcall(function() hl:Destroy() end); S.espHighlights[k] = nil end end
		for k in pairs(desired) do if not S.espHighlights[k] then local hl = Instance.new("Highlight"); hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop; hl.FillColor = CONFIG.EspColor; hl.OutlineColor = CONFIG.EspColor; hl.FillTransparency = 0.45; hl.Adornee = k; hl.Parent = UI.ScreenGui; S.espHighlights[k] = hl end end
	end

	function F.clearTracer()
		for k, o in pairs(S.tracer) do if typeof(o) == "Instance" and o.Parent then pcall(function() o:Destroy() end) end; S.tracer[k] = nil end
	end

	function F.refreshTracer()
		if S.isClosed or not S.espTracerEnabled then F.clearTracer(); return end
		local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if not hrp or not F.isAliveCharacter(player.Character) then F.clearTracer(); return end
		local pos = S.activeTargetPos
		if not pos then
			local cc, best = F.getCoinContainer(false), math.huge
			if cc then for _, c in ipairs(cc:GetChildren()) do local v, p = F.resolveCoin(c); if v and p then local d = (p - hrp.Position).Magnitude; if d < best then best = d; pos = p end end end end
		end
		if not pos then F.clearTracer(); return end
		if not S.tracer.a0 or not S.tracer.a0.Parent then S.tracer.a0 = Instance.new("Attachment") end; S.tracer.a0.Parent = hrp
		if not S.tracer.a1 or not S.tracer.a1.Parent then S.tracer.a1 = Instance.new("Attachment"); S.tracer.a1.Parent = workspace.Terrain end; S.tracer.a1.WorldPosition = pos
		if not S.tracer.beam or not S.tracer.beam.Parent then local b = Instance.new("Beam"); b.Attachment0 = S.tracer.a0; b.Attachment1 = S.tracer.a1; b.Color = ColorSequence.new(Color3.fromRGB(45, 195, 255)); b.Width0 = 0.16; b.Width1 = 0.16; b.FaceCamera = true; b.Parent = workspace.Terrain; S.tracer.beam = b end
		if not S.tracer.bb or not S.tracer.bb.Parent then local bb = Instance.new("BillboardGui"); bb.Size = UDim2.new(0, 120, 0, 26); bb.StudsOffset = Vector3.new(0, 2.4, 0); bb.AlwaysOnTop = true; bb.Parent = S.tracer.a1; local lbl = Instance.new("TextLabel"); lbl.Size = UDim2.fromScale(1, 1); lbl.BackgroundColor3 = Color3.fromRGB(24, 44, 66); lbl.BackgroundTransparency = 0.25; lbl.Font = Enum.Font.GothamBold; lbl.TextColor3 = Color3.fromRGB(255, 255, 255); lbl.TextScaled = true; lbl.Parent = bb; S.tracer.bb = bb; S.tracer.lbl = lbl end
		if S.tracer.lbl then S.tracer.lbl.Text = ("%.1f studs"):format((pos - hrp.Position).Magnitude) end
	end
end)()

-- === 4. AutoFarm (Fast / Teleport / Underground) + Shoot Murderer ===
(function()
	local function closestMurdererDist(pos)
		local best = math.huge
		for _, m in ipairs(S.liveMurdererPositions) do local d = (m - pos).Magnitude; if d < best then best = d end end
		return best
	end

	local function findCoin(origin, radius)
		local cc = F.getCoinContainer(true)
		if not cc then return nil, nil end
		local bestCoin, bestPos, bestScore, now = nil, nil, math.huge, os.clock()
		for _, c in ipairs(cc:GetChildren()) do
			if (c.Name == "Coin_Server" or c.Name == "CoinVisual") and (not S.collectedCoins[c] or now >= S.collectedCoins[c]) then
				local v, p = F.resolveCoin(c)
				if v and p and (not S.collectedCoins[v] or now >= S.collectedCoins[v]) and not (v:IsA("BasePart") and v.Transparency >= 0.98) then
					local d = (p - origin).Magnitude
					if not radius or d <= radius then
						local sc = d + (S.avoidMurdererEnabled and closestMurdererDist(p) < CONFIG.MurdererEscapeRadius and 10000 or 0)
						if sc < bestScore then bestScore = sc; bestCoin = c; bestPos = p end
					end
				end
			end
		end
		return bestCoin, bestPos
	end

	function F.searchFountainAnchor()
		if S.anchorSearching or S.anchorSearchDone then return end
		S.anchorSearching = true
		task.spawn(function()
			local cands, n = {}, 0
			for _, inst in ipairs(workspace:GetDescendants()) do
				if S.isClosed then break end; n += 1; if n % 3000 == 0 then task.wait() end
				if inst:IsA("BasePart") and inst.Material == Enum.Material.Ice and inst.Transparency < 1 and (inst.BrickColor.Name == "Baby blue" or inst.Color.B > inst.Color.R + 0.12) then table.insert(cands, inst) end
			end
			local map = workspace:FindFirstChild("Map")
			local ok, bb = map and map:IsA("Model") and pcall(function() return map:GetBoundingBox() end)
			local center = (ok and bb) and bb.Position or nil
			local best, bd = nil, math.huge
			for _, p in ipairs(cands) do local d = center and (p.Position - center).Magnitude or 0; if d < bd then bd = d; best = p end end
			if best then local cf, sz = best.CFrame, best.Size; local hy = math.abs(cf.RightVector.Y)*sz.X/2 + math.abs(cf.UpVector.Y)*sz.Y/2 + math.abs(cf.LookVector.Y)*sz.Z/2; S.autoAnchorCFrame = CFrame.new(best.Position.X, best.Position.Y + hy + 3.2, best.Position.Z) end
			S.anchorSearchDone = true; S.anchorSearching = false
		end)
	end

	function F.stopAutoFarm(msg)
		S.autoFarmEnabled = false; S.activeTargetCoin = nil; S.activeTargetPos = nil; S.farmRunId += 1; S.farmSessionId += 1
		F.cleanupFlightState(player.Character)
		if S.teleportReturnCFrame then local rh = player.Character and player.Character:FindFirstChild("HumanoidRootPart"); if rh then pcall(function() rh.CFrame = S.teleportReturnCFrame; rh.AssemblyLinearVelocity = Vector3.zero end) end; S.teleportReturnCFrame = nil end
		setSwitchVisual(UI.AutoFarmSwitch, UI.AutoFarmKnob, false); setStatusText(msg or "Status: Stopped")
	end

	function F.startAutoFarm()
		if S.autoFarmEnabled or S.isClosed then return end
		S.autoFarmEnabled = true; S.farmRunId += 1; S.farmSessionId += 1; local myRun = S.farmRunId
		setSwitchVisual(UI.AutoFarmSwitch, UI.AutoFarmKnob, true); F.syncLiveStateNow(false)
		task.spawn(function()
			local anchorPos, lastEp = nil, S.roundEpoch
			while S.autoFarmEnabled and myRun == S.farmRunId and not S.isClosed do
				if S.roundEpoch ~= lastEp then anchorPos = nil; lastEp = S.roundEpoch end
				local ok, reason = F.canFarmThisRound()
				if not ok or not F.getCoinContainer(true) or F.isBagFull() then
					if F.isBagFull() then F.stopAutoFarm("Status: Bag FULL — AutoFarm OFF"); break end
					F.cleanupFlightState(player.Character); setStatusText(ok and "Status: Waiting CoinContainer..." or reason); task.wait(0.15); continue
				end
				local char = player.Character; local hum = char and char:FindFirstChildOfClass("Humanoid"); local hrp = char and char:FindFirstChild("HumanoidRootPart")
				if not hum or not hrp then task.wait(0.1); continue end
				if S.farmMethod == "Teleport" then
					local anc = S.manualAnchorCFrame or S.autoAnchorCFrame
					if not anc then F.searchFountainAnchor(); setStatusText("Status: Searching fountain..."); task.wait(0.3); continue end
					if (hrp.Position - anc.Position).Magnitude > 3 then if not S.teleportReturnCFrame and (hrp.Position - anc.Position).Magnitude > 40 then S.teleportReturnCFrame = hrp.CFrame end; pcall(function() hrp.CFrame = anc end) end
					while S.autoFarmEnabled and myRun == S.farmRunId and (os.clock() - S.lastTeleportTick) < S.teleportCooldown do F.stepFlight(hrp, hum, hrp.Position + hrp.CFrame.LookVector, Vector3.zero); RunService.Heartbeat:Wait() end
					local coin, pos = findCoin(S.teleportLastCoinPos or anc.Position, nil)
					if coin and pos then
						S.activeTargetCoin, S.activeTargetPos = coin, pos
						pcall(function() hrp.CFrame = CFrame.new(pos) end)
						local t = 0; while t < CONFIG.TeleportHoldTime and S.autoFarmEnabled do F.stepFlight(hrp, hum, pos, Vector3.zero); t += RunService.Heartbeat:Wait() end
						pcall(function() hrp.CFrame = anc end); S.lastTeleportTick = os.clock(); S.teleportLastCoinPos = pos; S.collectedCoins[coin] = os.clock() + CONFIG.CoinBlacklistTTL
					end
					continue
				end
				if S.avoidMurdererEnabled and closestMurdererDist(hrp.Position) < CONFIG.MurdererEscapeRadius then
					local m = S.liveMurdererPositions[1] or hrp.Position
					local dir = (hrp.Position - m).Magnitude > 0.05 and (hrp.Position - m).Unit or Vector3.new(1, 0, 0)
					F.stepFlight(hrp, hum, hrp.Position + dir * 10, dir * CONFIG.EscapeSpeed); RunService.Heartbeat:Wait(); continue
				end
				local coin, pos = anchorPos and findCoin(anchorPos, CONFIG.ClusterRadius) or nil, nil
				if not coin then anchorPos = nil; coin, pos = findCoin(hrp.Position, nil) end
				if not coin or not pos then S.activeTargetCoin, S.activeTargetPos = nil, nil; F.cleanupFlightState(char); setStatusText("Status: Waiting safe CoinVisual..."); task.wait(0.15); continue end
				S.activeTargetCoin, S.activeTargetPos = coin, pos; setStatusText(reason)
				local el = 0
				while S.autoFarmEnabled and myRun == S.farmRunId and el < CONFIG.CoinTimeout do
					local v, p = F.resolveCoin(coin); if not v or not p then break end
					local target = p
					if S.farmMethod == "Underground" then
						local rp = RaycastParams.new(); rp.FilterType = Enum.RaycastFilterType.Exclude; rp.FilterDescendantsInstances = { char }
						local hit = workspace:Raycast(p + Vector3.new(0, 3, 0), Vector3.new(0, -80, 0), rp)
						if hit then target = Vector3.new(p.X, math.min(p.Y, hit.Position.Y - CONFIG.UndergroundMargin) - 2.6, p.Z) end
					end
					local diff = target - hrp.Position
					if diff.Magnitude <= CONFIG.ArrivalRadius then S.collectedCoins[coin] = os.clock() + CONFIG.CoinBlacklistTTL; anchorPos = p; break end
					F.stepFlight(hrp, hum, target, diff.Unit * S.farmSpeed)
					el += RunService.Heartbeat:Wait()
				end
			end
			F.cleanupFlightState(player.Character)
		end)
	end

	function F.shootStep()
		if S.shootingBusy or (os.clock() - S.lastShotT) < 0.75 then return end
		local c = LocalPlayer.Character; local h = c and c:FindFirstChildOfClass("Humanoid"); local root = c and c:FindFirstChild("HumanoidRootPart")
		if not c or not h or h.Health <= 0 or not root then return end
		local gun = c:FindFirstChild("Gun") or (LocalPlayer:FindFirstChild("Backpack") and LocalPlayer.Backpack:FindFirstChild("Gun"))
		if not gun or not gun:IsA("Tool") then return end
		if gun.Parent ~= c then h:EquipTool(gun); task.wait(0.15) end
		local rem = gun:FindFirstChild("Shoot", true)
		if not rem or not rem:IsA("RemoteEvent") then return end
		local mc = nil
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= LocalPlayer and F.isAliveCharacter(p.Character) then
				local ce = S.roundRolesCache[p.Name]
				if (ce and ce.Role == "Murderer" and not ce.Dead) or p.Character:FindFirstChild("Knife") or (p:FindFirstChild("Backpack") and p.Backpack:FindFirstChild("Knife")) then mc = p.Character; break end
			end
		end
		local part = mc and (mc:FindFirstChild("LowerTorso") or mc:FindFirstChild("Torso") or mc:FindFirstChild("HumanoidRootPart"))
		if not part then return end
		S.shootingBusy = true; S.lastShotT = os.clock()
		local ms = 80; pcall(function() ms = Stats.Network.ServerStatsItem["Data Ping"]:GetValue() end)
		local tgt = part.Position + part.AssemblyLinearVelocity * math.clamp(ms / 1000 + 0.03, 0.02, 0.6)
		pcall(function() rem:FireServer(CFrame.lookAt(part.Position, tgt), CFrame.new(tgt)) end)
		S.shootingBusy = false
	end
end)()

-- === 5. События, Drag, Shutdown ===
(function()
	local function selectTab(name)
		UI.FarmTab.Visible = (name == "Farm"); UI.EspTab.Visible = (name == "ESP")
		UI.FarmTabBtn.BackgroundColor3 = (name == "Farm") and Color3.fromRGB(64, 112, 152) or CONFIG.SwitchOff
		UI.EspTabBtn.BackgroundColor3 = (name == "ESP") and Color3.fromRGB(64, 112, 152) or CONFIG.SwitchOff
		playUiSound(UI.ClickSound)
	end

	UI.FarmTabBtn.Activated:Connect(function() selectTab("Farm") end)
	UI.EspTabBtn.Activated:Connect(function() selectTab("ESP") end)
	UI.AutoFarmSwitch.Activated:Connect(function() playUiSound(UI.ClickSound); if S.autoFarmEnabled then F.stopAutoFarm("Status: Stopped") else F.startAutoFarm() end end)
	UI.AvoidMurdererSwitch.Activated:Connect(function() playUiSound(UI.ClickSound); S.avoidMurdererEnabled = not S.avoidMurdererEnabled; setSwitchVisual(UI.AvoidMurdererSwitch, UI.AvoidMurdererKnob, S.avoidMurdererEnabled) end)
	UI.ShootSwitch.Activated:Connect(function() playUiSound(UI.ClickSound); S.shootEnabled = not S.shootEnabled; setSwitchVisual(UI.ShootSwitch, UI.ShootKnob, S.shootEnabled) end)
	UI.EspSnowTokenSwitch.Activated:Connect(function() playUiSound(UI.ClickSound); S.espSnowTokenEnabled = not S.espSnowTokenEnabled; setSwitchVisual(UI.EspSnowTokenSwitch, UI.EspSnowTokenKnob, S.espSnowTokenEnabled); F.refreshEsp() end)
	UI.CoinTracerSwitch.Activated:Connect(function() playUiSound(UI.ClickSound); S.espTracerEnabled = not S.espTracerEnabled; setSwitchVisual(UI.CoinTracerSwitch, UI.CoinTracerKnob, S.espTracerEnabled); F.refreshTracer() end)
	UI.MethodHeader.Activated:Connect(function() playUiSound(UI.ClickSound); UI.MethodBody.Visible = not UI.MethodBody.Visible; UI.MethodHeader.Text = ("Farm method: %s  [%s]"):format(S.farmMethod, UI.MethodBody.Visible and "-" or "+") end)
	for n, b in pairs(UI.MethodButtons) do
		b.Activated:Connect(function()
			playUiSound(UI.ClickSound); local was = S.autoFarmEnabled; if was then F.stopAutoFarm("Status: Switching...") end
			S.farmMethod = n
			for k, btn in pairs(UI.MethodButtons) do btn.BackgroundColor3 = (k == n) and CONFIG.MethodActive or CONFIG.MethodInactive end
			if n == "Teleport" then S.anchorSearchDone = false; F.searchFountainAnchor() end
			if was then F.startAutoFarm() end
		end)
	end
	UI.SetAnchorBtn.Activated:Connect(function()
		playUiSound(UI.ClickSound)
		local h = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if h and F.isAliveCharacter(player.Character) then
			local rp = RaycastParams.new(); rp.FilterType = Enum.RaycastFilterType.Exclude; rp.FilterDescendantsInstances = { player.Character }
			local hit = workspace:Raycast(h.Position, Vector3.new(0, -20, 0), rp)
			local fy = hit and hit.Position.Y or (h.Position.Y - 3)
			S.manualAnchorCFrame = CFrame.new(h.Position.X, fy + 3.2, h.Position.Z); UI.SetAnchorBtn.Text = "Anchor set (manual)"
		end
	end)
	UI.MinimizeBtn.Activated:Connect(function() playUiSound(UI.ClickSound); S.dragging = false; UI.MiniPill.Position = UDim2.fromScale(0.5, 0.15); UI.Window.Visible = false; UI.MiniPill.Visible = true end)
	UI.MiniPill.Activated:Connect(function() if S.pillDragged then S.pillDragged = false; return end; UI.MiniPill.Visible = false; UI.Window.Visible = true; playUiSound(UI.ClickSound) end)

	local function updSpeed(x)
		UI.FarmPanel.ScrollingEnabled = false
		local a = math.clamp((x - UI.SliderTrack.AbsolutePosition.X) / math.max(1, UI.SliderTrack.AbsoluteSize.X), 0, 1)
		S.farmSpeed = math.floor(CONFIG.FarmSpeedMin + a * (CONFIG.FarmSpeedMax - CONFIG.FarmSpeedMin) + 0.5)
		UI.SliderFill.Size = UDim2.new(a, 0, 1, 0); UI.SpeedHeader.Text = ("Farm Speed: %d studs/s"):format(S.farmSpeed)
	end
	local function updTp(x)
		UI.FarmPanel.ScrollingEnabled = false
		local a = math.clamp((x - UI.TeleportSliderTrack.AbsolutePosition.X) / math.max(1, UI.TeleportSliderTrack.AbsoluteSize.X), 0, 1)
		S.teleportCooldown = math.clamp(math.floor((CONFIG.TeleportCooldownMin + a * (CONFIG.TeleportCooldownMax - CONFIG.TeleportCooldownMin)) / 0.5 + 0.5) * 0.5, CONFIG.TeleportCooldownMin, CONFIG.TeleportCooldownMax)
		UI.TeleportSliderFill.Size = UDim2.new((S.teleportCooldown - CONFIG.TeleportCooldownMin) / (CONFIG.TeleportCooldownMax - CONFIG.TeleportCooldownMin), 0, 1, 0)
		UI.TeleportSpeedHeader.Text = ("Teleport Cooldown: %.1f s"):format(S.teleportCooldown)
	end
	UI.SliderTrack.InputBegan:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then S.slidingSpeed = true; updSpeed(i.Position.X) end end)
	UI.TeleportSliderTrack.InputBegan:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then S.slidingTeleportSpeed = true; updTp(i.Position.X) end end)

	local blocks = { UI.SliderTrack, UI.TeleportSliderTrack, UI.ShootSwitch, UI.AutoFarmSwitch, UI.AvoidMurdererSwitch, UI.EspSnowTokenSwitch, UI.CoinTracerSwitch, UI.FarmTabBtn, UI.EspTabBtn, UI.FarmPanel, UI.EspPanel, UI.CloseBtn, UI.MinimizeBtn }
	local function isBlocked(inst) for _, b in ipairs(blocks) do if inst == b or inst:IsDescendantOf(b) then return true end end; return false end
	local function attachDrag(obj, target)
		obj.InputBegan:Connect(function(i)
			if S.dragging or S.isClosed then return end
			if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
				if target == UI.Window and isBlocked(obj) then return end
				S.dragging = true; S.dragTarget = target; S.dragStart = i.Position; S.startPos = target.Position
				if target == UI.MiniPill then S.pillDragged = false end
			end
		end)
	end
	attachDrag(UI.Window, UI.Window)
	for _, d in ipairs(UI.Window:GetDescendants()) do if d:IsA("GuiObject") and not isBlocked(d) then attachDrag(d, UI.Window) end end
	attachDrag(UI.MiniPill, UI.MiniPill)

	table.insert(S.conns, UserInputService.InputChanged:Connect(function(i)
		if S.isClosed or (i.UserInputType ~= Enum.UserInputType.MouseMovement and i.UserInputType ~= Enum.UserInputType.Touch) then return end
		if S.slidingSpeed then updSpeed(i.Position.X); return end
		if S.slidingTeleportSpeed then updTp(i.Position.X); return end
		if S.dragging and S.dragTarget then local d = i.Position - S.dragStart; if S.dragTarget == UI.MiniPill and d.Magnitude > 8 then S.pillDragged = true end; S.dragTarget.Position = UDim2.new(S.startPos.X.Scale, S.startPos.X.Offset + d.X, S.startPos.Y.Scale, S.startPos.Y.Offset + d.Y) end
	end))
	table.insert(S.conns, UserInputService.InputEnded:Connect(function(i)
		UI.FarmPanel.ScrollingEnabled = true
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then S.dragging = false; S.dragTarget = nil; S.slidingSpeed = false; S.slidingTeleportSpeed = false end
	end))

	if CoinCollectedRemote and CoinCollectedRemote:IsA("RemoteEvent") then
		table.insert(S.conns, CoinCollectedRemote.OnClientEvent:Connect(function(bagId, cur, maxC)
			local prev = S.currentBagCoins; local n = tonumber(cur) or prev; F.setBagCount(n, maxC)
			if (n - prev) > 0 then F.showCoinToast(n - prev) end
			if bagId and type(cur) == "number" and type(maxC) == "number" and maxC > 0 and cur >= maxC then UI.BagCaption.Text = "FULL!"; if S.autoFarmEnabled then F.stopAutoFarm("Status: Bag FULL — AutoFarm OFF") end end
		end))
	end
	if CoinsStartedRemote and CoinsStartedRemote:IsA("RemoteEvent") then
		table.insert(S.conns, CoinsStartedRemote.OnClientEvent:Connect(function(bags)
			S.roundEpoch += 1; S.roundActive = true; S.hasReceivedRoleData = true; S.fullBagActionActive = false; table.clear(S.collectedCoins)
			if type(bags) == "table" then for _, info in pairs(bags) do if type(info) == "table" and type(info.Max) == "number" and info.Max > 0 then S.bagMax = info.Max; break end end end
			F.setBagCount(0, S.bagMax); F.syncLiveStateNow(false)
		end))
	end
	table.insert(S.conns, workspace.DescendantAdded:Connect(function(d) if not S.isClosed and d.Name == "CoinContainer" then F.bindCoinContainer(d); F.syncLiveStateNow(false); if S.espSnowTokenEnabled then F.refreshEsp() end end end))
	table.insert(S.conns, player.CharacterAdded:Connect(function(c) F.cleanupFlightState(c); S.teleportReturnCFrame = nil; if S.autoFarmEnabled then F.invalidateFarmSession("Status: Respawned — checking round") end; F.syncLiveStateNow(false) end))

	local lastM, lastL, lastE, lastP = 0, 0, 0, 0
	table.insert(S.conns, RunService.Heartbeat:Connect(function()
		if S.isClosed then return end
		local now = os.clock()
		if now - lastM >= CONFIG.MurdererScanInterval then lastM = now; F.refreshMurdererPositions() end
		if now - lastL >= CONFIG.LiveStateCheckInterval then lastL = now; F.syncLiveStateNow(false) end
		if S.espSnowTokenEnabled and now - lastE >= 0.25 then lastE = now; F.refreshEsp() end
		if S.espTracerEnabled then F.refreshTracer() end
		if S.shootEnabled and F.isBagFull() then F.shootStep() end
		if now - lastP >= 0.5 then lastP = now; F.pruneExpiredRoles(now); for k, exp in pairs(S.collectedCoins) do if typeof(k) ~= "Instance" or not k.Parent or now >= exp then S.collectedCoins[k] = nil end end end
	end))

	local function shutdown()
		if S.isClosed then return end; S.isClosed = true; S.autoFarmEnabled = false; S.shootEnabled = false; S.espSnowTokenEnabled = false; S.espTracerEnabled = false
		F.clearEsp(); F.clearTracer(); F.cleanupFlightState(player.Character)
		if S.containerRemovingConn then S.containerRemovingConn:Disconnect() end
		for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
		if UI.ClickSound then pcall(function() UI.ClickSound:Destroy() end) end
	end
	UI.CloseBtn.Activated:Connect(function() playUiSound(UI.ClickSound); task.delay(0.08, function() shutdown(); if UI.ScreenGui then UI.ScreenGui:Destroy() end end) end)
	UI.ScreenGui.Destroying:Connect(shutdown)

	F.updateCurrencyIcons(); F.syncLiveStateNow(false); selectTab("Farm"); playUiSound(UI.ClickSound)
end)()
