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
    bg = Color3.fromRGB(12, 18, 38),
    card = Color3.fromRGB(22, 32, 64),
    stroke = Color3.fromRGB(60, 80, 140),
    text = Color3.fromRGB(235, 235, 245),
    sub = Color3.fromRGB(150, 150, 175),
    accent = Color3.fromRGB(46, 170, 100),
    accent2 = Color3.fromRGB(214, 48, 64),
    gold = Color3.fromRGB(255, 215, 120),
    green = Color3.fromRGB(70, 210, 130),
    red = Color3.fromRGB(240, 80, 90),
    yellow = Color3.fromRGB(250, 200, 80),
    off = Color3.fromRGB(52, 64, 104),
}

--------------------------------------------------------------------
-- СОСТОЯНИЕ
--------------------------------------------------------------------
local State = {
    Enabled = false,
    Speed = CFG.DefaultSpeed,
    Noclip = true,
    PauseOnFull = true,
    ResetOnFull = false,
    NoAnim = true,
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
            if type(count) == "number" and type(max) == "number" and max <= count then
                eventFull = true
            end
        end)
        bind(started.OnClientEvent, function()
            seenRoundStart = true
            eventFull = false
            State.BagCount = 0
            State.BagMax = 0
        end)
        eventHooked = true
    end)
end)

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

-- Мешок полон:
-- 1) по событию CoinCollected (count >= max), сбрасывается на CoinsStarted
-- 2) запасной вариант: видна иконка FullBagIcon в MainGUI.Game.CoinBags (ищем во всех вложенных
--    фреймах, в т.ч. CoinBags.Container.<Coin/Candy/...>); используется пока не пришёл CoinsStarted
local function isBagFull()
    if eventFull then return true end
    if eventHooked and seenRoundStart then return false end
    local pg = LocalPlayer:FindFirstChild("PlayerGui")
    local main = pg and pg:FindFirstChild("MainGUI")
    local game_ = main and main:FindFirstChild("Game")
    local bags = game_ and game_:FindFirstChild("CoinBags")
    if not bags then return false end
    for _, d in ipairs(bags:GetDescendants()) do
        if d.Name == "FullBagIcon" and d:IsA("GuiObject") and effectiveVisible(d)
            and not (d:IsA("ImageLabel") and d.ImageTransparency >= 1) then
            return true
        end
    end
    return false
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
local HEIGHT_FULL = 548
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
    BackgroundColor3 = THEME.bg,
    BorderSizePixel = 0,
    ClipsDescendants = true,
    Parent = gui,
}, { corner(14), stroke(THEME.gold, 2) })

-- Шапка
local header = create("Frame", {
    Name = "Header",
    Size = UDim2.new(1, 0, 0, 42),
    BackgroundColor3 = Color3.new(1, 1, 1),
    BorderSizePixel = 0,
    Parent = main,
}, { corner(14), gradient(THEME.accent, THEME.accent2, 0) })

create("Frame", { -- закрываем нижние скругления шапки
    Size = UDim2.new(1, 0, 0, 14),
    Position = UDim2.new(0, 0, 1, -14),
    BackgroundColor3 = Color3.new(1, 1, 1),
    BorderSizePixel = 0,
    Parent = header,
}, { gradient(THEME.accent, THEME.accent2, 0) })

create("TextLabel", {
    Size = UDim2.new(1, -90, 1, 0),
    Position = UDim2.fromOffset(14, 0),
    BackgroundTransparency = 1,
    Text = "COIN AUTOFARM",
    Font = Enum.Font.GothamBold,
    TextSize = 16,
    TextColor3 = Color3.new(1, 1, 1),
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
        BorderSizePixel = 0,
        Parent = content,
    }, { corner(10), stroke(THEME.stroke, 1) })
end

-- Кнопка старт/стоп
local startBtn = create("TextButton", {
    LayoutOrder = 1,
    Size = UDim2.new(1, 0, 0, 42),
    BackgroundColor3 = THEME.green,
    Text = "ЗАПУСТИТЬ АВТОФАРМ",
    Font = Enum.Font.GothamBold,
    TextSize = 14,
    TextColor3 = Color3.new(1, 1, 1),
    AutoButtonColor = false,
    Parent = content,
}, { corner(10) })

