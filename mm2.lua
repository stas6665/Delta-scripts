-- MM2 Snowflakes Mini GUI (Mobile / Delta)
-- Auto Farm CoinVisual + Speed Slider (1..30, default 16) + FullBag Stop + Gun Handle Anti-Stuck
-- + Strict Auto Grab Gun + Shoot Murderer (ON FULL BAG) + Toggleable Murderer Knife KillAll (Full Bag Only)
-- + Round/Alive/Role Gate + Disable Flight Animations + Flat Face CoinVisual + Feet Touch CoinVisual
-- + Strict CoinVisual Presence Check + Anti-Spin Character Lock + Role ESP + Smart Cluster Farm

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then
	Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
	LocalPlayer = Players.LocalPlayer
end
local player = LocalPlayer

local CLUSTER_RADIUS = 50
local BASE_FLIGHT_SPEED = 34
local DEFAULT_FARM_SPEED = 16
local MIN_FARM_SPEED = 1
local MAX_FARM_SPEED = 30
local STEP_TIMEOUT = 2.1
local FAILED_COIN_TTL = 3.0
local COIN_CACHE_TTL = 0.12

-- ===================== AUTO GRAB GUN + SHOOT MURDERER (ON FULL BAG) =====================
local GrabShootConfig = {
	AutoGrabGun = false,
	AutoShootOnFullBag = false,
	GrabScanInterval = 0.25,
	GrabCooldown = 0.45,
	GrabMaxAttempts = 3,
	GrabReturnDelay = 0.012,
	ShootOnFullBagCooldown = 0.75,
	BulletSpeed = 1200,
	MaxShotDistance = 350,
}

local AutoKnifeKillOnFullBag = false -- строго при полном мешке и включённой кнопке

local ESPConfig = {
	Murderer = false,
	Sheriff = false,
	Hero = false,
	Innocent = false,
}

local state = {
	enabled = false,
	pausedFullBag = false,
	collapsed = false,
	accentIndex = 1,
	transparency = 0.08,
	farmSpeed = DEFAULT_FARM_SPEED,
	savedCollide = {},
	savedAnimDisabled = nil,
	savedAutoRotate = nil,
	savedPlatformStand = nil,
	savedHumState = nil,
	flightAnimLocked = false,
	spinLockConn = nil,
	stabilizerGyro = nil,
	noclipConn = nil,
	loopThread = nil,
	targetChangedConn = nil,
	targetDestroyingConn = nil,
	lastFlightDir = Vector3.zero,
}

local roundState = {
	RoundActive = false,
	RolesCache = {},
	HeroPlayers = {},
	TrackedDrops = {},
	ActiveESP = {},
	LastKnifeEquipTick = 0,
	LastKnifeAttackTick = 0,
	KnifeAnchorCFrame = nil,
}

local running = true
local grabbingDrop = false
local lastGrabT = 0
local lastFullBagShotT = 0
local shootingBusy = false
local dropAttempts = setmetatable({}, { __mode = "k" })
local failedCoins = setmetatable({}, { __mode = "k" })
local coinCache = { items = {}, updatedAt = 0 }
local playerRoundData = {}
local playerConnections = {}

local ACCENTS = {
	Color3.fromRGB(0, 210, 255),
	Color3.fromRGB(130, 95, 255),
	Color3.fromRGB(45, 225, 155),
	Color3.fromRGB(255, 110, 145),
}

local ROLE_COLORS = {
	Murderer = Color3.fromRGB(220, 45, 55),
	Sheriff = Color3.fromRGB(45, 115, 230),
	Hero = Color3.fromRGB(235, 195, 45),
	Innocent = Color3.fromRGB(50, 190, 105),
}

local function getEffectiveFlightSpeed()
	return BASE_FLIGHT_SPEED * (state.farmSpeed / DEFAULT_FARM_SPEED)
end

-- ========================
-- UI CREATION
-- ========================
local function protectGui(gui)
	local parent = CoreGui
	pcall(function()
		if gethui then
			parent = gethui()
		end
	end)
	gui.Parent = parent
end

local oldGui = (gethui and gethui() or CoreGui):FindFirstChild("SnowflakesMiniGUI")
if oldGui then oldGui:Destroy() end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "SnowflakesMiniGUI"
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
protectGui(screenGui)

local EXPANDED_SIZE = UDim2.fromOffset(264, 356)
local COLLAPSED_SIZE = UDim2.fromOffset(264, 32)

local mainFrame = Instance.new("Frame")
mainFrame.Name = "Main"
mainFrame.Size = EXPANDED_SIZE
mainFrame.Position = UDim2.new(0.5, -132, 0.16, 0)
mainFrame.BackgroundColor3 = Color3.fromRGB(14, 15, 19)
mainFrame.BackgroundTransparency = state.transparency
mainFrame.BorderSizePixel = 0
mainFrame.Active = true
mainFrame.Draggable = true
mainFrame.Parent = screenGui

Instance.new("UICorner", mainFrame).CornerRadius = UDim.new(0, 10)

local mainStroke = Instance.new("UIStroke")
mainStroke.Color = ACCENTS[state.accentIndex]
mainStroke.Thickness = 1.5
mainStroke.Parent = mainFrame

local header = Instance.new("Frame")
header.Size = UDim2.new(1, 0, 0, 32)
header.BackgroundColor3 = Color3.fromRGB(22, 24, 30)
header.BackgroundTransparency = 0.05
header.BorderSizePixel = 0
header.Parent = mainFrame
Instance.new("UICorner", header).CornerRadius = UDim.new(0, 10)

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -72, 1, 0)
title.Position = UDim2.fromOffset(10, 0)
title.BackgroundTransparency = 1
title.Text = "MM2 // Snowflakes + ESP"
title.TextColor3 = Color3.fromRGB(240, 244, 250)
title.TextXAlignment = Enum.TextXAlignment.Left
title.Font = Enum.Font.GothamBold
title.TextSize = 12
title.Parent = header

local collapseBtn = Instance.new("TextButton")
collapseBtn.Size = UDim2.fromOffset(24, 22)
collapseBtn.Position = UDim2.new(1, -56, 0.5, -11)
collapseBtn.BackgroundColor3 = Color3.fromRGB(34, 37, 46)
collapseBtn.Text = "-"
collapseBtn.TextColor3 = Color3.fromRGB(230, 230, 235)
collapseBtn.Font = Enum.Font.GothamBold
collapseBtn.TextSize = 14
collapseBtn.Parent = header
Instance.new("UICorner", collapseBtn).CornerRadius = UDim.new(0, 6)

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.fromOffset(24, 22)
closeBtn.Position = UDim2.new(1, -28, 0.5, -11)
closeBtn.BackgroundColor3 = Color3.fromRGB(165, 42, 58)
closeBtn.Text = "X"
closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 11
closeBtn.Parent = header
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 6)

local tabBar = Instance.new("Frame")
tabBar.Size = UDim2.new(1, -16, 0, 24)
tabBar.Position = UDim2.fromOffset(8, 38)
tabBar.BackgroundTransparency = 1
tabBar.Parent = mainFrame

local function makeTabBtn(text, xScale, xOffset, wScale, wOffset)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(wScale, wOffset, 1, 0)
	b.Position = UDim2.new(xScale, xOffset, 0, 0)
	b.BackgroundColor3 = Color3.fromRGB(28, 31, 39)
	b.Text = text
	b.TextColor3 = Color3.fromRGB(205, 210, 220)
	b.Font = Enum.Font.GothamBold
	b.TextSize = 11
	b.Parent = tabBar
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
	return b
end

local farmTabBtn = makeTabBtn("Farm", 0, 0, 0.36, -3)
local espTabBtn = makeTabBtn("ESP", 0.36, 3, 0.28, -6)
local styleTabBtn = makeTabBtn("Style", 0.64, 3, 0.36, -3)

local farmPage = Instance.new("Frame")
farmPage.Size = UDim2.new(1, -16, 1, -72)
farmPage.Position = UDim2.fromOffset(8, 68)
farmPage.BackgroundTransparency = 1
farmPage.Parent = mainFrame

local toggleBtn = Instance.new("TextButton")
toggleBtn.Size = UDim2.new(1, 0, 0, 32)
toggleBtn.BackgroundColor3 = Color3.fromRGB(28, 31, 39)
toggleBtn.Text = "Auto Farm Snowflakes: OFF"
toggleBtn.TextColor3 = Color3.fromRGB(235, 240, 248)
toggleBtn.Font = Enum.Font.GothamBold
toggleBtn.TextSize = 11
toggleBtn.Parent = farmPage
Instance.new("UICorner", toggleBtn).CornerRadius = UDim.new(0, 8)

local toggleStroke = Instance.new("UIStroke")
toggleStroke.Color = Color3.fromRGB(60, 66, 80)
toggleStroke.Thickness = 1
toggleStroke.Parent = toggleBtn

local speedBox = Instance.new("Frame")
speedBox.Size = UDim2.new(1, 0, 0, 42)
speedBox.Position = UDim2.fromOffset(0, 38)
speedBox.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
speedBox.BorderSizePixel = 0
speedBox.Parent = farmPage
Instance.new("UICorner", speedBox).CornerRadius = UDim.new(0, 8)

