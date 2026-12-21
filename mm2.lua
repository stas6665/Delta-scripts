-- Окно Christmas2026 (увеличенное) + счётчик Snow Token + счётчик сумки + AutoFarm MM2
-- Executor: Delta (Android)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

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
	MurdererScanInterval = 0.12,
	LiveStateCheckInterval = 0.15,
	RoleCacheTTL = 90,
	ContainerSearchCooldown = 0.35,
	TargetCoins = 100000,
	GingersprayImage = "rbxassetid://11314183959",
	FallbackSnowTokenIcon = "rbxassetid://11314183959",
}

local farmSpeed = CONFIG.FarmSpeedDefault
local autoFarmEnabled = false
local avoidMurdererEnabled = true
local fullBagActionActive = false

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

-- === Увеличенное окно (лево: баланс/сумка/AutoFarm, право: Gingerspray + 100000/монеты + SnowToken) ===
local RIGHT_PANEL_W = 220
local Window = Instance.new("Frame")
Window.Name = "Window"
Window.Size = UDim2.new(0, 524, 0, 368)
Window.Position = UDim2.new(0.5, -262, 0.14, 0)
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
if MM2FontSource then MinimizeBtn.FontFace = MM2FontSource.FontFace end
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
if MM2FontSource then CloseBtn.FontFace = MM2FontSource.FontFace end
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
	TokensFrame.Parent = Window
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
		ClonedTokens.Parent = Window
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
BagCounterFrame.Parent = Window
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

if OrigCoinsLabel and OrigCoinsLabel.FontFace then
	ApplyMM2Font(BagCountLabel, OrigCoinsLabel)
	ApplyMM2Font(BagCaption, OrigCoinsLabel)
elseif MM2FontSource then
	ApplyMM2Font(BagCountLabel, MM2FontSource)
	ApplyMM2Font(BagCaption, MM2FontSource)
end

-- === Панель AutoFarm ===
local FarmPanel = Instance.new("Frame")
FarmPanel.Name = "AutoFarmPanel"
FarmPanel.Position = UDim2.new(0, 12, 0, 168)
FarmPanel.Size = UDim2.new(1, -(RIGHT_PANEL_W + 24), 0, 188)
FarmPanel.BackgroundColor3 = Color3.fromRGB(108, 142, 174)
FarmPanel.BackgroundTransparency = 0.15
FarmPanel.BorderSizePixel = 0
FarmPanel.ZIndex = 4
FarmPanel.Parent = Window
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
SliderTrack.Position = UDim2.new(0, 9, 0, 113)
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
StatusLabel.Position = UDim2.new(0, 8, 0, 146)
StatusLabel.BackgroundTransparency = 1
StatusLabel.Text = "Status: Idle"
StatusLabel.AutoLocalize = false
StatusLabel.TextColor3 = Color3.fromRGB(235, 248, 255)
StatusLabel.TextScaled = true
StatusLabel.TextXAlignment = Enum.TextXAlignment.Left
StatusLabel.ZIndex = 5
StatusLabel.Parent = FarmPanel

