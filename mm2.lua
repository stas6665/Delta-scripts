-- Окно Christmas2026 (увеличенное) + счётчик Snow Token + счётчик сумки + AutoFarm MM2
-- Executor: Delta (Android)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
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

local Remotes = ReplicatedStorage:FindFirstChild("Remotes")
local InventoryRemotes = Remotes and Remotes:FindFirstChild("Inventory")
local GameplayRemotes = Remotes and Remotes:FindFirstChild("Gameplay")
local CoinCollectedRemote = GameplayRemotes and GameplayRemotes:FindFirstChild("CoinCollected")
local CoinsStartedRemote = GameplayRemotes and GameplayRemotes:FindFirstChild("CoinsStarted")

local CurrencyName = "SnowToken"
if EventInfoService and type(EventInfoService.WaitForInitializedAsync) == "function" then
	pcall(function()
		local svc = EventInfoService:WaitForInitializedAsync()
		local mainEvent = svc and svc.GetMainEvent and svc:GetMainEvent()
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
	MurdererScanInterval = 0.12,
	LiveStateCheckInterval = 0.15,
	RoleCacheTTL = 90,
	ContainerSearchCooldown = 0.35,
	TeleportCooldown = 0.9,
	TeleportFrames = 1,
	UndergroundMargin = 0.15,
	TargetCoins = 100000,
	GingersprayImage = "rbxassetid://11314183959",
	FallbackSnowTokenIcon = "rbxassetid://11314183959",
}

local farmSpeed = CONFIG.FarmSpeedDefault
local autoFarmEnabled = false
local avoidMurdererEnabled = true
local fullBagActionActive = false
local farmMethod = "Fast" -- Fast | Teleport | Underground
local teleportReturnCFrame: CFrame? = nil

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

-- Поиск оригинального FontFace MM2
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
					if desc:IsA("TextLabel") and desc.Name == name then
						local ok, ff = pcall(function() return desc.FontFace end)
						if ok and ff then return desc end
					end
				end
			end
			for _, desc in ipairs(root:GetDescendants()) do
				if desc:IsA("TextLabel") then
					local ok, ff = pcall(function() return desc.FontFace end)
					if ok and ff then return desc end
				end
			end
		end
	end
	return nil
end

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

local MM2FontSource = FindMM2FontSource()

-- === ScreenGui ===
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "Christmas2026_TokenHUD"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.IgnoreGuiInset = true
ScreenGui.Parent = PlayerGui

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

-- === Увеличенное окно + авто-скейл под Android ===
local RIGHT_PANEL_W = 220
local SIDEBAR_W = 88
local WIN_W = 524 + SIDEBAR_W
local WIN_H = 404