local speedLabel = Instance.new("TextLabel")
speedLabel.Size = UDim2.new(1, -12, 0, 18)
speedLabel.Position = UDim2.fromOffset(6, 2)
speedLabel.BackgroundTransparency = 1
speedLabel.Text = "Farm Speed: 16 (1.00x)"
speedLabel.TextColor3 = Color3.fromRGB(225, 232, 242)
speedLabel.TextXAlignment = Enum.TextXAlignment.Left
speedLabel.Font = Enum.Font.GothamBold
speedLabel.TextSize = 10
speedLabel.Parent = speedBox

local sliderTrack = Instance.new("TextButton")
sliderTrack.Size = UDim2.new(1, -14, 0, 12)
sliderTrack.Position = UDim2.fromOffset(7, 23)
sliderTrack.BackgroundColor3 = Color3.fromRGB(36, 40, 50)
sliderTrack.Text = ""
sliderTrack.AutoButtonColor = false
sliderTrack.Parent = speedBox
Instance.new("UICorner", sliderTrack).CornerRadius = UDim.new(1, 0)

local sliderFill = Instance.new("Frame")
sliderFill.Size = UDim2.new((DEFAULT_FARM_SPEED - MIN_FARM_SPEED) / (MAX_FARM_SPEED - MIN_FARM_SPEED), 0, 1, 0)
sliderFill.BackgroundColor3 = ACCENTS[state.accentIndex]
sliderFill.BorderSizePixel = 0
sliderFill.Parent = sliderTrack
Instance.new("UICorner", sliderFill).CornerRadius = UDim.new(1, 0)

local sliderKnob = Instance.new("Frame")
sliderKnob.Size = UDim2.fromOffset(16, 16)
sliderKnob.AnchorPoint = Vector2.new(0.5, 0.5)
sliderKnob.Position = UDim2.new(sliderFill.Size.X.Scale, 0, 0.5, 0)
sliderKnob.BackgroundColor3 = Color3.fromRGB(248, 250, 255)
sliderKnob.BorderSizePixel = 0
sliderKnob.Parent = sliderTrack
Instance.new("UICorner", sliderKnob).CornerRadius = UDim.new(1, 0)

local grabGunBtn = Instance.new("TextButton")
grabGunBtn.Size = UDim2.new(1, 0, 0, 30)
grabGunBtn.Position = UDim2.fromOffset(0, 86)
grabGunBtn.BackgroundColor3 = Color3.fromRGB(28, 31, 39)
grabGunBtn.Text = "Auto Grab Gun: OFF"
grabGunBtn.TextColor3 = Color3.fromRGB(235, 240, 248)
grabGunBtn.Font = Enum.Font.GothamBold
grabGunBtn.TextSize = 11
grabGunBtn.Parent = farmPage
Instance.new("UICorner", grabGunBtn).CornerRadius = UDim.new(0, 8)

local shootFullBagBtn = Instance.new("TextButton")
shootFullBagBtn.Size = UDim2.new(1, 0, 0, 30)
shootFullBagBtn.Position = UDim2.fromOffset(0, 122)
shootFullBagBtn.BackgroundColor3 = Color3.fromRGB(28, 31, 39)
shootFullBagBtn.Text = "Shoot Murderer (Full Bag): OFF"
shootFullBagBtn.TextColor3 = Color3.fromRGB(235, 240, 248)
shootFullBagBtn.Font = Enum.Font.GothamBold
shootFullBagBtn.TextSize = 11
shootFullBagBtn.Parent = farmPage
Instance.new("UICorner", shootFullBagBtn).CornerRadius = UDim.new(0, 8)

local killFullBagBtn = Instance.new("TextButton")
killFullBagBtn.Size = UDim2.new(1, 0, 0, 30)
killFullBagBtn.Position = UDim2.fromOffset(0, 158)
killFullBagBtn.BackgroundColor3 = Color3.fromRGB(28, 31, 39)
killFullBagBtn.Text = "Kill All (Full Bag): OFF"
killFullBagBtn.TextColor3 = Color3.fromRGB(235, 240, 248)
killFullBagBtn.Font = Enum.Font.GothamBold
killFullBagBtn.TextSize = 11
killFullBagBtn.Parent = farmPage
Instance.new("UICorner", killFullBagBtn).CornerRadius = UDim.new(0, 8)

local statusLabel = Instance.new("TextLabel")
statusLabel.Size = UDim2.new(1, 0, 0, 74)
statusLabel.Position = UDim2.fromOffset(0, 194)
statusLabel.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
statusLabel.Text = "Статус: ожидание"
statusLabel.TextColor3 = Color3.fromRGB(175, 185, 200)
statusLabel.TextWrapped = true
statusLabel.Font = Enum.Font.Gotham
statusLabel.TextSize = 11
statusLabel.Parent = farmPage
Instance.new("UICorner", statusLabel).CornerRadius = UDim.new(0, 8)

-- ESP PAGE
local espPage = Instance.new("Frame")
espPage.Size = UDim2.new(1, -16, 1, -72)
espPage.Position = UDim2.fromOffset(8, 68)
espPage.BackgroundTransparency = 1
espPage.Visible = false
espPage.Parent = mainFrame

local espButtons = {}
local function makeEspToggle(labelText, key, yPos, badgeColor)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, 0, 0, 34)
	btn.Position = UDim2.fromOffset(0, yPos)
	btn.BackgroundColor3 = Color3.fromRGB(28, 31, 39)
	btn.Text = labelText .. ": OFF"
	btn.TextColor3 = Color3.fromRGB(235, 240, 248)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 11
	btn.Parent = espPage
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)

	local stroke = Instance.new("UIStroke")
	stroke.Color = badgeColor
	stroke.Thickness = 1.2
	stroke.Transparency = 0.45
	stroke.Parent = btn

	espButtons[key] = { btn = btn, stroke = stroke, label = labelText, color = badgeColor }
	return btn
end

local espMurdererBtn = makeEspToggle("ESP Murderer", "Murderer", 0, ROLE_COLORS.Murderer)
local espSheriffBtn = makeEspToggle("ESP Sheriff", "Sheriff", 42, ROLE_COLORS.Sheriff)
local espHeroBtn = makeEspToggle("ESP Hero", "Hero", 84, ROLE_COLORS.Hero)
local espInnocentBtn = makeEspToggle("ESP Innocent", "Innocent", 126, ROLE_COLORS.Innocent)

-- STYLE PAGE
local stylePage = Instance.new("Frame")
stylePage.Size = UDim2.new(1, -16, 1, -72)
stylePage.Position = UDim2.fromOffset(8, 68)
stylePage.BackgroundTransparency = 1
stylePage.Visible = false
stylePage.Parent = mainFrame

local colorBtn = Instance.new("TextButton")
colorBtn.Size = UDim2.new(1, 0, 0, 30)
colorBtn.BackgroundColor3 = Color3.fromRGB(28, 31, 39)
colorBtn.Text = "Accent / Outline Color"
colorBtn.TextColor3 = Color3.fromRGB(235, 240, 248)
colorBtn.Font = Enum.Font.GothamBold
colorBtn.TextSize = 11
colorBtn.Parent = stylePage
Instance.new("UICorner", colorBtn).CornerRadius = UDim.new(0, 7)

local alphaTrack = Instance.new("TextButton")
alphaTrack.Size = UDim2.new(1, 0, 0, 28)
alphaTrack.Position = UDim2.fromOffset(0, 38)
alphaTrack.BackgroundColor3 = Color3.fromRGB(28, 31, 39)
alphaTrack.Text = "Transparency: 8% (tap to cycle)"
alphaTrack.TextColor3 = Color3.fromRGB(215, 220, 230)
alphaTrack.Font = Enum.Font.Gotham
alphaTrack.TextSize = 11
alphaTrack.Parent = stylePage
Instance.new("UICorner", alphaTrack).CornerRadius = UDim.new(0, 7)

local function setFarmSpeed(val)
	local clamped = math.clamp(math.floor(val + 0.5), MIN_FARM_SPEED, MAX_FARM_SPEED)
	state.farmSpeed = clamped
	local ratio = (clamped - MIN_FARM_SPEED) / (MAX_FARM_SPEED - MIN_FARM_SPEED)
	sliderFill.Size = UDim2.new(ratio, 0, 1, 0)
	sliderKnob.Position = UDim2.new(ratio, 0, 0.5, 0)
	local mult = clamped / DEFAULT_FARM_SPEED
	speedLabel.Text = string.format("Farm Speed: %d (%.2fx)", clamped, mult)
end

local function refreshEspButtons()
	for key, rec in pairs(espButtons) do
		local on = ESPConfig[key] == true
		rec.btn.Text = rec.label .. (on and ": ON" or ": OFF")
		rec.btn.BackgroundColor3 = on and Color3.fromRGB(36, 42, 54) or Color3.fromRGB(28, 31, 39)
		rec.stroke.Transparency = on and 0 or 0.55
	end
end

