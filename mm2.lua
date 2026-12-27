-- Окно Christmas2026 + счётчик Snow Token + счётчик сумки + AutoFarm MM2 + Snow Token ESP + Tracer ESP + Fling Sheriff/Murderer (Orbit)
-- Executor: Delta (Android)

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
local function safeRequire(inst: Instance?)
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

-- === Состояние раунда, ролей и AutoFarm ===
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
	MurdererScanInterval = 0.25,
	LiveStateCheckInterval = 0.35,
	RoleCacheTTL = 90,
	ContainerSearchCooldown = 0.35,
	TeleportCooldown = 2.5,
	TeleportCooldownMin = 0.5,
	TeleportCooldownMax = 10,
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

local farmSpeed = CONFIG.FarmSpeedDefault
local autoFarmEnabled = false
local avoidMurdererEnabled = true
local fullBagActionActive = false
local farmMethod = "Fast" -- Fast | Teleport | Underground
local teleportReturnCFrame: CFrame? = nil

local espSnowTokenEnabled = false
local espTracerEnabled = false

local roundEpoch = 0
local hasReceivedRoleData = false
local roundActive = false
local roundRolesCache: { [string]: { Role: string, Dead: boolean, updatedAt: number } } = {}
local activeCoinContainerRef: Instance? = nil
local lastLiveStateSignature = ""

local farmSessionId = 0
local farmRunId = 0
local collectedCoins: { [Instance]: number } = {}
local cachedCoinContainer: Instance? = nil
local lastContainerSearchTime = 0
local liveMurdererPositions: { Vector3 } = {}
local isClosed = false
local playerRoundData: { [string]: any } = {}

-- Ресурсы активного полёта
local noclipParts: { BasePart } = {}
local noclipSnapshot: { [BasePart]: boolean } = {}
local noclipActive = false
local noclipConn: RBXScriptConnection? = nil
local charDescAddedConn: RBXScriptConnection? = nil
local manualControlsLocked = false
local cachedControls: any = nil
local animDisabled = false
local savedAnimTracks: { { track: AnimationTrack, weight: number, speed: number } } = {}
local animPlayedConn: RBXScriptConnection? = nil
local savedAnimateEnabled: boolean? = nil
local savedPlatformStand: boolean? = nil
local alignOrientation: AlignOrientation? = nil
local alignVelocity: LinearVelocity? = nil
local alignAttachment: Attachment? = nil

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
local function createUiSound(name: string, soundId: string, volume: number): Sound
	local s = Instance.new("Sound")
	s.Name = name
	s.SoundId = soundId
	s.Volume = volume
	s.RollOffMode = Enum.RollOffMode.Linear
	s.Parent = SoundService
	return s
end

local ClickSound = createUiSound("UI_Click", CONFIG.SoundClick, 0.35)

local function playUiSound(sound: Sound?)
	if not sound or isClosed then return end
	pcall(function()
		if not sound.Parent then
			sound.Parent = ScreenGui
		end
		sound.TimePosition = 0
		sound:Play()
	end)
end

-- === Контейнер для уведомлений +1 [SnowToken] ===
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
Window.AnchorPoint = Vector2.new(0.5, 0.5)
Window.Position = UDim2.new(0.5, 0, 0.42, 0)
Window.BackgroundColor3 = Color3.new(1, 1, 1)
Window.BackgroundTransparency = 0
Window.BorderSizePixel = 0
Window.ClipsDescendants = true
Window.Active = false
Window.Parent = ScreenGui
Instance.new("UIScale", Window).Scale = 1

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
WinGradient.Color = ColorSequence.new(
	Color3.fromRGB(210, 238, 255),
	Color3.fromRGB(95, 165, 205)
)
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

local function makeTabButton(name: string, text: string, order: number): TextButton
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
local ProtectionTabBtn = makeTabButton("TabProtection", "Protection", 3)
local FlingTabBtn = makeTabButton("TabFling", "Fling", 4)

-- === Страницы вкладок ===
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

local ProtectionTab = Instance.new("Frame")
ProtectionTab.Name = "ProtectionTab"
ProtectionTab.Position = PagePos
ProtectionTab.Size = PageSize
ProtectionTab.BackgroundTransparency = 1
ProtectionTab.BorderSizePixel = 0
ProtectionTab.Visible = false
ProtectionTab.ZIndex = 3
ProtectionTab.Parent = Window

local FlingTab = Instance.new("Frame")
FlingTab.Name = "FlingTab"
FlingTab.Position = PagePos
FlingTab.Size = PageSize
FlingTab.BackgroundTransparency = 1
FlingTab.BorderSizePixel = 0
FlingTab.Visible = false
FlingTab.ZIndex = 3
FlingTab.Parent = Window

local TAB_ACTIVE_COLOR = Color3.fromRGB(64, 112, 152)
local TAB_INACTIVE_COLOR = Color3.fromRGB(84, 110, 138)
local TABS = {
	Farm = { Button = FarmTabBtn, Page = FarmTab },
	ESP = { Button = EspTabBtn, Page = EspTab },
	Protection = { Button = ProtectionTabBtn, Page = ProtectionTab },
	Fling = { Button = FlingTabBtn, Page = FlingTab },
}

local function selectTab(name: string)
	for tabName, tab in pairs(TABS) do
		local on = (tabName == name)
		tab.Page.Visible = on
		tab.Button.BackgroundColor3 = on and TAB_ACTIVE_COLOR or TAB_INACTIVE_COLOR
	end
	playUiSound(ClickSound)
end

FarmTabBtn.Activated:Connect(function() selectTab("Farm") end)
EspTabBtn.Activated:Connect(function() selectTab("ESP") end)
ProtectionTabBtn.Activated:Connect(function() selectTab("Protection") end)
FlingTabBtn.Activated:Connect(function() selectTab("Fling") end)

local MinimizeBtn = Instance.new("TextButton")
MinimizeBtn.Name = "Minimize"
MinimizeBtn.Size = UDim2.fromScale(0.065, 0.105)
MinimizeBtn.Position = UDim2.fromScale(0.835, 0.03)
MinimizeBtn.BackgroundColor3 = Color3.fromRGB(95, 140, 170)
MinimizeBtn.Text = "-"
MinimizeBtn.AutoLocalize = false
MinimizeBtn.Font = Enum.Font.GothamBold
MinimizeBtn.TextScaled = true
MinimizeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
MinimizeBtn.BorderSizePixel = 0
MinimizeBtn.ZIndex = 12
MinimizeBtn.Parent = Window
Instance.new("UICorner", MinimizeBtn).CornerRadius = UDim.new(0, 12)

local MinStroke = Instance.new("UIStroke")
MinStroke.Color = Color3.fromRGB(36, 56, 78)
MinStroke.Thickness = 2
MinStroke.Parent = MinimizeBtn

local CloseBtn = Instance.new("TextButton")
CloseBtn.Name = "Close"
CloseBtn.Size = UDim2.fromScale(0.065, 0.105)
CloseBtn.Position = UDim2.fromScale(0.912, 0.03)
CloseBtn.BackgroundColor3 = Color3.fromRGB(200, 50, 55)
CloseBtn.Text = "X"
CloseBtn.AutoLocalize = false
CloseBtn.Font = Enum.Font.GothamBold
CloseBtn.TextScaled = true
CloseBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
CloseBtn.BorderSizePixel = 0
CloseBtn.ZIndex = 12
CloseBtn.Parent = Window
Instance.new("UICorner", CloseBtn).CornerRadius = UDim.new(0, 12)

local CloseStroke = Instance.new("UIStroke")
CloseStroke.Color = Color3.fromRGB(68, 22, 24)
CloseStroke.Thickness = 2
CloseStroke.Parent = CloseBtn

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
TitleLabel.Active = true
TitleLabel.ZIndex = 6
TitleLabel.Parent = Window

local TitleStroke = Instance.new("UIStroke")
TitleStroke.Thickness = 2
TitleStroke.Parent = TitleLabel

-- === Счётчик токенов ===
local BalanceLabel: TextLabel? = nil
local TokenIconImage: ImageLabel? = nil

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

	local lStroke = Instance.new("UIStroke")
	lStroke.Thickness = 2
	lStroke.Parent = label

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
		if ClonedTokens:IsA("GuiObject") then
			ClonedTokens.BackgroundColor3 = BAR_COLOR
		end
		ClonedTokens.Visible = true
		ClonedTokens.ZIndex = 4
		ClonedTokens.Parent = FarmTab
		BalanceLabel = ClonedTokens:FindFirstChild("TextLabel", true) :: TextLabel?
		TokenIconImage = ClonedTokens:FindFirstChild("Icon", true) :: ImageLabel?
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

local BagStroke = Instance.new("UIStroke")
BagStroke.Color = Color3.fromRGB(48, 76, 108)
BagStroke.Thickness = 1.8
BagStroke.Parent = BagCounterFrame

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

-- === Панель AutoFarm (ScrollingFrame) ===
local FarmPanel = Instance.new("ScrollingFrame")
FarmPanel.Name = "AutoFarmPanel"
FarmPanel.Position = UDim2.fromScale(0.02, 0.44)
FarmPanel.Size = UDim2.fromScale(0.63, 0.51)
FarmPanel.BackgroundColor3 = BAR_COLOR
FarmPanel.BackgroundTransparency = 0.12
FarmPanel.BorderSizePixel = 0
FarmPanel.ZIndex = 4
FarmPanel.Parent = FarmTab
Instance.new("UICorner", FarmPanel).CornerRadius = UDim.new(0, 12)

local FarmStroke = Instance.new("UIStroke")
FarmStroke.Color = Color3.fromRGB(48, 76, 108)
FarmStroke.Thickness = 1.8
FarmStroke.Parent = FarmPanel
FarmPanel.ScrollBarThickness = 4
FarmPanel.CanvasSize = UDim2.new(0, 0, 0, 0)
FarmPanel.AutomaticCanvasSize = Enum.AutomaticSize.Y
FarmPanel.ScrollingDirection = Enum.ScrollingDirection.Y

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

local function makeSwitchRow(parent: Instance, name: string, labelText: string, order: number, initialOn: boolean)
	local row = Instance.new("Frame")
	row.Name = name .. "Row"
	row.LayoutOrder = order
	row.Size = UDim2.new(1, -16, 0, 32)
	row.BackgroundTransparency = 1
	row.ZIndex = 5
	row.Parent = parent

	local lbl = Instance.new("TextLabel")
	lbl.Name = "Label"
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
	sw.Name = name .. "Switch"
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

	local st = Instance.new("UIStroke")
	st.Color = Color3.fromRGB(48, 76, 108)
	st.Thickness = 1.5
	st.Parent = sw

	local knob = Instance.new("Frame")
	knob.Name = "Knob"
	knob.Size = UDim2.new(0, 18, 0, 18)
	knob.Position = initialOn and SWITCH_KNOB_ON or SWITCH_KNOB_OFF
	knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	knob.BorderSizePixel = 0
	knob.ZIndex = 6
	knob.Parent = sw
	Instance.new("UICorner", knob).CornerRadius = UDim.new(0, 9)

	return row, sw, knob
end

local function setSwitchVisual(sw: TextButton, knob: Frame, on: boolean)
	sw.BackgroundColor3 = on and SWITCH_ON_COLOR or SWITCH_OFF_COLOR
	TweenService:Create(knob, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = on and SWITCH_KNOB_ON or SWITCH_KNOB_OFF,
	}):Play()
end

local function stylePanelButton(btn: TextButton, bg: Color3)
	btn.Font = Enum.Font.GothamBold
	btn.BackgroundColor3 = bg
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 10)
	local st = Instance.new("UIStroke")
	st.Color = Color3.fromRGB(36, 56, 78)
	st.Thickness = 1.5
	st.Parent = btn
	local ts = Instance.new("UIStroke")
	ts.Thickness = 1.5
	ts.Parent = btn
end

-- Тумблер Auto Farm
local _, AutoFarmSwitch, AutoFarmKnob = makeSwitchRow(FarmPanel, "AutoFarm", "Auto Farm", 1, false)

-- Ползунок скорости фарма
local SpeedHeader = Instance.new("TextLabel")
SpeedHeader.Name = "SpeedHeader"
SpeedHeader.LayoutOrder = 2
SpeedHeader.Size = UDim2.new(1, -16, 0, 22)
SpeedHeader.BackgroundTransparency = 1
SpeedHeader.Text = ("Farm Speed: %d studs/s"):format(farmSpeed)
SpeedHeader.AutoLocalize = false
SpeedHeader.Font = Enum.Font.GothamBold
SpeedHeader.TextColor3 = Color3.fromRGB(255, 255, 255)
SpeedHeader.TextScaled = true
SpeedHeader.TextXAlignment = Enum.TextXAlignment.Left
SpeedHeader.ZIndex = 5
SpeedHeader.Parent = FarmPanel
Instance.new("UIStroke", SpeedHeader).Thickness = 1.5

local SliderTrack = Instance.new("Frame")
SliderTrack.Name = "SpeedTrack"
SliderTrack.LayoutOrder = 3
SliderTrack.Size = UDim2.new(1, -18, 0, 22)
SliderTrack.BackgroundColor3 = Color3.fromRGB(54, 82, 110)
SliderTrack.BorderSizePixel = 0
SliderTrack.Active = true
SliderTrack.ZIndex = 5
SliderTrack.Parent = FarmPanel
Instance.new("UICorner", SliderTrack).CornerRadius = UDim.new(0, 8)

local SliderFill = Instance.new("Frame")
SliderFill.Name = "Fill"
SliderFill.Size = UDim2.new((farmSpeed - CONFIG.FarmSpeedMin) / (CONFIG.FarmSpeedMax - CONFIG.FarmSpeedMin), 0, 1, 0)
SliderFill.BackgroundColor3 = Color3.fromRGB(130, 206, 255)
SliderFill.BorderSizePixel = 0
SliderFill.ZIndex = 6
SliderFill.Parent = SliderTrack
Instance.new("UICorner", SliderFill).CornerRadius = UDim.new(0, 8)

-- Тумблер Avoid Murderer
local _, AvoidMurdererSwitch, AvoidMurdererKnob = makeSwitchRow(FarmPanel, "AvoidMurderer", "Avoid Murderer", 4, true)

local StatusLabel = Instance.new("TextLabel")
StatusLabel.Name = "StatusLabel"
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
Instance.new("UIStroke", StatusLabel).Thickness = 1.5

-- Тумблер Shoot Murderer (bag full)
local _, ShootSwitch, ShootKnob = makeSwitchRow(FarmPanel, "ShootMurderer", "Shoot Murderer (bag full)", 6, false)

-- Тумблер Kill all (full bag)
local _, KillAllSwitch, KillAllKnob = makeSwitchRow(FarmPanel, "KillAllFullBag", "Kill all (full bag)", 6.5, false)

-- === Аккордеон "Farm method" ===
local METHOD_ACTIVE_COLOR = Color3.fromRGB(58, 158, 108)
local METHOD_INACTIVE_COLOR = Color3.fromRGB(84, 110, 138)

local MethodHeader = Instance.new("TextButton")
MethodHeader.Name = "FarmMethodHeader"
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
MethodBody.Name = "FarmMethodBody"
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
local MethodButtons: { [string]: TextButton } = {}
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
SetAnchorBtn.Name = "SetAnchor"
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

local slidingTeleportSpeed = false
local teleportCooldown = CONFIG.TeleportCooldown

local TeleportSpeedHeader = Instance.new("TextLabel")
TeleportSpeedHeader.Name = "TeleportSpeedHeader"
TeleportSpeedHeader.Position = UDim2.new(0, 0, 0, 138)
TeleportSpeedHeader.Size = UDim2.new(1, 0, 0, 22)
TeleportSpeedHeader.BackgroundTransparency = 1
TeleportSpeedHeader.Text = ("Teleport Cooldown: %.1f s"):format(teleportCooldown)
TeleportSpeedHeader.AutoLocalize = false
TeleportSpeedHeader.Font = Enum.Font.GothamBold
TeleportSpeedHeader.TextColor3 = Color3.fromRGB(255, 255, 255)
TeleportSpeedHeader.TextScaled = true
TeleportSpeedHeader.TextXAlignment = Enum.TextXAlignment.Left
TeleportSpeedHeader.ZIndex = 6
TeleportSpeedHeader.Parent = MethodBody
Instance.new("UIStroke", TeleportSpeedHeader).Thickness = 1.5

local TeleportSliderTrack = Instance.new("Frame")
TeleportSliderTrack.Name = "TeleportSpeedTrack"
TeleportSliderTrack.Position = UDim2.new(0, 0, 0, 164)
TeleportSliderTrack.Size = UDim2.new(1, -4, 0, 22)
TeleportSliderTrack.BackgroundColor3 = Color3.fromRGB(54, 82, 110)
TeleportSliderTrack.BorderSizePixel = 0
TeleportSliderTrack.Active = true
TeleportSliderTrack.ZIndex = 6
TeleportSliderTrack.Parent = MethodBody
Instance.new("UICorner", TeleportSliderTrack).CornerRadius = UDim.new(0, 8)

