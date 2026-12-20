--[[
    COIN AUTOFARM v1.0
    - Лети к CoinVisual (Workspace > ... > CoinContainer > Coin_Server > CoinVisual)
    - Персонаж всегда смотрит лицом на монету, к которой летит
    - Сначала собирает ВСЕ ближние монеты (радиус 16 студов вокруг персонажа,
      то есть вокруг только что собранной монеты), дальние - только когда ближних нет
    - Ползунок скорости 1..30 (16 = обычная скорость полёта)
    - Работает на ПК и на телефоне (тач)
    RightShift - скрыть / показать окно (ПК)
]]

if _G.__CoinAutoFarmCleanup then
    pcall(_G.__CoinAutoFarmCleanup)
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LocalPlayer = Players.LocalPlayer

--------------------------------------------------------------------
-- НАСТРОЙКИ
--------------------------------------------------------------------
local CFG = {
    MinSpeed = 1,
    MaxSpeed = 30,
    DefaultSpeed = 16,      -- обычная скорость
    NearRadius = 16,        -- радиус поиска ближних монет (студы)
    ReachDistance = 1.5,    -- когда считаем что долетели до монеты
    IgnoreTime = 5,         -- сколько секунд пропускать монету, которую не удалось собрать
    CoinContainerName = "CoinContainer",
    CoinVisualName = "CoinVisual",
}

local THEME = {
    bg = Color3.fromRGB(46, 8, 16),
    card = Color3.fromRGB(88, 16, 30),
    stroke = Color3.fromRGB(170, 55, 70),
    text = Color3.fromRGB(255, 243, 243),
    sub = Color3.fromRGB(240, 175, 182),
    accent = Color3.fromRGB(70, 205, 120),
    accent2 = Color3.fromRGB(255, 205, 90),
    gold = Color3.fromRGB(255, 215, 120),
    green = Color3.fromRGB(70, 210, 130),
    red = Color3.fromRGB(255, 120, 130),
    hdr1 = Color3.fromRGB(226, 40, 58),
    hdr2 = Color3.fromRGB(140, 14, 34),
    yellow = Color3.fromRGB(250, 200, 80),
    off = Color3.fromRGB(120, 40, 52),
}

--------------------------------------------------------------------
-- СОСТОЯНИЕ
--------------------------------------------------------------------
local State = {
    Enabled = false,
    Speed = CFG.DefaultSpeed,
    ShootOnFull = false,
    AutoGrab = false,
    KillOnFull = false,
    Currencies = {},
    RoundOnly = true,
    Flying = false,
    BagCount = 0,
    BagMax = 0,
    BagName = "",
    Collected = 0,
    Target = nil,
    TargetNear = false,
    LastPos = nil,
}

local ignore = {}      -- [CoinVisual] = время до которого монета игнорируется
local conns = {}       -- все соединения (для выгрузки)
local arrivedAt = nil

local function bind(signal, fn)
    local c = signal:Connect(fn)
    table.insert(conns, c)
    return c
end

-- События игры: Remotes.Gameplay.CoinCollected(bagName, count, max) и CoinsStarted
local eventHooked, seenRoundStart, eventFull = false, false, false
task.spawn(function()
    pcall(function()
        local gp = ReplicatedStorage:WaitForChild("Remotes", 10):WaitForChild("Gameplay", 10)
        local collected = gp:WaitForChild("CoinCollected", 10)
        local started = gp:WaitForChild("CoinsStarted", 10)
        bind(collected.OnClientEvent, function(bagName, count, max)
            State.Collected += 1
            if type(bagName) == "string" then State.BagName = bagName end
            if type(count) == "number" then State.BagCount = count end
            if type(max) == "number" then State.BagMax = max end
            if type(count) == "number" and type(max) == "number" then
                eventFull = (max <= count)
            end
        end)
        bind(started.OnClientEvent, function(info)
            seenRoundStart = true
            eventFull = false
            State.BagCount = 0
            State.BagMax = 0
            if type(info) == "table" then
                for name, entry in pairs(info) do
                    if type(name) == "string" and type(entry) == "table" and type(entry.CurrencyID) == "string" then
                        State.Currencies[name] = entry.CurrencyID
                    end
                end
            end
        end)
        -- события смены раунда / карты тоже сбрасывают "мешок полон"
        for _, nm in ipairs({ "LoadingMap", "RoundStart", "Fade", "RoundEnd" }) do
            local ev = gp:FindFirstChild(nm)
            if ev and ev:IsA("RemoteEvent") then
                bind(ev.OnClientEvent, function()
                    eventFull = false
                    State.BagCount = 0
                    State.BagMax = 0
                end)
            end
        end
        eventHooked = true
    end)
end)
bind(LocalPlayer.CharacterAdded, function() eventFull = false end)

-- ===== Баланс в профиле (ReplicatedStorage.Modules.ProfileData) =====
-- Coins / Gems лежат прямо в ProfileData, остальные валюты - в ProfileData.Materials.Owned[id].
-- id валюты берём из CoinsStarted (CurrencyID мешка), по умолчанию "Coins".
local profileData
local function getProfile()
    if profileData ~= nil then return profileData or nil end
    local ok, res = pcall(function()
        local m = ReplicatedStorage:WaitForChild("Modules", 3):WaitForChild("ProfileData", 3)
        return require(m)
    end)
    profileData = (ok and type(res) == "table") and res or false
    return profileData or nil
end

local function getWallet()
    local pd = getProfile()
    if not pd then return nil end
    local id = State.Currencies[State.BagName] or "Coins"
    local ok, v = pcall(function()
        if id == "Coins" or id == "Gems" then return pd[id] end
        return pd.Materials and pd.Materials.Owned and pd.Materials.Owned[id]
    end)
    if ok and type(v) == "number" then return v, id end
    return nil
end

-- ===== Роль и статус "жив" в раунде =====
-- roundRoles[имя] = { Role = "...", Dead = bool }, заполняется событием Gameplay.PlayerDataChanged
-- (формат принимаем гибко: ищем таблицу вида { [имя игрока] = { Role = ..., Dead = ... } }).
-- Запасной вариант: атрибуты Role / Dead на LocalPlayer.
local roundRoles = {}

local function ingestRoleData(...)
    for _, arg in ipairs({ ... }) do
        if type(arg) == "table" then
            local looksLikeRoles = false
            for name, entry in pairs(arg) do
                if type(name) == "string" and type(entry) == "table" and entry.Role ~= nil then
                    looksLikeRoles = true
                    break
                end
            end
            if looksLikeRoles then
                local fresh = {}
                for name, entry in pairs(arg) do
                    if type(name) == "string" and type(entry) == "table" then
                        fresh[name] = {
                            Role = type(entry.Role) == "string" and entry.Role or "",
                            Dead = entry.Dead == true,
                        }
                    end
                end
                roundRoles = fresh
            end
        end
    end
end

task.spawn(function()
    pcall(function()
        local gp = ReplicatedStorage:WaitForChild("Remotes", 10):WaitForChild("Gameplay", 10)
        local ev = gp:WaitForChild("PlayerDataChanged", 10)
        bind(ev.OnClientEvent, ingestRoleData)
    end)
end)

local function getMyRoleAndDead()
    local entry = roundRoles[LocalPlayer.Name]
    if entry then
        return entry.Role, entry.Dead == true
    end
    local r = LocalPlayer:GetAttribute("Role")
    local d = LocalPlayer:GetAttribute("Dead")
    return type(r) == "string" and r or "", d == true
end

local function isAliveCharacter(char)
    if not char or not char.Parent then return false end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then return false end
    return (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("UpperTorso")
        or char:FindFirstChild("Torso")) ~= nil
end

local function canFarmThisRound()
    local role, dead = getMyRoleAndDead()
    if dead or not isAliveCharacter(LocalPlayer.Character) then
        return false, "Вы мертвы - жду"
    end
    if role == "" then
        return false, "Нет роли в раунде - жду"
    end
    if next(roundRoles) ~= nil then
        local anyAlive = false
        for _, entry in pairs(roundRoles) do
            if entry.Role ~= "" and not entry.Dead then
                anyAlive = true
                break
            end
        end
        if not anyAlive then
            return false, "Раунд окончен - жду"
        end
    end
    return true, role
end

--------------------------------------------------------------------
-- ПОМОЩНИКИ
--------------------------------------------------------------------
local function getRoot()
    local char = LocalPlayer.Character
    if not char then return nil, nil end
    return char:FindFirstChild("HumanoidRootPart"), char:FindFirstChildOfClass("Humanoid")
end

local function getPos(o)
    if o:IsA("BasePart") then
        return o.Position
    elseif o:IsA("Model") then
        return o:GetPivot().Position
    end
    return nil
end

local containerCache, lastContainerSearch = nil, 0
local function getContainer()
    if containerCache and containerCache.Parent then
        return containerCache
    end
    if os.clock() - lastContainerSearch < 1 then
        return nil
    end
    lastContainerSearch = os.clock()
    containerCache = Workspace:FindFirstChild(CFG.CoinContainerName, true)
    return containerCache
end

local function collectCoins()
    local list = {}
    local now = os.clock()
    local tagged = CollectionService:GetTagged(CFG.CoinVisualName)
    if #tagged == 0 then
        local container = getContainer()
        if container then
            for _, d in ipairs(container:GetDescendants()) do
                if d.Name == CFG.CoinVisualName then table.insert(tagged, d) end
            end
        end
    end
    for _, d in ipairs(tagged) do
        if d:IsDescendantOf(Workspace)
            and not d:GetAttribute("Collected")
            and not d:GetAttribute("Delete") then
            local until_ = ignore[d]
            if until_ and until_ <= now then
                ignore[d] = nil
                until_ = nil
            end
            if not until_ then
                table.insert(list, d)
            end
        end
    end
    return list
end

-- Логика приоритета:
-- 1) все монеты в радиусе NearRadius от персонажа -> берём ближайшую из них
-- 2) если таких нет -> летим к ближайшей дальней
local function pickTarget(origin)
    local nearBest, nearD = nil, math.huge
    local farBest, farD = nil, math.huge
    for _, c in ipairs(collectCoins()) do
        local p = getPos(c)
        if p then
            local d = (p - origin).Magnitude
            if d <= CFG.NearRadius then
                if d < nearD then nearBest, nearD = c, d end
            elseif d < farD then
                farBest, farD = c, d
            end
        end
    end
    if nearBest then
        return nearBest, nearD, true
    end
    return farBest, farD, false
end

local function effectiveVisible(gui)
    local o = gui
    while o and o:IsA("GuiObject") do
        if not o.Visible then return false end
        o = o.Parent
    end
    return true
end

-- Читаем GUI мешка: число монет (CurrencyFrame.Icon.Coins) и видна ли иконка FullBagIcon
local function readGuiBag()
    local pg = LocalPlayer:FindFirstChild("PlayerGui")
    local main = pg and pg:FindFirstChild("MainGUI")
    local g = main and main:FindFirstChild("Game")
    local bags = g and g:FindFirstChild("CoinBags")
    if not bags then return nil, false end
    local count, iconFull = nil, false
    for _, d in ipairs(bags:GetDescendants()) do
        if d.Name == "FullBagIcon" and d:IsA("GuiObject") and effectiveVisible(d)
            and not (d:IsA("ImageLabel") and d.ImageTransparency >= 1) then
            iconFull = true
        elseif d.Name == "Coins" and d:IsA("TextLabel") and d.Parent and d.Parent.Name == "Icon"
            and effectiveVisible(d) then
            local n = tonumber(d.Text)
            if n and (not count or n > count) then count = n end
        end
    end
    return count, iconFull
end

-- Мешок полон. Проверяется регулярно, флаг НЕ залипает:
-- 1) по событию CoinCollected (count >= max); снимается, когда count < max, на CoinsStarted,
--    LoadingMap / RoundStart / Fade / RoundEnd и при респавне
-- 2) контрольная проверка по GUI: если число монет в мешке меньше максимума - мешок не полон
-- 3) запасной вариант до первого CoinsStarted: иконка FullBagIcon видна И в мешке больше 0 монет
local function isBagFullRaw()
    local guiCount, guiIcon = readGuiBag()
    if eventFull then
        if State.BagMax > 0 and guiCount and guiCount < State.BagMax then
            eventFull = false
            State.BagCount = guiCount
            return false
        end
        return true
    end
    if eventHooked and seenRoundStart then return false end
    if guiIcon and (guiCount or 0) > 0 then return true end
    return false