-- Карточка статуса
local statusCard = makeCard(2, 80)

local function statusRow(index, name)
    local y = 10 + (index - 1) * 22
    create("TextLabel", {
        Position = UDim2.new(0, 12, 0, y),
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

local statusLabel = statusRow(1, "Статус")
local targetLabel = statusRow(2, "До монеты")
local collectedLabel = statusRow(3, "Собрано")

local function setStatus(text, color)
    if statusLabel.Text ~= text then statusLabel.Text = text end
    local c = color or THEME.text
    if statusLabel.TextColor3 ~= c then statusLabel.TextColor3 = c end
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
        Size = UDim2.new(1, -56, 1, 0),
        BackgroundTransparency = 1,
        Text = text,
        Font = Enum.Font.GothamMedium,
        TextSize = 13,
        TextColor3 = THEME.text,
        TextXAlignment = Enum.TextXAlignment.Left,
        Parent = row,
    })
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

makeToggle(8, "Ноклип (сквозь стены)", State.Noclip, function(v) State.Noclip = v end)
makeToggle(40, "Стоп при полном мешке", State.PauseOnFull, function(v) State.PauseOnFull = v end)
makeToggle(72, "Ресет при полном мешке", State.ResetOnFull, function(v) State.ResetOnFull = v end)
makeToggle(104, "Отключить анимации", State.NoAnim, function(v) State.NoAnim = v end)

--------------------------------------------------------------------
-- ВКЛ / ВЫКЛ
--------------------------------------------------------------------
local function setEnabled(v)
    State.Enabled = v
    startBtn.Text = v and "ОСТАНОВИТЬ АВТОФАРМ" or "ЗАПУСТИТЬ АВТОФАРМ"
    TweenService:Create(startBtn, TweenInfo.new(0.2), {
        BackgroundColor3 = v and THEME.red or THEME.green,
    }):Play()
    if v then
        setStatus("Запуск...", THEME.yellow)
    else
        State.Target = nil
        State.LastPos = nil
        arrivedAt = nil
        local root, hum = getRoot()
        if hum then hum.PlatformStand = false end
        if root then root.AssemblyLinearVelocity = Vector3.zero end
        restoreAnim(LocalPlayer.Character) unlockChar()
        setStatus("Выключен", THEME.sub)
        setTargetText("—")
    end
end

bind(startBtn.Activated, function()
    setEnabled(not State.Enabled)
end)