local Window = Instance.new("Frame")
Window.Name = "Window"
Window.Size = UDim2.new(0, WIN_W, 0, WIN_H)
Window.Position = UDim2.new(0.5, -WIN_W // 2, 0.14, 0)
Window.BackgroundColor3 = Color3.fromRGB(154, 192, 222)
Window.BackgroundTransparency = 0.12
Window.BorderSizePixel = 0
Window.ClipsDescendants = true
Window.Active = true
Window.Parent = ScreenGui

local WinScale = Instance.new("UIScale")
WinScale.Parent = Window

local function updateMobileScale()
	local cam = workspace.CurrentCamera
	if not cam then return end
	local vp = cam.ViewportSize
	if vp.X <= 0 or vp.Y <= 0 then return end
	local sx = (vp.X - 24) / WIN_W
	local sy = (vp.Y - 24) / WIN_H
	WinScale.Scale = math.clamp(math.min(sx, sy, 1), 0.55, 1)
end
updateMobileScale()
local vpConn = workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(updateMobileScale)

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

-- === Левая панель вкладок ===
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

-- === Страница вкладки Farm ===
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
if MM2FontSource then pcall(function() MinimizeBtn.FontFace = MM2FontSource.FontFace end) end
Instance.new("UICorner", MinimizeBtn).CornerRadius = UDim.new(0, 6)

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
if MM2FontSource then pcall(function() CloseBtn.FontFace = MM2FontSource.FontFace end) end
Instance.new("UICorner", CloseBtn).CornerRadius = UDim.new(0, 6)

local TitleLabel = Instance.new("TextLabel")
TitleLabel.Name = "BalanceTitle"
TitleLabel.Size = UDim2.new(1, -116, 0, 32)
TitleLabel.Position = UDim2.new(0, 14, 0, 10)
TitleLabel.BackgroundTransparency = 1
TitleLabel.Text = "Твой баланс"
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

if MM2FontSource then ApplyMM2Font(TitleLabel, MM2FontSource) end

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
	if okClone and ClonedTokens and ClonedTokens:IsA("GuiObject") then
		for _, d in ipairs(ClonedTokens:GetDescendants()) do
			if d:IsA("LuaSourceContainer") or d:IsA("UIAspectRatioConstraint") or d:IsA("UISizeConstraint") then
				d:Destroy()
			end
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

local BagCaption = Instance.new("TextLabel")
BagCaption.Name = "BagCaption"
BagCaption.Size = UDim2.new(0.45, -8, 1, 0)
BagCaption.Position = UDim2.new(0, 10, 0, 0)
BagCaption.BackgroundTransparency = 1
BagCaption.Text = "В сумке"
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
local OrigBagIconImage = ""
if OrigBagContainer then
	for _, child in ipairs(OrigBagContainer:GetChildren()) do
		if child:IsA("Frame") then
			local cf = child:FindFirstChild("CurrencyFrame")
			local icon = cf and cf:FindFirstChild("Icon")
			if icon then
				if icon:IsA("ImageLabel") and icon.Image ~= "" then OrigBagIconImage = icon.Image end
				local coins = icon:FindFirstChild("Coins")
				if coins and coins:IsA("TextLabel") then OrigCoinsLabel = coins end
			end
			if OrigCoinsLabel then break end
		end
	end
end

if OrigCoinsLabel and pcall(function() return OrigCoinsLabel.FontFace end) then
	ApplyMM2Font(BagCountLabel, OrigCoinsLabel)
	ApplyMM2Font(BagCaption, OrigCoinsLabel)
elseif MM2FontSource then
	ApplyMM2Font(BagCountLabel, MM2FontSource)
	ApplyMM2Font(BagCaption, MM2FontSource)
end

-- === Панель AutoFarm ===
local FarmPanel = Instance.new("ScrollingFrame")
FarmPanel.Name = "AutoFarmPanel"
FarmPanel.Position = UDim2.new(0, 12, 0, 168)
FarmPanel.Size = UDim2.new(1, -(RIGHT_PANEL_W + 24), 0, 224)
FarmPanel.BackgroundColor3 = Color3.fromRGB(108, 142, 174)
FarmPanel.BackgroundTransparency = 0.15
FarmPanel.BorderSizePixel = 0
FarmPanel.ZIndex = 4
FarmPanel.Parent = FarmTab
Instance.new("UICorner", FarmPanel).CornerRadius = UDim.new(0, 10)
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

local ToggleFarmBtn = Instance.new("TextButton")
ToggleFarmBtn.Name = "ToggleAutoFarm"
ToggleFarmBtn.Size = UDim2.new(1, -16, 0, 32)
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
SpeedHeader.BackgroundTransparency = 1
SpeedHeader.Text = ("Farm Speed: %d studs/s"):format(farmSpeed)
SpeedHeader.AutoLocalize = false
SpeedHeader.TextColor3 = Color3.fromRGB(255, 255, 255)
SpeedHeader.TextScaled = true
SpeedHeader.TextXAlignment = Enum.TextXAlignment.Left
SpeedHeader.ZIndex = 5
SpeedHeader.Parent = FarmPanel

local SliderTrack = Instance.new("Frame")
SliderTrack.Name = "SpeedTrack"
SliderTrack.Size = UDim2.new(1, -18, 0, 22)
SliderTrack.BackgroundColor3 = Color3.fromRGB(54, 82, 110)
SliderTrack.BorderSizePixel = 0
SliderTrack.Active = true
SliderTrack.ZIndex = 5
SliderTrack.Parent = FarmPanel
Instance.new("UICorner", SliderTrack).CornerRadius = UDim.new(0, 6)

local SliderFill = Instance.new("Frame")
SliderFill.Name = "Fill"
SliderFill.Size = UDim2.new((farmSpeed - CONFIG.FarmSpeedMin) / (CONFIG.FarmSpeedMax - CONFIG.FarmSpeedMin), 0, 1, 0)
SliderFill.BackgroundColor3 = Color3.fromRGB(130, 206, 255)
SliderFill.BorderSizePixel = 0
SliderFill.ZIndex = 6
SliderFill.Parent = SliderTrack
Instance.new("UICorner", SliderFill).CornerRadius = UDim.new(0, 6)

local StatusLabel = Instance.new("TextLabel")
StatusLabel.Name = "StatusLabel"
StatusLabel.Size = UDim2.new(1, -16, 0, 30)
StatusLabel.BackgroundTransparency = 1
StatusLabel.Text = "Status: Idle"
StatusLabel.AutoLocalize = false
StatusLabel.TextColor3 = Color3.fromRGB(235, 248, 255)
StatusLabel.TextScaled = true
StatusLabel.TextXAlignment = Enum.TextXAlignment.Left
StatusLabel.ZIndex = 5
StatusLabel.Parent = FarmPanel

local ShootRow = Instance.new("Frame")
ShootRow.Name = "ShootMurdererRow"
ShootRow.Size = UDim2.new(1, -16, 0, 30)
ShootRow.BackgroundTransparency = 1
ShootRow.ZIndex = 5
ShootRow.Parent = FarmPanel

local ShootLabel = Instance.new("TextLabel")
ShootLabel.Name = "ShootLabel"
ShootLabel.Size = UDim2.new(1, -62, 1, 0)
ShootLabel.BackgroundTransparency = 1
ShootLabel.Text = "Shoot Murderer (bag full)"
ShootLabel.AutoLocalize = false
ShootLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
ShootLabel.TextScaled = true
ShootLabel.TextXAlignment = Enum.TextXAlignment.Left
ShootLabel.ZIndex = 5
ShootLabel.Parent = ShootRow

local SHOOT_OFF_COLOR = Color3.fromRGB(84, 110, 138)
local SHOOT_ON_COLOR = Color3.fromRGB(58, 158, 108)
local SHOOT_KNOB_OFF = UDim2.new(0, 3, 0.5, -9)
local SHOOT_KNOB_ON = UDim2.new(1, -21, 0.5, -9)

local ShootSwitch = Instance.new("TextButton")
ShootSwitch.Name = "ShootMurdererSwitch"
ShootSwitch.Size = UDim2.new(0, 50, 0, 24)
ShootSwitch.Position = UDim2.new(1, -50, 0.5, -12)
ShootSwitch.BackgroundColor3 = SHOOT_OFF_COLOR
ShootSwitch.Text = ""
ShootSwitch.AutoLocalize = false
ShootSwitch.AutoButtonColor = false
ShootSwitch.BorderSizePixel = 0
ShootSwitch.ZIndex = 5
ShootSwitch.Parent = ShootRow
Instance.new("UICorner", ShootSwitch).CornerRadius = UDim.new(0, 12)

local ShootKnob = Instance.new("Frame")
ShootKnob.Name = "Knob"
ShootKnob.Size = UDim2.new(0, 18, 0, 18)
ShootKnob.Position = SHOOT_KNOB_OFF
ShootKnob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
ShootKnob.BorderSizePixel = 0
ShootKnob.ZIndex = 6
ShootKnob.Parent = ShootSwitch
Instance.new("UICorner", ShootKnob).CornerRadius = UDim.new(0, 9)

local METHOD_ACTIVE_COLOR = Color3.fromRGB(58, 158, 108)
local METHOD_INACTIVE_COLOR = Color3.fromRGB(84, 110, 138)

local MethodHeader = Instance.new("TextButton")
MethodHeader.Name = "FarmMethodHeader"
MethodHeader.Size = UDim2.new(1, -16, 0, 30)
MethodHeader.BackgroundColor3 = Color3.fromRGB(64, 112, 152)
MethodHeader.Text = "Farm method: Fast  [+]"
MethodHeader.AutoLocalize = false
MethodHeader.TextColor3 = Color3.fromRGB(255, 255, 255)
MethodHeader.TextScaled = true
MethodHeader.BorderSizePixel = 0
MethodHeader.ZIndex = 5
MethodHeader.Parent = FarmPanel
Instance.new("UICorner", MethodHeader).CornerRadius = UDim.new(0, 7)

local MethodBody = Instance.new("Frame")
MethodBody.Name = "FarmMethodBody"
MethodBody.Size = UDim2.new(1, -16, 0, 136)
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
	b.BackgroundColor3 = (name == "Fast") and METHOD_ACTIVE_COLOR or METHOD_INACTIVE_COLOR
	b.Text = METHOD_LABELS[name]
	b.AutoLocalize = false
	b.TextColor3 = Color3.fromRGB(255, 255, 255)
	b.TextScaled = true
	b.BorderSizePixel = 0
	b.ZIndex = 6
	b.Parent = MethodBody
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 7)
	MethodButtons[name] = b