end

local bagCacheT, bagCacheV = 0, false
local function isBagFull()
    local now = os.clock()
    if now - bagCacheT < 0.15 then return bagCacheV end
    bagCacheT = now
    bagCacheV = isBagFullRaw()
    return bagCacheV
end

-- Расстояние от центра HumanoidRootPart до низа стоп
local function getFeetOffset(char, root, hum)
    local lowest
    for _, n in ipairs({ "LeftFoot", "RightFoot", "Left Leg", "Right Leg" }) do
        local p = char:FindFirstChild(n)
        if p and p:IsA("BasePart") then
            local y = p.Position.Y - p.Size.Y / 2
            if not lowest or y < lowest then lowest = y end
        end
    end
    if lowest then
        return math.max(root.Position.Y - lowest, 0)
    end
    return hum.HipHeight + root.Size.Y / 2
end

-- Отключение всех анимаций (ходьба, бег, стойка, прыжок, падение)
local function applyNoAnim(char, hum)
    local anim = char:FindFirstChild("Animate")
    if anim then pcall(function() anim.Disabled = true end) end
    local animator = hum:FindFirstChildOfClass("Animator")
    if animator then
        for _, tr in ipairs(animator:GetPlayingAnimationTracks()) do
            tr:Stop(0)
        end
    end
end

local function restoreAnim(char)
    local anim = char and char:FindFirstChild("Animate")
    if anim then pcall(function() anim.Disabled = false end) end
end

-- Фиксация персонажа: гасим вращение и силы физики
local lockGyro, lockBV

local function lockChar(root, hum)
    hum.AutoRotate = false
    if not lockGyro or lockGyro.Parent ~= root then
        if lockGyro then lockGyro:Destroy() end
        lockGyro = Instance.new("BodyGyro")
        lockGyro.MaxTorque = Vector3.new(1e9, 1e9, 1e9)
        lockGyro.P = 1e5
        lockGyro.D = 1e3
        lockGyro.CFrame = root.CFrame.Rotation
        lockGyro.Parent = root
    end
    if not lockBV or lockBV.Parent ~= root then
        if lockBV then lockBV:Destroy() end
        lockBV = Instance.new("BodyVelocity")
        lockBV.MaxForce = Vector3.new(1e9, 1e9, 1e9)
        lockBV.Velocity = Vector3.zero
        lockBV.Parent = root
    end
end

local function unlockChar()
    if lockGyro then lockGyro:Destroy() lockGyro = nil end
    if lockBV then lockBV:Destroy() lockBV = nil end
    local _, hum = getRoot()
    if hum then hum.AutoRotate = true end
end

-- Управление игрока (PlayerModule). Отключаем только на время полёта.
local controlsObj
local function getControls()
    if controlsObj ~= nil then return controlsObj or nil end
    local ok, res = pcall(function()
        local ps = LocalPlayer:WaitForChild("PlayerScripts", 3)
        return require(ps:WaitForChild("PlayerModule", 3)):GetControls()
    end)
    controlsObj = (ok and res) or false
    return controlsObj or nil
end

-- Полёт реально начался: отключаем управление, анимации, включаем ноклип (Stepped смотрит на State.Flying)
local function beginFlight(root, hum)
    State.Flying = true
    local c = getControls()
    if c then pcall(function() c:Disable() end) end
    hum.PlatformStand = true
    lockChar(root, hum)
end

-- Полёт закончился: всё возвращаем обратно
local function endFlight()
    if not State.Flying then return end
    State.Flying = false
    local c = getControls()
    if c then pcall(function() c:Enable() end) end
    local root, hum = getRoot()
    if hum then hum.PlatformStand = false end
    if root then root.AssemblyLinearVelocity = Vector3.zero end
    restoreAnim(LocalPlayer.Character)
    unlockChar()
end

local function tryTouch(coin, root)
    if typeof(firetouchinterest) ~= "function" then return end
    for _, p in ipairs({ coin, coin.Parent }) do
        if typeof(p) == "Instance" and p:IsA("BasePart") then
            pcall(function()
                firetouchinterest(root, p, 0)
                firetouchinterest(root, p, 1)
            end)
        end
    end
end

--------------------------------------------------------------------
-- GUI: конструктор
--------------------------------------------------------------------
local function create(class, props, children)
    local inst = Instance.new(class)
    local parent
    for k, v in pairs(props or {}) do
        if k == "Parent" then parent = v else inst[k] = v end
    end
    for _, ch in ipairs(children or {}) do ch.Parent = inst end
    if parent then inst.Parent = parent end
    return inst
end

local function corner(r)
    return create("UICorner", { CornerRadius = UDim.new(0, r) })
end

local function stroke(color, thickness)
    return create("UIStroke", {
        Color = color,
        Thickness = thickness or 1,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    })
end

local function gradient(c1, c2, rot)
    return create("UIGradient", { Color = ColorSequence.new(c1, c2), Rotation = rot or 0 })
end

local gui = create("ScreenGui", {
    Name = "CoinAutoFarmGUI",
    ResetOnSpawn = false,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    DisplayOrder = 999,
})

do
    local ok = false
    if typeof(gethui) == "function" then
        ok = pcall(function() gui.Parent = gethui() end)
    end
    if not ok or not gui.Parent then
        ok = pcall(function() gui.Parent = game:GetService("CoreGui") end)
    end
    if not ok or not gui.Parent then
        gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
    end
end

local WIDTH, HEIGHT_MIN = 300, 42
local HEIGHT_FULL = 582
do
    local cam = Workspace.CurrentCamera
    if cam then
        HEIGHT_FULL = math.min(HEIGHT_FULL, math.max(cam.ViewportSize.Y - 40, 220))
    end
end

local main = create("Frame", {
    Name = "Main",
    Size = UDim2.fromOffset(WIDTH, HEIGHT_FULL),
    Position = UDim2.new(0, 20, 0.5, -HEIGHT_FULL / 2),
    BackgroundColor3 = Color3.new(1, 1, 1),
    BorderSizePixel = 0,
    ClipsDescendants = true,
    Parent = gui,
}, {
    corner(14),
    stroke(THEME.gold, 2),
    gradient(Color3.fromRGB(118, 16, 36), Color3.fromRGB(44, 6, 14), 90),
})

-- Плавное появление окна
local mainScale = create("UIScale", { Scale = 0.88, Parent = main })
TweenService:Create(mainScale, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()

-- Шапка
local header = create("Frame", {
    Name = "Header",
    Size = UDim2.new(1, 0, 0, 42),
    BackgroundColor3 = Color3.new(1, 1, 1),
    BorderSizePixel = 0,
    Parent = main,
}, { corner(14), gradient(THEME.hdr1, THEME.hdr2, 0) })

create("Frame", { -- закрываем нижние скругления шапки
    Size = UDim2.new(1, 0, 0, 14),
    Position = UDim2.new(0, 0, 1, -14),
    BackgroundColor3 = Color3.new(1, 1, 1),
    BorderSizePixel = 0,
    Parent = header,
}, { gradient(THEME.hdr1, THEME.hdr2, 0) })

create("TextLabel", {
    Size = UDim2.new(1, -90, 0, 18),
    Position = UDim2.fromOffset(14, 4),
    BackgroundTransparency = 1,
    Text = "COIN AUTOFARM",
    Font = Enum.Font.GothamBold,
    TextSize = 16,
    TextColor3 = Color3.new(1, 1, 1),
    TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 3,
    Parent = header,
})
create("TextLabel", {
    Size = UDim2.new(1, -90, 0, 12),
    Position = UDim2.fromOffset(14, 20),
    BackgroundTransparency = 1,
    Text = "Новогодняя версия",
    Font = Enum.Font.GothamMedium,
    TextSize = 10,
    TextColor3 = Color3.fromRGB(255, 225, 170),
    TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 3,
    Parent = header,
})

local function headerButton(text, xOffset)
    return create("TextButton", {
        Size = UDim2.fromOffset(28, 28),
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, xOffset, 0.5, 0),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 0.8,
        Text = text,
        Font = Enum.Font.GothamBold,
        TextSize = 16,
        TextColor3 = Color3.new(1, 1, 1),
        AutoButtonColor = true,
        ZIndex = 4,
        Parent = header,
    }, { corner(8) })
end

local closeBtn = headerButton("X", -8)
closeBtn.BackgroundColor3 = Color3.fromRGB(255, 110, 120)
closeBtn.BackgroundTransparency = 0.5
local minBtn = headerButton("-", -42)

-- Контент
local content = create("ScrollingFrame", {
    Name = "Content",
    Position = UDim2.fromOffset(0, 42),
    Size = UDim2.new(1, 0, 1, -42),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ScrollBarThickness = 3,
    ScrollBarImageColor3 = THEME.gold,
    CanvasSize = UDim2.new(0, 0, 0, 0),
    AutomaticCanvasSize = Enum.AutomaticSize.Y,
    ScrollingDirection = Enum.ScrollingDirection.Y,
    Parent = main,
}, {
    create("UIPadding", {
        PaddingTop = UDim.new(0, 12), PaddingBottom = UDim.new(0, 12),
        PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12),
    }),
    create("UIListLayout", {
        Padding = UDim.new(0, 8),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }),
})

local function makeCard(order, height)
    return create("Frame", {
        LayoutOrder = order,
        Size = UDim2.new(1, 0, 0, height),
        BackgroundColor3 = THEME.card,
        BackgroundTransparency = 0.15,
        BorderSizePixel = 0,
        Parent = content,
    }, { corner(10), stroke(THEME.stroke, 1), gradient(Color3.new(1, 1, 1), Color3.fromRGB(205, 180, 186), 90) })
end

-- Главный тумблер автофарма
local farmCard = makeCard(1, 52)

create("TextLabel", {
    Position = UDim2.new(0, 14, 0, 7),
    Size = UDim2.new(1, -90, 0, 20),
    BackgroundTransparency = 1,
    Text = "АВТОФАРМ",
    Font = Enum.Font.GothamBold,
    TextSize = 16,
    TextColor3 = THEME.text,
    TextXAlignment = Enum.TextXAlignment.Left,
    Parent = farmCard,
})
local farmSub = create("TextLabel", {
    Position = UDim2.new(0, 14, 0, 28),
    Size = UDim2.new(1, -90, 0, 16),
    BackgroundTransparency = 1,
    Text = "Выключен",
    Font = Enum.Font.GothamMedium,
    TextSize = 12,
    TextColor3 = THEME.sub,
    TextXAlignment = Enum.TextXAlignment.Left,
    Parent = farmCard,
})
local farmSwitch = create("Frame", {
    AnchorPoint = Vector2.new(1, 0.5),
    Position = UDim2.new(1, -14, 0.5, 0),
    Size = UDim2.fromOffset(60, 30),
    BackgroundColor3 = THEME.off,
    BorderSizePixel = 0,
    Parent = farmCard,
}, { corner(15), create("UIStroke", { Name = "Glow", Color = THEME.green, Thickness = 2, Transparency = 1 }) })
local farmKnob = create("Frame", {
    AnchorPoint = Vector2.new(0, 0.5),
    Position = UDim2.new(0, 4, 0.5, 0),
    Size = UDim2.fromOffset(22, 22),
    BackgroundColor3 = Color3.new(1, 1, 1),
    BorderSizePixel = 0,
    Parent = farmSwitch,
}, { corner(11) })
local farmHit = create("TextButton", { -- вся карточка кликабельна
    Size = UDim2.fromScale(1, 1),
    BackgroundTransparency = 1,
    Text = "",
    ZIndex = 10,
    Parent = farmCard,
})

