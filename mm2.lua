-- Christmas Hub + Snow Token counter + Bag counter + AutoFarm MM2
-- Executor: Delta (Android)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Stats = game:GetService("Stats")

local LocalPlayer = Players.LocalPlayer
local player = LocalPlayer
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

-- === Конфиг и состояние ===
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
	TargetCoins = 100000,
	GingersprayImage = "rbxassetid://11314183959",
	FallbackSnowTokenIcon = "rbxassetid://11314183959",
	UndergroundSurfaceMargin = 0.45,
}

local State = {
	farmSpeed = CONFIG.FarmSpeedDefault,
	autoFarmEnabled = false,
	undergroundFarmEnabled = false,
	autoGrabGunEnabled = false,
	avoidMurdererEnabled = true,
	fullBagActionActive = false,
	roundEpoch = 0,
	hasReceivedRoleData = false,
	roundActive = false,
	lastLiveStateSignature = "",
	farmSessionId = 0,
	farmRunId = 0,
	autoGrabRunId = 0,
	lastContainerSearchTime = 0,
	isClosed = false,
	bagMax = nil :: number?,
	currentBagCoins = 0,
	resolvedSnowTokenImg = "",
	OrigBagIconImage = "",
}

local roundRolesCache: { [string]: { Role: string, Dead: boolean, updatedAt: number } } = {}
local playerRoundData: { [string]: { [string]: any } } = {}
local collectedCoins: { [Instance]: number } = {}
local liveMurdererPositions: { Vector3 } = {}
local cachedCoinContainer: Instance? = nil
local activeCoinContainerRef: Instance? = nil
local containerRemovingConn: RBXScriptConnection? = nil

local roundConnections: { RBXScriptConnection } = {}
local playerDynamicConns: { [Player]: { RBXScriptConnection } } = {}

local Flight = {
	noclipParts = {} :: { BasePart },
	noclipSnapshot = {} :: { [BasePart]: boolean },
	noclipActive = false,
	noclipConn = nil :: RBXScriptConnection?,
	charDescAddedConn = nil :: RBXScriptConnection?,
	manualControlsLocked = false,
	cachedControls = nil :: any,
	animDisabled = false,
	savedAnimTracks = {} :: { { track: AnimationTrack, weight: number, speed: number } },
	animPlayedConn = nil :: RBXScriptConnection?,
	savedAnimateEnabled = nil :: boolean?,
	savedPlatformStand = nil :: boolean?,
	alignOrientation = nil :: AlignOrientation?,
	alignVelocity = nil :: LinearVelocity?,
	alignAttachment = nil :: Attachment?,
}

-- === Поиск оригинального FontFace MM2 ===
local function FindMM2FontSource()
	local roots = {
		ChristmasGui,
		PlayerGui:FindFirstChild("CrossPlatform"),
		PlayerGui:FindFirstChild("MainGUI"),
		ReplicatedStorage:FindFirstChild("MainGUI"),
	}
	local preferred = { "TitleLabel", "TextLabel", "ItemName", "Coins", "AmountLabel" }
	for _, root in ipairs(roots) do
		if root then
			for _, name in ipairs(preferred) do
				for _, desc in ipairs(root:GetDescendants()) do
					if desc:IsA("TextLabel") and desc.Name == name and desc.FontFace then
						return desc
					end
				end
			end
			for _, desc in ipairs(root:GetDescendants()) do
				if desc:IsA("TextLabel") and desc.FontFace then
					return desc
				end
			end
		end
	end
	return nil
end

local OriginalTokensFrame = nil
if ChristmasGui then
	local Main = ChristmasGui:FindFirstChild("MainEvent") and ChristmasGui.MainEvent:FindFirstChild("Main")
	if Main then
		local bpTitle = Main:FindFirstChild("BattlePass") and Main.BattlePass:FindFirstChild("Title")
		local sbTitle = Main:FindFirstChild("ShopBundles") and Main.ShopBundles:FindFirstChild("Title")
		OriginalTokensFrame = (bpTitle and bpTitle:FindFirstChild("Tokens")) or (sbTitle and sbTitle:FindFirstChild("Tokens"))
	end
end

local MM2FontSource = FindMM2FontSource()

-- === ScreenGui и интерфейс ===
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "Christmas2026_TokenHUD"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.IgnoreGuiInset = true
ScreenGui.Parent = PlayerGui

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

local RIGHT_PANEL_W = 220
local SIDEBAR_W = 88

local Window = Instance.new("Frame")
Window.Name = "Window"
Window.Size = UDim2.new(0, 524 + SIDEBAR_W, 0, 516)
Window.Position = UDim2.new(0.5, -(524 + SIDEBAR_W) // 2, 0.10, 0)
Window.BackgroundColor3 = Color3.fromRGB(154, 192, 222)
Window.BackgroundTransparency = 0.12
Window.BorderSizePixel = 0
Window.ClipsDescendants = true
Window.Active = true
Window.Parent = ScreenGui
Instance.new("UICorner", Window).CornerRadius = UDim.new(0, 10)

local WinStroke = Instance.new("UIStroke")
WinStroke.Color = Color3.fromRGB(48, 76, 108)
WinStroke.Thickness = 2.5
WinStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
WinStroke.Parent = Window

local WinGradient = Instance.new("UIGradient")
WinGradient.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(176, 210, 236)),
	ColorSequenceKeypoint.new(0.55, Color3.fromRGB(152, 190, 220)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(128, 170, 204)),
})
WinGradient.Rotation = 90
WinGradient.Parent = Window

local TabSidebar = Instance.new("Frame")
TabSidebar.Name = "TabSidebar"
TabSidebar.Position = UDim2.new(0, 8, 0, 48)
TabSidebar.Size = UDim2.new(0, SIDEBAR_W - 16, 1, -60)
TabSidebar.BackgroundColor3 = Color3.fromRGB(108, 142, 174)
TabSidebar.BackgroundTransparency = 0.15
TabSidebar.BorderSizePixel = 0
TabSidebar.ZIndex = 4
TabSidebar.Parent = Window
Instance.new("UICorner", TabSidebar).CornerRadius = UDim.new(0, 10)

local TabSidebarStroke = Instance.new("UIStroke")
TabSidebarStroke.Color = Color3.fromRGB(52, 78, 106)
TabSidebarStroke.Thickness = 1.8
TabSidebarStroke.Parent = TabSidebar

local FarmTabBtn = Instance.new("TextButton")
FarmTabBtn.Name = "TabFarm"
FarmTabBtn.Position = UDim2.new(0, 6, 0, 6)
FarmTabBtn.Size = UDim2.new(1, -12, 0, 34)
FarmTabBtn.BackgroundColor3 = Color3.fromRGB(64, 112, 152)
FarmTabBtn.Text = "Farm"
FarmTabBtn.AutoLocalize = false
FarmTabBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
FarmTabBtn.TextScaled = true
FarmTabBtn.AutoButtonColor = false
FarmTabBtn.BorderSizePixel = 0
FarmTabBtn.ZIndex = 5
FarmTabBtn.Parent = TabSidebar
Instance.new("UICorner", FarmTabBtn).CornerRadius = UDim.new(0, 7)

local FarmTab = Instance.new("Frame")
FarmTab.Name = "FarmTab"
FarmTab.Position = UDim2.new(0, SIDEBAR_W, 0, 0)
FarmTab.Size = UDim2.new(1, -SIDEBAR_W, 1, 0)
FarmTab.BackgroundTransparency = 1
FarmTab.BorderSizePixel = 0
FarmTab.ZIndex = 3
FarmTab.Parent = Window

local TAB_ACTIVE_COLOR = Color3.fromRGB(64, 112, 152)
local TAB_INACTIVE_COLOR = Color3.fromRGB(84, 110, 138)
local TABS = { Farm = { Button = FarmTabBtn, Page = FarmTab } }

local function selectTab(name: string)
	for tabName, tab in pairs(TABS) do
		local on = (tabName == name)
		tab.Page.Visible = on
		tab.Button.BackgroundColor3 = on and TAB_ACTIVE_COLOR or TAB_INACTIVE_COLOR
	end
end
FarmTabBtn.Activated:Connect(function() selectTab("Farm") end)

local MinimizeBtn = Instance.new("TextButton")
MinimizeBtn.Name = "Minimize"
MinimizeBtn.Size = UDim2.new(0, 28, 0, 28)
MinimizeBtn.Position = UDim2.new(1, -68, 0, 8)
MinimizeBtn.BackgroundColor3 = Color3.fromRGB(78, 118, 156)
MinimizeBtn.Text = "−"
MinimizeBtn.AutoLocalize = false
MinimizeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
MinimizeBtn.TextSize = 18
MinimizeBtn.BorderSizePixel = 0
MinimizeBtn.ZIndex = 5
MinimizeBtn.Parent = Window
Instance.new("UICorner", MinimizeBtn).CornerRadius = UDim.new(0, 6)

local MinStroke = Instance.new("UIStroke")
MinStroke.Color = Color3.fromRGB(40, 66, 94)
MinStroke.Thickness = 1.5
MinStroke.Parent = MinimizeBtn

local CloseBtn = Instance.new("TextButton")
CloseBtn.Name = "Close"
CloseBtn.Size = UDim2.new(0, 28, 0, 28)
CloseBtn.Position = UDim2.new(1, -34, 0, 8)
CloseBtn.BackgroundColor3 = Color3.fromRGB(176, 62, 54)
CloseBtn.Text = "X"
CloseBtn.AutoLocalize = false
CloseBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
CloseBtn.TextSize = 14
CloseBtn.BorderSizePixel = 0
CloseBtn.ZIndex = 5
CloseBtn.Parent = Window
Instance.new("UICorner", CloseBtn).CornerRadius = UDim.new(0, 6)

local CloseStroke = Instance.new("UIStroke")
CloseStroke.Color = Color3.fromRGB(58, 26, 24)
CloseStroke.Thickness = 1.5
CloseStroke.Parent = CloseBtn

local TitleLabel = Instance.new("TextLabel")
TitleLabel.Name = "BalanceTitle"
TitleLabel.Size = UDim2.new(1, -116, 0, 32)
TitleLabel.Position = UDim2.new(0, 14, 0, 10)
TitleLabel.BackgroundTransparency = 1
TitleLabel.Text = "Christmas Hub"
TitleLabel.AutoLocalize = false
TitleLabel.TextScaled = true
TitleLabel.TextXAlignment = Enum.TextXAlignment.Left
TitleLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
TitleLabel.ZIndex = 4
TitleLabel.Parent = Window

