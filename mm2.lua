-- Окно Christmas2026 (стиль из примера) + счётчик Snow Token + счётчик сумки + AutoFarm MM2 + Snow Token ESP + Tracer ESP
-- Executor: Delta (Android), без Luau type-аннотаций и :: casts для совместимости с loadstring

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")
local Stats = game:GetService("Stats")

local player = Players.LocalPlayer
local LocalPlayer = player
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

local OLD = PlayerGui:FindFirstChild("Christmas2026_TokenHUD")
if OLD then
	OLD:Destroy()
end

-- === Безопасная загрузка модулей и ремоутов ===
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
		if type(cName) == "string" and cName ~= "" then
			CurrencyName = cName
		end
	end)
end

local ChristmasGui = PlayerGui:FindFirstChild("CrossPlatform")
	and PlayerGui.CrossPlatform:FindFirstChild("Christmas2026")

-- === Конфиг и единое состояние (чтобы не упереться в лимит 200 локалов) ===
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
	SoundOpen = "rbxassetid://6895079853",
	SoundClose = "rbxassetid://6895079853",
	SoundFarmTab = "rbxassetid://6895079853",
}

local BAR_COLOR = Color3.fromRGB(95, 140, 170)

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
}

local OriginalTokensFrame = nil
if ChristmasGui then
	local MainEventFrame = ChristmasGui:FindFirstChild("MainEvent")
	local Main = MainEventFrame and MainEventFrame:FindFirstChild("Main")
	if Main then
		local BattlePass = Main:FindFirstChild("BattlePass")
		if BattlePass and BattlePass:FindFirstChild("Title") then
			OriginalTokensFrame = BattlePass.Title:FindFirstChild("Tokens")
		end
		if not OriginalTokensFrame then
			local ShopBundles = Main:FindFirstChild("ShopBundles")
			if ShopBundles and ShopBundles:FindFirstChild("Title") then
				OriginalTokensFrame = ShopBundles.Title:FindFirstChild("Tokens")
			end
		end
	end
end

-- === ScreenGui ===
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "Christmas2026_TokenHUD"
ScreenGui.AutoLocalize = false
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.IgnoreGuiInset = true
ScreenGui.Parent = PlayerGui

-- === Звуки интерфейса ===
local function createUiSound(name, soundId, volume)
	local s = Instance.new("Sound")
	s.Name = name
	s.SoundId = soundId
	s.Volume = volume
	s.RollOffMode = Enum.RollOffMode.Linear
	s.Parent = SoundService
	return s
end

local ClickSound = createUiSound("UI_Click", CONFIG.SoundClick, 0.35)

local function playUiSound(sound)
	if not sound or S.isClosed then return end
	pcall(function()
		if not sound.Parent then sound.Parent = ScreenGui end
		sound.TimePosition = 0
		sound:Play()
	end)
end

-- === Тосты +1 ===
local ToastHolder = Instance.new("Frame")
ToastHolder.Name = "CoinToastHolder"
ToastHolder.AnchorPoint = Vector2.new(0.5, 0)
ToastHolder.Position = UDim2.new(0.5, 0, 0.08, 0)
ToastHolder.Size = UDim2.new(0, 150, 0, 220)
ToastHolder.BackgroundTransparency = 1
ToastHolder.ZIndex = 20
ToastHolder.Parent = ScreenGui

local ToastLayout = Instance.new("UIListLayout")
ToastLayout.FillDirection = Enum.FillDirection.Vertical
ToastLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
ToastLayout.VerticalAlignment = Enum.VerticalAlignment.Top
ToastLayout.Padding = UDim.new(0, 6)
ToastLayout.Parent = ToastHolder

-- === Окно ===
local SIDEBAR_SCALE = 0.13
local Window = Instance.new("Frame")
Window.Name = "Window"
Window.Size = UDim2.fromScale(0.56, 0.56)
Window.Position = UDim2.new(0.22, 0, 0.14, 0)
Window.BackgroundColor3 = Color3.new(1, 1, 1)
Window.BorderSizePixel = 0
Window.ClipsDescendants = true
Window.Active = true
Window.Parent = ScreenGui

local WinAspect = Instance.new("UIAspectRatioConstraint")
WinAspect.AspectRatio = 1.65
WinAspect.DominantAxis = Enum.DominantAxis.Width
WinAspect.Parent = Window

local WinSizeConstraint = Instance.new("UISizeConstraint")
WinSizeConstraint.MinSize = Vector2.new(540, 340)
WinSizeConstraint.MaxSize = Vector2.new(860, 560)
WinSizeConstraint.Parent = Window

Instance.new("UICorner", Window).CornerRadius = UDim.new(0, 12)

local WinGradient = Instance.new("UIGradient")
WinGradient.Rotation = 90
WinGradient.Color = ColorSequence.new(Color3.fromRGB(210, 238, 255), Color3.fromRGB(95, 165, 205))
WinGradient.Parent = Window

local WinStroke = Instance.new("UIStroke")
WinStroke.Color = Color3.fromRGB(48, 76, 108)
WinStroke.Thickness = 2.5
WinStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
WinStroke.Parent = Window

-- === Левая панель вкладок ===
local TabSidebar = Instance.new("Frame")
TabSidebar.Name = "TabSidebar"
TabSidebar.Position = UDim2.fromScale(0.02, 0.15)
TabSidebar.Size = UDim2.fromScale(SIDEBAR_SCALE, 0.80)
TabSidebar.BackgroundColor3 = BAR_COLOR
TabSidebar.BackgroundTransparency = 0.15
TabSidebar.BorderSizePixel = 0
TabSidebar.ZIndex = 4
TabSidebar.Parent = Window
Instance.new("UICorner", TabSidebar).CornerRadius = UDim.new(0, 12)

local TabSidebarStroke = Instance.new("UIStroke")
TabSidebarStroke.Color = Color3.fromRGB(48, 76, 108)
TabSidebarStroke.Thickness = 1.8
TabSidebarStroke.Parent = TabSidebar

local TabPad = Instance.new("UIPadding")
TabPad.PaddingTop = UDim.new(0, 8)
TabPad.PaddingBottom = UDim.new(0, 8)
TabPad.PaddingLeft = UDim.new(0, 6)
TabPad.PaddingRight = UDim.new(0, 6)
TabPad.Parent = TabSidebar

local TabList = Instance.new("UIListLayout")
TabList.FillDirection = Enum.FillDirection.Vertical
TabList.HorizontalAlignment = Enum.HorizontalAlignment.Center
TabList.VerticalAlignment = Enum.VerticalAlignment.Top
TabList.SortOrder = Enum.SortOrder.LayoutOrder
TabList.Padding = UDim.new(0, 8)
TabList.Parent = TabSidebar

local function makeTabButton(name, text, order)
	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.LayoutOrder = order
	btn.Size = UDim2.new(1, 0, 0, 38)
	btn.BackgroundColor3 = Color3.fromRGB(84, 110, 138)
	btn.Text = text
	btn.AutoLocalize = false
	btn.Font = Enum.Font.GothamBold
	btn.TextColor3 = Color3.fromRGB(255, 255, 255)
	btn.TextScaled = true
	btn.AutoButtonColor = false
	btn.BorderSizePixel = 0
	btn.ZIndex = 5
	btn.Parent = TabSidebar
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 10)
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(36, 56, 78)
	stroke.Thickness = 1.5
	stroke.Parent = btn
	return btn
end

local FarmTabBtn = makeTabButton("TabFarm", "Farm", 1)
local EspTabBtn = makeTabButton("TabESP", "ESP", 2)

local PagePos = UDim2.fromScale(SIDEBAR_SCALE + 0.035, 0)
local PageSize = UDim2.fromScale(1 - (SIDEBAR_SCALE + 0.035), 1)

local FarmTab = Instance.new("Frame")
FarmTab.Name = "FarmTab"
FarmTab.Position = PagePos
FarmTab.Size = PageSize
FarmTab.BackgroundTransparency = 1
FarmTab.BorderSizePixel = 0
FarmTab.ZIndex = 3
FarmTab.Parent = Window

local EspTab = Instance.new("Frame")
EspTab.Name = "EspTab"
EspTab.Position = PagePos
EspTab.Size = PageSize
EspTab.BackgroundTransparency = 1
EspTab.BorderSizePixel = 0
EspTab.Visible = false
EspTab.ZIndex = 3
EspTab.Parent = Window

local TAB_ACTIVE_COLOR = Color3.fromRGB(64, 112, 152)
local TAB_INACTIVE_COLOR = Color3.fromRGB(84, 110, 138)
local TABS = {
	Farm = { Button = FarmTabBtn, Page = FarmTab },
	ESP = { Button = EspTabBtn, Page = EspTab },
}

local function selectTab(name)
	for tabName, tab in pairs(TABS) do
		local on = (tabName == name)
		tab.Page.Visible = on
		tab.Button.BackgroundColor3 = on and TAB_ACTIVE_COLOR or TAB_INACTIVE_COLOR
	end
	playUiSound(ClickSound)
end

FarmTabBtn.Activated:Connect(function() selectTab("Farm") end)
EspTabBtn.Activated:Connect(function() selectTab("ESP") end)

local MinimizeBtn = Instance.new("TextButton")
MinimizeBtn.Name = "Minimize"
MinimizeBtn.Size = UDim2.fromScale(0.065, 0.105)
MinimizeBtn.Position = UDim2.fromScale(0.835, 0.03)
MinimizeBtn.BackgroundColor3 = Color3.fromRGB(95, 140, 170)
MinimizeBtn.Text = "-"
MinimizeBtn.AutoLocalize = false
MinimizeBtn.Font = Enum.Font.GothamBold
MinimizeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
MinimizeBtn.TextScaled = true
MinimizeBtn.BorderSizePixel = 0
MinimizeBtn.ZIndex = 5
MinimizeBtn.Parent = Window
Instance.new("UICorner", MinimizeBtn).CornerRadius = UDim.new(0, 12)

local CloseBtn = Instance.new("TextButton")
CloseBtn.Name = "Close"
CloseBtn.Size = UDim2.fromScale(0.065, 0.105)
CloseBtn.Position = UDim2.fromScale(0.912, 0.03)
CloseBtn.BackgroundColor3 = Color3.fromRGB(200, 50, 55)
CloseBtn.Text = "X"
CloseBtn.AutoLocalize = false
CloseBtn.Font = Enum.Font.GothamBold
CloseBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
CloseBtn.TextScaled = true
CloseBtn.BorderSizePixel = 0
CloseBtn.ZIndex = 5
CloseBtn.Parent = Window
Instance.new("UICorner", CloseBtn).CornerRadius = UDim.new(0, 12)

local TitleLabel = Instance.new("TextLabel")
TitleLabel.Name = "BalanceTitle"
TitleLabel.Size = UDim2.fromScale(0.45, 0.10)
TitleLabel.Position = UDim2.fromScale(0.28, 0.03)
TitleLabel.BackgroundTransparency = 1
TitleLabel.Text = "Рождество Hub"
TitleLabel.AutoLocalize = false
TitleLabel.Font = Enum.Font.GothamBold
TitleLabel.TextScaled = true
TitleLabel.TextXAlignment = Enum.TextXAlignment.Center
TitleLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
TitleLabel.ZIndex = 4
TitleLabel.Parent = Window
Instance.new("UIStroke", TitleLabel).Thickness = 2

-- === Счётчик токенов ===
local BalanceLabel = nil
local TokenIconImage = nil

local function buildFallbackTokensFrame()
	local TokensFrame = Instance.new("Frame")
	TokensFrame.Name = "Tokens"
	TokensFrame.Position = UDim2.fromScale(0.02, 0.15)
	TokensFrame.Size = UDim2.fromScale(0.63, 0.12)
	TokensFrame.BackgroundColor3 = BAR_COLOR
	TokensFrame.BackgroundTransparency = 0.12
	TokensFrame.BorderSizePixel = 0
	TokensFrame.ZIndex = 4
	TokensFrame.Parent = FarmTab
	Instance.new("UICorner", TokensFrame).CornerRadius = UDim.new(1, 0)

	local TStroke = Instance.new("UIStroke")
	TStroke.Color = Color3.fromRGB(48, 76, 108)
	TStroke.Thickness = 1.8
	TStroke.Parent = TokensFrame

	local Container = Instance.new("Frame")
	Container.Name = "Container"
	Container.Size = UDim2.fromScale(0.96, 0.84)
	Container.Position = UDim2.fromScale(0.02, 0.08)
	Container.BackgroundTransparency = 1
	Container.Parent = TokensFrame

	local icon = Instance.new("ImageLabel")
	icon.Name = "Icon"
	icon.Size = UDim2.fromScale(0.12, 0.9)
	icon.Position = UDim2.fromScale(0.01, 0.05)
	icon.BackgroundTransparency = 1
	icon.ScaleType = Enum.ScaleType.Fit
	icon.Parent = Container

	local label = Instance.new("TextLabel")
	label.Name = "TextLabel"
	label.Size = UDim2.fromScale(0.84, 1)
	label.Position = UDim2.fromScale(0.15, 0)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextColor3 = Color3.fromRGB(255, 255, 255)
	label.TextScaled = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Text = "0"
	label.AutoLocalize = false
	label.Parent = Container
	Instance.new("UIStroke", label).Thickness = 2

	TokenIconImage = icon
	BalanceLabel = label
end

if OriginalTokensFrame then
	local okClone, ClonedTokens = pcall(function() return OriginalTokensFrame:Clone() end)
	if okClone and ClonedTokens then
		for _, d in ipairs(ClonedTokens:GetDescendants()) do
			if d:IsA("LuaSourceContainer") then d:Destroy() end
		end
		ClonedTokens.Name = "Tokens"
		ClonedTokens.AnchorPoint = Vector2.new(0, 0)
		ClonedTokens.Position = UDim2.fromScale(0.02, 0.15)
		ClonedTokens.Size = UDim2.fromScale(0.63, 0.12)
		if ClonedTokens:IsA("GuiObject") then ClonedTokens.BackgroundColor3 = BAR_COLOR end
		ClonedTokens.Visible = true
		ClonedTokens.ZIndex = 4
		ClonedTokens.Parent = FarmTab
		BalanceLabel = ClonedTokens:FindFirstChild("TextLabel", true)
		TokenIconImage = ClonedTokens:FindFirstChild("Icon", true)
	end
	if not BalanceLabel then buildFallbackTokensFrame() end