local function renderFarmSwitch(on, animate)
    local info = TweenInfo.new(animate and 0.2 or 0, Enum.EasingStyle.Quad)
    TweenService:Create(farmSwitch, info, { BackgroundColor3 = on and THEME.green or THEME.off }):Play()
    TweenService:Create(farmKnob, info, {
        Position = on and UDim2.new(0, 34, 0.5, 0) or UDim2.new(0, 4, 0.5, 0),
    }):Play()
    local glow = farmSwitch:FindFirstChild("Glow")
    if glow then TweenService:Create(glow, info, { Transparency = on and 0.15 or 1 }):Play() end
    farmSub.Text = on and "Включён" or "Выключен"
    farmSub.TextColor3 = on and THEME.green or THEME.sub
end
renderFarmSwitch(false, false)

-- Карточка статуса
local statusCard = makeCard(2, 80)

local function statusRow(index, name)
    local y = 10 + (index - 1) * 22
    create("TextLabel", {
        Position = UDim2.new(0, index == 1 and 26 or 12, 0, y),
        Size = UDim2.new(0.4, 0, 0, 20),
        BackgroundTransparency = 1,
        Text = name,
        Font = Enum.Font.GothamMedium,
        TextSize = 13,
        TextColor3 = THEME.sub,
        TextXAlignment = Enum.TextXAlignment.Left,
        Parent = statusCard,
    })
    return create("TextLabel", {
        Position = UDim2.new(0.4, 0, 0, y),
        Size = UDim2.new(0.6, -12, 0, 20),
        BackgroundTransparency = 1,
        Text = "—",
        Font = Enum.Font.GothamBold,
        TextSize = 13,
        TextColor3 = THEME.text,
        TextXAlignment = Enum.TextXAlignment.Right,
        Parent = statusCard,
    })
end

local statusDot = create("Frame", {
    Position = UDim2.new(0, 12, 0, 16),
    Size = UDim2.fromOffset(8, 8),
    BackgroundColor3 = THEME.sub,
    BorderSizePixel = 0,
    Parent = statusCard,
}, { corner(4) })
local statusLabel = statusRow(1, "Статус")
local targetLabel = statusRow(2, "До монеты")
local collectedLabel = statusRow(3, "Собрано")

local function setStatus(text, color)
    if statusLabel.Text ~= text then statusLabel.Text = text end
    local c = color or THEME.text
    if statusLabel.TextColor3 ~= c then
        statusLabel.TextColor3 = c
        statusDot.BackgroundColor3 = c
    end
end

local function setTargetText(text)
    if targetLabel.Text ~= text then targetLabel.Text = text end
end

setStatus("Выключен", THEME.sub)
collectedLabel.Text = "0"

-- Карточка скорости
local speedCard = makeCard(3, 76)

create("TextLabel", {
    Position = UDim2.new(0, 12, 0, 8),
    Size = UDim2.new(0.6, 0, 0, 20),
    BackgroundTransparency = 1,
    Text = "Скорость полёта",
    Font = Enum.Font.GothamMedium,
    TextSize = 13,
    TextColor3 = THEME.text,
    TextXAlignment = Enum.TextXAlignment.Left,
    Parent = speedCard,
})

local speedValue = create("TextLabel", {
    Position = UDim2.new(0.4, 0, 0, 8),
    Size = UDim2.new(0.6, -12, 0, 20),
    BackgroundTransparency = 1,
    Text = "16 ст/с",
    Font = Enum.Font.GothamBold,
    TextSize = 14,
    TextColor3 = THEME.accent2,
    TextXAlignment = Enum.TextXAlignment.Right,
    Parent = speedCard,
})

local track = create("Frame", {
    Position = UDim2.new(0, 12, 0, 42),
    Size = UDim2.new(1, -24, 0, 8),
    BackgroundColor3 = THEME.off,
    BorderSizePixel = 0,
    Parent = speedCard,
}, { corner(4) })

local fill = create("Frame", {
    Size = UDim2.new(0.5, 0, 1, 0),
    BackgroundColor3 = Color3.new(1, 1, 1),
    BorderSizePixel = 0,
    Parent = track,
}, { corner(4), gradient(THEME.accent, THEME.accent2, 0) })

local function fractionOf(v)
    return (v - CFG.MinSpeed) / (CFG.MaxSpeed - CFG.MinSpeed)
end

-- метка "обычная скорость 16"
create("Frame", {
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.new(fractionOf(16), 0, 0.5, 0),
    Size = UDim2.fromOffset(2, 14),
    BackgroundColor3 = THEME.sub,
    BorderSizePixel = 0,
    ZIndex = 2,
    Parent = track,
})

local function tickLabel(text, x, anchorX)
    create("TextLabel", {
        AnchorPoint = Vector2.new(anchorX, 0),
        Position = UDim2.new(x, 0, 1, 7),
        Size = UDim2.fromOffset(40, 12),
        BackgroundTransparency = 1,
        Text = text,
        Font = Enum.Font.Gotham,
        TextSize = 11,
        TextColor3 = THEME.sub,
        Parent = track,
    })
end
tickLabel("1", 0, 0)
tickLabel("16", fractionOf(16), 0.5)
tickLabel("30", 1, 1)

local knob = create("Frame", {
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.new(0.5, 0, 0.5, 0),
    Size = UDim2.fromOffset(20, 20),
    BackgroundColor3 = Color3.new(1, 1, 1),
    BorderSizePixel = 0,
    ZIndex = 3,
    Parent = track,
}, { corner(10), stroke(THEME.accent, 2) })

local hit = create("TextButton", {
    Position = UDim2.new(0, 6, 0, 28),
    Size = UDim2.new(1, -12, 0, 34),
    BackgroundTransparency = 1,
    Text = "",
    ZIndex = 5,
    Parent = speedCard,
})

local function setSpeed(v)
    v = math.clamp(math.floor(v + 0.5), CFG.MinSpeed, CFG.MaxSpeed)
    State.Speed = v
    local f = fractionOf(v)
    fill.Size = UDim2.new(f, 0, 1, 0)
    knob.Position = UDim2.new(f, 0, 0.5, 0)
    speedValue.Text = v .. " ст/с"
end
setSpeed(CFG.DefaultSpeed)

local function speedFromX(x)
    local rel = math.clamp((x - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
    setSpeed(CFG.MinSpeed + rel * (CFG.MaxSpeed - CFG.MinSpeed))
end

local sliding, slideInput = false, nil
bind(hit.InputBegan, function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        sliding = true
        slideInput = input
        content.ScrollingEnabled = false
        speedFromX(input.Position.X)
        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then
                sliding = false
                content.ScrollingEnabled = true
            end
        end)
    end
end)
bind(UserInputService.InputChanged, function(input)
    if sliding and (input == slideInput or input.UserInputType == Enum.UserInputType.MouseMovement) then
        speedFromX(input.Position.X)
    end
end)

-- Карточка переключателей
local toggleCard = makeCard(4, 138)

local function makeToggle(y, text, default, callback)
    local row = create("Frame", {
        Position = UDim2.new(0, 12, 0, y),
        Size = UDim2.new(1, -24, 0, 26),
        BackgroundTransparency = 1,
        Parent = toggleCard,
    })
    create("TextLabel", {
        Size = UDim2.new(1, -54, 1, 0),
        BackgroundTransparency = 1,
        Text = text,
        Font = Enum.Font.GothamMedium,
        TextSize = 13,
        TextScaled = true,
        TextColor3 = THEME.text,
        TextXAlignment = Enum.TextXAlignment.Left,
        Parent = row,
    }, { create("UITextSizeConstraint", { MaxTextSize = 13 }) })
    local sw = create("TextButton", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, 0, 0.5, 0),
        Size = UDim2.fromOffset(44, 22),
        BackgroundColor3 = THEME.off,
        Text = "",
        AutoButtonColor = false,
        Parent = row,
    }, { corner(11) })
    local knob2 = create("Frame", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 3, 0.5, 0),
        Size = UDim2.fromOffset(16, 16),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        Parent = sw,
    }, { corner(8) })

    local value = default
    local function render(animate)
        local info = TweenInfo.new(animate and 0.18 or 0, Enum.EasingStyle.Quad)
        TweenService:Create(sw, info, { BackgroundColor3 = value and THEME.accent or THEME.off }):Play()
        TweenService:Create(knob2, info, {
            Position = value and UDim2.new(0, 25, 0.5, 0) or UDim2.new(0, 3, 0.5, 0),
        }):Play()
    end
    bind(sw.Activated, function()
        value = not value
        render(true)
        callback(value)
    end)
    render(false)
    callback(value)
end

makeToggle(8, "Только в раунде (роль + жив)", State.RoundOnly, function(v) State.RoundOnly = v end)
makeToggle(40, "Shoot murderer (when full bag)", State.ShootOnFull, function(v) State.ShootOnFull = v end)
makeToggle(72, "Auto grab gun", State.AutoGrab, function(v) State.AutoGrab = v end)
makeToggle(104, "Kill all (when full bag)", State.KillOnFull, function(v) State.KillOnFull = v end)

--------------------------------------------------------------------
-- ВКЛ / ВЫКЛ
--------------------------------------------------------------------
local function setEnabled(v)
    State.Enabled = v
    renderFarmSwitch(v, true) -- тумблер синхронизируется и при автоостановке
    if v then
        setStatus("Запуск...", THEME.yellow)
    else
        State.Target = nil
        State.LastPos = nil
        endFlight()
        arrivedAt = nil
        local root, hum = getRoot()
        if hum then hum.PlatformStand = false end
        if root then root.AssemblyLinearVelocity = Vector3.zero end
        restoreAnim(LocalPlayer.Character) unlockChar()
        setStatus("Выключен", THEME.sub)
        setTargetText("—")
    end
end

bind(farmHit.Activated, function()
    setEnabled(not State.Enabled)
end)