local function applyAccent()
	local col = ACCENTS[state.accentIndex]
	mainStroke.Color = col
	sliderFill.BackgroundColor3 = col

	local tabs = {
		{ btn = farmTabBtn, active = farmPage.Visible },
		{ btn = espTabBtn, active = espPage.Visible },
		{ btn = styleTabBtn, active = stylePage.Visible },
	}
	for _, t in ipairs(tabs) do
		if t.active then
			t.btn.BackgroundColor3 = col
			t.btn.TextColor3 = Color3.fromRGB(12, 14, 18)
		else
			t.btn.BackgroundColor3 = Color3.fromRGB(28, 31, 39)
			t.btn.TextColor3 = Color3.fromRGB(205, 210, 220)
		end
	end

	if state.enabled and not state.pausedFullBag then
		toggleStroke.Color = col
	end
end

local function refreshGrabShootButtons()
	if GrabShootConfig.AutoGrabGun then
		grabGunBtn.Text = "Auto Grab Gun: ON"
		grabGunBtn.BackgroundColor3 = Color3.fromRGB(24, 58, 48)
	else
		grabGunBtn.Text = "Auto Grab Gun: OFF"
		grabGunBtn.BackgroundColor3 = Color3.fromRGB(28, 31, 39)
	end
	if GrabShootConfig.AutoShootOnFullBag then
		shootFullBagBtn.Text = "Shoot Murderer (Full Bag): ON"
		shootFullBagBtn.BackgroundColor3 = Color3.fromRGB(58, 30, 38)
	else
		shootFullBagBtn.Text = "Shoot Murderer (Full Bag): OFF"
		shootFullBagBtn.BackgroundColor3 = Color3.fromRGB(28, 31, 39)
	end
	if AutoKnifeKillOnFullBag then
		killFullBagBtn.Text = "Kill All (Full Bag): ON"
		killFullBagBtn.BackgroundColor3 = Color3.fromRGB(78, 28, 38)
	else
		killFullBagBtn.Text = "Kill All (Full Bag): OFF"
		killFullBagBtn.BackgroundColor3 = Color3.fromRGB(28, 31, 39)
	end
end

local draggingSlider = false

local function updateSliderFromX(x)
	local absPos = sliderTrack.AbsolutePosition.X
	local absSize = math.max(1, sliderTrack.AbsoluteSize.X)
	local alpha = math.clamp((x - absPos) / absSize, 0, 1)
	setFarmSpeed(MIN_FARM_SPEED + alpha * (MAX_FARM_SPEED - MIN_FARM_SPEED))
end

sliderTrack.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		draggingSlider = true
		mainFrame.Draggable = false
		updateSliderFromX(input.Position.X)
	end
end)

local inputChangedConn = UserInputService.InputChanged:Connect(function(input)
	if not running or not draggingSlider then return end
	if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
		updateSliderFromX(input.Position.X)
	end
end)

local inputEndedConn = UserInputService.InputEnded:Connect(function(input)
	if draggingSlider and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
		draggingSlider = false
		if not state.collapsed then
			mainFrame.Draggable = true
		end
	end
end)

-- ========================
-- CHARACTER & ROUND DATA
-- ========================
local function getChar()
	return LocalPlayer.Character
end

local function getHum()
	local c = getChar()
	return c and c:FindFirstChildOfClass("Humanoid")
end

local function getRoot()
	local c = getChar()
	return c and (c:FindFirstChild("HumanoidRootPart") or c:FindFirstChildWhichIsA("BasePart"))
end

local function isCharAlive(c)
	if not c or not c.Parent then return false end
	local h = c:FindFirstChildOfClass("Humanoid")
	return h ~= nil and h.Health > 0
end

local function isMurdererRole(role)
	if type(role) ~= "string" then return false end
	local s = string.lower(role)
	return s == "murderer" or s == "murder" or s == "killer"
end

local function normalizeRole(role)
	if type(role) ~= "string" then return nil end
	local r = string.lower(string.match(role, "^%s*(.-)%s*$") or "")
	if r == "" or r == "none" or r == "lobby" or r == "spectator" then
		return nil
	end
	if isMurdererRole(r) then
		return "Murderer"
	end
	if r == "sheriff" then
		return "Sheriff"
	end
	if r == "hero" then
		return "Hero"
	end
	if r == "innocent" then
		return "Innocent"
	end
	return role
end

local function isDeadEntry(entry)
	return type(entry) == "table" and (entry.Dead == true or entry.IsDead == true or entry.Eliminated == true)
end

local function isGunItem(item)
	return item and item:IsA("Tool") and (item.Name == "Gun" or item:GetAttribute("IsGun") == true)
end

local function hasGun(p)
	if not p then return false end
	local c = p.Character
	if c then
		for _, item in ipairs(c:GetChildren()) do
			if isGunItem(item) then return true end
		end
	end
	local bp = p:FindFirstChildOfClass("Backpack")
	if bp then
		for _, item in ipairs(bp:GetChildren()) do
			if isGunItem(item) then return true end
		end
	end
	return false
end

local function isHoldingKnife(p)
	if not p or not p.Character then return false end
	for _, item in ipairs(p.Character:GetChildren()) do
		if item:IsA("Tool") and (item.Name == "Knife" or item:GetAttribute("IsKnife") == true) then
			return true
		end
	end
	return false
end

local function isSheriffDead()
	for _, entry in pairs(roundState.RolesCache) do
		if type(entry) == "table" and normalizeRole(entry.Role) == "Sheriff" and entry.Dead == true then
			return true
		end
	end
	return false
end

local function hasAnyAliveHero()
	for p, _ in pairs(roundState.HeroPlayers) do
		local entry = p and roundState.RolesCache[p.Name]
		local role = entry and normalizeRole(entry.Role)
		if p and p.Parent and entry and not entry.Dead and (role == "Innocent" or role == "Hero") then
			local hum = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
			if not hum or hum.Health > 0 then
				return true
			end
		end
	end
	return false
end

local function syncHeroStates()
	for p, _ in pairs(roundState.HeroPlayers) do
		local entry = p and roundState.RolesCache[p.Name]
		local role = entry and normalizeRole(entry.Role)
		local hum = p and p.Character and p.Character:FindFirstChildOfClass("Humanoid")
		local isDeadChar = hum and hum.Health <= 0
		if not p or not p.Parent or not entry or entry.Dead or isDeadChar or (role ~= "Innocent" and role ~= "Hero") then
			roundState.HeroPlayers[p] = nil
		end
	end

	if isSheriffDead() and not hasAnyAliveHero() then
		for _, p in ipairs(Players:GetPlayers()) do
			local entry = roundState.RolesCache[p.Name]
			if entry and not entry.Dead and normalizeRole(entry.Role) == "Innocent" and hasGun(p) then
				local hum = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
				if not hum or hum.Health > 0 then
					roundState.HeroPlayers[p] = true
					break
				end
			end
		end
	end
end

local function getPlayerRole(p)
	if not p then return nil end
	local entry = roundState.RolesCache[p.Name]
	if entry and entry.Dead then
		roundState.HeroPlayers[p] = nil
		return nil
	end
	local role = entry and normalizeRole(entry.Role)
	if role == "Sheriff" then
		return "Sheriff"
	elseif role == "Murderer" then
		return "Murderer"
	elseif role == "Hero" then
		return "Hero"
	elseif role == "Innocent" then
		if roundState.HeroPlayers[p] or (isSheriffDead() and hasGun(p)) then
			return "Hero"
		end
		return "Innocent"
	end
	return nil
end

-- ========================
-- ROLE ESP
-- ========================
local function removeESP(p)
	local data = roundState.ActiveESP[p]
	if data then
		if data.Highlight then pcall(function() data.Highlight:Destroy() end) end
		if data.Billboard then pcall(function() data.Billboard:Destroy() end) end
		roundState.ActiveESP[p] = nil
	end
end

local function clearAllESP()
	for p in pairs(roundState.ActiveESP) do
		removeESP(p)
	end
	for _, p in ipairs(Players:GetPlayers()) do
		local char = p.Character
		if char then
			for _, child in ipairs(char:GetChildren()) do
				if child:IsA("Highlight") then
					pcall(function() child:Destroy() end)
				end
			end
			for _, partName in ipairs({ "Head", "HumanoidRootPart" }) do
				local part = char:FindFirstChild(partName)
				if part then
					for _, child in ipairs(part:GetChildren()) do
						if child:IsA("BillboardGui") then
							pcall(function() child:Destroy() end)
						end
					end
				end
			end
		end
	end
end