else
	buildFallbackTokensFrame()
end

-- === Счётчик сумки ===
local BagCounterFrame = Instance.new("Frame")
BagCounterFrame.Name = "BagCounter"
BagCounterFrame.Position = UDim2.fromScale(0.02, 0.29)
BagCounterFrame.Size = UDim2.fromScale(0.63, 0.13)
BagCounterFrame.BackgroundColor3 = BAR_COLOR
BagCounterFrame.BackgroundTransparency = 0.12
BagCounterFrame.BorderSizePixel = 0
BagCounterFrame.ZIndex = 4
BagCounterFrame.Parent = FarmTab
Instance.new("UICorner", BagCounterFrame).CornerRadius = UDim.new(0, 12)

local BagCaption = Instance.new("TextLabel")
BagCaption.Name = "BagCaption"
BagCaption.Size = UDim2.fromScale(0.42, 0.85)
BagCaption.Position = UDim2.fromScale(0.03, 0.075)
BagCaption.BackgroundTransparency = 1
BagCaption.Text = "В сумке"
BagCaption.AutoLocalize = false
BagCaption.Font = Enum.Font.GothamBold
BagCaption.TextScaled = true
BagCaption.TextXAlignment = Enum.TextXAlignment.Left
BagCaption.TextColor3 = Color3.fromRGB(255, 255, 255)
BagCaption.ZIndex = 5
BagCaption.Parent = BagCounterFrame
Instance.new("UIStroke", BagCaption).Thickness = 2

local BagAmountGroup = Instance.new("Frame")
BagAmountGroup.Name = "AmountGroup"
BagAmountGroup.Size = UDim2.fromScale(0.51, 0.8)
BagAmountGroup.Position = UDim2.fromScale(0.46, 0.1)
BagAmountGroup.BackgroundTransparency = 1
BagAmountGroup.ZIndex = 5
BagAmountGroup.Parent = BagCounterFrame

local BagLayout = Instance.new("UIListLayout")
BagLayout.FillDirection = Enum.FillDirection.Horizontal
BagLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
BagLayout.VerticalAlignment = Enum.VerticalAlignment.Center
BagLayout.Padding = UDim.new(0, 6)
BagLayout.Parent = BagAmountGroup

local BagCountLabel = Instance.new("TextLabel")
BagCountLabel.Name = "Coins"
BagCountLabel.Size = UDim2.fromScale(0.72, 1)
BagCountLabel.BackgroundTransparency = 1
BagCountLabel.Text = "0"
BagCountLabel.AutoLocalize = false
BagCountLabel.Font = Enum.Font.GothamBold
BagCountLabel.TextScaled = true
BagCountLabel.TextXAlignment = Enum.TextXAlignment.Right
BagCountLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
BagCountLabel.ZIndex = 6
BagCountLabel.Parent = BagAmountGroup
Instance.new("UIStroke", BagCountLabel).Thickness = 2

local BagSnowIcon = Instance.new("ImageLabel")
BagSnowIcon.Name = "SnowTokenIcon"
BagSnowIcon.Size = UDim2.fromScale(0.22, 0.85)
BagSnowIcon.BackgroundTransparency = 1
BagSnowIcon.ScaleType = Enum.ScaleType.Fit
BagSnowIcon.ZIndex = 6
BagSnowIcon.Parent = BagAmountGroup

local OrigBagContainer = ReplicatedStorage:FindFirstChild("MainGUI")
	and ReplicatedStorage.MainGUI:FindFirstChild("Game")
	and ReplicatedStorage.MainGUI.Game:FindFirstChild("CoinBags")
	and ReplicatedStorage.MainGUI.Game.CoinBags:FindFirstChild("Container")

local OrigBagIconImage = ""
if OrigBagContainer then
	for _, child in ipairs(OrigBagContainer:GetChildren()) do
		if child:IsA("Frame") then
			local cf = child:FindFirstChild("CurrencyFrame")
			local icon = cf and cf:FindFirstChild("Icon")
			if icon and icon:IsA("ImageLabel") and icon.Image ~= "" then
				OrigBagIconImage = icon.Image
				break
			end
		end
	end
end

-- === Панель AutoFarm ===
local FarmPanel = Instance.new("ScrollingFrame")
FarmPanel.Name = "AutoFarmPanel"
FarmPanel.Position = UDim2.fromScale(0.02, 0.44)
FarmPanel.Size = UDim2.fromScale(0.63, 0.51)
FarmPanel.BackgroundColor3 = BAR_COLOR
FarmPanel.BackgroundTransparency = 0.12
FarmPanel.BorderSizePixel = 0
FarmPanel.ScrollBarThickness = 4
FarmPanel.CanvasSize = UDim2.new(0, 0, 0, 0)
FarmPanel.AutomaticCanvasSize = Enum.AutomaticSize.Y
FarmPanel.ScrollingDirection = Enum.ScrollingDirection.Y
FarmPanel.ZIndex = 4
FarmPanel.Parent = FarmTab
Instance.new("UICorner", FarmPanel).CornerRadius = UDim.new(0, 12)

local FarmPad = Instance.new("UIPadding")
FarmPad.PaddingTop = UDim.new(0, 8)
FarmPad.PaddingBottom = UDim.new(0, 8)
FarmPad.Parent = FarmPanel

local FarmList = Instance.new("UIListLayout")
FarmList.FillDirection = Enum.FillDirection.Vertical
FarmList.HorizontalAlignment = Enum.HorizontalAlignment.Center
FarmList.SortOrder = Enum.SortOrder.LayoutOrder
FarmList.Padding = UDim.new(0, 6)
FarmList.Parent = FarmPanel

local SWITCH_OFF_COLOR = Color3.fromRGB(84, 110, 138)
local SWITCH_ON_COLOR = Color3.fromRGB(58, 158, 108)
local SWITCH_KNOB_OFF = UDim2.new(0, 3, 0.5, -9)
local SWITCH_KNOB_ON = UDim2.new(1, -21, 0.5, -9)

local function makeSwitchRow(parent, name, labelText, order, initialOn)
	local row = Instance.new("Frame")
	row.Name = name .. "Row"
	row.LayoutOrder = order
	row.Size = UDim2.new(1, -16, 0, 32)
	row.BackgroundTransparency = 1
	row.ZIndex = 5
	row.Parent = parent

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -64, 1, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = labelText
	lbl.AutoLocalize = false
	lbl.Font = Enum.Font.GothamBold
	lbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	lbl.TextScaled = true
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.ZIndex = 5
	lbl.Parent = row
	Instance.new("UIStroke", lbl).Thickness = 1.5

	local sw = Instance.new("TextButton")
	sw.Size = UDim2.new(0, 50, 0, 24)
	sw.Position = UDim2.new(1, -50, 0.5, -12)
	sw.BackgroundColor3 = initialOn and SWITCH_ON_COLOR or SWITCH_OFF_COLOR
	sw.Text = ""
	sw.AutoLocalize = false
	sw.AutoButtonColor = false
	sw.BorderSizePixel = 0
	sw.ZIndex = 5
	sw.Parent = row
	Instance.new("UICorner", sw).CornerRadius = UDim.new(0, 12)

	local knob = Instance.new("Frame")
	knob.Size = UDim2.new(0, 18, 0, 18)
	knob.Position = initialOn and SWITCH_KNOB_ON or SWITCH_KNOB_OFF
	knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	knob.BorderSizePixel = 0
	knob.ZIndex = 6
	knob.Parent = sw
	Instance.new("UICorner", knob).CornerRadius = UDim.new(0, 9)

	return row, sw, knob
end

local function setSwitchVisual(sw, knob, on)
	sw.BackgroundColor3 = on and SWITCH_ON_COLOR or SWITCH_OFF_COLOR
	TweenService:Create(knob, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = on and SWITCH_KNOB_ON or SWITCH_KNOB_OFF,
	}):Play()
end

local function stylePanelButton(btn, bg)
	btn.Font = Enum.Font.GothamBold
	btn.BackgroundColor3 = bg
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 10)
	local st = Instance.new("UIStroke")
	st.Color = Color3.fromRGB(36, 56, 78)
	st.Thickness = 1.5
	st.Parent = btn
end

local _, AutoFarmSwitch, AutoFarmKnob = makeSwitchRow(FarmPanel, "AutoFarm", "Auto Farm", 1, false)

local SpeedHeader = Instance.new("TextLabel")
SpeedHeader.LayoutOrder = 2
SpeedHeader.Size = UDim2.new(1, -16, 0, 22)
SpeedHeader.BackgroundTransparency = 1
SpeedHeader.Text = ("Farm Speed: %d studs/s"):format(S.farmSpeed)
SpeedHeader.AutoLocalize = false
SpeedHeader.Font = Enum.Font.GothamBold
SpeedHeader.TextColor3 = Color3.fromRGB(255, 255, 255)
SpeedHeader.TextScaled = true
SpeedHeader.TextXAlignment = Enum.TextXAlignment.Left
SpeedHeader.ZIndex = 5
SpeedHeader.Parent = FarmPanel

local SliderTrack = Instance.new("Frame")
SliderTrack.LayoutOrder = 3
SliderTrack.Size = UDim2.new(1, -18, 0, 22)
SliderTrack.BackgroundColor3 = Color3.fromRGB(54, 82, 110)
SliderTrack.BorderSizePixel = 0
SliderTrack.Active = true
SliderTrack.ZIndex = 5
SliderTrack.Parent = FarmPanel
Instance.new("UICorner", SliderTrack).CornerRadius = UDim.new(0, 8)

local SliderFill = Instance.new("Frame")
SliderFill.Size = UDim2.new((S.farmSpeed - CONFIG.FarmSpeedMin) / (CONFIG.FarmSpeedMax - CONFIG.FarmSpeedMin), 0, 1, 0)
SliderFill.BackgroundColor3 = Color3.fromRGB(130, 206, 255)
SliderFill.BorderSizePixel = 0
SliderFill.ZIndex = 6
SliderFill.Parent = SliderTrack
Instance.new("UICorner", SliderFill).CornerRadius = UDim.new(0, 8)

local _, AvoidMurdererSwitch, AvoidMurdererKnob = makeSwitchRow(FarmPanel, "AvoidMurderer", "Avoid Murderer", 4, true)

local StatusLabel = Instance.new("TextLabel")
StatusLabel.LayoutOrder = 5
StatusLabel.Size = UDim2.new(1, -16, 0, 30)
StatusLabel.BackgroundTransparency = 1
StatusLabel.Text = "Status: Idle"
StatusLabel.AutoLocalize = false
StatusLabel.Font = Enum.Font.GothamBold
StatusLabel.TextColor3 = Color3.fromRGB(235, 248, 255)
StatusLabel.TextScaled = true
StatusLabel.TextXAlignment = Enum.TextXAlignment.Left
StatusLabel.ZIndex = 5
StatusLabel.Parent = FarmPanel

local _, ShootSwitch, ShootKnob = makeSwitchRow(FarmPanel, "ShootMurderer", "Shoot Murderer (bag full)", 6, false)

-- === Аккордеон Farm method ===
local METHOD_ACTIVE_COLOR = Color3.fromRGB(58, 158, 108)
local METHOD_INACTIVE_COLOR = Color3.fromRGB(84, 110, 138)

local MethodHeader = Instance.new("TextButton")
MethodHeader.LayoutOrder = 7
MethodHeader.Size = UDim2.new(1, -16, 0, 30)
MethodHeader.Text = "Farm method: Fast  [+]"
MethodHeader.AutoLocalize = false
MethodHeader.TextColor3 = Color3.fromRGB(255, 255, 255)
MethodHeader.TextScaled = true
MethodHeader.BorderSizePixel = 0
MethodHeader.ZIndex = 5
MethodHeader.Parent = FarmPanel
stylePanelButton(MethodHeader, Color3.fromRGB(64, 112, 152))

local MethodBody = Instance.new("Frame")
MethodBody.LayoutOrder = 8
MethodBody.Size = UDim2.new(1, -16, 0, 200)
MethodBody.BackgroundTransparency = 1
MethodBody.Visible = false
MethodBody.ZIndex = 5
MethodBody.Parent = FarmPanel

local METHOD_NAMES = { "Fast", "Teleport", "Underground" }
local METHOD_LABELS = {
	Fast = "Fast (normal)",
	Teleport = "Teleport (fountain)",
	Underground = "Underground",
}
local MethodButtons = {}
for i, name in ipairs(METHOD_NAMES) do
	local b = Instance.new("TextButton")
	b.Name = "Method" .. name
	b.Position = UDim2.new(0, 0, 0, (i - 1) * 34)
	b.Size = UDim2.new(1, 0, 0, 30)
	b.Text = METHOD_LABELS[name]
	b.AutoLocalize = false
	b.TextColor3 = Color3.fromRGB(255, 255, 255)
	b.TextScaled = true
	b.BorderSizePixel = 0
	b.ZIndex = 6
	b.Parent = MethodBody
	stylePanelButton(b, (name == "Fast") and METHOD_ACTIVE_COLOR or METHOD_INACTIVE_COLOR)
	MethodButtons[name] = b
end

local SetAnchorBtn = Instance.new("TextButton")
SetAnchorBtn.Position = UDim2.new(0, 0, 0, 102)
SetAnchorBtn.Size = UDim2.new(1, 0, 0, 30)
SetAnchorBtn.Text = "Set Anchor Here (Teleport)"
SetAnchorBtn.AutoLocalize = false
SetAnchorBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
SetAnchorBtn.TextScaled = true
SetAnchorBtn.BorderSizePixel = 0
SetAnchorBtn.ZIndex = 6
SetAnchorBtn.Parent = MethodBody
stylePanelButton(SetAnchorBtn, Color3.fromRGB(78, 118, 156))