--------------------------------------------------------------------
-- НОВОГОДНИЙ СЧЁТЧИК БАЛАНСА
--------------------------------------------------------------------
do
    local W, H = 276, 138
    local GOLD = Color3.fromRGB(255, 215, 120)
    local WHITE = Color3.new(1, 1, 1)

    local frame = create("Frame", {
        Name = "NewYearCounter",
        LayoutOrder = 0,
        Size = UDim2.new(1, 0, 0, H),
        BackgroundColor3 = WHITE,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        Parent = content,
    }, {
        corner(18),
        stroke(GOLD, 2),
        gradient(Color3.fromRGB(150, 24, 46), Color3.fromRGB(70, 8, 22), 90),
    })

    -- снег
    local rng = Random.new(7)
    local flakes = {}
    for _ = 1, 18 do
        local size = rng:NextInteger(2, 4)
        local fl = create("Frame", {
            Size = UDim2.fromOffset(size, size),
            BackgroundColor3 = WHITE,
            BackgroundTransparency = rng:NextNumber(0.1, 0.5),
            BorderSizePixel = 0,
            ZIndex = 1,
            Parent = frame,
        }, { corner(4) })
        table.insert(flakes, {
            f = fl,
            x = rng:NextNumber(0, W),
            y = rng:NextNumber(0, H),
            sp = rng:NextNumber(12, 30),
            ph = rng:NextNumber(0, 6.28),
        })
    end

    -- гирлянда: провод + мигающие лампочки
    local function swag(u)
        return 4 + 9 * math.abs(math.sin(3 * math.pi * u))
    end
    for i = 0, 70 do
        local u = i / 70
        create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromOffset(6 + (W - 12) * u, swag(u)),
            Size = UDim2.fromOffset(2, 2),
            BackgroundColor3 = Color3.fromRGB(30, 110, 70),
            BorderSizePixel = 0,
            ZIndex = 2,
            Parent = frame,
        })
    end
    local bulbColors = {
        Color3.fromRGB(240, 60, 70), Color3.fromRGB(70, 215, 115),
        Color3.fromRGB(255, 205, 80), Color3.fromRGB(80, 170, 255),
    }
    local bulbs = {}
    for i = 1, 12 do
        local u = (i - 0.5) / 12
        local b = create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0),
            Position = UDim2.fromOffset(6 + (W - 12) * u, swag(u) + 1),
            Size = UDim2.fromOffset(8, 11),
            BackgroundColor3 = bulbColors[(i - 1) % #bulbColors + 1],
            BorderSizePixel = 0,
            ZIndex = 3,
            Parent = frame,
        }, { corner(4) })
        table.insert(bulbs, b)
    end

    -- заголовок
    create("TextLabel", {
        Position = UDim2.new(0, 78, 0, 22),
        Size = UDim2.new(1, -92, 0, 14),
        BackgroundTransparency = 1,
        Text = "С НОВЫМ ГОДОМ!",
        Font = Enum.Font.GothamBold,
        TextSize = 11,
        TextColor3 = GOLD,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 4,
        Parent = frame,
    })

    -- монета: настоящий CoinVisual из игры (ViewportFrame). Пока модели нет - рисованная монета.
    local coin = create("Frame", {
        Position = UDim2.fromOffset(14, 40),
        Size = UDim2.fromOffset(54, 54),
        BackgroundColor3 = WHITE,
        BorderSizePixel = 0,
        ZIndex = 4,
        Parent = frame,
    }, {
        corner(27),
        stroke(Color3.fromRGB(255, 248, 200), 2),
        gradient(Color3.fromRGB(255, 238, 150), Color3.fromRGB(228, 165, 40), 90),
    })
    local coinLetter = create("TextLabel", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Text = "C",
        Font = Enum.Font.GothamBold,
        TextSize = 26,
        TextColor3 = Color3.fromRGB(150, 95, 10),
        ZIndex = 5,
        Parent = coin,
    })
    local viewport = create("ViewportFrame", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Ambient = Color3.fromRGB(185, 185, 185),
        LightColor = Color3.fromRGB(255, 255, 255),
        LightDirection = Vector3.new(-1, -1, -0.6),
        Visible = false,
        ZIndex = 5,
        Parent = coin,
    }, { corner(27) })
    local vpCam = create("Camera", { FieldOfView = 35, Parent = viewport })
    viewport.CurrentCamera = vpCam
    local vpCoin, vpBase, lastVpTry = nil, CFrame.new(), 0

    -- берём реальный CoinVisual с карты (по тегу), клонируем во ViewportFrame и крутим
    local function tryLoadCoinVisual()
        local src
        for _, d in ipairs(CollectionService:GetTagged(CFG.CoinVisualName)) do
            if d:IsA("BasePart") and d:IsDescendantOf(Workspace)
                and not d:GetAttribute("Collected") and not d:GetAttribute("Delete") then
                src = d
                break
            end
        end
        if not src then return end
        local ok, clone = pcall(function() return src:Clone() end)
        if not ok or not clone then return end
        for _, d in ipairs(clone:GetDescendants()) do
            if d:IsA("BaseScript") or d:IsA("Sound") then
                d:Destroy()
            elseif d:IsA("BasePart") or d:IsA("Decal") or d:IsA("Texture") then
                d.Transparency = 0
            end
        end
        clone.Transparency = 0
        clone.Anchored = true
        clone.CanCollide = false
        vpBase = src.CFrame.Rotation
        clone.CFrame = CFrame.new(0, 0, 0) * vpBase
        clone.Parent = viewport

        local size = clone.Size
        local maxDim = math.max(size.X, size.Y, size.Z, 0.1)
        local dist = maxDim * 1.8
        vpCam.CFrame = CFrame.lookAt(Vector3.new(0, maxDim * 0.18, dist), Vector3.zero)
        vpCoin = clone

        viewport.Visible = true
        coin.BackgroundTransparency = 1
        coinLetter.Visible = false
        local ring = coin:FindFirstChildOfClass("UIStroke")
        if ring then ring.Transparency = 0.45 end
    end

    -- шапка Санты поверх монеты
    create("Frame", {
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 4, 0, 13),
        Size = UDim2.fromOffset(38, 22),
        Rotation = -12,
        BackgroundColor3 = Color3.fromRGB(225, 40, 55),
        BorderSizePixel = 0,
        ZIndex = 7,
        Parent = coin,
    }, { corner(11) })
    create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0, 12),
        Size = UDim2.fromOffset(50, 10),
        Rotation = -12,
        BackgroundColor3 = WHITE,
        BorderSizePixel = 0,
        ZIndex = 8,
        Parent = coin,
    }, { corner(5) })
    create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, -18, 0, -7),
        Size = UDim2.fromOffset(13, 13),
        BackgroundColor3 = WHITE,
        BorderSizePixel = 0,
        ZIndex = 8,
        Parent = coin,
    }, { corner(7) })

    -- число
    local numLabel = create("TextLabel", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 78, 0, 58),
        Size = UDim2.new(1, -92, 0, 36),
        BackgroundTransparency = 1,
        Text = "0",
        RichText = true,
        Font = Enum.Font.GothamBold,
        TextSize = 30,
        TextColor3 = WHITE,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 4,
        Parent = frame,
    })
    local numScale = create("UIScale", { Scale = 1, Parent = numLabel })

    -- полоска прогресса в виде леденца
    local track = create("Frame", {
        Position = UDim2.new(0, 78, 0, 82),
        Size = UDim2.new(1, -92, 0, 10),
        BackgroundColor3 = Color3.fromRGB(44, 8, 16),
        BorderSizePixel = 0,
        ZIndex = 4,
        Parent = frame,
    }, { corner(5), stroke(Color3.fromRGB(190, 70, 85), 1) })
    local fill = create("Frame", {
        Size = UDim2.new(0, 0, 1, 0),
        BackgroundColor3 = WHITE,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        ZIndex = 5,
        Parent = track,
    }, { corner(5) })
    local stripes = {}
    do
        local red, n = Color3.fromRGB(230, 50, 60), 8
        for i = 0, n - 1 do
            local c = (i % 2 == 0) and red or WHITE
            table.insert(stripes, ColorSequenceKeypoint.new(i == 0 and 0 or i / n + 0.001, c))
            table.insert(stripes, ColorSequenceKeypoint.new(i == n - 1 and 1 or (i + 1) / n - 0.001, c))
        end
    end
    create("Frame", {
        Size = UDim2.fromOffset(W - 92, 10),
        BackgroundColor3 = WHITE,
        BorderSizePixel = 0,
        ZIndex = 5,
        Parent = fill,
    }, { create("UIGradient", { Color = ColorSequence.new(stripes), Rotation = 45 }) })

    -- сумма в профиле: крупная панель
    local walletPanel = create("Frame", {
        Position = UDim2.new(0, 14, 0, 102),
        Size = UDim2.new(1, -28, 0, 30),
        BackgroundColor3 = Color3.fromRGB(44, 8, 16),
        BackgroundTransparency = 0.15,
        BorderSizePixel = 0,
        ZIndex = 4,
        Parent = frame,
    }, { corner(10), stroke(GOLD, 1.5) })
    local bagLabel = create("TextLabel", { -- подпись: "Профиль · Монеты"
        Position = UDim2.new(0, 10, 0, 0),
        Size = UDim2.new(0.5, -10, 1, 0),
        BackgroundTransparency = 1,
        Text = "Профиль",
        Font = Enum.Font.GothamBold,
        TextSize = 12,
        TextScaled = true,
        TextColor3 = Color3.fromRGB(255, 205, 210),
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 5,
        Parent = walletPanel,
    }, { create("UITextSizeConstraint", { MaxTextSize = 12 }) })
    local nameLabel = create("TextLabel", { -- сумма в профиле
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -10, 0.5, 0),
        Size = UDim2.new(0.55, 0, 1, -4),
        BackgroundTransparency = 1,
        Text = "-",
        Font = Enum.Font.GothamBold,
        TextSize = 22,
        TextScaled = true,
        TextColor3 = GOLD,
        TextXAlignment = Enum.TextXAlignment.Right,
        ZIndex = 5,
        Parent = walletPanel,
    }, { create("UITextSizeConstraint", { MaxTextSize = 22 }) })
    local totalLabel = create("TextLabel", { -- "Всего: N" / "Мешок полон!"
        Position = UDim2.new(0, 78, 0, 22),
        Size = UDim2.new(1, -92, 0, 14),
        BackgroundTransparency = 1,
        Text = "",
        Font = Enum.Font.GothamMedium,
        TextSize = 11,
        TextColor3 = Color3.fromRGB(255, 205, 210),
        TextXAlignment = Enum.TextXAlignment.Right,
        ZIndex = 4,
        Parent = frame,
    })
    local function commafy(n)
        local str, k = tostring(math.floor(n)), nil
        repeat
            str, k = str:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
        until k == 0
        return str
    end

    local BAG_NAMES = { Coin = "Монеты", Candy = "Конфеты", BeachBall = "Мячи" }

    -- анимация и обновление значений
    local t, acc = 0, 0
    local lastC, lastM, lastName, lastTotalText = -1, -1, nil, nil
    local lastWallet = false
    local walletT, walletVal = 0, nil
    bind(RunService.Heartbeat, function(dt)
        if not content.Visible or not gui.Enabled then return end
        acc += dt
        if acc < 1 / 30 then return end
        dt, acc = acc, 0
        t += dt

        if vpCoin then
            vpCoin.CFrame = CFrame.new(0, 0, 0) * vpBase * CFrame.Angles(0, t * 2.2, 0)
        elseif t - lastVpTry > 1.5 then
            lastVpTry = t
            tryLoadCoinVisual()
        end

        for _, fl in ipairs(flakes) do
            fl.y += fl.sp * dt
            if fl.y > H then
                fl.y = -6
                fl.x = rng:NextNumber(0, W)
            end
            fl.f.Position = UDim2.fromOffset(fl.x + math.sin(t * 1.5 + fl.ph) * 6, fl.y)
        end
        for i, b in ipairs(bulbs) do
            b.BackgroundTransparency = 0.6 * (0.5 + 0.5 * math.sin(t * 3 + i * 1.3))
        end

        local count = eventHooked and State.BagCount or State.Collected
        local max = eventHooked and State.BagMax or 0
        local full = max > 0 and count >= max

        if count ~= lastC or max ~= lastM then
            local old = lastC
            lastC, lastM = count, max
            local color = full and "#FFD778" or "#FFFFFF"
            if max > 0 then
                numLabel.Text = string.format(
                    '<font size="30" color="%s">%d</font><font size="15" color="#FFC9CF">  / %d</font>',
                    color, count, max)
            else
                numLabel.Text = string.format('<font size="30" color="%s">%d</font>', color, count)
            end
            local frac = max > 0 and math.clamp(count / max, 0, 1) or 0
            TweenService:Create(fill, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
                Size = UDim2.new(frac, 0, 1, 0),
            }):Play()
            if old >= 0 and count > old then
                numScale.Scale = 1.3
                TweenService:Create(numScale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
                    Scale = 1,
                }):Play()
            end
        end

        local name = BAG_NAMES[State.BagName] or (State.BagName ~= "" and State.BagName) or "Монеты"
        if name ~= lastName then
            lastName = name
            bagLabel.Text = "Профиль · " .. name
        end
        local nowc = os.clock()
        if nowc - walletT > 0.5 then
            walletT = nowc
            walletVal = getWallet() -- баланс в профиле
        end
        local wallet = walletVal
        if wallet ~= lastWallet then
            lastWallet = wallet
            nameLabel.Text = wallet and commafy(wallet) or "-"
        end
        local totalText = full and "Мешок полон!" or ("Всего: " .. State.Collected)
        if totalText ~= lastTotalText then
            lastTotalText = totalText
            totalLabel.Text = totalText
            totalLabel.TextColor3 = full and GOLD or Color3.fromRGB(255, 205, 210)
        end
    end)
end