end

local SetAnchorBtn = Instance.new("TextButton")
SetAnchorBtn.Name = "SetAnchor"
SetAnchorBtn.Position = UDim2.new(0, 0, 0, 102)
SetAnchorBtn.Size = UDim2.new(1, 0, 0, 30)
SetAnchorBtn.BackgroundColor3 = Color3.fromRGB(78, 118, 156)
SetAnchorBtn.Text = "Set Anchor Here (Teleport)"
SetAnchorBtn.AutoLocalize = false
SetAnchorBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
SetAnchorBtn.TextScaled = true
SetAnchorBtn.BorderSizePixel = 0
SetAnchorBtn.ZIndex = 6
SetAnchorBtn.Parent = MethodBody
Instance.new("UICorner", SetAnchorBtn).CornerRadius = UDim.new(0, 7)

for i, obj in ipairs({ MethodHeader, MethodBody, ToggleFarmBtn, AvoidMurdererBtn, SpeedHeader, SliderTrack, StatusLabel, ShootRow }) do
	obj.LayoutOrder = i
end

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
MiniPill.Text = "  100000/0  •  Christmas2026"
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

local function setStatusText(text: string)
	if not isClosed and StatusLabel and StatusLabel.Parent then
		StatusLabel.Text = text
	end
end

-- Безопасный PlayerModule:GetControls() (в Delta/Android не падает)
local function getPlayerControls()
	if cachedControls then return cachedControls end
	local ps = player:FindFirstChild("PlayerScripts")
	local pm = ps and ps:FindFirstChild("PlayerModule")
	if not pm or not pm:IsA("ModuleScript") then return nil end
	local ok, mod = pcall(require, pm)
	if ok and type(mod) == "table" and type(mod.GetControls) == "function" then
		local okC, ctrl = pcall(mod.GetControls, mod)
		if okC and ctrl and type(ctrl.Enable) == "function" and type(ctrl.Disable) == "function" then
			cachedControls = ctrl
			return ctrl
		end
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