-- === Правый блок: [Image rbxassetid://11314183959] + 100000/(монеты в профиле) + [иконка Snow Token] ===
local ShowcasePanel = Instance.new("Frame")
ShowcasePanel.Name = "GingersprayPanel"
ShowcasePanel.Size = UDim2.new(0, RIGHT_PANEL_W - 12, 1, -60)
ShowcasePanel.Position = UDim2.new(1, -(RIGHT_PANEL_W), 0, 48)
ShowcasePanel.BackgroundColor3 = Color3.fromRGB(108, 142, 174)
ShowcasePanel.BackgroundTransparency = 0.15
ShowcasePanel.BorderSizePixel = 0
ShowcasePanel.ZIndex = 4
ShowcasePanel.Parent = Window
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

-- === Компактная плашка для возврата GUI по клику ===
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

local PillStroke = Instance.new("UIStroke")
PillStroke.Color = Color3.fromRGB(48, 76, 108)
PillStroke.Thickness = 2
PillStroke.Parent = MiniPill

local function applyFontToAll(src: TextLabel)
	for _, lbl in ipairs({ TitleLabel, ToggleFarmBtn, AvoidMurdererBtn, SpeedHeader, StatusLabel, BagCaption, ShowcaseTitle, GoalText }) do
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
			if isClosed then return end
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
	if not isClosed and StatusLabel and StatusLabel.Parent then
		StatusLabel.Text = text
	end
end

-- === Иконки, профиль и уведомления ===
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
		or OrigBagIconImage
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
	local profileCoins = getProfileCoinsCount()
	GoalText.Text = ("%d/%d"):format(CONFIG.TargetCoins, profileCoins)
	MiniPill.Text = ("  %d/%d  •  Christmas2026"):format(CONFIG.TargetCoins, profileCoins)
end

UpdateCurrencyIcons()
UpdateCurrencyLabels()

local bagMax: number? = nil
local currentBagCoins = 0

local function isBagFull(): boolean
	if fullBagActionActive then return true end
	if type(bagMax) == "number" and bagMax > 0 then return currentBagCoins >= bagMax end
	return false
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

-- === Анимации полёта (разрешаем только Tool equip/use) ===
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
				if entry.track == track then
					alreadySaved = true
					break
				end
			end
			if not alreadySaved then
				table.insert(savedAnimTracks, {
					track = track,
					weight = track.WeightTarget,
					speed = track.Speed,
				})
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
			if not isToolEquipOrUseTrack(track) then
				pcall(function() track:Stop(0) end)
			end
		end)
	end
	animDisabled = true
end

local function restoreFlightAnimations(char: Model?)
	if animPlayedConn then
		animPlayedConn:Disconnect()
		animPlayedConn = nil
	end
	if not animDisabled then return end

	local c = char or player.Character
	local hum = c and c:FindFirstChildOfClass("Humanoid")
	local animator = hum and hum:FindFirstChildOfClass("Animator")
	if animator then
		for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
			if not isToolEquipOrUseTrack(track) then
				pcall(function() track:Stop(0.05) end)
			end
		end
	end

	for _, entry in ipairs(savedAnimTracks) do
		local track = entry.track
		if track then
			pcall(function()
				track:Play(0.08, entry.weight > 0 and entry.weight or 1, entry.speed > 0 and entry.speed or 1)
			end)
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

-- === Очистка и полёт ===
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

-- === Ленивый, неблокирующий CoinContainer ===
local containerRemovingConn: RBXScriptConnection? = nil

local function isValidCoinContainer(inst: Instance?): boolean
	return inst ~= nil and inst.Parent ~= nil and inst.Name == "CoinContainer" and inst:IsDescendantOf(workspace)
end

local function invalidateFarmSession(reasonText: string?)
	farmSessionId += 1
	cleanupFlightState(player.Character)
	if reasonText then
		setStatusText(reasonText)
	end
end

local function bindCoinContainer(cc: Instance)
	if isClosed then return end
	if activeCoinContainerRef == cc and cachedCoinContainer == cc then return end
	if containerRemovingConn then
		containerRemovingConn:Disconnect()
		containerRemovingConn = nil
	end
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
	if isValidCoinContainer(cachedCoinContainer) then
		return cachedCoinContainer
	end
	cachedCoinContainer = nil
	if allowSearch == false then
		return nil
	end

	local now = os.clock()
	if now - lastContainerSearchTime < CONFIG.ContainerSearchCooldown then
		return nil
	end
	lastContainerSearchTime = now

	local mapFolder = workspace:FindFirstChild("Map")
	if mapFolder then
		local cc = mapFolder:FindFirstChild("CoinContainer")
		if cc then
			bindCoinContainer(cc)
			return cc
		end
	end

	for _, child in ipairs(workspace:GetChildren()) do
		if child:IsA("Model") or child:IsA("Folder") then
			local cc = child:FindFirstChild("CoinContainer")
			if cc then
				bindCoinContainer(cc)
				return cc
			end
		end
	end

	return nil
end