--------------------------------------------------------------------
-- ДЕКОР: снег по всему окну и гирлянда в шапке
--------------------------------------------------------------------
do
    local rng = Random.new(21)
    local flakes = {}
    for _ = 1, 34 do
        local size = rng:NextInteger(2, 5)
        local fl = create("Frame", {
            Size = UDim2.fromOffset(size, size),
            BackgroundColor3 = Color3.new(1, 1, 1),
            BackgroundTransparency = rng:NextNumber(0.15, 0.55),
            BorderSizePixel = 0,
            ZIndex = 0,
            Parent = main,
        }, { corner(5) })
        table.insert(flakes, {
            f = fl,
            x = rng:NextNumber(0, WIDTH),
            y = rng:NextNumber(0, HEIGHT_FULL),
            sp = rng:NextNumber(14, 34),
            ph = rng:NextNumber(0, 6.28),
        })
    end

    local bulbColors = {
        Color3.fromRGB(255, 215, 120), Color3.fromRGB(70, 215, 120),
        Color3.fromRGB(255, 255, 255), Color3.fromRGB(120, 190, 255),
    }
    local bulbs = {}
    for i = 1, 18 do
        local u = (i - 0.5) / 18
        table.insert(bulbs, create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0),
            Position = UDim2.new(u, 0, 0, 33 + 2 * math.abs(math.sin(u * math.pi * 6))),
            Size = UDim2.fromOffset(6, 8),
            BackgroundColor3 = bulbColors[(i - 1) % #bulbColors + 1],
            BorderSizePixel = 0,
            ZIndex = 4,
            Parent = header,
        }, { corner(3) }))
    end

    local t, acc = 0, 0
    bind(RunService.Heartbeat, function(dt)
        if not gui.Enabled or not content.Visible then return end
        acc += dt
        if acc < 1 / 30 then return end
        dt, acc = acc, 0
        t += dt
        local h = main.AbsoluteSize.Y
        for _, fl in ipairs(flakes) do
            fl.y += fl.sp * dt
            if fl.y > h then
                fl.y = -6
                fl.x = rng:NextNumber(0, WIDTH)
            end
            fl.f.Position = UDim2.fromOffset(fl.x + math.sin(t * 1.3 + fl.ph) * 8, fl.y)
        end
        for i, b in ipairs(bulbs) do
            b.BackgroundTransparency = 0.55 * (0.5 + 0.5 * math.sin(t * 3.2 + i * 1.1))
        end
        statusDot.BackgroundTransparency = State.Enabled and (0.45 * (0.5 + 0.5 * math.sin(t * 5))) or 0.25
    end)
end

--------------------------------------------------------------------
-- ОКНО: перетаскивание, сворачивание, закрытие
--------------------------------------------------------------------
local dragging, dragInput, dragStart, startPos = false, nil, nil, nil
bind(header.InputBegan, function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragInput = input
        dragStart = input.Position
        startPos = main.Position
        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then
                dragging = false
            end
        end)
    end
end)
bind(UserInputService.InputChanged, function(input)
    if dragging and (input == dragInput or input.UserInputType == Enum.UserInputType.MouseMovement) then
        local d = input.Position - dragStart
        main.Position = UDim2.new(
            startPos.X.Scale, startPos.X.Offset + d.X,
            startPos.Y.Scale, startPos.Y.Offset + d.Y
        )
    end
end)

local minimized = false
bind(minBtn.Activated, function()
    minimized = not minimized
    content.Visible = not minimized
    minBtn.Text = minimized and "+" or "-"
    TweenService:Create(main, TweenInfo.new(0.2, Enum.EasingStyle.Quad), {
        Size = UDim2.fromOffset(WIDTH, minimized and HEIGHT_MIN or HEIGHT_FULL),
    }):Play()
end)

local function cleanup()
    State.Enabled = false
    endFlight()
    local _, hum = getRoot()
    if hum then hum.PlatformStand = false end
    restoreAnim(LocalPlayer.Character) unlockChar()
    for _, c in ipairs(conns) do
        pcall(function() c:Disconnect() end)
    end
    if gui then gui:Destroy() end
    _G.__CoinAutoFarmCleanup = nil
end
_G.__CoinAutoFarmCleanup = cleanup

bind(closeBtn.Activated, cleanup)

bind(UserInputService.InputBegan, function(input, processed)
    if not processed and input.KeyCode == Enum.KeyCode.RightShift then
        gui.Enabled = not gui.Enabled
    end
end)

--------------------------------------------------------------------
-- НОКЛИП
--------------------------------------------------------------------
local ncParts, ncChar, ncT = {}, nil, 0
bind(RunService.Stepped, function()
    if not (State.Enabled and State.Flying) then return end
    local char = LocalPlayer.Character
    if not char then return end
    local now = os.clock()
    if char ~= ncChar or now - ncT > 0.5 then
        ncChar, ncT = char, now
        ncParts = {}
        for _, p in ipairs(char:GetDescendants()) do
            if p:IsA("BasePart") then table.insert(ncParts, p) end
        end
    end
    for _, p in ipairs(ncParts) do
        if p.Parent and p.CanCollide then p.CanCollide = false end
    end
end)