local function updateESP()
	if not running then return end
	syncHeroStates()

	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= player and p.Character and p.Character:FindFirstChild("HumanoidRootPart") and isCharAlive(p.Character) then
			local roleType = getPlayerRole(p)
			local isEnabledForRole =
				(roleType == "Murderer" and ESPConfig.Murderer) or
				(roleType == "Sheriff" and ESPConfig.Sheriff) or
				(roleType == "Hero" and ESPConfig.Hero) or
				(roleType == "Innocent" and ESPConfig.Innocent)

			if isEnabledForRole and roleType then
				local existing = roundState.ActiveESP[p]
				if not existing or existing.Role ~= roleType or not existing.Highlight or existing.Highlight.Parent ~= p.Character then
					removeESP(p)

					local highlight = Instance.new("Highlight")
					highlight.Adornee = p.Character
					highlight.Parent = p.Character
					highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
					highlight.OutlineColor = Color3.new(1, 1, 1)
					highlight.OutlineTransparency = 0
					highlight.FillTransparency = 0.55

					local billboard = Instance.new("BillboardGui")
					billboard.Size = UDim2.fromOffset(240, 28)
					billboard.StudsOffset = Vector3.new(0, 3, 0)
					billboard.AlwaysOnTop = true
					billboard.Adornee = p.Character:FindFirstChild("Head") or p.Character.HumanoidRootPart
					billboard.Parent = p.Character

					local label = Instance.new("TextLabel")
					label.Size = UDim2.new(1, 0, 1, 0)
					label.BackgroundTransparency = 1
					label.TextSize = 14
					label.Font = Enum.Font.GothamBold
					label.TextStrokeTransparency = 0.2
					label.Parent = billboard

					existing = {
						Highlight = highlight,
						Billboard = billboard,
						Label = label,
						Role = roleType,
					}
					roundState.ActiveESP[p] = existing
				end

				local col = ROLE_COLORS[roleType] or Color3.new(1, 1, 1)
				if existing.Highlight then
					existing.Highlight.FillColor = col
					existing.Highlight.OutlineColor = Color3.new(1, 1, 1)
				end
				if existing.Label then
					existing.Label.TextColor3 = col
					if roleType == "Murderer" then
						existing.Label.Text = isHoldingKnife(p) and "[Murderer equips knife]" or "[Murderer]"
					else
						existing.Label.Text = "[" .. roleType .. "]"
					end
				end
			else
				removeESP(p)
			end
		else
			removeESP(p)
		end
	end
end

-- ========================
-- ANTI-SPIN CHARACTER LOCK
-- ========================
local function zeroAngularVelocity(root)
	if not root or not root.Parent then return end
	pcall(function()
		root.AssemblyAngularVelocity = Vector3.zero
		root.RotVelocity = Vector3.zero
	end)
end

local function ensureStabilizerGyro(root, cf)
	if not root or not root.Parent then return end
	local gyro = state.stabilizerGyro
	if not gyro or gyro.Parent ~= root then
		if gyro then
			pcall(function() gyro:Destroy() end)
		end
		gyro = Instance.new("BodyGyro")
		gyro.Name = "MM2AntiSpinGyro"
		gyro.MaxTorque = Vector3.new(1e7, 1e7, 1e7)
		gyro.P = 1e6
		gyro.D = 1e5
		gyro.CFrame = cf or root.CFrame
		gyro.Parent = root
		state.stabilizerGyro = gyro
	elseif cf then
		pcall(function() gyro.CFrame = cf end)
	end
end

local function clearStabilizerGyro()
	if state.stabilizerGyro then
		pcall(function() state.stabilizerGyro:Destroy() end)
		state.stabilizerGyro = nil
	end
end

local function setAntiSpinLock(active, targetCFrame)
	local hum, root = getHum(), getRoot()
	if active then
		if not state.spinLockConn then
			if hum and hum.Parent then
				if state.savedAutoRotate == nil then
					state.savedAutoRotate = hum.AutoRotate
				end
				if state.savedPlatformStand == nil then
					state.savedPlatformStand = hum.PlatformStand
				end
				pcall(function()
					hum.AutoRotate = false
					hum.PlatformStand = true
					hum:ChangeState(Enum.HumanoidStateType.Physics)
				end)
			end
			if root then
				ensureStabilizerGyro(root, targetCFrame or root.CFrame)
				zeroAngularVelocity(root)
			end
			state.spinLockConn = RunService.Heartbeat:Connect(function()
				if not running then return end
				local r = getRoot()
				local h = getHum()
				if h and h.Parent then
					pcall(function()
						h.AutoRotate = false
						h.PlatformStand = true
					end)
				end
				if r then
					zeroAngularVelocity(r)
				end
			end)
		elseif root and targetCFrame then
			ensureStabilizerGyro(root, targetCFrame)
			zeroAngularVelocity(root)
		end
	else
		if state.spinLockConn then
			state.spinLockConn:Disconnect()
			state.spinLockConn = nil
		end
		clearStabilizerGyro()
		if root then
			zeroAngularVelocity(root)
		end
		if hum and hum.Parent then
			pcall(function()
				if state.savedAutoRotate ~= nil then
					hum.AutoRotate = state.savedAutoRotate
				end
				if state.savedPlatformStand ~= nil then
					hum.PlatformStand = state.savedPlatformStand
				else
					hum.PlatformStand = false
				end
				hum:ChangeState(Enum.HumanoidStateType.GettingUp)
			end)
		end
		state.savedAutoRotate = nil
		state.savedPlatformStand = nil
	end
end

local function resetKnifeAnchor()
	roundState.KnifeAnchorCFrame = nil
	roundState.LastKnifeAttackTick = 0
	if not state.flightAnimLocked then
		setAntiSpinLock(false)
	end
end

local function upsertRoundEntry(keyOrPlr, data)
	if type(data) ~= "table" then return end
	local plr, keyName = nil, nil
	if typeof(keyOrPlr) == "Instance" and keyOrPlr:IsA("Player") then
		plr = keyOrPlr; keyName = keyOrPlr.Name
	elseif type(keyOrPlr) == "number" then
		for _, p in ipairs(Players:GetPlayers()) do
			if p.UserId == keyOrPlr then plr = p; keyName = p.Name; break end
		end
	elseif type(keyOrPlr) == "string" then
		keyName = keyOrPlr; plr = Players:FindFirstChild(keyOrPlr)
	end
	if not plr and type(data.UserId) == "number" then
		for _, p in ipairs(Players:GetPlayers()) do
			if p.UserId == data.UserId then plr = p; break end
		end
	end
	if not plr and type(data.PlayerName) == "string" then plr = Players:FindFirstChild(data.PlayerName) end
	if plr then keyName = plr.Name end
	if not keyName or keyName == "" then return end

	local ex = playerRoundData[keyName] or {}
	for k, v in pairs(data) do ex[k] = v end
	if plr then
		ex.Player = plr
		ex.PlayerName = ex.PlayerName or plr.Name
		ex.UserId = ex.UserId or plr.UserId
	end
	playerRoundData[keyName] = ex

	local roleVal = ex.Role or ex.role
	local deadFlag = isDeadEntry(ex)
	if roleVal ~= nil or deadFlag then
		local normRole = normalizeRole(roleVal)
		roundState.RolesCache[keyName] = {
			Role = normRole or roleVal,
			Dead = deadFlag,
		}
		if plr then
			if deadFlag or (normRole ~= "Innocent" and normRole ~= "Hero") then
				roundState.HeroPlayers[plr] = nil
			elseif normRole == "Hero" then
				roundState.HeroPlayers[plr] = true
			end
		end
		if keyName == LocalPlayer.Name then
			if deadFlag then
				resetKnifeAnchor()
			elseif normRole ~= nil then
				roundState.RoundActive = true
			end
		end
	end
end

local function parseRoundPayload(payload)
	if type(payload) ~= "table" then return end
	if payload.Role ~= nil or payload.role ~= nil or payload.Dead ~= nil or payload.PlayerName ~= nil or payload.UserId ~= nil then
		local m = table.clone(payload)
		if m.Role == nil then m.Role = m.role end
		upsertRoundEntry(m.PlayerName or m.Name or m.UserId, m)
		return
	end
	for k, v in pairs(payload) do
		if type(v) == "table" then
			local m = table.clone(v)
			if m.Role == nil then m.Role = m.role end
			upsertRoundEntry(k, m)
		end
	end
end

task.spawn(function()
	local rf = ReplicatedStorage:WaitForChild("Remotes", 15)
	local gf = rf and rf:WaitForChild("Gameplay", 15)
	if not gf then return end

	local loadingMap = gf:FindFirstChild("LoadingMap")
	if loadingMap and loadingMap:IsA("RemoteEvent") then
		loadingMap.OnClientEvent:Connect(function()
			if not running then return end
			roundState.RoundActive = false
			table.clear(roundState.RolesCache)
			table.clear(roundState.HeroPlayers)
			table.clear(roundState.TrackedDrops)
			table.clear(playerRoundData)
			coinCache.updatedAt = 0
			table.clear(coinCache.items)
			resetKnifeAnchor()
			clearAllESP()
		end)
	end

	local fade = gf:FindFirstChild("Fade")
	if fade and fade:IsA("RemoteEvent") then
		fade.OnClientEvent:Connect(function(data)
			if not running then return end
			table.clear(roundState.RolesCache)
			table.clear(roundState.HeroPlayers)
			parseRoundPayload(data)
			updateESP()
		end)
	end

	local roundStart = gf:FindFirstChild("RoundStart")
	if roundStart and roundStart:IsA("RemoteEvent") then
		roundStart.OnClientEvent:Connect(function(_, data)
			if not running then return end
			roundState.RoundActive = true
			table.clear(roundState.RolesCache)
			table.clear(roundState.HeroPlayers)
			parseRoundPayload(data)
			updateESP()
		end)
	end

	local roundEnd = gf:FindFirstChild("RoundEnd")
	if roundEnd and roundEnd:IsA("RemoteEvent") then
		roundEnd.OnClientEvent:Connect(function()
			if not running then return end
			roundState.RoundActive = false
			resetKnifeAnchor()
		end)
	end

	local ev = gf:WaitForChild("PlayerDataChanged", 15)
	if ev and ev:IsA("RemoteEvent") then
		ev.OnClientEvent:Connect(function(...)
			if not running then return end
			local args = { ... }
			if #args == 1 and type(args[1]) == "table" then
				parseRoundPayload(args[1])
			elseif #args >= 2 and type(args[2]) == "table" then
				local m = table.clone(args[2])
				if m.Role == nil then m.Role = m.role end
				upsertRoundEntry(args[1], m)
			else
				for _, it in ipairs(args) do
					if type(it) == "table" then parseRoundPayload(it) end
				end
			end
			updateESP()
		end)
	end
end)

