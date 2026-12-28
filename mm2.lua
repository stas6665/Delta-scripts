-- Christmas2026 Hub (Delta Android) - full non-simplified build

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")
local Stats = game:GetService("Stats")

local LP = Players.LocalPlayer
local PlayerGui = LP:WaitForChild("PlayerGui")

local OLD = PlayerGui:FindFirstChild("Christmas2026_TokenHUD")
if OLD then OLD:Destroy() end

local function safeReq(inst)
	if not inst or not inst:IsA("ModuleScript") then return nil end
	local ok, mod = pcall(require, inst)
	return ok and mod or nil
end

local SharedServices = ReplicatedStorage:FindFirstChild("SharedServices")
local ModulesFolder = ReplicatedStorage:FindFirstChild("Modules")
local ClientServices = ReplicatedStorage:FindFirstChild("ClientServices")
local DatabaseFolder = ReplicatedStorage:FindFirstChild("Database")

local EventInfoService = safeReq(SharedServices and SharedServices:FindFirstChild("EventInfoService"))
local ProfileData = safeReq(ModulesFolder and ModulesFolder:FindFirstChild("ProfileData"))
local ItemService = safeReq(ClientServices and ClientServices:FindFirstChild("ItemService"))
local DatabaseSync = safeReq(DatabaseFolder and DatabaseFolder:FindFirstChild("Sync"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes", 10)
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

local CFG = {
	StrictRoundCheck = true,
	FarmSpeedDefault = 16, FarmSpeedMin = 1, FarmSpeedMax = 30,
	ArrivalRadius = 1.25, CoinBlacklistTTL = 4.0,
	MurdererEscapeRadius = 9, MurdererSafeRadius = 15, EscapeSpeed = 38,
	MurdererScanInterval = 0.12, LiveStateCheckInterval = 0.15,
	ContainerSearchCooldown = 0.35,
	TeleportCooldown = 2.5, TeleportCooldownMin = 0.5, TeleportCooldownMax = 10,
	VoidAnchorPosition = Vector3.new(0, -140, 0),
	UndergroundOffset = 3.2,
	TargetCoins = 100000,
	GingersprayImage = "rbxassetid://11314183959",
	FallbackSnowTokenIcon = "rbxassetid://11314183959",
	SoundClick = "rbxassetid://6895079853",
	BarColor = Color3.fromRGB(95, 140, 170),
	SwitchOff = Color3.fromRGB(84, 110, 138),
	SwitchOn = Color3.fromRGB(58, 158, 108),
	KnobOff = UDim2.new(0, 3, 0.5, -9),
	KnobOn = UDim2.new(1, -21, 0.5, -9),
	ShotCooldown = 0.75, MaxShotDistance = 10000,
	MinLeadTime = 0.02, MaxLeadTime = 0.6, ExtraLead = 0.03, SampleWindow = 0.3,
	TeleportJump = 100, TeleportSettle = 0.15,
	-- Замени на UDim2.fromOffset(5, 5), если нужен буквально квадрат 5x5 px
	FloatingShootSize = UDim2.fromOffset(114, 62),
	FloatingShootPos = UDim2.new(0.82, 0, 0.62, 0),
	DragThreshold = 10,
}

local ST = {
	closed = false,
	farmSpeed = CFG.FarmSpeedDefault,
	autoFarm = false,
	avoidMurderer = true,
	fullBagAction = false,
	farmMethod = "Fast",
	teleportCooldown = CFG.TeleportCooldown,
	teleportReturn = nil,
	espSnow = false,
	espTracer = false,
	espMurderer = false,
	espSheriff = false,
	espHero = false,
	espInnocent = false,
	sheriffAimbot = false,
	aimbotConn = nil,
	lastAimbotEquip = 0,
	sheriffShootToggle = false,
	pickGun = false,
	pickGunRun = 0,
	shootEnabled = false,
	shootRun = 0,
	shootingBusy = false,
	lastShotT = 0,
	aimPart = nil,
	aimSamples = {},
	aimTeleportUntil = 0,
	roundEpoch = 0,
	hasRoleData = false,
	roundActive = false,
	lastLiveSig = "",
	farmSession = 0,
	farmRun = 0,
	lastContainerSearch = 0,
	cachedContainer = nil,
	activeContainerRef = nil,
	containerRemConn = nil,
	voidAnchor = nil,
	teleportAnchor = nil,
	bagMax = nil,
	bagCoins = 0,
	activeTargetCoin = nil,
	activeTargetPos = nil,
	lastTeleportTick = 0,
	lobbyCache = false,
	lobbyTime = -math.huge,
	roles = {},
	roleHooked = {},
	collected = {},
	murdererPos = {},
	espHighlights = {},
	tracer = { att0 = nil, att1 = nil, beam = nil, bb = nil, lbl = nil },
}

local CC = {
	noclipParts = {}, noclipSnap = {}, noclipActive = false, noclipConn = nil, descConn = nil,
	controlsLocked = false, animDisabled = false, animPlayedConn = nil, savedAnchored = {},
	ao = nil, lv = nil, att = nil,
}

local UI = {
	gui = nil, win = nil, pill = nil, scale = nil,
	toastHolder = nil, balanceLbl = nil, tokenIcon = nil, bagLbl = nil, bagCaption = nil, bagIcon = nil,
	goalLbl = nil, goalIcon = nil, statusLbl = nil, farmPanel = nil, methodHeader = nil, methodBody = nil,
	methodBtns = {}, setAnchorBtn = nil, sliderTrack = nil, sliderFill = nil, speedHeader = nil,
	tpTrack = nil, tpFill = nil, tpHeader = nil, floatingShootBtn = nil,
	tabs = {}, switches = {}, dragBlocks = {}, clickSound = nil,
}

local function playClick()
	if ST.closed or not UI.clickSound then return end
	pcall(function()
		if not UI.clickSound.Parent then UI.clickSound.Parent = UI.gui end
		UI.clickSound.TimePosition = 0
		UI.clickSound:Play()
	end)
end

local function setStatus(txt)
	if not ST.closed and UI.statusLbl and UI.statusLbl.Parent then UI.statusLbl.Text = txt end
end

local function setSw(key, on)
	local s = UI.switches[key]
	if not s then return end
	s.btn.BackgroundColor3 = on and CFG.SwitchOn or CFG.SwitchOff
	TweenService:Create(s.knob, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = on and CFG.KnobOn or CFG.KnobOff,
	}):Play()
end

local function isAliveChar(c)
	if not c or not c.Parent or c:GetAttribute("Dead") == true then return false end
	local h = c:FindFirstChildOfClass("Humanoid")
	if not h or h.Health <= 0 or h:GetState() == Enum.HumanoidStateType.Dead then return false end
	return (c:FindFirstChild("HumanoidRootPart") or c:FindFirstChild("UpperTorso") or c:FindFirstChild("Torso")) ~= nil
end

local function isBagStrictlyFull()
	return type(ST.bagMax) == "number" and ST.bagMax > 0 and ST.bagCoins >= ST.bagMax
end

local function isBagFull()
	return ST.fullBagAction or isBagStrictlyFull()
end

local function setBagCount(amount, maxAmount)
	local m = tonumber(maxAmount)
	if m and m > 0 then ST.bagMax = m end
	ST.bagCoins = math.max(0, tonumber(amount) or 0)
	UI.bagLbl.Text = (ST.bagMax and ST.bagMax > 0) and (tostring(ST.bagCoins) .. "/" .. tostring(ST.bagMax)) or tostring(ST.bagCoins)
	if ST.bagMax and ST.bagMax > 0 and ST.bagCoins < ST.bagMax and UI.bagCaption.Text == "FULL!" then
		UI.bagCaption.Text = "В сумке"
	end
end

local function normalizeRoleName(raw)
	if type(raw) ~= "string" or raw == "" then return nil end
	local low = string.lower(raw)
	if low:find("murder", 1, true) or low == "killer" then return "Murderer" end
	if low:find("sheriff", 1, true) then return "Sheriff" end
	if low:find("hero", 1, true) then return "Hero" end
	if low:find("innocent", 1, true) then return "Innocent" end
	return nil
end

local function upsertRoleCache(key, entry)
	if type(entry) ~= "table" then return end
	local plr = (typeof(key) == "Instance" and key:IsA("Player") and key)
		or (typeof(entry.Player) == "Instance" and entry.Player:IsA("Player") and entry.Player)
		or (type(entry.PlayerName) == "string" and Players:FindFirstChild(entry.PlayerName))
		or (type(key) == "string" and Players:FindFirstChild(key))
	local name = (plr and plr.Name)
		or (type(entry.PlayerName) == "string" and entry.PlayerName)
		or (type(key) == "string" and key)
	if not name or name == "" then return end

	local prev = ST.roles[name]
	local role = normalizeRoleName(entry.Role or entry.role or entry.PlayerRole) or (prev and prev.Role) or ""
	local dead = (entry.Dead == true or entry.IsDead == true or entry.Eliminated == true)
	if entry.Dead == nil and entry.IsDead == nil and entry.Eliminated == nil and prev then
		dead = prev.Dead == true
	end
	ST.roles[name] = { Role = role, Dead = dead, updatedAt = os.clock() }
	if role ~= "" and not dead then ST.hasRoleData = true end
end

local function syncRolesFromRemotesNoWeapon()
	for _, root in ipairs({ GameplayRemotes, Remotes }) do
		if root then
			for _, rem in ipairs(root:GetDescendants()) do
				if rem:IsA("RemoteEvent") and not ST.roleHooked[rem] then
					ST.roleHooked[rem] = true
					local n = string.lower(rem.Name)
					if n:find("role", 1, true) or n:find("playerdata", 1, true) or n:find("round", 1, true) or n:find("sync", 1, true) then
						rem.OnClientEvent:Connect(function(a, b)
							if type(a) == "table" then
								if a.Role ~= nil or a.role ~= nil or a.Dead ~= nil or a.PlayerName ~= nil then
									upsertRoleCache(a.PlayerName or a.Name or a.UserId, a)
								else
									for k, v in pairs(a) do
										if type(v) == "table" then upsertRoleCache(k, v)
										elseif type(v) == "string" then upsertRoleCache(k, { Role = v, Dead = false }) end
									end
								end
							elseif type(b) == "table" then
								upsertRoleCache(a, b)
							elseif type(a) == "string" and type(b) == "string" and a == LP.Name then
								upsertRoleCache(a, { Role = b, Dead = false })
							end
						end)
					end
				end
			end
		end
	end
end

local function resolvePlayerRoleNoWeapon(plr)
	if not plr or plr == LP then return nil end
	local e = ST.roles[plr.Name]
	if e and e.Dead then return nil end
	if plr:GetAttribute("Dead") == true then return nil end
	return normalizeRoleName(plr:GetAttribute("Role")) or (e and normalizeRoleName(e.Role)) or nil
end

-- === Build GUI ===
do
	local sg = Instance.new("ScreenGui")
	sg.Name = "Christmas2026_TokenHUD"
	sg.AutoLocalize = false; sg.ResetOnSpawn = false; sg.IgnoreGuiInset = true
	sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling; sg.Parent = PlayerGui
	UI.gui = sg

	local snd = Instance.new("Sound")
	snd.Name = "UI_Click"; snd.SoundId = CFG.SoundClick; snd.Volume = 0.35; snd.Parent = SoundService
	UI.clickSound = snd

	local th = Instance.new("Frame")
	th.Name = "CoinToastHolder"; th.AnchorPoint = Vector2.new(0.5, 0); th.Position = UDim2.new(0.5, 0, 0.08, 0)
	th.Size = UDim2.new(0, 150, 0, 220); th.BackgroundTransparency = 1; th.ZIndex = 20; th.Parent = sg
	local tl = Instance.new("UIListLayout")
	tl.HorizontalAlignment = Enum.HorizontalAlignment.Center; tl.Padding = UDim.new(0, 6); tl.Parent = th
	UI.toastHolder = th

	local win = Instance.new("Frame")
	win.Name = "Window"; win.Size = UDim2.fromScale(0.56, 0.56); win.AnchorPoint = Vector2.new(0.5, 0.5)
	win.Position = UDim2.new(0.5, 0, 0.42, 0); win.BackgroundColor3 = Color3.new(1, 1, 1)
	win.BorderSizePixel = 0; win.ClipsDescendants = true; win.Active = true; win.Parent = sg
	UI.win = win
	UI.scale = Instance.new("UIScale", win); UI.scale.Scale = 0.85
	Instance.new("UICorner", win).CornerRadius = UDim.new(0, 12)
	local aspect = Instance.new("UIAspectRatioConstraint", win); aspect.AspectRatio = 1.65; aspect.DominantAxis = Enum.DominantAxis.Width
	local sc = Instance.new("UISizeConstraint", win); sc.MinSize = Vector2.new(540, 340); sc.MaxSize = Vector2.new(860, 560)
	local grad = Instance.new("UIGradient", win); grad.Rotation = 90
	grad.Color = ColorSequence.new(Color3.fromRGB(210, 238, 255), Color3.fromRGB(95, 165, 205))
	local stroke = Instance.new("UIStroke", win); stroke.Color = Color3.fromRGB(48, 76, 108); stroke.Thickness = 2.5

	local sideScale = 0.13
	local sidebar = Instance.new("Frame")
	sidebar.Name = "TabSidebar"; sidebar.Position = UDim2.fromScale(0.02, 0.15); sidebar.Size = UDim2.fromScale(sideScale, 0.80)
	sidebar.BackgroundColor3 = CFG.BarColor; sidebar.BackgroundTransparency = 0.15; sidebar.BorderSizePixel = 0; sidebar.ZIndex = 4; sidebar.Parent = win
	Instance.new("UICorner", sidebar).CornerRadius = UDim.new(0, 12)
	local sSt = Instance.new("UIStroke", sidebar); sSt.Color = Color3.fromRGB(48, 76, 108); sSt.Thickness = 1.8
	local sPad = Instance.new("UIPadding", sidebar); sPad.PaddingTop = UDim.new(0, 8); sPad.PaddingBottom = UDim.new(0, 8); sPad.PaddingLeft = UDim.new(0, 6); sPad.PaddingRight = UDim.new(0, 6)
	local sList = Instance.new("UIListLayout", sidebar); sList.HorizontalAlignment = Enum.HorizontalAlignment.Center; sList.SortOrder = Enum.SortOrder.LayoutOrder; sList.Padding = UDim.new(0, 8)

	local pagePos = UDim2.fromScale(sideScale + 0.035, 0)
	local pageSize = UDim2.fromScale(1 - (sideScale + 0.035), 1)
	local function addTab(name, label, order)
		local btn = Instance.new("TextButton")
		btn.Name = "Tab" .. name; btn.LayoutOrder = order; btn.Size = UDim2.new(1, 0, 0, 38)
		btn.BackgroundColor3 = CFG.SwitchOff; btn.Text = label; btn.AutoLocalize = false; btn.Font = Enum.Font.GothamBold
		btn.TextColor3 = Color3.new(1, 1, 1); btn.TextScaled = true; btn.AutoButtonColor = false; btn.BorderSizePixel = 0; btn.ZIndex = 5; btn.Parent = sidebar
		Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 10)
		local st = Instance.new("UIStroke", btn); st.Color = Color3.fromRGB(36, 56, 78); st.Thickness = 1.5
		local page = Instance.new("Frame")
		page.Name = name .. "Tab"; page.Position = pagePos; page.Size = pageSize; page.BackgroundTransparency = 1
		page.BorderSizePixel = 0; page.Visible = false; page.ZIndex = 3; page.Parent = win
		UI.tabs[name] = { btn = btn, page = page }
		UI.dragBlocks[btn] = true
		btn.Activated:Connect(function()
			for k, t in pairs(UI.tabs) do
				local on = (k == name)
				t.page.Visible = on
				t.btn.BackgroundColor3 = on and Color3.fromRGB(64, 112, 152) or CFG.SwitchOff
			end
			playClick()
		end)
		return page
	end

	local farmTab = addTab("Farm", "Farm", 1)
	local espTab = addTab("ESP", "ESP", 2)
	local protTab = addTab("Protection", "Protection", 3)
	addTab("Fling", "Fling", 4)
	local sheriffTab = addTab("Sheriff", "Sheriff", 5)

	local function makeTopBtn(name, txt, pos, bg)
		local b = Instance.new("TextButton")
		b.Name = name; b.Size = UDim2.fromScale(0.065, 0.105); b.Position = pos; b.BackgroundColor3 = bg
		b.Text = txt; b.AutoLocalize = false; b.Font = Enum.Font.GothamBold; b.TextColor3 = Color3.new(1, 1, 1)
		b.TextScaled = true; b.BorderSizePixel = 0; b.ZIndex = 5; b.Parent = win
		Instance.new("UICorner", b).CornerRadius = UDim.new(0, 12)
		local st = Instance.new("UIStroke", b); st.Color = Color3.fromRGB(36, 56, 78); st.Thickness = 2
		UI.dragBlocks[b] = true
		return b
	end
	local minBtn = makeTopBtn("Minimize", "-", UDim2.fromScale(0.835, 0.03), CFG.BarColor)
	local closeBtn = makeTopBtn("Close", "X", UDim2.fromScale(0.912, 0.03), Color3.fromRGB(200, 50, 55))

	local title = Instance.new("TextLabel")
	title.Size = UDim2.fromScale(0.45, 0.10); title.Position = UDim2.fromScale(0.28, 0.03); title.BackgroundTransparency = 1
	title.Text = "Рождество Hub"; title.AutoLocalize = false; title.Font = Enum.Font.GothamBold; title.TextScaled = true
	title.TextColor3 = Color3.new(1, 1, 1); title.ZIndex = 4; title.Parent = win
	Instance.new("UIStroke", title).Thickness = 2

	-- Tokens
	local tok = Instance.new("Frame")
	tok.Name = "Tokens"; tok.Position = UDim2.fromScale(0.02, 0.15); tok.Size = UDim2.fromScale(0.63, 0.12)
	tok.BackgroundColor3 = CFG.BarColor; tok.BackgroundTransparency = 0.12; tok.BorderSizePixel = 0; tok.ZIndex = 4; tok.Parent = farmTab
	Instance.new("UICorner", tok).CornerRadius = UDim.new(1, 0)
	local tSt = Instance.new("UIStroke", tok); tSt.Color = Color3.fromRGB(48, 76, 108); tSt.Thickness = 1.8
	local tIcon = Instance.new("ImageLabel"); tIcon.Size = UDim2.fromScale(0.12, 0.85); tIcon.Position = UDim2.fromScale(0.03, 0.075); tIcon.BackgroundTransparency = 1; tIcon.ScaleType = Enum.ScaleType.Fit; tIcon.Parent = tok
	local tLbl = Instance.new("TextLabel"); tLbl.Size = UDim2.fromScale(0.8, 0.9); tLbl.Position = UDim2.fromScale(0.17, 0.05); tLbl.BackgroundTransparency = 1; tLbl.Font = Enum.Font.GothamBold; tLbl.TextColor3 = Color3.new(1, 1, 1); tLbl.TextScaled = true; tLbl.TextXAlignment = Enum.TextXAlignment.Left; tLbl.Text = "0"; tLbl.AutoLocalize = false; tLbl.Parent = tok
	Instance.new("UIStroke", tLbl).Thickness = 2
	UI.balanceLbl, UI.tokenIcon = tLbl, tIcon

	-- Bag
	local bag = Instance.new("Frame")
	bag.Name = "BagCounter"; bag.Position = UDim2.fromScale(0.02, 0.29); bag.Size = UDim2.fromScale(0.63, 0.13)
	bag.BackgroundColor3 = CFG.BarColor; bag.BackgroundTransparency = 0.12; bag.BorderSizePixel = 0; bag.ZIndex = 4; bag.Parent = farmTab
	Instance.new("UICorner", bag).CornerRadius = UDim.new(0, 12)
	local bSt = Instance.new("UIStroke", bag); bSt.Color = Color3.fromRGB(48, 76, 108); bSt.Thickness = 1.8
	local bCap = Instance.new("TextLabel"); bCap.Size = UDim2.fromScale(0.42, 0.85); bCap.Position = UDim2.fromScale(0.03, 0.075); bCap.BackgroundTransparency = 1; bCap.Text = "В сумке"; bCap.AutoLocalize = false; bCap.Font = Enum.Font.GothamBold; bCap.TextScaled = true; bCap.TextXAlignment = Enum.TextXAlignment.Left; bCap.TextColor3 = Color3.new(1, 1, 1); bCap.ZIndex = 5; bCap.Parent = bag
	Instance.new("UIStroke", bCap).Thickness = 2
	local bGrp = Instance.new("Frame"); bGrp.Size = UDim2.fromScale(0.51, 0.8); bGrp.Position = UDim2.fromScale(0.46, 0.1); bGrp.BackgroundTransparency = 1; bGrp.ZIndex = 5; bGrp.Parent = bag
	local bLay = Instance.new("UIListLayout", bGrp); bLay.FillDirection = Enum.FillDirection.Horizontal; bLay.HorizontalAlignment = Enum.HorizontalAlignment.Right; bLay.VerticalAlignment = Enum.VerticalAlignment.Center; bLay.Padding = UDim.new(0, 6)
	local bLbl = Instance.new("TextLabel"); bLbl.Size = UDim2.fromScale(0.72, 1); bLbl.BackgroundTransparency = 1; bLbl.Text = "0"; bLbl.AutoLocalize = false; bLbl.Font = Enum.Font.GothamBold; bLbl.TextScaled = true; bLbl.TextXAlignment = Enum.TextXAlignment.Right; bLbl.TextColor3 = Color3.new(1, 1, 1); bLbl.ZIndex = 6; bLbl.Parent = bGrp
	Instance.new("UIStroke", bLbl).Thickness = 2
	local bIcon = Instance.new("ImageLabel"); bIcon.Size = UDim2.fromScale(0.22, 0.85); bIcon.BackgroundTransparency = 1; bIcon.ScaleType = Enum.ScaleType.Fit; bIcon.ZIndex = 6; bIcon.Parent = bGrp
	UI.bagLbl, UI.bagCaption, UI.bagIcon = bLbl, bCap, bIcon

	-- Farm panel
	local fp = Instance.new("ScrollingFrame")
	fp.Name = "AutoFarmPanel"; fp.Position = UDim2.fromScale(0.02, 0.44); fp.Size = UDim2.fromScale(0.63, 0.51)
	fp.BackgroundColor3 = CFG.BarColor; fp.BackgroundTransparency = 0.12; fp.BorderSizePixel = 0; fp.ScrollBarThickness = 4
	fp.CanvasSize = UDim2.new(0, 0, 0, 0); fp.AutomaticCanvasSize = Enum.AutomaticSize.Y; fp.ScrollingDirection = Enum.ScrollingDirection.Y; fp.ZIndex = 4; fp.Parent = farmTab
	Instance.new("UICorner", fp).CornerRadius = UDim.new(0, 12)
	local fSt = Instance.new("UIStroke", fp); fSt.Color = Color3.fromRGB(48, 76, 108); fSt.Thickness = 1.8
	local fPad = Instance.new("UIPadding", fp); fPad.PaddingTop = UDim.new(0, 8); fPad.PaddingBottom = UDim.new(0, 8)
	local fList = Instance.new("UIListLayout", fp); fList.HorizontalAlignment = Enum.HorizontalAlignment.Center; fList.SortOrder = Enum.SortOrder.LayoutOrder; fList.Padding = UDim.new(0, 6)
	UI.farmPanel = fp; UI.dragBlocks[fp] = true

	local function makeSwitch(parent, key, label, order, on)
		local row = Instance.new("Frame"); row.Name = key .. "Row"; row.LayoutOrder = order; row.Size = UDim2.new(1, -16, 0, 32); row.BackgroundTransparency = 1; row.ZIndex = 5; row.Parent = parent
		local lbl = Instance.new("TextLabel"); lbl.Size = UDim2.new(1, -64, 1, 0); lbl.BackgroundTransparency = 1; lbl.Text = label; lbl.AutoLocalize = false; lbl.Font = Enum.Font.GothamBold; lbl.TextColor3 = Color3.new(1, 1, 1); lbl.TextScaled = true; lbl.TextXAlignment = Enum.TextXAlignment.Left; lbl.ZIndex = 5; lbl.Parent = row
		Instance.new("UIStroke", lbl).Thickness = 1.5
		local sw = Instance.new("TextButton"); sw.Name = key .. "Switch"; sw.Size = UDim2.new(0, 50, 0, 24); sw.Position = UDim2.new(1, -50, 0.5, -12); sw.BackgroundColor3 = on and CFG.SwitchOn or CFG.SwitchOff; sw.Text = ""; sw.AutoLocalize = false; sw.AutoButtonColor = false; sw.BorderSizePixel = 0; sw.ZIndex = 5; sw.Parent = row
		Instance.new("UICorner", sw).CornerRadius = UDim.new(0, 12)
		local st = Instance.new("UIStroke", sw); st.Color = Color3.fromRGB(48, 76, 108); st.Thickness = 1.5
		local knob = Instance.new("Frame"); knob.Size = UDim2.new(0, 18, 0, 18); knob.Position = on and CFG.KnobOn or CFG.KnobOff; knob.BackgroundColor3 = Color3.new(1, 1, 1); knob.BorderSizePixel = 0; knob.ZIndex = 6; knob.Parent = sw
		Instance.new("UICorner", knob).CornerRadius = UDim.new(0, 9)
		UI.switches[key] = { btn = sw, knob = knob }
		UI.dragBlocks[sw] = true
		return sw
	end

	local function styleBtn(btn, bg)
		btn.Font = Enum.Font.GothamBold; btn.BackgroundColor3 = bg; btn.AutoLocalize = false; btn.TextColor3 = Color3.new(1, 1, 1); btn.TextScaled = true; btn.BorderSizePixel = 0
		Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 10)
		local st = Instance.new("UIStroke", btn); st.Color = Color3.fromRGB(36, 56, 78); st.Thickness = 1.5
	end

	makeSwitch(fp, "AutoFarm", "Auto Farm", 1, false)
	local sh = Instance.new("TextLabel"); sh.LayoutOrder = 2; sh.Size = UDim2.new(1, -16, 0, 22); sh.BackgroundTransparency = 1; sh.Text = ("Farm Speed: %d studs/s"):format(ST.farmSpeed); sh.AutoLocalize = false; sh.Font = Enum.Font.GothamBold; sh.TextColor3 = Color3.new(1, 1, 1); sh.TextScaled = true; sh.TextXAlignment = Enum.TextXAlignment.Left; sh.ZIndex = 5; sh.Parent = fp
	Instance.new("UIStroke", sh).Thickness = 1.5; UI.speedHeader = sh
	local stTrack = Instance.new("Frame"); stTrack.LayoutOrder = 3; stTrack.Size = UDim2.new(1, -18, 0, 22); stTrack.BackgroundColor3 = Color3.fromRGB(54, 82, 110); stTrack.BorderSizePixel = 0; stTrack.Active = true; stTrack.ZIndex = 5; stTrack.Parent = fp
	Instance.new("UICorner", stTrack).CornerRadius = UDim.new(0, 8)
	local stFill = Instance.new("Frame"); stFill.Size = UDim2.new((ST.farmSpeed - CFG.FarmSpeedMin) / (CFG.FarmSpeedMax - CFG.FarmSpeedMin), 0, 1, 0); stFill.BackgroundColor3 = Color3.fromRGB(130, 206, 255); stFill.BorderSizePixel = 0; stFill.ZIndex = 6; stFill.Parent = stTrack
	Instance.new("UICorner", stFill).CornerRadius = UDim.new(0, 8)
	UI.sliderTrack, UI.sliderFill, UI.dragBlocks[stTrack] = stTrack, stFill, true

	makeSwitch(fp, "AvoidMurderer", "Avoid Murderer", 4, true)
	local stLbl = Instance.new("TextLabel"); stLbl.LayoutOrder = 5; stLbl.Size = UDim2.new(1, -16, 0, 30); stLbl.BackgroundTransparency = 1; stLbl.Text = "Status: Idle"; stLbl.AutoLocalize = false; stLbl.Font = Enum.Font.GothamBold; stLbl.TextColor3 = Color3.fromRGB(235, 248, 255); stLbl.TextScaled = true; stLbl.TextXAlignment = Enum.TextXAlignment.Left; stLbl.ZIndex = 5; stLbl.Parent = fp
	Instance.new("UIStroke", stLbl).Thickness = 1.5; UI.statusLbl = stLbl

	makeSwitch(fp, "ShootMurderer", "Shoot Murderer (bag full)", 6, false)
	makeSwitch(fp, "KillAll", "Kill All (bag full)", 7, false)

	local mh = Instance.new("TextButton"); mh.LayoutOrder = 8; mh.Size = UDim2.new(1, -16, 0, 30); mh.Text = "Farm method: Fast  [+]"; mh.ZIndex = 5; mh.Parent = fp
	styleBtn(mh, Color3.fromRGB(64, 112, 152)); UI.methodHeader = mh; UI.dragBlocks[mh] = true

	local mb = Instance.new("Frame"); mb.LayoutOrder = 9; mb.Size = UDim2.new(1, -16, 0, 200); mb.BackgroundTransparency = 1; mb.Visible = false; mb.ZIndex = 5; mb.Parent = fp
	UI.methodBody = mb
	local mLabels = { Fast = "Fast (normal)", Teleport = "Teleport (void head-touch)", Underground = "Underground" }
	for i, name in ipairs({ "Fast", "Teleport", "Underground" }) do
		local b = Instance.new("TextButton"); b.Position = UDim2.new(0, 0, 0, (i - 1) * 34); b.Size = UDim2.new(1, 0, 0, 30); b.Text = mLabels[name]; b.ZIndex = 6; b.Parent = mb
		styleBtn(b, name == "Fast" and CFG.SwitchOn or CFG.SwitchOff)
		UI.methodBtns[name] = b; UI.dragBlocks[b] = true
	end
	local ancBtn = Instance.new("TextButton"); ancBtn.Position = UDim2.new(0, 0, 0, 102); ancBtn.Size = UDim2.new(1, 0, 0, 30); ancBtn.Text = "Reset Void Anchor"; ancBtn.ZIndex = 6; ancBtn.Parent = mb
	styleBtn(ancBtn, Color3.fromRGB(78, 118, 156)); UI.setAnchorBtn = ancBtn; UI.dragBlocks[ancBtn] = true

	local tph = Instance.new("TextLabel"); tph.Position = UDim2.new(0, 0, 0, 138); tph.Size = UDim2.new(1, 0, 0, 22); tph.BackgroundTransparency = 1; tph.Text = ("Teleport Cooldown: %.1f s"):format(ST.teleportCooldown); tph.AutoLocalize = false; tph.Font = Enum.Font.GothamBold; tph.TextColor3 = Color3.new(1, 1, 1); tph.TextScaled = true; tph.TextXAlignment = Enum.TextXAlignment.Left; tph.ZIndex = 6; tph.Parent = mb
	Instance.new("UIStroke", tph).Thickness = 1.5; UI.tpHeader = tph
	local tpTrack = Instance.new("Frame"); tpTrack.Position = UDim2.new(0, 0, 0, 164); tpTrack.Size = UDim2.new(1, -4, 0, 22); tpTrack.BackgroundColor3 = Color3.fromRGB(54, 82, 110); tpTrack.BorderSizePixel = 0; tpTrack.Active = true; tpTrack.ZIndex = 6; tpTrack.Parent = mb
	Instance.new("UICorner", tpTrack).CornerRadius = UDim.new(0, 8)
	local tpFill = Instance.new("Frame"); tpFill.Size = UDim2.new((ST.teleportCooldown - CFG.TeleportCooldownMin) / (CFG.TeleportCooldownMax - CFG.TeleportCooldownMin), 0, 1, 0); tpFill.BackgroundColor3 = Color3.fromRGB(130, 206, 255); tpFill.BorderSizePixel = 0; tpFill.ZIndex = 7; tpFill.Parent = tpTrack
	Instance.new("UICorner", tpFill).CornerRadius = UDim.new(0, 8)
	UI.tpTrack, UI.tpFill, UI.dragBlocks[tpTrack] = tpTrack, tpFill, true

	makeSwitch(fp, "AutoPickGun", "Auto Pick Gun", 10, false)

	-- Right showcase
	local sp = Instance.new("Frame"); sp.Size = UDim2.fromScale(0.31, 0.80); sp.Position = UDim2.fromScale(0.67, 0.15); sp.BackgroundColor3 = CFG.BarColor; sp.BackgroundTransparency = 0.12; sp.BorderSizePixel = 0; sp.ZIndex = 4; sp.Parent = farmTab
	Instance.new("UICorner", sp).CornerRadius = UDim.new(0, 12); Instance.new("UIStroke", sp).Color = Color3.fromRGB(48, 76, 108)
	local sTitle = Instance.new("TextLabel"); sTitle.Size = UDim2.fromScale(0.9, 0.1); sTitle.Position = UDim2.fromScale(0.05, 0.03); sTitle.BackgroundTransparency = 1; sTitle.Text = "Gingerspray"; sTitle.AutoLocalize = false; sTitle.Font = Enum.Font.GothamBold; sTitle.TextColor3 = Color3.new(1, 1, 1); sTitle.TextScaled = true; sTitle.ZIndex = 5; sTitle.Parent = sp
	Instance.new("UIStroke", sTitle).Thickness = 2
	local sImg = Instance.new("ImageLabel"); sImg.Size = UDim2.fromScale(0.76, 0.54); sImg.Position = UDim2.fromScale(0.12, 0.16); sImg.BackgroundColor3 = Color3.fromRGB(82, 114, 146); sImg.BackgroundTransparency = 0.25; sImg.Image = CFG.GingersprayImage; sImg.ScaleType = Enum.ScaleType.Fit; sImg.ZIndex = 5; sImg.Parent = sp
	Instance.new("UICorner", sImg).CornerRadius = UDim.new(0, 12)
	local gr = Instance.new("Frame"); gr.Size = UDim2.fromScale(0.9, 0.16); gr.Position = UDim2.fromScale(0.05, 0.78); gr.BackgroundColor3 = Color3.fromRGB(82, 114, 146); gr.BackgroundTransparency = 0.25; gr.BorderSizePixel = 0; gr.ZIndex = 5; gr.Parent = sp
	Instance.new("UICorner", gr).CornerRadius = UDim.new(0, 10)
	local gt = Instance.new("TextLabel"); gt.Size = UDim2.fromScale(0.76, 0.85); gt.Position = UDim2.fromScale(0.04, 0.075); gt.BackgroundTransparency = 1; gt.Text = tostring(CFG.TargetCoins) .. "/0"; gt.AutoLocalize = false; gt.Font = Enum.Font.GothamBold; gt.TextColor3 = Color3.new(1, 1, 1); gt.TextScaled = true; gt.TextXAlignment = Enum.TextXAlignment.Right; gt.ZIndex = 6; gt.Parent = gr
	Instance.new("UIStroke", gt).Thickness = 1.5; UI.goalLbl = gt
	local gi = Instance.new("ImageLabel"); gi.Size = UDim2.fromScale(0.16, 0.75); gi.Position = UDim2.fromScale(0.82, 0.125); gi.BackgroundTransparency = 1; gi.Image = CFG.FallbackSnowTokenIcon; gi.ScaleType = Enum.ScaleType.Fit; gi.ZIndex = 6; gi.Parent = gr; UI.goalIcon = gi

	-- ESP tab
	local ep = Instance.new("Frame"); ep.Position = UDim2.fromScale(0.02, 0.15); ep.Size = UDim2.fromScale(0.96, 0.80); ep.BackgroundColor3 = CFG.BarColor; ep.BackgroundTransparency = 0.12; ep.BorderSizePixel = 0; ep.ZIndex = 4; ep.Parent = espTab
	Instance.new("UICorner", ep).CornerRadius = UDim.new(0, 12); Instance.new("UIStroke", ep).Color = Color3.fromRGB(48, 76, 108)
	local ePad = Instance.new("UIPadding", ep); ePad.PaddingTop = UDim.new(0, 12); ePad.PaddingBottom = UDim.new(0, 12); ePad.PaddingLeft = UDim.new(0, 12); ePad.PaddingRight = UDim.new(0, 12)
	local eList = Instance.new("UIListLayout", ep); eList.HorizontalAlignment = Enum.HorizontalAlignment.Center; eList.SortOrder = Enum.SortOrder.LayoutOrder; eList.Padding = UDim.new(0, 10)
	local eTitle = Instance.new("TextLabel"); eTitle.LayoutOrder = 1; eTitle.Size = UDim2.new(1, 0, 0, 32); eTitle.BackgroundTransparency = 1; eTitle.Text = "ESP Settings"; eTitle.AutoLocalize = false; eTitle.Font = Enum.Font.GothamBold; eTitle.TextColor3 = Color3.new(1, 1, 1); eTitle.TextScaled = true; eTitle.TextXAlignment = Enum.TextXAlignment.Left; eTitle.ZIndex = 5; eTitle.Parent = ep
	Instance.new("UIStroke", eTitle).Thickness = 2; UI.dragBlocks[ep] = true
	makeSwitch(ep, "EspSnowToken", "Snow Token ESP", 2, false)
	makeSwitch(ep, "CoinTracerESP", "Tracer ESP", 3, false)
	makeSwitch(ep, "EspMurderer", "Esp Murderer", 4, false)
	makeSwitch(ep, "EspSheriff", "Esp Sheriff", 5, false)
	makeSwitch(ep, "EspHero", "Esp Hero", 6, false)
	makeSwitch(ep, "EspInnocent", "Esp Innocent", 7, false)

	-- Protection tab
	local pp = Instance.new("Frame"); pp.Position = UDim2.fromScale(0.02, 0.15); pp.Size = UDim2.fromScale(0.96, 0.80); pp.BackgroundColor3 = CFG.BarColor; pp.BackgroundTransparency = 0.12; pp.BorderSizePixel = 0; pp.ZIndex = 4; pp.Parent = protTab
	Instance.new("UICorner", pp).CornerRadius = UDim.new(0, 12); Instance.new("UIStroke", pp).Color = Color3.fromRGB(48, 76, 108)
	local pPad = Instance.new("UIPadding", pp); pPad.PaddingTop = UDim.new(0, 12); pPad.PaddingBottom = UDim.new(0, 12); pPad.PaddingLeft = UDim.new(0, 12); pPad.PaddingRight = UDim.new(0, 12)
	local pList = Instance.new("UIListLayout", pp); pList.HorizontalAlignment = Enum.HorizontalAlignment.Center; pList.SortOrder = Enum.SortOrder.LayoutOrder; pList.Padding = UDim.new(0, 10)
	local pTitle = Instance.new("TextLabel"); pTitle.LayoutOrder = 1; pTitle.Size = UDim2.new(1, 0, 0, 32); pTitle.BackgroundTransparency = 1; pTitle.Text = "Protection Settings"; pTitle.AutoLocalize = false; pTitle.Font = Enum.Font.GothamBold; pTitle.TextColor3 = Color3.new(1, 1, 1); pTitle.TextScaled = true; pTitle.TextXAlignment = Enum.TextXAlignment.Left; pTitle.ZIndex = 5; pTitle.Parent = pp
	Instance.new("UIStroke", pTitle).Thickness = 2; UI.dragBlocks[pp] = true
	makeSwitch(pp, "AntiFling", "Anti-Fling", 2, true)

	-- Sheriff tab: Aimbot + Shoot Murderer toggle
	local shPanel = Instance.new("Frame"); shPanel.Position = UDim2.fromScale(0.02, 0.15); shPanel.Size = UDim2.fromScale(0.96, 0.36); shPanel.BackgroundColor3 = CFG.BarColor; shPanel.BackgroundTransparency = 0.12; shPanel.BorderSizePixel = 0; shPanel.ZIndex = 4; shPanel.Parent = sheriffTab
	Instance.new("UICorner", shPanel).CornerRadius = UDim.new(0, 12); Instance.new("UIStroke", shPanel).Color = Color3.fromRGB(48, 76, 108)
	local shPad = Instance.new("UIPadding", shPanel); shPad.PaddingTop = UDim.new(0, 10); shPad.PaddingBottom = UDim.new(0, 10); shPad.PaddingLeft = UDim.new(0, 12); shPad.PaddingRight = UDim.new(0, 12)
	local shList = Instance.new("UIListLayout", shPanel); shList.SortOrder = Enum.SortOrder.LayoutOrder; shList.Padding = UDim.new(0, 10)
	UI.dragBlocks[shPanel] = true
	makeSwitch(shPanel, "SheriffAimbot", "Aimbot", 1, false)
	makeSwitch(shPanel, "SheriffShootToggle", "Shoot Murderer", 2, false)

	local pill = Instance.new("TextButton"); pill.Name = "MiniPill"; pill.AnchorPoint = Vector2.new(0.5, 0.5); pill.Size = UDim2.fromOffset(220, 42); pill.Position = UDim2.fromScale(0.5, 0.15); pill.BackgroundColor3 = Color3.fromRGB(95, 165, 205); pill.Text = "Рождество Hub"; pill.AutoLocalize = false; pill.Font = Enum.Font.GothamBold; pill.TextColor3 = Color3.new(1, 1, 1); pill.TextScaled = true; pill.BorderSizePixel = 0; pill.Visible = false; pill.Active = true; pill.ZIndex = 12; pill.Parent = sg
	Instance.new("UICorner", pill).CornerRadius = UDim.new(0, 21); Instance.new("UIStroke", pill).Color = Color3.fromRGB(48, 76, 108)
	UI.pill = pill

	UI.tabs.Farm.page.Visible = true
	UI.tabs.Farm.btn.BackgroundColor3 = Color3.fromRGB(64, 112, 152)

	-- Icons & labels
	local function updateIcons()
		local ok, info = pcall(function() return ItemService and ItemService:GetDisplayInfo(CurrencyName, "Materials") end)
		local img = (ok and info and info.Image) or (DatabaseSync and DatabaseSync.Materials and DatabaseSync.Materials[CurrencyName] and DatabaseSync.Materials[CurrencyName].Image) or CFG.FallbackSnowTokenIcon
		UI.tokenIcon.Image, UI.bagIcon.Image, UI.goalIcon.Image = img, img, img
	end
	local function updateLabels()
		local owned = (ProfileData and ProfileData.Materials and ProfileData.Materials.Owned and ProfileData.Materials.Owned[CurrencyName]) or 0
		UI.balanceLbl.Text = tostring(owned)
		local ls = LP:FindFirstChild("leaderstats")
		local total = owned
		if ls then
			for _, n in ipairs({ "SnowTokens", "Snow Token", "SnowToken", "Tokens", "Coins" }) do
				local s = ls:FindFirstChild(n)
				if s and (s:IsA("IntValue") or s:IsA("NumberValue")) then total = math.max(0, tonumber(s.Value) or 0); break end
			end
		end
		UI.goalLbl.Text = ("%d/%d"):format(CFG.TargetCoins, math.floor(total))
		UI.pill.Text = ("Рождество Hub  •  %d"):format(math.floor(total))
	end
	updateIcons(); updateLabels()

	-- Helpers
	local function isValidCC(inst) return inst and inst.Parent and inst.Name == "CoinContainer" and inst:IsDescendantOf(workspace) end
	local function setAnchored(char, on)
		if not char then return end
		if on then
			for _, d in ipairs(char:GetDescendants()) do
				if d:IsA("BasePart") then
					if CC.savedAnchored[d] == nil then CC.savedAnchored[d] = d.Anchored end
					d.Anchored = true; d.AssemblyLinearVelocity = Vector3.zero; d.AssemblyAngularVelocity = Vector3.zero
				end
			end
		else
			for p, prev in pairs(CC.savedAnchored) do
				if typeof(p) == "Instance" and p:IsA("BasePart") and p.Parent then pcall(function() p.Anchored = prev; p.AssemblyLinearVelocity = Vector3.zero end) end
			end
			table.clear(CC.savedAnchored)
		end
	end
	local function setNoclip(char, on)
		if not char then return end
		if on then
			for _, d in ipairs(char:GetDescendants()) do
				if d:IsA("BasePart") then
					if CC.noclipSnap[d] == nil then CC.noclipSnap[d] = d.CanCollide end
					d.CanCollide = false
				end
			end
			CC.noclipActive = true
		elseif CC.noclipActive then
			for p, prev in pairs(CC.noclipSnap) do
				if typeof(p) == "Instance" and p:IsA("BasePart") and p.Parent then
					pcall(function() p.CanCollide = prev end)
				end
			end
			table.clear(CC.noclipSnap)
			CC.noclipActive = false
		end
	end
	local function cleanupFlight(char)
		if CC.descConn then CC.descConn:Disconnect(); CC.descConn = nil end
		if CC.noclipConn then CC.noclipConn:Disconnect(); CC.noclipConn = nil end
		setNoclip(char, false)
		table.clear(CC.noclipParts)
		if CC.lv then pcall(function() CC.lv:Destroy() end); CC.lv = nil end
		if CC.ao then pcall(function() CC.ao:Destroy() end); CC.ao = nil end
		if CC.att then pcall(function() CC.att:Destroy() end); CC.att = nil end
		setAnchored(char, false)
		if CC.animPlayedConn then CC.animPlayedConn:Disconnect(); CC.animPlayedConn = nil end
		CC.animDisabled = false
		if CC.controlsLocked then
			CC.controlsLocked = false
			pcall(function()
				local pm = LP:FindFirstChild("PlayerScripts") and LP.PlayerScripts:FindFirstChild("PlayerModule")
				if pm then require(pm):GetControls():Enable() end
			end)
		end
	end
	local function getVoidAnchor()
		if ST.voidAnchor and ST.voidAnchor.Parent == workspace then return ST.voidAnchor end
		local p = Instance.new("Part"); p.Name = "MM2_VoidAnchor_2026"; p.Size = Vector3.new(12, 1, 12); p.Position = CFG.VoidAnchorPosition; p.Anchored = true; p.CanTouch = false; p.Transparency = 1; p.Parent = workspace
		ST.voidAnchor, ST.teleportAnchor = p, p
		return p
	end
	local function invalidateFarm(txt) ST.farmSession += 1; ST.teleportReturn = nil; cleanupFlight(LP.Character); if txt then setStatus(txt) end end
	local function bindCC(cc)
		if ST.activeContainerRef == cc and ST.cachedContainer == cc then return end
		if ST.containerRemConn then ST.containerRemConn:Disconnect() end
		ST.activeContainerRef, ST.cachedContainer, ST.roundEpoch, ST.roundActive = cc, cc, ST.roundEpoch + 1, true
		table.clear(ST.collected)
		ST.containerRemConn = cc.AncestryChanged:Connect(function(_, parent)
			if not parent and ST.cachedContainer == cc then ST.cachedContainer, ST.activeContainerRef, ST.roundActive = nil, nil, false; invalidateFarm("Status: CoinContainer removed — waiting") end
		end)
	end
	local function getCC(allow)
		if isValidCC(ST.cachedContainer) then return ST.cachedContainer end
		ST.cachedContainer = nil
		if allow == false or (os.clock() - ST.lastContainerSearch) < CFG.ContainerSearchCooldown then return nil end
		ST.lastContainerSearch = os.clock()
		local m = workspace:FindFirstChild("Map")
		local cc = m and m:FindFirstChild("CoinContainer")
		if cc then bindCC(cc); return cc end
		for _, ch in ipairs(workspace:GetChildren()) do
			if ch:IsA("Model") or ch:IsA("Folder") then
				cc = ch:FindFirstChild("CoinContainer")
				if cc then bindCC(cc); return cc end
			end
		end
		return nil
	end

	local function isLobby()
		if (os.clock() - ST.lobbyTime) < 0.5 then return ST.lobbyCache end
		ST.lobbyTime = os.clock()
		local mg = PlayerGui:FindFirstChild("MainGUI")
		local lob = mg and mg:FindFirstChild("Lobby")
		ST.lobbyCache = (lob and lob:IsA("GuiObject") and lob.Visible) or false
		return ST.lobbyCache
	end
	local function getRoleDead()
		if not isAliveChar(LP.Character) or isLobby() then return "", true end
		local r = normalizeRoleName(LP:GetAttribute("Role")) or ""
		local e = ST.roles[LP.Name]
		if r == "" then r = (e and not e.Dead and normalizeRoleName(e.Role)) or "" end
		return r, (LP:GetAttribute("Dead") == true) or (e and e.Dead == true)
	end
	local function refreshMurderers()
		table.clear(ST.murdererPos)
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= LP and isAliveChar(p.Character) then
				local e = ST.roles[p.Name]
				local isM = (e and e.Role == "Murderer" and not e.Dead) or normalizeRoleName(p:GetAttribute("Role")) == "Murderer"
				local hrp = p.Character:FindFirstChild("HumanoidRootPart")
				if isM and hrp then table.insert(ST.murdererPos, hrp.Position) end
			end
		end
	end
	local function syncLive(force)
		if ST.closed then return end
		updateLabels()
		local r, dead = getRoleDead()
		local cc = getCC(true)
		local can = (not dead) and r ~= "" and (not CFG.StrictRoundCheck or (cc ~= nil))
		local sig = r .. "|" .. (dead and "1" or "0") .. "|" .. (cc and "1" or "0")
		local reason = dead and "Status: You are DEAD — waiting" or (r == "" and "Status: No role assigned — waiting" or (not cc and "Status: Waiting CoinContainer..." or ("Status: Farming (%s)..."):format(r)))
		if sig ~= ST.lastLiveSig or force then
			ST.lastLiveSig, ST.roundEpoch = sig, ST.roundEpoch + 1
			refreshMurderers()
			if ST.autoFarm then
				if not can or force then invalidateFarm(reason) else setStatus(reason) end
			else
				setStatus(reason)
			end
		end
	end

	-- Role ESP (no weapon checks) & Snow ESP & Tracer
	local espEntries = {}
	local function clearRoleEsp()
		for p, e in pairs(espEntries) do pcall(function() e.hl:Destroy(); e.bb:Destroy() end); espEntries[p] = nil end
	end
	local function refreshEsp()
		if ST.closed then return end
		if ST.espSnow then
			local want, cc = {}, getCC(true)
			if cc then for _, d in ipairs(cc:GetDescendants()) do if d.Name == "CoinVisual" and (d:IsA("BasePart") or d:IsA("Model")) then want[d] = true end end end
			for k, hl in pairs(ST.espHighlights) do if not want[k] or not k.Parent then pcall(function() hl:Destroy() end); ST.espHighlights[k] = nil end end
			for k in pairs(want) do
				if not ST.espHighlights[k] then
					local hl = Instance.new("Highlight"); hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop; hl.FillColor = Color3.fromRGB(45, 145, 255); hl.OutlineColor = Color3.fromRGB(45, 145, 255); hl.FillTransparency = 0.45; hl.Adornee = k; hl.Parent = sg
					ST.espHighlights[k] = hl
				end
			end
		else
			for k, hl in pairs(ST.espHighlights) do pcall(function() hl:Destroy() end); ST.espHighlights[k] = nil end
		end

		local colors = { Murderer = Color3.fromRGB(255, 60, 60), Sheriff = Color3.fromRGB(60, 140, 255), Hero = Color3.fromRGB(255, 220, 60), Innocent = Color3.fromRGB(80, 230, 120) }
		local anyRole = ST.espMurderer or ST.espSheriff or ST.espHero or ST.espInnocent
		if not anyRole then clearRoleEsp() else
			for _, p in ipairs(Players:GetPlayers()) do
				local c = p.Character; local hrp = c and c:FindFirstChild("HumanoidRootPart")
				local r = (p ~= LP and c and hrp and isAliveChar(c)) and resolvePlayerRoleNoWeapon(p) or nil
				local show = (r == "Murderer" and ST.espMurderer) or (r == "Sheriff" and ST.espSheriff) or (r == "Hero" and ST.espHero) or (r == "Innocent" and ST.espInnocent)
				if show and colors[r] then
					local ent = espEntries[p]
					if not ent or not ent.hl.Parent or ent.hl.Parent ~= c then
						if ent then pcall(function() ent.hl:Destroy(); ent.bb:Destroy() end) end
						local hl = Instance.new("Highlight"); hl.Adornee = c; hl.Parent = c; hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop; hl.OutlineColor = Color3.new(1, 1, 1); hl.FillTransparency = 0.55
						local bb = Instance.new("BillboardGui"); bb.Size = UDim2.fromOffset(260, 30); bb.StudsOffset = Vector3.new(0, 3, 0); bb.AlwaysOnTop = true; bb.Adornee = c:FindFirstChild("Head") or hrp; bb.Parent = c
						local lbl = Instance.new("TextLabel"); lbl.Size = UDim2.fromScale(1, 1); lbl.BackgroundTransparency = 1; lbl.Font = Enum.Font.GothamBold; lbl.TextSize = 15; lbl.TextStrokeTransparency = 0.2; lbl.Parent = bb
						ent = { hl = hl, bb = bb, lbl = lbl }; espEntries[p] = ent
					end
					ent.hl.FillColor = colors[r]; ent.lbl.TextColor3 = colors[r]; ent.lbl.Text = "[" .. r .. "]"
				elseif espEntries[p] then
					pcall(function() espEntries[p].hl:Destroy(); espEntries[p].bb:Destroy() end); espEntries[p] = nil
				end
			end
		end

		local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
		if ST.espTracer and hrp and isAliveChar(LP.Character) and not isBagFull() and ST.activeTargetPos then
			local tr = ST.tracer
			tr.att0 = tr.att0 and tr.att0.Parent and tr.att0 or Instance.new("Attachment"); tr.att0.Parent = hrp
			tr.att1 = tr.att1 and tr.att1.Parent and tr.att1 or Instance.new("Attachment"); tr.att1.Parent = workspace.Terrain; tr.att1.WorldPosition = ST.activeTargetPos
			if not tr.beam or not tr.beam.Parent then
				tr.beam = Instance.new("Beam"); tr.beam.Attachment0 = tr.att0; tr.beam.Attachment1 = tr.att1; tr.beam.Color = ColorSequence.new(Color3.fromRGB(45, 195, 255)); tr.beam.Width0 = 0.16; tr.beam.Width1 = 0.16; tr.beam.FaceCamera = true; tr.beam.Parent = workspace.Terrain
			end
			if not tr.bb or not tr.bb.Parent then
				tr.bb = Instance.new("BillboardGui"); tr.bb.Size = UDim2.new(0, 120, 0, 26); tr.bb.StudsOffset = Vector3.new(0, 2.4, 0); tr.bb.AlwaysOnTop = true; tr.bb.Parent = tr.att1
				tr.lbl = Instance.new("TextLabel"); tr.lbl.Size = UDim2.fromScale(1, 1); tr.lbl.BackgroundColor3 = Color3.fromRGB(24, 44, 66); tr.lbl.BackgroundTransparency = 0.25; tr.lbl.Font = Enum.Font.GothamBold; tr.lbl.TextColor3 = Color3.new(1, 1, 1); tr.lbl.TextScaled = true; tr.lbl.Parent = tr.bb
			end
			tr.lbl.Text = ("%.1f studs"):format((ST.activeTargetPos - hrp.Position).Magnitude)
		else
			for _, k in ipairs({ "beam", "att0", "att1", "bb" }) do if ST.tracer[k] then pcall(function() ST.tracer[k]:Destroy() end); ST.tracer[k] = nil end end
			ST.tracer.lbl = nil
		end
	end

	-- Murderer & Aimbot helpers
	local function getMurdererChar()
		for name, e in pairs(ST.roles) do
			if e.Role == "Murderer" and not e.Dead then
				local p = Players:FindFirstChild(name)
				if p and p ~= LP and isAliveChar(p.Character) then return p.Character end
			end
		end
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= LP and isAliveChar(p.Character) and normalizeRoleName(p:GetAttribute("Role")) == "Murderer" then
				return p.Character
			end
		end
		return nil
	end
	local function getAimPos(part)
		local pos, now = part.Position, os.clock()
		if part ~= ST.aimPart then ST.aimPart, ST.aimSamples = part, {} end
		local last = ST.aimSamples[#ST.aimSamples]
		if last and (pos - last.pos).Magnitude > CFG.TeleportJump then table.clear(ST.aimSamples); ST.aimTeleportUntil = now + CFG.TeleportSettle end
		table.insert(ST.aimSamples, { t = now, pos = pos })
		while #ST.aimSamples > 2 and (now - ST.aimSamples[1].t) > CFG.SampleWindow do table.remove(ST.aimSamples, 1) end
		if now < ST.aimTeleportUntil or #ST.aimSamples < 2 then return pos end
		local a, b = ST.aimSamples[1], ST.aimSamples[#ST.aimSamples]
		local span = b.t - a.t
		if span < 0.05 or (now - b.t) > 0.2 then return pos end
		local ping = 80; pcall(function() ping = Stats.Network.ServerStatsItem["Data Ping"]:GetValue() end)
		return pos + ((b.pos - a.pos) / span) * math.clamp(ping / 1000 + CFG.ExtraLead, CFG.MinLeadTime, CFG.MaxLeadTime)
	end
	local function shootMurderer()
		if ST.shootingBusy or (os.clock() - ST.lastShotT) < CFG.ShotCooldown then return end
		ST.shootingBusy = true
		pcall(function()
			local c, h = LP.Character, LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
			local gun = c and c:FindFirstChild("Gun")
			if not gun and h then
				local bg = LP:FindFirstChild("Backpack") and LP.Backpack:FindFirstChild("Gun")
				if bg then h:EquipTool(bg); task.wait(0.12); gun = c:FindFirstChild("Gun") end
			end
			local rem = gun and gun:FindFirstChild("Shoot", true)
			local mc = getMurdererChar()
			local lt = mc and (mc:FindFirstChild("LowerTorso") or mc:FindFirstChild("Torso") or mc:FindFirstChild("HumanoidRootPart"))
			local root = c and c:FindFirstChild("HumanoidRootPart")
			if rem and rem:IsA("RemoteEvent") and lt and root and (lt.Position - root.Position).Magnitude <= CFG.MaxShotDistance then
				local tgt = getAimPos(lt)
				ST.lastShotT = os.clock()
				rem:FireServer(CFrame.lookAt(lt.Position, tgt), CFrame.new(tgt))
			end
		end)
		ST.shootingBusy = false
	end

	local function setSheriffAimbot(on)
		ST.sheriffAimbot = on; setSw("SheriffAimbot", on)
		if ST.aimbotConn then ST.aimbotConn:Disconnect(); ST.aimbotConn = nil end
		if not on then return end
		ST.aimbotConn = RunService.RenderStepped:Connect(function()
			if not ST.sheriffAimbot or ST.closed then return end
			local c = LP.Character; local h = c and c:FindFirstChildOfClass("Humanoid")
			if not (c and h and isAliveChar(c)) then return end
			local gun = c:FindFirstChild("Gun")
			if not (gun and gun:IsA("Tool")) then
				if (os.clock() - ST.lastAimbotEquip) >= 0.25 then
					local bg = LP:FindFirstChild("Backpack") and LP.Backpack:FindFirstChild("Gun")
					if bg and bg:IsA("Tool") then ST.lastAimbotEquip = os.clock(); pcall(function() h:EquipTool(bg) end) end
				end
				return
			end
			local mc = getMurdererChar()
			local part = mc and (mc:FindFirstChild("Head") or mc:FindFirstChild("HumanoidRootPart"))
			local cam = workspace.CurrentCamera
			if part and cam then cam.CFrame = CFrame.lookAt(cam.CFrame.Position, getAimPos(part)) end
		end)
	end

	-- Floating Shoot Murderer button (clear click vs drag distinction)
	local floatDrag = {
		active = false,
		moved = false,
		suppressClick = false,
		start = Vector3.zero,
		origin = UDim2.new(),
		connChanged = nil,
		connEnded = nil,
	}
	local function destroyFloatingShootBtn()
		if floatDrag.connChanged then floatDrag.connChanged:Disconnect(); floatDrag.connChanged = nil end
		if floatDrag.connEnded then floatDrag.connEnded:Disconnect(); floatDrag.connEnded = nil end
		floatDrag.active = false
		floatDrag.moved = false
		floatDrag.suppressClick = false
		if UI.floatingShootBtn then
			pcall(function() UI.floatingShootBtn:Destroy() end)
			UI.floatingShootBtn = nil
		end
	end
	local function setSheriffShootToggle(on)
		ST.sheriffShootToggle = on
		setSw("SheriffShootToggle", on)
		destroyFloatingShootBtn()
		if not on or ST.closed then return end

		local btn = Instance.new("TextButton")
		btn.Name = "FloatingShootMurderer"
		btn.AnchorPoint = Vector2.new(0.5, 0.5)
		btn.Size = CFG.FloatingShootSize
		btn.Position = CFG.FloatingShootPos
		btn.BackgroundColor3 = Color3.fromRGB(36, 86, 148)
		btn.Text = "Shoot Murderer"
		btn.AutoLocalize = false
		btn.Font = Enum.Font.GothamBold
		btn.TextColor3 = Color3.new(1, 1, 1)
		btn.TextScaled = true
		btn.TextStrokeColor3 = Color3.new(0, 0, 0)
		btn.TextStrokeTransparency = 0
		btn.BorderSizePixel = 0
		btn.Active = true
		btn.ZIndex = 30
		btn.Parent = sg
		Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 12)

		local st = Instance.new("UIStroke", btn)
		st.Color = Color3.fromRGB(14, 34, 78)
		st.Thickness = 2.5
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border

		btn.InputBegan:Connect(function(i)
			if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
				floatDrag.active = true
				floatDrag.moved = false
				floatDrag.suppressClick = false
				floatDrag.start = i.Position
				floatDrag.origin = btn.Position
			end
		end)

		floatDrag.connChanged = UserInputService.InputChanged:Connect(function(i)
			if not floatDrag.active or ST.closed or not UI.floatingShootBtn then return end
			if i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch then
				local delta = i.Position - floatDrag.start
				if delta.Magnitude >= CFG.DragThreshold then
					floatDrag.moved = true
					floatDrag.suppressClick = true
				end
				if floatDrag.moved then
					UI.floatingShootBtn.Position = UDim2.new(
						floatDrag.origin.X.Scale,
						floatDrag.origin.X.Offset + delta.X,
						floatDrag.origin.Y.Scale,
						floatDrag.origin.Y.Offset + delta.Y
					)
				end
			end
		end)

		floatDrag.connEnded = UserInputService.InputEnded:Connect(function(i)
			if not floatDrag.active then return end
			if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
				local wasDragged = floatDrag.suppressClick
				floatDrag.active = false
				floatDrag.moved = false
				task.defer(function()
					if wasDragged then
						floatDrag.suppressClick = false
					end
				end)
			end
		end)

		btn.Activated:Connect(function()
			if floatDrag.suppressClick then
				floatDrag.suppressClick = false
				return
			end
			playClick()
			shootMurderer()
		end)

		UI.floatingShootBtn = btn
	end

	-- AutoFarm loop (Fast / Teleport void head-touch / Underground + Avoid Murderer)
	local function getCoinPos(inst)
		if not inst or not inst.Parent then return nil end
		local vis = inst.Name == "Coin_Server" and inst:FindFirstChild("CoinVisual") or inst
		if not vis then return nil end
		if vis:IsA("BasePart") then return vis.Position end
		if vis:IsA("Model") then return vis:GetPivot().Position end
		return nil
	end
	local function nearestMurdererDist(pos)
		local best = math.huge
		for _, mp in ipairs(ST.murdererPos) do
			local d = (mp - pos).Magnitude
			if d < best then best = d end
		end
		return best
	end
	local function stopFarm(msg)
		ST.autoFarm = false; ST.activeTargetCoin, ST.activeTargetPos = nil, nil; ST.farmRun += 1; ST.farmSession += 1
		cleanupFlight(LP.Character)
		if ST.voidAnchor then pcall(function() ST.voidAnchor:Destroy() end); ST.voidAnchor, ST.teleportAnchor = nil, nil end
		if ST.teleportReturn and isAliveChar(LP.Character) then
			local hrp = LP.Character:FindFirstChild("HumanoidRootPart")
			if hrp then pcall(function() hrp.CFrame = ST.teleportReturn; hrp.AssemblyLinearVelocity = Vector3.zero end) end
			ST.teleportReturn = nil
		end
		setSw("AutoFarm", false); setStatus(msg or "Status: Stopped")
	end
	local function startFarm()
		if ST.autoFarm or ST.closed then return end
		ST.autoFarm = true; ST.farmRun += 1; ST.farmSession += 1; local run = ST.farmRun
		setSw("AutoFarm", true); syncLive(false)
		task.spawn(function()
			local lastTick = os.clock()
			while ST.autoFarm and run == ST.farmRun and not ST.closed do
				local now = os.clock()
				local dt = math.clamp(now - lastTick, 0.01, 0.12)
				lastTick = now

				local r, dead = getRoleDead(); local cc = getCC(true)
				if dead or r == "" or not cc or ST.fullBagAction or isBagFull() then
					cleanupFlight(LP.Character)
					task.wait(0.2)
					continue
				end

				local c = LP.Character; local hrp = c and c:FindFirstChild("HumanoidRootPart"); local hum = c and c:FindFirstChildOfClass("Humanoid")
				if not (hrp and hum) then task.wait(0.1); continue end

				local best, bestPos, bestD = nil, nil, math.huge
				for _, ch in ipairs(cc:GetChildren()) do
					if (ch.Name == "Coin_Server" or ch.Name == "CoinVisual") and (ST.collected[ch] or 0) <= now then
						local pos = getCoinPos(ch)
						if pos then
							local mDist = nearestMurdererDist(pos)
							if (not ST.avoidMurderer) or mDist >= CFG.MurdererEscapeRadius then
								local d = (pos - hrp.Position).Magnitude
								if d < bestD then best, bestPos, bestD = ch, pos, d end
							end
						end
					end
				end

				if ST.avoidMurderer and nearestMurdererDist(hrp.Position) < CFG.MurdererEscapeRadius then
					local closestM, closestD = nil, math.huge
					for _, mp in ipairs(ST.murdererPos) do
						local d = (mp - hrp.Position).Magnitude
						if d < closestD then closestM, closestD = mp, d end
					end
					if closestM then
						local away = hrp.Position - closestM
						away = Vector3.new(away.X, 0, away.Z)
						if away.Magnitude < 0.1 then away = Vector3.new(1, 0, 0) end
						setNoclip(c, true)
						pcall(function()
							hrp.AssemblyLinearVelocity = Vector3.zero
							hrp.CFrame = hrp.CFrame + away.Unit * (CFG.EscapeSpeed * dt)
						end)
						setStatus("Status: Avoiding Murderer...")
						task.wait()
						continue
					end
				end

				if not best or not bestPos then
					ST.activeTargetCoin, ST.activeTargetPos = nil, nil
					setStatus("Status: Searching coins...")
					task.wait(0.15)
					continue
				end

				ST.activeTargetCoin, ST.activeTargetPos = best, bestPos

				if ST.farmMethod == "Teleport" then
					if not ST.teleportReturn then ST.teleportReturn = hrp.CFrame end
					local anchor = getVoidAnchor()
					if (now - ST.lastTeleportTick) >= ST.teleportCooldown then
						ST.lastTeleportTick = now; ST.collected[best] = now + CFG.CoinBlacklistTTL
						setNoclip(c, true)
						pcall(function()
							hrp.AssemblyLinearVelocity = Vector3.zero
							hrp.CFrame = CFrame.new(bestPos + Vector3.new(0, 0.25, 0))
						end)
						setStatus("Status: Teleport collecting...")
						task.wait(0.14)
						if ST.autoFarm and run == ST.farmRun and hrp.Parent then
							pcall(function()
								hrp.AssemblyLinearVelocity = Vector3.zero
								hrp.CFrame = anchor.CFrame + Vector3.new(0, 3, 0)
							end)
						end
					else
						if (hrp.Position - anchor.Position).Magnitude > 12 then
							pcall(function()
								hrp.AssemblyLinearVelocity = Vector3.zero
								hrp.CFrame = anchor.CFrame + Vector3.new(0, 3, 0)
							end)
						end
						setStatus(("Status: Void wait (%.1fs)"):format(math.max(0, ST.teleportCooldown - (now - ST.lastTeleportTick))))
					end
					task.wait(0.05)

				elseif ST.farmMethod == "Underground" then
					setNoclip(c, true)
					local targetPos = bestPos - Vector3.new(0, CFG.UndergroundOffset, 0)
					local toT = targetPos - hrp.Position
					if toT.Magnitude <= CFG.ArrivalRadius then
						ST.collected[best] = now + CFG.CoinBlacklistTTL
						pcall(function()
							hrp.AssemblyLinearVelocity = Vector3.zero
							hrp.CFrame = CFrame.new(bestPos)
						end)
						task.wait(0.06)
					else
						local step = math.min(toT.Magnitude, ST.farmSpeed * dt)
						pcall(function()
							hrp.AssemblyLinearVelocity = Vector3.zero
							hrp.CFrame = CFrame.new(hrp.Position + toT.Unit * step, targetPos)
						end)
					end
					setStatus(("Status: Underground (%s)"):format(r))
					task.wait()

				else -- Fast
					setNoclip(c, true)
					local toT = bestPos - hrp.Position
					if toT.Magnitude <= CFG.ArrivalRadius then
						ST.collected[best] = now + CFG.CoinBlacklistTTL
					else
						local step = math.min(toT.Magnitude, ST.farmSpeed * dt)
						pcall(function()
							hrp.AssemblyLinearVelocity = Vector3.zero
							hrp.CFrame = CFrame.new(hrp.Position + toT.Unit * step, bestPos)
						end)
					end
					setStatus(("Status: Fast (%s)"):format(r))
					task.wait()
				end
			end
		end)
	end

	-- Wiring switches
	UI.switches.AutoFarm.btn.Activated:Connect(function() playClick(); if ST.autoFarm then stopFarm("Status: Stopped") else startFarm() end end)
	UI.switches.AvoidMurderer.btn.Activated:Connect(function() playClick(); ST.avoidMurderer = not ST.avoidMurderer; setSw("AvoidMurderer", ST.avoidMurderer) end)
	UI.switches.SheriffAimbot.btn.Activated:Connect(function() playClick(); setSheriffAimbot(not ST.sheriffAimbot) end)
	UI.switches.SheriffShootToggle.btn.Activated:Connect(function() playClick(); setSheriffShootToggle(not ST.sheriffShootToggle) end)
	UI.switches.ShootMurderer.btn.Activated:Connect(function()
		playClick(); ST.shootEnabled = not ST.shootEnabled; ST.shootRun += 1; local r = ST.shootRun; setSw("ShootMurderer", ST.shootEnabled)
		if ST.shootEnabled then
			task.spawn(function() while ST.shootEnabled and r == ST.shootRun and not ST.closed do if isBagFull() then shootMurderer() end; task.wait(0.15) end end)
		end
	end)
	UI.switches.KillAll.btn.Activated:Connect(function()
		playClick(); ST.fullBagAction = not ST.fullBagAction; setSw("KillAll", ST.fullBagAction)
		if ST.fullBagAction then
			task.spawn(function()
				while ST.fullBagAction and not ST.closed do
					local c, h = LP.Character, LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
					local hrp = c and c:FindFirstChild("HumanoidRootPart")
					local kn = c and c:FindFirstChild("Knife") or (LP:FindFirstChild("Backpack") and LP.Backpack:FindFirstChild("Knife"))
					if c and h and hrp and kn and isBagStrictlyFull() then
						if kn.Parent ~= c then pcall(function() h:EquipTool(kn) end) end
						for _, p in ipairs(Players:GetPlayers()) do
							if p ~= LP and isAliveChar(p.Character) and p.Character:FindFirstChild("HumanoidRootPart") then
								pcall(function() hrp.CFrame = p.Character.HumanoidRootPart.CFrame * CFrame.new(0, 0, 3); kn:Activate() end)
								task.wait(0.22)
							end
						end
					end
					task.wait(0.2)
				end
			end)
		end
	end)
	UI.switches.AutoPickGun.btn.Activated:Connect(function()
		playClick(); ST.pickGun = not ST.pickGun; ST.pickGunRun += 1; local r = ST.pickGunRun; setSw("AutoPickGun", ST.pickGun)
		if ST.pickGun then
			task.spawn(function()
				while ST.pickGun and r == ST.pickGunRun and not ST.closed do
					local c, hrp = LP.Character, LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
					if c and hrp and isAliveChar(c) then
						local map = workspace:FindFirstChild("Map")
						local gd = map and map:FindFirstChild("GunDrop", true)
						if gd and gd:IsA("BasePart") then
							local prev = hrp.CFrame
							pcall(function() hrp.CFrame = gd.CFrame + Vector3.new(0, 1.2, 0) end)
							task.wait(0.03)
							pcall(function() hrp.CFrame = prev end)
						end
					end
					task.wait(0.45)
				end
			end)
		end
	end)

	for _, s in ipairs({ { "EspSnowToken", "espSnow" }, { "CoinTracerESP", "espTracer" }, { "EspMurderer", "espMurderer" }, { "EspSheriff", "espSheriff" }, { "EspHero", "espHero" }, { "EspInnocent", "espInnocent" } }) do
		UI.switches[s[1]].btn.Activated:Connect(function()
			playClick(); ST[s[2]] = not ST[s[2]]; setSw(s[1], ST[s[2]]); syncRolesFromRemotesNoWeapon(); refreshEsp()
		end)
	end

	-- Anti-Fling
	local antiFling = true
	UI.switches.AntiFling.btn.Activated:Connect(function() playClick(); antiFling = not antiFling; setSw("AntiFling", antiFling) end)
	RunService.Stepped:Connect(function()
		if not antiFling or ST.closed or not LP.Character then return end
		for _, p in ipairs(LP.Character:GetDescendants()) do
			if p:IsA("BasePart") and not p.Anchored then
				local v = p.AssemblyLinearVelocity
				if Vector3.new(v.X, 0, v.Z).Magnitude > 60 or v.Y > 80 then p.AssemblyLinearVelocity = Vector3.zero end
				if p.AssemblyAngularVelocity.Magnitude > 15 then p.AssemblyAngularVelocity = Vector3.zero end
			end
		end
	end)

	-- Accordion & sliders
	UI.methodHeader.Activated:Connect(function() playClick(); UI.methodBody.Visible = not UI.methodBody.Visible; UI.methodHeader.Text = ("Farm method: %s  [%s]"):format(ST.farmMethod, UI.methodBody.Visible and "-" or "+") end)
	for name, btn in pairs(UI.methodBtns) do
		btn.Activated:Connect(function() playClick(); ST.farmMethod = name; for k, b in pairs(UI.methodBtns) do b.BackgroundColor3 = k == name and CFG.SwitchOn or CFG.SwitchOff end end)
	end
	UI.setAnchorBtn.Activated:Connect(function() playClick(); if ST.voidAnchor then pcall(function() ST.voidAnchor:Destroy() end); ST.voidAnchor = nil end; getVoidAnchor(); UI.setAnchorBtn.Text = "Void anchor reset" end)

	local slidingSpd, slidingTp = false, false
	local function updSpd(x)
		UI.farmPanel.ScrollingEnabled = false
		local a = math.clamp((x - UI.sliderTrack.AbsolutePosition.X) / math.max(1, UI.sliderTrack.AbsoluteSize.X), 0, 1)
		ST.farmSpeed = math.clamp(math.floor(CFG.FarmSpeedMin + a * (CFG.FarmSpeedMax - CFG.FarmSpeedMin) + 0.5), CFG.FarmSpeedMin, CFG.FarmSpeedMax)
		UI.sliderFill.Size = UDim2.new((ST.farmSpeed - CFG.FarmSpeedMin) / (CFG.FarmSpeedMax - CFG.FarmSpeedMin), 0, 1, 0)
		UI.speedHeader.Text = ("Farm Speed: %d studs/s"):format(ST.farmSpeed)
	end
	local function updTp(x)
		UI.farmPanel.ScrollingEnabled = false
		local a = math.clamp((x - UI.tpTrack.AbsolutePosition.X) / math.max(1, UI.tpTrack.AbsoluteSize.X), 0, 1)
		ST.teleportCooldown = math.clamp(math.floor((CFG.TeleportCooldownMin + a * (CFG.TeleportCooldownMax - CFG.TeleportCooldownMin)) / 0.5 + 0.5) * 0.5, CFG.TeleportCooldownMin, CFG.TeleportCooldownMax)
		UI.tpFill.Size = UDim2.new((ST.teleportCooldown - CFG.TeleportCooldownMin) / (CFG.TeleportCooldownMax - CFG.TeleportCooldownMin), 0, 1, 0)
		UI.tpHeader.Text = ("Teleport Cooldown: %.1f s"):format(ST.teleportCooldown)
	end
	UI.sliderTrack.InputBegan:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then slidingSpd = true; updSpd(i.Position.X) end end)
	UI.tpTrack.InputBegan:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then slidingTp = true; updTp(i.Position.X) end end)

	-- Drag & minimize/close
	local dragging, dragTarget, dragStart, startPos, pillDragged = false, nil, Vector3.zero, UDim2.new(), false
	local function attachDrag(obj, tgt)
		obj.InputBegan:Connect(function(i)
			if dragging or ST.closed then return end
			if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
				if tgt == UI.win and UI.dragBlocks[obj] then return end
				dragging, dragTarget, dragStart, startPos = true, tgt, i.Position, tgt.Position
				if tgt == UI.pill then pillDragged = false end
			end
		end)
	end
	attachDrag(UI.win, UI.win)
	for _, d in ipairs(UI.win:GetDescendants()) do if d:IsA("GuiObject") and not UI.dragBlocks[d] then attachDrag(d, UI.win) end end
	attachDrag(UI.pill, UI.pill)
	UserInputService.InputChanged:Connect(function(i)
		if ST.closed then return end
		if i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch then
			if slidingSpd then updSpd(i.Position.X); return end
			if slidingTp then updTp(i.Position.X); return end
			if dragging and dragTarget then
				local delta = i.Position - dragStart
				if dragTarget == UI.pill and delta.Magnitude > 8 then pillDragged = true end
				dragTarget.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(i)
		UI.farmPanel.ScrollingEnabled = true
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			dragging, dragTarget, slidingSpd, slidingTp = false, nil, false, false
		end
	end)

	minBtn.Activated:Connect(function() playClick(); UI.win.Visible = false; UI.pill.Position = UDim2.fromScale(0.5, 0.15); UI.pill.Visible = true end)
	UI.pill.Activated:Connect(function() if pillDragged then pillDragged = false; return end; UI.pill.Visible = false; UI.win.Visible = true; playClick() end)
	closeBtn.Activated:Connect(function()
		playClick(); ST.closed = true; ST.autoFarm = false; ST.sheriffAimbot = false; ST.sheriffShootToggle = false; ST.fullBagAction = false; ST.pickGun = false; ST.shootEnabled = false
		if ST.aimbotConn then ST.aimbotConn:Disconnect() end
		destroyFloatingShootBtn()
		clearRoleEsp()
		cleanupFlight(LP.Character)
		if ST.voidAnchor then pcall(function() ST.voidAnchor:Destroy() end) end
		sg:Destroy()
	end)

	-- Remotes & main tick
	if CoinCollectedRemote and CoinCollectedRemote:IsA("RemoteEvent") then
		CoinCollectedRemote.OnClientEvent:Connect(function(bagId, cur, maxC)
			local d = (tonumber(cur) or ST.bagCoins) - ST.bagCoins
			setBagCount(cur, maxC)
			if d > 0 then
				local t = Instance.new("Frame"); t.Size = UDim2.new(0, 96, 0, 34); t.BackgroundColor3 = CFG.BarColor; t.BackgroundTransparency = 0.12; t.BorderSizePixel = 0; t.ZIndex = 21; t.Parent = UI.toastHolder
				Instance.new("UICorner", t).CornerRadius = UDim.new(0, 10)
				local l = Instance.new("TextLabel"); l.Size = UDim2.fromScale(1, 1); l.BackgroundTransparency = 1; l.Text = ("+%d"):format(d); l.Font = Enum.Font.GothamBold; l.TextColor3 = Color3.new(1, 1, 1); l.TextScaled = true; l.Parent = t
				task.delay(1.1, function() if t.Parent then t:Destroy() end end)
			end
			if bagId and type(cur) == "number" and type(maxC) == "number" and maxC > 0 and cur >= maxC then UI.bagCaption.Text = "FULL!" end
		end)
	end
	if CoinsStartedRemote and CoinsStartedRemote:IsA("RemoteEvent") then
		CoinsStartedRemote.OnClientEvent:Connect(function() table.clear(ST.roles); ST.roundActive = true; ST.fullBagAction = false; setBagCount(0, ST.bagMax); syncLive(false) end)
	end

	syncRolesFromRemotesNoWeapon()
	local lastScan, lastSync, lastEsp = 0, 0, 0
	RunService.Heartbeat:Connect(function()
		if ST.closed then return end
		local now = os.clock()
		if now - lastScan >= CFG.MurdererScanInterval then lastScan = now; refreshMurderers() end
		if now - lastSync >= CFG.LiveStateCheckInterval then lastSync = now; syncRolesFromRemotesNoWeapon(); syncLive(false) end
		if now - lastEsp >= 0.15 then lastEsp = now; refreshEsp() end
	end)

	UI.scale.Scale = 1
	syncLive(false)
	playClick()
end