--------------------------------------------------------------------
-- SHOOT MURDERER: стреляет в убийцу только при полном мешке
-- (логика предсказания прыжков / скорости / ре-прыжка из присланного скрипта)
--------------------------------------------------------------------
do
    local SHOOT = {
        ShotCooldown = 0.65,
        TapDebounce = 0.14,
        MaxLeadTime = 0.5,
        PingLeadScale = 1.0, -- упреждение на пинг (сервер видит цель дальше, чем мы)
        InterpDelay = 0.07,  -- задержка интерполяции чужих персонажей
        AimMargin = 0.18,    -- целимся ближе к центру части тела
        MinLeadTime = 0.015,
        BulletSpeed = 1200,
        MaxShotDistance = 350,
        GravityInfluence = 1.0,
        RejumpWindow = 0.22,
        RejumpBlend = 0.70,
        JumpImpulseBlend = 0.55,
        HorizontalAccelBlend = 0.25,
        MaxVerticalOffset = 32,
        MaxHorizontalOffset = 45,
        FloorRayDepth = 12,
    }

    local function getChar() return LocalPlayer.Character end
    local function getHum()
        local c = getChar()
        return c and c:FindFirstChildOfClass("Humanoid")
    end

    local roundData = {}
    local velHist = setmetatable({}, { __mode = "k" })
    local motionState = setmetatable({}, { __mode = "k" })
    local lastShotT, lastTapT, busy = 0, 0, false
    local cachedMurd, cachedMurdT = nil, 0
    local cachedParts, cachedPartsChar, cachedPartsT = {}, nil, 0

    local function isMurdRole(r)
        if type(r) ~= "string" then return false end
        local l = string.lower(r)
        return l == "murderer" or l == "murder" or l == "killer"
    end

    local function isDead(e)
        return type(e) == "table" and (e.Dead == true or e.IsDead == true or e.Eliminated == true)
    end

    local function aliveChar(c)
        if not c or not c.Parent then return false end
        local h = c:FindFirstChildOfClass("Humanoid")
        if not h or h.Health <= 0 then return false end
        return (c:FindFirstChild("HumanoidRootPart") or c:FindFirstChild("LowerTorso")
            or c:FindFirstChild("UpperTorso") or c:FindFirstChild("Torso")) ~= nil
    end

    local function upsertEntry(keyOrPlr, data)
        if type(data) ~= "table" then return end
        local plr, keyName = nil, nil
        if typeof(keyOrPlr) == "Instance" and keyOrPlr:IsA("Player") then
            plr = keyOrPlr
            keyName = keyOrPlr.Name
        elseif type(keyOrPlr) == "number" then
            for _, pl in ipairs(Players:GetPlayers()) do
                if pl.UserId == keyOrPlr then plr = pl keyName = pl.Name break end
            end
        elseif type(keyOrPlr) == "string" then
            keyName = keyOrPlr
            plr = Players:FindFirstChild(keyOrPlr)
        end
        if not plr and type(data.UserId) == "number" then
            for _, pl in ipairs(Players:GetPlayers()) do
                if pl.UserId == data.UserId then plr = pl break end
            end
        end
        if not plr and type(data.PlayerName) == "string" then
            plr = Players:FindFirstChild(data.PlayerName)
        end
        if plr then keyName = plr.Name end
        if not keyName or keyName == "" then return end

        local ex = roundData[keyName] or {}
        for k, v in pairs(data) do ex[k] = v end
        if plr then
            ex.Player = plr
            ex.PlayerName = ex.PlayerName or plr.Name
            ex.UserId = ex.UserId or plr.UserId
        end
        roundData[keyName] = ex
    end

    local function parsePayload(pl)
        if type(pl) ~= "table" then return end
        if pl.Role ~= nil or pl.role ~= nil or pl.Dead ~= nil or pl.PlayerName ~= nil or pl.UserId ~= nil then
            local m = table.clone(pl)
            if m.Role == nil then m.Role = m.role end
            upsertEntry(m.PlayerName or m.Name or m.UserId, m)
            return
        end
        for k, v in pairs(pl) do
            if type(v) == "table" then
                local m = table.clone(v)
                if m.Role == nil then m.Role = m.role end
                upsertEntry(k, m)
            end
        end
    end

    task.spawn(function()
        local rf = ReplicatedStorage:WaitForChild("Remotes", 15)
        local gf = rf and rf:WaitForChild("Gameplay", 15)
        local ev = gf and gf:WaitForChild("PlayerDataChanged", 15)
        if ev and ev:IsA("RemoteEvent") then
            bind(ev.OnClientEvent, function(...)
                local args = { ... }
                if #args == 1 and type(args[1]) == "table" then
                    parsePayload(args[1])
                elseif #args >= 2 and type(args[2]) == "table" then
                    local m = table.clone(args[2])
                    if m.Role == nil then m.Role = m.role end
                    upsertEntry(args[1], m)
                else
                    for _, it in ipairs(args) do
                        if type(it) == "table" then parsePayload(it) end
                    end
                end
            end)
        end
    end)

    local function getMurderer()
        local now = os.clock()
        if cachedMurd and (now - cachedMurdT) < 0.08 and aliveChar(cachedMurd) then
            return cachedMurd
        end
        for name, e in pairs(roundData) do
            if isMurdRole(e.Role) and not isDead(e) then
                local plr = e.Player
                if not plr and type(e.UserId) == "number" then
                    for _, pl in ipairs(Players:GetPlayers()) do
                        if pl.UserId == e.UserId then plr = pl break end
                    end
                end
                if not plr then plr = Players:FindFirstChild(e.PlayerName or name) end
                if plr and plr ~= LocalPlayer and aliveChar(plr.Character) then
                    cachedMurd = plr.Character
                    cachedMurdT = now
                    return plr.Character
                end
            end
        end
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer and aliveChar(plr.Character) then
                local bp = plr:FindFirstChild("Backpack")
                if plr.Character:FindFirstChild("Knife") or (bp and bp:FindFirstChild("Knife")) then
                    cachedMurd = plr.Character
                    cachedMurdT = now
                    return plr.Character
                end
            end
        end
        cachedMurd = nil
        return nil
    end

    local function clampInside(part, pos, margin)
        if not part or not part:IsA("BasePart") or not part.Parent then return pos end
        local f = math.clamp(margin or 0.36, 0.05, 0.45)
        local lp = part.CFrame:PointToObjectSpace(pos)
        return part.CFrame:PointToWorldSpace(Vector3.new(
            math.clamp(lp.X, -math.max(0.03, part.Size.X * f), math.max(0.03, part.Size.X * f)),
            math.clamp(lp.Y, -math.max(0.03, part.Size.Y * f), math.max(0.03, part.Size.Y * f)),
            math.clamp(lp.Z, -math.max(0.03, part.Size.Z * f), math.max(0.03, part.Size.Z * f))
        ))
    end

    local function getBodyParts(c)
        if not aliveChar(c) then return {} end
        local now = os.clock()
        if cachedPartsChar == c and (now - cachedPartsT) < 0.25 and #cachedParts > 0 then
            local okList = {}
            for _, pt in ipairs(cachedParts) do
                if pt and pt.Parent then table.insert(okList, pt) end
            end
            if #okList > 0 then return okList end
        end
        local prio = {
            LowerTorso = 1, UpperTorso = 2, Torso = 2, Head = 3,
            HumanoidRootPart = 4, LeftUpperArm = 5, RightUpperArm = 5,
            LeftUpperLeg = 6, RightUpperLeg = 6,
        }
        local list = {}
        for n, _ in pairs(prio) do
            local o = c:FindFirstChild(n)
            if o and o:IsA("BasePart") and o.Size.Magnitude > 0.01 then table.insert(list, o) end
        end
        table.sort(list, function(x, y) return (prio[x.Name] or 10) < (prio[y.Name] or 10) end)
        cachedPartsChar = c
        cachedPartsT = now
        cachedParts = list
        return list
    end

    local function isMapPart(hp, mc)
        if not hp or not hp:IsA("BasePart") or not hp.CanCollide or hp.Transparency >= 0.95 then return false end
        if (mc and hp:IsDescendantOf(mc)) or (getChar() and hp:IsDescendantOf(getChar())) then return false end
        local m = hp:FindFirstAncestorOfClass("Model")
        return not (m and Players:GetPlayerFromCharacter(m))
    end

    local function pointBlocked(pos, mc, excl)
        if not pos then return true end
        local op = OverlapParams.new()
        op.FilterType = Enum.RaycastFilterType.Exclude
        op.FilterDescendantsInstances = excl
        for _, hp in ipairs(Workspace:GetPartBoundsInRadius(pos, 0.14, op)) do
            if isMapPart(hp, mc) then return true end
        end
        return false
    end

    local function pathClear(orig, tgt, mc, excl)
        if not orig or not tgt or pointBlocked(tgt, mc, excl) then return false end
        local d = tgt - orig
        if d.Magnitude < 0.05 then return true end
        if d.Magnitude > SHOOT.MaxShotDistance then return false end
        local rp = RaycastParams.new()
        rp.FilterType = Enum.RaycastFilterType.Exclude
        rp.FilterDescendantsInstances = excl
        local res = Workspace:Raycast(orig, d, rp)
        return not (res and res.Instance and isMapPart(res.Instance, mc))
    end

    local function computeJumpVy(hum, measuredVy)
        local g = math.max(0, Workspace.Gravity) * SHOOT.GravityInfluence
        local theoreticalVy = 0
        if hum and g > 0 then
            if hum.UseJumpPower then
                if hum.JumpPower > 0 then theoreticalVy = hum.JumpPower end
            else
                if hum.JumpHeight > 0 then theoreticalVy = math.sqrt(2 * g * hum.JumpHeight) end
            end
        end
        if measuredVy > theoreticalVy then
            return measuredVy
        end
        if theoreticalVy > 0 and measuredVy > 1 then
            return theoreticalVy * (1 - SHOOT.JumpImpulseBlend) + measuredVy * SHOOT.JumpImpulseBlend
        end
        return math.max(theoreticalVy, measuredVy)
    end

    local function getFloorY(pos, mc, excl)
        local rp = RaycastParams.new()
        rp.FilterType = Enum.RaycastFilterType.Exclude
        rp.FilterDescendantsInstances = excl
        local res = Workspace:Raycast(pos, Vector3.new(0, -SHOOT.FloorRayDepth, 0), rp)
        if res and res.Instance and isMapPart(res.Instance, mc) then
            return res.Position.Y
        end
        return nil
    end

    local function predictPartPos(part, mc, hum, st, orig, excl)
        local h = velHist[part]
        local rawVel = part.AssemblyLinearVelocity
        local vel = rawVel
        if h and h.vel then
            if h.vel.Magnitude > rawVel.Magnitude then
                vel = rawVel:Lerp(h.vel, 0.72)
            else
                vel = rawVel:Lerp(h.vel, 0.35)
            end
        end

        local accel = (st and st.accel) or Vector3.zero
        local speed = math.max(50, SHOOT.BulletSpeed)
        local rel = part.Position - orig
        local okPing, ping = pcall(function() return LocalPlayer:GetNetworkPing() end)
        local pingLead = (okPing and type(ping) == "number") and ping * SHOOT.PingLeadScale or 0.06
        local t = math.clamp(rel.Magnitude / speed + pingLead + SHOOT.InterpDelay, SHOOT.MinLeadTime, SHOOT.MaxLeadTime)

        local dx = vel.X * t + 0.5 * accel.X * SHOOT.HorizontalAccelBlend * t * t
        local dz = vel.Z * t + 0.5 * accel.Z * SHOOT.HorizontalAccelBlend * t * t
        dx = math.clamp(dx, -SHOOT.MaxHorizontalOffset, SHOOT.MaxHorizontalOffset)
        dz = math.clamp(dz, -SHOOT.MaxHorizontalOffset, SHOOT.MaxHorizontalOffset)

        local g = math.max(0, Workspace.Gravity) * SHOOT.GravityInfluence
        local now = os.clock()
        local vy = vel.Y
        local dy = 0

        local grounded = (st and st.grounded) or false
        local timeSinceLand = st and st.lastLandT and (now - st.lastLandT) or 999
        local jumpVy = computeJumpVy(hum, (st and st.lastJumpVy) or 0)

        if grounded and timeSinceLand <= SHOOT.RejumpWindow and jumpVy > 1 then
            local fallDy = vy * t - 0.5 * g * t * t
            local rejumpDy = jumpVy * t - 0.5 * g * t * t
            if rejumpDy < 0 then rejumpDy = 0 end
            local weight = SHOOT.RejumpBlend * (1 - (timeSinceLand / SHOOT.RejumpWindow))
            dy = fallDy * (1 - weight) + rejumpDy * weight
        elseif not grounded and vy < -4 and jumpVy > 1 and st and st.wasFalling then
            local floorY = getFloorY(part.Position, mc, excl)
            if floorY then
                local distToFloor = math.max(0, (part.Position.Y - 2.6) - floorY)
                local tLand = (vy < 0 and g > 0)
                    and (math.max(0, -vy - math.sqrt(math.max(0, vy * vy - 2 * g * distToFloor))) / g) or 999
                if tLand > 0 and tLand < t then
                    local remT = t - tLand
                    local landDy = -distToFloor
                    local bounceDy = math.max(0, jumpVy * remT - 0.5 * g * remT * remT)
                    dy = landDy + bounceDy * SHOOT.RejumpBlend
                else
                    dy = vy * t - 0.5 * g * t * t
                end
            else
                dy = vy * t - 0.5 * g * t * t
            end
        else
            dy = vy * t - 0.5 * g * t * t
        end

        dy = math.clamp(dy, -SHOOT.MaxVerticalOffset, SHOOT.MaxVerticalOffset)
        return part.Position + Vector3.new(dx, dy, dz)
    end

    local function pickShot(mc)
        local lt = mc:FindFirstChild("LowerTorso") or mc:FindFirstChild("Torso")
            or mc:FindFirstChild("HumanoidRootPart") or mc:FindFirstChild("UpperTorso")
        if not lt or not lt:IsA("BasePart") then return nil, nil end
        local orig = clampInside(lt, lt.CFrame:PointToWorldSpace(Vector3.new(0, -lt.Size.Y * 0.35, 0)), 0.40)
        local hum = mc:FindFirstChildOfClass("Humanoid")
        local st = motionState[mc]
        local excl = {}
        if mc then table.insert(excl, mc) end
        if getChar() then table.insert(excl, getChar()) end

        for _, part in ipairs(getBodyParts(mc)) do
            local pred = predictPartPos(part, mc, hum, st, orig, excl)
            local tgt = clampInside(part, pred, SHOOT.AimMargin)
            if not pointBlocked(tgt, mc, excl) and pathClear(orig, tgt, mc, excl) then
                return orig, tgt
            end
        end
        return orig, clampInside(lt, lt.Position, 0.35)
    end

    local function findGun(cont)
        if not cont then return nil end
        local d = cont:FindFirstChild("Gun")
        if d and d:IsA("Tool") then return d end
        for _, o in ipairs(cont:GetDescendants()) do
            if o:IsA("Tool") and o.Name == "Gun" then return o end
        end
        return nil
    end

    local function ensureGun()
        local c, h, bp = getChar(), getHum(), LocalPlayer:FindFirstChild("Backpack")
        if not c or not h or h.Health <= 0 then return nil end
        local eq = findGun(c)
        if eq then return eq end
        local bg = findGun(bp)
        if not bg then return nil end
        h:EquipTool(bg)
        local el = 0
        while el < 0.5 do
            eq = findGun(c)
            if eq then return eq end
            el += RunService.Heartbeat:Wait()
        end
        return findGun(c)
    end

    -- ===== Безопасная точка: Gun, его Handle и правая рука не должны пересекаться со стенами =====
    local function shrink(size)
        return Vector3.new(math.max(size.X - 0.2, 0.05), math.max(size.Y - 0.2, 0.05), math.max(size.Z - 0.2, 0.05))
    end

    -- hard: пистолет (все его части, в т.ч. Handle) + правая рука; soft: тело (желательно тоже чисто)
    local function snapshotBoxes(gun, char)
        local hard, soft = {}, {}
        local function add(list, pt)
            if pt and pt:IsA("BasePart") then
                table.insert(list, { cf = pt.CFrame, size = shrink(pt.Size) })
            end
        end
        for _, d in ipairs(gun:GetDescendants()) do add(hard, d) end
        for _, n in ipairs({ "RightHand", "RightLowerArm", "RightUpperArm", "Right Arm" }) do
            add(hard, char:FindFirstChild(n))
        end
        for _, n in ipairs({ "HumanoidRootPart", "Head", "UpperTorso", "LowerTorso", "Torso" }) do
            add(soft, char:FindFirstChild(n))
        end
        return hard, soft
    end

    local function boxesHitMap(list, delta, op)
        for _, b in ipairs(list) do
            for _, hp in ipairs(Workspace:GetPartBoundsInBox(b.cf + delta, b.size, op)) do
                if isMapPart(hp, nil) then return true end
            end
        end
        return false
    end

    -- Если пистолет / рука задевают стену - телепортирует ближе всего к безопасной точке.
    -- Возвращает исходный CFrame (чтобы вернуться после выстрела) или nil, если телепорт не нужен.
    local function relocateClear(gun)
        local char = getChar()
        local root = char and char:FindFirstChild("HumanoidRootPart")
        if not root then return nil end
        RunService.Heartbeat:Wait() -- даём позе экипированного пистолета обновиться

        local hard, soft = snapshotBoxes(gun, char)
        if #hard == 0 then return nil end

        local op = OverlapParams.new()
        op.FilterType = Enum.RaycastFilterType.Exclude
        op.FilterDescendantsInstances = { char }
        if not boxesHitMap(hard, Vector3.zero, op) then
            return nil -- уже чисто
        end

        local rp = RaycastParams.new()
        rp.FilterType = Enum.RaycastFilterType.Exclude
        rp.FilterDescendantsInstances = { char }

        local cands = {}
        for _, r in ipairs({ 2, 3.5, 5, 7, 9, 12 }) do
            for step = 0, 15 do
                local ang = step / 16 * math.pi * 2
                for _, dy in ipairs({ 0, 2.5 }) do
                    table.insert(cands, Vector3.new(math.cos(ang) * r, dy, math.sin(ang) * r))
                end
            end
        end

        for pass = 1, 2 do -- 1: и пистолет/рука, и тело чисто; 2: достаточно пистолета и руки
            for i, delta in ipairs(cands) do
                if not boxesHitMap(hard, delta, op) and (pass == 2 or not boxesHitMap(soft, delta, op)) then
                    local res = Workspace:Raycast(root.Position + delta, Vector3.new(0, -8, 0), rp)
                    if res and res.Instance and isMapPart(res.Instance, nil) then
                        local saved = root.CFrame
                        root.CFrame = saved + delta
                        root.AssemblyLinearVelocity = Vector3.zero
                        root.AssemblyAngularVelocity = Vector3.zero
                        return saved
                    end
                end
                if i % 48 == 0 then RunService.Heartbeat:Wait() end
            end
        end
        return nil
    end

    local function shootMurderer()
        local now = os.clock()
        if busy or (now - lastTapT) < SHOOT.TapDebounce then return end
        lastTapT = now
        busy = true
        pcall(function()
            local gun = ensureGun()
            if gun and gun:IsA("Tool") then
                local rem = gun:FindFirstChild("Shoot")
                if not rem then
                    for _, desc in ipairs(gun:GetDescendants()) do
                        if desc:IsA("RemoteEvent") and desc.Name == "Shoot" then rem = desc break end
                    end
                end
                if rem and rem:IsA("RemoteEvent") and (now - lastShotT) >= SHOOT.ShotCooldown then
                    local mc = getMurderer()
                    if mc and gun.Parent == getChar() then
                        -- телепорт в точку, где Gun / Handle / рука не пересекаются со стеной
                        local savedCF = relocateClear(gun)
                        local o, tg = pickShot(mc)
                        if o and tg and aliveChar(mc) and gun.Parent == getChar() then
                            lastShotT = os.clock()
                            local look = (tg - o).Magnitude > 0.001 and tg or (o + Vector3.new(0, 0, -1))
                            rem:FireServer(CFrame.lookAt(o, look), CFrame.new(tg))
                        end
                        if savedCF then
                            task.wait(0.08) -- выстрел успевает уйти на сервер
                            local r2 = getChar() and getChar():FindFirstChild("HumanoidRootPart")
                            if r2 then
                                r2.CFrame = savedCF
                                r2.AssemblyLinearVelocity = Vector3.zero
                            end
                        end
                    end
                end
            end
        end)
        busy = false
    end

    -- слежение за движением убийцы (работает только пока тумблер включён)
    bind(RunService.Heartbeat, function(dt)
        if not State.ShootOnFull then return end
        local mc = getMurderer()
        if not mc then return end
        local now = os.clock()
        local sdt = math.clamp(dt or 0.016, 0.004, 0.08)

        local root = mc:FindFirstChild("HumanoidRootPart") or mc:FindFirstChild("LowerTorso") or mc:FindFirstChild("Torso")
        local hum = mc:FindFirstChildOfClass("Humanoid")
        local st = motionState[mc]
        if not st then
            st = {
                lastPos = root and root.Position or nil,
                lastVel = Vector3.zero,
                accel = Vector3.zero,
                grounded = true,
                wasFalling = false,
                lastLandT = 0,
                lastJumpVy = 0,
            }
            motionState[mc] = st
        end

        if root and root:IsA("BasePart") then
            local pos = root.Position
            local vel = root.AssemblyLinearVelocity
            if st.lastPos then
                local dispVel = (pos - st.lastPos) / sdt
                if dispVel.Magnitude < 260 then
                    vel = vel:Lerp(dispVel, 0.5)
                end
            end
            st.accel = (vel - st.lastVel) / sdt

            local state = hum and hum:GetState()
            local isAirState = state == Enum.HumanoidStateType.Freefall
                or state == Enum.HumanoidStateType.Jumping
                or state == Enum.HumanoidStateType.Flying

            local nowGrounded = not isAirState
            if hum and nowGrounded and math.abs(vel.Y) > 6 then
                local excl = { mc }
                if getChar() then table.insert(excl, getChar()) end
                if not getFloorY(pos, mc, excl) then
                    nowGrounded = false
                end
            end

            if not st.grounded and nowGrounded then
                st.lastLandT = now
            end
            if vel.Y > 4 and (st.grounded or (now - st.lastLandT) <= SHOOT.RejumpWindow) then
                if vel.Y > st.lastJumpVy then
                    st.lastJumpVy = vel.Y
                end
            end
            st.wasFalling = (not nowGrounded and vel.Y < -2)
            st.grounded = nowGrounded
            st.lastPos = pos
            st.lastVel = vel
        end

        for _, n in ipairs({ "LowerTorso", "UpperTorso", "Torso", "Head", "HumanoidRootPart" }) do
            local pt = mc:FindFirstChild(n)
            if pt and pt:IsA("BasePart") then
                local prev = velHist[pt]
                local vel = pt.AssemblyLinearVelocity
                if prev and prev.pos and (now - prev.t) > 0.002 and (now - prev.t) < 0.25 then
                    local sv = (pt.Position - prev.pos) / (now - prev.t)
                    if sv.Magnitude < 260 then vel = vel:Lerp(sv, 0.5) end
                end
                velHist[pt] = { pos = pt.Position, t = now, vel = vel, dt = sdt }
            end
        end
    end)

    -- триггер: тумблер включён + мешок полон (+ мы в раунде, если включён "Только в раунде")
    task.spawn(function()
        while gui and gui.Parent do
            task.wait(0.15)
            if State.ShootOnFull and isBagFull() then
                local ok = true
                if State.RoundOnly then ok = canFarmThisRound() end
                if ok then shootMurderer() end
            end
        end
    end)