local function hasActiveRoundRole()
	if not isCharAlive(getChar()) then return false end
	local e = playerRoundData[LocalPlayer.Name]
	if type(e) ~= "table" or isDeadEntry(e) then return false end
	if type(e.Role) == "string" then
		local tr = string.match(string.lower(e.Role), "^%s*(.-)%s*$")
		return tr ~= nil and tr ~= "" and tr ~= "none" and tr ~= "spectator" and tr ~= "lobby"
	end
	return e.Role ~= nil and e.Role ~= false
end

local function canAutoFarmNow()
	if not running or not state.enabled then return false end
	if not isCharAlive(getChar()) then return false end
	if not roundState.RoundActive then return false end
	if not hasActiveRoundRole() then return false end
	return true
end

local function isLocalMurderer()
	if not isCharAlive(getChar()) then return false end
	local e = playerRoundData[LocalPlayer.Name]
	if type(e) == "table" and not isDeadEntry(e) and isMurdererRole(e.Role) then
		return true
	end
	return false
end

local function playerHasGun()
	local c, bp = getChar(), LocalPlayer:FindFirstChild("Backpack")
	return (c and c:FindFirstChild("Gun") ~= nil) or (bp and bp:FindFirstChild("Gun") ~= nil)
end

-- ---- Auto Grab Gun ----
local function isMapGunDrop(obj)
	if not obj or not obj.Parent or not obj:IsA("BasePart") or obj.Name ~= "GunDrop" then return false end
	local top = obj
	while top.Parent and top.Parent ~= workspace do top = top.Parent end
	if top.Parent ~= workspace or (not top:IsA("Model") and not top:IsA("Folder")) then return false end
	local low = string.lower(top.Name)
	if low == "camera" or low == "terrain" or low == "weapondisplays" or low == "debris" then return false end
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Character and (top == plr.Character or top:IsDescendantOf(plr.Character)) then return false end
	end
	return true
end

local function findMapGunDrop()
	for _, ch in ipairs(workspace:GetChildren()) do
		if ch:IsA("Model") or ch:IsA("Folder") then
			local d = ch:FindFirstChild("GunDrop", true)
			if d and isMapGunDrop(d) then return d end
		end
	end
	return nil
end

local function grabGunDrop(drop)
	if not running or grabbingDrop or not drop or not drop.Parent or not hasActiveRoundRole() or playerHasGun() then return end
	local root = getRoot()
	if not root then return end
	local att = dropAttempts[drop] or 0
	if att >= GrabShootConfig.GrabMaxAttempts or (os.clock() - lastGrabT) < GrabShootConfig.GrabCooldown then return end

	grabbingDrop = true
	lastGrabT = os.clock()
	dropAttempts[drop] = att + 1

	local prevAnchored = root.Anchored
	local savedCF, savedLV, savedAV = root.CFrame, root.AssemblyLinearVelocity, root.AssemblyAngularVelocity
	pcall(function()
		root.Anchored = false
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
	end)
	root.CFrame = drop.CFrame * CFrame.new(0, 0.5, 0)

	local el = 0
	while el < GrabShootConfig.GrabReturnDelay do
		if playerHasGun() or not hasActiveRoundRole() or not drop.Parent then break end
		el += RunService.RenderStepped:Wait()
	end

	local r2 = getRoot()
	if r2 then
		r2.CFrame = savedCF
		pcall(function()
			r2.AssemblyLinearVelocity = savedLV
			r2.AssemblyAngularVelocity = savedAV
			r2.Anchored = prevAnchored
		end)
	end
	grabbingDrop = false
end

local grabConn = workspace.DescendantAdded:Connect(function(desc)
	if running and isMapGunDrop(desc) then
		if not roundState.TrackedDrops[desc] then
			roundState.TrackedDrops[desc] = true
			desc.Touched:Connect(function(hit)
				if not running then return end
				local char = hit and hit.Parent
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				if hum and hum.Health > 0 then
					local p = Players:GetPlayerFromCharacter(char)
					local roleEntry = p and roundState.RolesCache[p.Name]
					if p and roleEntry and normalizeRole(roleEntry.Role) == "Innocent" and not roleEntry.Dead then
						if isSheriffDead() or not hasAnyAliveHero() then
							roundState.HeroPlayers[p] = true
							updateESP()
						end
					end
				end
			end)
		end
		if GrabShootConfig.AutoGrabGun then
			task.defer(function() grabGunDrop(desc) end)
		end
	end
end)

task.spawn(function()
	while running do
		task.wait(GrabShootConfig.GrabScanInterval)
		if GrabShootConfig.AutoGrabGun and not grabbingDrop and not playerHasGun() and hasActiveRoundRole() then
			local d = findMapGunDrop()
			if d then grabGunDrop(d) end
		end
		updateESP()
	end
end)

-- ---- Автовыстрел в мардера при заполненной сумке ----
local function getMurdererChar()
	for name, e in pairs(playerRoundData) do
		if isMurdererRole(e.Role) and not isDeadEntry(e) then
			local plr = e.Player
			if not plr and type(e.UserId) == "number" then
				for _, p in ipairs(Players:GetPlayers()) do
					if p.UserId == e.UserId then plr = p; break end
				end
			end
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

local function ensureGunEquipped()
	local c, h = getChar(), getHum()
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

local function tryShootMurdererOnFullBag()
	if not GrabShootConfig.AutoShootOnFullBag or shootingBusy then return false end
	local now = os.clock()
	if (now - lastFullBagShotT) < GrabShootConfig.ShootOnFullBagCooldown then return false end

	shootingBusy = true
	local fired = false
	local gun = ensureGunEquipped()
	if gun and gun:IsA("Tool") then
		local rem = gun:FindFirstChild("Shoot", true)
		if rem and rem:IsA("RemoteEvent") then
			local mc = getMurdererChar()
			local lt = mc and (mc:FindFirstChild("LowerTorso") or mc:FindFirstChild("Torso") or mc:FindFirstChild("HumanoidRootPart"))
			local root = getRoot()
			if lt and lt:IsA("BasePart") and root then
				local orig = lt.Position
				local dist = (orig - root.Position).Magnitude
				if dist <= GrabShootConfig.MaxShotDistance then
					local vel = lt.AssemblyLinearVelocity
					local lead = math.clamp(dist / math.max(50, GrabShootConfig.BulletSpeed), 0.02, 0.25)
					local tgt = orig + Vector3.new(vel.X * lead, math.clamp(vel.Y * lead, -4.5, 4.5), vel.Z * lead)
					lastFullBagShotT = os.clock()
					local ltCf = (tgt - orig).Magnitude > 0.001 and tgt or (orig + Vector3.new(0, 0, -1))
					pcall(function() rem:FireServer(CFrame.lookAt(orig, ltCf), CFrame.new(tgt)) end)
					fired = true
				end
			end
		end
	end
	shootingBusy = false
	return fired
end

-- ========================
-- FULL BAG DETECTION
-- ========================
local function isBagFull()
	local pg = player:FindFirstChild("PlayerGui")
	local main = pg and pg:FindFirstChild("MainGUI")
	local gameGui = main and main:FindFirstChild("Game")
	local coinBags = gameGui and gameGui:FindFirstChild("CoinBags")
	if not coinBags then return false end

	for _, desc in ipairs(coinBags:GetDescendants()) do
		if desc:IsA("GuiObject") and desc.Visible then
			if desc.Name == "FullBagIcon" or desc.Name == "FullBagNotification" then
				return true
			end
		end
	end
	return false
end

-- ========================
-- KNIFE KILL SYSTEM (FULL BAG + MURDERER + KNIFE ONLY)
-- ========================
local function isKnifeUsable(knifeTool)
	if not knifeTool or not knifeTool:IsA("Tool") or not knifeTool.Parent then
		return false
	end
	if knifeTool:GetAttribute("Disabled") == true then
		return false
	end
	return true
end

local function findUsableKnifeTool()
	local c = getChar()
	if c then
		for _, item in ipairs(c:GetChildren()) do
			if item:IsA("Tool") and (item.Name == "Knife" or item:GetAttribute("IsKnife") == true) and isKnifeUsable(item) then
				return item, true
			end
		end
	end
	local bp = player:FindFirstChild("Backpack")
	if bp then
		for _, item in ipairs(bp:GetChildren()) do
			if item:IsA("Tool") and (item.Name == "Knife" or item:GetAttribute("IsKnife") == true) and isKnifeUsable(item) then
				return item, false
			end
		end
	end
	return nil, false
end