local function ApplyMM2Font(label: TextLabel?, source: TextLabel?)
	if not (label and source) then return end
	pcall(function()
		label.FontFace = source.FontFace
		label.TextColor3 = source.TextColor3
	end)
	for _, child in ipairs(label:GetChildren()) do
		if child:IsA("UIStroke") or child:IsA("UITextSizeConstraint") then
			child:Destroy()
		end
	end
	local srcStroke = source:FindFirstChildOfClass("UIStroke")
	if srcStroke then
		local ok, cloned = pcall(function() return srcStroke:Clone() end)
		if ok and cloned then cloned.Parent = label end
	end
end

-- === Счётчик токенов ===
local BalanceLabel: TextLabel? = nil
local TokenIconImage: ImageLabel? = nil

local function buildFallbackTokensFrame()
	local TokensFrame = Instance.new("Frame")
	TokensFrame.Name = "Tokens"
	TokensFrame.Position = UDim2.new(0, 12, 0, 48)
	TokensFrame.Size = UDim2.new(1, -(RIGHT_PANEL_W + 24), 0, 48)
	TokensFrame.BackgroundColor3 = Color3.fromRGB(108, 142, 174)
	TokensFrame.BackgroundTransparency = 0.15
	TokensFrame.BorderSizePixel = 0
	TokensFrame.ZIndex = 4
	TokensFrame.Parent = FarmTab
	Instance.new("UICorner", TokensFrame).CornerRadius = UDim.new(0, 10)

	local TStroke = Instance.new("UIStroke")
	TStroke.Color = Color3.fromRGB(52, 78, 106)
	TStroke.Thickness = 1.8
	TStroke.Parent = TokensFrame

	local Container = Instance.new("Frame")
	Container.Name = "Container"
	Container.Size = UDim2.new(1, -12, 1, -8)
	Container.Position = UDim2.new(0, 6, 0, 4)
	Container.BackgroundTransparency = 1
	Container.Parent = TokensFrame

	local icon = Instance.new("ImageLabel")
	icon.Name = "Icon"
	icon.Size = UDim2.new(0, 34, 0, 34)
	icon.Position = UDim2.new(0, 2, 0.5, -17)
	icon.BackgroundTransparency = 1
	icon.ScaleType = Enum.ScaleType.Fit
	icon.Parent = Container

	local label = Instance.new("TextLabel")
	label.Name = "TextLabel"
	label.Size = UDim2.new(1, -44, 1, 0)
	label.Position = UDim2.new(0, 42, 0, 0)
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.fromRGB(255, 255, 255)
	label.TextScaled = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Text = "0"
	label.AutoLocalize = false
	label.Parent = Container

	if MM2FontSource then ApplyMM2Font(label, MM2FontSource) end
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
		ClonedTokens.Position = UDim2.new(0, 12, 0, 48)
		ClonedTokens.Size = UDim2.new(1, -(RIGHT_PANEL_W + 24), 0, 48)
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
BagCounterFrame.Position = UDim2.new(0, 12, 0, 104)
BagCounterFrame.Size = UDim2.new(1, -(RIGHT_PANEL_W + 24), 0, 56)
BagCounterFrame.BackgroundColor3 = Color3.fromRGB(108, 142, 174)
BagCounterFrame.BackgroundTransparency = 0.15
BagCounterFrame.BorderSizePixel = 0
BagCounterFrame.ZIndex = 4
BagCounterFrame.Parent = FarmTab
Instance.new("UICorner", BagCounterFrame).CornerRadius = UDim.new(0, 10)

local BagStroke = Instance.new("UIStroke")
BagStroke.Color = Color3.fromRGB(52, 78, 106)
BagStroke.Thickness = 1.8
BagStroke.Parent = BagCounterFrame

local BagCaption = Instance.new("TextLabel")
BagCaption.Name = "BagCaption"
BagCaption.Size = UDim2.new(0.45, -8, 1, 0)
BagCaption.Position = UDim2.new(0, 10, 0, 0)
BagCaption.BackgroundTransparency = 1
BagCaption.Text = "Bag"
BagCaption.AutoLocalize = false
BagCaption.TextScaled = true
BagCaption.TextXAlignment = Enum.TextXAlignment.Left
BagCaption.TextColor3 = Color3.fromRGB(255, 255, 255)
BagCaption.ZIndex = 5
BagCaption.Parent = BagCounterFrame

local BagAmountGroup = Instance.new("Frame")
BagAmountGroup.Name = "AmountGroup"
BagAmountGroup.Size = UDim2.new(0.53, -8, 1, -10)
BagAmountGroup.Position = UDim2.new(0.46, 0, 0, 5)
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
BagCountLabel.Size = UDim2.new(0, 104, 1, 0)
BagCountLabel.BackgroundTransparency = 1
BagCountLabel.Text = "0"
BagCountLabel.AutoLocalize = false
BagCountLabel.TextScaled = true
BagCountLabel.TextXAlignment = Enum.TextXAlignment.Right
BagCountLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
BagCountLabel.ZIndex = 6
BagCountLabel.Parent = BagAmountGroup

local BagSnowIcon = Instance.new("ImageLabel")
BagSnowIcon.Name = "SnowTokenIcon"
BagSnowIcon.Size = UDim2.new(0, 34, 0, 34)
BagSnowIcon.BackgroundTransparency = 1
BagSnowIcon.ScaleType = Enum.ScaleType.Fit
BagSnowIcon.ZIndex = 6
BagSnowIcon.Parent = BagAmountGroup

local OrigBagContainer = ReplicatedStorage:FindFirstChild("MainGUI")
	and ReplicatedStorage.MainGUI:FindFirstChild("Game")
	and ReplicatedStorage.MainGUI.Game:FindFirstChild("CoinBags")
	and ReplicatedStorage.MainGUI.Game.CoinBags:FindFirstChild("Container")

local OrigCoinsLabel = nil
if OrigBagContainer then
	for _, child in ipairs(OrigBagContainer:GetChildren()) do
		if child:IsA("Frame") then
			local cf = child:FindFirstChild("CurrencyFrame")
			local icon = cf and cf:FindFirstChild("Icon")
			if icon then
				if icon:IsA("ImageLabel") and icon.Image ~= "" then State.OrigBagIconImage = icon.Image end
				local coins = icon:FindFirstChild("Coins")
				if coins and coins:IsA("TextLabel") then OrigCoinsLabel = coins end
			end
			if OrigCoinsLabel then break end
		end
	end
end

-- === Панель AutoFarm ===
local FarmPanel = Instance.new("Frame")
FarmPanel.Name = "AutoFarmPanel"
FarmPanel.Position = UDim2.new(0, 12, 0, 168)
FarmPanel.Size = UDim2.new(1, -(RIGHT_PANEL_W + 24), 0, 336)
FarmPanel.BackgroundColor3 = Color3.fromRGB(108, 142, 174)
FarmPanel.BackgroundTransparency = 0.15
FarmPanel.BorderSizePixel = 0
FarmPanel.ZIndex = 4
FarmPanel.Parent = FarmTab
Instance.new("UICorner", FarmPanel).CornerRadius = UDim.new(0, 10)

local FarmStroke = Instance.new("UIStroke")
FarmStroke.Color = Color3.fromRGB(52, 78, 106)
FarmStroke.Thickness = 1.8
FarmStroke.Parent = FarmPanel

local ToggleFarmBtn = Instance.new("TextButton")
ToggleFarmBtn.Name = "ToggleAutoFarm"
ToggleFarmBtn.Size = UDim2.new(1, -16, 0, 32)
ToggleFarmBtn.Position = UDim2.new(0, 8, 0, 8)
ToggleFarmBtn.BackgroundColor3 = Color3.fromRGB(64, 112, 152)
ToggleFarmBtn.Text = "Auto Farm: OFF"
ToggleFarmBtn.AutoLocalize = false
ToggleFarmBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
ToggleFarmBtn.TextScaled = true
ToggleFarmBtn.BorderSizePixel = 0
ToggleFarmBtn.ZIndex = 5
ToggleFarmBtn.Parent = FarmPanel
Instance.new("UICorner", ToggleFarmBtn).CornerRadius = UDim.new(0, 7)

local AvoidMurdererBtn = Instance.new("TextButton")
AvoidMurdererBtn.Name = "ToggleAvoidMurderer"
AvoidMurdererBtn.Size = UDim2.new(1, -16, 0, 32)
AvoidMurdererBtn.Position = UDim2.new(0, 8, 0, 46)
AvoidMurdererBtn.BackgroundColor3 = Color3.fromRGB(58, 158, 108)
AvoidMurdererBtn.Text = "Avoid Murderer: ON"
AvoidMurdererBtn.AutoLocalize = false
AvoidMurdererBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
AvoidMurdererBtn.TextScaled = true
AvoidMurdererBtn.BorderSizePixel = 0
AvoidMurdererBtn.ZIndex = 5
AvoidMurdererBtn.Parent = FarmPanel
Instance.new("UICorner", AvoidMurdererBtn).CornerRadius = UDim.new(0, 7)

local SpeedHeader = Instance.new("TextLabel")
SpeedHeader.Name = "SpeedHeader"
SpeedHeader.Size = UDim2.new(1, -16, 0, 22)
SpeedHeader.Position = UDim2.new(0, 8, 0, 86)
SpeedHeader.BackgroundTransparency = 1
SpeedHeader.Text = ("Farm Speed: %d studs/s"):format(State.farmSpeed)
SpeedHeader.AutoLocalize = false
SpeedHeader.TextColor3 = Color3.fromRGB(255, 255, 255)
SpeedHeader.TextScaled = true
SpeedHeader.TextXAlignment = Enum.TextXAlignment.Left
SpeedHeader.ZIndex = 5
SpeedHeader.Parent = FarmPanel

local SliderTrack = Instance.new("Frame")
SliderTrack.Name = "SpeedTrack"
SliderTrack.Size = UDim2.new(1, -18, 0, 22)
SliderTrack.Position = UDim2.new(0, 9, 0, 113)
SliderTrack.BackgroundColor3 = Color3.fromRGB(54, 82, 110)
SliderTrack.BorderSizePixel = 0
SliderTrack.Active = true
SliderTrack.ZIndex = 5
SliderTrack.Parent = FarmPanel
Instance.new("UICorner", SliderTrack).CornerRadius = UDim.new(0, 6)