end

--------------------------------------------------------------------
-- AUTO GRAB GUN: подбирает упавший пистолет (GunDrop), только если у нас есть роль и мы живы.
-- Без ragdoll: на время телепорта блокируем состояния Ragdoll / FallingDown / Physics, гасим скорость.
--------------------------------------------------------------------
do
    local GRAB = {
        ScanInterval = 0.1,
        FullScanEvery = 3,   -- полный поиск по карте не чаще, чем раз в N секунд
        Cooldown = 0.30,
        MaxAttempts = 5,
        ReturnDelay = 0.015,
        Offset = CFrame.new(0, 0.5, 0),
        NoRagdollHold = 0.4,
    }

    local function getChar() return LocalPlayer.Character end
    local function getRootPart()
        local c = getChar()
        return c and (c:FindFirstChild("HumanoidRootPart") or c:FindFirstChildWhichIsA("BasePart"))
    end

    local roundData = {}
    local dropAttempts = setmetatable({}, { __mode = "k" })
    local drops = {} -- кэш найденных GunDrop (раньше карта сканировалась каждые 0.07с - это лагало)
    local grabbing, lastGrabT, nextFullScan = false, 0, 0

    local function isDead(e)
        return type(e) == "table" and (e.Dead == true or e.IsDead == true or e.Eliminated == true)
    end

    local function aliveChar(c)
        if not c or not c.Parent then return false end
        local h = c:FindFirstChildOfClass("Humanoid")
        if not h or h.Health <= 0 then return false end
        return (c:FindFirstChild("HumanoidRootPart") or c:FindFirstChild("LowerTorso")
            or c:FindFirstChild("UpperTorso") or c:FindFirstChild("Torso")) ~= nil
    end

    -- роль есть (не пустая, не spectator/lobby) и мы отмечены как живые
    local function activeRoleAlive()
        if not aliveChar(getChar()) then return false end
        local role, dead
        local e = roundData[LocalPlayer.Name]
        if type(e) == "table" then
            role = type(e.Role) == "string" and e.Role or ""
            dead = isDead(e)
        else
            role, dead = getMyRoleAndDead()
        end
        if dead or role == "" then return false end
        local tr = string.match(string.lower(role), "^%s*(.-)%s*$")
        return tr ~= "" and tr ~= "spectator" and tr ~= "lobby" and tr ~= "none"
    end

    local function upsertEntry(keyOrPlr, data)
        if type(data) ~= "table" then return end
        local plr, keyName = nil, nil
        if typeof(keyOrPlr) == "Instance" and keyOrPlr:IsA("Player") then
            plr = keyOrPlr
            keyName = keyOrPlr.Name
        elseif type(keyOrPlr) == "number" then
            for _, pl in ipairs(Players:GetPlayers()) do
                if pl.UserId == keyOrPlr then plr = pl keyName = pl.Name break end
            end
        elseif type(keyOrPlr) == "string" then
            keyName = keyOrPlr
            plr = Players:FindFirstChild(keyOrPlr)
        end
        if plr then keyName = plr.Name end
        if not keyName or keyName == "" then return end

        local ex = roundData[keyName] or {}
        for k, v in pairs(data) do ex[k] = v end
        if plr then
            ex.Player = plr
            ex.PlayerName = ex.PlayerName or plr.Name
            ex.UserId = ex.UserId or plr.UserId
        end
        roundData[keyName] = ex
    end

    local function parsePayload(pl)
        if type(pl) ~= "table" then return end
        if pl.Role ~= nil or pl.role ~= nil or pl.Dead ~= nil or pl.PlayerName ~= nil or pl.UserId ~= nil then
            local m = table.clone(pl)
            if m.Role == nil then m.Role = m.role end
            upsertEntry(m.PlayerName or m.Name or m.UserId, m)
            return
        end
        for k, v in pairs(pl) do
            if type(v) == "table" then
                local m = table.clone(v)
                if m.Role == nil then m.Role = m.role end
                upsertEntry(k, m)
            end
        end
    end

    task.spawn(function()
        local rf = ReplicatedStorage:WaitForChild("Remotes", 15)
        local gf = rf and rf:WaitForChild("Gameplay", 15)
        local ev = gf and gf:WaitForChild("PlayerDataChanged", 15)
        if ev and ev:IsA("RemoteEvent") then
            bind(ev.OnClientEvent, function(...)
                local args = { ... }
                if #args == 1 and type(args[1]) == "table" then
                    parsePayload(args[1])
                elseif #args >= 2 and type(args[2]) == "table" then
                    local m = table.clone(args[2])
                    if m.Role == nil then m.Role = m.role end
                    upsertEntry(args[1], m)
                else
                    for _, it in ipairs(args) do
                        if type(it) == "table" then parsePayload(it) end
                    end
                end
            end)
        end
    end)

    local function hasGun()
        local c, bp = getChar(), LocalPlayer:FindFirstChild("Backpack")
        return (c and c:FindFirstChild("Gun") ~= nil) or (bp and bp:FindFirstChild("Gun") ~= nil)
    end

    local function isMapDrop(obj)
        if not obj or not obj.Parent or not obj:IsA("BasePart") or obj.Name ~= "GunDrop" then return false end
        local top = obj
        while top.Parent and top.Parent ~= Workspace do top = top.Parent end
        if top.Parent ~= Workspace or (not top:IsA("Model") and not top:IsA("Folder")) then return false end
        local low = string.lower(top.Name)
        if low == "camera" or low == "terrain" or low == "weapondisplays" or low == "debris" then return false end
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr.Character and (top == plr.Character or top:IsDescendantOf(plr.Character)) then return false end
        end
        return true
    end

    local function findDrop() -- тяжёлый полный поиск: вызывается редко
        for _, ch in ipairs(Workspace:GetChildren()) do
            if ch:IsA("Model") or ch:IsA("Folder") then
                local d = ch:FindFirstChild("GunDrop")
                if d and isMapDrop(d) then return d end
                for _, desc in ipairs(ch:GetDescendants()) do
                    if isMapDrop(desc) then return desc end
                end
            end
        end
        return nil
    end

    local function firstKnownDrop()
        for d in pairs(drops) do
            if d.Parent and isMapDrop(d) then return d end
            drops[d] = nil
        end
        return nil
    end

    local PROTECT_STATES = {
        Enum.HumanoidStateType.Ragdoll,
        Enum.HumanoidStateType.FallingDown,
        Enum.HumanoidStateType.Physics,
    }

    local function grabDrop(drop)
        if grabbing or not drop or not drop.Parent or not activeRoleAlive() or hasGun() then return end
        local root = getRootPart()
        local hum = getChar() and getChar():FindFirstChildOfClass("Humanoid")
        if not root or not hum then return end
        local att = dropAttempts[drop] or 0
        if att >= GRAB.MaxAttempts or (os.clock() - lastGrabT) < GRAB.Cooldown then return end
        grabbing = true
        lastGrabT = os.clock()
        dropAttempts[drop] = att + 1

        -- защита от ragdoll: запрещаем опасные состояния на время телепорта и ещё чуть-чуть после
        local prevEnabled = {}
        for _, st in ipairs(PROTECT_STATES) do
            local ok, v = pcall(function() return hum:GetStateEnabled(st) end)
            prevEnabled[st] = ok and v or true
            pcall(function() hum:SetStateEnabled(st, false) end)
        end
        pcall(function()
            hum.PlatformStand = false
            hum.Sit = false
        end)

        local savedCF = root.CFrame
        pcall(function()
            root.AssemblyLinearVelocity = Vector3.zero
            root.AssemblyAngularVelocity = Vector3.zero
        end)
        root.CFrame = drop.CFrame * GRAB.Offset

        local el = 0
        while el < GRAB.ReturnDelay do
            if hasGun() or not activeRoleAlive() or not drop.Parent then break end
            el += RunService.RenderStepped:Wait()
        end

        local r2 = getRootPart()
        if r2 then
            r2.CFrame = savedCF
            pcall(function()
                -- скорость НЕ восстанавливаем (падение с прежней скоростью вызывает ragdoll) - обнуляем
                r2.AssemblyLinearVelocity = Vector3.zero
                r2.AssemblyAngularVelocity = Vector3.zero
                r2.Anchored = true -- на мгновение закрепляем, чтобы физика не дёрнула персонажа
            end)
            task.delay(0.12, function()
                if r2.Parent then
                    r2.Anchored = false
                    r2.AssemblyLinearVelocity = Vector3.zero
                    r2.AssemblyAngularVelocity = Vector3.zero
                end
            end)
        end
        pcall(function()
            local st = hum:GetState()
            if st == Enum.HumanoidStateType.Ragdoll or st == Enum.HumanoidStateType.FallingDown
                or st == Enum.HumanoidStateType.Physics then
                hum:ChangeState(Enum.HumanoidStateType.Running)
            end
        end)

        task.delay(GRAB.NoRagdollHold, function()
            for st, v in pairs(prevEnabled) do
                pcall(function() hum:SetStateEnabled(st, v) end)
            end
        end)
        grabbing = false
    end

    bind(Workspace.DescendantAdded, function(d)
        if d.Name == "GunDrop" and d:IsA("BasePart") then
            drops[d] = true
            if State.AutoGrab and isMapDrop(d) then
                task.defer(function() grabDrop(d) end)
            end
        end
    end)

    task.spawn(function()
        while gui and gui.Parent do
            task.wait(GRAB.ScanInterval)
            if State.AutoGrab and not grabbing and not hasGun() and activeRoleAlive() then
                local d = firstKnownDrop()
                if not d and os.clock() >= nextFullScan then
                    nextFullScan = os.clock() + GRAB.FullScanEvery
                    d = findDrop()
                    if d then drops[d] = true end
                end
                if d then grabDrop(d) end
            end
        end
    end)