local function getKnifeCooldown(knifeTool)
	local defaultCooldown = 0.25
	if knifeTool then
		for _, attrName in ipairs({ "Cooldown", "AttackCooldown", "KnifeCooldown", "StabCooldown", "SwingCooldown" }) do
			local attrVal = knifeTool:GetAttribute(attrName)
			if type(attrVal) == "number" and attrVal > 0 and attrVal <= 5 then
				defaultCooldown = attrVal
				break
			end
		end
		if knifeTool:GetAttribute("EquippedPerk") == "Sleight" then
			defaultCooldown = math.max(0.12, defaultCooldown * 0.7)
		end
	end
	return math.clamp(defaultCooldown, 0.08, 3)
end

local function triggerKnifeStab(knifeTool, targetPart)
	if not knifeTool or not targetPart or not isKnifeUsable(knifeTool) then return end

	pcall(function() knifeTool:Activate() end)

	local eventsFolder = knifeTool:FindFirstChild("Events")
	local stabEvent = (eventsFolder and eventsFolder:FindFirstChild("KnifeStabbed"))
		or knifeTool:FindFirstChild("KnifeStabbed", true)
	if stabEvent and stabEvent:IsA("RemoteEvent") then
		pcall(function() stabEvent:FireServer() end)
	end

	local handleTouchedEvent = (eventsFolder and eventsFolder:FindFirstChild("HandleTouched"))
		or knifeTool:FindFirstChild("HandleTouched", true)
	if handleTouchedEvent and handleTouchedEvent:IsA("RemoteEvent") then
		pcall(function() handleTouchedEvent:FireServer(targetPart) end)
	end

	local handle = knifeTool:FindFirstChild("Handle")
	if handle and handle:IsA("BasePart") and typeof(firetouchinterest) == "function" then
		pcall(function()
			firetouchinterest(handle, targetPart, 0)
			firetouchinterest(handle, targetPart, 1)
		end)
	end
end

local function collectAliveTargets()
	local aliveTargets = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= player and p.Parent and p.Character then
			local entry = roundState.RolesCache[p.Name] or playerRoundData[p.Name]
			local isDeadInRound = entry and (entry.Dead == true or entry.IsDead == true)
			if not isDeadInRound then
				local hum = p.Character:FindFirstChildOfClass("Humanoid")
				local hrp = p.Character:FindFirstChild("HumanoidRootPart")
				local part = hrp
					or p.Character:FindFirstChild("UpperTorso")
					or p.Character:FindFirstChild("Torso")
					or p.Character:FindFirstChild("Head")

				if hum and hum.Health > 0 and part and part:IsA("BasePart") then
					table.insert(aliveTargets, {
						Player = p,
						Humanoid = hum,
						HRP = hrp,
						Part = part,
					})
				end
			end
		end
	end
	return aliveTargets
end

local function isTargetStillAlive(entry)
	if not entry or not entry.Player or not entry.Player.Parent or not entry.Player.Character then
		return false
	end
	local roleEntry = roundState.RolesCache[entry.Player.Name] or playerRoundData[entry.Player.Name]
	if roleEntry and (roleEntry.Dead == true or roleEntry.IsDead == true) then
		return false
	end
	if not entry.Humanoid or entry.Humanoid.Health <= 0 then
		return false
	end
	return entry.Part and entry.Part.Parent ~= nil
end

local function tryMurdererKnifeKillOnFullBag()
	if not AutoKnifeKillOnFullBag then
		resetKnifeAnchor()
		return false
	end
	if not isBagFull() then
		resetKnifeAnchor()
		return false
	end
	if not roundState.RoundActive or not isCharAlive(getChar()) or not isLocalMurderer() then
		resetKnifeAnchor()
		return false
	end

	local knifeTool, equipped = findUsableKnifeTool()
	if not knifeTool then
		resetKnifeAnchor()
		return false
	end

	local char, hrp, hum = getChar(), getRoot(), getHum()
	if not char or not hrp or not hum then return false end

	local targets = collectAliveTargets()
	if #targets == 0 then
		if roundState.KnifeAnchorCFrame then
			pcall(function() hrp.CFrame = roundState.KnifeAnchorCFrame end)
		end
		resetKnifeAnchor()
		return false
	end

	if not roundState.KnifeAnchorCFrame then
		roundState.KnifeAnchorCFrame = hrp.CFrame
	end

	local anchor = roundState.KnifeAnchorCFrame
	local strikePoint = anchor.Position + (anchor.LookVector * 1.8)
	local lockedCF = CFrame.lookAt(anchor.Position, strikePoint)
	setAntiSpinLock(true, lockedCF)

	if not equipped then
		if os.clock() - roundState.LastKnifeEquipTick >= 0.08 then
			roundState.LastKnifeEquipTick = os.clock()
			pcall(function() hum:EquipTool(knifeTool) end)
		end
		return true
	end

	local cooldown = getKnifeCooldown(knifeTool)
	if os.clock() - roundState.LastKnifeAttackTick < cooldown then
		return true
	end

	pcall(function()
		hrp.CFrame = lockedCF
		hrp.AssemblyLinearVelocity = Vector3.zero
		zeroAngularVelocity(hrp)
	end)

	local didAttack = false
	for _, entry in ipairs(targets) do
		if isTargetStillAlive(entry) and isKnifeUsable(knifeTool) then
			local targetRoot = entry.HRP or entry.Part
			pcall(function()
				if targetRoot and targetRoot:IsA("BasePart") and not targetRoot.Anchored then
					targetRoot.CFrame = CFrame.new(strikePoint)
					targetRoot.AssemblyLinearVelocity = Vector3.zero
					zeroAngularVelocity(targetRoot)
				end
			end)
			triggerKnifeStab(knifeTool, entry.Part)
			didAttack = true
		end
	end

	if didAttack then
		roundState.LastKnifeAttackTick = os.clock()
	end

	if #collectAliveTargets() == 0 then
		pcall(function() hrp.CFrame = anchor end)
		resetKnifeAnchor()
		return false
	end

	return true
end

-- ========================
-- GUN HANDLE MUZZLE CHECK
-- ========================
local function getEquippedGunHandle(char)
	if not char then return nil end
	local gun = char:FindFirstChild("Gun")
	if not gun or not gun:IsA("Tool") then return nil end
	local handle = gun:FindFirstChild("Handle")
	if handle and handle:IsA("BasePart") then
		return gun, handle
	end
	local fallback = gun:FindFirstChildWhichIsA("BasePart", true)
	return gun, fallback
end

local function isSolidWallHit(hitPart)
	if not hitPart or not hitPart:IsA("BasePart") then return false end
	if not hitPart.CanCollide then return false end
	if hitPart.Transparency >= 0.98 then return false end
	if hitPart.Name == "CoinVisual" or hitPart.Name == "Coin_Server" then return false end
	return true
end

local function isGunMuzzleStuckOnAction(char, targetCoin)
	if not char then return false end
	local gun, handle = getEquippedGunHandle(char)
	if not gun or not handle then return false end

	local look = handle.CFrame.LookVector
	local muzzleDist = (handle.Size.Z * 0.5) + 0.35
	local origin = handle.Position
	local rayDir = look * muzzleDist

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local filter = { char, gun }
	if targetCoin then
		table.insert(filter, targetCoin)
		if targetCoin.Parent and targetCoin.Parent.Name == "Coin_Server" then
			table.insert(filter, targetCoin.Parent)
		end
	end
	params.FilterDescendantsInstances = filter
	params.IgnoreWater = true

	local result = workspace:Raycast(origin, rayDir, params)
	return result ~= nil and isSolidWallHit(result.Instance)
end

-- ========================
-- ANIMATION LOCK, NOCLIP & FEET-TOUCH COINVisual TRAJECTORY
-- ========================
local function setFlightAnimationLock(active, char, hum)
	char = char or getChar()
	hum = hum or getHum()

	if active then
		if not state.flightAnimLocked then
			state.flightAnimLocked = true
			if char then
				local animScript = char:FindFirstChild("Animate")
				if animScript and (animScript:IsA("LocalScript") or animScript:IsA("Script")) then
					state.savedAnimDisabled = animScript.Disabled
					pcall(function() animScript.Disabled = true end)
				end
			end
		end

		if char then
			local animScript = char:FindFirstChild("Animate")
			if animScript and (animScript:IsA("LocalScript") or animScript:IsA("Script")) and not animScript.Disabled then
				pcall(function() animScript.Disabled = true end)
			end
		end
		if hum and hum.Parent then
			local animator = hum:FindFirstChildOfClass("Animator")
			if animator then
				for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
					pcall(function() track:Stop(0) end)
				end
			end
		end
		setAntiSpinLock(true)
	else
		if not state.flightAnimLocked then return end
		state.flightAnimLocked = false

		if char then
			local animScript = char:FindFirstChild("Animate")
			if animScript and (animScript:IsA("LocalScript") or animScript:IsA("Script")) then
				local restoreDisabled = (state.savedAnimDisabled == true)
				pcall(function() animScript.Disabled = restoreDisabled end)
			end
		end
		state.savedAnimDisabled = nil
		if not roundState.KnifeAnchorCFrame then
			setAntiSpinLock(false)
		end
	end
end