local TeleportSpeedHeader = Instance.new("TextLabel")
TeleportSpeedHeader.Position = UDim2.new(0, 0, 0, 138)
TeleportSpeedHeader.Size = UDim2.new(1, 0, 0, 22)
TeleportSpeedHeader.BackgroundTransparency = 1
TeleportSpeedHeader.Text = ("Teleport Cooldown: %.1f s"):format(S.teleportCooldown)
TeleportSpeedHeader.AutoLocalize = false
TeleportSpeedHeader.Font = Enum.Font.GothamBold
TeleportSpeedHeader.TextColor3 = Color3.fromRGB(255, 255, 255)
TeleportSpeedHeader.TextScaled = true
TeleportSpeedHeader.TextXAlignment = Enum.TextXAlignment.Left
TeleportSpeedHeader.ZIndex = 6
TeleportSpeedHeader.Parent = MethodBody

local TeleportSliderTrack = Instance.new("Frame")
TeleportSliderTrack.Position = UDim2.new(0, 0, 0, 164)
TeleportSliderTrack.Size = UDim2.new(1, -4, 0, 22)
TeleportSliderTrack.BackgroundColor3 = Color3.fromRGB(54, 82, 110)
TeleportSliderTrack.BorderSizePixel = 0
TeleportSliderTrack.Active = true
TeleportSliderTrack.ZIndex = 6
TeleportSliderTrack.Parent = MethodBody
Instance.new("UICorner", TeleportSliderTrack).CornerRadius = UDim.new(0, 8)

local TeleportSliderFill = Instance.new("Frame")
TeleportSliderFill.Size = UDim2.new((S.teleportCooldown - CONFIG.TeleportCooldownMin) / (CONFIG.TeleportCooldownMax - CONFIG.TeleportCooldownMin), 0, 1, 0)
TeleportSliderFill.BackgroundColor3 = Color3.fromRGB(130, 206, 255)
TeleportSliderFill.BorderSizePixel = 0
TeleportSliderFill.ZIndex = 7
TeleportSliderFill.Parent = TeleportSliderTrack
Instance.new("UICorner", TeleportSliderFill).CornerRadius = UDim.new(0, 8)

-- === Правый блок ===
local ShowcasePanel = Instance.new("Frame")
ShowcasePanel.Size = UDim2.fromScale(0.31, 0.80)
ShowcasePanel.Position = UDim2.fromScale(0.67, 0.15)
ShowcasePanel.BackgroundColor3 = BAR_COLOR
ShowcasePanel.BackgroundTransparency = 0.12
ShowcasePanel.BorderSizePixel = 0
ShowcasePanel.ZIndex = 4
ShowcasePanel.Parent = FarmTab
Instance.new("UICorner", ShowcasePanel).CornerRadius = UDim.new(0, 12)

local ShowcaseTitle = Instance.new("TextLabel")
ShowcaseTitle.Size = UDim2.fromScale(0.9, 0.1)
ShowcaseTitle.Position = UDim2.fromScale(0.05, 0.03)
ShowcaseTitle.BackgroundTransparency = 1
ShowcaseTitle.Text = "Gingerspray"
ShowcaseTitle.AutoLocalize = false
ShowcaseTitle.Font = Enum.Font.GothamBold
ShowcaseTitle.TextColor3 = Color3.fromRGB(255, 255, 255)
ShowcaseTitle.TextScaled = true
ShowcaseTitle.ZIndex = 5
ShowcaseTitle.Parent = ShowcasePanel

local GingersprayImage = Instance.new("ImageLabel")
GingersprayImage.Size = UDim2.fromScale(0.76, 0.54)
GingersprayImage.Position = UDim2.fromScale(0.12, 0.16)
GingersprayImage.BackgroundColor3 = Color3.fromRGB(82, 114, 146)
GingersprayImage.BackgroundTransparency = 0.25
GingersprayImage.Image = CONFIG.GingersprayImage
GingersprayImage.ScaleType = Enum.ScaleType.Fit
GingersprayImage.ZIndex = 5
GingersprayImage.Parent = ShowcasePanel
Instance.new("UICorner", GingersprayImage).CornerRadius = UDim.new(0, 12)

local GoalRow = Instance.new("Frame")
GoalRow.Size = UDim2.fromScale(0.9, 0.16)
GoalRow.Position = UDim2.fromScale(0.05, 0.78)
GoalRow.BackgroundColor3 = Color3.fromRGB(82, 114, 146)
GoalRow.BackgroundTransparency = 0.25
GoalRow.BorderSizePixel = 0
GoalRow.ZIndex = 5
GoalRow.Parent = ShowcasePanel
Instance.new("UICorner", GoalRow).CornerRadius = UDim.new(0, 10)

local GoalText = Instance.new("TextLabel")
GoalText.Size = UDim2.fromScale(0.76, 0.85)
GoalText.Position = UDim2.fromScale(0.04, 0.075)
GoalText.BackgroundTransparency = 1
GoalText.Text = tostring(CONFIG.TargetCoins) .. "/0"
GoalText.AutoLocalize = false
GoalText.Font = Enum.Font.GothamBold
GoalText.TextColor3 = Color3.fromRGB(255, 255, 255)
GoalText.TextScaled = true
GoalText.TextXAlignment = Enum.TextXAlignment.Right
GoalText.ZIndex = 6
GoalText.Parent = GoalRow

local GoalTokenIcon = Instance.new("ImageLabel")
GoalTokenIcon.Size = UDim2.fromScale(0.16, 0.75)
GoalTokenIcon.Position = UDim2.fromScale(0.82, 0.125)
GoalTokenIcon.BackgroundTransparency = 1
GoalTokenIcon.Image = CONFIG.FallbackSnowTokenIcon
GoalTokenIcon.ScaleType = Enum.ScaleType.Fit
GoalTokenIcon.ZIndex = 6
GoalTokenIcon.Parent = GoalRow

-- === Страница ESP ===
local EspPanel = Instance.new("Frame")
EspPanel.Position = UDim2.fromScale(0.02, 0.15)
EspPanel.Size = UDim2.fromScale(0.96, 0.80)
EspPanel.BackgroundColor3 = BAR_COLOR
EspPanel.BackgroundTransparency = 0.12
EspPanel.BorderSizePixel = 0
EspPanel.ZIndex = 4
EspPanel.Parent = EspTab
Instance.new("UICorner", EspPanel).CornerRadius = UDim.new(0, 12)

local EspPad = Instance.new("UIPadding")
EspPad.PaddingTop = UDim.new(0, 12)
EspPad.PaddingBottom = UDim.new(0, 12)
EspPad.PaddingLeft = UDim.new(0, 12)
EspPad.PaddingRight = UDim.new(0, 12)
EspPad.Parent = EspPanel

local EspList = Instance.new("UIListLayout")
EspList.HorizontalAlignment = Enum.HorizontalAlignment.Center
EspList.SortOrder = Enum.SortOrder.LayoutOrder
EspList.Padding = UDim.new(0, 10)
EspList.Parent = EspPanel

local EspTitle = Instance.new("TextLabel")
EspTitle.LayoutOrder = 1
EspTitle.Size = UDim2.new(1, 0, 0, 32)
EspTitle.BackgroundTransparency = 1
EspTitle.Text = "ESP Settings"
EspTitle.AutoLocalize = false
EspTitle.Font = Enum.Font.GothamBold
EspTitle.TextColor3 = Color3.fromRGB(255, 255, 255)
EspTitle.TextScaled = true
EspTitle.TextXAlignment = Enum.TextXAlignment.Left
EspTitle.ZIndex = 5
EspTitle.Parent = EspPanel

local _, EspSnowTokenSwitch, EspSnowTokenKnob = makeSwitchRow(EspPanel, "EspSnowToken", "Snow Token ESP", 2, false)
local _, CoinTracerSwitch, CoinTracerKnob = makeSwitchRow(EspPanel, "CoinTracerESP", "Tracer ESP", 3, false)

local MiniPill = Instance.new("TextButton")
MiniPill.AnchorPoint = Vector2.new(0.5, 0.5)
MiniPill.Size = UDim2.fromOffset(220, 42)
MiniPill.Position = UDim2.fromScale(0.5, 0.15)
MiniPill.BackgroundColor3 = Color3.fromRGB(95, 165, 205)
MiniPill.Text = "Рождество Hub"
MiniPill.AutoLocalize = false
MiniPill.Font = Enum.Font.GothamBold
MiniPill.TextColor3 = Color3.fromRGB(255, 255, 255)
MiniPill.TextScaled = true
MiniPill.Visible = false
MiniPill.Active = true
MiniPill.ZIndex = 12
MiniPill.Parent = ScreenGui
Instance.new("UICorner", MiniPill).CornerRadius = UDim.new(0, 21)

local function setStatusText(text)
	if not S.isClosed and StatusLabel and StatusLabel.Parent then
		StatusLabel.Text = text
	end
end

-- === Иконки, профиль, тосты ===
local function UpdateCurrencyIcons()
	local ok, info = pcall(function()
		return ItemService and ItemService:GetDisplayInfo(CurrencyName, "Materials")
	end)
	local img = (ok and info and info.Image) or nil
	if not img and DatabaseSync and DatabaseSync.Materials and DatabaseSync.Materials[CurrencyName] then
		img = DatabaseSync.Materials[CurrencyName].Image
	end
	if img and img ~= "" then
		S.resolvedSnowTokenImg = img
		if TokenIconImage and TokenIconImage:IsA("ImageLabel") then TokenIconImage.Image = img end
		BagSnowIcon.Image = img
		GoalTokenIcon.Image = img
	elseif OrigBagIconImage ~= "" then
		S.resolvedSnowTokenImg = OrigBagIconImage
		BagSnowIcon.Image = OrigBagIconImage
		GoalTokenIcon.Image = OrigBagIconImage
	else
		GoalTokenIcon.Image = CONFIG.FallbackSnowTokenIcon
	end
end

local function getProfileCoinsCount()
	local leaderstats = player:FindFirstChild("leaderstats")
	if leaderstats then
		for _, statName in ipairs({ "SnowTokens", "Snow Token", "SnowToken", "Tokens", "Coins" }) do
			local stat = leaderstats:FindFirstChild(statName)
			if stat and (stat:IsA("IntValue") or stat:IsA("NumberValue")) then
				return math.max(0, tonumber(stat.Value) or 0)
			end
		end
	end
	local owned = ProfileData and ProfileData.Materials and ProfileData.Materials.Owned and ProfileData.Materials.Owned[CurrencyName]
	return math.max(0, tonumber(owned) or 0)
end