-- === Автоматический живой детектор роли, смерти и раунда ===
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
	table.clear(roundRolesCache)
	table.clear(collectedCoins)
	table.clear(liveMurdererPositions)
	cachedCoinContainer = nil
	activeCoinContainerRef = nil
	if containerRemovingConn then
		containerRemovingConn:Disconnect()
		containerRemovingConn = nil
	end
	bagMax = nil
	currentBagCoins = 0
	BagCaption.Text = "В сумке"
	BagCountLabel.Text = "0"
	farmSessionId += 1
	cleanupFlightState(player.Character)
	if reasonText and autoFarmEnabled and keepAutoFarm then
		setStatusText(reasonText)
	end
end

local function pruneExpiredRoles(now: number)
	for plrName, entry in pairs(roundRolesCache) do
		if (now - entry.updatedAt) > CONFIG.RoleCacheTTL then
			roundRolesCache[plrName] = nil
		end
	end
end

local function setCachedPlayerRole(plrName: string, role: string?, dead: boolean?)
	if type(plrName) ~= "string" or plrName == "" then return end
	local now = os.clock()
	local prev = roundRolesCache[plrName]
	local nextRole = (type(role) == "string" and role ~= "") and role or (prev and prev.Role or "")
	local nextDead: boolean
	if dead ~= nil then
		nextDead = (dead == true)
	else
		nextDead = (prev ~= nil and prev.Dead == true)
	end

	if nextRole == "" and not nextDead then
		roundRolesCache[plrName] = nil
		return
	end

	roundRolesCache[plrName] = {
		Role = nextRole,
		Dead = nextDead,
		updatedAt = now,
	}
end

local function resolvePlayerNameFromKey(key: any, val: any): string?
	if typeof(key) == "Instance" and key:IsA("Player") then
		return key.Name
	end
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
			if plrName then
				setCachedPlayerRole(plrName, val, false)
				applied = true
			end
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

local function getMyRoleAndDead(): (string, boolean)
	local now = os.clock()
	pruneExpiredRoles(now)

	local attrRole = player:GetAttribute("Role")
	local attrDead = player:GetAttribute("Dead")
	local char = player.Character
	local charDeadAttr = char and char:GetAttribute("Dead") == true
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local charDead = (not char) or (not char.Parent) or charDeadAttr or (not hum) or (hum.Health <= 0) or (hum:GetState() == Enum.HumanoidStateType.Dead)

	local entry = roundRolesCache[player.Name]
	local role = ""
	if type(attrRole) == "string" and attrRole ~= "" then
		role = attrRole
	elseif entry and entry.Role ~= "" then
		role = entry.Role
	else
		role = detectRoleFromGui()
	end

	if role == "" and not charDead then
		local cc = getCoinContainer(false)
		if cc then
			role = "Active"
		end
	end

	local dead = charDead or (attrDead == true) or (entry and entry.Dead == true) or false
	return role, dead
end

local function evaluateLiveRoundSnapshot(): (boolean, string, string)
	local myRole, isDead = getMyRoleAndDead()
	local containerAlive = getCoinContainer(true) ~= nil

	local hasAliveRole = false
	if next(roundRolesCache) ~= nil then
		for _, entry in pairs(roundRolesCache) do
			if type(entry) == "table" and type(entry.Role) == "string" and entry.Role ~= "" and not entry.Dead then
				hasAliveRole = true
				break
			end
		end
	end

	local roundGoing = containerAlive or roundActive or (hasAliveRole and not hasReceivedRoleData) or (hasReceivedRoleData and roundActive and hasAliveRole)
	if CONFIG.StrictRoundCheck then
		if hasReceivedRoleData and not roundActive and not containerAlive then
			roundGoing = false
		elseif next(roundRolesCache) ~= nil and not hasAliveRole and not containerAlive then
			roundGoing = false
		end
	end

	local canFarm = (not isDead) and (myRole ~= "") and (not CONFIG.StrictRoundCheck or roundGoing)
	local reason: string
	if isDead then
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
			if not canFarm or forceInvalidate then
				invalidateFarmSession(reason)
			else
				setStatusText(reason)
			end
		elseif not isClosed then
			setStatusText(reason)
		end
	end
end