local function setNoclip(active)
	local char = getChar()
	if active then
		if state.noclipConn then return end
		table.clear(state.savedCollide)
		if char then
			for _, obj in ipairs(char:GetDescendants()) do
				if obj:IsA("BasePart") then
					state.savedCollide[obj] = obj.CanCollide
					obj.CanCollide = false
				end
			end
		end
		state.noclipConn = RunService.Stepped:Connect(function()
			local c = getChar()
			if not c then return end
			for _, obj in ipairs(c:GetDescendants()) do
				if obj:IsA("BasePart") and obj.CanCollide then
					state.savedCollide[obj] = state.savedCollide[obj] or false
					obj.CanCollide = false
				end
			end
		end)
	else
		if state.noclipConn then
			state.noclipConn:Disconnect()
			state.noclipConn = nil
		end
		for part, wasCollide in pairs(state.savedCollide) do
			if part and part.Parent then
				part.CanCollide = wasCollide
			end
		end
		table.clear(state.savedCollide)
	end
end

local function disconnectTargetSignals()
	if state.targetChangedConn then
		state.targetChangedConn:Disconnect()
		state.targetChangedConn = nil
	end
	if state.targetDestroyingConn then
		state.targetDestroyingConn:Disconnect()
		state.targetDestroyingConn = nil
	end
end

local function cancelFlight()
	disconnectTargetSignals()
	setFlightAnimationLock(false, getChar(), getHum())
	if not roundState.KnifeAnchorCFrame then
		setAntiSpinLock(false)
	end
	setNoclip(false)
end

local function markCoinFailed(coin)
	if coin then
		failedCoins[coin] = os.clock() + FAILED_COIN_TTL
	end
end

local function isCoinBlacklisted(coin)
	local exp = coin and failedCoins[coin]
	if not exp then return false end
	if os.clock() >= exp then
		failedCoins[coin] = nil
		return false
	end
	return true
end

local function getCoinPosition(inst)
	if not inst or not inst.Parent then return nil end
	if inst:IsA("BasePart") then
		return inst.Position
	elseif inst:IsA("Model") then
		local ok, pivot = pcall(function() return inst:GetPivot() end)
		return ok and pivot.Position or nil
	end
	local part = inst:FindFirstChildWhichIsA("BasePart", true)
	return part and part.Position or nil
end

local function getFeetOffsetFromRoot(char, hum, root)
	if not root then return 3.0 end
	local lowestY = nil
	if char then
		local footNames = { "LeftFoot", "RightFoot", "Left Leg", "Right Leg" }
		for _, name in ipairs(footNames) do
			local part = char:FindFirstChild(name)
			if part and part:IsA("BasePart") then
				local bottom = part.Position.Y - (part.Size.Y * 0.5)
				if not lowestY or bottom < lowestY then
					lowestY = bottom
				end
			end
		end
	end
	if lowestY then
		return math.clamp(root.Position.Y - lowestY, 0.5, 6.0)
	end
	if hum and hum.HipHeight and hum.HipHeight > 0 then
		return hum.HipHeight + (root.Size.Y * 0.5)
	end
	return (root.Size.Y * 0.5) + 2.0
end

local function getCurrentFeetPosition(char, hum, root)
	if not root then return Vector3.zero end
	return Vector3.new(root.Position.X, root.Position.Y - getFeetOffsetFromRoot(char, hum, root), root.Position.Z)
end

local function buildFeetTouchCoinCFrame(root, hum, nextFeetPos, coinPos)
	local char = root and root.Parent
	local feetOffset = getFeetOffsetFromRoot(char, hum, root)
	local nextRootPos = Vector3.new(nextFeetPos.X, nextFeetPos.Y + feetOffset, nextFeetPos.Z)
	local flatTarget = Vector3.new(coinPos.X, nextRootPos.Y, coinPos.Z)
	if (flatTarget - nextRootPos).Magnitude < 1e-4 then
		return CFrame.new(nextRootPos)
	end
	return CFrame.lookAt(nextRootPos, flatTarget)
end

local function pulseTouchCoin(char, root, coin)
	if typeof(firetouchinterest) ~= "function" or not char or not coin or not coin.Parent then return end
	local targetPart = coin:IsA("BasePart") and coin or coin:FindFirstChildWhichIsA("BasePart", true)
	if not targetPart then return end
	pcall(function()
		if root and root:IsA("BasePart") then
			firetouchinterest(root, targetPart, 0)
			firetouchinterest(root, targetPart, 1)
		end
		for _, name in ipairs({ "LeftFoot", "RightFoot", "Left Leg", "Right Leg" }) do
			local foot = char:FindFirstChild(name)
			if foot and foot:IsA("BasePart") then
				firetouchinterest(foot, targetPart, 0)
				firetouchinterest(foot, targetPart, 1)
			end
		end
	end)
end

-- ========================
-- COIN DISCOVERY & SMART CLUSTER ROUTING
-- ========================
local function isCoinValid(coin, ignoreBlacklist)
	if not coin or not coin.Parent then return false end
	if not ignoreBlacklist and isCoinBlacklisted(coin) then return false end
	if not coin:IsDescendantOf(workspace) then return false end
	if coin.Name ~= "CoinVisual" then return false end
	local parent = coin.Parent
	if not parent or parent.Name ~= "Coin_Server" then return false end
	if coin:IsA("BasePart") and coin.Transparency >= 0.999 then return false end
	return getCoinPosition(coin) ~= nil
end

local function collectCoinVisuals(forceRefresh)
	local now = os.clock()
	if not forceRefresh and (now - coinCache.updatedAt) <= COIN_CACHE_TTL and #coinCache.items > 0 then
		local valid = {}
		for _, entry in ipairs(coinCache.items) do
			if isCoinValid(entry.inst, false) then
				local pos = getCoinPosition(entry.inst)
				if pos then
					table.insert(valid, { inst = entry.inst, pos = pos })
				end
			end
		end
		if #valid > 0 then
			return valid
		end
	end

	local list = {}
	for _, obj in ipairs(workspace:GetDescendants()) do
		if obj.Name == "CoinVisual" and isCoinValid(obj, false) then
			local pos = getCoinPosition(obj)
			if pos then
				table.insert(list, { inst = obj, pos = pos })
			end
		end
	end
	coinCache.items = list
	coinCache.updatedAt = now
	return list
end

local function pickNextTarget(feetPos)
	local coins = collectCoinVisuals(false)
	if #coins == 0 then return nil end

	local bestEntry = nil
	local bestScore = -math.huge
	local moveDir = state.lastFlightDir

	for i, entry in ipairs(coins) do
		local delta = entry.pos - feetPos
		local dist = delta.Magnitude
		local neighbors = 0
		for j = 1, #coins do
			if i ~= j and (coins[j].pos - entry.pos).Magnitude <= CLUSTER_RADIUS then
				neighbors += 1
			end
		end

		local alignBonus = 0
		if moveDir.Magnitude > 0.1 and dist > 0.01 then
			local dot = math.clamp(delta.Unit:Dot(moveDir), -1, 1)
			alignBonus = dot * 10
		end

		local score = (-dist * 1.15) + (neighbors * 14) + alignBonus
		if score > bestScore then
			bestScore = score
			bestEntry = entry
		end
	end

	return bestEntry or coins[1]
end

-- ========================
-- TRAJECTORY FLIGHT
-- ========================
local function flyToCoin(entry)
	local char = getChar()
	local root = getRoot()
	local hum = getHum()
	if not canAutoFarmNow() or not char or not root or not hum then return false end

	local coin = entry.inst
	if not isCoinValid(coin, false) then return false end

	setNoclip(true)
	setFlightAnimationLock(true, char, hum)

	local disappeared = false
	disconnectTargetSignals()
	state.targetChangedConn = coin.AncestryChanged:Connect(function(_, parent)
		if not parent or not coin:IsDescendantOf(workspace) then
			disappeared = true
		end
	end)
	state.targetDestroyingConn = coin.Destroying:Connect(function()
		disappeared = true
	end)

	local t0 = os.clock()
	local completed = false
	local abortReason = nil
	local stuckTicks = 0

	while canAutoFarmNow() and not isBagFull() and not disappeared and isCoinValid(coin, true) do
		if os.clock() - t0 > STEP_TIMEOUT then
			abortReason = "timeout"
			break
		end

		local coinPos = getCoinPosition(coin)
		if not coinPos or not root.Parent then
			abortReason = "missing"
			break
		end

		setFlightAnimationLock(true, char, hum)

		local feetPos = getCurrentFeetPosition(char, hum, root)
		local delta = coinPos - feetPos
		local dist = delta.Magnitude

		if dist <= 2.4 then
			pulseTouchCoin(char, root, coin)
		end

		if dist <= 0.45 then
			local finalCF = buildFeetTouchCoinCFrame(root, hum, coinPos, coinPos)
			root.AssemblyLinearVelocity = Vector3.zero
			zeroAngularVelocity(root)
			root.CFrame = finalCF
			ensureStabilizerGyro(root, finalCF)
			pulseTouchCoin(char, root, coin)
			completed = true
			break
		end

		local dt = RunService.Heartbeat:Wait()
		if not canAutoFarmNow() or isBagFull() or disappeared or not isCoinValid(coin, true) then
			abortReason = "disappeared"
			break
		end

		if isGunMuzzleStuckOnAction(char, coin) then
			stuckTicks += 1
			root.AssemblyLinearVelocity = Vector3.zero
			zeroAngularVelocity(root)
			if stuckTicks >= 10 then
				abortReason = "timeout"
				break
			end
			continue
		end
		stuckTicks = 0

		coinPos = getCoinPosition(coin)
		if not coinPos or not root.Parent then
			abortReason = "missing"
			break
		end

		feetPos = getCurrentFeetPosition(char, hum, root)
		delta = coinPos - feetPos
		dist = delta.Magnitude

		local dir = delta.Unit
		state.lastFlightDir = dir
		local step = math.min(dist, getEffectiveFlightSpeed() * dt)
		local nextFeetPos = feetPos + dir * step
		local nextCF = buildFeetTouchCoinCFrame(root, hum, nextFeetPos, coinPos)
		root.AssemblyLinearVelocity = Vector3.zero
		zeroAngularVelocity(root)
		root.CFrame = nextCF
		ensureStabilizerGyro(root, nextCF)
	end

	disconnectTargetSignals()

	if abortReason == "timeout" then
		markCoinFailed(coin)
	end

	if not canAutoFarmNow() or isBagFull() then
		cancelFlight()
	end

	return completed