local function showCoinToast(delta)
	if delta <= 0 or S.isClosed or not ToastHolder.Parent then return end
	local iconImg = (BagSnowIcon.Image ~= "" and BagSnowIcon.Image)
		or (S.resolvedSnowTokenImg ~= "" and S.resolvedSnowTokenImg)
		or (OrigBagIconImage ~= "" and OrigBagIconImage)
		or CONFIG.FallbackSnowTokenIcon

	local toast = Instance.new("Frame")
	toast.Size = UDim2.new(0, 96, 0, 34)
	toast.BackgroundColor3 = BAR_COLOR
	toast.BackgroundTransparency = 0.12
	toast.BorderSizePixel = 0
	toast.ZIndex = 21
	toast.Parent = ToastHolder
	Instance.new("UICorner", toast).CornerRadius = UDim.new(0, 10)

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(48, 76, 108)
	stroke.Thickness = 2
	stroke.Parent = toast

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 6)
	layout.Parent = toast

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(0, 36, 0, 24)
	label.BackgroundTransparency = 1
	label.Text = ("+%d"):format(delta)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(255, 255, 255)
	label.ZIndex = 22
	label.Parent = toast

	local icon = Instance.new("ImageLabel")
	icon.Size = UDim2.new(0, 24, 0, 24)
	icon.BackgroundTransparency = 1
	icon.ScaleType = Enum.ScaleType.Fit
	icon.Image = iconImg
	icon.ZIndex = 22
	icon.Parent = toast

	task.spawn(function()
		task.wait(0.9)
		if S.isClosed or not toast.Parent then return end
		local tInfo = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(toast, tInfo, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(stroke, tInfo, { Transparency = 1 }):Play()
		TweenService:Create(label, tInfo, { TextTransparency = 1 }):Play()
		TweenService:Create(icon, tInfo, { ImageTransparency = 1 }):Play()
		task.wait(0.4)
		if toast.Parent then toast:Destroy() end
	end)
end

local function UpdateCurrencyLabels()
	local owned = (ProfileData and ProfileData.Materials and ProfileData.Materials.Owned and ProfileData.Materials.Owned[CurrencyName]) or 0
	if BalanceLabel and BalanceLabel.Parent then
		local ok, formatted = pcall(function() return ItemService and ItemService:CommaNumber(owned) end)
		BalanceLabel.Text = (ok and formatted ~= nil) and tostring(formatted) or tostring(owned)
	end
	local profileCoins = math.floor(getProfileCoinsCount())
	GoalText.Text = ("%d/%d"):format(CONFIG.TargetCoins, profileCoins)
	MiniPill.Text = ("Рождество Hub  •  %d"):format(profileCoins)
end

UpdateCurrencyIcons()
UpdateCurrencyLabels()

local function isBagFull()
	if S.fullBagActionActive then return true end
	if type(S.bagMax) == "number" and S.bagMax > 0 then return S.currentBagCoins >= S.bagMax end
	return false
end

local function SetBagCount(amount, maxAmount)
	local numMax = tonumber(maxAmount)
	if numMax and numMax > 0 then S.bagMax = numMax end
	S.currentBagCoins = math.max(0, tonumber(amount) or 0)
	if S.bagMax and S.bagMax > 0 then
		BagCountLabel.Text = tostring(S.currentBagCoins) .. "/" .. tostring(S.bagMax)
	else
		BagCountLabel.Text = tostring(S.currentBagCoins)
	end
	if S.bagMax and S.bagMax > 0 and S.currentBagCoins < S.bagMax and BagCaption.Text == "FULL!" then
		BagCaption.Text = "В сумке"
	end
end

-- === Анимации и полёт ===
local function isToolEquipOrUseTrack(track)
	if not track then return false end
	local prio = track.Priority
	if prio == Enum.AnimationPriority.Action or prio == Enum.AnimationPriority.Action2 or prio == Enum.AnimationPriority.Action3 or prio == Enum.AnimationPriority.Action4 then
		local name = string.lower((track.Animation and track.Animation.Name) or track.Name or "")
		if name == "" or string.find(name, "tool", 1, true) or string.find(name, "equip", 1, true) or string.find(name, "hold", 1, true) then
			return true
		end
	end
	return false
end

local function stopNonToolAnimationTracks(animator)
	for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
		if not isToolEquipOrUseTrack(track) then
			local saved = false
			for _, entry in ipairs(S.savedAnimTracks) do
				if entry.track == track then saved = true; break end
			end
			if not saved then
				table.insert(S.savedAnimTracks, { track = track, weight = track.WeightTarget, speed = track.Speed })
			end
			pcall(function() track:Stop(0.02) end)
		end
	end
end

local function disableFlightAnimations(char, hum)
	if S.animDisabled then return end
	table.clear(S.savedAnimTracks)
	local animate = char:FindFirstChild("Animate")
	if animate and animate:IsA("LocalScript") then
		S.savedAnimateEnabled = animate.Enabled
		animate.Enabled = false
	end
	local animator = hum:FindFirstChildOfClass("Animator")
	if animator then
		stopNonToolAnimationTracks(animator)
		if S.animPlayedConn then S.animPlayedConn:Disconnect() end
		S.animPlayedConn = animator.AnimationPlayed:Connect(function(track)
			if S.animDisabled and not S.isClosed and not isToolEquipOrUseTrack(track) then
				pcall(function() track:Stop(0) end)
			end
		end)
	end
	S.animDisabled = true
end

local function restoreFlightAnimations(char)
	if S.animPlayedConn then S.animPlayedConn:Disconnect(); S.animPlayedConn = nil end
	if not S.animDisabled then return end
	local c = char or player.Character
	local hum = c and c:FindFirstChildOfClass("Humanoid")
	local animator = hum and hum:FindFirstChildOfClass("Animator")
	if animator then
		for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
			if not isToolEquipOrUseTrack(track) then pcall(function() track:Stop(0.05) end) end
		end
	end
	for _, entry in ipairs(S.savedAnimTracks) do
		pcall(function() entry.track:Play(0.08, entry.weight > 0 and entry.weight or 1, entry.speed > 0 and entry.speed or 1) end)
	end
	table.clear(S.savedAnimTracks)
	if c then
		local animate = c:FindFirstChild("Animate")
		if animate and animate:IsA("LocalScript") and S.savedAnimateEnabled ~= nil then
			pcall(function() animate.Enabled = S.savedAnimateEnabled end)
		end
	end
	S.savedAnimateEnabled = nil
	S.animDisabled = false
end

local function restoreAutoFarmNoClip()
	if S.charDescAddedConn then S.charDescAddedConn:Disconnect(); S.charDescAddedConn = nil end
	if S.noclipConn then S.noclipConn:Disconnect(); S.noclipConn = nil end
	for part, prevCollide in pairs(S.noclipSnapshot) do
		if typeof(part) == "Instance" and part:IsA("BasePart") and part.Parent then
			pcall(function() part.CanCollide = prevCollide end)
		end
	end
	table.clear(S.noclipSnapshot)
	table.clear(S.noclipParts)
	S.noclipActive = false
end

local function clearFlightStabilizers(char)
	if S.alignVelocity then pcall(function() S.alignVelocity:Destroy() end); S.alignVelocity = nil end
	if S.alignOrientation then pcall(function() S.alignOrientation:Destroy() end); S.alignOrientation = nil end
	if S.alignAttachment then pcall(function() S.alignAttachment:Destroy() end); S.alignAttachment = nil end
	local c = char or player.Character
	local hum = c and c:FindFirstChildOfClass("Humanoid")
	if hum and S.savedPlatformStand ~= nil then
		pcall(function() hum.PlatformStand = S.savedPlatformStand end)
		S.savedPlatformStand = nil
	end
end

local function setManualControlsLocked(locked)
	if locked == S.manualControlsLocked then return end
	S.manualControlsLocked = locked
	if not S.cachedControls then
		local ps = player:FindFirstChild("PlayerScripts")
		local pm = ps and ps:FindFirstChild("PlayerModule")
		if pm then
			local ok, mod = pcall(require, pm)
			if ok and mod and type(mod.GetControls) == "function" then
				local okC, ctrl = pcall(mod.GetControls, mod)
				if okC and ctrl then S.cachedControls = ctrl end
			end
		end
	end
	if S.cachedControls then
		pcall(function()
			if locked then S.cachedControls:Disable() else S.cachedControls:Enable() end
		end)
	end
end

local function cleanupFlightState(char)
	restoreAutoFarmNoClip()
	clearFlightStabilizers(char)
	restoreFlightAnimations(char)
	setManualControlsLocked(false)
end

-- === CoinContainer ===
local function isValidCoinContainer(inst)
	return inst ~= nil and inst.Parent ~= nil and inst.Name == "CoinContainer" and inst:IsDescendantOf(workspace)
end

local function invalidateFarmSession(reasonText)
	S.farmSessionId += 1
	cleanupFlightState(player.Character)
	if reasonText then setStatusText(reasonText) end
end

local function bindCoinContainer(cc)
	if S.isClosed then return end
	if S.activeCoinContainerRef == cc and S.cachedCoinContainer == cc then return end
	if S.containerRemovingConn then S.containerRemovingConn:Disconnect(); S.containerRemovingConn = nil end
	S.activeCoinContainerRef = cc
	S.cachedCoinContainer = cc
	S.roundEpoch += 1
	S.roundActive = true
	table.clear(S.collectedCoins)
	S.containerRemovingConn = cc.AncestryChanged:Connect(function(_, parent)
		if not parent and S.cachedCoinContainer == cc then
			S.cachedCoinContainer = nil
			S.activeCoinContainerRef = nil
			S.roundActive = false
			invalidateFarmSession("Status: CoinContainer removed — waiting")
		end
	end)
end

local function getCoinContainer(allowSearch)
	if isValidCoinContainer(S.cachedCoinContainer) then return S.cachedCoinContainer end
	S.cachedCoinContainer = nil
	if allowSearch == false then return nil end
	local now = os.clock()
	if now - S.lastContainerSearchTime < CONFIG.ContainerSearchCooldown then return nil end
	S.lastContainerSearchTime = now
	local mapFolder = workspace:FindFirstChild("Map")
	if mapFolder then
		local cc = mapFolder:FindFirstChild("CoinContainer")
		if cc then bindCoinContainer(cc); return cc end
	end
	for _, child in ipairs(workspace:GetChildren()) do
		if child:IsA("Model") or child:IsA("Folder") then
			local cc = child:FindFirstChild("CoinContainer")
			if cc then bindCoinContainer(cc); return cc end
		end
	end
	return nil
end

-- === Роли и раунд ===
local roundConnections = {}
local playerDynamicConns = {}

local function isAliveCharacter(char)
	if not char or not char.Parent then return false end
	if char:GetAttribute("Dead") == true then return false end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 or hum:GetState() == Enum.HumanoidStateType.Dead then return false end
	return (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")) ~= nil
end

local function pruneExpiredRoles(now)
	for plrName, entry in pairs(S.roundRolesCache) do
		if (now - entry.updatedAt) > CONFIG.RoleCacheTTL then
			S.roundRolesCache[plrName] = nil
		end
	end
end

local function setCachedPlayerRole(plrName, role, dead)
	if type(plrName) ~= "string" or plrName == "" then return end
	local now = os.clock()
	local prev = S.roundRolesCache[plrName]
	local nextRole = (type(role) == "string" and role ~= "") and role or (prev and prev.Role or "")
	local nextDead = (dead ~= nil) and (dead == true) or (prev ~= nil and prev.Dead == true)
	if nextRole == "" and not nextDead then
		S.roundRolesCache[plrName] = nil
		return
	end
	S.roundRolesCache[plrName] = { Role = nextRole, Dead = nextDead, updatedAt = now }
end

local function resolvePlayerNameFromKey(key, val)
	if typeof(key) == "Instance" and key:IsA("Player") then return key.Name end
	if type(key) == "string" then
		local byName = Players:FindFirstChild(key)
		if byName then return byName.Name end
		local uid = tonumber(key)
		if uid then
			for _, p in ipairs(Players:GetPlayers()) do
				if p.UserId == uid then return p.Name end
			end
		end
		return key
	end
	if type(key) == "number" then
		for _, p in ipairs(Players:GetPlayers()) do
			if p.UserId == key then return p.Name end
		end
	end
	if type(val) == "table" then
		if type(val.Name) == "string" then return val.Name end
		if type(val.PlayerName) == "string" then return val.PlayerName end
		if typeof(val.Player) == "Instance" and val.Player:IsA("Player") then return val.Player.Name end
	end
	return nil
end

local function ingestPlayerDataPayload(data)
	if type(data) ~= "table" then return false end
	local applied = false
	for key, val in pairs(data) do
		if type(val) == "table" then
			local role = val.Role or val.role or val.PlayerRole
			local dead = val.Dead
			if dead == nil then dead = val.Killed or val.Eliminated or val.IsDead end
			local plrName = resolvePlayerNameFromKey(key, val)
			if plrName and (type(role) == "string" or type(dead) == "boolean") then
				setCachedPlayerRole(plrName, role, dead)
				applied = true
			end
		elseif type(val) == "string" then
			local plrName = resolvePlayerNameFromKey(key, nil)
			if plrName then setCachedPlayerRole(plrName, val, false); applied = true end
		end
	end
	return applied
end

local function detectRoleFromGui()
	local mainGui = PlayerGui:FindFirstChild("MainGUI")
	local gameGui = mainGui and mainGui:FindFirstChild("Game")
	if not gameGui then return "" end
	local roleLabel = gameGui:FindFirstChild("Role", true)
	if roleLabel and roleLabel:IsA("TextLabel") and roleLabel.Visible then
		local txt = string.lower(roleLabel.Text)
		if string.find(txt, "murder", 1, true) or string.find(txt, "мардер", 1, true) then return "Murderer" end
		if string.find(txt, "sheriff", 1, true) or string.find(txt, "шериф", 1, true) then return "Sheriff" end
		if string.find(txt, "innocent", 1, true) or string.find(txt, "невин", 1, true) then return "Innocent" end
		if txt ~= "" then return roleLabel.Text end
	end
	return ""
end

local function isEffectivelyVisible(inst)
	local cur = inst
	while cur and cur ~= PlayerGui do
		if cur:IsA("GuiObject") and not cur.Visible then return false end
		if cur:IsA("ScreenGui") and not cur.Enabled then return false end
		cur = cur.Parent
	end
	return cur == PlayerGui
end

local function isLobbyOrWaitingGui()
	local now = os.clock()
	if now - S.lobbyCheckTime < 0.5 then return S.lobbyCheckCache end
	S.lobbyCheckTime = now
	local result = false
	local mainGui = PlayerGui:FindFirstChild("MainGUI")
	local lobby = mainGui and mainGui:FindFirstChild("Lobby")
	if lobby and lobby:IsA("GuiObject") and isEffectivelyVisible(lobby) then
		result = true
	else
		for _, gui in ipairs(PlayerGui:GetDescendants()) do
			if gui:IsA("TextLabel") and gui.Text ~= "" and not gui:IsDescendantOf(ScreenGui) then
				local upper = string.upper(gui.Text)
				if (string.find(upper, "WAITING FOR YOUR TURN", 1, true) or string.find(upper, "INTERMISSION", 1, true))
					and isEffectivelyVisible(gui) then
					result = true
					break
				end
			end
		end
	end
	S.lobbyCheckCache = result
	return result
end

local function getMyRoleAndDead()
	local now = os.clock()
	pruneExpiredRoles(now)
	local alive = isAliveCharacter(player.Character)
	if isLobbyOrWaitingGui() then return "", true end
	local attrRole = player:GetAttribute("Role")
	local attrDead = player:GetAttribute("Dead")
	local entry = S.roundRolesCache[player.Name]
	local role = ""
	if type(attrRole) == "string" and attrRole ~= "" then
		role = attrRole
	elseif entry and entry.Role ~= "" and not entry.Dead then
		role = entry.Role
	else
		role = detectRoleFromGui()
	end
	if role ~= "Murderer" and role ~= "Sheriff" and role ~= "Innocent" then role = "" end
	local dead = (not alive) or (attrDead == true) or (entry and entry.Dead == true) or false
	return role, dead
end

local function evaluateLiveRoundSnapshot()
	local myRole, isDead = getMyRoleAndDead()
	local container = getCoinContainer(true)
	local containerAlive = container ~= nil
	local inMap = false
	if container then
		local map = workspace:FindFirstChild("Map")
		inMap = (map ~= nil and container:IsDescendantOf(map))
	end
	local hasAliveRole = false
	for _, entry in pairs(S.roundRolesCache) do
		if type(entry) == "table" and type(entry.Role) == "string" and entry.Role ~= "" and not entry.Dead then
			hasAliveRole = true
			break
		end
	end
	local roundGoing = containerAlive and (inMap or S.roundActive or S.hasReceivedRoleData or hasAliveRole)
	if CONFIG.StrictRoundCheck then
		if isLobbyOrWaitingGui() or (S.hasReceivedRoleData and not S.roundActive and not containerAlive) then
			roundGoing = false
		elseif next(S.roundRolesCache) ~= nil and not hasAliveRole and not containerAlive then
			roundGoing = false
		end
	end
	local canFarm = (not isDead) and (myRole ~= "") and (not CONFIG.StrictRoundCheck or roundGoing)
	local reason
	if isLobbyOrWaitingGui() then
		reason = "Status: Waiting for round — idle"
	elseif isDead then
		reason = "Status: You are DEAD — waiting"
	elseif myRole == "" then
		reason = "Status: No role assigned — waiting"
	elseif CONFIG.StrictRoundCheck and not roundGoing then
		reason = "Status: Round not active — waiting"
	elseif not containerAlive then
		reason = "Status: Waiting CoinContainer..."
	else
		reason = ("Status: Farming (%s)..."):format(myRole)
	end
	local sig = table.concat({
		myRole,
		isDead and "1" or "0",
		roundGoing and "1" or "0",
		containerAlive and "1" or "0",
		canFarm and "1" or "0",
	}, "|")
	return canFarm, reason, sig
end

local function canFarmThisRound()
	local canFarm, reason = evaluateLiveRoundSnapshot()
	return canFarm, reason
end

local function refreshMurdererPositions()
	table.clear(S.liveMurdererPositions)
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= player then
			local cacheEntry = S.roundRolesCache[plr.Name]
			local isMByCache = cacheEntry and cacheEntry.Role == "Murderer" and not cacheEntry.Dead
			local isMByAttr = plr:GetAttribute("Role") == "Murderer" and plr:GetAttribute("Dead") ~= true
			local char = plr.Character
			local backpack = plr:FindFirstChildOfClass("Backpack")
			local holdsKnife = false
			if char then
				for _, item in ipairs(char:GetChildren()) do
					if item:IsA("Tool") and item.Name == "Knife" then holdsKnife = true; break end
				end
			end
			if not holdsKnife and backpack then
				for _, item in ipairs(backpack:GetChildren()) do
					if item:IsA("Tool") and item.Name == "Knife" then holdsKnife = true; break end
				end
			end
			if (isMByCache or isMByAttr or holdsKnife) and isAliveCharacter(char) then
				local hrp = char and char:FindFirstChild("HumanoidRootPart")
				if hrp then table.insert(S.liveMurdererPositions, hrp.Position) end
			end
		end
	end
end

local function syncLiveStateNow(forceInvalidate)
	if S.isClosed then return end
	UpdateCurrencyLabels()
	local canFarm, reason, sig = evaluateLiveRoundSnapshot()
	if sig ~= S.lastLiveStateSignature or forceInvalidate then
		S.lastLiveStateSignature = sig
		S.roundEpoch += 1
		refreshMurdererPositions()
		if S.autoFarmEnabled then
			if not canFarm or forceInvalidate then
				invalidateFarmSession(reason)
			else
				setStatusText(reason)
			end
		else
			setStatusText(reason)
		end
	end
end

local function clearPlayerDynamicWatch(plr)
	local list = playerDynamicConns[plr]
	if list then
		for _, c in ipairs(list) do c:Disconnect() end
		playerDynamicConns[plr] = nil
	end
end

local function hookHumanoidWatch(plr, hum, list)
	table.insert(list, hum.Died:Connect(function()
		setCachedPlayerRole(plr.Name, nil, true)
		if plr == player then invalidateFarmSession("Status: You are DEAD — waiting") end
		syncLiveStateNow(plr == player)
	end))
	table.insert(list, hum.HealthChanged:Connect(function(hp)
		if hp <= 0 then
			setCachedPlayerRole(plr.Name, nil, true)
			if plr == player then invalidateFarmSession("Status: You are DEAD — waiting") end
			syncLiveStateNow(plr == player)
		end
	end))
end

local function hookPlayerDynamicWatch(plr)
	clearPlayerDynamicWatch(plr)
	local list = {}
	local function bump()
		local attrDead = plr:GetAttribute("Dead")
		local attrRole = plr:GetAttribute("Role")
		if type(attrRole) == "string" or type(attrDead) == "boolean" then
			setCachedPlayerRole(plr.Name, attrRole, type(attrDead) == "boolean" and attrDead or nil)
		end
		if plr == player and type(attrRole) == "string" and attrRole ~= "" and attrDead ~= true then
			S.hasReceivedRoleData = true
			S.roundActive = true
		end
		syncLiveStateNow(plr == player)
	end
	table.insert(list, plr:GetAttributeChangedSignal("Role"):Connect(bump))
	table.insert(list, plr:GetAttributeChangedSignal("Dead"):Connect(bump))
	table.insert(list, plr.CharacterAdded:Connect(function(char)
		if plr == player then setCachedPlayerRole(plr.Name, plr:GetAttribute("Role"), false) end
		table.insert(list, char:GetAttributeChangedSignal("Dead"):Connect(bump))
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hum then hookHumanoidWatch(plr, hum, list) end
		bump()
	end))
	table.insert(list, plr.CharacterRemoving:Connect(function(oldChar)
		if plr == player then
			setCachedPlayerRole(plr.Name, nil, true)
			cleanupFlightState(oldChar)
			invalidateFarmSession("Status: Respawning — waiting")
		end
		syncLiveStateNow(plr == player)
	end))
	if plr.Character then
		table.insert(list, plr.Character:GetAttributeChangedSignal("Dead"):Connect(bump))
		local hum = plr.Character:FindFirstChildOfClass("Humanoid")
		if hum then hookHumanoidWatch(plr, hum, list) end
	end
	playerDynamicConns[plr] = list
end

local function resetRoundState(reasonText, keepAutoFarm)
	S.roundEpoch += 1
	S.roundActive = false
	S.hasReceivedRoleData = false
	S.lastLiveStateSignature = ""
	S.fullBagActionActive = false
	S.teleportReturnCFrame = nil
	table.clear(S.roundRolesCache)
	if reasonText then table.clear(S.playerRoundData) end
	table.clear(S.collectedCoins)
	table.clear(S.liveMurdererPositions)
	S.cachedCoinContainer = nil
	S.activeCoinContainerRef = nil
	if S.containerRemovingConn then S.containerRemovingConn:Disconnect(); S.containerRemovingConn = nil end
	S.bagMax = nil
	S.currentBagCoins = 0
	BagCaption.Text = "В сумке"
	BagCountLabel.Text = "0"
	S.farmSessionId += 1
	cleanupFlightState(player.Character)
	if reasonText and S.autoFarmEnabled and keepAutoFarm then setStatusText(reasonText) end
end

local function initRoundWatchers()
	for _, plr in ipairs(Players:GetPlayers()) do hookPlayerDynamicWatch(plr) end
	table.insert(roundConnections, Players.PlayerAdded:Connect(hookPlayerDynamicWatch))
	table.insert(roundConnections, Players.PlayerRemoving:Connect(function(plr)
		S.roundRolesCache[plr.Name] = nil
		clearPlayerDynamicWatch(plr)
		syncLiveStateNow(false)
	end))
	local endNames = { "RoundEnded", "GameEnd", "MatchEnded", "EndRound", "GameOver", "RoundEnd" }
	local startNames = { "RoundStart", "RoundStarted", "GameStart", "MatchStart", "UpdateRole", "SetRole" }
	local dataNames = { "UpdatePlayerData", "PlayerDataChanged", "SyncRoles", "RolesUpdated" }
	local seen = {}
	local function scanFolder(folder)
		if not folder then return end
		for _, rem in ipairs(folder:GetDescendants()) do
			if rem:IsA("RemoteEvent") and not seen[rem] then
				seen[rem] = true
				local n = rem.Name
				if table.find(endNames, n) then
					table.insert(roundConnections, rem.OnClientEvent:Connect(function()
						resetRoundState("Status: Round ended — waiting", true)
					end))
				elseif table.find(startNames, n) then
					table.insert(roundConnections, rem.OnClientEvent:Connect(function(a, b)
						S.hasReceivedRoleData = true; S.roundActive = true
						if type(a) == "string" then setCachedPlayerRole(player.Name, a, false)
						elseif type(b) == "string" then setCachedPlayerRole(player.Name, b, false) end
						syncLiveStateNow(false)
					end))
				elseif table.find(dataNames, n) then
					table.insert(roundConnections, rem.OnClientEvent:Connect(function(payload)
						if ingestPlayerDataPayload(payload) then S.hasReceivedRoleData = true; syncLiveStateNow(false) end
					end))
				end
			end
		end
	end
	scanFolder(GameplayRemotes)
	scanFolder(Remotes)
end
initRoundWatchers()

-- === Snow Token ESP ===
local SNOW_TOKEN_ESP_COLOR = Color3.fromRGB(45, 145, 255)
local espHighlights = {}

local function clearEspHighlights()
	for inst, hl in pairs(espHighlights) do
		if hl and hl.Parent then pcall(function() hl:Destroy() end) end
		espHighlights[inst] = nil
	end
end

local function refreshSnowTokenEsp()
	if S.isClosed or not S.espSnowTokenEnabled then clearEspHighlights(); return end
	local desired = {}
	local cc = getCoinContainer(true)
	if cc then
		for _, desc in ipairs(cc:GetDescendants()) do
			if desc.Name == "CoinVisual" and (desc:IsA("BasePart") or desc:IsA("Model")) then
				desired[desc] = true
			end
		end
	end
	for inst, hl in pairs(espHighlights) do
		if not desired[inst] or not inst.Parent then
			pcall(function() hl:Destroy() end)
			espHighlights[inst] = nil
		end
	end
	for inst in pairs(desired) do
		if not espHighlights[inst] then
			local hl = Instance.new("Highlight")
			hl.Name = "SnowToken_ESP_HL"
			hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			hl.FillColor = SNOW_TOKEN_ESP_COLOR
			hl.OutlineColor = SNOW_TOKEN_ESP_COLOR
			hl.FillTransparency = 0.45
			hl.OutlineTransparency = 0
			hl.Adornee = inst
			hl.Parent = ScreenGui
			espHighlights[inst] = hl
		end
	end
end

EspSnowTokenSwitch.Activated:Connect(function()
	playUiSound(ClickSound)
	S.espSnowTokenEnabled = not S.espSnowTokenEnabled
	setSwitchVisual(EspSnowTokenSwitch, EspSnowTokenKnob, S.espSnowTokenEnabled)
	refreshSnowTokenEsp()
end)

-- === Tracer ESP ===
local tracerAtt0, tracerAtt1, tracerBeam, tracerBillboard, tracerLabel = nil, nil, nil, nil, nil

local function clearTracerEsp()
	if tracerBeam then pcall(function() tracerBeam:Destroy() end); tracerBeam = nil end
	if tracerAtt0 then pcall(function() tracerAtt0:Destroy() end); tracerAtt0 = nil end
	if tracerAtt1 then pcall(function() tracerAtt1:Destroy() end); tracerAtt1 = nil end
	if tracerBillboard then pcall(function() tracerBillboard:Destroy() end); tracerBillboard = nil end
	tracerLabel = nil
end

local function getVisualCenter(visual)
	if visual:IsA("BasePart") then return visual.Position end
	if visual:IsA("Model") then
		local ok, cf = pcall(function() return visual:GetBoundingBox() end)
		if ok and cf then return cf.Position end
		return visual:GetPivot().Position
	end
	local part = visual:FindFirstChildWhichIsA("BasePart", true)
	return part and part.Position or nil
end

local function resolveCoinTarget(entry)
	if not entry or not entry.Parent then return nil, nil end
	local visual = entry
	if entry.Name == "Coin_Server" then
		visual = entry:FindFirstChild("CoinVisual")
		if not visual then return nil, nil end
	elseif entry.Name ~= "CoinVisual" then
		return nil, nil
	end
	local pos = getVisualCenter(visual)
	return pos and visual or nil, pos
end

local function refreshTracerEsp()
	if S.isClosed or not S.espTracerEnabled then clearTracerEsp(); return end
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp or not isAliveCharacter(char) then clearTracerEsp(); return end

	local targetPos = nil
	if S.activeTargetCoin and S.activeTargetCoin.Parent then
		local _, pos = resolveCoinTarget(S.activeTargetCoin)
		targetPos = pos
	end
	if not targetPos then targetPos = S.activeTargetPos end
	if not targetPos then
		local cc = getCoinContainer(false)
		if cc then
			local bestDist = math.huge
			for _, child in ipairs(cc:GetChildren()) do
				if child.Name == "Coin_Server" or child.Name == "CoinVisual" then
					local vis, pos = resolveCoinTarget(child)
					if vis and pos then
						local d = (pos - hrp.Position).Magnitude
						if d < bestDist then bestDist = d; targetPos = pos end
					end
				end
			end
		end
	end
	if not targetPos then clearTracerEsp(); return end

	if not tracerAtt0 or not tracerAtt0.Parent then
		tracerAtt0 = Instance.new("Attachment"); tracerAtt0.Name = "CoinTracerStart"
	end
	tracerAtt0.Parent = hrp

	if not tracerAtt1 or not tracerAtt1.Parent then
		tracerAtt1 = Instance.new("Attachment"); tracerAtt1.Name = "CoinTracerEnd"; tracerAtt1.Parent = workspace.Terrain
	end
	tracerAtt1.WorldPosition = targetPos

	if not tracerBeam or not tracerBeam.Parent then
		tracerBeam = Instance.new("Beam")
		tracerBeam.Name = "CoinTracerBeam"
		tracerBeam.Attachment0 = tracerAtt0
		tracerBeam.Attachment1 = tracerAtt1
		tracerBeam.Color = ColorSequence.new(Color3.fromRGB(45, 195, 255))
		tracerBeam.Width0 = 0.16; tracerBeam.Width1 = 0.16
		tracerBeam.FaceCamera = true; tracerBeam.LightEmission = 0.8
		tracerBeam.Transparency = NumberSequence.new(0.1)
		tracerBeam.Parent = workspace.Terrain
	end

	if not tracerBillboard or not tracerBillboard.Parent then
		tracerBillboard = Instance.new("BillboardGui")
		tracerBillboard.Name = "CoinTracerDistGui"
		tracerBillboard.Size = UDim2.new(0, 120, 0, 26)
		tracerBillboard.StudsOffset = Vector3.new(0, 2.4, 0)
		tracerBillboard.AlwaysOnTop = true
		tracerBillboard.Parent = tracerAtt1

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundColor3 = Color3.fromRGB(24, 44, 66)
		lbl.BackgroundTransparency = 0.25
		lbl.Font = Enum.Font.GothamBold
		lbl.TextColor3 = Color3.fromRGB(255, 255, 255)
		lbl.TextScaled = true
		lbl.AutoLocalize = false
		lbl.Parent = tracerBillboard
		Instance.new("UICorner", lbl).CornerRadius = UDim.new(0, 6)
		tracerLabel = lbl
	end

	if tracerLabel then
		tracerLabel.Text = ("%.1f studs"):format((targetPos - hrp.Position).Magnitude)
	end
end

CoinTracerSwitch.Activated:Connect(function()
	playUiSound(ClickSound)
	S.espTracerEnabled = not S.espTracerEnabled
	setSwitchVisual(CoinTracerSwitch, CoinTracerKnob, S.espTracerEnabled)
	refreshTracerEsp()
end)

-- === Поиск монет, уход от мардера, полёт ===
local function getClosestMurderer(pos)
	local closestDist = math.huge
	for _, mPos in ipairs(S.liveMurdererPositions) do
		local d = (mPos - pos).Magnitude
		if d < closestDist then closestDist = d end
	end
	return closestDist
end

local function isPositionNearMurderer(pos, radius)
	return S.avoidMurdererEnabled and (getClosestMurderer(pos) < radius)
end

local function registerNoClipPart(part)
	if part:IsA("BasePart") and S.noclipSnapshot[part] == nil then
		S.noclipSnapshot[part] = part.CanCollide
		table.insert(S.noclipParts, part)
		part.CanCollide = false
	end
end

local function applyAutoFarmNoClip(char)
	if not S.noclipActive then
		table.clear(S.noclipParts); table.clear(S.noclipSnapshot)
		for _, part in ipairs(char:GetDescendants()) do registerNoClipPart(part) end
		if S.charDescAddedConn then S.charDescAddedConn:Disconnect() end
		S.charDescAddedConn = char.DescendantAdded:Connect(function(desc)
			if S.noclipActive then registerNoClipPart(desc) end
		end)
		S.noclipActive = true
	end
	if not S.noclipConn then
		S.noclipConn = RunService.Stepped:Connect(function()
			if not S.noclipActive then return end
			for i = #S.noclipParts, 1, -1 do
				local part = S.noclipParts[i]
				if part and part.Parent then part.CanCollide = false else table.remove(S.noclipParts, i) end
			end
		end)
	end
end

local function ensureFlightStabilizers(hrp, hum)
	if S.alignAttachment and S.alignAttachment.Parent ~= hrp then clearFlightStabilizers(hrp.Parent) end
	if S.savedPlatformStand == nil then S.savedPlatformStand = hum.PlatformStand end
	hum.PlatformStand = true
	if not S.alignAttachment then
		local att = Instance.new("Attachment"); att.Name = "MM2AutoFarmAtt"; att.Parent = hrp; S.alignAttachment = att
	end
	if not S.alignOrientation then
		local ao = Instance.new("AlignOrientation")
		ao.Name = "MM2AutoFarmAlign"; ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
		ao.Attachment0 = S.alignAttachment; ao.RigidityEnabled = true; ao.MaxTorque = math.huge
		ao.Responsiveness = 200; ao.CFrame = hrp.CFrame; ao.Parent = hrp; S.alignOrientation = ao
	end
	if not S.alignVelocity then
		local lv = Instance.new("LinearVelocity")
		lv.Name = "MM2AutoFarmVel"; lv.Attachment0 = S.alignAttachment
		lv.RelativeTo = Enum.ActuatorRelativeTo.World; lv.MaxForce = math.huge
		lv.VectorVelocity = Vector3.zero; lv.Parent = hrp; S.alignVelocity = lv
	end
end

local function updateFlightStep(hrp, hum, lookPos, velocity)
	ensureFlightStabilizers(hrp, hum)
	if S.alignVelocity then S.alignVelocity.VectorVelocity = velocity end
	if S.alignOrientation then
		local flatTarget = Vector3.new(lookPos.X, hrp.Position.Y, lookPos.Z)
		if (flatTarget - hrp.Position).Magnitude > 0.05 then
			S.alignOrientation.CFrame = CFrame.lookAt(hrp.Position, flatTarget)
		end
	end
	hrp.AssemblyAngularVelocity = Vector3.zero
end

local function beginFlight(char, hum, hrp)
	applyAutoFarmNoClip(char)
	setManualControlsLocked(true)
	ensureFlightStabilizers(hrp, hum)
	disableFlightAnimations(char, hum)
end

local function isCoinAvailable(entry)
	if not entry or not entry.Parent then return false end
	local now = os.clock()
	local exp = S.collectedCoins[entry]
	if exp and now < exp then return false end
	local visual, pos = resolveCoinTarget(entry)
	if not visual or not pos then return false end
	local vExp = S.collectedCoins[visual]
	if vExp and now < vExp then return false end
	if entry:GetAttribute("Collected") == true or visual:GetAttribute("Collected") == true then return false end
	if visual:IsA("BasePart") and visual.Transparency >= 0.98 then return false end
	return true
end

local function findNearestCoin(origin, radiusLimit)
	local container = getCoinContainer(true)
	if not container then return nil, nil end
	local bestCoin, bestPos, bestScore = nil, nil, math.huge
	for _, child in ipairs(container:GetChildren()) do
		if (child.Name == "Coin_Server" or child.Name == "CoinVisual") and isCoinAvailable(child) then
			local visual, pos = resolveCoinTarget(child)
			if visual and pos then
				local dist = (pos - origin).Magnitude
				if not radiusLimit or dist <= radiusLimit then
					local dangerPenalty = isPositionNearMurderer(pos, CONFIG.MurdererEscapeRadius) and 10000 or 0
					local score = dist + dangerPenalty
					if score < bestScore then bestScore = score; bestCoin = child; bestPos = pos end
				end
			end
		end
	end
	return bestCoin, bestPos
end

local function escapeFromMurderer(sessionId, epochAtStart, char, hrp, hum)
	beginFlight(char, hum, hrp)
	setStatusText("Status: ESCAPING MURDERER (<9)!")
	local timer = 0
	local lastScan = os.clock()
	while S.autoFarmEnabled and not S.isClosed and sessionId == S.farmSessionId and epochAtStart == S.roundEpoch and S.avoidMurdererEnabled do
		local now = os.clock()
		if now - lastScan >= 0.1 then lastScan = now; refreshMurdererPositions() end
		local mDist = getClosestMurderer(hrp.Position)
		if mDist >= CONFIG.MurdererSafeRadius or timer > 1.4 or not isAliveCharacter(char) or isBagFull() then break end
		local mPos = S.liveMurdererPositions[1] or hrp.Position
		local away = hrp.Position - mPos
		if S.farmMethod == "Underground" then away = Vector3.new(away.X, 0, away.Z) end
		local dir = (away.Magnitude > 0.05 and away.Unit or Vector3.new(1, 0, 0))
		if S.farmMethod ~= "Underground" then dir = (dir + Vector3.new(0, 0.2, 0)).Unit end
		updateFlightStep(hrp, hum, hrp.Position + dir * 10, dir * CONFIG.EscapeSpeed)
		timer += RunService.Heartbeat:Wait()
	end
	if S.alignVelocity and S.alignVelocity.Parent then S.alignVelocity.VectorVelocity = Vector3.zero end
end

local floorRayParams = RaycastParams.new()
floorRayParams.FilterType = Enum.RaycastFilterType.Exclude
floorRayParams.IgnoreWater = true

local function getFloorY(coinPos, char)
	local ignore = { char }
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then table.insert(ignore, p.Character) end
	end
	if S.cachedCoinContainer then table.insert(ignore, S.cachedCoinContainer) end
	floorRayParams.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(coinPos + Vector3.new(0, 3, 0), Vector3.new(0, -80, 0), floorRayParams)
	return hit and hit.Position.Y or nil
end

local function getUndergroundPos(coinPos, floorY, char, hrp)
	local headTopOffset = 2.6
	local head = char:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		headTopOffset = math.clamp((head.Position.Y + head.Size.Y / 2) - hrp.Position.Y, 1, 4)
	end
	local headTopY = floorY and math.min(coinPos.Y, floorY - CONFIG.UndergroundMargin) or coinPos.Y
	return Vector3.new(coinPos.X, headTopY - headTopOffset, coinPos.Z)
end

local function pokeCoinTouch(char, coinEntry)
	if typeof(firetouchinterest) ~= "function" then return end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	local parts = {}
	local function collect(inst)
		if not inst then return end
		if inst:IsA("BasePart") then table.insert(parts, inst) end
		for _, d in ipairs(inst:GetDescendants()) do
			if d:IsA("BasePart") then table.insert(parts, d) end
		end
	end
	collect(coinEntry)
	if coinEntry.Name == "CoinVisual" and coinEntry.Parent and coinEntry.Parent.Name == "Coin_Server" then
		collect(coinEntry.Parent)
	end
	for _, part in ipairs(parts) do
		pcall(function() firetouchinterest(hrp, part, 0); firetouchinterest(hrp, part, 1) end)
	end
end

local function searchFountainAnchor()
	if S.anchorSearching or S.anchorSearchDone then return end
	S.anchorSearching = true
	task.spawn(function()
		local candidates = {}
		local n = 0
		for _, inst in ipairs(workspace:GetDescendants()) do
			if S.isClosed then break end
			n += 1
			if n % 3000 == 0 then task.wait() end
			if inst:IsA("BasePart") and inst.Material == Enum.Material.Ice and inst.Transparency < 1 then
				local c = inst.Color
				if inst.BrickColor.Name == "Baby blue" or (c.B > c.R + 0.12 and c.B >= c.G - 0.08) then
					table.insert(candidates, inst)
				end
			end
		end
		local mapCenter = nil
		local map = workspace:FindFirstChild("Map")
		if map and map:IsA("Model") then
			local ok, bb = pcall(function() return map:GetBoundingBox() end)
			if ok and bb then mapCenter = bb.Position end
		end
		local best, bestDist = nil, math.huge
		for _, part in ipairs(candidates) do
			local d = mapCenter and (part.Position - mapCenter).Magnitude or 0
			if d < bestDist then bestDist = d; best = part end
		end
		if best then
			local cf, s = best.CFrame, best.Size
			local halfY = math.abs(cf.RightVector.Y) * s.X / 2 + math.abs(cf.UpVector.Y) * s.Y / 2 + math.abs(cf.LookVector.Y) * s.Z / 2
			S.autoAnchorCFrame = CFrame.new(best.Position.X, best.Position.Y + halfY + 3.2, best.Position.Z)
		end
		S.anchorSearchDone = true
		S.anchorSearching = false
	end)
end

local function teleportFarmStep(sessionId, epochAtStart, char, hum, hrp)
	local anchor = S.manualAnchorCFrame or S.autoAnchorCFrame
	if not anchor then
		searchFountainAnchor()
		cleanupFlightState(char)
		setStatusText("Status: Searching fountain... (or press Set Anchor)")
		task.wait(0.3)
		return
	end
	beginFlight(char, hum, hrp)
	local function stillValid()
		return S.autoFarmEnabled and not S.isClosed and sessionId == S.farmSessionId and epochAtStart == S.roundEpoch and isAliveCharacter(char)
	end
	if (hrp.Position - anchor.Position).Magnitude > 3 then
		if not S.teleportReturnCFrame and (hrp.Position - anchor.Position).Magnitude > 40 then
			S.teleportReturnCFrame = hrp.CFrame
		end
		pcall(function() hrp.CFrame = anchor; hrp.AssemblyLinearVelocity = Vector3.zero end)
	end
	while stillValid() and (os.clock() - S.lastTeleportTick) < S.teleportCooldown do
		updateFlightStep(hrp, hum, hrp.Position + hrp.CFrame.LookVector, Vector3.zero)
		RunService.Heartbeat:Wait()
	end
	if not stillValid() or isBagFull() then return end
	local coin, pos = findNearestCoin(S.teleportLastCoinPos or anchor.Position, nil)
	if not coin or not pos then
		S.activeTargetCoin = nil; S.activeTargetPos = nil
		setStatusText("Status: Waiting safe CoinVisual...")
		task.wait(0.15)
		return
	end
	S.activeTargetCoin = coin; S.activeTargetPos = pos
	if isPositionNearMurderer(pos, CONFIG.MurdererEscapeRadius) then
		S.collectedCoins[coin] = os.clock() + 1.0
		task.wait(0.05)
		return
	end
	pcall(function() hrp.CFrame = CFrame.new(pos); hrp.AssemblyLinearVelocity = Vector3.zero end)
	pokeCoinTouch(char, coin)
	local hold = 0
	while stillValid() and hold < CONFIG.TeleportHoldTime do
		updateFlightStep(hrp, hum, pos, Vector3.zero)
		pokeCoinTouch(char, coin)
		hold += RunService.Heartbeat:Wait()
	end
	if stillValid() and hrp.Parent then
		pcall(function() hrp.CFrame = anchor; hrp.AssemblyLinearVelocity = Vector3.zero end)
	end
	S.lastTeleportTick = os.clock()
	S.teleportLastCoinPos = pos
	local exp = os.clock() + CONFIG.CoinBlacklistTTL
	S.collectedCoins[coin] = exp
	local visual = resolveCoinTarget(coin)
	if visual then S.collectedCoins[visual] = exp end
end

local function flyToCoin(sessionId, epochAtStart, coinEntry, underground)
	local char = player.Character
	if not isAliveCharacter(char) then return false end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hum or not hrp then return false end
	local visual, targetPos = resolveCoinTarget(coinEntry)
	if not visual or not targetPos or not isCoinAvailable(coinEntry) then return false end
	S.activeTargetCoin = visual; S.activeTargetPos = targetPos
	beginFlight(char, hum, hrp)
	local floorY = underground and getFloorY(targetPos, char) or nil
	local elapsed, touchTicks = 0, 0
	while S.autoFarmEnabled and not S.isClosed and sessionId == S.farmSessionId and epochAtStart == S.roundEpoch do
		if S.fullBagActionActive or isBagFull() or not canFarmThisRound() or not isAliveCharacter(player.Character) then
			cleanupFlightState(char); return false
		end
		if S.avoidMurdererEnabled and getClosestMurderer(hrp.Position) < CONFIG.MurdererEscapeRadius then
			escapeFromMurderer(sessionId, epochAtStart, char, hrp, hum); return false
		end
		if not isCoinAvailable(coinEntry) then
			if S.alignVelocity and S.alignVelocity.Parent then S.alignVelocity.VectorVelocity = Vector3.zero end
			return true
		end
		local _, updatedPos = resolveCoinTarget(coinEntry)
		targetPos = updatedPos or targetPos
		S.activeTargetCoin = visual; S.activeTargetPos = targetPos
		local flightPos = underground and getUndergroundPos(targetPos, floorY, char, hrp) or targetPos
		local toTarget = flightPos - hrp.Position
		if toTarget.Magnitude <= CONFIG.ArrivalRadius then
			updateFlightStep(hrp, hum, flightPos, toTarget * 6)
			touchTicks += 1
			if underground and touchTicks == 1 then pokeCoinTouch(char, coinEntry) end
			if touchTicks >= 2 or not isCoinAvailable(coinEntry) then
				if S.alignVelocity and S.alignVelocity.Parent then S.alignVelocity.VectorVelocity = Vector3.zero end
				return true
			end
		else
			local spd = math.clamp(S.farmSpeed, CONFIG.FarmSpeedMin, CONFIG.FarmSpeedMax)
			updateFlightStep(hrp, hum, flightPos, toTarget.Unit * spd)
		end
		elapsed += RunService.Heartbeat:Wait()
		if elapsed > CONFIG.CoinTimeout then
			local exp = os.clock() + CONFIG.CoinBlacklistTTL
			S.collectedCoins[coinEntry] = exp
			if visual then S.collectedCoins[visual] = exp end
			if S.alignVelocity and S.alignVelocity.Parent then S.alignVelocity.VectorVelocity = Vector3.zero end
			return false
		end
	end
	cleanupFlightState(char)
	return false
end

local function stopAutoFarm(statusMsg)
	S.autoFarmEnabled = false
	S.activeTargetCoin = nil; S.activeTargetPos = nil
	S.farmRunId += 1; S.farmSessionId += 1
	cleanupFlightState(player.Character)
	if S.teleportReturnCFrame then
		local rc = player.Character
		local rh = rc and rc:FindFirstChild("HumanoidRootPart")
		if rh and isAliveCharacter(rc) then
			pcall(function() rh.CFrame = S.teleportReturnCFrame; rh.AssemblyLinearVelocity = Vector3.zero end)
		end
		S.teleportReturnCFrame = nil
	end
	setSwitchVisual(AutoFarmSwitch, AutoFarmKnob, false)
	setStatusText(statusMsg or "Status: Stopped")
end

local function startAutoFarm()
	if S.autoFarmEnabled or S.isClosed then return end
	S.autoFarmEnabled = true
	S.farmRunId += 1; S.farmSessionId += 1
	local myRun = S.farmRunId
	setSwitchVisual(AutoFarmSwitch, AutoFarmKnob, true)
	syncLiveStateNow(false)
	task.spawn(function()
		local clusterAnchor = nil
		local lastEpochSeen = S.roundEpoch
		while S.autoFarmEnabled and myRun == S.farmRunId and not S.isClosed do
			if S.roundEpoch ~= lastEpochSeen then clusterAnchor = nil; lastEpochSeen = S.roundEpoch end
			if S.fullBagActionActive then cleanupFlightState(player.Character); task.wait(0.1); continue end
			local roundOk, roundReason = canFarmThisRound()
			if not roundOk then cleanupFlightState(player.Character); setStatusText(roundReason); task.wait(0.1); continue end
			if not getCoinContainer(true) then cleanupFlightState(player.Character); setStatusText("Status: Waiting CoinContainer..."); task.wait(0.2); continue end
			if isBagFull() then cleanupFlightState(player.Character); stopAutoFarm("Status: Bag FULL — AutoFarm OFF"); break end
			local char = player.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			local hrp = char and char:FindFirstChild("HumanoidRootPart")
			if not hrp or not hum then cleanupFlightState(char); task.wait(0.1); continue end
			if S.farmMethod == "Teleport" then
				setStatusText(roundReason); teleportFarmStep(S.farmSessionId, S.roundEpoch, char, hum, hrp); continue
			end
			if S.avoidMurdererEnabled and getClosestMurderer(hrp.Position) < CONFIG.MurdererEscapeRadius then
				escapeFromMurderer(S.farmSessionId, S.roundEpoch, char, hrp, hum); task.wait(); continue
			end
			local targetCoin, targetPos = nil, nil
			if clusterAnchor then targetCoin, targetPos = findNearestCoin(clusterAnchor, CONFIG.ClusterRadius) end
			if not targetCoin then clusterAnchor = nil; targetCoin, targetPos = findNearestCoin(hrp.Position, nil) end
			if not targetCoin or not targetPos then
				S.activeTargetCoin = nil; S.activeTargetPos = nil
				cleanupFlightState(char); setStatusText("Status: Waiting safe CoinVisual..."); task.wait(0.15); continue
			end
			S.activeTargetCoin = targetCoin; S.activeTargetPos = targetPos
			setStatusText(roundReason)
			local reached = flyToCoin(S.farmSessionId, S.roundEpoch, targetCoin, S.farmMethod == "Underground")
			if not reached then task.wait(0.03) end
			if reached and S.roundEpoch == lastEpochSeen then
				local exp = os.clock() + CONFIG.CoinBlacklistTTL
				S.collectedCoins[targetCoin] = exp
				local visual = resolveCoinTarget(targetCoin)
				if visual then S.collectedCoins[visual] = exp end
				clusterAnchor = targetPos
			end
		end
		if myRun == S.farmRunId or not S.autoFarmEnabled then cleanupFlightState(player.Character) end
	end)
end

-- === Аккордеон Farm method ===
local function updateMethodUI()
	MethodHeader.Text = ("Farm method: %s  [%s]"):format(S.farmMethod, MethodBody.Visible and "-" or "+")
	for name, b in pairs(MethodButtons) do
		b.BackgroundColor3 = (name == S.farmMethod) and METHOD_ACTIVE_COLOR or METHOD_INACTIVE_COLOR
	end
end

local function setFarmMethod(name)
	if S.farmMethod == name then return end
	local wasRunning = S.autoFarmEnabled
	if wasRunning then stopAutoFarm("Status: Switching method...") end
	S.farmMethod = name
	if name == "Teleport" then
		if not (S.manualAnchorCFrame or S.autoAnchorCFrame) then S.anchorSearchDone = false end
		searchFountainAnchor()
	end
	updateMethodUI()
	if wasRunning then startAutoFarm() end
end

MethodHeader.Activated:Connect(function() playUiSound(ClickSound); MethodBody.Visible = not MethodBody.Visible; updateMethodUI() end)
for name, b in pairs(MethodButtons) do
	b.Activated:Connect(function() playUiSound(ClickSound); setFarmMethod(name) end)
end
SetAnchorBtn.Activated:Connect(function()
	playUiSound(ClickSound)
	local c = player.Character
	local h = c and c:FindFirstChild("HumanoidRootPart")
	if h and isAliveCharacter(c) then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { c }
		local hit = workspace:Raycast(h.Position, Vector3.new(0, -20, 0), params)
		local floorY = hit and hit.Position.Y or (h.Position.Y - 3)
		local pos = Vector3.new(h.Position.X, floorY + 3.2, h.Position.Z)
		local look = h.CFrame.LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		if flat.Magnitude < 0.01 then flat = Vector3.new(0, 0, -1) end
		S.manualAnchorCFrame = CFrame.lookAt(pos, pos + flat.Unit)
		SetAnchorBtn.Text = "Anchor set (manual)"
	end
end)
updateMethodUI()

-- === Shoot Murderer ===
local ShootConfig = {
	ShotCooldown = 0.75, MaxShotDistance = 10000, MinLeadTime = 0.02,
	MaxLeadTime = 0.6, ExtraLead = 0.03, SampleWindow = 0.3, TeleportJump = 100, TeleportSettle = 0.15,
}

local function isMurdererRole(role)
	if type(role) ~= "string" then return false end
	local r = string.lower(role)
	return r == "murderer" or r == "murder" or r == "killer"
end

local function isDeadEntry(entry)
	return type(entry) == "table" and (entry.Dead == true or entry.IsDead == true or entry.Eliminated == true)
end

local function upsertRoundEntry(keyOrPlr, data)
	if type(data) ~= "table" then return end
	local plr, keyName = nil, nil
	if typeof(keyOrPlr) == "Instance" and keyOrPlr:IsA("Player") then plr = keyOrPlr; keyName = keyOrPlr.Name
	elseif type(keyOrPlr) == "number" then
		for _, p in ipairs(Players:GetPlayers()) do if p.UserId == keyOrPlr then plr = p; keyName = p.Name; break end end
	elseif type(keyOrPlr) == "string" then keyName = keyOrPlr; plr = Players:FindFirstChild(keyOrPlr) end
	if not plr and type(data.PlayerName) == "string" then plr = Players:FindFirstChild(data.PlayerName) end
	if plr then keyName = plr.Name end
	if not keyName or keyName == "" then return end
	local ex = S.playerRoundData[keyName] or {}
	for k, v in pairs(data) do ex[k] = v end
	if plr then ex.Player = plr; ex.PlayerName = ex.PlayerName or plr.Name end
	S.playerRoundData[keyName] = ex
end

local function parseRoundPayload(payload)
	if type(payload) ~= "table" then return end
	if payload.Role ~= nil or payload.role ~= nil or payload.Dead ~= nil or payload.PlayerName ~= nil then
		local m = table.clone(payload); if m.Role == nil then m.Role = m.role end
		upsertRoundEntry(m.PlayerName or m.Name or m.UserId, m); return
	end
	for k, v in pairs(payload) do
		if type(v) == "table" then
			local m = table.clone(v); if m.Role == nil then m.Role = m.role end
			upsertRoundEntry(k, m)
		end
	end
end

task.spawn(function()
	local rf = ReplicatedStorage:WaitForChild("Remotes", 15)
	local gf = rf and rf:WaitForChild("Gameplay", 15)
	local ev = gf and gf:WaitForChild("PlayerDataChanged", 15)
	if S.isClosed then return end
	if ev and ev:IsA("RemoteEvent") then
		S.shootDataConn = ev.OnClientEvent:Connect(function(...)
			local args = { ... }
			if #args == 1 and type(args[1]) == "table" then parseRoundPayload(args[1])
			elseif #args >= 2 and type(args[2]) == "table" then
				local m = table.clone(args[2]); if m.Role == nil then m.Role = m.role end
				upsertRoundEntry(args[1], m)
			end
		end)
	end
end)

local function getMurdererChar()
	for name, e in pairs(S.roundRolesCache) do
		if isMurdererRole(e.Role) and not e.Dead then
			local plr = Players:FindFirstChild(name)
			if plr and plr ~= LocalPlayer and isAliveCharacter(plr.Character) then return plr.Character end
		end
	end
	for name, e in pairs(S.playerRoundData) do
		if isMurdererRole(e.Role) and not isDeadEntry(e) then
			local plr = e.Player or Players:FindFirstChild(e.PlayerName or name)
			if plr and plr ~= LocalPlayer and isAliveCharacter(plr.Character) then return plr.Character end
		end
	end
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer and isAliveCharacter(plr.Character) then
			local bp = plr:FindFirstChild("Backpack")
			if plr.Character:FindFirstChild("Knife") or (bp and bp:FindFirstChild("Knife")) then return plr.Character end
		end
	end
	return nil
end

local function getAimPart(mc)
	if not mc then return nil end
	local p = mc:FindFirstChild("LowerTorso") or mc:FindFirstChild("Torso") or mc:FindFirstChild("HumanoidRootPart")
	return (p and p:IsA("BasePart")) and p or nil
end

local function updateAimTrack()
	local part = getAimPart(getMurdererChar())
	if part ~= S.aimPart then S.aimPart = part; table.clear(S.aimSamples) end
	if not part then return end
	local now = os.clock()
	local pos = part.Position
	local last = S.aimSamples[#S.aimSamples]
	if last and (pos - last.pos).Magnitude > ShootConfig.TeleportJump then
		table.clear(S.aimSamples); S.aimTeleportUntil = now + ShootConfig.TeleportSettle
	end
	table.insert(S.aimSamples, { t = now, pos = pos })
	while #S.aimSamples > 2 and (now - S.aimSamples[1].t) > ShootConfig.SampleWindow do
		table.remove(S.aimSamples, 1)
	end
end

local function getAimPosition(part)
	local pos = part.Position
	local now = os.clock()
	if part ~= S.aimPart or now < S.aimTeleportUntil or #S.aimSamples < 2 then return pos end
	local a, b = S.aimSamples[1], S.aimSamples[#S.aimSamples]
	local span = b.t - a.t
	if span < 0.05 or (now - b.t) > 0.2 then return pos end
	local ms = 80
	pcall(function() ms = Stats.Network.ServerStatsItem["Data Ping"]:GetValue() end)
	local lead = math.clamp(math.max(0, ms) / 1000 + ShootConfig.ExtraLead, ShootConfig.MinLeadTime, ShootConfig.MaxLeadTime)
	return pos + ((b.pos - a.pos) / span) * lead
end

local function murdererIsDead()
	for _, e in pairs(S.roundRolesCache) do if isMurdererRole(e.Role) and e.Dead then return true end end
	for _, e in pairs(S.playerRoundData) do if isMurdererRole(e.Role) and isDeadEntry(e) then return true end end
	return false
end

local function ensureGunEquipped()
	local c = LocalPlayer.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	if not c or not h or h.Health <= 0 then return nil end
	local eq = c:FindFirstChild("Gun")
	if eq and eq:IsA("Tool") then return eq end
	local bp = LocalPlayer:FindFirstChild("Backpack")
	local bg = bp and bp:FindFirstChild("Gun")
	if not bg or not bg:IsA("Tool") then return nil end
	h:EquipTool(bg)
	local el = 0
	while el < 0.45 do
		eq = c:FindFirstChild("Gun")
		if eq and eq:IsA("Tool") then return eq end
		el += RunService.Heartbeat:Wait()
	end
	return c:FindFirstChild("Gun")
end

local function shootMurderer()
	if S.shootingBusy then return false end
	local now = os.clock()
	if (now - S.lastShotT) < ShootConfig.ShotCooldown then return false end
	S.shootingBusy = true
	local ok, fired = pcall(function()
		local gun = ensureGunEquipped()
		if not (gun and gun:IsA("Tool")) then return false end
		local rem = gun:FindFirstChild("Shoot", true)
		if not (rem and rem:IsA("RemoteEvent")) then return false end
		local mc = getMurdererChar()
		local lt = getAimPart(mc)
		local root = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
		if not (lt and root and isAliveCharacter(mc)) then return false end
		local orig = lt.Position
		if (orig - root.Position).Magnitude > ShootConfig.MaxShotDistance then return false end
		local tgt = getAimPosition(lt)
		S.lastShotT = os.clock()
		local lookTarget = (tgt - orig).Magnitude > 0.001 and tgt or (orig + Vector3.new(0, 0, -1))
		rem:FireServer(CFrame.lookAt(orig, lookTarget), CFrame.new(tgt))
		return true
	end)
	S.shootingBusy = false
	return ok and fired == true
end

local function setShootEnabled(on)
	if S.isClosed then return end
	S.shootEnabled = on; S.shootRunId += 1
	local myRun = S.shootRunId
	setSwitchVisual(ShootSwitch, ShootKnob, on)
	if not on then
		if S.murdererTrackConn then S.murdererTrackConn:Disconnect(); S.murdererTrackConn = nil end
		table.clear(S.aimSamples)
		return
	end
	if not S.murdererTrackConn then S.murdererTrackConn = RunService.Heartbeat:Connect(updateAimTrack) end
	task.spawn(function()
		while S.shootEnabled and myRun == S.shootRunId and not S.isClosed do
			if isBagFull() and isAliveCharacter(LocalPlayer.Character) and not murdererIsDead() and os.clock() >= S.aimTeleportUntil then
				shootMurderer()
			end
			task.wait(0.1)
		end
	end)
end

ShootSwitch.Activated:Connect(function() playUiSound(ClickSound); setShootEnabled(not S.shootEnabled) end)
AutoFarmSwitch.Activated:Connect(function() playUiSound(ClickSound); if S.autoFarmEnabled then stopAutoFarm("Status: Stopped") else startAutoFarm() end end)
AvoidMurdererSwitch.Activated:Connect(function() playUiSound(ClickSound); S.avoidMurdererEnabled = not S.avoidMurdererEnabled; setSwitchVisual(AvoidMurdererSwitch, AvoidMurdererKnob, S.avoidMurdererEnabled) end)

-- === Сворачивание и ползунки ===
local dragging, dragTarget, dragStart, startPos, pillDragged = false, nil, Vector3.zero, UDim2.new(), false
local slidingSpeed, slidingTeleportSpeed = false, false

MinimizeBtn.Activated:Connect(function()
	if S.isClosed then return end
	dragging = false; dragTarget = nil; playUiSound(ClickSound)
	MiniPill.Position = UDim2.fromScale(0.5, 0.15); Window.Visible = false; MiniPill.Visible = true
end)
MiniPill.Activated:Connect(function()
	if S.isClosed or pillDragged then pillDragged = false; return end
	MiniPill.Visible = false; Window.Visible = true; playUiSound(ClickSound)
end)

local function updateSpeedFromInput(inputPosX)
	FarmPanel.ScrollingEnabled = false
	local alpha = math.clamp((inputPosX - SliderTrack.AbsolutePosition.X) / math.max(1, SliderTrack.AbsoluteSize.X), 0, 1)
	S.farmSpeed = math.clamp(math.floor(CONFIG.FarmSpeedMin + alpha * (CONFIG.FarmSpeedMax - CONFIG.FarmSpeedMin) + 0.5), CONFIG.FarmSpeedMin, CONFIG.FarmSpeedMax)
	SliderFill.Size = UDim2.new((S.farmSpeed - CONFIG.FarmSpeedMin) / (CONFIG.FarmSpeedMax - CONFIG.FarmSpeedMin), 0, 1, 0)
	SpeedHeader.Text = ("Farm Speed: %d studs/s"):format(S.farmSpeed)
end

local function updateTeleportSpeedFromInput(inputPosX)
	FarmPanel.ScrollingEnabled = false
	local alpha = math.clamp((inputPosX - TeleportSliderTrack.AbsolutePosition.X) / math.max(1, TeleportSliderTrack.AbsoluteSize.X), 0, 1)
	local raw = CONFIG.TeleportCooldownMin + alpha * (CONFIG.TeleportCooldownMax - CONFIG.TeleportCooldownMin)
	S.teleportCooldown = math.clamp(math.floor(raw / 0.5 + 0.5) * 0.5, CONFIG.TeleportCooldownMin, CONFIG.TeleportCooldownMax)
	TeleportSliderFill.Size = UDim2.new((S.teleportCooldown - CONFIG.TeleportCooldownMin) / (CONFIG.TeleportCooldownMax - CONFIG.TeleportCooldownMin), 0, 1, 0)
	TeleportSpeedHeader.Text = ("Teleport Cooldown: %.1f s"):format(S.teleportCooldown)
end

SliderTrack.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		slidingSpeed = true; updateSpeedFromInput(input.Position.X)
	end
end)
TeleportSliderTrack.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		slidingTeleportSpeed = true; updateTeleportSpeedFromInput(input.Position.X)
	end
end)

-- === Цикл синхронизации и события ===
local lastPruneTime, lastMurdererScan, lastLiveStateCheck, lastEspRefresh = 0, 0, 0, 0
local LiveSyncConn = RunService.Heartbeat:Connect(function()
	if S.isClosed then return end
	local now = os.clock()
	if now - lastMurdererScan >= CONFIG.MurdererScanInterval then lastMurdererScan = now; refreshMurdererPositions() end
	if now - lastLiveStateCheck >= CONFIG.LiveStateCheckInterval then lastLiveStateCheck = now; syncLiveStateNow(false) end
	if S.espSnowTokenEnabled and (now - lastEspRefresh >= 0.25) then lastEspRefresh = now; refreshSnowTokenEsp() end
	if S.espTracerEnabled then refreshTracerEsp() end
	if now - lastPruneTime >= 0.5 then
		lastPruneTime = now; pruneExpiredRoles(now)
		for inst, exp in pairs(S.collectedCoins) do
			if typeof(inst) ~= "Instance" or not inst.Parent or now >= exp then S.collectedCoins[inst] = nil end
		end
	end
	if S.cachedCoinContainer and not isValidCoinContainer(S.cachedCoinContainer) then
		S.cachedCoinContainer = nil; S.activeCoinContainerRef = nil; S.roundActive = false
		invalidateFarmSession("Status: CoinContainer removed — waiting")
	end
end)

local WorkspaceAddedConn = workspace.DescendantAdded:Connect(function(desc)
	if not S.isClosed and desc.Name == "CoinContainer" then
		bindCoinContainer(desc); syncLiveStateNow(false)
		if S.espSnowTokenEnabled then refreshSnowTokenEsp() end
	end
end)

local InvConn = nil
local invEventInst = InventoryRemotes and InventoryRemotes:FindFirstChild("InventoryDataChanged")
if invEventInst then
	if invEventInst:IsA("BindableEvent") then
		InvConn = invEventInst.Event:Connect(function(_, changedItem) if changedItem == CurrencyName or changedItem == nil then UpdateCurrencyLabels() end end)
	elseif invEventInst:IsA("RemoteEvent") then
		InvConn = invEventInst.OnClientEvent:Connect(function(_, changedItem) if changedItem == CurrencyName or changedItem == nil then UpdateCurrencyLabels() end end)
	end
end

local CoinCollectedConn = CoinCollectedRemote and CoinCollectedRemote:IsA("RemoteEvent")
	and CoinCollectedRemote.OnClientEvent:Connect(function(bagId, currentCoins, maxCoins)
		local prev = S.currentBagCoins
		local nextCoins = tonumber(currentCoins) or prev
		SetBagCount(nextCoins, maxCoins)
		if (nextCoins - prev) > 0 then showCoinToast(nextCoins - prev) end
		if bagId and type(currentCoins) == "number" and type(maxCoins) == "number" and maxCoins > 0 and currentCoins >= maxCoins then
			BagCaption.Text = "FULL!"
			if S.autoFarmEnabled then stopAutoFarm("Status: Bag FULL — AutoFarm OFF") end
		end
	end) or nil

local CoinsStartedConn = CoinsStartedRemote and CoinsStartedRemote:IsA("RemoteEvent")
	and CoinsStartedRemote.OnClientEvent:Connect(function(bagsData)
		resetRoundState(nil, true)
		S.hasReceivedRoleData = true; S.roundActive = true
		if type(bagsData) == "table" then
			for _, info in pairs(bagsData) do
				if type(info) == "table" and type(info.Max) == "number" and info.Max > 0 then S.bagMax = info.Max; break end
			end
		end
		SetBagCount(0, S.bagMax); syncLiveStateNow(false)
	end) or nil

local RespawnConn = player.CharacterAdded:Connect(function(newChar)
	cleanupFlightState(newChar); S.teleportReturnCFrame = nil
	if S.autoFarmEnabled then invalidateFarmSession("Status: Respawned — checking round") end
	syncLiveStateNow(false)
end)

local function isInteractiveDragBlock(inst)
	if not inst then return false end
	local blocks = { SliderTrack, TeleportSliderTrack, ShootSwitch, AutoFarmSwitch, AvoidMurdererSwitch, EspSnowTokenSwitch, CoinTracerSwitch, FarmTabBtn, EspTabBtn, FarmPanel, EspPanel, CloseBtn, MinimizeBtn }
	for _, b in ipairs(blocks) do
		if inst == b or inst:IsDescendantOf(b) then return true end
	end
	return false
end

local function attachDrag(guiObj, target)
	guiObj.InputBegan:Connect(function(input)
		if dragging or S.isClosed then return end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			if target == Window and isInteractiveDragBlock(guiObj) then return end
			dragging = true; dragTarget = target; dragStart = input.Position; startPos = target.Position
			if target == MiniPill then pillDragged = false end
		end
	end)
end

attachDrag(Window, Window)
for _, desc in ipairs(Window:GetDescendants()) do
	if desc:IsA("GuiObject") and not isInteractiveDragBlock(desc) then attachDrag(desc, Window) end
end
attachDrag(MiniPill, MiniPill)

local ChangedConn = UserInputService.InputChanged:Connect(function(input)
	if S.isClosed then return end
	if slidingSpeed and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		updateSpeedFromInput(input.Position.X); return
	end
	if slidingTeleportSpeed and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType.Touch) then
		updateTeleportSpeedFromInput(input.Position.X); return
	end
	if dragging and dragTarget and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType.Touch) then
		local delta = input.Position - dragStart
		if dragTarget == MiniPill and delta.Magnitude > 8 then pillDragged = true end
		dragTarget.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
	end
end)