-- Безопасное форматирование числа токенов
local function formatTokenCount(owned: any): string
	local n = tonumber(owned) or 0
	if ItemService and type(ItemService.CommaNumber) == "function" then
		local ok, formatted = pcall(ItemService.CommaNumber, ItemService, n)
		if ok and formatted ~= nil then
			return tostring(formatted)
		end
	end
	return tostring(math.floor(n))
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

local function UpdateCurrencyLabels()
	local owned = (ProfileData and ProfileData.Materials and ProfileData.Materials.Owned and ProfileData.Materials.Owned[CurrencyName]) or 0
	if BalanceLabel and BalanceLabel.Parent then
		BalanceLabel.Text = formatTokenCount(owned)
	end
	local profileCoins = math.floor(getProfileCoinsCount())
	GoalText.Text = ("%d/%d"):format(CONFIG.TargetCoins, profileCoins)
	MiniPill.Text = ("  %d/%d  •  Christmas2026"):format(CONFIG.TargetCoins, profileCoins)
end

UpdateCurrencyLabels()

-- Безопасная подписка на PlayerDataChanged (без WaitForChild с nil)
local shootDataConn: RBXScriptConnection? = nil
task.spawn(function()
	local r = ReplicatedStorage:FindFirstChild("Remotes") or ReplicatedStorage:WaitForChild("Remotes", 10)
	local g = r and (r:FindFirstChild("Gameplay") or r:WaitForChild("Gameplay", 10))
	local ev = g and (g:FindFirstChild("PlayerDataChanged") or g:WaitForChild("PlayerDataChanged", 10))
	if isClosed or not ev or not ev:IsA("RemoteEvent") then return end
	shootDataConn = ev.OnClientEvent:Connect(function(payload)
		if type(payload) == "table" then
			for k, v in pairs(payload) do
				if type(v) == "table" then
					playerRoundData[tostring(k)] = v
				end
			end
		end
	end)
end)