end

--------------------------------------------------------------------
-- KILL ALL: срабатывает при полном мешке, если у нас есть Knife (в рюкзаке или в руке)
--------------------------------------------------------------------
do
    local Player = LocalPlayer
    local KA = {
        Triggered = false,
        Active = false,
        AnchorCFrame = nil,
        LastKnifeEquipTick = 0,
        LastKnifeAttackTick = 0,
        SavedCollision = {},
    }
    local RoundRolesCache = {}

    local function SetFlightNoClip(char, enabled)
        if not char or not char.Parent then return end
        if enabled then
            for _, part in ipairs(char:GetDescendants()) do
                if part:IsA("BasePart") then
                    if KA.SavedCollision[part] == nil then
                        KA.SavedCollision[part] = part.CanCollide
                    end
                    pcall(function() part.CanCollide = false end)
                end
            end
        else
            for part, prev in pairs(KA.SavedCollision) do
                if part and part.Parent then
                    pcall(function() part.CanCollide = prev end)
                end
            end
            table.clear(KA.SavedCollision)
            for _, part in ipairs(char:GetDescendants()) do
                if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
                    pcall(function() part.CanCollide = true end)
                end
            end
        end
    end

    local function ZeroMomentum(hrp)
        if hrp and hrp:IsA("BasePart") then
            pcall(function()
                hrp.AssemblyLinearVelocity = Vector3.zero
                hrp.AssemblyAngularVelocity = Vector3.zero
            end)
        end
    end

    local function IsKnifeUsable(knifeTool)
        if not knifeTool or not knifeTool:IsA("Tool") or not knifeTool.Parent then return false end
        if knifeTool:GetAttribute("Disabled") == true then return false end
        return true
    end

    local function GetKnifeCooldown(knifeTool)
        local defaultCooldown = 0.25
        if knifeTool then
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
                        local low = string.lower(obj.Name)
                        if (string.find(low, "cooldown") or string.find(low, "delay")) and obj.Value > 0 and obj.Value <= 5 then
                            defaultCooldown = obj.Value
                            break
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

    -- Knife в рюкзаке (equipped=false) или в руке (equipped=true)
    local function FindUsableKnifeTool()
        local bp = Player:FindFirstChildOfClass("Backpack")
        if bp then
            for _, item in ipairs(bp:GetChildren()) do
                if item:IsA("Tool") and (item.Name == "Knife" or item:GetAttribute("IsKnife") == true) and IsKnifeUsable(item) then
                    return item, false
                end
            end
        end
        if Player.Character then
            for _, item in ipairs(Player.Character:GetChildren()) do
                if item:IsA("Tool") and (item.Name == "Knife" or item:GetAttribute("IsKnife") == true) and IsKnifeUsable(item) then
                    return item, true
                end
            end
        end
        return nil, false
    end

    local function TriggerKnifeStab(knifeTool, targetPart)
        if not knifeTool or not targetPart or not IsKnifeUsable(knifeTool) then return end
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

    local function CollectAliveTargets()
        local list = {}
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= Player and p.Parent and p.Character then
                local entry = RoundRolesCache[p.Name]
                local isDead = entry and entry.Dead == true
                local invalidRole = next(RoundRolesCache) ~= nil and (not entry or not entry.Role or entry.Role == "")
                if not isDead and not invalidRole then
                    local hum = p.Character:FindFirstChildOfClass("Humanoid")
                    local hrp = p.Character:FindFirstChild("HumanoidRootPart")
                    local part = hrp
                        or p.Character:FindFirstChild("UpperTorso")
                        or p.Character:FindFirstChild("Torso")
                        or p.Character:FindFirstChild("Head")
                    if hum and hum.Health > 0 and part and part:IsA("BasePart") then
                        table.insert(list, { Player = p, Humanoid = hum, HRP = hrp, Part = part })
                    end
                end
            end
        end
        return list
    end

    local function IsTargetStillAlive(entry)
        if not entry or not entry.Player or not entry.Player.Parent or not entry.Player.Character then return false end
        local roleEntry = RoundRolesCache[entry.Player.Name]
        if roleEntry and roleEntry.Dead == true then return false end
        if not entry.Humanoid or entry.Humanoid.Health <= 0 then return false end
        if not entry.Part or not entry.Part.Parent then return false end
        return true
    end

    local function StopKillAll()
        KA.Triggered = false
        KA.Active = false
        KA.AnchorCFrame = nil
        KA.LastKnifeAttackTick = 0
        local char = Player.Character
        if char then
            SetFlightNoClip(char, false)
            local hrp = char:FindFirstChild("HumanoidRootPart")
            local hum = char:FindFirstChildOfClass("Humanoid")
            ZeroMomentum(hrp)
            if hum then
                pcall(function()
                    hum.PlatformStand = false
                    hum.Sit = false
                    hum.AutoRotate = true
                end)
            end
        end
    end

    local function ExecuteKnifeKillAllLoop(char, hrp, hum, anchorCFrame)
        if not char or not hrp or not hrp.Parent or not hum or not anchorCFrame then return false, false end

        local knifeTool, equipped = FindUsableKnifeTool()
        if not knifeTool then return false, false end

        local targets = CollectAliveTargets()
        if #targets == 0 then
            pcall(function() hrp.CFrame = anchorCFrame end)
            ZeroMomentum(hrp)
            return false, true
        end

        SetFlightNoClip(char, false)
        pcall(function()
            hum.AutoRotate = false
            hum.PlatformStand = false
            hum.Sit = false
        end)

        if not equipped then
            if os.clock() - KA.LastKnifeEquipTick >= 0.08 then
                KA.LastKnifeEquipTick = os.clock()
                pcall(function() hum:EquipTool(knifeTool) end)
            end
            return true, false
        end

        local cd = GetKnifeCooldown(knifeTool)
        if os.clock() - KA.LastKnifeAttackTick < cd then
            return true, false
        end

        local strikePoint = anchorCFrame.Position + (anchorCFrame.LookVector * 1.8)
        pcall(function() hrp.CFrame = CFrame.lookAt(anchorCFrame.Position, strikePoint) end)
        ZeroMomentum(hrp)

        local handle = knifeTool:FindFirstChild("Handle")
        if handle and handle:IsA("BasePart") and not handle.Anchored then
            pcall(function()
                handle.CFrame = CFrame.lookAt(strikePoint, strikePoint + anchorCFrame.LookVector)
            end)
        end

        local didAttack = false
        for _, entry in ipairs(targets) do
            if IsTargetStillAlive(entry) and IsKnifeUsable(knifeTool) then
                local targetRoot = entry.HRP or entry.Part
                pcall(function()
                    if targetRoot and targetRoot:IsA("BasePart") and not targetRoot.Anchored then
                        targetRoot.CFrame = CFrame.new(strikePoint)
                        targetRoot.AssemblyLinearVelocity = Vector3.zero
                        targetRoot.AssemblyAngularVelocity = Vector3.zero
                    end
                end)
                TriggerKnifeStab(knifeTool, entry.Part)
                didAttack = true
            end
        end

        if didAttack then
            KA.LastKnifeAttackTick = os.clock()
        end

        if #CollectAliveTargets() == 0 then
            pcall(function() hrp.CFrame = anchorCFrame end)
            ZeroMomentum(hrp)
            return false, true
        end

        return true, false
    end

    -- возвращает true, пока цикл ещё идёт
    local function TryKillAll(char, hrp, hum)
        if not KA.Triggered then
            if KA.Active then StopKillAll() end
            return false
        end
        if not FindUsableKnifeTool() then
            StopKillAll()
            return false
        end
        if not KA.AnchorCFrame then
            KA.AnchorCFrame = hrp.CFrame
        end
        KA.Active = true
        local keepGoing, finishedAll = ExecuteKnifeKillAllLoop(char, hrp, hum, KA.AnchorCFrame)
        if finishedAll or not keepGoing then
            StopKillAll()
            return false
        end
        return true
    end

    -- кэш ролей раунда (Remotes.Gameplay)
    do
        local remotes = ReplicatedStorage:FindFirstChild("Remotes")
        local gameplay = remotes and remotes:FindFirstChild("Gameplay")
        local function ingest(data, replaceAll)
            if type(data) ~= "table" then return end
            if replaceAll then table.clear(RoundRolesCache) end
            for name, info in pairs(data) do
                if type(info) == "table" and info.Role then
                    RoundRolesCache[name] = { Role = tostring(info.Role), Dead = info.Dead == true }
                end
            end
        end
        if gameplay then
            for _, evName in ipairs({ "Fade", "PlayerDataChanged", "RoundStart" }) do
                local ev = gameplay:FindFirstChild(evName)
                if ev and ev:IsA("RemoteEvent") then
                    bind(ev.OnClientEvent, function(a, b)
                        local tbl = (type(b) == "table" and b) or a
                        ingest(tbl, evName ~= "PlayerDataChanged")
                    end)
                end
            end
            local loading = gameplay:FindFirstChild("LoadingMap")
            if loading and loading:IsA("RemoteEvent") then
                bind(loading.OnClientEvent, function() table.clear(RoundRolesCache) end)
            end
        end
    end

    -- триггер: тумблер + мешок полон + есть Knife (в рюкзаке или в руке); один запуск на одно заполнение
    local lastCheck, wantRun, doneThisFill = 0, false, false
    bind(RunService.Heartbeat, function()
        local now = os.clock()
        if now - lastCheck > 0.2 then
            lastCheck = now
            local full = State.KillOnFull and isBagFull()
            if not full then doneThisFill = false end
            wantRun = false
            if full and not doneThisFill and FindUsableKnifeTool() then
                wantRun = true
                if State.RoundOnly then wantRun = canFarmThisRound() end
            end
            if not wantRun and KA.Active then StopKillAll() end
        end
        KA.Triggered = wantRun
        if not wantRun then return end

        local char = Player.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if char and hrp and hum and hum.Health > 0 then
            if not TryKillAll(char, hrp, hum) then
                wantRun = false
                doneThisFill = true
            end
        end
    end)

    bind(Player.CharacterAdded, function() StopKillAll() end)
    bind(Player.CharacterRemoving, function() StopKillAll() end)
end

--------------------------------------------------------------------
-- ГЛАВНЫЙ ЦИКЛ ФАРМА
--------------------------------------------------------