local TeleportSliderFill = Instance.new("Frame")
TeleportSliderFill.Name = "Fill"
TeleportSliderFill.Size = UDim2.new((teleportCooldown - CONFIG.TeleportCooldownMin) / (CONFIG.TeleportCooldownMax - CONFIG.TeleportCooldownMin), 0, 1, 0)
TeleportSliderFill.BackgroundColor3 = Color3.fromRGB(130, 206, 255)
TeleportSliderFill.BorderSizePixel = 0
TeleportSliderFill.ZIndex = 7
TeleportSliderFill.Parent = TeleportSliderTrack
Instance.new("UICorner", TeleportSliderFill).CornerRadius = UDim.new(0, 8)

local function updateTeleportSpeedFromInput(inputPosX: number)
	FarmPanel.ScrollingEnabled = false
	local absPos = TeleportSliderTrack.AbsolutePosition.X
	local absSize = math.max(1, TeleportSliderTrack.AbsoluteSize.X)
	local alpha = math.clamp((inputPosX - absPos) / absSize, 0, 1)
	local raw = CONFIG.TeleportCooldownMin + alpha * (CONFIG.TeleportCooldownMax - CONFIG.TeleportCooldownMin)
	teleportCooldown = math.clamp(math.floor(raw / 0.5 + 0.5) * 0.5, CONFIG.TeleportCooldownMin, CONFIG.TeleportCooldownMax)
	TeleportSliderFill.Size = UDim2.new((teleportCooldown - CONFIG.TeleportCooldownMin) / (CONFIG.TeleportCooldownMax - CONFIG.TeleportCooldownMin), 0, 1, 0)
	TeleportSpeedHeader.Text = ("Teleport Cooldown: %.1f s"):format(teleportCooldown)
end

TeleportSliderTrack.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		slidingTeleportSpeed = true
		updateTeleportSpeedFromInput(input.Position.X)
	end
end)

-- === Правый блок (Farm) ===
local ShowcasePanel = Instance.new("Frame")
ShowcasePanel.Name = "GingersprayPanel"
ShowcasePanel.Size = UDim2.fromScale(0.31, 0.80)
ShowcasePanel.Position = UDim2.fromScale(0.67, 0.15)
ShowcasePanel.BackgroundColor3 = BAR_COLOR
ShowcasePanel.BackgroundTransparency = 0.12
ShowcasePanel.BorderSizePixel = 0
ShowcasePanel.ZIndex = 4
ShowcasePanel.Parent = FarmTab
Instance.new("UICorner", ShowcasePanel).CornerRadius = UDim.new(0, 12)

local ShowcaseStroke = Instance.new("UIStroke")
ShowcaseStroke.Color = Color3.fromRGB(48, 76, 108)
ShowcaseStroke.Thickness = 1.8
ShowcaseStroke.Parent = ShowcasePanel

local ShowcaseTitle = Instance.new("TextLabel")
ShowcaseTitle.Name = "Title"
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
Instance.new("UIStroke", ShowcaseTitle).Thickness = 2

local GingersprayImage = Instance.new("ImageLabel")
GingersprayImage.Name = "ItemImage"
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
GoalRow.Name = "GoalRow"
GoalRow.Size = UDim2.fromScale(0.9, 0.16)
GoalRow.Position = UDim2.fromScale(0.05, 0.78)
GoalRow.BackgroundColor3 = Color3.fromRGB(82, 114, 146)
GoalRow.BackgroundTransparency = 0.25
GoalRow.BorderSizePixel = 0
GoalRow.ZIndex = 5
GoalRow.Parent = ShowcasePanel
Instance.new("UICorner", GoalRow).CornerRadius = UDim.new(0, 10)

local GoalText = Instance.new("TextLabel")
GoalText.Name = "GoalText"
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
Instance.new("UIStroke", GoalText).Thickness = 1.5

local GoalTokenIcon = Instance.new("ImageLabel")
GoalTokenIcon.Name = "SnowTokenIcon"
GoalTokenIcon.Size = UDim2.fromScale(0.16, 0.75)
GoalTokenIcon.Position = UDim2.fromScale(0.82, 0.125)
GoalTokenIcon.BackgroundTransparency = 1
GoalTokenIcon.Image = CONFIG.FallbackSnowTokenIcon
GoalTokenIcon.ScaleType = Enum.ScaleType.Fit
GoalTokenIcon.ZIndex = 6
GoalTokenIcon.Parent = GoalRow

-- === Страница вкладки ESP ===
local EspPanel = Instance.new("Frame")
EspPanel.Name = "EspPanel"
EspPanel.Position = UDim2.fromScale(0.02, 0.15)
EspPanel.Size = UDim2.fromScale(0.96, 0.80)
EspPanel.BackgroundColor3 = BAR_COLOR
EspPanel.BackgroundTransparency = 0.12
EspPanel.BorderSizePixel = 0
EspPanel.ZIndex = 4
EspPanel.Parent = EspTab
Instance.new("UICorner", EspPanel).CornerRadius = UDim.new(0, 12)

local EspStroke = Instance.new("UIStroke")
EspStroke.Color = Color3.fromRGB(48, 76, 108)
EspStroke.Thickness = 1.8
EspStroke.Parent = EspPanel

local EspPad = Instance.new("UIPadding")
EspPad.PaddingTop = UDim.new(0, 12)
EspPad.PaddingBottom = UDim.new(0, 12)
EspPad.PaddingLeft = UDim.new(0, 12)
EspPad.PaddingRight = UDim.new(0, 12)
EspPad.Parent = EspPanel

local EspList = Instance.new("UIListLayout")
EspList.FillDirection = Enum.FillDirection.Vertical
EspList.HorizontalAlignment = Enum.HorizontalAlignment.Center
EspList.SortOrder = Enum.SortOrder.LayoutOrder
EspList.Padding = UDim.new(0, 10)
EspList.Parent = EspPanel

local EspTitle = Instance.new("TextLabel")
EspTitle.Name = "EspTitle"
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
Instance.new("UIStroke", EspTitle).Thickness = 2

local _, EspSnowTokenSwitch, EspSnowTokenKnob = makeSwitchRow(EspPanel, "EspSnowToken", "Snow Token ESP", 2, false)
local _, CoinTracerSwitch, CoinTracerKnob = makeSwitchRow(EspPanel, "CoinTracerESP", "Tracer ESP", 3, false)

-- === Страница вкладки Protection ===
local ProtectionPanel = Instance.new("Frame")
ProtectionPanel.Name = "ProtectionPanel"
ProtectionPanel.Position = UDim2.fromScale(0.02, 0.15)
ProtectionPanel.Size = UDim2.fromScale(0.96, 0.80)
ProtectionPanel.BackgroundColor3 = BAR_COLOR
ProtectionPanel.BackgroundTransparency = 0.12
ProtectionPanel.BorderSizePixel = 0
ProtectionPanel.ZIndex = 4
ProtectionPanel.Parent = ProtectionTab
Instance.new("UICorner", ProtectionPanel).CornerRadius = UDim.new(0, 12)

local ProtectionStroke = Instance.new("UIStroke")
ProtectionStroke.Color = Color3.fromRGB(48, 76, 108)
ProtectionStroke.Thickness = 1.8
ProtectionStroke.Parent = ProtectionPanel

local ProtectionPad = Instance.new("UIPadding")
ProtectionPad.PaddingTop = UDim.new(0, 12)
ProtectionPad.PaddingBottom = UDim.new(0, 12)
ProtectionPad.PaddingLeft = UDim.new(0, 12)
ProtectionPad.PaddingRight = UDim.new(0, 12)
ProtectionPad.Parent = ProtectionPanel

local ProtectionList = Instance.new("UIListLayout")
ProtectionList.FillDirection = Enum.FillDirection.Vertical
ProtectionList.HorizontalAlignment = Enum.HorizontalAlignment.Center
ProtectionList.SortOrder = Enum.SortOrder.LayoutOrder
ProtectionList.Padding = UDim.new(0, 10)
ProtectionList.Parent = ProtectionPanel

local ProtectionTitle = Instance.new("TextLabel")
ProtectionTitle.Name = "ProtectionTitle"
ProtectionTitle.LayoutOrder = 1
ProtectionTitle.Size = UDim2.new(1, 0, 0, 32)
ProtectionTitle.BackgroundTransparency = 1
ProtectionTitle.Text = "Protection Settings"
ProtectionTitle.AutoLocalize = false
ProtectionTitle.Font = Enum.Font.GothamBold
ProtectionTitle.TextColor3 = Color3.fromRGB(255, 255, 255)
ProtectionTitle.TextScaled = true
ProtectionTitle.TextXAlignment = Enum.TextXAlignment.Left
ProtectionTitle.ZIndex = 5
ProtectionTitle.Parent = ProtectionPanel
Instance.new("UIStroke", ProtectionTitle).Thickness = 2

local _, AntiFlingSwitch, AntiFlingKnob = makeSwitchRow(ProtectionPanel, "AntiFling", "Anti-Fling", 2, true)

-- === Страница вкладки Fling ===
local FlingPanel = Instance.new("Frame")
FlingPanel.Name = "FlingPanel"
FlingPanel.Position = UDim2.fromScale(0.02, 0.15)
FlingPanel.Size = UDim2.fromScale(0.96, 0.80)
FlingPanel.BackgroundColor3 = BAR_COLOR
FlingPanel.BackgroundTransparency = 0.12
FlingPanel.BorderSizePixel = 0
FlingPanel.ZIndex = 4
FlingPanel.Parent = FlingTab
Instance.new("UICorner", FlingPanel).CornerRadius = UDim.new(0, 12)

local FlingStroke = Instance.new("UIStroke")
FlingStroke.Color = Color3.fromRGB(48, 76, 108)
FlingStroke.Thickness = 1.8
FlingStroke.Parent = FlingPanel

local FlingPad = Instance.new("UIPadding")
FlingPad.PaddingTop = UDim.new(0, 12)
FlingPad.PaddingBottom = UDim.new(0, 12)
FlingPad.PaddingLeft = UDim.new(0, 12)
FlingPad.PaddingRight = UDim.new(0, 12)
FlingPad.Parent = FlingPanel

local FlingList = Instance.new("UIListLayout")
FlingList.FillDirection = Enum.FillDirection.Vertical
FlingList.HorizontalAlignment = Enum.HorizontalAlignment.Center
FlingList.SortOrder = Enum.SortOrder.LayoutOrder
FlingList.Padding = UDim.new(0, 12)
FlingList.Parent = FlingPanel

local FlingTitle = Instance.new("TextLabel")
FlingTitle.Name = "FlingTitle"
FlingTitle.LayoutOrder = 1
FlingTitle.Size = UDim2.new(1, 0, 0, 32)
FlingTitle.BackgroundTransparency = 1
FlingTitle.Text = "Fling Settings"
FlingTitle.AutoLocalize = false
FlingTitle.Font = Enum.Font.GothamBold
FlingTitle.TextColor3 = Color3.fromRGB(255, 255, 255)
FlingTitle.TextScaled = true
FlingTitle.TextXAlignment = Enum.TextXAlignment.Left
FlingTitle.ZIndex = 5
FlingTitle.Parent = FlingPanel
Instance.new("UIStroke", FlingTitle).Thickness = 2

local function makeRectFlingButton(name: string, text: string, order: number, bg: Color3): TextButton
	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.LayoutOrder = order
	btn.Size = UDim2.new(1, 0, 0, 46)
	btn.Text = text
	btn.AutoLocalize = false
	btn.TextColor3 = Color3.fromRGB(255, 255, 255)
	btn.TextScaled = true
	btn.AutoButtonColor = false
	btn.BorderSizePixel = 0
	btn.ZIndex = 5
	btn.Parent = FlingPanel
	btn.Font = Enum.Font.GothamBold
	btn.BackgroundColor3 = bg
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
	local st = Instance.new("UIStroke")
	st.Color = Color3.fromRGB(36, 56, 78)
	st.Thickness = 1.8
	st.Parent = btn
	local ts = Instance.new("UIStroke")
	ts.Thickness = 1.5
	ts.Parent = btn
	return btn
end

local FlingSheriffBtn = makeRectFlingButton("FlingSheriffBtn", "Fling Sheriff", 2, Color3.fromRGB(64, 112, 152))
local FlingMurdererBtn = makeRectFlingButton("FlingMurdererBtn", "Fling Murderer", 3, Color3.fromRGB(165, 62, 68))

local FlingStatusLabel = Instance.new("TextLabel")
FlingStatusLabel.Name = "FlingStatusLabel"
FlingStatusLabel.LayoutOrder = 4
FlingStatusLabel.Size = UDim2.new(1, 0, 0, 30)
FlingStatusLabel.BackgroundTransparency = 1
FlingStatusLabel.Text = "Fling Status: Idle"
FlingStatusLabel.AutoLocalize = false
FlingStatusLabel.Font = Enum.Font.GothamBold
FlingStatusLabel.TextColor3 = Color3.fromRGB(235, 248, 255)
FlingStatusLabel.TextScaled = true
FlingStatusLabel.TextXAlignment = Enum.TextXAlignment.Left
FlingStatusLabel.ZIndex = 5
FlingStatusLabel.Parent = FlingPanel
Instance.new("UIStroke", FlingStatusLabel).Thickness = 1.5

-- === Компактная плашка для возврата GUI ===
local MiniPill = Instance.new("TextButton")
MiniPill.Name = "MiniPill"
MiniPill.AnchorPoint = Vector2.new(0.5, 0.5)
MiniPill.Size = UDim2.fromOffset(220, 42)
MiniPill.Position = UDim2.fromScale(0.5, 0.15)
MiniPill.BackgroundColor3 = Color3.fromRGB(95, 165, 205)
MiniPill.BackgroundTransparency = 0
MiniPill.Text = "Рождество Hub"
MiniPill.AutoLocalize = false
MiniPill.Font = Enum.Font.GothamBold
MiniPill.TextColor3 = Color3.fromRGB(255, 255, 255)
MiniPill.TextScaled = true
MiniPill.BorderSizePixel = 0
MiniPill.Visible = false
MiniPill.Active = true
MiniPill.ZIndex = 12
MiniPill.Parent = ScreenGui
Instance.new("UICorner", MiniPill).CornerRadius = UDim.new(0, 21)

local PillStroke = Instance.new("UIStroke")
PillStroke.Color = Color3.fromRGB(48, 76, 108)
PillStroke.Thickness = 2
PillStroke.Parent = MiniPill

local function setStatusText(text: string)
	if not isClosed and StatusLabel and StatusLabel.Parent then
		StatusLabel.Text = text
	end
end

local function setFlingStatusText(text: string)
	if not isClosed and FlingStatusLabel and FlingStatusLabel.Parent then
		FlingStatusLabel.Text = text
	end
end

local function startMM2Logic()

local resolvedSnowTokenImg = ""

local function UpdateCurrencyIcons()
	local ok, info = pcall(function()
		return ItemService and ItemService:GetDisplayInfo(CurrencyName, "Materials")
	end)
	local img = (ok and info and info.Image) or nil
	if not img and DatabaseSync and DatabaseSync.Materials and DatabaseSync.Materials[CurrencyName] then
		img = DatabaseSync.Materials[CurrencyName].Image
	end
	if img and img ~= "" then
		resolvedSnowTokenImg = img
		if TokenIconImage and TokenIconImage:IsA("ImageLabel") then TokenIconImage.Image = img end
		BagSnowIcon.Image = img
		GoalTokenIcon.Image = img
	elseif OrigBagIconImage ~= "" then
		resolvedSnowTokenImg = OrigBagIconImage
		BagSnowIcon.Image = OrigBagIconImage
		GoalTokenIcon.Image = OrigBagIconImage
	else
		GoalTokenIcon.Image = CONFIG.FallbackSnowTokenIcon
	end
end

local function getProfileCoinsCount(): number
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