-- Перетаскивание и закрытие
local dragging = false
local dragTarget: GuiObject? = nil
local dragStart = Vector3.zero
local startPos = UDim2.new()
local pillDragged = false
local slidingSpeed = false

local function updateSpeedFromInput(inputPosX: number)
	FarmPanel.ScrollingEnabled = false
	local absPos = SliderTrack.AbsolutePosition.X
	local absSize = math.max(1, SliderTrack.AbsoluteSize.X)
	local alpha = math.clamp((inputPosX - absPos) / absSize, 0, 1)
	local raw = CONFIG.FarmSpeedMin + alpha * (CONFIG.FarmSpeedMax - CONFIG.FarmSpeedMin)
	farmSpeed = math.clamp(math.floor(raw + 0.5), CONFIG.FarmSpeedMin, CONFIG.FarmSpeedMax)
	SliderFill.Size = UDim2.new((farmSpeed - CONFIG.FarmSpeedMin) / (CONFIG.FarmSpeedMax - CONFIG.FarmSpeedMin), 0, 1, 0)
	SpeedHeader.Text = ("Farm Speed: %d studs/s"):format(farmSpeed)
end

SliderTrack.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		slidingSpeed = true
		updateSpeedFromInput(input.Position.X)
	end
end)

MinimizeBtn.Activated:Connect(function()
	if isClosed then return end
	dragging = false
	dragTarget = nil
	MiniPill.Position = Window.Position
	Window.Visible = false
	MiniPill.Visible = true
end)

MiniPill.Activated:Connect(function()
	if isClosed or pillDragged then
		pillDragged = false
		return
	end
	Window.Position = MiniPill.Position
	MiniPill.Visible = false
	Window.Visible = true
end)

local ChangedConn = UserInputService.InputChanged:Connect(function(input)
	if isClosed then return end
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
	FarmPanel.ScrollingEnabled = true
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging = false
		dragTarget = nil
		slidingSpeed = false
	end
end)

local function shutdown()
	if isClosed then return end
	isClosed = true
	setManualControlsLocked(false)
	if vpConn then vpConn:Disconnect() end
	if shootDataConn then shootDataConn:Disconnect() end
	if ChangedConn then ChangedConn:Disconnect() end
	if EndedConn then EndedConn:Disconnect() end
	if MiniPill and MiniPill.Parent then MiniPill:Destroy() end
end

CloseBtn.Activated:Connect(function()
	shutdown()
	ScreenGui:Destroy()
end)

ScreenGui.Destroying:Connect(shutdown)
selectTab("Farm")
setStatusText("Status: Ready (Android UI fixed)")