local EndedConn = UserInputService.InputEnded:Connect(function(input)
	FarmPanel.ScrollingEnabled = true
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging = false; dragTarget = nil; slidingSpeed = false; slidingTeleportSpeed = false
	end
end)

local function shutdown()
	if S.isClosed then return end
	S.isClosed = true; S.autoFarmEnabled = false; dragging = false; dragTarget = nil; slidingSpeed = false
	S.espSnowTokenEnabled = false; S.espTracerEnabled = false
	clearEspHighlights(); clearTracerEsp()
	S.shootEnabled = false; S.shootRunId += 1
	if S.shootDataConn then S.shootDataConn:Disconnect(); S.shootDataConn = nil end
	if S.murdererTrackConn then S.murdererTrackConn:Disconnect(); S.murdererTrackConn = nil end
	S.farmRunId += 1; S.farmSessionId += 1
	cleanupFlightState(player.Character)
	if S.containerRemovingConn then S.containerRemovingConn:Disconnect(); S.containerRemovingConn = nil end
	for _, c in ipairs(roundConnections) do c:Disconnect() end
	table.clear(roundConnections)
	for plr in pairs(playerDynamicConns) do clearPlayerDynamicWatch(plr) end
	if LiveSyncConn then LiveSyncConn:Disconnect() end
	if WorkspaceAddedConn then WorkspaceAddedConn:Disconnect() end
	if InvConn then InvConn:Disconnect() end
	if CoinCollectedConn then CoinCollectedConn:Disconnect() end
	if CoinsStartedConn then CoinsStartedConn:Disconnect() end
	if RespawnConn then RespawnConn:Disconnect() end
	if ChangedConn then ChangedConn:Disconnect() end
	if EndedConn then EndedConn:Disconnect() end
	if ClickSound then ClickSound:Destroy() end
	if MiniPill and MiniPill.Parent then MiniPill:Destroy() end
end

CloseBtn.Activated:Connect(function()
	playUiSound(ClickSound)
	task.delay(0.08, function()
		shutdown()
		if ScreenGui and ScreenGui.Parent then ScreenGui:Destroy() end
	end)
end)
ScreenGui.Destroying:Connect(shutdown)

syncLiveStateNow(false)
selectTab("Farm")
playUiSound(ClickSound)