local SliderFill = Instance.new("Frame")
SliderFill.Name = "Fill"
SliderFill.Size = UDim2.new((State.farmSpeed - CONFIG.FarmSpeedMin) / (CONFIG.FarmSpeedMax - CONFIG.FarmSpeedMin), 0, 1, 0)
SliderFill.BackgroundColor3 = Color3.fromRGB(130, 206, 255)
SliderFill.BorderSizePixel = 0
SliderFill.ZIndex = 6
SliderFill.Parent = SliderTrack
Instance.new("UICorner", SliderFill).CornerRadius = UDim.new(0, 6)

local StatusLabel = Instance.new("TextLabel")
StatusLabel.Name = "StatusLabel"
StatusLabel.Size = UDim2.new(1, -16, 0, 30)
StatusLabel.Position = UDim2.new(0, 8, 0, 144)
StatusLabel.BackgroundTransparency = 1
StatusLabel.Text = "Status: Idle"
StatusLabel.AutoLocalize = false
StatusLabel.TextColor3 = Color3.fromRGB(235, 248, 255)
StatusLabel.TextScaled = true
StatusLabel.TextXAlignment = Enum.TextXAlignment.Left
StatusLabel.ZIndex = 5
StatusLabel.Parent = FarmPanel

local SHOOT_OFF_COLOR = Color3.fromRGB(84, 110, 138)
local SHOOT_ON_COLOR = Color3.fromRGB(58, 158, 108)
local SHOOT_KNOB_OFF = UDim2.new(0, 3, 0.5, -9)
local SHOOT_KNOB_ON = UDim2.new(1, -21, 0.5, -9)

local function createSwitchRow(name: string, yPos: number, text: string)
	local row = Instance.new("Frame")
	row.Name = name .. "Row"
	row.Size = UDim2.new(1, -16, 0, 30)
	row.Position = UDim2.new(0, 8, 0, yPos)
	row.BackgroundTransparency = 1
	row.ZIndex = 5
	row.Parent = FarmPanel

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -62, 1, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = text
	lbl.AutoLocalize = false
	lbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	lbl.TextScaled = true
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.ZIndex = 5
	lbl.Parent = row

	local sw = Instance.new("TextButton")
	sw.Name = name .. "Switch"
	sw.Size = UDim2.new(0, 50, 0, 24)
	sw.Position = UDim2.new(1, -50, 0.5, -12)
	sw.BackgroundColor3 = SHOOT_OFF_COLOR
	sw.Text = ""
	sw.AutoLocalize = false
	sw.AutoButtonColor = false
	sw.BorderSizePixel = 0
	sw.ZIndex = 5
	sw.Parent = row
	Instance.new("UICorner", sw).CornerRadius = UDim.new(0, 12)

	local swStroke = Instance.new("UIStroke")
	swStroke.Color = Color3.fromRGB(52, 78, 106)
	swStroke.Thickness = 1.5
	swStroke.Parent = sw

	local knob = Instance.new("Frame")
	knob.Name = "Knob"
	knob.Size = UDim2.new(0, 18, 0, 18)
	knob.Position = SHOOT_KNOB_OFF
	knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	knob.BorderSizePixel = 0
	knob.ZIndex = 6
	knob.Parent = sw
	Instance.new("UICorner", knob).CornerRadius = UDim.new(0, 9)

	return lbl, sw, knob
end

local UndergroundLabel, UndergroundSwitch, UndergroundKnob = createSwitchRow("UndergroundFarm", 180, "Underground Farm")
local AutoGrabLabel, AutoGrabSwitch, AutoGrabKnob = createSwitchRow("AutoGrabGun", 218, "Auto Grab Gun")
local ShootLabel, ShootSwitch, ShootKnob = createSwitchRow("ShootMurderer", 256, "Shoot Murderer (bag full)")
local KillAllLabel, KillAllSwitch, KillAllKnob = createSwitchRow("KillAll", 294, "Kill All (bag full)")

-- === Правый блок ===
local ShowcasePanel = Instance.new("Frame")
ShowcasePanel.Name = "GingersprayPanel"
ShowcasePanel.Size = UDim2.new(0, RIGHT_PANEL_W - 12, 1, -60)
ShowcasePanel.Position = UDim2.new(1, -(RIGHT_PANEL_W), 0, 48)
ShowcasePanel.BackgroundColor3 = Color3.fromRGB(108, 142, 174)
ShowcasePanel.BackgroundTransparency = 0.15
ShowcasePanel.BorderSizePixel = 0
ShowcasePanel.ZIndex = 4
ShowcasePanel.Parent = FarmTab
Instance.new("UICorner", ShowcasePanel).CornerRadius = UDim.new(0, 10)

local ShowcaseStroke = Instance.new("UIStroke")
ShowcaseStroke.Color = Color3.fromRGB(52, 78, 106)
ShowcaseStroke.Thickness = 1.8
ShowcaseStroke.Parent = ShowcasePanel

local ShowcaseTitle = Instance.new("TextLabel")
ShowcaseTitle.Name = "Title"
ShowcaseTitle.Size = UDim2.new(1, -16, 0, 26)
ShowcaseTitle.Position = UDim2.new(0, 8, 0, 8)
ShowcaseTitle.BackgroundTransparency = 1
ShowcaseTitle.Text = "Gingerspray"
ShowcaseTitle.AutoLocalize = false
ShowcaseTitle.TextColor3 = Color3.fromRGB(255, 255, 255)
ShowcaseTitle.TextScaled = true
ShowcaseTitle.ZIndex = 5
ShowcaseTitle.Parent = ShowcasePanel

local GingersprayImage = Instance.new("ImageLabel")
GingersprayImage.Name = "ItemImage"
GingersprayImage.Size = UDim2.new(0, 152, 0, 152)
GingersprayImage.Position = UDim2.new(0.5, -76, 0, 44)
GingersprayImage.BackgroundColor3 = Color3.fromRGB(82, 114, 146)
GingersprayImage.BackgroundTransparency = 0.25
GingersprayImage.Image = CONFIG.GingersprayImage
GingersprayImage.ScaleType = Enum.ScaleType.Fit
GingersprayImage.ZIndex = 5
GingersprayImage.Parent = ShowcasePanel
Instance.new("UICorner", GingersprayImage).CornerRadius = UDim.new(0, 10)

local GoalRow = Instance.new("Frame")
GoalRow.Name = "GoalRow"
GoalRow.Size = UDim2.new(1, -16, 0, 46)
GoalRow.Position = UDim2.new(0, 8, 1, -58)
GoalRow.BackgroundColor3 = Color3.fromRGB(82, 114, 146)
GoalRow.BackgroundTransparency = 0.25
GoalRow.BorderSizePixel = 0
GoalRow.ZIndex = 5
GoalRow.Parent = ShowcasePanel
Instance.new("UICorner", GoalRow).CornerRadius = UDim.new(0, 8)

local GoalText = Instance.new("TextLabel")
GoalText.Name = "GoalText"
GoalText.Size = UDim2.new(1, -46, 1, -6)
GoalText.Position = UDim2.new(0, 8, 0, 3)
GoalText.BackgroundTransparency = 1
GoalText.Text = tostring(CONFIG.TargetCoins) .. "/0"
GoalText.AutoLocalize = false
GoalText.TextColor3 = Color3.fromRGB(255, 255, 255)
GoalText.TextScaled = true
GoalText.TextXAlignment = Enum.TextXAlignment.Right
GoalText.ZIndex = 6
GoalText.Parent = GoalRow

local GoalTokenIcon = Instance.new("ImageLabel")
GoalTokenIcon.Name = "SnowTokenIcon"
GoalTokenIcon.Size = UDim2.new(0, 30, 0, 30)
GoalTokenIcon.Position = UDim2.new(1, -36, 0.5, -15)
GoalTokenIcon.BackgroundTransparency = 1
GoalTokenIcon.Image = CONFIG.FallbackSnowTokenIcon
GoalTokenIcon.ScaleType = Enum.ScaleType.Fit
GoalTokenIcon.ZIndex = 6
GoalTokenIcon.Parent = GoalRow

local MiniPill = Instance.new("TextButton")
MiniPill.Name = "MiniPill"
MiniPill.Size = UDim2.new(0, 232, 0, 42)
MiniPill.Position = Window.Position
MiniPill.BackgroundColor3 = Color3.fromRGB(154, 192, 222)
MiniPill.BackgroundTransparency = 0.12
MiniPill.Text = "  100000/0  •  Christmas Hub"
MiniPill.AutoLocalize = false
MiniPill.TextColor3 = Color3.fromRGB(255, 255, 255)
MiniPill.TextSize = 14
MiniPill.TextXAlignment = Enum.TextXAlignment.Left
MiniPill.BorderSizePixel = 0
MiniPill.Visible = false
MiniPill.Active = true
MiniPill.ZIndex = 12
MiniPill.Parent = ScreenGui
Instance.new("UICorner", MiniPill).CornerRadius = UDim.new(0, 10)

local PillStroke = Instance.new("UIStroke")
PillStroke.Color = Color3.fromRGB(48, 76, 108)
PillStroke.Thickness = 2
PillStroke.Parent = MiniPill

local function applyFontToAll(src: TextLabel)
	for _, lbl in ipairs({ TitleLabel, ToggleFarmBtn, AvoidMurdererBtn, SpeedHeader, StatusLabel, BagCaption, ShowcaseTitle, GoalText, UndergroundLabel, AutoGrabLabel, ShootLabel, KillAllLabel, FarmTabBtn }) do
		ApplyMM2Font(lbl, src)
	end
	if not OrigCoinsLabel then ApplyMM2Font(BagCountLabel, src) end
	pcall(function()
		CloseBtn.FontFace = src.FontFace
		MinimizeBtn.FontFace = src.FontFace
		MiniPill.FontFace = src.FontFace
	end)
end

if MM2FontSource then
	applyFontToAll(MM2FontSource)
else
	task.spawn(function()
		for _ = 1, 60 do
			if State.isClosed then return end
			local src = FindMM2FontSource()
			if src then
				MM2FontSource = src
				applyFontToAll(src)
				break
			end
			task.wait(0.25)
		end
	end)
end

local function setStatusText(text: string)
	if not State.isClosed and StatusLabel and StatusLabel.Parent then
		StatusLabel.Text = text
	end
end