end

-- ========================
-- MAIN LOOP
-- ========================
local function setEnabled(val)
	state.enabled = val
	if not val then
		state.pausedFullBag = false
		state.lastFlightDir = Vector3.zero
		resetKnifeAnchor()
		cancelFlight()
		setAntiSpinLock(false)
		toggleBtn.Text = "Auto Farm Snowflakes: OFF"
		toggleBtn.BackgroundColor3 = Color3.fromRGB(28, 31, 39)
		toggleStroke.Color = Color3.fromRGB(60, 66, 80)
		statusLabel.Text = "Статус: остановлено"
		return
	end

	toggleBtn.Text = "Auto Farm Snowflakes: ON"
	toggleBtn.BackgroundColor3 = Color3.fromRGB(24, 58, 48)
	toggleStroke.Color = ACCENTS[state.accentIndex]

	if state.loopThread then return end
	state.loopThread = task.spawn(function()
		while running and state.enabled do
			if not isCharAlive(getChar()) then
				cancelFlight()
				resetKnifeAnchor()
				setAntiSpinLock(false)
				statusLabel.Text = "Статус: ПАУЗА — персонаж мёртв"
				task.wait(0.25)
				continue
			end

			if not roundState.RoundActive or not hasActiveRoundRole() then
				cancelFlight()
				resetKnifeAnchor()
				setAntiSpinLock(false)
				statusLabel.Text = "Статус: ПАУЗА — нет активного раунда/роли"
				task.wait(0.25)
				continue
			end

			if isBagFull() then
				if not state.pausedFullBag then
					state.pausedFullBag = true
					cancelFlight()
				end
				if tryMurdererKnifeKillOnFullBag() then
					statusLabel.Text = "Статус: ПАУЗА (мешок полон) — Knife KillAll"
				else
					setAntiSpinLock(false)
					local shot = tryShootMurdererOnFullBag()
					statusLabel.Text = shot
						and "Статус: ПАУЗА (мешок полон) — выстрел в мардера!"
						or "Статус: ПАУЗА — мешок полон (FullBagIcon)"
				end
				task.wait(0.2)
				continue
			elseif state.pausedFullBag then
				state.pausedFullBag = false
				resetKnifeAnchor()
			end

			local char, hum, root = getChar(), getHum(), getRoot()
			if not char or not hum or not root then
				cancelFlight()
				setAntiSpinLock(false)
				statusLabel.Text = "Статус: ждём персонажа..."
				task.wait(0.2)
				continue
			end

			local feetPos = getCurrentFeetPosition(char, hum, root)
			local target = pickNextTarget(feetPos)
			if not target then
				cancelFlight()
				setAntiSpinLock(false)
				statusLabel.Text = "Статус: CoinVisual не найдены"
				task.wait(0.25)
				continue
			end

			local d = math.floor((target.pos - feetPos).Magnitude)
			statusLabel.Text = string.format("Статус: кластер -> CoinVisual (%d st)", d)
			local reached = flyToCoin(target)
			if not reached then
				coinCache.updatedAt = 0
				statusLabel.Text = "Статус: цель пропала, переключение..."
				continue
			end
		end
		state.loopThread = nil
	end)
end

-- ========================
-- GUI EVENTS
-- ========================
toggleBtn.MouseButton1Click:Connect(function()
	setEnabled(not state.enabled)
end)

grabGunBtn.MouseButton1Click:Connect(function()
	GrabShootConfig.AutoGrabGun = not GrabShootConfig.AutoGrabGun
	refreshGrabShootButtons()
end)

shootFullBagBtn.MouseButton1Click:Connect(function()
	GrabShootConfig.AutoShootOnFullBag = not GrabShootConfig.AutoShootOnFullBag
	refreshGrabShootButtons()
end)

killFullBagBtn.MouseButton1Click:Connect(function()
	AutoKnifeKillOnFullBag = not AutoKnifeKillOnFullBag
	if not AutoKnifeKillOnFullBag then
		resetKnifeAnchor()
	end
	refreshGrabShootButtons()
end)

espMurdererBtn.MouseButton1Click:Connect(function()
	ESPConfig.Murderer = not ESPConfig.Murderer
	refreshEspButtons()
	updateESP()
end)

espSheriffBtn.MouseButton1Click:Connect(function()
	ESPConfig.Sheriff = not ESPConfig.Sheriff
	refreshEspButtons()
	updateESP()
end)

espHeroBtn.MouseButton1Click:Connect(function()
	ESPConfig.Hero = not ESPConfig.Hero
	refreshEspButtons()
	updateESP()
end)

espInnocentBtn.MouseButton1Click:Connect(function()
	ESPConfig.Innocent = not ESPConfig.Innocent
	refreshEspButtons()
	updateESP()
end)

local function showTab(pageName)
	farmPage.Visible = (pageName == "Farm")
	espPage.Visible = (pageName == "ESP")
	stylePage.Visible = (pageName == "Style")
	applyAccent()
end

farmTabBtn.MouseButton1Click:Connect(function() showTab("Farm") end)
espTabBtn.MouseButton1Click:Connect(function() showTab("ESP") end)
styleTabBtn.MouseButton1Click:Connect(function() showTab("Style") end)

colorBtn.MouseButton1Click:Connect(function()
	state.accentIndex = (state.accentIndex % #ACCENTS) + 1
	applyAccent()
end)

local alphas = { 0.08, 0.22, 0.38, 0.55 }
local alphaIdx = 1
alphaTrack.MouseButton1Click:Connect(function()
	alphaIdx = (alphaIdx % #alphas) + 1
	state.transparency = alphas[alphaIdx]
	mainFrame.BackgroundTransparency = state.transparency
	alphaTrack.Text = string.format("Transparency: %d%% (tap to cycle)", math.floor(state.transparency * 100))
end)

collapseBtn.MouseButton1Click:Connect(function()
	state.collapsed = not state.collapsed
	if state.collapsed then
		tabBar.Visible = false
		farmPage.Visible = false
		espPage.Visible = false
		stylePage.Visible = false
		mainFrame.Size = COLLAPSED_SIZE
		collapseBtn.Text = "+"
	else
		mainFrame.Size = EXPANDED_SIZE
		tabBar.Visible = true
		showTab("Farm")
		collapseBtn.Text = "-"
	end
end)

closeBtn.MouseButton1Click:Connect(function()
	running = false
	draggingSlider = false
	if grabConn then grabConn:Disconnect() end
	if inputChangedConn then inputChangedConn:Disconnect() end
	if inputEndedConn then inputEndedConn:Disconnect() end
	for _, conn in ipairs(playerConnections) do
		if conn and conn.Connected then conn:Disconnect() end
	end
	table.clear(playerConnections)
	clearAllESP()
	setEnabled(false)
	screenGui:Destroy()
end)

local function hookPlayer(p)
	table.insert(playerConnections, p.CharacterRemoving:Connect(function()
		removeESP(p)
		roundState.HeroPlayers[p] = nil
		if p == player then
			cancelFlight()
			resetKnifeAnchor()
			setAntiSpinLock(false)
		end
	end))
	table.insert(playerConnections, p.CharacterAdded:Connect(function()
		removeESP(p)
		roundState.HeroPlayers[p] = nil
		if p == player then
			cancelFlight()
			resetKnifeAnchor()
			setAntiSpinLock(false)
		end
		task.delay(0.15, function()
			if running then updateESP() end
		end)
	end))
end

for _, p in ipairs(Players:GetPlayers()) do hookPlayer(p) end
table.insert(playerConnections, Players.PlayerAdded:Connect(hookPlayer))
table.insert(playerConnections, Players.PlayerRemoving:Connect(function(p)
	removeESP(p)
	roundState.RolesCache[p.Name] = nil
	roundState.HeroPlayers[p] = nil
end))

setFarmSpeed(DEFAULT_FARM_SPEED)
refreshGrabShootButtons()
refreshEspButtons()
showTab("Farm")