local function showCoinToast(delta: number)
	if delta <= 0 or isClosed or not ToastHolder.Parent then return end
	local iconImg = (BagSnowIcon.Image ~= "" and BagSnowIcon.Image)
		or (resolvedSnowTokenImg ~= "" and resolvedSnowTokenImg)
		or (OrigBagIconImage ~= "" and OrigBagIconImage)
		or CONFIG.FallbackSnowTokenIcon

	local toast = Instance.new("Frame")
	toast.Name = "CoinToast"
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
	label.AutoLocalize = false
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(255, 255, 255)
	label.ZIndex = 22
	label.Parent = toast
	Instance.new("UIStroke", label).Thickness = 1.5

	local icon = Instance.new("ImageLabel")
	icon.Size = UDim2.new(0, 24, 0, 24)
	icon.BackgroundTransparency = 1
	icon.ScaleType = Enum.ScaleType.Fit
	icon.Image = iconImg
	icon.ZIndex = 22
	icon.Parent = toast

	task.spawn(function()
		task.wait(0.9)
		if isClosed or not toast.Parent then return end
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

local bagMax: number? = nil
local currentBagCoins = 0

local function isBagStrictlyFull(): boolean
	return type(bagMax) == "number" and bagMax > 0 and currentBagCoins >= bagMax
end

local function isBagFull(): boolean
	if fullBagActionActive then return true end
	return isBagStrictlyFull()
end

local function SetBagCount(amount, maxAmount)
	local numMax = tonumber(maxAmount)
	if numMax and numMax > 0 then bagMax = numMax end
	currentBagCoins = math.max(0, tonumber(amount) or 0)
	if bagMax and bagMax > 0 then
		BagCountLabel.Text = tostring(currentBagCoins) .. "/" .. tostring(bagMax)
	else
		BagCountLabel.Text = tostring(currentBagCoins)
	end
	if bagMax and bagMax > 0 and currentBagCoins < bagMax and BagCaption.Text == "FULL!" then
		BagCaption.Text = "В сумке"
	end
end

-- === Анимации полёта ===
local function isToolEquipOrUseTrack(track: AnimationTrack?): boolean
	if not track then return false end
	local prio = track.Priority
	if prio == Enum.AnimationPriority.Action or prio == Enum.AnimationPriority.Action2 or prio == Enum.AnimationPriority.Action3 or prio == Enum.AnimationPriority.Action4 then
		local name = string.lower((track.Animation and track.Animation.Name) or track.Name or "")
		if name == "" or string.find(name, "tool", 1, true) or string.find(name, "equip", 1, true) or string.find(name, "hold", 1, true) then
			return true
		end
	end
	local char = player.Character
	if char then
		local equippedTool = char:FindFirstChildOfClass("Tool")
		if equippedTool then
			local name = string.lower((track.Animation and track.Animation.Name) or track.Name or "")
			if string.find(name, "tool", 1, true) or string.find(name, "equip", 1, true) then
				return true
			end
		end
	end
	return false
end

local function stopNonToolAnimationTracks(animator: Animator)
	for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
		if not isToolEquipOrUseTrack(track) then
			local alreadySaved = false
			for _, entry in ipairs(savedAnimTracks) do
				if entry.track == track then alreadySaved = true; break end
			end
			if not alreadySaved then
				table.insert(savedAnimTracks, { track = track, weight = track.WeightTarget, speed = track.Speed })
			end
			pcall(function() track:Stop(0.02) end)
		end
	end
end

local function disableFlightAnimations(char: Model, hum: Humanoid)
	if animDisabled then return end
	table.clear(savedAnimTracks)
	local animate = char:FindFirstChild("Animate")
	if animate and animate:IsA("LocalScript") then
		savedAnimateEnabled = animate.Enabled
		animate.Enabled = false
	end
	local animator = hum:FindFirstChildOfClass("Animator")
	if animator then
		stopNonToolAnimationTracks(animator)
		if animPlayedConn then animPlayedConn:Disconnect() end
		animPlayedConn = animator.AnimationPlayed:Connect(function(track)
			if not animDisabled or isClosed then return end
			if not isToolEquipOrUseTrack(track) then pcall(function() track:Stop(0) end) end
		end)
	end
	animDisabled = true
end

local function restoreFlightAnimations(char: Model?)
	if animPlayedConn then animPlayedConn:Disconnect(); animPlayedConn = nil end
	if not animDisabled then return end
	local c = char or player.Character
	local hum = c and c:FindFirstChildOfClass("Humanoid")
	local animator = hum and hum:FindFirstChildOfClass("Animator")
	if animator then
		for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
			if not isToolEquipOrUseTrack(track) then pcall(function() track:Stop(0.05) end) end
		end
	end
	for _, entry in ipairs(savedAnimTracks) do
		local track = entry.track
		if track then
			pcall(function() track:Play(0.08, entry.weight > 0 and entry.weight or 1, entry.speed > 0 and entry.speed or 1) end)
		end
	end
	table.clear(savedAnimTracks)
	if c then
		local animate = c:FindFirstChild("Animate")
		if animate and animate:IsA("LocalScript") and savedAnimateEnabled ~= nil then
			pcall(function() animate.Enabled = savedAnimateEnabled end)
		end
	end
	savedAnimateEnabled = nil
	animDisabled = false
end

local function restoreAutoFarmNoClip()
	if charDescAddedConn then charDescAddedConn:Disconnect(); charDescAddedConn = nil end
	if noclipConn then noclipConn:Disconnect(); noclipConn = nil end
	for part, prevCollide in pairs(noclipSnapshot) do
		if typeof(part) == "Instance" and part:IsA("BasePart") and part.Parent then
			pcall(function() part.CanCollide = prevCollide end)
		end
	end
	table.clear(noclipSnapshot)
	table.clear(noclipParts)
	noclipActive = false
end

local function clearFlightStabilizers(char: Model?)
	if alignVelocity then pcall(function() alignVelocity:Destroy() end); alignVelocity = nil end
	if alignOrientation then pcall(function() alignOrientation:Destroy() end); alignOrientation = nil end
	if alignAttachment then pcall(function() alignAttachment:Destroy() end); alignAttachment = nil end
	local c = char or player.Character
	local hum = c and c:FindFirstChildOfClass("Humanoid")
	if hum and savedPlatformStand ~= nil then
		pcall(function() hum.PlatformStand = savedPlatformStand end)
		savedPlatformStand = nil
	end
end

local function getPlayerControls()
	if cachedControls then return cachedControls end
	local ps = player:FindFirstChild("PlayerScripts")
	local pm = ps and ps:FindFirstChild("PlayerModule")
	if not pm then return nil end
	local ok, mod = pcall(require, pm)
	if ok and mod and type(mod.GetControls) == "function" then
		local okC, ctrl = pcall(mod.GetControls, mod)
		if okC and ctrl then cachedControls = ctrl; return ctrl end
	end
	return nil
end

local function setManualControlsLocked(locked: boolean)
	if locked == manualControlsLocked then return end
	manualControlsLocked = locked
	local controls = getPlayerControls()
	if controls then
		pcall(function()
			if locked then controls:Disable() else controls:Enable() end
		end)
	end
end

local function cleanupFlightState(char: Model?)
	restoreAutoFarmNoClip()
	clearFlightStabilizers(char)
	restoreFlightAnimations(char)
	setManualControlsLocked(false)
end

-- === CoinContainer ===
local containerRemovingConn: RBXScriptConnection? = nil

local function isValidCoinContainer(inst: Instance?): boolean
	return inst ~= nil and inst.Parent ~= nil and inst.Name == "CoinContainer" and inst:IsDescendantOf(workspace)
end

local function invalidateFarmSession(reasonText: string?)
	farmSessionId += 1
	teleportReturnCFrame = nil
	cleanupFlightState(player.Character)
	if reasonText then setStatusText(reasonText) end
end

local function bindCoinContainer(cc: Instance)
	if isClosed then return end
	if activeCoinContainerRef == cc and cachedCoinContainer == cc then return end
	if containerRemovingConn then containerRemovingConn:Disconnect(); containerRemovingConn = nil end
	activeCoinContainerRef = cc
	cachedCoinContainer = cc
	roundEpoch += 1
	roundActive = true
	table.clear(collectedCoins)
	containerRemovingConn = cc.AncestryChanged:Connect(function(_, parent)
		if not parent and cachedCoinContainer == cc then
			cachedCoinContainer = nil
			activeCoinContainerRef = nil
			roundActive = false
			invalidateFarmSession("Status: CoinContainer removed — waiting")
		end
	end)
end

local function getCoinContainer(allowSearch: boolean?): Instance?
	if isValidCoinContainer(cachedCoinContainer) then return cachedCoinContainer end
	cachedCoinContainer = nil
	if allowSearch == false then return nil end
	local now = os.clock()
	if now - lastContainerSearchTime < CONFIG.ContainerSearchCooldown then return nil end
	lastContainerSearchTime = now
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

-- === Раунд и роли ===
local roundConnections: { RBXScriptConnection } = {}
local playerDynamicConns: { [Player]: { RBXScriptConnection } } = {}

local function trackRoundConn(conn: RBXScriptConnection?)
	if conn then table.insert(roundConnections, conn) end
	return conn
end

local function isAliveCharacter(char: Model?): boolean
	if not char or not char.Parent then return false end
	if char:GetAttribute("Dead") == true then return false end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then return false end
	if hum:GetState() == Enum.HumanoidStateType.Dead then return false end
	return (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")) ~= nil
end

local function resetRoundState(reasonText: string?, keepAutoFarm: boolean?)
	roundEpoch += 1
	roundActive = false
	hasReceivedRoleData = false
	lastLiveStateSignature = ""
	fullBagActionActive = false
	teleportReturnCFrame = nil
	table.clear(roundRolesCache)
	if reasonText then table.clear(playerRoundData) end
	table.clear(collectedCoins)
	table.clear(liveMurdererPositions)
	cachedCoinContainer = nil
	activeCoinContainerRef = nil
	if containerRemovingConn then containerRemovingConn:Disconnect(); containerRemovingConn = nil end
	bagMax = nil
	currentBagCoins = 0
	BagCaption.Text = "В сумке"
	BagCountLabel.Text = "0"
	farmSessionId += 1
	cleanupFlightState(player.Character)
	if reasonText and autoFarmEnabled and keepAutoFarm then setStatusText(reasonText) end
end

local function pruneExpiredRoles(now: number)
	for plrName, entry in pairs(roundRolesCache) do
		if (now - entry.updatedAt) > CONFIG.RoleCacheTTL then roundRolesCache[plrName] = nil end
	end
end

local function setCachedPlayerRole(plrName: string, role: string?, dead: boolean?)
	if type(plrName) ~= "string" or plrName == "" then return end
	local now = os.clock()
	local prev = roundRolesCache[plrName]
	local nextRole = (type(role) == "string" and role ~= "") and role or (prev and prev.Role or "")
	local nextDead = (dead ~= nil) and (dead == true) or (prev ~= nil and prev.Dead == true)
	if nextRole == "" and not nextDead then roundRolesCache[plrName] = nil; return end
	roundRolesCache[plrName] = { Role = nextRole, Dead = nextDead, updatedAt = now }
end

local function resolvePlayerNameFromKey(key: any, val: any): string?
	if typeof(key) == "Instance" and key:IsA("Player") then return key.Name end
	if type(key) == "string" then
		local byName = Players:FindFirstChild(key)
		if byName then return byName.Name end
		local uid = tonumber(key)
		if uid then
			for _, p in ipairs(Players:GetPlayers()) do if p.UserId == uid then return p.Name end end
		end
		return key
	end
	if type(key) == "number" then
		for _, p in ipairs(Players:GetPlayers()) do if p.UserId == key then return p.Name end end
	end
	if type(val) == "table" then
		if type(val.Name) == "string" then return val.Name end
		if type(val.PlayerName) == "string" then return val.PlayerName end
		if typeof(val.Player) == "Instance" and val.Player:IsA("Player") then return val.Player.Name end
	end
	return nil
end

local function ingestPlayerDataPayload(data: any)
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

local function detectRoleFromGui(): string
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

local function isEffectivelyVisible(inst: Instance): boolean
	local cur: Instance? = inst
	while cur and cur ~= PlayerGui do
		if cur:IsA("GuiObject") and not cur.Visible then return false end
		if cur:IsA("ScreenGui") and not cur.Enabled then return false end
		cur = cur.Parent
	end
	return cur == PlayerGui
end

local lobbyCheckCache = false
local lobbyCheckTime = -math.huge

local function isLobbyOrWaitingGui(): boolean
	local now = os.clock()
	if now - lobbyCheckTime < 0.5 then return lobbyCheckCache end
	lobbyCheckTime = now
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
	lobbyCheckCache = result
	return result
end

local function getMyRoleAndDead(): (string, boolean)
	local now = os.clock()
	pruneExpiredRoles(now)
	local char = player.Character
	local dead = not isAliveCharacter(char)
	if isLobbyOrWaitingGui() then return "", true end
	local attrRole = player:GetAttribute("Role")
	local attrDead = player:GetAttribute("Dead")
	local entry = roundRolesCache[player.Name]
	local role = ""
	if type(attrRole) == "string" and attrRole ~= "" then
		role = attrRole
	elseif entry and entry.Role ~= "" and not entry.Dead then
		role = entry.Role
	else
		role = detectRoleFromGui()
	end
	if role ~= "Murderer" and role ~= "Sheriff" and role ~= "Innocent" then role = "" end
	dead = dead or (attrDead == true) or (entry and entry.Dead == true) or false
	return role, dead
end

local function evaluateLiveRoundSnapshot(): (boolean, string, string)
	local myRole, isDead = getMyRoleAndDead()
	local container = getCoinContainer(true)
	local containerAlive = container ~= nil
	local inMap = false
	if container then
		local map = workspace:FindFirstChild("Map")
		inMap = (map ~= nil and container:IsDescendantOf(map))
	end
	local hasAliveRole = false
	if next(roundRolesCache) ~= nil then
		for _, entry in pairs(roundRolesCache) do
			if type(entry) == "table" and type(entry.Role) == "string" and entry.Role ~= "" and not entry.Dead then
				hasAliveRole = true
				break
			end
		end
	end
	local roundGoing = containerAlive and (inMap or roundActive or hasReceivedRoleData or hasAliveRole)
	if CONFIG.StrictRoundCheck then
		if isLobbyOrWaitingGui() or (hasReceivedRoleData and not roundActive and not containerAlive) then
			roundGoing = false
		elseif next(roundRolesCache) ~= nil and not hasAliveRole and not containerAlive then
			roundGoing = false
		end
	end
	local canFarm = (not isDead) and (myRole ~= "") and (not CONFIG.StrictRoundCheck or roundGoing)
	local reason: string
	if isLobbyOrWaitingGui() then reason = "Status: Waiting for round — idle"
	elseif isDead then reason = "Status: You are DEAD — waiting"
	elseif myRole == "" then reason = "Status: No role assigned — waiting"
	elseif CONFIG.StrictRoundCheck and not roundGoing then reason = "Status: Round not active — waiting"
	elseif not containerAlive then reason = "Status: Waiting CoinContainer..."
	else reason = ("Status: Farming (%s)..."):format(myRole) end
	local sig = table.concat({ myRole, isDead and "1" or "0", roundGoing and "1" or "0", containerAlive and "1" or "0", canFarm and "1" or "0" }, "|")
	return canFarm, reason, sig
end

local function canFarmThisRound(): (boolean, string)
	local canFarm, reason = evaluateLiveRoundSnapshot()
	return canFarm, reason
end

local function refreshMurdererPositions()
	table.clear(liveMurdererPositions)
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= player then
			local cacheEntry = roundRolesCache[plr.Name]
			local isMurdererByCache = cacheEntry and cacheEntry.Role == "Murderer" and not cacheEntry.Dead
			local isMurdererByAttr = plr:GetAttribute("Role") == "Murderer" and plr:GetAttribute("Dead") ~= true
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
			if (isMurdererByCache or isMurdererByAttr or holdsKnife) and isAliveCharacter(char) then
				local hrp = char and (char:FindFirstChild("HumanoidRootPart") :: BasePart?)
				if hrp then table.insert(liveMurdererPositions, hrp.Position) end
			end
		end
	end
end

local function syncLiveStateNow(forceInvalidate: boolean?)
	if isClosed then return end
	UpdateCurrencyLabels()
	local canFarm, reason, sig = evaluateLiveRoundSnapshot()
	local changed = (sig ~= lastLiveStateSignature)
	if changed or forceInvalidate then
		lastLiveStateSignature = sig
		roundEpoch += 1
		refreshMurdererPositions()
		if autoFarmEnabled then
			if not canFarm or forceInvalidate then invalidateFarmSession(reason) else setStatusText(reason) end
		elseif not isClosed then
			setStatusText(reason)
		end
	end
end

local function clearPlayerDynamicWatch(plr: Player)
	local list = playerDynamicConns[plr]
	if list then
		for _, c in ipairs(list) do c:Disconnect() end
		playerDynamicConns[plr] = nil
	end
end

local function hookHumanoidWatch(plr: Player, hum: Humanoid, list: { RBXScriptConnection })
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

local function hookPlayerDynamicWatch(plr: Player)
	clearPlayerDynamicWatch(plr)
	local list: { RBXScriptConnection } = {}
	local function bump()
		local attrDead = plr:GetAttribute("Dead")
		local attrRole = plr:GetAttribute("Role")
		if type(attrRole) == "string" or type(attrDead) == "boolean" then
			setCachedPlayerRole(plr.Name, attrRole, type(attrDead) == "boolean" and attrDead or nil)
		end
		if plr == player and type(attrRole) == "string" and attrRole ~= "" and attrDead ~= true then
			hasReceivedRoleData = true
			roundActive = true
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
		table.insert(list, char.ChildAdded:Connect(function(child)
			if child:IsA("Humanoid") then hookHumanoidWatch(plr, child, list)
			elseif child:IsA("Tool") and child.Name == "Knife" then refreshMurdererPositions() end
		end))
		table.insert(list, char.ChildRemoved:Connect(function(child)
			if child:IsA("Tool") and child.Name == "Knife" then refreshMurdererPositions() end
		end))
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
	local bp = plr:FindFirstChildOfClass("Backpack")
	if bp then
		table.insert(list, bp.ChildAdded:Connect(function(child)
			if child:IsA("Tool") and child.Name == "Knife" then refreshMurdererPositions() end
		end))
		table.insert(list, bp.ChildRemoved:Connect(function(child)
			if child:IsA("Tool") and child.Name == "Knife" then refreshMurdererPositions() end
		end))
	end
	if plr.Character then
		table.insert(list, plr.Character:GetAttributeChangedSignal("Dead"):Connect(bump))
		local hum = plr.Character:FindFirstChildOfClass("Humanoid")
		if hum then hookHumanoidWatch(plr, hum, list) end
	end
	playerDynamicConns[plr] = list
end

local function initRoundWatchers()
	for _, plr in ipairs(Players:GetPlayers()) do hookPlayerDynamicWatch(plr) end
	trackRoundConn(Players.PlayerAdded:Connect(hookPlayerDynamicWatch))
	trackRoundConn(Players.PlayerRemoving:Connect(function(plr)
		roundRolesCache[plr.Name] = nil
		clearPlayerDynamicWatch(plr)
		syncLiveStateNow(false)
	end))
	local endNames = { "RoundEnded", "GameEnd", "MatchEnded", "EndRound", "GameOver", "RoundEnd" }
	local startNames = { "RoundStart", "RoundStarted", "GameStart", "MatchStart", "UpdateRole", "SetRole" }
	local dataNames = { "UpdatePlayerData", "PlayerDataChanged", "SyncRoles", "RolesUpdated" }
	local seenRemotes: { [Instance]: boolean } = {}
	local function scanRemoteContainer(folder: Instance?)
		if not folder then return end
		for _, rem in ipairs(folder:GetDescendants()) do
			if rem:IsA("RemoteEvent") and not seenRemotes[rem] then
				seenRemotes[rem] = true
				local n = rem.Name
				if table.find(endNames, n) then
					trackRoundConn(rem.OnClientEvent:Connect(function() resetRoundState("Status: Round ended — waiting", true) end))
				elseif table.find(startNames, n) then
					trackRoundConn(rem.OnClientEvent:Connect(function(a, b)
						hasReceivedRoleData = true; roundActive = true
						if type(a) == "string" then setCachedPlayerRole(player.Name, a, false)
						elseif type(b) == "string" then setCachedPlayerRole(player.Name, b, false) end
						syncLiveStateNow(false)
					end))
				elseif table.find(dataNames, n) then
					trackRoundConn(rem.OnClientEvent:Connect(function(payload)
						if ingestPlayerDataPayload(payload) then hasReceivedRoleData = true; syncLiveStateNow(false) end
					end))
				end
			end
		end
	end
	scanRemoteContainer(GameplayRemotes)
	scanRemoteContainer(Remotes)
end

initRoundWatchers()

-- === Snow Token ESP ===
local SNOW_TOKEN_ESP_COLOR = Color3.fromRGB(45, 145, 255)
local espHighlights: { [Instance]: Highlight } = {}

local function clearEspHighlights()
	for inst, hl in pairs(espHighlights) do
		if hl and hl.Parent then pcall(function() hl:Destroy() end) end
		espHighlights[inst] = nil
	end
end

local function ensureCoinHighlight(target: Instance)
	if not target or not target.Parent then return end
	local hl = espHighlights[target]
	if not hl or not hl.Parent then
		hl = Instance.new("Highlight")
		hl.Name = "SnowToken_ESP_HL"
		hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		hl.FillColor = SNOW_TOKEN_ESP_COLOR
		hl.OutlineColor = SNOW_TOKEN_ESP_COLOR
		hl.FillTransparency = 0.45
		hl.OutlineTransparency = 0.0
		hl.Adornee = target
		hl.Parent = ScreenGui
		espHighlights[target] = hl
	end
end

local function refreshSnowTokenEsp()
	if isClosed then return end
	if not espSnowTokenEnabled then clearEspHighlights(); return end
	local desired: { [Instance]: boolean } = {}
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
			if hl and hl.Parent then pcall(function() hl:Destroy() end) end
			espHighlights[inst] = nil
		end
	end
	for inst in pairs(desired) do ensureCoinHighlight(inst) end
end

EspSnowTokenSwitch.Activated:Connect(function()
	playUiSound(ClickSound)
	espSnowTokenEnabled = not espSnowTokenEnabled
	setSwitchVisual(EspSnowTokenSwitch, EspSnowTokenKnob, espSnowTokenEnabled)
	refreshSnowTokenEsp()
end)

-- === Role ESP ===
local RoleEsp = {
	Murderer = false, Sheriff = false, Hero = false, Innocent = false,
	lastRefresh = 0,
	Colors = {
		Murderer = Color3.fromRGB(255, 60, 60),
		Sheriff = Color3.fromRGB(60, 140, 255),
		Hero = Color3.fromRGB(255, 220, 60),
		Innocent = Color3.fromRGB(80, 230, 120),
	},
	entries = ({} :: { [Player]: { Highlight: Highlight, Billboard: BillboardGui, Label: TextLabel, Role: string } }),
	heroes = ({} :: { [Player]: boolean }),
}

function RoleEsp.hasTool(plr: Player, toolName: string): boolean
	local char = plr.Character
	if char and char:FindFirstChild(toolName) then return true end
	local backpack = plr:FindFirstChildOfClass("Backpack")
	return backpack ~= nil and backpack:FindFirstChild(toolName) ~= nil
end

function RoleEsp.isSheriffDead(): boolean
	for _, plr in ipairs(Players:GetPlayers()) do
		local entry = roundRolesCache[plr.Name]
		local isSheriff = plr:GetAttribute("Role") == "Sheriff" or (entry ~= nil and entry.Role == "Sheriff")
		if isSheriff then
			local dead = plr:GetAttribute("Dead") == true or (entry ~= nil and entry.Dead == true) or not isAliveCharacter(plr.Character)
			if dead then return true end
		end
	end
	return false
end

function RoleEsp.getRole(plr: Player): string?
	if plr == player then return nil end
	local entry = roundRolesCache[plr.Name]
	if entry and entry.Dead then RoleEsp.heroes[plr] = nil; return nil end
	local attrRole = plr:GetAttribute("Role")
	local role: string? = (type(attrRole) == "string" and attrRole ~= "") and attrRole or (entry and entry.Role ~= "" and entry.Role or nil)
	if role == "Sheriff" or role == "Murderer" or role == "Hero" then return role end
	if role == "Innocent" then
		if RoleEsp.heroes[plr] or (RoleEsp.isSheriffDead() and RoleEsp.hasTool(plr, "Gun")) then
			RoleEsp.heroes[plr] = true
			return "Hero"
		end
		return "Innocent"
	end
	return nil
end

function RoleEsp.removeEntry(plr: Player)
	local e = RoleEsp.entries[plr]
	if e then
		if e.Highlight then pcall(function() e.Highlight:Destroy() end) end
		if e.Billboard then pcall(function() e.Billboard:Destroy() end) end
		RoleEsp.entries[plr] = nil
	end
end

function RoleEsp.clear()
	for plr in pairs(RoleEsp.entries) do RoleEsp.removeEntry(plr) end
	table.clear(RoleEsp.heroes)
end

function RoleEsp.refresh()
	if isClosed then return end
	if not (RoleEsp.Murderer or RoleEsp.Sheriff or RoleEsp.Hero or RoleEsp.Innocent) then RoleEsp.clear(); return end
	for _, plr in ipairs(Players:GetPlayers()) do
		local char = plr.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		local role = (char and hrp and plr ~= player) and RoleEsp.getRole(plr) or nil
		if role and RoleEsp[role] == true and char and hrp then
			local e = RoleEsp.entries[plr]
			if not e or e.Role ~= role or not e.Highlight.Parent or e.Highlight.Parent ~= char then
				RoleEsp.removeEntry(plr)
				local hl = Instance.new("Highlight")
				hl.Adornee = char; hl.Parent = char
				hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
				hl.OutlineColor = Color3.new(1, 1, 1); hl.OutlineTransparency = 0; hl.FillTransparency = 0.55
				local bb = Instance.new("BillboardGui")
				bb.Size = UDim2.fromOffset(260, 30); bb.StudsOffset = Vector3.new(0, 3, 0)
				bb.AlwaysOnTop = true; bb.Adornee = (char:FindFirstChild("Head") or hrp) :: BasePart; bb.Parent = char
				local label = Instance.new("TextLabel")
				label.Size = UDim2.new(1, 0, 1, 0); label.BackgroundTransparency = 1
				label.TextSize = 15; label.Font = Enum.Font.GothamBold; label.TextStrokeTransparency = 0.2; label.Parent = bb
				e = { Highlight = hl, Billboard = bb, Label = label, Role = role }
				RoleEsp.entries[plr] = e
			end
			local color = RoleEsp.Colors[role]
			e.Highlight.FillColor = color; e.Label.TextColor3 = color
			e.Label.Text = (role == "Murderer" and char:FindFirstChild("Knife")) and "[Murderer equips knife]" or ("[" .. role .. "]")
		else
			RoleEsp.removeEntry(plr)
		end
	end
	for plr in pairs(RoleEsp.entries) do if plr.Parent == nil then RoleEsp.removeEntry(plr) end end
end

do
	local _, EspMurdererSwitch, EspMurdererKnob = makeSwitchRow(EspPanel, "EspMurderer", "Esp Murderer", 4, false)
	local _, EspSheriffSwitch, EspSheriffKnob = makeSwitchRow(EspPanel, "EspSheriff", "Esp Sheriff", 5, false)
	local _, EspHeroSwitch, EspHeroKnob = makeSwitchRow(EspPanel, "EspHero", "Esp Hero", 6, false)
	local _, EspInnocentSwitch, EspInnocentKnob = makeSwitchRow(EspPanel, "EspInnocent", "Esp Innocent", 7, false)
	local function toggleRoleEsp(role: string, sw: TextButton, knob: Frame)
		playUiSound(ClickSound); RoleEsp[role] = not RoleEsp[role]; setSwitchVisual(sw, knob, RoleEsp[role]); RoleEsp.lastRefresh = 0; RoleEsp.refresh()
	end
	EspMurdererSwitch.Activated:Connect(function() toggleRoleEsp("Murderer", EspMurdererSwitch, EspMurdererKnob) end)
	EspSheriffSwitch.Activated:Connect(function() toggleRoleEsp("Sheriff", EspSheriffSwitch, EspSheriffKnob) end)
	EspHeroSwitch.Activated:Connect(function() toggleRoleEsp("Hero", EspHeroSwitch, EspHeroKnob) end)
	EspInnocentSwitch.Activated:Connect(function() toggleRoleEsp("Innocent", EspInnocentSwitch, EspInnocentKnob) end)
end

-- === Tracer ESP ===
local activeTargetCoin: Instance? = nil
local activeTargetPos: Vector3? = nil
local tracerAtt0: Attachment? = nil
local tracerAtt1: Attachment? = nil
local tracerBeam: Beam? = nil
local tracerBillboard: BillboardGui? = nil
local tracerLabel: TextLabel? = nil

local function clearTracerEsp()
	if tracerBeam then pcall(function() tracerBeam:Destroy() end); tracerBeam = nil end
	if tracerAtt0 then pcall(function() tracerAtt0:Destroy() end); tracerAtt0 = nil end
	if tracerAtt1 then pcall(function() tracerAtt1:Destroy() end); tracerAtt1 = nil end
	if tracerBillboard then pcall(function() tracerBillboard:Destroy() end); tracerBillboard = nil end
	tracerLabel = nil
end

local function getVisualCenter(visual: Instance): Vector3?
	if visual:IsA("BasePart") then return visual.Position end
	if visual:IsA("Model") then
		local ok, cf = pcall(function() return visual:GetBoundingBox() end)
		if ok and cf then return cf.Position end
		return visual:GetPivot().Position
	end
	local part = visual:FindFirstChildWhichIsA("BasePart", true)
	return part and part.Position or nil
end

local function resolveCoinTarget(entry: Instance): (Instance?, Vector3?)
	if not entry or not entry.Parent then return nil, nil end
	local visual: Instance = entry
	if entry.Name == "Coin_Server" then
		local cv = entry:FindFirstChild("CoinVisual")
		if not cv then return nil, nil end
		visual = cv
	elseif entry.Name ~= "CoinVisual" then
		return nil, nil
	end
	local pos = getVisualCenter(visual)
	return pos and visual or nil, pos
end

local function refreshTracerEsp()
	if isClosed or not espTracerEnabled then clearTracerEsp(); return end
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp or not isAliveCharacter(char) or isBagFull() then clearTracerEsp(); return end
	local targetVisual, targetPos = nil, nil
	if activeTargetCoin and activeTargetCoin.Parent then targetVisual, targetPos = resolveCoinTarget(activeTargetCoin) end
	if not targetVisual then
		local cc = getCoinContainer(false)
		if cc then
			local bestDist = math.huge
			for _, child in ipairs(cc:GetChildren()) do
				if child.Name == "Coin_Server" or child.Name == "CoinVisual" then
					local vis, pos = resolveCoinTarget(child)
					if vis and pos then
						local d = (pos - hrp.Position).Magnitude
						if d < bestDist then bestDist = d; targetVisual = vis; targetPos = pos end
					end
				end
			end
		end
	end
	if not targetPos then clearTracerEsp(); return end
	if not tracerAtt0 or not tracerAtt0.Parent then tracerAtt0 = Instance.new("Attachment"); tracerAtt0.Name = "CoinTracerStart" end
	tracerAtt0.Parent = hrp
	if not tracerAtt1 or not tracerAtt1.Parent then tracerAtt1 = Instance.new("Attachment"); tracerAtt1.Name = "CoinTracerEnd"; tracerAtt1.Parent = workspace.Terrain end
	tracerAtt1.WorldPosition = targetPos
	if not tracerBeam or not tracerBeam.Parent then
		tracerBeam = Instance.new("Beam"); tracerBeam.Name = "CoinTracerBeam"
		tracerBeam.Attachment0 = tracerAtt0; tracerBeam.Attachment1 = tracerAtt1
		tracerBeam.Color = ColorSequence.new(Color3.fromRGB(45, 195, 255))
		tracerBeam.Width0 = 0.16; tracerBeam.Width1 = 0.16; tracerBeam.FaceCamera = true
		tracerBeam.LightEmission = 0.8; tracerBeam.Transparency = NumberSequence.new(0.1); tracerBeam.Parent = workspace.Terrain
	end
	if not tracerBillboard or not tracerBillboard.Parent then
		tracerBillboard = Instance.new("BillboardGui"); tracerBillboard.Name = "CoinTracerDistGui"
		tracerBillboard.Size = UDim2.new(0, 120, 0, 26); tracerBillboard.StudsOffset = Vector3.new(0, 2.4, 0)
		tracerBillboard.AlwaysOnTop = true; tracerBillboard.Parent = tracerAtt1
		local lbl = Instance.new("TextLabel"); lbl.Size = UDim2.fromScale(1, 1); lbl.BackgroundColor3 = Color3.fromRGB(24, 44, 66)
		lbl.BackgroundTransparency = 0.25; lbl.Font = Enum.Font.GothamBold; lbl.TextColor3 = Color3.fromRGB(255, 255, 255)
		lbl.TextScaled = true; lbl.AutoLocalize = false; lbl.Parent = tracerBillboard
		Instance.new("UICorner", lbl).CornerRadius = UDim.new(0, 6); tracerLabel = lbl
	end
	if tracerLabel then tracerLabel.Text = ("%.1f studs"):format((targetPos - hrp.Position).Magnitude) end
end

CoinTracerSwitch.Activated:Connect(function()
	playUiSound(ClickSound)
	espTracerEnabled = not espTracerEnabled
	setSwitchVisual(CoinTracerSwitch, CoinTracerKnob, espTracerEnabled)
	refreshTracerEsp()
end)

-- === Поиск мардера и NoClip ===
local function getClosestMurderer(pos: Vector3): (Vector3?, number)
	local closestPos, closestDist = nil, math.huge
	for _, mPos in ipairs(liveMurdererPositions) do
		local d = (mPos - pos).Magnitude
		if d < closestDist then closestDist = d; closestPos = mPos end
	end
	return closestPos, closestDist
end

local function isPositionNearMurderer(pos: Vector3, radius: number): boolean
	if not avoidMurdererEnabled then return false end
	local _, dist = getClosestMurderer(pos)
	return dist < radius
end

local function registerNoClipPart(part: Instance)
	if part:IsA("BasePart") then
		if noclipSnapshot[part] == nil then noclipSnapshot[part] = part.CanCollide; table.insert(noclipParts, part) end
		part.CanCollide = false
	end
end

local function applyAutoFarmNoClip(char: Model)
	if not noclipActive then
		table.clear(noclipParts); table.clear(noclipSnapshot)
		for _, part in ipairs(char:GetDescendants()) do registerNoClipPart(part) end
		if charDescAddedConn then charDescAddedConn:Disconnect() end
		charDescAddedConn = char.DescendantAdded:Connect(function(desc) if noclipActive then registerNoClipPart(desc) end end)
		noclipActive = true
	end
	if not noclipConn then
		noclipConn = RunService.Stepped:Connect(function()
			if not noclipActive then return end
			for i = #noclipParts, 1, -1 do
				local part = noclipParts[i]
				if part and part.Parent then part.CanCollide = false else table.remove(noclipParts, i) end
			end
		end)
	end
end

local function ensureFlightStabilizers(hrp: BasePart, hum: Humanoid)
	if alignAttachment and alignAttachment.Parent ~= hrp then clearFlightStabilizers(hrp.Parent :: Model?) end
	if savedPlatformStand == nil then savedPlatformStand = hum.PlatformStand end
	hum.PlatformStand = true
	if not alignAttachment then
		local att = Instance.new("Attachment"); att.Name = "MM2AutoFarmAtt"; att.Parent = hrp; alignAttachment = att
	end
	if not alignOrientation then
		local ao = Instance.new("AlignOrientation"); ao.Name = "MM2AutoFarmAlign"
		ao.Mode = Enum.OrientationAlignmentMode.OneAttachment; ao.Attachment0 = alignAttachment
		ao.RigidityEnabled = true; ao.MaxTorque = math.huge; ao.Responsiveness = 200; ao.CFrame = hrp.CFrame; ao.Parent = hrp
		alignOrientation = ao
	end
	if not alignVelocity then
		local lv = Instance.new("LinearVelocity"); lv.Name = "MM2AutoFarmVel"
		lv.Attachment0 = alignAttachment; lv.RelativeTo = Enum.ActuatorRelativeTo.World
		lv.MaxForce = math.huge; lv.VectorVelocity = Vector3.zero; lv.Parent = hrp
		alignVelocity = lv
	end
end

local function updateFlightStep(hrp: BasePart, hum: Humanoid, lookPos: Vector3, velocity: Vector3)
	ensureFlightStabilizers(hrp, hum)
	if alignVelocity then alignVelocity.VectorVelocity = velocity end
	if alignOrientation then
		local flatTarget = Vector3.new(lookPos.X, hrp.Position.Y, lookPos.Z)
		if (flatTarget - hrp.Position).Magnitude > 0.05 then alignOrientation.CFrame = CFrame.lookAt(hrp.Position, flatTarget) end
	end
	hrp.AssemblyAngularVelocity = Vector3.zero
end

local function beginFlight(char: Model, hum: Humanoid, hrp: BasePart)
	applyAutoFarmNoClip(char); setManualControlsLocked(true); ensureFlightStabilizers(hrp, hum); disableFlightAnimations(char, hum)
end

-- === Монеты и полёт ===
local function isCoinAvailable(entry: Instance): boolean
	if not entry or not entry.Parent then return false end
	local now = os.clock()
	local exp = collectedCoins[entry]
	if exp and now < exp then return false end
	local visual, pos = resolveCoinTarget(entry)
	if not visual or not pos then return false end
	local vExp = collectedCoins[visual]
	if vExp and now < vExp then return false end
	if entry:GetAttribute("Collected") == true or visual:GetAttribute("Collected") == true then return false end
	if visual:IsA("BasePart") and visual.Transparency >= 0.98 then return false end
	return true
end

local function findNearestCoin(origin: Vector3, radiusLimit: number?): (Instance?, Vector3?, number)
	local container = getCoinContainer(true)
	if not container then return nil, nil, math.huge end
	local bestCoin, bestPos, bestScore, bestDist = nil, nil, math.huge, math.huge
	for _, child in ipairs(container:GetChildren()) do
		if (child.Name == "Coin_Server" or child.Name == "CoinVisual") and isCoinAvailable(child) then
			local visual, pos = resolveCoinTarget(child)
			if visual and pos then
				local dist = (pos - origin).Magnitude
				if not radiusLimit or dist <= radiusLimit then
					local dangerPenalty = isPositionNearMurderer(pos, CONFIG.MurdererEscapeRadius) and 10000 or 0
					local score = dist + dangerPenalty
					if score < bestScore then bestScore = score; bestDist = dist; bestCoin = child; bestPos = pos end
				end
			end
		end
	end
	return bestCoin, bestPos, bestDist
end

local function escapeFromMurderer(sessionId: number, epochAtStart: number, char: Model, hrp: BasePart, hum: Humanoid)
	beginFlight(char, hum, hrp)
	setStatusText("Status: ESCAPING MURDERER (<9)!")
	local escapeTimer, lastScan = 0, os.clock()
	while autoFarmEnabled and not isClosed and sessionId == farmSessionId and epochAtStart == roundEpoch and avoidMurdererEnabled do
		local now = os.clock()
		if now - lastScan >= 0.1 then lastScan = now; refreshMurdererPositions() end
		local mPos, mDist = getClosestMurderer(hrp.Position)
		if not mPos or mDist >= CONFIG.MurdererSafeRadius or escapeTimer > 1.4 or not isAliveCharacter(char) or isBagFull() then break end
		local awayVec = hrp.Position - mPos
		if farmMethod == "Underground" then awayVec = Vector3.new(awayVec.X, 0, awayVec.Z) end
		local awayDir = awayVec.Magnitude > 0.05 and awayVec.Unit or Vector3.new(1, 0, 0)
		local escapeDir = (awayDir + Vector3.new(0, farmMethod == "Underground" and 0 or 0.2, 0)).Unit
		updateFlightStep(hrp, hum, hrp.Position + escapeDir * 10, escapeDir * CONFIG.EscapeSpeed)
		escapeTimer += RunService.Heartbeat:Wait()
	end
	if alignVelocity and alignVelocity.Parent then alignVelocity.VectorVelocity = Vector3.zero end
end

local floorRayParams = RaycastParams.new()
floorRayParams.FilterType = Enum.RaycastFilterType.Exclude
floorRayParams.IgnoreWater = true

local function getFloorY(coinPos: Vector3, char: Model): number?
	local ignore: { Instance } = { char }
	for _, p in ipairs(Players:GetPlayers()) do if p.Character then table.insert(ignore, p.Character) end end
	if cachedCoinContainer then table.insert(ignore, cachedCoinContainer) end
	floorRayParams.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(coinPos + Vector3.new(0, 3, 0), Vector3.new(0, -80, 0), floorRayParams)
	return hit and hit.Position.Y or nil
end

local function getUndergroundPos(coinPos: Vector3, floorY: number?, char: Model, hrp: BasePart): Vector3
	local headTopOffset = 2.6
	local head = char:FindFirstChild("Head")
	if head and head:IsA("BasePart") then headTopOffset = math.clamp((head.Position.Y + head.Size.Y / 2) - hrp.Position.Y, 1, 4) end
	local headTopY = floorY and math.min(coinPos.Y, floorY - CONFIG.UndergroundMargin) or coinPos.Y
	return Vector3.new(coinPos.X, headTopY - headTopOffset, coinPos.Z)
end

local function pokeCoinTouch(char: Model, coinEntry: Instance)
	if typeof(firetouchinterest) ~= "function" then return end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	local parts: { BasePart } = {}
	local function collect(inst: Instance?)
		if not inst then return end
		if inst:IsA("BasePart") then table.insert(parts, inst) end
		for _, d in ipairs(inst:GetDescendants()) do if d:IsA("BasePart") then table.insert(parts, d) end end
	end
	collect(coinEntry)
	if coinEntry.Name == "CoinVisual" and coinEntry.Parent and coinEntry.Parent.Name == "Coin_Server" then collect(coinEntry.Parent) end
	for _, part in ipairs(parts) do pcall(function() firetouchinterest(hrp, part, 0); firetouchinterest(hrp, part, 1) end) end
end

local manualAnchorCFrame: CFrame? = nil
local autoAnchorCFrame: CFrame? = nil
local anchorSearching, anchorSearchDone = false, false

local function isBluish(c: Color3): boolean return c.B > c.R + 0.12 and c.B >= c.G - 0.08 end

local function searchFountainAnchor()
	if anchorSearching or anchorSearchDone then return end
	anchorSearching = true
	task.spawn(function()
		local candidates: { BasePart } = {}
		local n = 0
		for _, inst in ipairs(workspace:GetDescendants()) do
			if isClosed then break end
			n += 1
			if n % 3000 == 0 then task.wait() end
			if inst:IsA("BasePart") and inst.Material == Enum.Material.Ice and inst.Transparency < 1 then
				if inst.BrickColor.Name == "Baby blue" or isBluish(inst.Color) then table.insert(candidates, inst) end
			end
		end
		local mapCenter: Vector3? = nil
		local map = workspace:FindFirstChild("Map")
		if map and map:IsA("Model") then
			local ok, bb = pcall(function() return map:GetBoundingBox() end)
			if ok and bb then mapCenter = bb.Position end
		end
		if not mapCenter and #candidates > 0 then
			local sum = Vector3.zero
			for _, p in ipairs(candidates) do sum += p.Position end
			mapCenter = sum / #candidates
		end
		local best, bestDist = nil, math.huge
		for _, part in ipairs(candidates) do
			local d = mapCenter and (part.Position - mapCenter).Magnitude or 0
			if d < bestDist then bestDist = d; best = part end
		end
		if best then
			local cf, s = best.CFrame, best.Size
			local halfY = math.abs(cf.RightVector.Y) * s.X / 2 + math.abs(cf.UpVector.Y) * s.Y / 2 + math.abs(cf.LookVector.Y) * s.Z / 2
			autoAnchorCFrame = CFrame.new(best.Position.X, best.Position.Y + halfY + 3.2, best.Position.Z)
		end
		anchorSearchDone = true; anchorSearching = false
	end)
end

local function getFountainAnchor(): CFrame?
	if manualAnchorCFrame then return manualAnchorCFrame end
	if autoAnchorCFrame then return autoAnchorCFrame end
	searchFountainAnchor()
	return nil
end

local lastTeleportTick = 0
local teleportLastCoinPos: Vector3? = nil

local function teleportFarmStep(sessionId: number, epochAtStart: number, char: Model, hum: Humanoid, hrp: BasePart)
	local anchor = getFountainAnchor()
	if not anchor then cleanupFlightState(char); setStatusText("Status: Searching fountain... (or press Set Anchor)"); task.wait(0.35); return end
	beginFlight(char, hum, hrp)
	local function stillValid(): boolean
		return autoFarmEnabled and not isClosed and sessionId == farmSessionId and epochAtStart == roundEpoch and isAliveCharacter(char) and farmMethod == "Teleport"
	end
	if (hrp.Position - anchor.Position).Magnitude > 3 then
		if not teleportReturnCFrame and (hrp.Position - anchor.Position).Magnitude > 40 then teleportReturnCFrame = hrp.CFrame end
		pcall(function() hrp.CFrame = anchor; hrp.AssemblyLinearVelocity = Vector3.zero end)
	end
	local waitStart = os.clock()
	while stillValid() and (os.clock() - lastTeleportTick) < teleportCooldown do
		if (os.clock() - waitStart) > (CONFIG.TeleportCooldownMax + 1) then break end
		updateFlightStep(hrp, hum, hrp.Position + hrp.CFrame.LookVector, Vector3.zero)
		RunService.Heartbeat:Wait()
	end
	if not stillValid() or isBagFull() then return end
	local coin, pos = findNearestCoin(teleportLastCoinPos or anchor.Position, nil)
	if not coin or not pos then activeTargetCoin = nil; activeTargetPos = nil; setStatusText("Status: Waiting safe CoinVisual..."); task.wait(0.2); return end
	activeTargetCoin = coin; activeTargetPos = pos
	if avoidMurdererEnabled and isPositionNearMurderer(pos, CONFIG.MurdererEscapeRadius) then
		collectedCoins[coin] = os.clock() + 1.0; task.wait(0.05); return
	end
	pcall(function() hrp.CFrame = CFrame.new(pos); hrp.AssemblyLinearVelocity = Vector3.zero end)
	pokeCoinTouch(char, coin)
	local holdElapsed = 0
	while stillValid() and holdElapsed < CONFIG.TeleportHoldTime do
		updateFlightStep(hrp, hum, pos, Vector3.zero); pokeCoinTouch(char, coin); holdElapsed += RunService.Heartbeat:Wait()
	end
	if stillValid() and hrp.Parent then pcall(function() hrp.CFrame = anchor; hrp.AssemblyLinearVelocity = Vector3.zero end) end
	lastTeleportTick = os.clock(); teleportLastCoinPos = pos
	local exp = os.clock() + CONFIG.CoinBlacklistTTL
	collectedCoins[coin] = exp
	local visual = resolveCoinTarget(coin)
	if visual then collectedCoins[visual] = exp end
end

local function flyToCoin(sessionId: number, epochAtStart: number, coinEntry: Instance, underground: boolean?): boolean
	local char = player.Character
	if not isAliveCharacter(char) then return false end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local hrp = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hum or not hrp then return false end
	local visual, targetPos = resolveCoinTarget(coinEntry)
	if not visual or not targetPos or not isCoinAvailable(coinEntry) then return false end
	activeTargetCoin = visual; activeTargetPos = targetPos
	beginFlight(char, hum, hrp)
	local floorY = underground and getFloorY(targetPos, char) or nil
	local elapsed, touchTicks, stuckTimer, lastPos = 0, 0, 0, hrp.Position
	while autoFarmEnabled and not isClosed and sessionId == farmSessionId and epochAtStart == roundEpoch do
		if fullBagActionActive or isBagFull() or not canFarmThisRound() or not isAliveCharacter(player.Character) then
			cleanupFlightState(char); return false
		end
		if avoidMurdererEnabled then
			local _, mDist = getClosestMurderer(hrp.Position)
			if mDist < CONFIG.MurdererEscapeRadius then escapeFromMurderer(sessionId, epochAtStart, char, hrp, hum); return false end
		end
		if not isCoinAvailable(coinEntry) then
			if alignVelocity and alignVelocity.Parent then alignVelocity.VectorVelocity = Vector3.zero end
			return true
		end
		local _, updatedPos = resolveCoinTarget(coinEntry)
		targetPos = updatedPos or targetPos
		activeTargetCoin = visual; activeTargetPos = targetPos
		local flightPos = underground and getUndergroundPos(targetPos, floorY, char, hrp) or targetPos
		local toTarget = flightPos - hrp.Position
		if toTarget.Magnitude <= CONFIG.ArrivalRadius then
			updateFlightStep(hrp, hum, flightPos, toTarget * 6)
			touchTicks += 1
			if underground and touchTicks == 1 then pokeCoinTouch(char, coinEntry) end
			if touchTicks >= 2 or not isCoinAvailable(coinEntry) then
				if alignVelocity and alignVelocity.Parent then alignVelocity.VectorVelocity = Vector3.zero end
				return true
			end
		else
			updateFlightStep(hrp, hum, flightPos, toTarget.Unit * math.clamp(farmSpeed, CONFIG.FarmSpeedMin, CONFIG.FarmSpeedMax))
		end
		local stepDt = RunService.Heartbeat:Wait()
		elapsed += stepDt
		if (hrp.Position - lastPos).Magnitude < 0.35 then stuckTimer += stepDt else stuckTimer = 0; lastPos = hrp.Position end
		if stuckTimer > 1.8 or elapsed > CONFIG.CoinTimeout then
			local exp = os.clock() + CONFIG.CoinBlacklistTTL
			collectedCoins[coinEntry] = exp; if visual then collectedCoins[visual] = exp end
			if alignVelocity and alignVelocity.Parent then alignVelocity.VectorVelocity = Vector3.zero end
			return false
		end
	end
	cleanupFlightState(char)
	return false
end

local function stopAutoFarm(statusMsg: string?)
	autoFarmEnabled = false; activeTargetCoin = nil; activeTargetPos = nil
	farmRunId += 1; farmSessionId += 1; cleanupFlightState(player.Character)
	if teleportReturnCFrame then
		local rc = player.Character; local rh = rc and rc:FindFirstChild("HumanoidRootPart")
		if rh and isAliveCharacter(rc) then pcall(function() rh.CFrame = teleportReturnCFrame; rh.AssemblyLinearVelocity = Vector3.zero end) end
		teleportReturnCFrame = nil
	end
	setSwitchVisual(AutoFarmSwitch, AutoFarmKnob, false)
	setStatusText(statusMsg or "Status: Stopped")
end

local function startAutoFarm()
	if isClosed then return end
	if autoFarmEnabled then stopAutoFarm("Status: Restarting..."); task.wait(0.05) end
	autoFarmEnabled = true; farmRunId += 1; farmSessionId += 1
	local myRun = farmRunId
	cachedCoinContainer = nil; activeCoinContainerRef = nil; cleanupFlightState(player.Character)
	setSwitchVisual(AutoFarmSwitch, AutoFarmKnob, true); syncLiveStateNow(true)
	task.spawn(function()
		local clusterAnchor: Vector3? = nil; local lastEpochSeen = roundEpoch; local lastChar = player.Character; local lastMethodSeen = farmMethod
		while autoFarmEnabled and myRun == farmRunId and not isClosed do
			if player.Character ~= lastChar then cleanupFlightState(lastChar); lastChar = player.Character; teleportReturnCFrame = nil; clusterAnchor = nil; activeTargetCoin = nil; activeTargetPos = nil end
			if farmMethod ~= lastMethodSeen then cleanupFlightState(player.Character); clusterAnchor = nil; activeTargetCoin = nil; activeTargetPos = nil; lastMethodSeen = farmMethod end
			if roundEpoch ~= lastEpochSeen then clusterAnchor = nil; lastEpochSeen = roundEpoch end
			if fullBagActionActive then cleanupFlightState(player.Character); task.wait(0.1); continue end
			local roundOk, roundReason = canFarmThisRound()
			if not roundOk then cleanupFlightState(player.Character); setStatusText(roundReason); task.wait(0.12); continue end
			local container = getCoinContainer(true)
			if not container then cleanupFlightState(player.Character); setStatusText("Status: Waiting CoinContainer..."); task.wait(0.2); continue end
			if isBagFull() then cleanupFlightState(player.Character); setStatusText("Status: Bag FULL — waiting next round"); task.wait(0.5); continue end
			local char = player.Character; local hum = char and char:FindFirstChildOfClass("Humanoid"); local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if not hrp or not hum then cleanupFlightState(char); task.wait(0.1); continue end
			if farmMethod == "Teleport" then setStatusText(roundReason); teleportFarmStep(farmSessionId, roundEpoch, char, hum, hrp); continue end
			if avoidMurdererEnabled then
				local _, mDist = getClosestMurderer(hrp.Position)
				if mDist < CONFIG.MurdererEscapeRadius then escapeFromMurderer(farmSessionId, roundEpoch, char, hrp, hum); task.wait(); continue end
			end
			local targetCoin, targetPos = nil, nil
			if clusterAnchor then targetCoin, targetPos = findNearestCoin(clusterAnchor, CONFIG.ClusterRadius) end
			if not targetCoin then clusterAnchor = nil; targetCoin, targetPos = findNearestCoin(hrp.Position, nil) end
			if not targetCoin or not targetPos then activeTargetCoin = nil; activeTargetPos = nil; cleanupFlightState(char); setStatusText("Status: Waiting safe CoinVisual..."); task.wait(0.15); continue end
			activeTargetCoin = targetCoin; activeTargetPos = targetPos; setStatusText(roundReason)
			local reached = flyToCoin(farmSessionId, roundEpoch, targetCoin, farmMethod == "Underground")
			if not reached then task.wait(0.03) end
			if reached and roundEpoch == lastEpochSeen then
				local exp = os.clock() + CONFIG.CoinBlacklistTTL
				collectedCoins[targetCoin] = exp
				local visual = resolveCoinTarget(targetCoin)
				if visual then collectedCoins[visual] = exp end
				clusterAnchor = targetPos
			end
		end
		if myRun == farmRunId or not autoFarmEnabled then cleanupFlightState(player.Character) end
	end)
end

-- === Farm Method ===
local function updateMethodUI()
	MethodHeader.Text = ("Farm method: %s  [%s]"):format(farmMethod, MethodBody.Visible and "-" or "+")
	for name, b in pairs(MethodButtons) do b.BackgroundColor3 = (name == farmMethod) and METHOD_ACTIVE_COLOR or METHOD_INACTIVE_COLOR end
end

local function setFarmMethod(name: string)
	if farmMethod == name then return end
	local wasRunning = autoFarmEnabled; farmSessionId += 1; cleanupFlightState(player.Character); farmMethod = name
	if name == "Teleport" then
		if not (manualAnchorCFrame or autoAnchorCFrame) then anchorSearchDone = false; anchorSearching = false end
		searchFountainAnchor()
	end
	updateMethodUI()
	if wasRunning then setStatusText("Status: Switching method..."); startAutoFarm() end
end

MethodHeader.Activated:Connect(function() playUiSound(ClickSound); MethodBody.Visible = not MethodBody.Visible; updateMethodUI() end)
for name, b in pairs(MethodButtons) do b.Activated:Connect(function() playUiSound(ClickSound); setFarmMethod(name) end) end

SetAnchorBtn.Activated:Connect(function()
	playUiSound(ClickSound)
	local c = player.Character; local h = c and c:FindFirstChild("HumanoidRootPart")
	if h and isAliveCharacter(c) then
		local params = RaycastParams.new(); params.FilterType = Enum.RaycastFilterType.Exclude; params.FilterDescendantsInstances = { c }
		local hit = workspace:Raycast(h.Position, Vector3.new(0, -20, 0), params)
		local floorY = hit and hit.Position.Y or (h.Position.Y - 3)
		local pos = Vector3.new(h.Position.X, floorY + 3.2, h.Position.Z)
		local look = h.CFrame.LookVector; local flat = Vector3.new(look.X, 0, look.Z)
		if flat.Magnitude < 0.01 then flat = Vector3.new(0, 0, -1) end
		manualAnchorCFrame = CFrame.lookAt(pos, pos + flat.Unit); SetAnchorBtn.Text = "Anchor set (manual)"
	end
end)
updateMethodUI()

-- === Shoot Murderer ===
local ShootConfig = { ShotCooldown = 0.75, MaxShotDistance = 10000, MinLeadTime = 0.02, MaxLeadTime = 0.6, ExtraLead = 0.03, SampleWindow = 0.3, TeleportJump = 100, TeleportSettle = 0.15 }
local lastShotT, shootingBusy, shootEnabled, shootRunId = 0, false, false, 0
local shootDataConn: RBXScriptConnection? = nil
local aimPart: BasePart? = nil
local aimSamples: { { t: number, pos: Vector3 } } = {}
local aimTeleportUntil = 0
local murdererTrackConn: RBXScriptConnection? = nil

local function getChar() return LocalPlayer.Character end
local function getHum() local c = getChar(); return c and c:FindFirstChildOfClass("Humanoid") end
local function getRoot() local c = getChar(); return c and (c:FindFirstChild("HumanoidRootPart") or c:FindFirstChildWhichIsA("BasePart")) end
local function isCharAlive(c) if not c or not c.Parent then return false end; local h = c:FindFirstChildOfClass("Humanoid"); return h ~= nil and h.Health > 0 end
local function isMurdererRole(role) if type(role) ~= "string" then return false end; local r = string.lower(role); return r == "murderer" or r == "murder" or r == "killer" end
local function isDeadEntry(entry) return type(entry) == "table" and (entry.Dead == true or entry.IsDead == true or entry.Eliminated == true) end

local function upsertRoundEntry(keyOrPlr, data)
	if type(data) ~= "table" then return end
	local plr, keyName = nil, nil
	if typeof(keyOrPlr) == "Instance" and keyOrPlr:IsA("Player") then plr = keyOrPlr; keyName = keyOrPlr.Name
	elseif type(keyOrPlr) == "number" then for _, p in ipairs(Players:GetPlayers()) do if p.UserId == keyOrPlr then plr = p; keyName = p.Name; break end end
	elseif type(keyOrPlr) == "string" then keyName = keyOrPlr; plr = Players:FindFirstChild(keyOrPlr) end
	if not plr and type(data.UserId) == "number" then for _, p in ipairs(Players:GetPlayers()) do if p.UserId == data.UserId then plr = p; break end end end
	if not plr and type(data.PlayerName) == "string" then plr = Players:FindFirstChild(data.PlayerName) end
	if plr then keyName = plr.Name end
	if not keyName or keyName == "" then return end
	local ex = playerRoundData[keyName] or {}
	for k, v in pairs(data) do ex[k] = v end
	if plr then ex.Player = plr; ex.PlayerName = ex.PlayerName or plr.Name; ex.UserId = ex.UserId or plr.UserId end
	playerRoundData[keyName] = ex
end

local function parseRoundPayload(payload)
	if type(payload) ~= "table" then return end
	if payload.Role ~= nil or payload.role ~= nil or payload.Dead ~= nil or payload.PlayerName ~= nil or payload.UserId ~= nil then
		local m = table.clone(payload); if m.Role == nil then m.Role = m.role end; upsertRoundEntry(m.PlayerName or m.Name or m.UserId, m); return
	end
	for k, v in pairs(payload) do if type(v) == "table" then local m = table.clone(v); if m.Role == nil then m.Role = m.role end; upsertRoundEntry(k, m) end end
end

task.spawn(function()
	local rf = ReplicatedStorage:WaitForChild("Remotes", 15)
	local gf = rf and rf:WaitForChild("Gameplay", 15)
	local ev = gf and gf:WaitForChild("PlayerDataChanged", 15)
	if isClosed then return end
	if ev and ev:IsA("RemoteEvent") then
		shootDataConn = ev.OnClientEvent:Connect(function(...)
			local args = { ... }
			if #args == 1 and type(args[1]) == "table" then parseRoundPayload(args[1])
			elseif #args >= 2 and type(args[2]) == "table" then local m = table.clone(args[2]); if m.Role == nil then m.Role = m.role end; upsertRoundEntry(args[1], m)
			else for _, it in ipairs(args) do if type(it) == "table" then parseRoundPayload(it) end end end
		end)
	end
end)

local function getMurdererChar()
	for name, e in pairs(roundRolesCache) do
		if isMurdererRole(e.Role) and not e.Dead then
			local plr = Players:FindFirstChild(name)
			if plr and plr ~= LocalPlayer and isCharAlive(plr.Character) then return plr.Character end
		end
	end
	for name, e in pairs(playerRoundData) do
		if isMurdererRole(e.Role) and not isDeadEntry(e) then
			local plr = e.Player
			if not plr and type(e.UserId) == "number" then for _, p in ipairs(Players:GetPlayers()) do if p.UserId == e.UserId then plr = p; break end end end
			if not plr then plr = Players:FindFirstChild(e.PlayerName or name) end
			if plr and plr ~= LocalPlayer and isCharAlive(plr.Character) then return plr.Character end
		end
	end
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer and isCharAlive(plr.Character) then
			local bp = plr:FindFirstChild("Backpack")
			if plr.Character:FindFirstChild("Knife") or (bp and bp:FindFirstChild("Knife")) then return plr.Character end
		end
	end
	return nil
end

local function getAimPart(mc: Model?): BasePart?
	if not mc then return nil end
	local p = mc:FindFirstChild("LowerTorso") or mc:FindFirstChild("Torso") or mc:FindFirstChild("HumanoidRootPart")
	return (p and p:IsA("BasePart")) and p or nil
end

local function getLatencySeconds(): number
	local ms = 80
	pcall(function() ms = Stats.Network.ServerStatsItem["Data Ping"]:GetValue() end)
	return math.max(0, ms) / 1000
end

local function updateAimTrack()
	local part = getAimPart(getMurdererChar())
	if part ~= aimPart then aimPart = part; table.clear(aimSamples) end
	if not part then return end
	local now, pos = os.clock(), part.Position
	local last = aimSamples[#aimSamples]
	if last and (pos - last.pos).Magnitude > ShootConfig.TeleportJump then table.clear(aimSamples); aimTeleportUntil = now + ShootConfig.TeleportSettle end
	table.insert(aimSamples, { t = now, pos = pos })
	while #aimSamples > 2 and (now - aimSamples[1].t) > ShootConfig.SampleWindow do table.remove(aimSamples, 1) end
end

local function getAimPosition(part: BasePart): Vector3
	local pos, now = part.Position, os.clock()
	if part ~= aimPart or now < aimTeleportUntil or #aimSamples < 2 then return pos end
	local a, b = aimSamples[1], aimSamples[#aimSamples]
	local span = b.t - a.t
	if span < 0.05 or (now - b.t) > 0.2 then return pos end
	local vel = (b.pos - a.pos) / span
	return pos + vel * math.clamp(getLatencySeconds() + ShootConfig.ExtraLead, ShootConfig.MinLeadTime, ShootConfig.MaxLeadTime)
end

local function murdererIsDead(): boolean
	for _, e in pairs(roundRolesCache) do if isMurdererRole(e.Role) and e.Dead then return true end end
	for _, e in pairs(playerRoundData) do if isMurdererRole(e.Role) and isDeadEntry(e) then return true end end
	return false
end

local function ensureGunEquipped()
	local c, h = getChar(), getHum()
	if not c or not h or h.Health <= 0 then return nil end
	local eq = c:FindFirstChild("Gun"); if eq and eq:IsA("Tool") then return eq end
	local bp = LocalPlayer:FindFirstChild("Backpack"); local bg = bp and bp:FindFirstChild("Gun")
	if not bg or not bg:IsA("Tool") then return nil end
	h:EquipTool(bg)
	local el = 0
	while el < 0.45 do eq = c:FindFirstChild("Gun"); if eq and eq:IsA("Tool") then return eq end; el += RunService.Heartbeat:Wait() end
	return c:FindFirstChild("Gun")
end

local function shootMurderer()
	if shootingBusy then return false end
	local now = os.clock(); if (now - lastShotT) < ShootConfig.ShotCooldown then return false end
	shootingBusy = true
	local ok, fired = pcall(function()
		local gun = ensureGunEquipped(); if not (gun and gun:IsA("Tool")) then return false end
		local rem = gun:FindFirstChild("Shoot", true); if not (rem and rem:IsA("RemoteEvent")) then return false end
		local mc = getMurdererChar(); local lt = getAimPart(mc); local root = getRoot()
		if not (lt and lt:IsA("BasePart") and root and isCharAlive(mc)) then return false end
		local orig = lt.Position; if (orig - root.Position).Magnitude > ShootConfig.MaxShotDistance then return false end
		local tgt = getAimPosition(lt); lastShotT = os.clock()
		local lookTarget = (tgt - orig).Magnitude > 0.001 and tgt or (orig + Vector3.new(0, 0, -1))
		rem:FireServer(CFrame.lookAt(orig, lookTarget), CFrame.new(tgt))
		return true
	end)
	shootingBusy = false
	return ok and fired == true
end

local function setShootEnabled(on: boolean)
	if isClosed then return end
	shootEnabled = on; shootRunId += 1; local myRun = shootRunId
	setSwitchVisual(ShootSwitch, ShootKnob, on)
	if not on then if murdererTrackConn then murdererTrackConn:Disconnect(); murdererTrackConn = nil end; table.clear(aimSamples); return end
	if not murdererTrackConn then murdererTrackConn = RunService.Heartbeat:Connect(updateAimTrack) end
	task.spawn(function()
		while shootEnabled and myRun == shootRunId and not isClosed do
			if isBagStrictlyFull() and isCharAlive(getChar()) and not murdererIsDead() and os.clock() >= aimTeleportUntil then shootMurderer() end
			task.wait(0.1)
		end
	end)
end

ShootSwitch.Activated:Connect(function() playUiSound(ClickSound); setShootEnabled(not shootEnabled) end)

-- === Kill All ===
local KillAll = {
	Enabled = false, Running = false, RunId = 0, AnchorCFrame = nil :: CFrame?,
	LastEquipTick = 0, LastAttackTick = 0, Connection = nil :: RBXScriptConnection?, StateConn = nil :: RBXScriptConnection?,
	SavedStates = ({} :: { [Enum.HumanoidStateType]: boolean }), Cooldown = 0.25,
}
local RAGDOLL_STATES = { Enum.HumanoidStateType.FallingDown, Enum.HumanoidStateType.Ragdoll, Enum.HumanoidStateType.Physics, Enum.HumanoidStateType.GettingUp }

local function lockRagdollStates(hum: Humanoid)
	table.clear(KillAll.SavedStates)
	for _, st in ipairs(RAGDOLL_STATES) do pcall(function() KillAll.SavedStates[st] = hum:GetStateEnabled(st); hum:SetStateEnabled(st, false) end) end
	pcall(function() hum.PlatformStand = false; hum.Sit = false; hum.AutoRotate = false end)
	if KillAll.StateConn then KillAll.StateConn:Disconnect(); KillAll.StateConn = nil end
	KillAll.StateConn = hum.StateChanged:Connect(function(_, newState)
		if not KillAll.Running or not KillAll.Enabled then return end
		if newState == Enum.HumanoidStateType.Physics or newState == Enum.HumanoidStateType.Ragdoll or newState == Enum.HumanoidStateType.FallingDown then
			pcall(function() hum.PlatformStand = false; hum:ChangeState(Enum.HumanoidStateType.Running) end)
		end
	end)
end

local function unlockRagdollStates(hum: Humanoid?)
	if KillAll.StateConn then KillAll.StateConn:Disconnect(); KillAll.StateConn = nil end
	if hum and hum.Parent then
		for st, enabled in pairs(KillAll.SavedStates) do pcall(function() hum:SetStateEnabled(st, enabled) end) end
		pcall(function() hum.PlatformStand = false; hum.AutoRotate = true end)
	end
	table.clear(KillAll.SavedStates)
end

local function findKillAllKnife(): (Tool?, boolean)
	local char = LocalPlayer.Character
	if char then for _, item in ipairs(char:GetChildren()) do if item:IsA("Tool") and (item.Name == "Knife" or item:GetAttribute("IsKnife") == true) and item:GetAttribute("Disabled") ~= true then return item, true end end end
	local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
	if backpack then for _, item in ipairs(backpack:GetChildren()) do if item:IsA("Tool") and (item.Name == "Knife" or item:GetAttribute("IsKnife") == true) and item:GetAttribute("Disabled") ~= true then return item, false end end end
	return nil, false
end

local function getKillAllTargets()
	local targets = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= LocalPlayer and p.Parent and p.Character then
			local roleEntry = roundRolesCache[p.Name]
			local isDead = roleEntry and roleEntry.Dead == true
			local invalidRole = next(roundRolesCache) ~= nil and (not roleEntry or not roleEntry.Role or roleEntry.Role == "")
			if not isDead and not invalidRole then
				local hum = p.Character:FindFirstChildOfClass("Humanoid")
				local root = p.Character:FindFirstChild("HumanoidRootPart") or p.Character:FindFirstChild("UpperTorso") or p.Character:FindFirstChild("Torso") or p.Character:FindFirstChild("Head")
				if hum and hum.Health > 0 and root and root:IsA("BasePart") then table.insert(targets, { Player = p, Humanoid = hum, Root = root }) end
			end
		end
	end
	return targets
end

local function triggerKillAllHit(knife: Tool, targetPart: BasePart)
	pcall(function() knife:Activate() end)
	local events = knife:FindFirstChild("Events")
	local stabEvent = (events and events:FindFirstChild("KnifeStabbed")) or knife:FindFirstChild("KnifeStabbed", true)
	if stabEvent and stabEvent:IsA("RemoteEvent") then pcall(function() stabEvent:FireServer() end) end
	local handleEvent = (events and events:FindFirstChild("HandleTouched")) or knife:FindFirstChild("HandleTouched", true)
	if handleEvent and handleEvent:IsA("RemoteEvent") then pcall(function() handleEvent:FireServer(targetPart) end) end
	local handle = knife:FindFirstChild("Handle")
	if handle and handle:IsA("BasePart") and typeof(firetouchinterest) == "function" then
		pcall(function() firetouchinterest(handle, targetPart, 0); firetouchinterest(handle, targetPart, 1) end)
	end
end

function KillAll:StopLoop()
	self.Running = false
	if self.Connection then self.Connection:Disconnect(); self.Connection = nil end
	local char = LocalPlayer.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	unlockRagdollStates(hum)
	if self.AnchorCFrame and hrp and hrp.Parent then
		pcall(function() hrp.CFrame = self.AnchorCFrame; hrp.AssemblyLinearVelocity = Vector3.zero; hrp.AssemblyAngularVelocity = Vector3.zero end)
	end
	self.AnchorCFrame = nil
end

function KillAll:StartLoop()
	if self.Running or isClosed or not isBagStrictlyFull() then return end
	local char = LocalPlayer.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not hrp or not hum or hum.Health <= 0 or not findKillAllKnife() then return end
	self.Running = true; self.AnchorCFrame = hrp.CFrame; lockRagdollStates(hum)
	local attackCooldown = self.Cooldown
	self.Connection = RunService.Heartbeat:Connect(function()
		if not self.Running or not self.Enabled or isClosed or not isBagStrictlyFull() then self:StopLoop(); return end
		char = LocalPlayer.Character; hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?; hum = char and char:FindFirstChildOfClass("Humanoid")
		if not char or not hrp or not hum or hum.Health <= 0 then self:StopLoop(); return end
		local currentKnife, equipped = findKillAllKnife(); if not currentKnife then self:StopLoop(); return end
		local targets = getKillAllTargets(); if #targets == 0 then self:StopLoop(); return end
		if not equipped and (tick() - self.LastEquipTick) >= 0.08 then self.LastEquipTick = tick(); pcall(function() hum:EquipTool(currentKnife) end); return end
		if (tick() - self.LastAttackTick) < attackCooldown then return end
		local anchor = self.AnchorCFrame or hrp.CFrame; local strikePoint = anchor.Position + (anchor.LookVector * 1.8)
		pcall(function() hrp.CFrame = CFrame.lookAt(anchor.Position, strikePoint); hrp.AssemblyLinearVelocity = Vector3.zero; hrp.AssemblyAngularVelocity = Vector3.zero end)
		for _, target in ipairs(targets) do
			if target.Humanoid.Health > 0 and target.Root.Parent then
				pcall(function() if not target.Root.Anchored then target.Root.CFrame = CFrame.new(strikePoint); target.Root.AssemblyLinearVelocity = Vector3.zero; target.Root.AssemblyAngularVelocity = Vector3.zero end end)
				triggerKillAllHit(currentKnife, target.Root)
			end
		end
		self.LastAttackTick = tick()
	end)
end

function KillAll:SetEnabled(on: boolean)
	if isClosed then return end
	self.Enabled = on; self.RunId += 1; local myRun = self.RunId; setSwitchVisual(KillAllSwitch, KillAllKnob, on)
	if not on then self:StopLoop(); return end
	task.spawn(function()
		while self.Enabled and myRun == self.RunId and not isClosed do
			if isBagStrictlyFull() and isCharAlive(LocalPlayer.Character) then if not self.Running then self:StartLoop() end
			elseif self.Running then self:StopLoop() end
			task.wait(0.2)
		end
		if myRun == self.RunId then self:StopLoop() end
	end)
end

KillAllSwitch.Activated:Connect(function() playUiSound(ClickSound); KillAll:SetEnabled(not KillAll.Enabled) end)
AutoFarmSwitch.Activated:Connect(function() playUiSound(ClickSound); if autoFarmEnabled then stopAutoFarm("Status: Stopped") else startAutoFarm() end end)

-- === Anti-Fling (кэшированный, с обходом на время активного Fling) ===
local antiFlingParts: { BasePart } = {}
local AntiFling = {
	enabled = true,
	flingBypass = false,
	MAX_HORIZONTAL = 60,
	MAX_UP = 80,
	MAX_ANGULAR = 15,
	HEAVY = PhysicalProperties.new(100, 0.3, 0.5),
	LIGHT = PhysicalProperties.new(0.7, 0.3, 0.5),
	conns = {},
	charConn = nil,
	descConn = nil,
}

local function rebuildAntiFlingParts(char: Model?)
	table.clear(antiFlingParts)
	if not char then return end
	for _, d in ipairs(char:GetDescendants()) do
		if d:IsA("BasePart") then
			table.insert(antiFlingParts, d)
			if AntiFling.enabled and not AntiFling.flingBypass then d.CustomPhysicalProperties = AntiFling.HEAVY end
		end
	end
end

function AntiFling.clampPart(part: BasePart)
	local v = part.AssemblyLinearVelocity; local h = Vector3.new(v.X, 0, v.Z); local vy = v.Y; local changed = false
	if h.Magnitude > AntiFling.MAX_HORIZONTAL then h = h.Unit * AntiFling.MAX_HORIZONTAL; changed = true end
	if vy > AntiFling.MAX_UP then vy = AntiFling.MAX_UP; changed = true end
	if changed then part.AssemblyLinearVelocity = Vector3.new(h.X, vy, h.Z) end
	local w = part.AssemblyAngularVelocity
	if w.Magnitude > AntiFling.MAX_ANGULAR then part.AssemblyAngularVelocity = w.Unit * AntiFling.MAX_ANGULAR end
end

function AntiFling.setWeight(heavy: boolean)
	for _, d in ipairs(antiFlingParts) do
		if d and d.Parent then d.CustomPhysicalProperties = heavy and AntiFling.HEAVY or AntiFling.LIGHT end
	end
end

function AntiFling.setFlingBypass(bypass: boolean)
	AntiFling.flingBypass = bypass
	local char = LocalPlayer.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if hrp then
		pcall(function()
			hrp.CustomPhysicalProperties = bypass and AntiFling.LIGHT or (AntiFling.enabled and AntiFling.HEAVY or AntiFling.LIGHT)
		end)
	end
end

function AntiFling.onCharacterAdded(char: Model)
	task.wait()
	if isClosed then return end
	rebuildAntiFlingParts(char)
	if AntiFling.descConn then AntiFling.descConn:Disconnect() end
	AntiFling.descConn = char.DescendantAdded:Connect(function(d)
		if d:IsA("BasePart") and not isClosed then
			table.insert(antiFlingParts, d)
			if AntiFling.enabled and not AntiFling.flingBypass then d.CustomPhysicalProperties = AntiFling.HEAVY end
		end
	end)
end

function AntiFling.setEnabled(on: boolean)
	AntiFling.enabled = on
	if not AntiFling.flingBypass then AntiFling.setWeight(on) end
	setSwitchVisual(AntiFlingSwitch, AntiFlingKnob, on)
end

table.insert(AntiFling.conns, RunService.Stepped:Connect(function()
	if not AntiFling.enabled or AntiFling.flingBypass or isClosed then return end
	for i = #antiFlingParts, 1, -1 do
		local part = antiFlingParts[i]
		if part and part.Parent then if not part.Anchored then AntiFling.clampPart(part) end
		else table.remove(antiFlingParts, i) end
	end
end))

AntiFling.charConn = player.CharacterAdded:Connect(AntiFling.onCharacterAdded)
if player.Character then task.spawn(AntiFling.onCharacterAdded, player.Character) end
AntiFlingSwitch.Activated:Connect(function() playUiSound(ClickSound); AntiFling.setEnabled(not AntiFling.enabled) end)
AntiFling.setEnabled(true)

-- === Fling Sheriff / Fling Murderer (Orbit из примера) ===
local flingActive = false
local flingRunId = 0
local flingWorkerTask: thread? = nil
local flingHeartbeatConn: RBXScriptConnection? = nil
local flingSteppedConn: RBXScriptConnection? = nil
local flingSavedGravity = workspace.Gravity
local flingSavedPos: CFrame? = nil
local flingSavedCanCollide: { [BasePart]: boolean } = {}
local flingSavedMassless: { [BasePart]: boolean } = {}
local flingTargetSavedCollide: { [BasePart]: boolean } = {}
local flingDisabledConstraints: { [NoCollisionConstraint]: boolean } = {}

local FLING_RAPID_MULT = 4
local FLING_BURST_RETRY = true
local FLING_SUPPRESS_AF = true

local function findPlayerByRole(targetRole: string): Player?
	local wanted = string.lower(targetRole)
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer then
			local entry = roundRolesCache[plr.Name]
			local cacheRole = entry and string.lower(entry.Role or "") or ""
			local cacheDead = entry and entry.Dead == true
			local attrRole = string.lower(tostring(plr:GetAttribute("Role") or ""))
			local attrDead = plr:GetAttribute("Dead") == true
			if not cacheDead and not attrDead and (cacheRole == wanted or attrRole == wanted) and isAliveCharacter(plr.Character) then
				return plr
			end
		end
	end
	for name, entry in pairs(playerRoundData) do
		if type(entry) == "table" and not isDeadEntry(entry) and string.lower(tostring(entry.Role or "")) == wanted then
			local plr = entry.Player
			if not plr and type(entry.UserId) == "number" then
				for _, p in ipairs(Players:GetPlayers()) do if p.UserId == entry.UserId then plr = p; break end end
			end
			if not plr then plr = Players:FindFirstChild(entry.PlayerName or name) end
			if plr and plr ~= LocalPlayer and isAliveCharacter(plr.Character) then
				return plr
			end
		end
	end
	local toolName = (wanted == "murderer") and "Knife" or "Gun"
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer and isAliveCharacter(plr.Character) then
			local bp = plr:FindFirstChildOfClass("Backpack")
			if plr.Character:FindFirstChild(toolName) or (bp and bp:FindFirstChild(toolName)) then
				return plr
			end
		end
	end
	return nil
end

local function cleanupOrbitForces(root: BasePart?)
	if not root then return end
	for _, name in ipairs({ "DeltaFlingBAV", "DeltaFlingAtt", "DeltaFlingLV" }) do
		local obj = root:FindFirstChild(name)
		if obj then pcall(function() obj:Destroy() end) end
	end
end

local function disconnectOrbitLoops()
	if flingHeartbeatConn then flingHeartbeatConn:Disconnect(); flingHeartbeatConn = nil end
	if flingSteppedConn then flingSteppedConn:Disconnect(); flingSteppedConn = nil end
end

local function restoreOrbitTargetCollide()
	for part, state in pairs(flingTargetSavedCollide) do
		if part and part.Parent then
			pcall(function() part.CanCollide = state end)
		end
	end
	table.clear(flingTargetSavedCollide)
end

local function restoreOrbitConstraints()
	for item, oldEnabled in pairs(flingDisabledConstraints) do
		if item and item.Parent then
			pcall(function() item.Enabled = oldEnabled end)
		end
	end
	table.clear(flingDisabledConstraints)
end

local function suppressOrbitAntiFling(myChar: Model?, targetChar: Model?)
	if not FLING_SUPPRESS_AF then return end
	if myChar then
		for _, obj in ipairs(myChar:GetDescendants()) do
			if obj:IsA("NoCollisionConstraint") and obj.Enabled then
				if flingDisabledConstraints[obj] == nil then flingDisabledConstraints[obj] = obj.Enabled end
				pcall(function() obj.Enabled = false end)
			elseif (obj:IsA("BodyVelocity") or obj:IsA("LinearVelocity")) and obj.Name ~= "DeltaFlingLV" then
				pcall(function() obj:Destroy() end)
			end
		end
		local myHum = myChar:FindFirstChildOfClass("Humanoid")
		if myHum and myHum.Sit then myHum.Sit = false end
	end
	if targetChar then
		local tHum = targetChar:FindFirstChildOfClass("Humanoid")
		if tHum and tHum.Sit then tHum.Sit = false end
		for _, part in ipairs(targetChar:GetDescendants()) do
			if part:IsA("BasePart") then
				if flingTargetSavedCollide[part] == nil then flingTargetSavedCollide[part] = part.CanCollide end
				if not part.CanCollide then
					pcall(function() part.CanCollide = true end)
				end
			end
		end
	end
end

local function pickOrbitAnchorPart(targetChar: Model?, cycleIdx: number): BasePart?
	if not targetChar then return nil end
	local order = { "HumanoidRootPart", "UpperTorso", "Torso", "Head" }
	local partName = order[((cycleIdx - 1) % #order) + 1]
	local found = targetChar:FindFirstChild(partName) or targetChar:FindFirstChild("HumanoidRootPart")
	return (found and found:IsA("BasePart")) and found or nil
end

local function stopFling(msg: string?)
	flingActive = false
	flingRunId += 1
	if flingWorkerTask then
		pcall(function() task.cancel(flingWorkerTask) end)
		flingWorkerTask = nil
	end
	disconnectOrbitLoops()
	restoreOrbitTargetCollide()
	restoreOrbitConstraints()

	local char = LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")

	cleanupOrbitForces(root)
	if root and root.Parent then
		pcall(function()
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
			if flingSavedPos then root.CFrame = flingSavedPos end
		end)
	end
	if hum and hum.Parent then
		pcall(function()
			hum.PlatformStand = false
			hum:ChangeState(Enum.HumanoidStateType.GettingUp)
		end)
	end
	pcall(function() workspace.Gravity = flingSavedGravity end)

	if char then
		for part, state in pairs(flingSavedCanCollide) do
			if part and part.Parent then pcall(function() part.CanCollide = state end) end
		end
		for part, state in pairs(flingSavedMassless) do
			if part and part.Parent then pcall(function() part.Massless = state end) end
		end
	end
	table.clear(flingSavedCanCollide)
	table.clear(flingSavedMassless)
	flingSavedPos = nil

	AntiFling.setFlingBypass(false)
	if msg then setFlingStatusText(msg) end
end

local function runOrbitBurst(runId: number, target: Player, cycleIdx: number)
	local myChar = LocalPlayer.Character
	local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart") :: BasePart?
	local myHum = myChar and myChar:FindFirstChildOfClass("Humanoid")
	local anchor = pickOrbitAnchorPart(target.Character, cycleIdx)
	if not (myRoot and myHum and anchor) then return end

	disconnectOrbitLoops()
	cleanupOrbitForces(myRoot)

	for _, part in ipairs(myChar:GetDescendants()) do
		if part:IsA("BasePart") then
			if flingSavedCanCollide[part] == nil then flingSavedCanCollide[part] = part.CanCollide end
			if flingSavedMassless[part] == nil then flingSavedMassless[part] = part.Massless end
			part.CanCollide = (part == myRoot)
			part.Massless = false
		end
	end

	workspace.Gravity = 0
	myHum.PlatformStand = true
	pcall(function() myHum:ChangeState(Enum.HumanoidStateType.Physics) end)

	local att = Instance.new("Attachment")
	att.Name = "DeltaFlingAtt"
	att.Parent = myRoot

	local bav = Instance.new("BodyAngularVelocity")
	bav.Name = "DeltaFlingBAV"
	bav.AngularVelocity = Vector3.new(24000 * FLING_RAPID_MULT, 36000 * FLING_RAPID_MULT, 24000 * FLING_RAPID_MULT)
	bav.MaxTorque = Vector3.new(math.huge, math.huge, math.huge)
	bav.P = math.huge
	bav.Parent = myRoot

	local lv = Instance.new("LinearVelocity")
	lv.Name = "DeltaFlingLV"
	lv.Attachment0 = att
	lv.MaxForce = math.huge
	lv.VectorVelocity = Vector3.zero
	lv.Parent = myRoot

	local burstStart = os.clock()
	local phase = 0
	local duration = (FLING_RAPID_MULT == 4) and 0.65 or 1.35

	flingSteppedConn = RunService.Stepped:Connect(function()
		if not flingActive or runId ~= flingRunId or isClosed then return end
		suppressOrbitAntiFling(LocalPlayer.Character, target.Character)
	end)

	flingHeartbeatConn = RunService.Heartbeat:Connect(function(dt)
		if not flingActive or runId ~= flingRunId or isClosed then return end
		local curAnchor = pickOrbitAnchorPart(target.Character, cycleIdx)
		local curMyRoot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not (target.Parent and curAnchor and curMyRoot and isAliveCharacter(target.Character)) then return end

		local t = os.clock()
		phase += dt * 36 * (FLING_RAPID_MULT == 4 and 1.35 or 1)
		local vel = curAnchor.AssemblyLinearVelocity

		local angle = t * 26 * (FLING_RAPID_MULT == 4 and 1.3 or 1)
		local radius = 1.0 + math.abs(math.sin(t * 10)) * 2.0
		local orbitPos = curAnchor.Position
			+ Vector3.new(vel.X * 0.18, 0.7 + math.sin(t * 6) * 0.8, vel.Z * 0.18)
			+ Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)

		local tangent = Vector3.new(-math.sin(angle), 0.35, math.cos(angle)).Unit
		local speed = (700 + math.abs(math.cos(t * 12)) * 450) * (FLING_RAPID_MULT == 4 and 1.4 or 1)
		local thrust = tangent * speed + Vector3.new(0, 240, 0)

		pcall(function()
			curMyRoot.CFrame = CFrame.new(orbitPos) * CFrame.Angles(phase * 0.7, phase * 1.6, phase * 0.5)
			lv.VectorVelocity = thrust
			curMyRoot.AssemblyLinearVelocity = thrust
			curMyRoot.AssemblyAngularVelocity = Vector3.new(28000, 44000, 28000) * (FLING_RAPID_MULT == 4 and 1.4 or 1)
		end)

		if (t - burstStart) > duration then
			disconnectOrbitLoops()
		end
	end)

	task.wait(duration + 0.05)
end

local function flingRoleTarget(targetRole: string)
	if isClosed then return end
	if flingActive then
		stopFling("Fling Status: Stopped")
		return
	end

	local targetPlr = findPlayerByRole(targetRole)
	if not targetPlr then
		setFlingStatusText(("Fling Status: %s not found"):format(targetRole))
		return
	end

	local myChar = LocalPlayer.Character
	local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart") :: BasePart?
	local myHum = myChar and myChar:FindFirstChildOfClass("Humanoid")
	if not (myRoot and myHum and isAliveCharacter(myChar)) then
		setFlingStatusText("Fling Status: No character")
		return
	end

	if autoFarmEnabled then
		stopAutoFarm("Status: Stopped for Fling")
	end

	flingActive = true
	flingRunId += 1
	local myRun = flingRunId
	flingSavedPos = myRoot.CFrame
	flingSavedGravity = workspace.Gravity
	table.clear(flingSavedCanCollide)
	table.clear(flingSavedMassless)
	restoreOrbitTargetCollide()
	restoreOrbitConstraints()
	AntiFling.setFlingBypass(true)

	flingWorkerTask = task.spawn(function()
		local cycle = 0
		local maxCycles = (FLING_RAPID_MULT == 4) and 16 or 8
		while flingActive and myRun == flingRunId and not isClosed and targetPlr.Parent and isAliveCharacter(targetPlr.Character) do
			cycle += 1
			setFlingStatusText(("Fling Status: Orbit #%d/%d -> %s (%s)"):format(cycle, maxCycles, targetRole, targetPlr.Name))
			runOrbitBurst(myRun, targetPlr, cycle)

			if not flingActive or myRun ~= flingRunId or isClosed then break end
			if not FLING_BURST_RETRY then
				stopFling("Fling Status: Cycle done")
				return
			end

			disconnectOrbitLoops()
			local root = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				cleanupOrbitForces(root)
				pcall(function()
					root.AssemblyLinearVelocity = Vector3.zero
					root.AssemblyAngularVelocity = Vector3.zero
				end)
			end
			task.wait((FLING_RAPID_MULT == 4) and 0.08 or 0.28)
			if cycle >= maxCycles then
				stopFling("Fling Status: Done")
				return
			end
		end
		if flingActive and myRun == flingRunId then
			stopFling("Fling Status: Target unavailable")
		end
	end)
end

FlingSheriffBtn.Activated:Connect(function()
	playUiSound(ClickSound)
	flingRoleTarget("Sheriff")
end)

FlingMurdererBtn.Activated:Connect(function()
	playUiSound(ClickSound)
	flingRoleTarget("Murderer")
end)

-- === Auto Pick Gun ===
do
	local PICK_GUN_NAME, PICK_GUN_INTERVAL = "GunDrop", 0.2
	local pickGunEnabled, pickGunRunId = false, 0
	local pickGunWeld: WeldConstraint? = nil; local pickGunTarget: BasePart? = nil; local pickGunOrig = nil
	local _, PickGunSwitch, PickGunKnob = makeSwitchRow(FarmPanel, "AutoPickGun", "Auto Pick Gun", 9, false)
	local function clearPickGun()
		if pickGunWeld then pickGunWeld:Destroy(); pickGunWeld = nil end
		if pickGunTarget and pickGunOrig then pickGunTarget.CanCollide = pickGunOrig.CanCollide; pickGunTarget.Massless = pickGunOrig.Massless end
		pickGunTarget, pickGunOrig = nil, nil
	end
	PickGunSwitch.Activated:Connect(function()
		playUiSound(ClickSound); pickGunEnabled = not pickGunEnabled; setSwitchVisual(PickGunSwitch, PickGunKnob, pickGunEnabled); pickGunRunId += 1
		local myRun = pickGunRunId
		if pickGunEnabled then
			task.spawn(function()
				while pickGunEnabled and myRun == pickGunRunId and not isClosed do
					local char = player.Character; local root = char and char:FindFirstChild("HumanoidRootPart"); local humanoid = char and char:FindFirstChildOfClass("Humanoid")
					if root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 then
						if pickGunWeld and pickGunWeld.Part0 ~= root then clearPickGun() end
						if pickGunTarget and not pickGunTarget:IsDescendantOf(workspace) then clearPickGun() end
						if not pickGunTarget then
							local gun = workspace:FindFirstChild(PICK_GUN_NAME, true)
							if gun and gun:IsA("BasePart") then
								pickGunOrig = { CanCollide = gun.CanCollide, Massless = gun.Massless }; pickGunTarget = gun
								gun.CanCollide = false; gun.Massless = true; gun.CFrame = root.CFrame
								local weld = Instance.new("WeldConstraint"); weld.Part0 = root; weld.Part1 = gun; weld.Parent = gun; pickGunWeld = weld
							end
						end
					elseif pickGunTarget then clearPickGun() end
					task.wait(PICK_GUN_INTERVAL)
				end
				if myRun == pickGunRunId then clearPickGun() end
			end)
		else clearPickGun() end
	end)
end

AvoidMurdererSwitch.Activated:Connect(function() playUiSound(ClickSound); avoidMurdererEnabled = not avoidMurdererEnabled; setSwitchVisual(AvoidMurdererSwitch, AvoidMurdererKnob, avoidMurdererEnabled) end)

-- === Сворачивание, анимации, перетаскивание (DragHandle + MiniPill) ===
local dragging = false
local dragTarget: GuiObject? = nil
local dragInputType: Enum.UserInputType? = nil
local dragStart = Vector3.zero
local startPos = UDim2.new()
local pillDragged = false

local WindowScale = Window:FindFirstChildOfClass("UIScale") :: UIScale
local WINDOW_OPEN_INFO = TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local WINDOW_CLOSE_INFO = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local windowAnimId = 0

local function openWindowAnimated()
	windowAnimId += 1
	Window.Visible = true
	if WindowScale then
		WindowScale.Scale = 0.92
		TweenService:Create(WindowScale, WINDOW_OPEN_INFO, { Scale = 1 }):Play()
	end
end

local function closeWindowAnimated(onDone: (() -> ())?)
	windowAnimId += 1; local myId = windowAnimId
	if not WindowScale then Window.Visible = false; if onDone then onDone() end; return end
	local tw = TweenService:Create(WindowScale, WINDOW_CLOSE_INFO, { Scale = 0.92 })
	tw.Completed:Connect(function(state)
		if state == Enum.PlaybackState.Completed and myId == windowAnimId then Window.Visible = false; if onDone then onDone() end end
	end)
	tw:Play()
end

MinimizeBtn.Activated:Connect(function()
	if isClosed then return end
	dragging = false; dragTarget = nil; dragInputType = nil; playUiSound(ClickSound)
	MiniPill.Position = UDim2.fromScale(0.5, 0.15)
	closeWindowAnimated(function() if not isClosed then MiniPill.Visible = true end end)
end)

MiniPill.Activated:Connect(function()
	if isClosed or pillDragged then pillDragged = false; return end
	MiniPill.Visible = false; openWindowAnimated(); playUiSound(ClickSound)
end)

local slidingSpeed = false

local function updateSpeedFromInput(inputPosX: number)
	FarmPanel.ScrollingEnabled = false
	local absPos = SliderTrack.AbsolutePosition.X; local absSize = math.max(1, SliderTrack.AbsoluteSize.X)
	local alpha = math.clamp((inputPosX - absPos) / absSize, 0, 1)
	farmSpeed = math.clamp(math.floor(CONFIG.FarmSpeedMin + alpha * (CONFIG.FarmSpeedMax - CONFIG.FarmSpeedMin) + 0.5), CONFIG.FarmSpeedMin, CONFIG.FarmSpeedMax)
	SliderFill.Size = UDim2.new((farmSpeed - CONFIG.FarmSpeedMin) / (CONFIG.FarmSpeedMax - CONFIG.FarmSpeedMin), 0, 1, 0)
	SpeedHeader.Text = ("Farm Speed: %d studs/s"):format(farmSpeed)
end

SliderTrack.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		slidingSpeed = true; updateSpeedFromInput(input.Position.X)
	end
end)

local DragHandle = Instance.new("TextButton")
DragHandle.Name = "DragHandle"
DragHandle.Size = UDim2.fromScale(0.52, 0.13)
DragHandle.Position = UDim2.fromScale(0.26, 0.015)
DragHandle.BackgroundTransparency = 1
DragHandle.Text = ""
DragHandle.AutoButtonColor = false
DragHandle.Active = true
DragHandle.ZIndex = 10
DragHandle.Parent = Window

local function attachDrag(guiObj: GuiObject, target: GuiObject)
	guiObj.Active = true
	guiObj.InputBegan:Connect(function(input)
		if dragging or isClosed then return end
		local t = input.UserInputType
		if t ~= Enum.UserInputType.MouseButton1 and t ~= Enum.UserInputType.Touch then return end
		dragging = true
		dragTarget = target
		dragInputType = t
		dragStart = input.Position
		startPos = target.Position
		if target == MiniPill then pillDragged = false end
	end)
end

attachDrag(DragHandle, Window)
attachDrag(TitleLabel, Window)
attachDrag(MiniPill, MiniPill)

local ChangedConn = UserInputService.InputChanged:Connect(function(input)
	if isClosed then return end
	local t = input.UserInputType
	if slidingSpeed and (t == Enum.UserInputType.MouseMovement or t == Enum.UserInputType.Touch) then
		updateSpeedFromInput(input.Position.X)
		return
	end
	if slidingTeleportSpeed and (t == Enum.UserInputType.MouseMovement or t == Enum.UserInputType.Touch) then
		updateTeleportSpeedFromInput(input.Position.X)
		return
	end
	if dragging and dragTarget and t == dragInputType then
		local delta = input.Position - dragStart
		if dragTarget == MiniPill and delta.Magnitude > 8 then pillDragged = true end
		dragTarget.Position = UDim2.new(
			startPos.X.Scale,
			startPos.X.Offset + delta.X,
			startPos.Y.Scale,
			startPos.Y.Offset + delta.Y
		)
	end
end)

local EndedConn = UserInputService.InputEnded:Connect(function(input)
	FarmPanel.ScrollingEnabled = true
	local t = input.UserInputType
	if t == dragInputType or t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
		dragging = false
		dragTarget = nil
		dragInputType = nil
		slidingSpeed = false
		slidingTeleportSpeed = false
	end
end)

-- === Фоновый цикл (разгруженный) ===
local lastPruneTime, lastMurdererScan, lastLiveStateCheck, lastEspRefresh, lastTracerRefresh = 0, 0, 0, 0, 0
local LiveSyncConn = RunService.Heartbeat:Connect(function()
	if isClosed then return end
	local now = os.clock()
	if now - lastMurdererScan >= CONFIG.MurdererScanInterval then lastMurdererScan = now; refreshMurdererPositions() end
	if now - lastLiveStateCheck >= CONFIG.LiveStateCheckInterval then lastLiveStateCheck = now; syncLiveStateNow(false) end
	if espSnowTokenEnabled and (now - lastEspRefresh >= 0.5) then lastEspRefresh = now; refreshSnowTokenEsp() end
	if (RoleEsp.Murderer or RoleEsp.Sheriff or RoleEsp.Hero or RoleEsp.Innocent) and (now - RoleEsp.lastRefresh >= 0.25) then RoleEsp.lastRefresh = now; RoleEsp.refresh() end
	if espTracerEnabled and (now - lastTracerRefresh >= 0.08) then lastTracerRefresh = now; refreshTracerEsp() end
	if now - lastPruneTime >= 1.0 then
		lastPruneTime = now; pruneExpiredRoles(now)
		for inst, exp in pairs(collectedCoins) do if typeof(inst) ~= "Instance" or not inst.Parent or now >= exp then collectedCoins[inst] = nil end end
	end
	if cachedCoinContainer and not isValidCoinContainer(cachedCoinContainer) then
		cachedCoinContainer = nil; activeCoinContainerRef = nil; roundActive = false
		invalidateFarmSession("Status: CoinContainer removed — waiting")
	end
end)

local WorkspaceAddedConn = workspace.DescendantAdded:Connect(function(desc)
	if not isClosed and desc.Name == "CoinContainer" then
		bindCoinContainer(desc); syncLiveStateNow(false)
		if espSnowTokenEnabled then refreshSnowTokenEsp() end
	end
end)

local InvConn: RBXScriptConnection? = nil
local invEventInst = InventoryRemotes and InventoryRemotes:FindFirstChild("InventoryDataChanged")
if invEventInst then
	if invEventInst:IsA("BindableEvent") then InvConn = invEventInst.Event:Connect(function(_, changedItem) if changedItem == CurrencyName or changedItem == nil then UpdateCurrencyLabels() end end)
	elseif invEventInst:IsA("RemoteEvent") then InvConn = invEventInst.OnClientEvent:Connect(function(_, changedItem) if changedItem == CurrencyName or changedItem == nil then UpdateCurrencyLabels() end end) end
end

local CoinCollectedConn = CoinCollectedRemote and CoinCollectedRemote:IsA("RemoteEvent")
	and CoinCollectedRemote.OnClientEvent:Connect(function(bagId, currentCoins, maxCoins, _)
		local prevCoins = currentBagCoins; local newCoins = tonumber(currentCoins) or prevCoins; local delta = newCoins - prevCoins
		SetBagCount(newCoins, maxCoins)
		if delta > 0 then showCoinToast(delta) end
		if bagId and type(currentCoins) == "number" and type(maxCoins) == "number" and maxCoins > 0 and currentCoins >= maxCoins then BagCaption.Text = "FULL!" end
	end) or nil

local CoinsStartedConn = CoinsStartedRemote and CoinsStartedRemote:IsA("RemoteEvent")
	and CoinsStartedRemote.OnClientEvent:Connect(function(bagsData)
		resetRoundState(nil, true); hasReceivedRoleData = true; roundActive = true
		if type(bagsData) == "table" then
			for _, info in pairs(bagsData) do if type(info) == "table" and type(info.Max) == "number" and info.Max > 0 then bagMax = info.Max; break end end
		end
		SetBagCount(0, bagMax); syncLiveStateNow(false)
	end) or nil

local RespawnConn = player.CharacterAdded:Connect(function(newChar)
	cleanupFlightState(newChar); teleportReturnCFrame = nil
	if autoFarmEnabled then invalidateFarmSession("Status: Respawned — checking round") end
	syncLiveStateNow(false)
end)

local function shutdown()
	if isClosed then return end
	isClosed = true; autoFarmEnabled = false
	stopFling(nil)
	dragging = false; dragTarget = nil; dragInputType = nil; slidingSpeed = false
	espSnowTokenEnabled = false; espTracerEnabled = false
	KillAll.Enabled = false; KillAll.RunId += 1; KillAll:StopLoop()
	AntiFling.enabled = false; AntiFling.flingBypass = false
	for _, c in ipairs(AntiFling.conns) do c:Disconnect() end
	table.clear(AntiFling.conns); table.clear(antiFlingParts)
	if AntiFling.charConn then AntiFling.charConn:Disconnect() end
	if AntiFling.descConn then AntiFling.descConn:Disconnect() end
	RoleEsp.Murderer = false; RoleEsp.Sheriff = false; RoleEsp.Hero = false; RoleEsp.Innocent = false; RoleEsp.clear()
	clearEspHighlights(); clearTracerEsp()
	shootEnabled = false; shootRunId += 1
	if shootDataConn then shootDataConn:Disconnect(); shootDataConn = nil end
	if murdererTrackConn then murdererTrackConn:Disconnect(); murdererTrackConn = nil end
	farmRunId += 1; farmSessionId += 1; cleanupFlightState(player.Character)
	if containerRemovingConn then containerRemovingConn:Disconnect(); containerRemovingConn = nil end
	for _, c in ipairs(roundConnections) do c:Disconnect() end; table.clear(roundConnections)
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
	if isClosed then return end
	playUiSound(ClickSound)
	closeWindowAnimated(function() shutdown(); if ScreenGui and ScreenGui.Parent then ScreenGui:Destroy() end end)
end)
ScreenGui.Destroying:Connect(shutdown)

syncLiveStateNow(false)
selectTab("Farm")
openWindowAnimated()
playUiSound(ClickSound)
end

startMM2Logic()