-- === Иконки, профиль и уведомления ===
local function UpdateCurrencyIcons()
	local ok, info = pcall(function()
		return ItemService and ItemService:GetDisplayInfo(CurrencyName, "Materials")
	end)
	local img = (ok and info and info.Image) or nil
	if not img and DatabaseSync and DatabaseSync.Materials and DatabaseSync.Materials[CurrencyName] then
		img = DatabaseSync.Materials[CurrencyName].Image
	end
	if img and img ~= "" then
		State.resolvedSnowTokenImg = img
		if TokenIconImage then TokenIconImage.Image = img end
		BagSnowIcon.Image = img
		GoalTokenIcon.Image = img
	elseif State.OrigBagIconImage ~= "" then
		State.resolvedSnowTokenImg = State.OrigBagIconImage
		BagSnowIcon.Image = State.OrigBagIconImage
		GoalTokenIcon.Image = State.OrigBagIconImage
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
	if delta <= 0 or State.isClosed or not ToastHolder.Parent then return end
	local iconImg = (BagSnowIcon.Image ~= "" and BagSnowIcon.Image)
		or (State.resolvedSnowTokenImg ~= "" and State.resolvedSnowTokenImg)
		or (State.OrigBagIconImage ~= "" and State.OrigBagIconImage)
		or CONFIG.FallbackSnowTokenIcon

	local toast = Instance.new("Frame")
	toast.Name = "CoinToast"
	toast.Size = UDim2.new(0, 96, 0, 34)
	toast.BackgroundColor3 = Color3.fromRGB(108, 142, 174)
	toast.BackgroundTransparency = 0.12
	toast.BorderSizePixel = 0
	toast.ZIndex = 21
	toast.Parent = ToastHolder
	Instance.new("UICorner", toast).CornerRadius = UDim.new(0, 8)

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
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(255, 255, 255)
	label.ZIndex = 22
	label.Parent = toast
	if MM2FontSource then ApplyMM2Font(label, MM2FontSource) end

	local icon = Instance.new("ImageLabel")
	icon.Size = UDim2.new(0, 24, 0, 24)
	icon.BackgroundTransparency = 1
	icon.ScaleType = Enum.ScaleType.Fit
	icon.Image = iconImg
	icon.ZIndex = 22
	icon.Parent = toast

	task.spawn(function()
		task.wait(0.9)
		if State.isClosed or not toast.Parent then return end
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
	MiniPill.Text = ("  %d/%d  •  Christmas Hub"):format(CONFIG.TargetCoins, profileCoins)
end

UpdateCurrencyIcons()
UpdateCurrencyLabels()

local function isBagFull(): boolean
	if State.fullBagActionActive then return true end
	if type(State.bagMax) == "number" and State.bagMax > 0 then return State.currentBagCoins >= State.bagMax end
	return false
end

local function SetBagCount(amount, maxAmount)
	local numMax = tonumber(maxAmount)
	if numMax and numMax > 0 then State.bagMax = numMax end
	State.currentBagCoins = math.max(0, tonumber(amount) or 0)
	if State.bagMax and State.bagMax > 0 then
		BagCountLabel.Text = tostring(State.currentBagCoins) .. "/" .. tostring(State.bagMax)
	else
		BagCountLabel.Text = tostring(State.currentBagCoins)
	end
	if State.bagMax and State.bagMax > 0 and State.currentBagCoins < State.bagMax and BagCaption.Text == "FULL!" then
		BagCaption.Text = "Bag"
	end
end

-- === Анимации, NoClip и стабилизация полёта ===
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
	if char and char:FindFirstChildOfClass("Tool") then
		local name = string.lower((track.Animation and track.Animation.Name) or track.Name or "")
		if string.find(name, "tool", 1, true) or string.find(name, "equip", 1, true) then
			return true
		end
	end
	return false
end

local function stopNonToolAnimationTracks(animator: Animator)
	for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
		if not isToolEquipOrUseTrack(track) then
			local alreadySaved = false
			for _, entry in ipairs(Flight.savedAnimTracks) do
				if entry.track == track then alreadySaved = true; break end
			end
			if not alreadySaved then
				table.insert(Flight.savedAnimTracks, { track = track, weight = track.WeightTarget, speed = track.Speed })
			end
			pcall(function() track:Stop(0.02) end)
		end
	end
end

local function disableFlightAnimations(char: Model, hum: Humanoid)
	if Flight.animDisabled then return end
	table.clear(Flight.savedAnimTracks)
	local animate = char:FindFirstChild("Animate")
	if animate and animate:IsA("LocalScript") then
		Flight.savedAnimateEnabled = animate.Enabled
		animate.Enabled = false
	end
	local animator = hum:FindFirstChildOfClass("Animator")
	if animator then
		stopNonToolAnimationTracks(animator)
		if Flight.animPlayedConn then Flight.animPlayedConn:Disconnect() end
		Flight.animPlayedConn = animator.AnimationPlayed:Connect(function(track)
			if not Flight.animDisabled or State.isClosed then return end
			if not isToolEquipOrUseTrack(track) then pcall(function() track:Stop(0) end) end
		end)
	end
	Flight.animDisabled = true
end

local function restoreFlightAnimations(char: Model?)
	if Flight.animPlayedConn then Flight.animPlayedConn:Disconnect(); Flight.animPlayedConn = nil end
	if not Flight.animDisabled then return end
	local c = char or player.Character
	local hum = c and c:FindFirstChildOfClass("Humanoid")
	local animator = hum and hum:FindFirstChildOfClass("Animator")
	if animator then
		for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
			if not isToolEquipOrUseTrack(track) then pcall(function() track:Stop(0.05) end) end
		end
	end
	for _, entry in ipairs(Flight.savedAnimTracks) do
		local track = entry.track
		if track then
			pcall(function() track:Play(0.08, entry.weight > 0 and entry.weight or 1, entry.speed > 0 and entry.speed or 1) end)
		end
	end
	table.clear(Flight.savedAnimTracks)
	if c then
		local animate = c:FindFirstChild("Animate")
		if animate and animate:IsA("LocalScript") and Flight.savedAnimateEnabled ~= nil then
			pcall(function() animate.Enabled = Flight.savedAnimateEnabled end)
		end
	end
	Flight.savedAnimateEnabled = nil
	Flight.animDisabled = false
end

local function restoreAutoFarmNoClip()
	if Flight.charDescAddedConn then Flight.charDescAddedConn:Disconnect(); Flight.charDescAddedConn = nil end
	if Flight.noclipConn then Flight.noclipConn:Disconnect(); Flight.noclipConn = nil end
	for part, prevCollide in pairs(Flight.noclipSnapshot) do
		if typeof(part) == "Instance" and part:IsA("BasePart") and part.Parent then
			pcall(function() part.CanCollide = prevCollide end)
		end
	end
	table.clear(Flight.noclipSnapshot)
	table.clear(Flight.noclipParts)
	Flight.noclipActive = false
end

local function clearFlightStabilizers(char: Model?)
	if Flight.alignVelocity then pcall(function() Flight.alignVelocity:Destroy() end); Flight.alignVelocity = nil end
	if Flight.alignOrientation then pcall(function() Flight.alignOrientation:Destroy() end); Flight.alignOrientation = nil end
	if Flight.alignAttachment then pcall(function() Flight.alignAttachment:Destroy() end); Flight.alignAttachment = nil end
	local c = char or player.Character
	local hum = c and c:FindFirstChildOfClass("Humanoid")
	if hum and Flight.savedPlatformStand ~= nil then
		pcall(function() hum.PlatformStand = Flight.savedPlatformStand end)
		Flight.savedPlatformStand = nil
	end
end

local function setManualControlsLocked(locked: boolean)
	if locked == Flight.manualControlsLocked then return end
	Flight.manualControlsLocked = locked
	if not Flight.cachedControls then
		local ps = player:FindFirstChild("PlayerScripts")
		local pm = ps and ps:FindFirstChild("PlayerModule")
		if pm then
			local ok, mod = pcall(require, pm)
			if ok and mod and type(mod.GetControls) == "function" then
				local okC, ctrl = pcall(mod.GetControls, mod)
				if okC then Flight.cachedControls = ctrl end
			end
		end
	end
	if Flight.cachedControls then
		pcall(function()
			if locked then Flight.cachedControls:Disable() else Flight.cachedControls:Enable() end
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
local function isValidCoinContainer(inst: Instance?): boolean
	return inst ~= nil and inst.Parent ~= nil and inst.Name == "CoinContainer" and inst:IsDescendantOf(workspace)
end

local function invalidateFarmSession(reasonText: string?)
	State.farmSessionId += 1
	cleanupFlightState(player.Character)
	if reasonText then setStatusText(reasonText) end
end

local function bindCoinContainer(cc: Instance)
	if State.isClosed then return end
	if activeCoinContainerRef == cc and cachedCoinContainer == cc then return end
	if containerRemovingConn then containerRemovingConn:Disconnect(); containerRemovingConn = nil end
	activeCoinContainerRef = cc
	cachedCoinContainer = cc
	State.roundEpoch += 1
	State.roundActive = true
	table.clear(collectedCoins)
	containerRemovingConn = cc.AncestryChanged:Connect(function(_, parent)
		if not parent and cachedCoinContainer == cc then
			cachedCoinContainer = nil
			activeCoinContainerRef = nil
			State.roundActive = false
			invalidateFarmSession("Status: CoinContainer removed — waiting")
		end
	end)
end

local function getCoinContainer(allowSearch: boolean?): Instance?
	if isValidCoinContainer(cachedCoinContainer) then return cachedCoinContainer end
	cachedCoinContainer = nil
	if allowSearch == false then return nil end
	local now = os.clock()
	if now - State.lastContainerSearchTime < CONFIG.ContainerSearchCooldown then return nil end
	State.lastContainerSearchTime = now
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

-- === Детектор ролей и раунда ===
local function trackRoundConn(conn: RBXScriptConnection?)
	if conn then table.insert(roundConnections, conn) end
	return conn
end

local function isAliveCharacter(char: Model?): boolean
	if not char or not char.Parent then return false end
	if char:GetAttribute("Dead") == true then return false end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 or hum:GetState() == Enum.HumanoidStateType.Dead then return false end
	return (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")) ~= nil
end

local function resetRoundState(reasonText: string?, keepAutoFarm: boolean?)
	State.roundEpoch += 1
	State.roundActive = false
	State.hasReceivedRoleData = false
	State.lastLiveStateSignature = ""
	State.fullBagActionActive = false
	table.clear(roundRolesCache)
	if reasonText then table.clear(playerRoundData) end
	table.clear(collectedCoins)
	table.clear(liveMurdererPositions)
	cachedCoinContainer = nil
	activeCoinContainerRef = nil
	if containerRemovingConn then containerRemovingConn:Disconnect(); containerRemovingConn = nil end
	State.bagMax = nil
	State.currentBagCoins = 0
	BagCaption.Text = "Bag"
	BagCountLabel.Text = "0"
	State.farmSessionId += 1
	cleanupFlightState(player.Character)
	if reasonText and State.autoFarmEnabled and keepAutoFarm then setStatusText(reasonText) end
end

local function pruneExpiredRoles(now: number)
	for plrName, entry in pairs(roundRolesCache) do
		if (now - entry.updatedAt) > CONFIG.RoleCacheTTL then roundRolesCache[plrName] = nil end
	end
end

local function setCachedPlayerRole(plrName: string, role: string?, dead: boolean?)
	if type(plrName) ~= "string" or plrName == "" then return end
	local prev = roundRolesCache[plrName]
	local nextRole = (type(role) == "string" and role ~= "") and role or (prev and prev.Role or "")
	local nextDead = (dead ~= nil) and (dead == true) or (prev ~= nil and prev.Dead == true)
	if nextRole == "" and not nextDead then roundRolesCache[plrName] = nil; return end
	roundRolesCache[plrName] = { Role = nextRole, Dead = nextDead, updatedAt = os.clock() }
end

local function resolvePlayerNameFromKey(key: any, val: any): string?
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
	pruneExpiredRoles(os.clock())
	local alive = isAliveCharacter(player.Character)
	if isLobbyOrWaitingGui() then return "", true end
	local attrRole = player:GetAttribute("Role")
	local attrDead = player:GetAttribute("Dead")
	local entry = roundRolesCache[player.Name]
	local role = (type(attrRole) == "string" and attrRole ~= "") and attrRole
		or (entry and entry.Role ~= "" and not entry.Dead and entry.Role)
		or detectRoleFromGui()
	if role ~= "Murderer" and role ~= "Sheriff" and role ~= "Innocent" then role = "" end
	local dead = (not alive) or (attrDead == true) or (entry and entry.Dead == true)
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
	for _, entry in pairs(roundRolesCache) do
		if type(entry) == "table" and type(entry.Role) == "string" and entry.Role ~= "" and not entry.Dead then
			hasAliveRole = true
			break
		end
	end
	local roundGoing = containerAlive and (inMap or State.roundActive or State.hasReceivedRoleData or hasAliveRole)
	if CONFIG.StrictRoundCheck then
		if isLobbyOrWaitingGui() or (State.hasReceivedRoleData and not State.roundActive and not containerAlive) then
			roundGoing = false
		elseif next(roundRolesCache) ~= nil and not hasAliveRole and not containerAlive then
			roundGoing = false
		end
	end
	local canFarm = (not isDead) and (myRole ~= "") and (not CONFIG.StrictRoundCheck or roundGoing)
	local modePrefix = State.undergroundFarmEnabled and "Underground Farming" or "Farming"
	local reason = isLobbyOrWaitingGui() and "Status: Waiting for round — idle"
		or isDead and "Status: You are DEAD — waiting"
		or (myRole == "" and "Status: No role assigned — waiting")
		or (CONFIG.StrictRoundCheck and not roundGoing and "Status: Round not active — waiting")
		or (not containerAlive and "Status: Waiting CoinContainer...")
		or ("Status: %s (%s)..."):format(modePrefix, myRole)
	local sig = table.concat({ myRole, isDead and "1" or "0", roundGoing and "1" or "0", containerAlive and "1" or "0", canFarm and "1" or "0", State.undergroundFarmEnabled and "U1" or "U0" }, "|")
	return canFarm, reason, sig
end

local function refreshMurdererPositions()
	table.clear(liveMurdererPositions)
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= player then
			local cacheEntry = roundRolesCache[plr.Name]
			local isM = (cacheEntry and cacheEntry.Role == "Murderer" and not cacheEntry.Dead)
				or (plr:GetAttribute("Role") == "Murderer" and plr:GetAttribute("Dead") ~= true)
			local char = plr.Character
			local bp = plr:FindFirstChildOfClass("Backpack")
			local holdsKnife = (char and char:FindFirstChild("Knife") ~= nil) or (bp and bp:FindFirstChild("Knife") ~= nil)
			if (isM or holdsKnife) and isAliveCharacter(char) then
				local hrp = char and (char:FindFirstChild("HumanoidRootPart") :: BasePart?)
				if hrp then table.insert(liveMurdererPositions, hrp.Position) end
			end
		end
	end
end

local function syncLiveStateNow(forceInvalidate: boolean?)
	if State.isClosed then return end
	UpdateCurrencyLabels()
	local canFarm, reason, sig = evaluateLiveRoundSnapshot()
	if sig ~= State.lastLiveStateSignature or forceInvalidate then
		State.lastLiveStateSignature = sig
		State.roundEpoch += 1
		refreshMurdererPositions()
		if State.autoFarmEnabled then
			if not canFarm or forceInvalidate then invalidateFarmSession(reason) else setStatusText(reason) end
		else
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
			State.hasReceivedRoleData = true
			State.roundActive = true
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

	local function scanFolder(folder: Instance?)
		if not folder then return end
		for _, rem in ipairs(folder:GetDescendants()) do
			if rem:IsA("RemoteEvent") and not seenRemotes[rem] then
				seenRemotes[rem] = true
				local n = rem.Name
				if table.find(endNames, n) then
					trackRoundConn(rem.OnClientEvent:Connect(function() resetRoundState("Status: Round ended — waiting", true) end))
				elseif table.find(startNames, n) then
					trackRoundConn(rem.OnClientEvent:Connect(function(a, b)
						State.hasReceivedRoleData = true
						State.roundActive = true
						local r = (type(a) == "string" and a) or (type(b) == "string" and b) or nil
						if r then setCachedPlayerRole(player.Name, r, false) end
						syncLiveStateNow(false)
					end))
				elseif table.find(dataNames, n) then
					trackRoundConn(rem.OnClientEvent:Connect(function(payload)
						if ingestPlayerDataPayload(payload) then
							State.hasReceivedRoleData = true
							syncLiveStateNow(false)
						end
					end))
				end
			end
		end
	end
	scanFolder(GameplayRemotes)
	scanFolder(Remotes)
end
initRoundWatchers()

-- === Навигация и AutoFarm ===
local function getClosestMurderer(pos: Vector3): (Vector3?, number)
	local bestPos, bestDist = nil, math.huge
	for _, mPos in ipairs(liveMurdererPositions) do
		local d = (mPos - pos).Magnitude
		if d < bestDist then bestDist, bestPos = d, mPos end
	end
	return bestPos, bestDist
end

local function isPositionNearMurderer(pos: Vector3, radius: number): boolean
	if not State.avoidMurdererEnabled then return false end
	local _, dist = getClosestMurderer(pos)
	return dist < radius
end

local function ensureFlightStabilizers(hrp: BasePart, hum: Humanoid)
	if Flight.savedPlatformStand == nil then Flight.savedPlatformStand = hum.PlatformStand end
	hum.PlatformStand = true
	if not Flight.alignAttachment or Flight.alignAttachment.Parent ~= hrp then
		local att = Instance.new("Attachment")
		att.Name = "MM2AutoFarmAtt"
		att.Parent = hrp
		Flight.alignAttachment = att
	end
	if not Flight.alignOrientation then
		local ao = Instance.new("AlignOrientation")
		ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
		ao.Attachment0 = Flight.alignAttachment
		ao.RigidityEnabled = true
		ao.MaxTorque = math.huge
		ao.Responsiveness = 200
		ao.CFrame = hrp.CFrame
		ao.Parent = hrp
		Flight.alignOrientation = ao
	end
	if not Flight.alignVelocity then
		local lv = Instance.new("LinearVelocity")
		lv.Attachment0 = Flight.alignAttachment
		lv.RelativeTo = Enum.ActuatorRelativeTo.World
		lv.MaxForce = math.huge
		lv.VectorVelocity = Vector3.zero
		lv.Parent = hrp
		Flight.alignVelocity = lv
	end
end

local function updateFlightStep(hrp: BasePart, hum: Humanoid, lookPos: Vector3, velocity: Vector3)
	ensureFlightStabilizers(hrp, hum)
	if Flight.alignVelocity then Flight.alignVelocity.VectorVelocity = velocity end
	if Flight.alignOrientation then
		local flat = Vector3.new(lookPos.X, hrp.Position.Y, lookPos.Z)
		if (flat - hrp.Position).Magnitude > 0.05 then
			Flight.alignOrientation.CFrame = CFrame.lookAt(hrp.Position, flat)
		end
	end
	hrp.AssemblyAngularVelocity = Vector3.zero
end

local function beginFlight(char: Model, hum: Humanoid, hrp: BasePart)
	if not Flight.noclipActive then
		table.clear(Flight.noclipParts)
		table.clear(Flight.noclipSnapshot)
		for _, part in ipairs(char:GetDescendants()) do
			if part:IsA("BasePart") and Flight.noclipSnapshot[part] == nil then
				Flight.noclipSnapshot[part] = part.CanCollide
				table.insert(Flight.noclipParts, part)
				part.CanCollide = false
			end
		end
		Flight.charDescAddedConn = char.DescendantAdded:Connect(function(desc)
			if Flight.noclipActive and desc:IsA("BasePart") and Flight.noclipSnapshot[desc] == nil then
				Flight.noclipSnapshot[desc] = desc.CanCollide
				table.insert(Flight.noclipParts, desc)
				desc.CanCollide = false
			end
		end)
		Flight.noclipActive = true
		Flight.noclipConn = RunService.Stepped:Connect(function()
			if not Flight.noclipActive then return end
			for i = #Flight.noclipParts, 1, -1 do
				local p = Flight.noclipParts[i]
				if p and p.Parent then p.CanCollide = false else table.remove(Flight.noclipParts, i) end
			end
		end)
	end
	setManualControlsLocked(true)
	ensureFlightStabilizers(hrp, hum)
	disableFlightAnimations(char, hum)
end

local function getVisualCenter(visual: Instance): Vector3?
	if visual:IsA("BasePart") then return visual.Position end
	if visual:IsA("Model") then return visual:GetPivot().Position end
	local part = visual:FindFirstChildWhichIsA("BasePart", true)
	return part and part.Position or nil
end

local function getVisualBottomY(visual: Instance, fallbackPos: Vector3): number
	if visual:IsA("BasePart") then
		return visual.Position.Y - visual.Size.Y * 0.5
	end
	if visual:IsA("Model") then
		local cf, size = visual:GetBoundingBox()
		return cf.Position.Y - size.Y * 0.5
	end
	local part = visual:FindFirstChildWhichIsA("BasePart", true)
	if part then
		return part.Position.Y - part.Size.Y * 0.5
	end
	return fallbackPos.Y
end

local function getUndergroundCrownOffset(char: Model, hrp: BasePart, hum: Humanoid?): number
	local head = char:FindFirstChild("Head") :: BasePart?
	if head then
		local crownY = head.Position.Y + head.Size.Y * 0.5
		return math.max(2.0, crownY - hrp.Position.Y)
	end
	local hip = (hum and hum.HipHeight and hum.HipHeight > 0) and hum.HipHeight or 2.0
	return hip + hrp.Size.Y * 0.5 + 1.25
end

local function computeFarmTargetPos(char: Model, hrp: BasePart, hum: Humanoid?, visual: Instance, coinPos: Vector3): Vector3
	if not State.undergroundFarmEnabled then
		return coinPos
	end
	local crownOffset = getUndergroundCrownOffset(char, hrp, hum)
	local visualBottomY = getVisualBottomY(visual, coinPos)
	local targetCrownY = visualBottomY - CONFIG.UndergroundSurfaceMargin
	local targetHrpY = targetCrownY - crownOffset
	return Vector3.new(coinPos.X, targetHrpY, coinPos.Z)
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

local function isCoinAvailable(entry: Instance): boolean
	if not entry or not entry.Parent then return false end
	local now = os.clock()
	if (collectedCoins[entry] or 0) > now then return false end
	local visual, pos = resolveCoinTarget(entry)
	if not visual or not pos then return false end
	if (collectedCoins[visual] or 0) > now then return false end
	if entry:GetAttribute("Collected") == true or visual:GetAttribute("Collected") == true then return false end
	if visual:IsA("BasePart") and visual.Transparency >= 0.98 then return false end
	return true
end

local function findNearestCoin(origin: Vector3, radiusLimit: number?)
	local container = getCoinContainer(true)
	if not container then return nil, nil end
	local bestCoin, bestPos, bestScore = nil, nil, math.huge
	for _, child in ipairs(container:GetChildren()) do
		if (child.Name == "Coin_Server" or child.Name == "CoinVisual") and isCoinAvailable(child) then
			local _, pos = resolveCoinTarget(child)
			if pos then
				local dist = (pos - origin).Magnitude
				if not radiusLimit or dist <= radiusLimit then
					local penalty = isPositionNearMurderer(pos, CONFIG.MurdererEscapeRadius) and 10000 or 0
					if dist + penalty < bestScore then bestScore, bestCoin, bestPos = dist + penalty, child, pos end
				end
			end
		end
	end
	return bestCoin, bestPos
end

local function escapeFromMurderer(sessionId: number, epochAtStart: number, char: Model, hrp: BasePart, hum: Humanoid)
	beginFlight(char, hum, hrp)
	setStatusText(State.undergroundFarmEnabled and "Status: ESCAPING UNDERGROUND!" or "Status: ESCAPING MURDERER (<9)!")
	local timer = 0
	while State.autoFarmEnabled and not State.isClosed and sessionId == State.farmSessionId and epochAtStart == State.roundEpoch and State.avoidMurdererEnabled do
		local mPos, mDist = getClosestMurderer(hrp.Position)
		if not mPos or mDist >= CONFIG.MurdererSafeRadius or timer > 1.4 or not isAliveCharacter(char) or isBagFull() then break end
		local away = hrp.Position - mPos
		local vertBias = State.undergroundFarmEnabled and -0.15 or 0.2
		local dir = ((away.Magnitude > 0.05 and away.Unit or Vector3.new(1, 0, 0)) + Vector3.new(0, vertBias, 0)).Unit
		updateFlightStep(hrp, hum, hrp.Position + dir * 10, dir * CONFIG.EscapeSpeed)
		timer += RunService.Heartbeat:Wait()
	end
	if Flight.alignVelocity and Flight.alignVelocity.Parent then Flight.alignVelocity.VectorVelocity = Vector3.zero end
end

local function flyToCoin(sessionId: number, epochAtStart: number, coinEntry: Instance): boolean
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not (isAliveCharacter(char) and hum and hrp) then return false end
	local visual, coinPos = resolveCoinTarget(coinEntry)
	if not visual or not coinPos or not isCoinAvailable(coinEntry) then return false end

	beginFlight(char, hum, hrp)
	local targetPos = computeFarmTargetPos(char, hrp, hum, visual, coinPos)
	local elapsed, touchTicks = 0, 0
	while State.autoFarmEnabled and not State.isClosed and sessionId == State.farmSessionId and epochAtStart == State.roundEpoch do
		if State.fullBagActionActive or isBagFull() or not isAliveCharacter(player.Character) then cleanupFlightState(char); return false end
		local canFarm = evaluateLiveRoundSnapshot()
		if not canFarm then cleanupFlightState(char); return false end
		if State.avoidMurdererEnabled then
			local _, mDist = getClosestMurderer(hrp.Position)
			if mDist < CONFIG.MurdererEscapeRadius then
				escapeFromMurderer(sessionId, epochAtStart, char, hrp, hum)
				return false
			end
		end
		if not isCoinAvailable(coinEntry) then
			if Flight.alignVelocity then Flight.alignVelocity.VectorVelocity = Vector3.zero end
			return true
		end
		local _, updatedCoinPos = resolveCoinTarget(coinEntry)
		coinPos = updatedCoinPos or coinPos
		targetPos = computeFarmTargetPos(char, hrp, hum, visual, coinPos)
		local toTarget = targetPos - hrp.Position
		if toTarget.Magnitude <= CONFIG.ArrivalRadius then
			updateFlightStep(hrp, hum, coinPos, toTarget * 6)
			touchTicks += 1
			if touchTicks >= 2 or not isCoinAvailable(coinEntry) then
				if Flight.alignVelocity then Flight.alignVelocity.VectorVelocity = Vector3.zero end
				return true
			end
		else
			local speed = math.clamp(State.farmSpeed, CONFIG.FarmSpeedMin, CONFIG.FarmSpeedMax)
			updateFlightStep(hrp, hum, coinPos, toTarget.Unit * speed)
		end
		elapsed += RunService.Heartbeat:Wait()
		if elapsed > CONFIG.CoinTimeout then
			local exp = os.clock() + CONFIG.CoinBlacklistTTL
			collectedCoins[coinEntry] = exp
			collectedCoins[visual] = exp
			return false
		end
	end
	cleanupFlightState(char)
	return false
end

local function stopAutoFarm(statusMsg: string?)
	State.autoFarmEnabled = false
	State.farmRunId += 1
	State.farmSessionId += 1
	cleanupFlightState(player.Character)
	ToggleFarmBtn.Text = "Auto Farm: OFF"
	ToggleFarmBtn.BackgroundColor3 = Color3.fromRGB(64, 112, 152)
	setStatusText(statusMsg or "Status: Stopped")
end

local function startAutoFarm()
	if State.autoFarmEnabled or State.isClosed then return end
	State.autoFarmEnabled = true
	State.farmRunId += 1
	State.farmSessionId += 1
	local myRun = State.farmRunId
	ToggleFarmBtn.Text = "Auto Farm: ON"
	ToggleFarmBtn.BackgroundColor3 = Color3.fromRGB(58, 158, 108)
	syncLiveStateNow(false)

	task.spawn(function()
		local clusterAnchor: Vector3? = nil
		local lastEpochSeen = State.roundEpoch
		while State.autoFarmEnabled and myRun == State.farmRunId and not State.isClosed do
			if State.roundEpoch ~= lastEpochSeen then clusterAnchor = nil; lastEpochSeen = State.roundEpoch end
			if State.fullBagActionActive then cleanupFlightState(player.Character); task.wait(0.1); continue end
			local roundOk, roundReason = evaluateLiveRoundSnapshot()
			if not roundOk then cleanupFlightState(player.Character); setStatusText(roundReason); task.wait(0.1); continue end
			if not getCoinContainer(true) then cleanupFlightState(player.Character); setStatusText("Status: Waiting CoinContainer..."); task.wait(0.2); continue end
			if isBagFull() then stopAutoFarm("Status: Bag FULL — AutoFarm OFF"); break end

			local char = player.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if not (hum and hrp) then task.wait(0.1); continue end

			if State.avoidMurdererEnabled then
				local _, mDist = getClosestMurderer(hrp.Position)
				if mDist < CONFIG.MurdererEscapeRadius then
					escapeFromMurderer(State.farmSessionId, State.roundEpoch, char, hrp, hum)
					task.wait()
					continue
				end
			end

			local coin, pos = findNearestCoin(clusterAnchor or hrp.Position, clusterAnchor and CONFIG.ClusterRadius or nil)
			if not coin then clusterAnchor = nil; coin, pos = findNearestCoin(hrp.Position, nil) end
			if not coin or not pos then cleanupFlightState(char); setStatusText("Status: Waiting safe CoinVisual..."); task.wait(0.15); continue end

			setStatusText(roundReason)
			if flyToCoin(State.farmSessionId, State.roundEpoch, coin) and State.roundEpoch == lastEpochSeen then
				local exp = os.clock() + CONFIG.CoinBlacklistTTL
				collectedCoins[coin] = exp
				local visual = resolveCoinTarget(coin)
				if visual then collectedCoins[visual] = exp end
				clusterAnchor = pos
			else
				task.wait(0.03)
			end
		end
		if myRun == State.farmRunId or not State.autoFarmEnabled then cleanupFlightState(player.Character) end
	end)
end

local function setUndergroundFarmEnabled(on: boolean)
	if State.isClosed then return end
	State.undergroundFarmEnabled = on
	UndergroundSwitch.BackgroundColor3 = on and SHOOT_ON_COLOR or SHOOT_OFF_COLOR
	TweenService:Create(UndergroundKnob, TweenInfo.new(0.15), { Position = on and SHOOT_KNOB_ON or SHOOT_KNOB_OFF }):Play()
	syncLiveStateNow(true)
end

-- === Auto Grab Gun ===
local function IsValidGunDrop(obj: Instance?): BasePart?
	if not obj or typeof(obj) ~= "Instance" or not obj:IsA("BasePart") then
		return nil
	end
	if obj.Name ~= "GunDrop" or not obj.Parent or not obj:IsDescendantOf(workspace) then
		return nil
	end
	return obj
end

local function FindGunDrop(): BasePart?
	for _, mapObj in ipairs(workspace:GetChildren()) do
		if mapObj:IsA("Model") or mapObj:IsA("Folder") then
			local gunDrop = IsValidGunDrop(mapObj:FindFirstChild("GunDrop"))
			if gunDrop then return gunDrop end
		end
	end
	for _, child in ipairs(workspace:GetChildren()) do
		local gunDrop = IsValidGunDrop(child)
		if gunDrop then return gunDrop end
	end
	for _, obj in ipairs(workspace:GetDescendants()) do
		local gunDrop = IsValidGunDrop(obj)
		if gunDrop then return gunDrop end
	end
	return nil
end

local function IsGunItem(item: Instance?): boolean
	return item ~= nil and item:IsA("Tool") and (item.Name == "Gun" or item:GetAttribute("IsGun") == true)
end

local function HasGun(plr: Player?): boolean
	if not plr then return false end
	if plr.Character then
		for _, item in ipairs(plr.Character:GetChildren()) do
			if IsGunItem(item) then return true end
		end
	end
	local backpack = plr:FindFirstChildOfClass("Backpack")
	if backpack then
		for _, item in ipairs(backpack:GetChildren()) do
			if IsGunItem(item) then return true end
		end
	end
	return false
end

local function ZeroCharacterMomentum(char: Model?, hrp: BasePart?, includeAllParts: boolean?)
	if hrp then pcall(function() hrp.AssemblyLinearVelocity = Vector3.zero; hrp.AssemblyAngularVelocity = Vector3.zero end) end
	if includeAllParts and char then
		for _, part in ipairs(char:GetChildren()) do
			if part:IsA("BasePart") then pcall(function() part.AssemblyLinearVelocity = Vector3.zero; part.AssemblyAngularVelocity = Vector3.zero end) end
		end
	end
end

local function setAutoGrabGunEnabled(on: boolean)
	if State.isClosed then return end
	State.autoGrabGunEnabled = on
	State.autoGrabRunId += 1
	local myRun = State.autoGrabRunId

	AutoGrabSwitch.BackgroundColor3 = on and SHOOT_ON_COLOR or SHOOT_OFF_COLOR
	TweenService:Create(AutoGrabKnob, TweenInfo.new(0.15), { Position = on and SHOOT_KNOB_ON or SHOOT_KNOB_OFF }):Play()

	if not on then return end

	task.spawn(function()
		while State.autoGrabGunEnabled and myRun == State.autoGrabRunId and not State.isClosed do
			local gunDrop = FindGunDrop()
			if not gunDrop then
				task.wait(0.25)
			else
				local char = LocalPlayer.Character
				local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				local myRole = getMyRoleAndDead()
				local canGrab = (not State.hasReceivedRoleData) or (myRole == "Innocent") or (myRole == "")

				if gunDrop.Parent and char and hrp and hum and hum.Health > 0 and canGrab and not HasGun(LocalPlayer) then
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

					if State.autoGrabGunEnabled and myRun == State.autoGrabRunId and not State.isClosed
						and hrp and hrp.Parent and hum and hum.Health > 0 then
						pcall(function()
							hrp.CFrame = originalCFrame
						end)
						ZeroCharacterMomentum(char, hrp, false)
					end

					while State.autoGrabGunEnabled and myRun == State.autoGrabRunId and not State.isClosed
						and gunDrop and gunDrop.Parent and not HasGun(LocalPlayer) do
						task.wait(0.05)
					end
				end
				task.wait(0.05)
			end
		end
	end)
end

-- === Shoot Murderer + защита от стен ===
local ShootConfig = {
	ShotCooldown = 0.75,
	MaxShotDistance = 10000,
	MinLeadTime = 0.02,
	MaxLeadTime = 0.6,
	ExtraLead = 0.03,
	SampleWindow = 0.3,
	TeleportJump = 100,
	TeleportSettle = 0.15,
}

local lastShotT, shootingBusy, shootEnabled, shootRunId = 0, false, false, 0
local aimPart: BasePart? = nil
local aimSamples: { { t: number, pos: Vector3 } } = {}
local aimTeleportUntil = 0
local murdererTrackConn: RBXScriptConnection? = nil
local shootDataConn: RBXScriptConnection? = nil
local lastGunWallCheckT, lastGunWallTeleportT = 0, 0

local function getMurdererChar(): Model?
	for name, e in pairs(roundRolesCache) do
		if e.Role == "Murderer" and not e.Dead then
			local plr = Players:FindFirstChild(name)
			if plr and plr ~= LocalPlayer and isAliveCharacter(plr.Character) then return plr.Character end
		end
	end
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer and isAliveCharacter(plr.Character) then
			local bp = plr:FindFirstChildOfClass("Backpack")
			if plr.Character:FindFirstChild("Knife") or (bp and bp:FindFirstChild("Knife")) then return plr.Character end
		end
	end
	return nil
end

local function updateAimTrack()
	local mc = getMurdererChar()
	local part = mc and (mc:FindFirstChild("LowerTorso") or mc:FindFirstChild("Torso") or mc:FindFirstChild("HumanoidRootPart")) :: BasePart?
	if part ~= aimPart then aimPart = part; table.clear(aimSamples) end
	if not part then return end
	local now, pos = os.clock(), part.Position
	local last = aimSamples[#aimSamples]
	if last and (pos - last.pos).Magnitude > ShootConfig.TeleportJump then
		table.clear(aimSamples)
		aimTeleportUntil = now + ShootConfig.TeleportSettle
	end
	table.insert(aimSamples, { t = now, pos = pos })
	while #aimSamples > 2 and (now - aimSamples[1].t) > ShootConfig.SampleWindow do table.remove(aimSamples, 1) end
end

local function ensureGunEquipped(): Tool?
	local c = LocalPlayer.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	if not (c and h and h.Health > 0) then return nil end
	local eq = c:FindFirstChild("Gun")
	if eq and eq:IsA("Tool") then return eq end
	local bp = LocalPlayer:FindFirstChildOfClass("Backpack")
	local bg = bp and bp:FindFirstChild("Gun")
	if bg and bg:IsA("Tool") then
		h:EquipTool(bg)
		task.wait(0.15)
		return c:FindFirstChild("Gun") :: Tool?
	end
	return nil
end

local function guardGunFromWallIntersection(gun: Tool): boolean
	local now = os.clock()
	if now - lastGunWallCheckT < 0.08 then return false end
	lastGunWallCheckT = now
	local char = LocalPlayer.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local handle = gun:FindFirstChild("Handle") :: BasePart?
	if not (char and hrp and handle) then return false end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char, gun }
	params.MaxParts = 8
	local hits = workspace:GetPartBoundsInBox(handle.CFrame, handle.Size + Vector3.new(0.3, 0.3, 0.3), params)
	for _, h in ipairs(hits) do
		if h:IsA("BasePart") and h.CanCollide and (now - lastGunWallTeleportT) >= 0.25 then
			lastGunWallTeleportT = now
			local safePos = hrp.Position - hrp.CFrame.LookVector * 3 + Vector3.new(0, 0.35, 0)
			pcall(function() hrp.CFrame = CFrame.new(safePos, safePos + hrp.CFrame.LookVector) end)
			ZeroCharacterMomentum(char, hrp, true)
			setStatusText("Status: Gun unclipped from wall")
			return true
		end
	end
	return false
end

local function shootMurderer()
	if shootingBusy or (os.clock() - lastShotT) < ShootConfig.ShotCooldown then return end
	shootingBusy = true
	pcall(function()
		local gun = ensureGunEquipped()
		local rem = gun and gun:FindFirstChild("Shoot", true)
		local mc = getMurdererChar()
		local lt = mc and (mc:FindFirstChild("LowerTorso") or mc:FindFirstChild("Torso") or mc:FindFirstChild("HumanoidRootPart")) :: BasePart?
		local root = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not (rem and rem:IsA("RemoteEvent") and lt and root) then return end
		local orig = lt.Position
		if (orig - root.Position).Magnitude > ShootConfig.MaxShotDistance then return end
		local tgt = orig
		if #aimSamples >= 2 and os.clock() >= aimTeleportUntil then
			local a, b = aimSamples[1], aimSamples[#aimSamples]
			local span = b.t - a.t
			if span >= 0.05 then
				local vel = (b.pos - a.pos) / span
				local ms = 80
				pcall(function() ms = Stats.Network.ServerStatsItem["Data Ping"]:GetValue() end)
				local lead = math.clamp(math.max(0, ms) / 1000 + ShootConfig.ExtraLead, ShootConfig.MinLeadTime, ShootConfig.MaxLeadTime)
				tgt = orig + vel * lead
			end
		end
		lastShotT = os.clock()
		rem:FireServer(CFrame.lookAt(orig, tgt), CFrame.new(tgt))
	end)
	shootingBusy = false
end

local function setShootEnabled(on: boolean)
	if State.isClosed then return end
	shootEnabled = on
	shootRunId += 1
	local myRun = shootRunId
	ShootSwitch.BackgroundColor3 = on and SHOOT_ON_COLOR or SHOOT_OFF_COLOR
	TweenService:Create(ShootKnob, TweenInfo.new(0.15), { Position = on and SHOOT_KNOB_ON or SHOOT_KNOB_OFF }):Play()
	if not on then
		if murdererTrackConn then murdererTrackConn:Disconnect(); murdererTrackConn = nil end
		table.clear(aimSamples)
		return
	end
	if not murdererTrackConn then murdererTrackConn = RunService.Heartbeat:Connect(updateAimTrack) end
	task.spawn(function()
		while shootEnabled and myRun == shootRunId and not State.isClosed do
			if isBagFull() and isAliveCharacter(LocalPlayer.Character) and os.clock() >= aimTeleportUntil then
				local gun = ensureGunEquipped()
				if gun and not guardGunFromWallIntersection(gun) then shootMurderer() end
			end
			task.wait(0.1)
		end
	end)
end

-- === Kill All (bag full) ===
local KillAllState = { enabled = false, anchor = nil :: CFrame?, lastEquip = 0, lastAttack = 0 }

local function resetKillAllAnchor()
	KillAllState.anchor = nil
	KillAllState.lastAttack = 0
	local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health > 0 then pcall(function() hum.AutoRotate = true end) end
end

local function setKillAllEnabled(on: boolean)
	if State.isClosed then return end
	KillAllState.enabled = on
	if not on then resetKillAllAnchor() end
	KillAllSwitch.BackgroundColor3 = on and SHOOT_ON_COLOR or SHOOT_OFF_COLOR
	TweenService:Create(KillAllKnob, TweenInfo.new(0.15), { Position = on and SHOOT_KNOB_ON or SHOOT_KNOB_OFF }):Play()
end

local killAllConn = RunService.Heartbeat:Connect(function()
	if State.isClosed or not KillAllState.enabled or not isBagFull() then
		if KillAllState.anchor then resetKillAllAnchor() end
		return
	end
	local char = LocalPlayer.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not (isAliveCharacter(char) and hrp and hum) then return end
	local bp = LocalPlayer:FindFirstChildOfClass("Backpack")
	local knife = (char:FindFirstChild("Knife") or (bp and bp:FindFirstChild("Knife"))) :: Tool?
	if not knife or not knife:IsA("Tool") then return end

	cleanupFlightState(char)
	KillAllState.anchor = KillAllState.anchor or hrp.CFrame
	if knife.Parent ~= char and tick() - KillAllState.lastEquip >= 0.08 then
		KillAllState.lastEquip = tick()
		pcall(function() hum:EquipTool(knife) end)
		return
	end
	local strikePoint = KillAllState.anchor.Position + KillAllState.anchor.LookVector * 1.8
	local anyTarget = false
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer and isAliveCharacter(plr.Character) then
			local tRoot = plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if tRoot and not tRoot.Anchored then
				anyTarget = true
				pcall(function() tRoot.CFrame = CFrame.new(strikePoint); tRoot.AssemblyLinearVelocity = Vector3.zero end)
				local handle = knife:FindFirstChild("Handle") :: BasePart?
				if handle and typeof(firetouchinterest) == "function" then
					pcall(function() firetouchinterest(handle, tRoot, 0); firetouchinterest(handle, tRoot, 1) end)
				end
			end
		end
	end
	if anyTarget and tick() - KillAllState.lastAttack >= 0.25 then
		KillAllState.lastAttack = tick()
		pcall(function() knife:Activate() end)
		local ev = knife:FindFirstChild("KnifeStabbed", true)
		if ev and ev:IsA("RemoteEvent") then pcall(function() ev:FireServer() end) end
	elseif not anyTarget then
		pcall(function() hrp.CFrame = KillAllState.anchor end)
		resetKillAllAnchor()
	end
end)

-- === Кнопки, слайдер, перетаскивание и ремоуты ===
UndergroundSwitch.Activated:Connect(function() setUndergroundFarmEnabled(not State.undergroundFarmEnabled) end)
AutoGrabSwitch.Activated:Connect(function() setAutoGrabGunEnabled(not State.autoGrabGunEnabled) end)
ShootSwitch.Activated:Connect(function() setShootEnabled(not shootEnabled) end)
KillAllSwitch.Activated:Connect(function() setKillAllEnabled(not KillAllState.enabled) end)
ToggleFarmBtn.Activated:Connect(function()
	if State.autoFarmEnabled then stopAutoFarm("Status: Stopped") else startAutoFarm() end
end)
AvoidMurdererBtn.Activated:Connect(function()
	State.avoidMurdererEnabled = not State.avoidMurdererEnabled
	AvoidMurdererBtn.Text = State.avoidMurdererEnabled and "Avoid Murderer: ON" or "Avoid Murderer: OFF"
	AvoidMurdererBtn.BackgroundColor3 = State.avoidMurdererEnabled and Color3.fromRGB(58, 158, 108) or Color3.fromRGB(118, 86, 86)
end)

local pillDragged = false
MinimizeBtn.Activated:Connect(function()
	if State.isClosed then return end
	MiniPill.Position = Window.Position
	Window.Visible = false
	MiniPill.Visible = true
end)
MiniPill.Activated:Connect(function()
	if State.isClosed or pillDragged then pillDragged = false; return end
	Window.Position = MiniPill.Position
	MiniPill.Visible = false
	Window.Visible = true
end)

local slidingSpeed = false
local function updateSpeedFromInput(inputPosX: number)
	local absPos = SliderTrack.AbsolutePosition.X
	local absSize = math.max(1, SliderTrack.AbsoluteSize.X)
	local alpha = math.clamp((inputPosX - absPos) / absSize, 0, 1)
	local raw = CONFIG.FarmSpeedMin + alpha * (CONFIG.FarmSpeedMax - CONFIG.FarmSpeedMin)
	State.farmSpeed = math.clamp(math.floor(raw + 0.5), CONFIG.FarmSpeedMin, CONFIG.FarmSpeedMax)
	SliderFill.Size = UDim2.new((State.farmSpeed - CONFIG.FarmSpeedMin) / (CONFIG.FarmSpeedMax - CONFIG.FarmSpeedMin), 0, 1, 0)
	SpeedHeader.Text = ("Farm Speed: %d studs/s"):format(State.farmSpeed)
end

SliderTrack.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		slidingSpeed = true
		updateSpeedFromInput(input.Position.X)
	end
end)

local dragging = false
local dragTarget: GuiObject? = nil
local dragStart = Vector3.zero
local startPos = UDim2.new()

local function isInteractiveDragBlock(inst: Instance?): boolean
	if not inst then return false end
	return inst == SliderTrack or inst:IsDescendantOf(SliderTrack)
		or inst == UndergroundSwitch or inst:IsDescendantOf(UndergroundSwitch)
		or inst == AutoGrabSwitch or inst:IsDescendantOf(AutoGrabSwitch)
		or inst == ShootSwitch or inst:IsDescendantOf(ShootSwitch)
		or inst == KillAllSwitch or inst:IsDescendantOf(KillAllSwitch)
		or inst == FarmTabBtn or inst == CloseBtn or inst == MinimizeBtn
		or inst == ToggleFarmBtn or inst == AvoidMurdererBtn
end

local function attachDrag(guiObj: GuiObject, target: GuiObject)
	guiObj.InputBegan:Connect(function(input)
		if dragging or State.isClosed then return end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			if target == Window and isInteractiveDragBlock(guiObj) then return end
			dragging, dragTarget, dragStart, startPos = true, target, input.Position, target.Position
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
	if State.isClosed then return end
	if slidingSpeed and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		updateSpeedFromInput(input.Position.X)
		return
	end
	if dragging and dragTarget and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		local delta = input.Position - dragStart
		if dragTarget == MiniPill and delta.Magnitude > 8 then pillDragged = true end
		dragTarget.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
	end
end)

local EndedConn = UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging, dragTarget, slidingSpeed = false, nil, false
	end
end)

local InvConn: RBXScriptConnection? = nil
local invEventInst = InventoryRemotes and InventoryRemotes:FindFirstChild("InventoryDataChanged")
if invEventInst then
	if invEventInst:IsA("BindableEvent") then
		InvConn = invEventInst.Event:Connect(function(_, changedItem)
			if changedItem == CurrencyName or changedItem == nil then UpdateCurrencyLabels() end
		end)
	elseif invEventInst:IsA("RemoteEvent") then
		InvConn = invEventInst.OnClientEvent:Connect(function(_, changedItem)
			if changedItem == CurrencyName or changedItem == nil then UpdateCurrencyLabels() end
		end)
	end
end

local CoinCollectedConn = CoinCollectedRemote and CoinCollectedRemote:IsA("RemoteEvent")
	and CoinCollectedRemote.OnClientEvent:Connect(function(bagId, currentCoins, maxCoins)
		local prev = State.currentBagCoins
		local newCoins = tonumber(currentCoins) or prev
		SetBagCount(newCoins, maxCoins)
		if newCoins - prev > 0 then showCoinToast(newCoins - prev) end
		if bagId and type(currentCoins) == "number" and type(maxCoins) == "number" and maxCoins > 0 and currentCoins >= maxCoins then
			BagCaption.Text = "FULL!"
			if State.autoFarmEnabled then stopAutoFarm("Status: Bag FULL — AutoFarm OFF") end
		end
	end) or nil

local CoinsStartedConn = CoinsStartedRemote and CoinsStartedRemote:IsA("RemoteEvent")
	and CoinsStartedRemote.OnClientEvent:Connect(function(bagsData)
		resetRoundState(nil, true)
		State.hasReceivedRoleData = true
		State.roundActive = true
		if type(bagsData) == "table" then
			for _, info in pairs(bagsData) do
				if type(info) == "table" and type(info.Max) == "number" and info.Max > 0 then State.bagMax = info.Max; break end
			end
		end
		SetBagCount(0, State.bagMax)
		syncLiveStateNow(false)
	end) or nil

local lastPrune, lastMurdererScan, lastLiveStateCheck = 0, 0, 0
local LiveSyncConn = RunService.Heartbeat:Connect(function()
	if State.isClosed then return end
	local now = os.clock()
	if now - lastMurdererScan >= CONFIG.MurdererScanInterval then lastMurdererScan = now; refreshMurdererPositions() end
	if now - lastLiveStateCheck >= CONFIG.LiveStateCheckInterval then lastLiveStateCheck = now; syncLiveStateNow(false) end
	if now - lastPrune >= 0.5 then
		lastPrune = now
		pruneExpiredRoles(now)
		for inst, exp in pairs(collectedCoins) do
			if typeof(inst) ~= "Instance" or not inst.Parent or now >= exp then collectedCoins[inst] = nil end
		end
	end
	if cachedCoinContainer and not isValidCoinContainer(cachedCoinContainer) then
		cachedCoinContainer = nil
		activeCoinContainerRef = nil
		State.roundActive = false
		invalidateFarmSession("Status: CoinContainer removed — waiting")
	end
end)

local WorkspaceAddedConn = workspace.DescendantAdded:Connect(function(desc)
	if not State.isClosed and desc.Name == "CoinContainer" then
		bindCoinContainer(desc)
		syncLiveStateNow(false)
	end
end)

local RespawnConn = player.CharacterAdded:Connect(function(newChar)
	cleanupFlightState(newChar)
	resetKillAllAnchor()
	if State.autoFarmEnabled then invalidateFarmSession("Status: Respawned — checking round") end
	syncLiveStateNow(false)
end)

local function shutdown()
	if State.isClosed then return end
	State.isClosed = true
	State.autoFarmEnabled = false
	State.undergroundFarmEnabled = false
	State.autoGrabGunEnabled = false
	State.autoGrabRunId += 1
	shootEnabled = false
	shootRunId += 1
	KillAllState.enabled = false
	resetKillAllAnchor()
	cleanupFlightState(player.Character)
	if containerRemovingConn then containerRemovingConn:Disconnect(); containerRemovingConn = nil end
	for _, c in ipairs(roundConnections) do c:Disconnect() end
	table.clear(roundConnections)
	for plr in pairs(playerDynamicConns) do clearPlayerDynamicWatch(plr) end
	for _, conn in ipairs({ killAllConn, shootDataConn, murdererTrackConn, LiveSyncConn, WorkspaceAddedConn, InvConn, CoinCollectedConn, CoinsStartedConn, RespawnConn, ChangedConn, EndedConn }) do
		if conn then conn:Disconnect() end
	end
	if MiniPill and MiniPill.Parent then MiniPill:Destroy() end
end

CloseBtn.Activated:Connect(function() shutdown(); ScreenGui:Destroy() end)
ScreenGui.Destroying:Connect(shutdown)

syncLiveStateNow(false)
selectTab("Farm")