--------------------------------------------------------------------
-- НОВОГОДНИЙ СЧЁТЧИК БАЛАНСА
--------------------------------------------------------------------
do
    local W, H = 276, 114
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
        gradient(Color3.fromRGB(26, 46, 104), Color3.fromRGB(10, 16, 42), 90),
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
        Position = UDim2.new(0, 0, 0, 22),
        Size = UDim2.new(1, 0, 0, 14),
        BackgroundTransparency = 1,
        Text = "С НОВЫМ ГОДОМ!",
        Font = Enum.Font.GothamBold,
        TextSize = 11,
        TextColor3 = GOLD,
        ZIndex = 4,
        Parent = frame,
    })

    -- монета в новогодней шапке
    local coin = create("Frame", {
        Position = UDim2.fromOffset(16, 40),
        Size = UDim2.fromOffset(36, 36),
        BackgroundColor3 = WHITE,
        BorderSizePixel = 0,
        ZIndex = 4,
        Parent = frame,
    }, {
        corner(18),
        stroke(Color3.fromRGB(255, 248, 200), 2),
        gradient(Color3.fromRGB(255, 238, 150), Color3.fromRGB(228, 165, 40), 90),
    })
    create("TextLabel", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Text = "C",
        Font = Enum.Font.GothamBold,
        TextSize = 18,
        TextColor3 = Color3.fromRGB(150, 95, 10),
        ZIndex = 5,
        Parent = coin,
    })
    -- шапка Санты
    create("Frame", {
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 3, 0, 9),
        Size = UDim2.fromOffset(26, 15),
        Rotation = -12,
        BackgroundColor3 = Color3.fromRGB(225, 40, 55),
        BorderSizePixel = 0,
        ZIndex = 6,
        Parent = coin,
    }, { corner(8) })
    create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0, 8),
        Size = UDim2.fromOffset(34, 7),
        Rotation = -12,
        BackgroundColor3 = WHITE,
        BorderSizePixel = 0,
        ZIndex = 7,
        Parent = coin,
    }, { corner(4) })
    create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, -12, 0, -5),
        Size = UDim2.fromOffset(9, 9),
        BackgroundColor3 = WHITE,
        BorderSizePixel = 0,
        ZIndex = 7,
        Parent = coin,
    }, { corner(5) })

    -- число
    local numLabel = create("TextLabel", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 64, 0, 58),
        Size = UDim2.new(1, -78, 0, 36),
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
        Position = UDim2.new(0, 14, 0, 82),
        Size = UDim2.new(1, -28, 0, 10),
        BackgroundColor3 = Color3.fromRGB(8, 12, 30),
        BorderSizePixel = 0,
        ZIndex = 4,
        Parent = frame,
    }, { corner(5), stroke(Color3.fromRGB(70, 90, 150), 1) })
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
        Size = UDim2.fromOffset(W - 28, 10),
        BackgroundColor3 = WHITE,
        BorderSizePixel = 0,
        ZIndex = 5,
        Parent = fill,
    }, { create("UIGradient", { Color = ColorSequence.new(stripes), Rotation = 45 }) })

    -- подписи внизу
    local function footer(xScale, xOff, align)
        return create("TextLabel", {
            Position = UDim2.new(xScale, xOff, 0, 95),
            Size = UDim2.new(0.5, -14, 0, 14),
            BackgroundTransparency = 1,
            Text = "",
            Font = Enum.Font.GothamMedium,
            TextSize = 10,
            TextColor3 = Color3.fromRGB(165, 180, 225),
            TextXAlignment = align,
            ZIndex = 4,
            Parent = frame,
        })
    end
    local nameLabel = footer(0, 14, Enum.TextXAlignment.Left)
    local totalLabel = footer(0.5, 0, Enum.TextXAlignment.Right)

    local BAG_NAMES = { Coin = "Монеты", Candy = "Конфеты", BeachBall = "Мячи" }

    -- анимация и обновление значений
    local t = 0
    local lastC, lastM, lastName, lastTotalText = -1, -1, nil, nil
    bind(RunService.Heartbeat, function(dt)
        if not content.Visible or not gui.Enabled then return end
        t += dt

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
                    '<font size="30" color="%s">%d</font><font size="15" color="#A9B8E8">  / %d</font>',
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
            nameLabel.Text = name
        end
        local totalText = full and "Мешок полон!" or ("Всего: " .. State.Collected)
        if totalText ~= lastTotalText then
            lastTotalText = totalText
            totalLabel.Text = totalText
            totalLabel.TextColor3 = full and GOLD or Color3.fromRGB(165, 180, 225)
        end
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
bind(RunService.Stepped, function()
    if State.Enabled and State.Noclip then
        local char = LocalPlayer.Character
        if char then
            for _, p in ipairs(char:GetDescendants()) do
                if p:IsA("BasePart") and p.CanCollide then
                    p.CanCollide = false
                end
            end
        end
    end
end)

--------------------------------------------------------------------
-- ГЛАВНЫЙ ЦИКЛ ФАРМА
--------------------------------------------------------------------
local lastUi, nextRepick, lastBagCheck, lastResetAt = 0, 0, 0, 0
local didReset = false
local bagFull = false

bind(RunService.Heartbeat, function(dt)
    if not State.Enabled then return end
    dt = math.min(dt, 0.1)
    local now = os.clock()

    local root, hum = getRoot()
    if not root or not hum or hum.Health <= 0 then
        State.Target = nil
        arrivedAt = nil
        setStatus("Жду персонажа...", THEME.yellow)
        setTargetText("—")
        return
    end

    -- мешок полон?
    if now - lastBagCheck > 0.25 then
        lastBagCheck = now
        bagFull = isBagFull()
    end
    if not bagFull then didReset = false end
    if bagFull then
        if State.ResetOnFull then
            setStatus("Мешок полон - ресет", THEME.red)
            if not didReset then -- один ресет на одно заполнение
                didReset = true
                hum.Health = 0
            end
            return
        elseif State.PauseOnFull then
            setEnabled(false) -- полностью останавливаем фарм
            setStatus("Мешок полон - фарм остановлен", THEME.red)
            return
        end
    end

    -- режим полёта
    hum.PlatformStand = true
    root.AssemblyLinearVelocity = Vector3.zero
    root.AssemblyAngularVelocity = Vector3.zero
    lockChar(root, hum)

    local char = LocalPlayer.Character
    if State.NoAnim then applyNoAnim(char, hum) else restoreAnim(char) end

    -- стопы должны входить в монету: считаем позицию по низу стоп
    local offset = getFeetOffset(char, root, hum)
    local pos = root.Position
    local feetPos = pos - Vector3.new(0, offset, 0)
    local t = State.Target

    if t then
        local gone = not t.Parent or not t:IsDescendantOf(Workspace)
        local taken = t:GetAttribute("Collected") or t:GetAttribute("Delete")
        if gone or taken then
            -- монета собрана (счётчик ведут события игры; без них считаем по близости)
            if not eventHooked and State.LastPos and (feetPos - State.LastPos).Magnitude < 5 then
                State.Collected += 1
            end
            t = nil
            arrivedAt = nil
        elseif ignore[t] and ignore[t] > now then
            t = nil
        end
    end

    -- летим к дальней, но рядом появилась ближняя -> переключаемся
    if t and not State.TargetNear and now >= nextRepick then
        nextRepick = now + 0.3
        local better, _, near = pickTarget(feetPos)
        if better and near and better ~= t then
            t = better
            State.TargetNear = true
            arrivedAt = nil
        end
    end

    if not t then
        local _d, near
        t, _d, near = pickTarget(feetPos)
        State.TargetNear = near or false
        arrivedAt = nil
    end

    State.Target = t

    if not t then
        State.LastPos = nil
        setStatus("Монет нет - жду", THEME.yellow)
        setTargetText("—")
        return
    end

    local targetPos = getPos(t)
    if not targetPos then
        ignore[t] = now + CFG.IgnoreTime
        State.Target = nil
        return
    end
    State.LastPos = targetPos

    -- движение
    local aimPos = targetPos + Vector3.new(0, offset, 0) -- стопы в центре монеты
    local delta = aimPos - pos
    local dist = delta.Magnitude
    local step = State.Speed * dt
    local newPos
    if dist <= step or dist <= CFG.ReachDistance then
        newPos = aimPos
    else
        newPos = pos + delta.Unit * step
    end

    -- поворот лицом к монете (только по горизонтали, чтобы не кувыркаться)
    local lookAt = Vector3.new(targetPos.X, newPos.Y, targetPos.Z)
    local curRot = root.CFrame.Rotation
    if (lookAt - newPos).Magnitude > 0.1 then
        local wanted = CFrame.lookAt(newPos, lookAt).Rotation
        curRot = curRot:Lerp(wanted, math.min(1, dt * 14))
    end
    root.CFrame = CFrame.new(newPos) * curRot
    if lockGyro then lockGyro.CFrame = curRot end

    -- мы на монете: ждём подбор, при необходимости помогаем касанием
    if dist <= CFG.ReachDistance then
        if not arrivedAt then
            arrivedAt = now
            tryTouch(t, root)
        elseif now - arrivedAt > 0.6 then
            ignore[t] = now + CFG.IgnoreTime
            State.Target = nil
            arrivedAt = nil
        end
    else
        arrivedAt = nil
    end

    -- обновление интерфейса (10 раз в секунду)
    if State.TargetNear then
        setStatus("Собираю ближние", THEME.green)
    else
        setStatus("Лечу к дальней", THEME.gold)
    end
    if now - lastUi > 0.1 then
        lastUi = now
        setTargetText(string.format("%.1f ст.", dist))
        collectedLabel.Text = tostring(State.Collected)
    end
end)