local function clearPlayerDynamicWatch(plr: Player)
	local list = playerDynamicConns[plr]
	if list then
		for _, c in ipairs(list) do
			c:Disconnect()
		end
		playerDynamicConns[plr] = nil
	end
end

local function hookHumanoidWatch(plr: Player, hum: Humanoid, list: { RBXScriptConnection })
	table.insert(list, hum.Died:Connect(function()
		setCachedPlayerRole(plr.Name, nil, true)
		if plr == player then
			invalidateFarmSession("Status: You are DEAD — waiting")
		end
		syncLiveStateNow(plr == player)
	end))
	table.insert(list, hum.HealthChanged:Connect(function(hp)
		if hp <= 0 then
			setCachedPlayerRole(plr.Name, nil, true)
			if plr == player then
				invalidateFarmSession("Status: You are DEAD — waiting")
			end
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
		if plr == player then
			setCachedPlayerRole(plr.Name, plr:GetAttribute("Role"), false)
		end
		table.insert(list, char:GetAttributeChangedSignal("Dead"):Connect(bump))
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hum then
			hookHumanoidWatch(plr, hum, list)
		end
		table.insert(list, char.ChildAdded:Connect(function(child)
			if child:IsA("Humanoid") then
				hookHumanoidWatch(plr, child, list)
			elseif child:IsA("Tool") and child.Name == "Knife" then
				refreshMurdererPositions()
			end
		end))
		table.insert(list, char.ChildRemoved:Connect(function(child)
			if child:IsA("Tool") and child.Name == "Knife" then
				refreshMurdererPositions()
			end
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
		if hum then
			hookHumanoidWatch(plr, hum, list)
		end
	end

	playerDynamicConns[plr] = list
end

local function initRoundWatchers()
	for _, plr in ipairs(Players:GetPlayers()) do
		hookPlayerDynamicWatch(plr)
	end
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
					trackRoundConn(rem.OnClientEvent:Connect(function()
						resetRoundState("Status: Round ended — waiting", true)
					end))
				elseif table.find(startNames, n) then
					trackRoundConn(rem.OnClientEvent:Connect(function(a, b)
						hasReceivedRoleData = true
						roundActive = true
						if type(a) == "string" then
							setCachedPlayerRole(player.Name, a, false)
						elseif type(b) == "string" then
							setCachedPlayerRole(player.Name, b, false)
						end
						syncLiveStateNow(false)
					end))
				elseif table.find(dataNames, n) then
					trackRoundConn(rem.OnClientEvent:Connect(function(payload)
						if ingestPlayerDataPayload(payload) then
							hasReceivedRoleData = true
							syncLiveStateNow(false)
						end
					end))
				end
			end
		end
	end

	scanRemoteContainer(GameplayRemotes)
	scanRemoteContainer(Remotes)
end

initRoundWatchers()

-- === Поиск мардера по кэшу ===
local function getClosestMurderer(pos: Vector3): (Vector3?, number)
	local closestPos: Vector3? = nil
	local closestDist = math.huge
	for _, mPos in ipairs(liveMurdererPositions) do
		local d = (mPos - pos).Magnitude
		if d < closestDist then
			closestDist = d
			closestPos = mPos
		end
	end
	return closestPos, closestDist
end

local function isPositionNearMurderer(pos: Vector3, radius: number): boolean
	if not avoidMurdererEnabled then return false end
	local _, dist = getClosestMurderer(pos)
	return dist < radius
end

-- === Лёгкий NoClip ===
local function registerNoClipPart(part: Instance)
	if part:IsA("BasePart") then
		if noclipSnapshot[part] == nil then
			noclipSnapshot[part] = part.CanCollide
			table.insert(noclipParts, part)
		end
		part.CanCollide = false
	end
end

local function applyAutoFarmNoClip(char: Model)
	if not noclipActive then
		table.clear(noclipParts)
		table.clear(noclipSnapshot)
		for _, part in ipairs(char:GetDescendants()) do
			registerNoClipPart(part)
		end
		if charDescAddedConn then charDescAddedConn:Disconnect() end
		charDescAddedConn = char.DescendantAdded:Connect(function(desc)
			if noclipActive then registerNoClipPart(desc) end
		end)
		noclipActive = true
	end

	if not noclipConn then
		noclipConn = RunService.Stepped:Connect(function()
			if not noclipActive then return end
			for i = #noclipParts, 1, -1 do
				local part = noclipParts[i]
				if part and part.Parent then
					part.CanCollide = false
				else
					table.remove(noclipParts, i)
				end
			end
		end)
	end
end

-- === Стабилизация полёта ===
local function ensureFlightStabilizers(hrp: BasePart, hum: Humanoid)
	if alignAttachment and alignAttachment.Parent ~= hrp then
		clearFlightStabilizers(hrp.Parent :: Model?)
	end

	if savedPlatformStand == nil then savedPlatformStand = hum.PlatformStand end
	hum.PlatformStand = true

	if not alignAttachment then
		local att = Instance.new("Attachment")
		att.Name = "MM2AutoFarmAtt"
		att.Parent = hrp
		alignAttachment = att
	end

	if not alignOrientation then
		local ao = Instance.new("AlignOrientation")
		ao.Name = "MM2AutoFarmAlign"
		ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
		ao.Attachment0 = alignAttachment
		ao.RigidityEnabled = true
		ao.MaxTorque = math.huge
		ao.Responsiveness = 200
		ao.CFrame = hrp.CFrame
		ao.Parent = hrp
		alignOrientation = ao
	end

	if not alignVelocity then
		local lv = Instance.new("LinearVelocity")
		lv.Name = "MM2AutoFarmVel"
		lv.Attachment0 = alignAttachment
		lv.RelativeTo = Enum.ActuatorRelativeTo.World
		lv.MaxForce = math.huge
		lv.VectorVelocity = Vector3.zero
		lv.Parent = hrp
		alignVelocity = lv
	end
end

local function updateFlightStep(hrp: BasePart, hum: Humanoid, lookPos: Vector3, velocity: Vector3)
	ensureFlightStabilizers(hrp, hum)
	if alignVelocity then alignVelocity.VectorVelocity = velocity end
	if alignOrientation then
		local flatTarget = Vector3.new(lookPos.X, hrp.Position.Y, lookPos.Z)
		if (flatTarget - hrp.Position).Magnitude > 0.05 then
			alignOrientation.CFrame = CFrame.lookAt(hrp.Position, flatTarget)
		end
	end
	hrp.AssemblyAngularVelocity = Vector3.zero
end

local function beginFlight(char: Model, hum: Humanoid, hrp: BasePart)
	applyAutoFarmNoClip(char)
	setManualControlsLocked(true)
	ensureFlightStabilizers(hrp, hum)
	disableFlightAnimations(char, hum)
end

-- === Монеты ===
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

	local bestCoin: Instance? = nil
	local bestPos: Vector3? = nil
	local bestScore = math.huge
	local bestDist = math.huge

	for _, child in ipairs(container:GetChildren()) do
		if (child.Name == "Coin_Server" or child.Name == "CoinVisual") and isCoinAvailable(child) then
			local visual, pos = resolveCoinTarget(child)
			if visual and pos then
				local dist = (pos - origin).Magnitude
				if not radiusLimit or dist <= radiusLimit then
					local dangerPenalty = isPositionNearMurderer(pos, CONFIG.MurdererEscapeRadius) and 10000 or 0
					local score = dist + dangerPenalty
					if score < bestScore then
						bestScore = score
						bestDist = dist
						bestCoin = child
						bestPos = pos
					end
				end
			end
		end
	end
	return bestCoin, bestPos, bestDist
end

-- === Побег только когда мардер < 9 studs ===
local function escapeFromMurderer(sessionId: number, epochAtStart: number, char: Model, hrp: BasePart, hum: Humanoid)
	beginFlight(char, hum, hrp)

	setStatusText("Status: ESCAPING MURDERER (<9)!")
	local escapeTimer = 0
	local lastScan = os.clock()

	while autoFarmEnabled and not isClosed and sessionId == farmSessionId and epochAtStart == roundEpoch and avoidMurdererEnabled do
		local now = os.clock()
		if now - lastScan >= 0.1 then
			lastScan = now
			refreshMurdererPositions()
		end
		local mPos, mDist = getClosestMurderer(hrp.Position)
		if not mPos or mDist >= CONFIG.MurdererSafeRadius or escapeTimer > 1.4 then break end
		if not isAliveCharacter(char) or isBagFull() then break end

		local awayVec = hrp.Position - mPos
		local awayDir = awayVec.Magnitude > 0.05 and awayVec.Unit or Vector3.new(1, 0, 0)
		local escapeDir = (awayDir + Vector3.new(0, 0.2, 0)).Unit
		updateFlightStep(hrp, hum, hrp.Position + escapeDir * 10, escapeDir * CONFIG.EscapeSpeed)
		escapeTimer += RunService.Heartbeat:Wait()
	end

	if alignVelocity and alignVelocity.Parent then alignVelocity.VectorVelocity = Vector3.zero end
end

-- === Полёт к монете ===
local function flyToCoin(sessionId: number, epochAtStart: number, coinEntry: Instance): boolean
	local char = player.Character
	if not isAliveCharacter(char) then return false end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local hrp = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hum or not hrp then return false end

	local visual, targetPos = resolveCoinTarget(coinEntry)
	if not visual or not targetPos or not isCoinAvailable(coinEntry) then return false end

	beginFlight(char, hum, hrp)

	local elapsed = 0
	local touchTicks = 0
	while autoFarmEnabled and not isClosed and sessionId == farmSessionId and epochAtStart == roundEpoch do
		if fullBagActionActive or isBagFull() then
			cleanupFlightState(char)
			return false
		end
		local roundOk = canFarmThisRound()
		if not roundOk or not isAliveCharacter(player.Character) then
			cleanupFlightState(char)
			return false
		end
		if avoidMurdererEnabled then
			local _, mDist = getClosestMurderer(hrp.Position)
			if mDist < CONFIG.MurdererEscapeRadius then
				escapeFromMurderer(sessionId, epochAtStart, char, hrp, hum)
				return false
			end
		end
		if not isCoinAvailable(coinEntry) then
			if alignVelocity and alignVelocity.Parent then alignVelocity.VectorVelocity = Vector3.zero end
			return true
		end

		local _, updatedPos = resolveCoinTarget(coinEntry)
		targetPos = updatedPos or targetPos

		local toTarget = targetPos - hrp.Position
		local dist = toTarget.Magnitude

		if dist <= CONFIG.ArrivalRadius then
			updateFlightStep(hrp, hum, targetPos, toTarget * 6)
			touchTicks += 1
			if touchTicks >= 2 or not isCoinAvailable(coinEntry) then
				if alignVelocity and alignVelocity.Parent then alignVelocity.VectorVelocity = Vector3.zero end
				return true
			end
		else
			local speed = math.clamp(farmSpeed, CONFIG.FarmSpeedMin, CONFIG.FarmSpeedMax)
			updateFlightStep(hrp, hum, targetPos, toTarget.Unit * speed)
		end

		local stepDt = RunService.Heartbeat:Wait()
		elapsed += stepDt
		if elapsed > CONFIG.CoinTimeout then
			local exp = os.clock() + CONFIG.CoinBlacklistTTL
			collectedCoins[coinEntry] = exp
			if visual then collectedCoins[visual] = exp end
			if alignVelocity and alignVelocity.Parent then alignVelocity.VectorVelocity = Vector3.zero end
			return false
		end
	end

	cleanupFlightState(char)
	return false
end

-- === Управление AutoFarm ===
local function stopAutoFarm(statusMsg: string?)
	autoFarmEnabled = false
	farmRunId += 1
	farmSessionId += 1
	cleanupFlightState(player.Character)
	ToggleFarmBtn.Text = "Auto Farm: OFF"
	ToggleFarmBtn.BackgroundColor3 = Color3.fromRGB(64, 112, 152)
	setStatusText(statusMsg or "Status: Stopped")
end

local function startAutoFarm()
	if autoFarmEnabled or isClosed then return end
	autoFarmEnabled = true
	farmRunId += 1
	farmSessionId += 1
	local myRun = farmRunId

	ToggleFarmBtn.Text = "Auto Farm: ON"
	ToggleFarmBtn.BackgroundColor3 = Color3.fromRGB(58, 158, 108)
	syncLiveStateNow(false)

	task.spawn(function()
		local clusterAnchor: Vector3? = nil
		local lastEpochSeen = roundEpoch

		while autoFarmEnabled and myRun == farmRunId and not isClosed do
			if roundEpoch ~= lastEpochSeen then
				clusterAnchor = nil
				lastEpochSeen = roundEpoch
			end

			if fullBagActionActive then
				cleanupFlightState(player.Character)
				task.wait(0.1)
				continue
			end

			local roundOk, roundReason = canFarmThisRound()
			if not roundOk then
				cleanupFlightState(player.Character)
				setStatusText(roundReason)
				task.wait(0.1)
				continue
			end

			local container = getCoinContainer(true)
			if not container then
				cleanupFlightState(player.Character)
				setStatusText("Status: Waiting CoinContainer...")
				task.wait(0.2)
				continue
			end

			if isBagFull() then
				cleanupFlightState(player.Character)
				stopAutoFarm("Status: Bag FULL — AutoFarm OFF")
				break
			end

			local char = player.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if not hrp or not hum then
				cleanupFlightState(char)
				task.wait(0.1)
				continue
			end

			if avoidMurdererEnabled then
				local _, mDist = getClosestMurderer(hrp.Position)
				if mDist < CONFIG.MurdererEscapeRadius then
					escapeFromMurderer(farmSessionId, roundEpoch, char, hrp, hum); task.wait()
					continue
				end
			end

			local targetCoin: Instance? = nil
			local targetPos: Vector3? = nil

			if clusterAnchor then
				targetCoin, targetPos = findNearestCoin(clusterAnchor, CONFIG.ClusterRadius)
			end
			if not targetCoin then
				clusterAnchor = nil
				targetCoin, targetPos = findNearestCoin(hrp.Position, nil)
			end

			if not targetCoin or not targetPos then
				cleanupFlightState(char)
				setStatusText("Status: Waiting safe CoinVisual...")
				task.wait(0.15)
				continue
			end

			setStatusText(roundReason)
			local reached = flyToCoin(farmSessionId, roundEpoch, targetCoin)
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

ToggleFarmBtn.Activated:Connect(function()
	if autoFarmEnabled then stopAutoFarm("Status: Stopped") else startAutoFarm() end
end)

AvoidMurdererBtn.Activated:Connect(function()
	avoidMurdererEnabled = not avoidMurdererEnabled
	if avoidMurdererEnabled then
		AvoidMurdererBtn.Text = "Avoid Murderer: ON"
		AvoidMurdererBtn.BackgroundColor3 = Color3.fromRGB(58, 158, 108)
	else
		AvoidMurdererBtn.Text = "Avoid Murderer: OFF"
		AvoidMurdererBtn.BackgroundColor3 = Color3.fromRGB(118, 86, 86)
	end
end)

-- === Сворачивание в плашку и возврат по клику ===
local dragging = false
local dragTarget: GuiObject? = nil
local dragStart = Vector3.zero
local startPos = UDim2.new()
local pillDragged = false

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

-- === Ползунок Farm Speed ===
local slidingSpeed = false

local function updateSpeedFromInput(inputPosX: number)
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

-- === Прореженный скан мардера, кэша и авто-состояния ===
local lastPruneTime = 0
local lastMurdererScan = 0
local lastLiveStateCheck = 0
local LiveSyncConn = RunService.Heartbeat:Connect(function()
	if isClosed then return end
	local now = os.clock()
	if now - lastMurdererScan >= CONFIG.MurdererScanInterval then
		lastMurdererScan = now
		refreshMurdererPositions()
	end
	if now - lastLiveStateCheck >= CONFIG.LiveStateCheckInterval then
		lastLiveStateCheck = now
		syncLiveStateNow(false)
	end
	if now - lastPruneTime >= 0.5 then
		lastPruneTime = now
		pruneExpiredRoles(now)
		for inst, exp in pairs(collectedCoins) do
			if typeof(inst) ~= "Instance" or not inst.Parent or now >= exp then
				collectedCoins[inst] = nil
			end
		end
	end
	if cachedCoinContainer and not isValidCoinContainer(cachedCoinContainer) then
		cachedCoinContainer = nil
		activeCoinContainerRef = nil
		roundActive = false
		invalidateFarmSession("Status: CoinContainer removed — waiting")
	end
end)

local WorkspaceAddedConn = workspace.DescendantAdded:Connect(function(desc)
	if not isClosed and desc.Name == "CoinContainer" then
		bindCoinContainer(desc)
		syncLiveStateNow(false)
	end
end)

-- === Ремоуты и респавн ===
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
	and CoinCollectedRemote.OnClientEvent:Connect(function(bagId, currentCoins, maxCoins, _)
		local prevCoins = currentBagCoins
		local newCoins = tonumber(currentCoins) or prevCoins
		local delta = newCoins - prevCoins
		SetBagCount(newCoins, maxCoins)
		if delta > 0 then showCoinToast(delta) end
		if bagId and type(currentCoins) == "number" and type(maxCoins) == "number" and maxCoins > 0 and currentCoins >= maxCoins then
			BagCaption.Text = "FULL!"
			if autoFarmEnabled then stopAutoFarm("Status: Bag FULL — AutoFarm OFF") end
		end
	end) or nil

local CoinsStartedConn = CoinsStartedRemote and CoinsStartedRemote:IsA("RemoteEvent")
	and CoinsStartedRemote.OnClientEvent:Connect(function(bagsData)
		resetRoundState(nil, true)
		hasReceivedRoleData = true
		roundActive = true
		if type(bagsData) == "table" then
			for _, info in pairs(bagsData) do
				if type(info) == "table" and type(info.Max) == "number" and info.Max > 0 then
					bagMax = info.Max
					break
				end
			end
		end
		SetBagCount(0, bagMax)
		syncLiveStateNow(false)
	end) or nil

local RespawnConn = player.CharacterAdded:Connect(function(newChar)
	cleanupFlightState(newChar)
	if autoFarmEnabled then
		invalidateFarmSession("Status: Respawned — checking round")
	end
	syncLiveStateNow(false)
end)

-- === Перетаскивание GUI и плашки (Android/Delta touch) ===
local function isInteractiveDragBlock(inst: Instance?): boolean
	if not inst then return false end
	if inst == SliderTrack or inst:IsDescendantOf(SliderTrack) then return true end
	if inst == CloseBtn or inst == MinimizeBtn or inst == ToggleFarmBtn or inst == AvoidMurdererBtn then return true end
	return false
end

local function attachDrag(guiObj: GuiObject, target: GuiObject)
	guiObj.InputBegan:Connect(function(input)
		if dragging or isClosed then return end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			if target == Window and isInteractiveDragBlock(guiObj) then return end
			dragging = true
			dragTarget = target
			dragStart = input.Position
			startPos = target.Position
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
	if isClosed then return end
	if slidingSpeed and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		updateSpeedFromInput(input.Position.X)
		return
	end
	if dragging and dragTarget and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType.Touch) then
		local delta = input.Position - dragStart
		if dragTarget == MiniPill and delta.Magnitude > 8 then
			pillDragged = true
		end
		dragTarget.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
	end
end)

local EndedConn = UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging = false
		dragTarget = nil
		slidingSpeed = false
	end
end)

local function shutdown()
	if isClosed then return end
	isClosed = true
	autoFarmEnabled = false
	dragging = false
	dragTarget = nil
	slidingSpeed = false
	farmRunId += 1
	farmSessionId += 1
	cleanupFlightState(player.Character)
	if containerRemovingConn then containerRemovingConn:Disconnect(); containerRemovingConn = nil end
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
	if MiniPill and MiniPill.Parent then MiniPill:Destroy() end
end

CloseBtn.Activated:Connect(function()
	shutdown()
	ScreenGui:Destroy()
end)

ScreenGui.Destroying:Connect(shutdown)

syncLiveStateNow(false)
