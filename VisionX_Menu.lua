-- ===== Sessao: tudo que o script cria fica anotado para o botao Fechar apagar =====
VXSession = { conns = {}, objs = {}, drawings = {}, binds = {}, cleaners = {}, dead = false }

function VXC(signal, fn)
    local conn = signal:Connect(fn)
    local list = VXSession.conns
    list[#list + 1] = conn
    if #list > (VXSession.limit or 512) then
        local alive = {}
        for _, c in ipairs(list) do
            if c.Connected then alive[#alive + 1] = c end
        end
        VXSession.conns = alive
        VXSession.limit = math.max(512, #alive * 2)
    end
    return conn
end

function VXI(class, parent)
    local o = Instance.new(class, parent)
    VXSession.objs[#VXSession.objs + 1] = o
    return o
end

function VXDraw(class)
    local o = Drawing.new(class)
    VXSession.drawings[#VXSession.drawings + 1] = o
    return o
end

function VXBind(service, name, priority, fn)
    VXSession.binds[name] = service
    service:BindToRenderStep(name, priority, fn)
end

-- Fonte do script (Gotham)
VXFont = {}
for _, w in ipairs({ "Regular", "Medium", "SemiBold", "Bold", "ExtraBold" }) do
    VXFont[w] = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight[w])
end

--========================================================
-- NEON STATS UI - COROA / MENU PRINCIPAL
-- MOBILE / PC
-- StarterPlayer > StarterPlayerScripts
--========================================================

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Stats = game:GetService("Stats")
local ContentProvider = game:GetService("ContentProvider")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- o menu fica no gethui/CoreGui, por cima das interfaces do jogo
local guiRoot
pcall(function()
    guiRoot = (type(gethui) == "function" and gethui()) or game:GetService("CoreGui")
end)

for _, root in ipairs({ playerGui, guiRoot }) do
    local old = root:FindFirstChild("NeonStatsUI")
    if old then old:Destroy() end
end

--========================================================
-- CONFIG
--========================================================

local MAIN_MENU_GUI_NAME = "VisionX" -- Se necessário, troque pelo nome real do ScreenGui principal.
local CROWN_IMAGE = "rbxassetid://88368310634967" -- coroa original
local BAR_IMAGE = "rbxassetid://71693298438156"
local MENU_NAME_ALIASES = { "VisionX", "VisionX_2_0", "VisionXUI", "VisionXGui" }

local COLORS = {
    BgDark = Color3.fromRGB(24,10,46),
    CardInner = Color3.fromRGB(32,14,60),
    RowBg = Color3.fromRGB(40,18,74),
    PurpleMain = Color3.fromRGB(157,78,221),
    PurpleGlow = Color3.fromRGB(123,44,191),
    PurpleLight = Color3.fromRGB(199,125,255),
    TextWhite = Color3.fromRGB(245,245,250),
    TextMuted = Color3.fromRGB(160,152,184),
    GreenDot = Color3.fromRGB(46,213,115),
    Divider = Color3.fromRGB(68,52,102)
}

local ICONS = {
    Ping = "rbxassetid://95111188807893",
    Fps = "rbxassetid://121619941291079",
    Players = "rbxassetid://108814948715472"
}

local function applyNeon(f, cr, th)
    f.BackgroundColor3 = COLORS.BgDark
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0,cr)
    c.Parent = f
    local s = Instance.new("UIStroke")
    s.Color = COLORS.PurpleMain
    s.Thickness = th or 1.4
    s.Parent = f
    local g = Instance.new("UIGradient")
    g.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0,COLORS.PurpleLight),
        ColorSequenceKeypoint.new(0.5,COLORS.PurpleGlow),
        ColorSequenceKeypoint.new(1,COLORS.PurpleLight)
    })
    g.Parent = s
end

--========================================================
-- TEMAS (Preto e Branco padrao / Natal / Roxo)
--========================================================
local Theme = { natal = false, mono = true, file = "VisionX_Theme2.txt", hooks = {} }
do
    pcall(function()
        if readfile and isfile and isfile(Theme.file) then
            local v = readfile(Theme.file)
            Theme.natal = v == "natal"
            Theme.mono = v ~= "natal" and v ~= "original"
        end
    end)

    local PROPS = {
        GuiObject = { "BackgroundColor3" },
        TextLabel = { "TextColor3" },
        TextButton = { "TextColor3" },
        TextBox = { "TextColor3", "PlaceholderColor3" },
        ImageLabel = { "ImageColor3" },
        ImageButton = { "ImageColor3" },
        ScrollingFrame = { "ScrollBarImageColor3" },
        UIStroke = { "Color" },
        UIGradient = { "Color" },
    }
    local saved = {}                                     -- obj -> prop -> { antes, depois }
    local lastBright = setmetatable({}, { __mode = "k" }) -- fundo claro ou escuro da ultima vez

    local function isPurple(c)
        local h, sat = c:ToHSV()
        return sat >= 0.03 and h >= 0.65 and h <= 0.93
    end

    local function toRed(c)
        if not isPurple(c) then return c end
        local _, sat, v = c:ToHSV()
        return Color3.fromHSV(0.985, math.min(1, sat * 1.08), v)
    end

    -- preto e branco ------------------------------------------------
    local GOLD = { Color3.fromRGB(255, 217, 138), Color3.fromRGB(255, 226, 170), Color3.fromRGB(255, 214, 130) }
    local function isGold(c)
        for _, g in ipairs(GOLD) do
            if math.abs(c.R - g.R) + math.abs(c.G - g.G) + math.abs(c.B - g.B) < 0.02 then return true end
        end
        return false
    end
    local function gray(v) return Color3.fromHSV(0, 0, v) end
    local function darkGray(v) return gray(math.max(0.035, math.min(0.24, (v - 0.1) * 0.44))) end

    -- kind: "bg", "fg" (texto/imagem), "stroke", "grad". onBright = esta em cima de fundo claro
    local function toMono(c, kind, onBright)
        local _, sat, v = c:ToHSV()
        local tinted = isPurple(c) or isGold(c)
        local whitish = sat < 0.2 and v > 0.75
        if onBright and (kind == "fg" or (kind == "bg" and whitish)) then
            if v > 0.75 then return gray(0) end
            if tinted then return gray(0.25) end
            return c
        end
        if not tinted then return c end
        local accent = isGold(c) or (sat > 0.35 and v > 0.6)
        if kind == "fg" then
            if accent or v > 0.95 then return gray(1) end
            return gray(v * 0.72)
        elseif kind == "stroke" then
            if accent then return gray(v > 0.95 and 0.6 or 0.3) end
            return gray(v * 0.4)
        end
        if accent or whitish then return gray(1) end
        return darkGray(v)
    end

    local function isBright(obj)
        while obj and obj:IsA("GuiObject") do
            if obj.BackgroundTransparency < 0.5 then
                local c = obj.BackgroundColor3
                local lum = 0.3 * c.R + 0.59 * c.G + 0.11 * c.B
                local g = obj:FindFirstChildOfClass("UIGradient")
                if not (g and g.Transparency.Keypoints[1].Value > 0.5) then
                    if g then
                        local k = g.Color.Keypoints[1].Value
                        lum = lum * (0.3 * k.R + 0.59 * k.G + 0.11 * k.B)
                    end
                    return lum > 0.7
                end
            end
            obj = obj.Parent
        end
        return false
    end

    local function convert(obj, prop, value)
        local kind, onBright = "fg", false
        if prop == "BackgroundColor3" then kind = "bg"
        elseif prop == "Color" then kind = obj:IsA("UIGradient") and "grad" or "stroke" end
        if Theme.mono then
            if kind == "bg" then onBright = isBright(obj.Parent)
            elseif kind == "fg" then onBright = isBright(obj) end
        end
        local function one(c)
            if Theme.mono then return toMono(c, kind, onBright) end
            return toRed(c)
        end
        if typeof(value) == "Color3" then return one(value) end
        local points = {}
        for i, k in ipairs(value.Keypoints) do
            points[i] = ColorSequenceKeypoint.new(k.Time, one(k.Value))
        end
        return ColorSequence.new(points)
    end

    local function paintProp(obj, prop)
        if not (Theme.natal or Theme.mono) then return end
        -- cores que o usuario escolhe (paleta, foto) nao mudam com o tema
        local node = obj
        while node and node ~= Theme.gui do
            if node:GetAttribute("VXKeepColor") then return end
            node = node.Parent
        end
        local value = obj[prop]
        local rec = saved[obj] and saved[obj][prop]
        -- se o valor atual e o nosso, a conta parte sempre da cor original
        local original = value
        if rec and rec[2] == value then original = rec[1] end
        local new = convert(obj, prop, original)
        if new == original then
            if rec then saved[obj][prop] = nil end
        else
            if not saved[obj] then
                saved[obj] = {}
                obj.Destroying:Connect(function() saved[obj] = nil end)
            end
            saved[obj][prop] = { original, new }
        end
        if new ~= value then obj[prop] = new end
    end

    local function paint(obj)
        for class, props in pairs(PROPS) do
            if obj:IsA(class) then
                for _, prop in ipairs(props) do paintProp(obj, prop) end
            end
        end
    end

    -- o fundo mudou de claro para escuro (ou o contrario): repinta o que esta em cima
    local function refresh(obj)
        if not Theme.mono then return end
        local bright = isBright(obj)
        if lastBright[obj] == bright then return end
        lastBright[obj] = bright
        paint(obj)
        for _, d in ipairs(obj:GetDescendants()) do paint(d) end
    end

    local function watch(obj)
        for class, props in pairs(PROPS) do
            if obj:IsA(class) then
                for _, prop in ipairs(props) do
                    obj:GetPropertyChangedSignal(prop):Connect(function() paintProp(obj, prop) end)
                end
            end
        end
        if obj:IsA("GuiObject") then
            obj:GetPropertyChangedSignal("BackgroundColor3"):Connect(function() refresh(obj) end)
            obj:GetPropertyChangedSignal("BackgroundTransparency"):Connect(function() refresh(obj) end)
        end
        paint(obj)
    end

    -- executa fn(natal) agora e a cada troca de tema
    function Theme.hook(fn)
        table.insert(Theme.hooks, fn)
        fn(Theme.natal)
    end

    local function paintAll()
        for _, obj in ipairs(Theme.gui:GetDescendants()) do paint(obj) end
    end

    -- value: true = Natal, false = Roxo, "pb" = Preto e Branco
    function Theme.set(value)
        local old = saved
        saved = {}
        Theme.natal, Theme.mono = false, false
        for obj, props in pairs(old) do
            for prop, rec in pairs(props) do
                if obj[prop] == rec[2] then obj[prop] = rec[1] end
            end
        end
        Theme.natal, Theme.mono = value == true, value == "pb"
        table.clear(lastBright)
        for _, fn in ipairs(Theme.hooks) do fn(Theme.natal) end
        paintAll()
        pcall(function()
            if writefile then
                writefile(Theme.file, Theme.mono and "pb" or (Theme.natal and "natal" or "original"))
            end
        end)
    end

    function Theme.start(gui)
        Theme.gui = gui
        gui.DescendantAdded:Connect(watch)
        for _, obj in ipairs(gui:GetDescendants()) do watch(obj) end
        paintAll() -- segunda passada: agora todos os fundos ja estao pintados
    end
end

--========================================================
-- SCREEN GUI
--========================================================

local screenGui = VXI("ScreenGui")
screenGui.Name = "NeonStatsUI"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.DisplayOrder = 999999
if not (guiRoot and pcall(function() screenGui.Parent = guiRoot end)) then
    screenGui.Parent = playerGui
end

--========================================================
-- TOP BAR
--========================================================

local BAR_W = 280
local BAR_H = 56

local topBar = Instance.new("Frame")
topBar.Name = "TopBar"
topBar.Size = UDim2.fromOffset(BAR_W,BAR_H)
topBar.AnchorPoint = Vector2.zero
topBar.Position = UDim2.new(0.5,-BAR_W/2,0,10)
topBar.BackgroundTransparency = 1
topBar.Active = false
topBar.ZIndex = 5
topBar.Parent = screenGui

-- Parte que recolhe (fundo, nome, ping, fps e players). A coroa fica sempre visivel.
local BarUI = { expanded = true, lastUse = os.clock(), width = BAR_W - 28 }

BarUI.holder = Instance.new("Frame")
BarUI.holder.Name = "Expandable"
BarUI.holder.Position = UDim2.fromOffset(28, 0)
BarUI.holder.Size = UDim2.fromOffset(BarUI.width, BAR_H)
BarUI.holder.BackgroundTransparency = 1
BarUI.holder.ClipsDescendants = true
BarUI.holder.ZIndex = 5
BarUI.holder.Parent = topBar

do
    local bg = Instance.new("ImageLabel")
    bg.Name = "BarImage"
    bg.Position = UDim2.fromOffset(0, 4)
    bg.Size = UDim2.fromOffset(BarUI.width, 48)
    bg.BackgroundColor3 = COLORS.BgDark
    bg.BackgroundTransparency = 1
    bg.BorderSizePixel = 0
    bg.Image = BAR_IMAGE
    bg.ScaleType = Enum.ScaleType.Stretch
    bg.ZIndex = 5
    bg.Parent = BarUI.holder
    BarUI.bg = bg

    local title = Instance.new("TextLabel")
    title.Position = UDim2.fromOffset(36, 9)
    title.Size = UDim2.fromOffset(150, 18)
    title.BackgroundTransparency = 1
    title.FontFace = VXFont.ExtraBold
    title.RichText = true
    title.Text = 'V I S I O N <font color="#b57bff">X</font>'
    title.TextColor3 = COLORS.TextWhite
    title.TextSize = 13
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.ZIndex = 6
    title.Parent = BarUI.holder
    Theme.hook(function(natal)
        local color = Theme.mono and "#ffffff" or (natal and "#ff5564" or "#b57bff")
        title.Text = 'V I S I O N <font color="' .. color .. '">X</font>'
    end)

    local line = Instance.new("Frame")
    line.Position = UDim2.fromOffset(36, 29)
    line.Size = UDim2.fromOffset(196, 1)
    line.BackgroundColor3 = COLORS.PurpleLight
    line.BorderSizePixel = 0
    line.ZIndex = 6
    line.Parent = BarUI.holder
    local fade = Instance.new("UIGradient")
    fade.Transparency = NumberSequence.new(0, 1)
    fade.Parent = line
end

--========================================================
-- BOTÃO DA COROA - SUBSTITUI O AVATAR
--========================================================

local crownButton = Instance.new("ImageButton")
crownButton.Name = "MainMenuButton"
crownButton.Size = UDim2.fromOffset(56,56)
crownButton.Position = UDim2.new(0,0,0.5,0)
crownButton.AnchorPoint = Vector2.new(0,0.5)
crownButton.BackgroundColor3 = COLORS.BgDark
crownButton.BackgroundTransparency = 1
crownButton.Image = CROWN_IMAGE
crownButton.ScaleType = Enum.ScaleType.Fit
crownButton.AutoButtonColor = false
crownButton.ZIndex = 9
crownButton.Parent = topBar

-- Alternativa visual caso o Roblox não consiga carregar o asset.
local crownFallback = Instance.new("TextLabel")
crownFallback.Name = "CrownFallback"
crownFallback.Size = UDim2.fromScale(1, 1)
crownFallback.BackgroundTransparency = 1
crownFallback.Text = "♛"
crownFallback.TextColor3 = COLORS.PurpleLight
crownFallback.TextStrokeTransparency = 0.45
crownFallback.FontFace = VXFont.Bold
crownFallback.TextScaled = true
crownFallback.Visible = false
crownFallback.ZIndex = 10
crownFallback.Parent = crownButton

-- Aceita ID de Decal ou de Imagem: se for Decal, pega a textura dele.
local function resolveImage(asset)
    local ok, objects = pcall(function() return game:GetObjects(asset) end)
    if ok and type(objects) == "table" and objects[1] then
        local texture
        pcall(function() texture = objects[1].Texture end)
        if type(texture) == "string" and texture ~= "" then return texture end
    end
    return asset
end

local function loadImage(target, asset, onFail)
    task.spawn(function()
        local resolved = resolveImage(asset)
        if target:GetAttribute("Wanted") then return end -- o tema ja escolheu outra
        target.Image = resolved
        local failed = false
        local ok = pcall(function()
            ContentProvider:PreloadAsync({ target }, function(_, status)
                if status ~= Enum.AssetFetchStatus.Success then failed = true end
            end)
        end)
        if target:GetAttribute("Wanted") then return end -- nao apaga a imagem que o tema colocou
        if not ok or failed then
            warn("[NeonStatsUI] A imagem " .. asset .. " nao carregou.")
            onFail()
        end
    end)
end

loadImage(crownButton, CROWN_IMAGE, function()
    crownButton.Image = ""
    crownButton.BackgroundTransparency = 0
    crownFallback.Visible = true
end)
loadImage(BarUI.bg, BAR_IMAGE, function()
    BarUI.bg.Image = ""
    BarUI.bg.BackgroundTransparency = 0.05
end)

local crownCorner = Instance.new("UICorner")
crownCorner.CornerRadius = UDim.new(1,0)
crownCorner.Parent = crownButton

local crownStroke = Instance.new("UIStroke")
crownStroke.Color = COLORS.PurpleMain
crownStroke.Thickness = 1.5
crownStroke.Transparency = 1 -- a imagem ja tem o anel
crownStroke.Parent = crownButton

local crownScale = Instance.new("UIScale")
crownScale.Scale = 1
crownScale.Parent = crownButton

-- Procura a interface principal sem assumir que ela está diretamente em PlayerGui.
local menuWarningShown = false

local function getMenuRoots()
    local roots = { playerGui }
    local ok, coreGui = pcall(function()
        return game:GetService("CoreGui")
    end)
    if ok and coreGui then
        table.insert(roots, coreGui)
    end
    return roots
end

local function findMainMenu()
    local roots = getMenuRoots()
    local names = { MAIN_MENU_GUI_NAME }

    for _, name in ipairs(MENU_NAME_ALIASES) do
        if name ~= MAIN_MENU_GUI_NAME then
            table.insert(names, name)
        end
    end

    for _, root in ipairs(roots) do
        for _, name in ipairs(names) do
            local candidate = root:FindFirstChild(name, true)
            if candidate and candidate:IsA("ScreenGui") and candidate ~= screenGui then
                return candidate
            end
        end
    end

    for _, root in ipairs(roots) do
        for _, item in ipairs(root:GetDescendants()) do
            if item:IsA("ScreenGui")
            and item ~= screenGui
            and string.find(string.lower(item.Name), "visionx", 1, true) then
                return item
            end
        end
    end

    return nil
end

local function listScreenGuis()
    local found = {}
    for _, root in ipairs(getMenuRoots()) do
        for _, item in ipairs(root:GetDescendants()) do
            if item:IsA("ScreenGui") and item ~= screenGui then
                table.insert(found, item.Name)
            end
        end
    end
    return #found > 0 and table.concat(found, ", ") or "(nenhum ScreenGui encontrado)"
end

-- Estado compartilhado entre clique e arrastamento da coroa.
-- Um movimento maior que DRAG_THRESHOLD_MOVE move a barra e não abre o menu.
local crownBusy = false
local crownDragInput = nil
local crownDragStart = nil
local crownBarStart = nil
local crownDidDrag = false
local suppressCrownClickUntil = 0
local DRAG_THRESHOLD_MOVE = 6

local function clampBarPosition(x, y)
    local camera = workspace.CurrentCamera
    local viewport = camera and camera.ViewportSize or Vector2.new(1280, 720)
    local maxX = math.max(0, viewport.X - (BarUI.expanded and BAR_W or BAR_H))
    local maxY = math.max(0, viewport.Y - BAR_H)
    return UDim2.fromOffset(
        math.clamp(x, 0, maxX),
        math.clamp(y, 0, maxY)
    )
end

function BarUI.setExpanded(open)
    BarUI.lastUse = os.clock()
    if BarUI.expanded == open then return end
    BarUI.expanded = open
    if open then
        BarUI.holder.Visible = true
        local p = topBar.Position
        local camera = workspace.CurrentCamera
        local vp = camera and camera.ViewportSize or Vector2.new(1280, 720)
        topBar.Position = clampBarPosition(p.X.Scale * vp.X + p.X.Offset, p.Y.Scale * vp.Y + p.Y.Offset)
    end
    local tween = TweenService:Create(BarUI.holder, TweenInfo.new(0.25, Enum.EasingStyle.Quad), {
        Size = UDim2.fromOffset(open and BarUI.width or 0, BAR_H)
    })
    tween.Completed:Connect(function()
        if not BarUI.expanded then BarUI.holder.Visible = false end
    end)
    tween:Play()
end

-- O arraste começa especificamente ao pressionar/segurar o botão da coroa.
crownButton.InputBegan:Connect(function(input)
    if input.UserInputType ~= Enum.UserInputType.MouseButton1
    and input.UserInputType ~= Enum.UserInputType.Touch then
        return
    end

    crownDragInput = input
    crownDragStart = input.Position
    crownBarStart = topBar.Position
    crownDidDrag = false
    BarUI.lastUse = os.clock()
end)

VXC(UserInputService.InputChanged, function(input)
    if not crownDragInput then return end

    local isMouseMove = crownDragInput.UserInputType == Enum.UserInputType.MouseButton1
        and input.UserInputType == Enum.UserInputType.MouseMovement
    local isTouchMove = crownDragInput.UserInputType == Enum.UserInputType.Touch
        and input == crownDragInput

    if not isMouseMove and not isTouchMove then return end

    local delta = input.Position - crownDragStart
    if not crownDidDrag and delta.Magnitude < DRAG_THRESHOLD_MOVE then
        return
    end

    crownDidDrag = true
    suppressCrownClickUntil = os.clock() + 0.35

    local startX = crownBarStart.X.Scale * (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize.X or 1280)
        + crownBarStart.X.Offset
    local startY = crownBarStart.Y.Scale * (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize.Y or 720)
        + crownBarStart.Y.Offset

    topBar.Position = clampBarPosition(startX + delta.X, startY + delta.Y)
end)

local function finishCrownDrag(input)
    if not crownDragInput then return end

    local matchingMouse = crownDragInput.UserInputType == Enum.UserInputType.MouseButton1
        and input.UserInputType == Enum.UserInputType.MouseButton1
    local matchingTouch = crownDragInput.UserInputType == Enum.UserInputType.Touch
        and input == crownDragInput

    if matchingMouse or matchingTouch then
        crownDragInput = nil
        crownDragStart = nil
        crownBarStart = nil
        crownDidDrag = false
    end
end

VXC(UserInputService.InputEnded, finishCrownDrag)

local toggleVisionXHome -- definido no bloco integrado da Home, no final do arquivo

crownButton.MouseButton1Click:Connect(function()
    if os.clock() < suppressCrownClickUntil then
        return
    end
    if crownBusy then return end
    crownBusy = true

    TweenService:Create(crownScale, TweenInfo.new(0.1), {
        Scale = 0.9
    }):Play()

    task.delay(0.1, function()
        if crownScale.Parent then
            TweenService:Create(crownScale, TweenInfo.new(0.12), {
                Scale = 1
            }):Play()
        end
    end)

    -- O botão da coroa que já existe na barra superior abre/fecha a Home.
    -- Se estava so a coroa, o clique mostra a barra e abre o menu junto.
    local wasCollapsed = not BarUI.expanded
    BarUI.setExpanded(true)
    if toggleVisionXHome then
        toggleVisionXHome(wasCollapsed)
    end

    task.delay(0.25, function()
        crownBusy = false
    end)
end)

--========================================================
-- METRICS
--========================================================

local metricsHolder = Instance.new("Frame")
metricsHolder.Size = UDim2.fromOffset(198,20)
metricsHolder.Position = UDim2.fromOffset(36,30)
metricsHolder.BackgroundTransparency = 1
metricsHolder.ZIndex = 6
metricsHolder.Parent = BarUI.holder

local function makeSlot(order,iconId,suffix,showDiv)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0.3333,0,1,0)
    btn.Position = UDim2.new((order-1)*0.3333,0,0,0)
    btn.BackgroundTransparency = 1
    btn.Text = ""
    btn.AutoButtonColor = false
    btn.Active = true
    btn.ZIndex = 7
    btn.Parent = metricsHolder

    local ic = Instance.new("ImageLabel")
    ic.Size = UDim2.fromOffset(13,13)
    ic.Position = UDim2.new(0,0,0.5,0)
    ic.AnchorPoint = Vector2.new(0,0.5)
    ic.BackgroundTransparency = 1
    ic.ScaleType = Enum.ScaleType.Fit
    ic.ZIndex = 8
    ic.Parent = btn
    loadImage(ic, iconId, function() end)

    local vl = Instance.new("TextLabel")
    vl.Size = UDim2.new(1,-18,1,0)
    vl.Position = UDim2.new(0,16,0,0)
    vl.BackgroundTransparency = 1
    vl.FontFace = VXFont.Bold
    vl.Text = "-- "..suffix
    vl.TextColor3 = COLORS.TextWhite
    vl.TextSize = 9
    vl.TextXAlignment = Enum.TextXAlignment.Left
    vl.TextTruncate = Enum.TextTruncate.AtEnd
    vl.ZIndex = 8
    vl.Parent = btn

    if showDiv then
        local d = Instance.new("Frame")
        d.Size = UDim2.fromOffset(1,11)
        d.Position = UDim2.new(1,0,0.5,0)
        d.AnchorPoint = Vector2.new(0.5,0.5)
        d.BackgroundColor3 = COLORS.Divider
        d.BorderSizePixel = 0
        d.ZIndex = 7
        d.Parent = btn
    end
    return btn,vl
end

local pingBtn,topPingVal = makeSlot(1,ICONS.Ping,"ms",true)
local fpsBtn,topFpsVal = makeSlot(2,ICONS.Fps,"fps",true)
local playersBtn,topPlayersVal = makeSlot(3,ICONS.Players,"players",false)

--========================================================
-- DRAG SYSTEM
-- A barra é arrastada segurando o botão da coroa (implementado acima).
-- Os botões de ping, FPS e jogadores continuam reservados aos seus cliques.
--========================================================

--========================================================
-- PING / FPS / PLAYERS NA BARRA (os paineis que abriam foram removidos)
--========================================================

local function hideAll() end -- os modulos ainda recebem esta funcao

local function refreshPlayers()
    topPlayersVal.Text = #Players:GetPlayers() .. " players"
end
VXC(Players.PlayerAdded, refreshPlayers)
VXC(Players.PlayerRemoving, function() task.defer(refreshPlayers) end)
refreshPlayers()

do
    local frameCount, lastTime = 0, os.clock()
    VXC(RunService.RenderStepped, function()
        frameCount += 1
        local now = os.clock()
        if now - lastTime < 0.5 then return end
        topFpsVal.Text = math.floor(frameCount / (now - lastTime) + 0.5) .. " fps"
        frameCount, lastTime = 0, now
        local ok, v = pcall(function() return player:GetNetworkPing() end)
        if ok and type(v) == "number" and v >= 0 then
            topPingVal.Text = math.floor(v * 1000 + 0.5) .. " ms"
        else
            topPingVal.Text = "-- ms"
        end
    end)
end

-- Tocar nos numeros mantem a barra aberta.
for _, btn in ipairs({ pingBtn, fpsBtn, playersBtn }) do
    btn.MouseButton1Click:Connect(function() BarUI.lastUse = os.clock() end)
end

-- Depois de 5 segundos sem mexer, fica so a coroa.
task.spawn(function()
    while screenGui.Parent do
        task.wait(0.25)
        if crownDragInput then
            BarUI.lastUse = os.clock()
        elseif BarUI.expanded and os.clock() - BarUI.lastUse >= 5 then
            BarUI.setExpanded(false)
        end
    end
end)

--========================================================
-- VISIONX HOME INTEGRADA NA BARRA SUPERIOR EXISTENTE
-- Não cria outro botão. O botão da coroa em topBar abre/fecha esta janela.
--========================================================

local HOME_ASSETS = {
    NatalBar = "rbxassetid://86273388844440",   -- fundo da barra (mini menu)
    Holly = "rbxassetid://76245087559087",      -- enfeite verde da barra
    Background = "rbxassetid://72546029198046", -- original
    Logo = "rbxassetid://88368310634967",       -- original
    MonoLogo = "rbxassetid://108497910999086",  -- preto e branco
    MonoBar = "rbxassetid://122304775431314",   -- fundo da barra preto e branco
    NatalBackground = "rbxassetid://133544864612759",
    NatalLogo = "rbxassetid://138927772860571",
    Card = "rbxassetid://127720046233330",
    Tab = "rbxassetid://94797982916157",        -- aba selecionada (com neve)
    Sidebar = "rbxassetid://76695091562985",    -- fundo da barra das abas
}

local HOME_COLORS = {
    Background = Color3.fromRGB(14, 8, 26),
    Panel = Color3.fromRGB(24, 15, 42),
    PanelSoft = Color3.fromRGB(42, 14, 96),
    Purple = Color3.fromRGB(151, 55, 255),
    PurpleBright = Color3.fromRGB(190, 105, 255),
    PurpleDark = Color3.fromRGB(72, 48, 112),
    White = Color3.fromRGB(247, 242, 255),
}

local function homeCorner(object, radius)
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, radius)
    corner.Parent = object
    return corner
end

local function homeStroke(object, color, thickness, transparency)
    local stroke = Instance.new("UIStroke")
    stroke.Color = color
    stroke.Thickness = thickness or 1
    stroke.Transparency = transparency or 0
    stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    stroke.Parent = object
    return stroke
end

local function homeTween(object, duration, properties, style, direction)
    local animation = TweenService:Create(object, TweenInfo.new(
        duration,
        style or Enum.EasingStyle.Quint,
        direction or Enum.EasingDirection.Out
    ), properties)
    animation:Play()
    return animation
end

-- Janela principal 620 x 410, posicionada no centro ao abrir.
-- O fundo externo é escuro (sem placa/sombra roxa translúcida).
local HOME_BASE_W = 650
local HOME_BASE_H = 400

local homeWindow = Instance.new("CanvasGroup") -- permite esmaecer o menu inteiro de uma vez
homeWindow.Name = "VisionXHomeWindow"
homeWindow.AnchorPoint = Vector2.new(0.5, 0)
homeWindow.Position = UDim2.fromOffset(0, 0)
homeWindow.Size = UDim2.fromOffset(HOME_BASE_W, HOME_BASE_H)
homeWindow.BackgroundColor3 = Color3.new(1, 1, 1)
homeWindow.BackgroundTransparency = 1
homeWindow.Visible = false
homeWindow.ClipsDescendants = true
homeWindow.ZIndex = 41
homeWindow.Parent = screenGui
homeCorner(homeWindow, 22)
-- sem a listra roxa em volta do menu

local homeGradient = Instance.new("UIGradient")
homeGradient.Color = ColorSequence.new({
    ColorSequenceKeypoint.new(0, Color3.fromRGB(23, 12, 43)),
    ColorSequenceKeypoint.new(0.55, Color3.fromRGB(16, 9, 30)),
    ColorSequenceKeypoint.new(1, Color3.fromRGB(11, 5, 19)),
})
homeGradient.Rotation = 65
-- o fundo fica num quadro proprio (no CanvasGroup o degrade pintaria o menu todo)
do
    local background = Instance.new("Frame")
    background.Name = "Background"
    background.Size = UDim2.fromScale(1, 1)
    background.BackgroundColor3 = Color3.new(1, 1, 1)
    background.BorderSizePixel = 0
    background.ZIndex = 40
    background.Parent = homeWindow
    homeCorner(background, 22)
    homeGradient.Parent = background
end

local homeScale = Instance.new("UIScale")
homeScale.Scale = 1
homeScale.Parent = homeWindow

-- Faixa de luz roxa percorre continuamente a BORDA do menu.
-- Não há partículas/bolinhas orbitando ao redor da janela.
local borderGlow = Instance.new("UIStroke")
borderGlow.Name = "AnimatedBorderGlow"
borderGlow.Color = HOME_COLORS.PurpleBright
borderGlow.Thickness = 3.2
borderGlow.Transparency = 0
borderGlow.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
borderGlow.Parent = homeWindow

local borderGradient = Instance.new("UIGradient")
borderGradient.Color = ColorSequence.new({
    ColorSequenceKeypoint.new(0.00, Color3.fromRGB(255, 222, 160)),
    ColorSequenceKeypoint.new(0.20, Color3.fromRGB(139, 61, 255)),
    ColorSequenceKeypoint.new(0.38, Color3.fromRGB(60, 22, 110)),
    ColorSequenceKeypoint.new(0.52, Color3.fromRGB(139, 61, 255)),
    ColorSequenceKeypoint.new(0.78, Color3.fromRGB(255, 222, 160)),
    ColorSequenceKeypoint.new(1.00, Color3.fromRGB(255, 222, 160)),
})
borderGradient.Parent = borderGlow

local borderFlow = TweenService:Create(
    borderGradient,
    TweenInfo.new(5.5, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1, false),
    {Rotation = 360}
)
borderGlow.Enabled = false -- sem o brilho girando na borda

local homeClose -- usado fora do bloco (fechar a janela)
do
-- Layout igual ao mockup: sidebar com 7 abas, barra de busca/ping/fechar,
-- banner, Quick Toggles e Presets.
local Lighting = game:GetService("Lighting")
local HttpService = game:GetService("HttpService")

-- Impede o Roblox de traduzir os textos do menu (Visuals -> Visuais etc.).
screenGui.AutoLocalize = false

-- IDs de Decal/Model nao carregam em ImageLabel. Resolve o ID da Imagem em
-- tempo de execucao (GetObjects); se ja for Imagem, usa direto.
local iconCache = {}
local function applyIcon(img, assetId)
    local num = tostring(assetId):match("%d+")
    if not num then return end
    img:SetAttribute("Wanted", num)
    if iconCache[num] then
        img.Image = iconCache[num]
        return
    end
    img.Image = assetId
    task.spawn(function()
        local resolved = nil
        pcall(function()
            local objects = game:GetObjects("rbxassetid://" .. num)
            local root = objects and objects[1]
            if not root then return end
            local function pick(o)
                if o:IsA("Decal") or o:IsA("Texture") then return o.Texture end
                if o:IsA("ImageLabel") or o:IsA("ImageButton") then return o.Image end
                return nil
            end
            resolved = pick(root)
            if not resolved or resolved == "" then
                for _, d in ipairs(root:GetDescendants()) do
                    local found = pick(d)
                    if found and found ~= "" then resolved = found break end
                end
            end
            root:Destroy()
        end)
        if resolved and resolved ~= "" then
            iconCache[num] = resolved
            if img.Parent and img:GetAttribute("Wanted") == num then img.Image = resolved end
        end
    end)
end

do
    local holly = Instance.new("ImageLabel")
    holly.Name = "Holly"
    holly.AnchorPoint = Vector2.new(1, 0)
    holly.Position = UDim2.new(1, 0, 0, 0)
    holly.Size = UDim2.fromOffset(40, 40)
    holly.BackgroundTransparency = 1
    holly.ScaleType = Enum.ScaleType.Fit
    holly.ZIndex = 6 -- atras dos textos de ping/fps/players
    holly.Parent = BarUI.holder
    applyIcon(holly, HOME_ASSETS.Holly)
    Theme.hook(function(natal)
        holly.Visible = natal
        applyIcon(BarUI.bg, Theme.mono and HOME_ASSETS.MonoBar or (natal and HOME_ASSETS.NatalBar or BAR_IMAGE))
    end)
end

local TAB_DEFS = {
    { name = "Home",     icon = "rbxassetid://76683614189041" },
    { name = "Combat",   icon = "rbxassetid://124765175357642" },
    { name = "Visuals",  icon = "rbxassetid://78168444069728" },
    { name = "Survivor", icon = "rbxassetid://140170236274070" },
    { name = "Killer",   icon = "rbxassetid://70798971477735" },
    { name = "Misc",     icon = "rbxassetid://92082638574616" },
    { name = "Settings", icon = "rbxassetid://77836587025140" },
}

local HOME_MUTED = Color3.fromRGB(190, 170, 225)
local CARD_BG = Color3.fromRGB(30, 20, 50)

----------------------------------------------------------------
-- SIDEBAR
----------------------------------------------------------------
local rightGlow = Instance.new("Frame")
rightGlow.Name = "RightGlow"
rightGlow.AnchorPoint = Vector2.new(1, 0)
rightGlow.Position = UDim2.fromScale(1, 0)
rightGlow.Size = UDim2.fromScale(0.62, 1)
rightGlow.BackgroundColor3 = Color3.fromRGB(150, 55, 255)
rightGlow.BorderSizePixel = 0
rightGlow.ZIndex = 41
rightGlow.Visible = false
rightGlow.Parent = homeWindow
homeCorner(rightGlow, 17)
local rightGlowGradient = Instance.new("UIGradient")
rightGlowGradient.Transparency = NumberSequence.new({
    NumberSequenceKeypoint.new(0, 1),
    NumberSequenceKeypoint.new(0.45, 0.93),
    NumberSequenceKeypoint.new(1, 0.55),
})
rightGlowGradient.Rotation = 0
rightGlowGradient.Parent = rightGlow

local homeSidebar = Instance.new("Frame")
homeSidebar.Name = "Sidebar"
homeSidebar.Size = UDim2.new(0, 164, 1, -20)
homeSidebar.Position = UDim2.fromOffset(10, 10)
homeSidebar.BackgroundColor3 = CARD_BG
homeSidebar.ZIndex = 42
homeSidebar.BackgroundColor3 = Color3.new(1, 1, 1)
homeSidebar.BackgroundTransparency = 0.96
homeSidebar.Parent = homeWindow
homeCorner(homeSidebar, 15)
local sidebarStroke = homeStroke(homeSidebar, Color3.new(1, 1, 1), 1, 0.89)
do
    local art = Instance.new("ImageLabel")
    art.Name = "SidebarImage"
    art.Size = UDim2.fromScale(1, 1)
    art.BackgroundTransparency = 1
    art.ScaleType = Enum.ScaleType.Stretch
    art.ZIndex = 42
    art.Parent = homeSidebar
    homeCorner(art, 15)
    applyIcon(art, HOME_ASSETS.Sidebar)
    Theme.hook(function(natal)
        art.Visible = natal
        sidebarStroke.Enabled = not natal
        homeSidebar.BackgroundTransparency = natal and 1 or 0.96
    end)
end

local homeBrand = Instance.new("Frame")
homeBrand.Name = "Brand"
homeBrand.Size = UDim2.new(1, -18, 0, 88)
homeBrand.Position = UDim2.fromOffset(9, 6)
homeBrand.BackgroundTransparency = 1
homeBrand.ZIndex = 43
homeBrand.Parent = homeSidebar

local logoBox = Instance.new("Frame")
logoBox.Size = UDim2.fromOffset(64, 64)
logoBox.Position = UDim2.new(0.5, 0, 0, 0)
logoBox.AnchorPoint = Vector2.new(0.5, 0)
logoBox.BackgroundTransparency = 1
logoBox.BackgroundColor3 = Color3.fromRGB(46, 16, 92)
logoBox.ZIndex = 43
logoBox.Parent = homeBrand
homeCorner(logoBox, 11)

local homeLogo = Instance.new("ImageLabel")
homeLogo.Name = "VisionXLogo"
homeLogo.Size = UDim2.fromScale(1, 1)
homeLogo.Position = UDim2.fromScale(0.5, 0.5)
homeLogo.AnchorPoint = Vector2.new(0.5, 0.5)
homeLogo.BackgroundTransparency = 1
homeLogo.ScaleType = Enum.ScaleType.Fit
homeLogo.ZIndex = 44
homeLogo.Parent = logoBox
homeLogo:SetAttribute("VXKeepColor", true)     -- a imagem ja vem na cor certa
crownButton:SetAttribute("VXKeepColor", true)
Theme.hook(function(natal)
    local id = Theme.mono and HOME_ASSETS.MonoLogo or (natal and HOME_ASSETS.NatalLogo or HOME_ASSETS.Logo)
    crownFallback.TextColor3 = Theme.mono and Color3.new(1, 1, 1) or COLORS.PurpleLight
    applyIcon(homeLogo, id)
    applyIcon(crownButton, id)
    crownFallback.Visible = false
    crownButton.BackgroundTransparency = 1
    -- se a coroa nao aparecer, tenta pela miniatura do Roblox; se ainda assim falhar, mostra o simbolo
    local num = id:match("%d+")
    task.spawn(function()
        task.wait(3)
        if crownButton:GetAttribute("Wanted") ~= num or crownButton.IsLoaded then return end
        crownButton.Image = "rbxthumb://type=Asset&id=" .. num .. "&w=420&h=420"
        task.wait(5)
        if crownButton:GetAttribute("Wanted") == num and not crownButton.IsLoaded then
            crownFallback.Visible = true
        end
    end)
    crownCorner.CornerRadius = UDim.new(natal and 0 or 1, 0) -- redondo cortaria o gorro
end)

local homeBrandName = Instance.new("TextLabel")
homeBrandName.Size = UDim2.new(1, 0, 0, 18)
homeBrandName.Position = UDim2.fromOffset(0, 68)
homeBrandName.BackgroundTransparency = 1
homeBrandName.FontFace = VXFont.Bold
homeBrandName.Text = "V I S I O N X"
homeBrandName.TextColor3 = Color3.fromRGB(255, 226, 170)
homeBrandName.TextSize = 14
homeBrandName.ZIndex = 44
homeBrandName.Parent = homeBrand

local homeSubtitle = Instance.new("TextLabel")
homeSubtitle.Size = UDim2.new(1, -48, 0, 14)
homeSubtitle.Position = UDim2.fromOffset(47, 25)
homeSubtitle.BackgroundTransparency = 1
homeSubtitle.FontFace = VXFont.Medium
homeSubtitle.Text = "Premium · v1.0"
homeSubtitle.TextColor3 = HOME_COLORS.PurpleBright
homeSubtitle.TextSize = 11
homeSubtitle.TextXAlignment = Enum.TextXAlignment.Left
homeSubtitle.ZIndex = 44
homeSubtitle.Visible = false
homeSubtitle.Parent = homeBrand

local brandDivider = Instance.new("Frame")
brandDivider.Size = UDim2.new(1, -18, 0, 1)
brandDivider.Position = UDim2.fromOffset(9, 62)
brandDivider.BackgroundColor3 = HOME_COLORS.PurpleDark
brandDivider.BorderSizePixel = 0
brandDivider.ZIndex = 43
brandDivider.Visible = false
brandDivider.Parent = homeSidebar

local tabList = Instance.new("ScrollingFrame")
tabList.Name = "TabList"
tabList.Size = UDim2.new(1, -18, 1, -170)
tabList.Position = UDim2.fromOffset(9, 100)
tabList.BackgroundTransparency = 1
tabList.BorderSizePixel = 0
tabList.ScrollBarThickness = 2
tabList.ScrollBarImageColor3 = HOME_COLORS.PurpleBright
tabList.ScrollingDirection = Enum.ScrollingDirection.Y
tabList.CanvasSize = UDim2.new(0, 0, 0, 0)
tabList.AutomaticCanvasSize = Enum.AutomaticSize.Y
tabList.ZIndex = 43
tabList.Parent = homeSidebar

local tabLayout = Instance.new("UIListLayout")
tabLayout.Padding = UDim.new(0, 3)
tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
tabLayout.Parent = tabList

local tabPadding = Instance.new("UIPadding")
tabPadding.PaddingTop = UDim.new(0, 8)
tabPadding.PaddingLeft = UDim.new(0, 3)
tabPadding.Parent = tabList

-- Card do usuario
local userCard = Instance.new("Frame")
userCard.Name = "UserCard"
userCard.Size = UDim2.new(1, -18, 0, 54)
userCard.AnchorPoint = Vector2.new(0, 1)
userCard.Position = UDim2.new(0, 9, 1, -9)
userCard.BackgroundColor3 = Color3.fromRGB(44, 18, 84)
userCard.ZIndex = 43
userCard.Parent = homeSidebar
homeCorner(userCard, 13)
homeStroke(userCard, HOME_COLORS.Purple, 1, 0.4)

local userAvatar = Instance.new("ImageLabel")
userAvatar.Size = UDim2.fromOffset(34, 34)
userAvatar.Position = UDim2.new(0, 8, 0.5, 0)
userAvatar.AnchorPoint = Vector2.new(0, 0.5)
userAvatar.BackgroundColor3 = HOME_COLORS.PurpleDark
userAvatar.ZIndex = 44
userAvatar.Parent = userCard
userAvatar:SetAttribute("VXKeepColor", true)
homeCorner(userAvatar, 17)
homeStroke(userAvatar, HOME_COLORS.PurpleBright, 1.5, 0)

local userOnline = Instance.new("Frame")
userOnline.Size = UDim2.fromOffset(10, 10)
userOnline.Position = UDim2.new(0, 34, 0.5, 8)
userOnline.BackgroundColor3 = COLORS.GreenDot
userOnline.ZIndex = 46
userOnline.Parent = userCard
homeCorner(userOnline, 5)
homeStroke(userOnline, Color3.fromRGB(44, 18, 84), 2, 0)

local function userLine(y, size, font, color)
    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, -54, 0, 13)
    label.Position = UDim2.fromOffset(50, y)
    label.BackgroundTransparency = 1
    label.FontFace = font
    label.TextColor3 = color
    label.TextSize = size
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.TextTruncate = Enum.TextTruncate.AtEnd
    label.ZIndex = 44
    label.Parent = userCard
    return label
end

local userName = userLine(7, 12, VXFont.Bold, HOME_COLORS.White)
userName.Text = player.DisplayName
local userHandle = userLine(21, 10, VXFont.Medium, HOME_COLORS.PurpleBright)
userHandle.Text = "@" .. player.Name
local userSession = userLine(34, 10, VXFont.Regular, HOME_MUTED)
userSession.Text = "Executor · 00:00:00"

task.spawn(function()
    local ok, img = pcall(function()
        return Players:GetUserThumbnailAsync(
            player.UserId,
            Enum.ThumbnailType.HeadShot,
            Enum.ThumbnailSize.Size100x100
        )
    end)
    if ok and img and userAvatar.Parent then
        userAvatar.Image = img
    end
end)

task.spawn(function()
    local execName = "Executor"
    local okExec, result = pcall(function()
        return identifyexecutor and identifyexecutor() or nil
    end)
    if okExec and type(result) == "string" and result ~= "" then
        execName = result
    end
    local startedAt = os.time()
    while userSession.Parent do
        local elapsed = math.max(0, os.time() - startedAt)
        userSession.Text = string.format(
            "%s · %02d:%02d:%02d",
            execName,
            math.floor(elapsed / 3600),
            math.floor(elapsed / 60) % 60,
            elapsed % 60
        )
        task.wait(1)
    end
end)

----------------------------------------------------------------
-- CONTEUDO
----------------------------------------------------------------
local homeContent = Instance.new("Frame")
homeContent.Name = "Content"
homeContent.Position = UDim2.fromOffset(184, 10)
homeContent.Size = UDim2.new(1, -194, 1, -20)
homeContent.BackgroundTransparency = 1
homeContent.ZIndex = 42
homeContent.Parent = homeWindow

-- Barra superior: busca | ping+fps | fechar
local topBar = Instance.new("Frame")
topBar.Name = "TopBar"
topBar.Size = UDim2.new(1, 0, 0, 40)
topBar.BackgroundTransparency = 1
topBar.ZIndex = 43
topBar.Parent = homeContent

local topLayout = Instance.new("UIListLayout")
topLayout.FillDirection = Enum.FillDirection.Horizontal
topLayout.Padding = UDim.new(0, 8)
topLayout.SortOrder = Enum.SortOrder.LayoutOrder
topLayout.Parent = topBar

local searchBox = Instance.new("Frame")
searchBox.LayoutOrder = 1
searchBox.Size = UDim2.new(1, -(112 + 34 * 3 + 32), 1, 0)
searchBox.BackgroundColor3 = CARD_BG
searchBox.ZIndex = 43
searchBox.Parent = topBar
homeCorner(searchBox, 13)
homeStroke(searchBox, Color3.new(1, 1, 1), 1, 0.87)

local searchInput = Instance.new("TextBox")
searchInput.Size = UDim2.new(1, -24, 1, 0)
searchInput.Position = UDim2.fromOffset(12, 0)
searchInput.BackgroundTransparency = 1
searchInput.ClearTextOnFocus = false
searchInput.FontFace = VXFont.Medium
searchInput.PlaceholderText = "Buscar função..."
searchInput.PlaceholderColor3 = HOME_MUTED
searchInput.Text = ""
searchInput.TextColor3 = HOME_COLORS.White
searchInput.TextSize = 13
searchInput.TextXAlignment = Enum.TextXAlignment.Left
searchInput.ZIndex = 44
searchInput.Parent = searchBox

local statsChip = Instance.new("Frame")
statsChip.LayoutOrder = 2
statsChip.Size = UDim2.new(0, 112, 1, 0)
statsChip.BackgroundColor3 = CARD_BG
statsChip.ZIndex = 43
statsChip.Parent = topBar
homeCorner(statsChip, 13)
homeStroke(statsChip, Color3.new(1, 1, 1), 1, 0.87)

local statsLabel = Instance.new("TextLabel")
statsLabel.Size = UDim2.fromScale(1, 1)
statsLabel.BackgroundTransparency = 1
statsLabel.FontFace = VXFont.Bold
statsLabel.Text = "-- ms | -- fps"
statsLabel.TextColor3 = HOME_COLORS.White
statsLabel.TextSize = 12
statsLabel.ZIndex = 44
statsLabel.Parent = statsChip

task.spawn(function()
    while statsLabel.Parent do
        statsLabel.Text = topPingVal.Text .. " | " .. topFpsVal.Text
        task.wait(0.5)
    end
end)

homeClose = Instance.new("TextButton")
homeClose.Name = "CloseButton"
homeClose.LayoutOrder = 5
homeClose.Size = UDim2.fromOffset(34, 40)
homeClose.BackgroundTransparency = 1
homeClose.BorderSizePixel = 0
homeClose.AutoButtonColor = false
homeClose.Text = ""
homeClose.ZIndex = 44
homeClose.Parent = topBar

-- Paginas (abaixo da barra superior)
local pageFrames = {}

local function newPage(name, scrolling)
    local page = Instance.new(scrolling and "ScrollingFrame" or "Frame")
    if scrolling then
        page.BorderSizePixel = 0
        page.ScrollBarThickness = 3
        page.ScrollBarImageColor3 = HOME_COLORS.PurpleBright
        page.ScrollingDirection = Enum.ScrollingDirection.Y
        page.CanvasSize = UDim2.new(0, 0, 0, 0)
        page.AutomaticCanvasSize = Enum.AutomaticSize.Y
    end
    page.Name = name .. "Page"
    page.Position = UDim2.fromOffset(0, 50)
    page.Size = UDim2.new(1, 0, 1, -50)
    page.BackgroundTransparency = 1
    page.Visible = false
    page.ZIndex = 43
    page.Parent = homeContent
    pageFrames[name] = page
    return page
end

local homePage = newPage("Home", true)


-- Banner
local banner = Instance.new("Frame")
banner.Name = "Banner"
banner.Size = UDim2.new(1, -18, 0, 142)
banner.Position = UDim2.fromOffset(4, 4)
banner.BackgroundColor3 = HOME_COLORS.PanelSoft
banner.ClipsDescendants = true
banner.ZIndex = 43
banner.Parent = homePage
homeCorner(banner, 15)
local bannerStroke = homeStroke(banner, HOME_COLORS.Purple, 1.2, 0.3)

local homeBackground = Instance.new("ImageLabel")
homeBackground.Name = "HomeBackground"
homeBackground.Size = UDim2.fromScale(1, 1)
homeBackground.BackgroundColor3 = HOME_COLORS.PanelSoft
homeBackground.ZIndex = 43
homeBackground.Parent = banner
Theme.hook(function(natal)
    banner.BackgroundTransparency = natal and 1 or 0
    bannerStroke.Enabled = not natal
    homeBackground.BackgroundTransparency = natal and 1 or 0
    homeBackground.ScaleType = natal and Enum.ScaleType.Stretch or Enum.ScaleType.Crop
    homeBackground.ImageTransparency = Theme.mono and 1 or 0
    applyIcon(homeBackground, natal and HOME_ASSETS.NatalBackground or HOME_ASSETS.Background)
end)
homeCorner(homeBackground, 15)

local homeShade = Instance.new("Frame")
homeShade.Size = UDim2.fromScale(1, 1)
homeShade.BackgroundColor3 = Color3.fromRGB(40, 12, 80)
homeShade.BorderSizePixel = 0
homeShade.ZIndex = 44
homeShade.Visible = false
homeShade.Parent = banner
homeCorner(homeShade, 15)
local homeShadeGradient = Instance.new("UIGradient")
homeShadeGradient.Transparency = NumberSequence.new({
    NumberSequenceKeypoint.new(0, 0.1),
    NumberSequenceKeypoint.new(1, 0.65),
})
homeShadeGradient.Parent = homeShade

local welcomeSmall = Instance.new("TextLabel")
welcomeSmall.Size = UDim2.new(1, -170, 0, 14)
welcomeSmall.Position = UDim2.fromOffset(20, 18)
welcomeSmall.BackgroundTransparency = 1
welcomeSmall.FontFace = VXFont.Bold
welcomeSmall.Text = "BEM-VINDO DE VOLTA"
welcomeSmall.TextColor3 = Color3.fromRGB(255, 217, 138)
welcomeSmall.TextSize = 11
welcomeSmall.TextXAlignment = Enum.TextXAlignment.Left
welcomeSmall.ZIndex = 45
welcomeSmall.Parent = banner

local welcomeBig = Instance.new("TextLabel")
welcomeBig.Size = UDim2.new(1, -170, 0, 28)
welcomeBig.Position = UDim2.fromOffset(20, 36)
welcomeBig.BackgroundTransparency = 1
welcomeBig.FontFace = VXFont.Bold
welcomeBig.Text = "Pronto pra jogar, " .. player.DisplayName
welcomeBig.TextColor3 = HOME_COLORS.White
welcomeBig.TextSize = 23
welcomeBig.TextXAlignment = Enum.TextXAlignment.Left
welcomeBig.TextTruncate = Enum.TextTruncate.AtEnd
welcomeBig.ZIndex = 45
welcomeBig.Parent = banner

local welcomeSub = Instance.new("TextLabel")
welcomeSub.Size = UDim2.new(1, -170, 0, 14)
welcomeSub.Position = UDim2.fromOffset(20, 68)
welcomeSub.BackgroundTransparency = 1
welcomeSub.FontFace = VXFont.Medium
welcomeSub.Text = "Nenhum preset salvo"
welcomeSub.TextColor3 = HOME_MUTED
welcomeSub.TextSize = 11
welcomeSub.TextXAlignment = Enum.TextXAlignment.Left
welcomeSub.TextTruncate = Enum.TextTruncate.AtEnd
welcomeSub.ZIndex = 45
welcomeSub.Parent = banner

local loadLastButton = Instance.new("TextButton")
loadLastButton.Size = UDim2.fromOffset(160, 32)
loadLastButton.Position = UDim2.fromOffset(20, 96)
loadLastButton.BackgroundColor3 = Color3.fromRGB(255, 214, 130)
loadLastButton.AutoButtonColor = false
loadLastButton.Text = "CARREGAR PRESET"
loadLastButton.FontFace = VXFont.Bold
loadLastButton.TextSize = 12
loadLastButton.TextColor3 = Color3.fromRGB(42, 11, 85)
loadLastButton.ZIndex = 46
loadLastButton.Parent = banner
homeCorner(loadLastButton, 16)

do
    local crown = Instance.new("ImageLabel")
    crown.Size = UDim2.fromOffset(122, 122)
    crown.AnchorPoint = Vector2.new(1, 0.5)
    crown.Position = UDim2.new(1, -18, 0.5, 0)
    crown.BackgroundTransparency = 1
    crown.ScaleType = Enum.ScaleType.Fit
    crown.ZIndex = 45
    crown.Parent = banner
    Theme.hook(function(natal)
        applyIcon(crown, Theme.mono and HOME_ASSETS.MonoLogo or (natal and HOME_ASSETS.NatalLogo or HOME_ASSETS.Logo))
    end)
    crown:SetAttribute("VXKeepColor", true)
end

-- Rotulos
local function sectionLabel(text, y)
    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, -8, 0, 14)
    label.Position = UDim2.fromOffset(10, y + 4)
    label.BackgroundTransparency = 1
    label.FontFace = VXFont.Bold
    label.Text = text
    label.TextColor3 = HOME_COLORS.PurpleBright
    label.TextSize = 11
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.ZIndex = 43
    label.Parent = homePage
    local line = Instance.new("Frame")
    line.Position = UDim2.fromOffset(110, y + 11)
    line.Size = UDim2.new(1, -128, 0, 1)
    line.BackgroundColor3 = HOME_COLORS.PurpleBright
    line.BorderSizePixel = 0
    line.ZIndex = 43
    line.Parent = homePage
    local fade = Instance.new("UIGradient")
    fade.Transparency = NumberSequence.new(0.2, 1)
    fade.Parent = line
    return label
end

sectionLabel("ATALHOS", 150)

local tileGrid = Instance.new("Frame")
tileGrid.Name = "QuickToggles"
tileGrid.Size = UDim2.new(1, -18, 0, 146)
tileGrid.Position = UDim2.fromOffset(4, 174)
tileGrid.BackgroundTransparency = 1
tileGrid.ZIndex = 43
tileGrid.Parent = homePage

local tileLayout = Instance.new("UIGridLayout")
tileLayout.CellSize = UDim2.new(0.25, -6, 0, 146)
tileLayout.CellPadding = UDim2.fromOffset(8, 8)
tileLayout.SortOrder = Enum.SortOrder.LayoutOrder
tileLayout.Parent = tileGrid

----------------------------------------------------------------
-- Funcoes dos toggles (todas reversiveis)
----------------------------------------------------------------
local afkConnection = nil
local function setAntiAfk(on)
    if on then
        if afkConnection then return end
        local vu = game:GetService("VirtualUser")
        afkConnection = VXC(player.Idled, function()
            pcall(function()
                vu:CaptureController()
                vu:ClickButton2(Vector2.new())
            end)
        end)
    elseif afkConnection then
        afkConnection:Disconnect()
        afkConnection = nil
    end
end

-- FPS Boost v2 (Normal / Modo Batata)
-- * Varredura do mapa em lotes com orcamento de tempo por frame (nao trava, nem no celular).
-- * Pega tudo que nasce depois (novo round) e mantem o ambiente travado enquanto ligado.
-- * Personagens nunca tem material/textura mexidos (so sombra), e Neon/ForceField (avisos do jogo) ficam.
-- * Materiais so em pecas ancoradas (nao muda friccao/fisica de objetos soltos).
-- * Tudo e guardado e volta EXATAMENTE ao que era ao desligar (restauracao tambem em lotes).
-- * Opcoes em FpsBoost.cfg (a aba Visuals mexe nelas); FpsBoost.set(on) liga/desliga.
local FpsBoost = {
    cfg = {
        mats = true,     -- materiais pesados -> SmoothPlastic (pecas ancoradas)
        tex = true,      -- texturas, decals e mapas de superficie do mapa
        shadows = true,  -- sombras (pecas, luzes, global) e reflexos
        parts = true,    -- particulas, trails, beams, fumaca, fogo
        post = true,     -- bloom, blur, sun rays, depth of field...
        water = true,    -- agua do terreno, nuvens e decoracao
        qual = true,     -- qualidade grafica minima e malhas simples
        lights = false,  -- apaga as luzes da cena (point/spot/surface)
        sky = false,     -- tira o ceu e achata a atmosfera
        potato = false,  -- Modo Batata: liga tudo acima e remove tambem ColorCorrection etc.
    },
}
do
    local cfg = FpsBoost.cfg
    local st = nil              -- estado enquanto ligado
    local restoring = false     -- restaurando o estado anterior (async)
    local wantOn = false        -- pediu para ligar enquanto restaurava

    local POST = { "BloomEffect", "BlurEffect", "DepthOfFieldEffect", "SunRaysEffect" }
    local POST_POTATO = { "ColorCorrectionEffect", "BlackAndWhiteEffect", "EqualizeEffect" }

    local function eff(name) return cfg.potato or cfg[name] end

    local function same(a, b)
        if type(a) == "number" and type(b) == "number" then return math.abs(a - b) < 1e-4 end
        return a == b
    end

    local function inChar(d, s)
        local pf = s.pf
        if pf and pf.Parent and d:IsDescendantOf(pf) then return true end
        local m = d:FindFirstAncestorOfClass("Model")
        while m do
            if m:FindFirstChildOfClass("Humanoid") then return true end
            m = m:FindFirstAncestorOfClass("Model")
        end
        return false
    end

    local function apply(d)
        local s = st
        if not s then return end
        local o = s.orig[d]
        -- anota o objeto ANTES de mexer: se uma mudanca der erro, as anteriores ainda voltam
        local function rec()
            if not o then o = {} s.orig[d] = o end
            return o
        end
        if d:IsA("BasePart") then
            if eff("shadows") then
                if d.CastShadow then
                    o = rec()
                    if o.S == nil then o.S = true end
                    d.CastShadow = false
                end
                if d.Reflectance ~= 0 and not inChar(d, s) then
                    o = rec()
                    if o.R == nil then o.R = d.Reflectance end
                    d.Reflectance = 0
                end
            end
            if eff("mats") and d.Anchored then
                local mat = d.Material
                if mat ~= Enum.Material.SmoothPlastic and mat ~= Enum.Material.Neon
                    and mat ~= Enum.Material.ForceField and not inChar(d, s) then
                    o = rec()
                    if o.M == nil then o.M = mat end
                    d.Material = Enum.Material.SmoothPlastic
                end
            end
            if d:IsA("MeshPart") then
                if eff("tex") and d.TextureID ~= "" and not inChar(d, s) then
                    o = rec()
                    if o.T == nil then o.T = d.TextureID end
                    d.TextureID = ""
                end
            end
        elseif d:IsA("Decal") or d:IsA("Texture") then
            if eff("tex") and d.Transparency < 1 and not inChar(d, s) then
                o = rec()
                if o.Tr == nil then o.Tr = d.Transparency end
                d.Transparency = 1
            end
        elseif d:IsA("SurfaceAppearance") then
            if eff("tex") and not inChar(d, s) then
                local keep = o and o.SA
                if not keep then
                    keep = {}
                    o = rec()
                    o.SA = keep
                    for _, p in ipairs({ "NormalMap", "MetalnessMap", "RoughnessMap" }) do
                        local okp, v = pcall(function() return d[p] end)
                        if okp and v ~= "" then keep[p] = v pcall(function() d[p] = "" end) end
                    end
                    if cfg.potato then
                        local okp, v = pcall(function() return d.ColorMap end)
                        if okp and v ~= "" then keep.ColorMap = v pcall(function() d.ColorMap = "" end) end
                    end
                end
            end
        elseif d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Smoke") or d:IsA("Fire")
            or d:IsA("Sparkles") or d:IsA("Beam") then
            if eff("parts") and d.Enabled and not inChar(d, s) then
                o = rec()
                o.E = true
                d.Enabled = false
            end
        elseif d:IsA("Light") then
            if eff("lights") and d.Enabled then
                o = rec()
                o.L = true
                d.Enabled = false
            elseif eff("shadows") and d.Shadows then
                o = rec()
                o.Sh = true
                d.Shadows = false
            end
        end
    end

    local function step(forceAll)
        local s = st
        if not s then return end
        local q, nq = s.q, s.nq
        local budget = forceAll and math.huge or 1
        local t0 = os.clock()
        local n = 0
        while true do
            n = n + 1
            if n % 8 == 0 and os.clock() - t0 > budget then break end
            local d = table.remove(nq)                 -- novos primeiro
            if d then
                if d.Parent then
                    pcall(apply, d)
                    s.done = s.done + 1
                end
            else
                d = table.remove(q)                    -- depois a varredura do mapa
                if not d then s.scanned = true break end
                if d.Parent then
                    pcall(apply, d)
                    s.done = s.done + 1
                    -- nao desce em personagens (pasta Players) nem na camera
                    if not (d == s.pf or d == s.cam) then
                        for _, c in ipairs(d:GetChildren()) do q[#q + 1] = c end
                    end
                end
            end
        end
    end

    ------------------------------------------------------------
    -- Ambiente (iluminacao, terreno, pos-processamento, qualidade)
    ------------------------------------------------------------
    local function envSet(s, obj, prop, val)
        local ok, old = pcall(function() return obj[prop] end)
        if not ok then return end
        s.env[#s.env + 1] = { obj, prop, old, val }
        if not same(old, val) then pcall(function() obj[prop] = val end) end
    end

    local function disablePost(s, inst)
        local list = POST
        for _, cls in ipairs(list) do
            if inst:IsA(cls) and inst.Enabled then envSet(s, inst, "Enabled", false) return end
        end
        if cfg.potato then
            for _, cls in ipairs(POST_POTATO) do
                if inst:IsA(cls) and inst.Enabled then envSet(s, inst, "Enabled", false) return end
            end
        end
    end

    local function flattenAtmosphere(s, a)
        for _, p in ipairs({ "Density", "Haze", "Glare", "Offset" }) do envSet(s, a, p, 0) end
    end

    local function setEnv(s)
        local Lighting = game:GetService("Lighting")
        if eff("shadows") then
            envSet(s, Lighting, "GlobalShadows", false)
            envSet(s, Lighting, "ShadowSoftness", 0)
            envSet(s, Lighting, "EnvironmentDiffuseScale", 0)
            envSet(s, Lighting, "EnvironmentSpecularScale", 0)
        end
        if eff("water") then
            local terrain = workspace:FindFirstChildOfClass("Terrain")
            if terrain then
                envSet(s, terrain, "WaterWaveSize", 0)
                envSet(s, terrain, "WaterWaveSpeed", 0)
                envSet(s, terrain, "WaterReflectance", 0)
                envSet(s, terrain, "Decoration", false)
                local clouds = terrain:FindFirstChildOfClass("Clouds")
                if clouds then envSet(s, clouds, "Enabled", false) end
            end
        end
        if eff("post") then
            for _, ch in ipairs(Lighting:GetChildren()) do disablePost(s, ch) end
            local cam = workspace.CurrentCamera
            if cam then for _, ch in ipairs(cam:GetChildren()) do disablePost(s, ch) end end
        end
        if eff("sky") then
            for _, ch in ipairs(Lighting:GetChildren()) do
                if ch:IsA("Atmosphere") then flattenAtmosphere(s, ch) end
                if ch:IsA("Sky") then
                    s.sky[#s.sky + 1] = { ch, ch.Parent }
                    pcall(function() ch.Parent = nil end)
                end
            end
        end
        s.lightConn = VXC(Lighting.ChildAdded, function(ch)
            pcall(function()
                if eff("post") then disablePost(s, ch) end
                if eff("sky") and ch:IsA("Atmosphere") then flattenAtmosphere(s, ch) end
            end)
        end)
        if eff("qual") then
            pcall(function()
                local r = settings().Rendering
                s.quality = r.QualityLevel
                r.QualityLevel = Enum.QualityLevel.Level01
            end)
            pcall(function()
                local r = settings().Rendering
                s.meshDetail = r.MeshPartDetailLevel
                r.MeshPartDetailLevel = Enum.MeshPartDetailLevel.Level04
            end)
            if cfg.potato and type(sethiddenproperty) == "function" and type(gethiddenproperty) == "function" then
                pcall(function()
                    s.tech = gethiddenproperty(Lighting, "Technology")
                    sethiddenproperty(Lighting, "Technology", Enum.Technology.Compatibility)
                end)
            end
        end
    end

    -- se o jogo mudar um valor enquanto ligado, o valor novo dele passa a ser o "original"
    -- (menos Enabled: efeitos temporarios do jogo nao podem ficar presos ligados)
    local function keepGameValue(r)
        local obj, prop, val = r[1], r[2], r[4]
        local ok, cur = pcall(function() return obj[prop] end)
        if not ok or same(cur, val) then return false end
        if prop ~= "Enabled" then r[3] = cur end
        return true
    end

    local function guard(s)
        for _, r in ipairs(s.env) do
            if r[1].Parent and keepGameValue(r) then
                pcall(function() r[1][r[2]] = r[4] end)
            end
        end
    end

    -- devolve um objeto do mapa; so mexe no que ainda esta com o valor do FPS Boost
    local function undo(d, o)
        local function try(f) pcall(f) end
        if o.M then try(function() if d.Material == Enum.Material.SmoothPlastic then d.Material = o.M end end) end
        if o.R then try(function() if d.Reflectance == 0 then d.Reflectance = o.R end end) end
        if o.S then try(function() d.CastShadow = true end) end
        if o.T then try(function() if d.TextureID == "" then d.TextureID = o.T end end) end
        if o.Tr then try(function() if d.Transparency == 1 then d.Transparency = o.Tr end end) end
        if o.E or o.L then try(function() d.Enabled = true end) end
        if o.Sh then try(function() d.Shadows = true end) end
        if o.SA then
            for p, v in pairs(o.SA) do try(function() d[p] = v end) end
        end
    end

    ------------------------------------------------------------
    -- Liga / desliga
    ------------------------------------------------------------
    local function notify(on)
        if FpsBoost.onState then pcall(FpsBoost.onState, on) end
    end

    local function start()
        local s = {
            orig = {}, q = { workspace }, nq = {}, env = {}, sky = {},
            done = 0, scanned = false, pf = workspace:FindFirstChild("Players"), cam = workspace.CurrentCamera,
        }
        st = s
        setEnv(s)
        s.add = VXC(workspace.DescendantAdded, function(d)
            -- aplica NA HORA em tudo que nasce (troca de mapa, novo round)
            if st ~= s then return end
            pcall(apply, d)
            s.done = s.done + 1
        end)
        -- varredura completa e instantanea (pode travar a tela por um instante)
        pcall(function() while #s.q > 0 do step(true) end end)
        local acc = 0
        s.hb = VXC(game:GetService("RunService").Heartbeat, function(dt)
            local ok, e = pcall(step)
            if not ok then warn("[VisionX FPS] " .. tostring(e)) end
            acc = acc + dt
            if acc >= 1.5 then
                acc = 0
                pcall(guard, s)
            end
        end)
    end

    local function restore(s)
        for _, k in ipairs({ "add", "hb", "lightConn" }) do
            if s[k] then s[k]:Disconnect() end
        end
        -- antes de devolver, confere se o jogo (ou outra opcao) mudou algo desde a ultima checagem
        for _, r in ipairs(s.env) do keepGameValue(r) end
        for i = #s.env, 1, -1 do
            local r = s.env[i]
            pcall(function() r[1][r[2]] = r[3] end)
        end
        -- so devolve o ceu antigo se o jogo nao colocou um ceu novo nesse meio tempo
        local newSky = game:GetService("Lighting"):FindFirstChildOfClass("Sky")
        if not newSky then
            for _, sk in ipairs(s.sky) do pcall(function() sk[1].Parent = sk[2] end) end
        end
        if s.quality then pcall(function() settings().Rendering.QualityLevel = s.quality end) end
        if s.meshDetail then pcall(function() settings().Rendering.MeshPartDetailLevel = s.meshDetail end) end
        if s.tech and type(sethiddenproperty) == "function" then
            pcall(function() sethiddenproperty(game:GetService("Lighting"), "Technology", s.tech) end)
        end
        restoring = true
        task.spawn(function()
            local n = 0
            local t0 = os.clock()
            for d, o in pairs(s.orig) do
                -- tambem devolve pecas guardadas fora do mapa (o jogo pode reutilizar)
                undo(d, o)
                n = n + 1
                if n % 40 == 0 and os.clock() - t0 > 0.003 then
                    task.wait()
                    t0 = os.clock()
                end
            end
            restoring = false
            if wantOn and not st then
                wantOn = false
                start()
                notify(true)
            end
        end)
    end

    function FpsBoost.set(on)
        if on then
            if st then return end
            if restoring then wantOn = true return end
            start()
        else
            wantOn = false
            if not st then return end
            local s = st
            st = nil
            restore(s)
        end
        notify(on and true or false)
    end

    -- aplica de novo com as opcoes atuais (desliga, espera restaurar, liga)
    function FpsBoost.reapply()
        if not st then return false end
        local s = st
        st = nil
        wantOn = true -- antes do restore: se ele terminar na hora, ja religa
        restore(s)
        return true
    end

    function FpsBoost.isOn() return st ~= nil end

    function FpsBoost.status()
        if not st then return restoring and "restaurando..." or "desligado" end
        return string.format("ligado | %d objetos tratados%s", st.done, st.scanned and " | mapa completo" or " | varrendo...")
    end
end

local setFpsBoost = FpsBoost.set

local fullbrightSaved = nil
local function setFullbright(on)
    if on then
        if fullbrightSaved then return end
        fullbrightSaved = {
            Brightness = Lighting.Brightness,
            ClockTime = Lighting.ClockTime,
            Ambient = Lighting.Ambient,
            OutdoorAmbient = Lighting.OutdoorAmbient,
        }
        Lighting.Brightness = 2
        Lighting.ClockTime = 14
        Lighting.Ambient = Color3.fromRGB(178, 178, 178)
        Lighting.OutdoorAmbient = Color3.fromRGB(178, 178, 178)
    elseif fullbrightSaved then
        for prop, value in pairs(fullbrightSaved) do
            Lighting[prop] = value
        end
        fullbrightSaved = nil
    end
end

local noFogSaved = nil
local function setNoFog(on)
    if on then
        if noFogSaved then return end
        noFogSaved = { FogEnd = Lighting.FogEnd, FogStart = Lighting.FogStart, atmos = {} }
        Lighting.FogEnd = 9e8
        for _, a in ipairs(Lighting:GetChildren()) do
            if a:IsA("Atmosphere") then
                table.insert(noFogSaved.atmos, { inst = a, Density = a.Density, Haze = a.Haze })
                a.Density = 0
                a.Haze = 0
            end
        end
    elseif noFogSaved then
        Lighting.FogEnd = noFogSaved.FogEnd
        Lighting.FogStart = noFogSaved.FogStart
        for _, item in ipairs(noFogSaved.atmos) do
            if item.inst.Parent then
                item.inst.Density = item.Density
                item.inst.Haze = item.Haze
            end
        end
        noFogSaved = nil
    end
end

local TOGGLE_DEFS = {
    { label = "Anti-AFK", desc = "Nunca é expulso",   icon = "rbxassetid://95420555897975", fn = setAntiAfk },
    { label = "FPS Boost", desc = "Jogo mais leve",  icon = "rbxassetid://88130962844548", fn = setFpsBoost },
    { label = "Fullbright", desc = "Mapa iluminado", icon = "rbxassetid://123059370331881", fn = setFullbright },
    { label = "No Fog", desc = "Sem neblina",     icon = "rbxassetid://106531266373818",  fn = setNoFog },
}

local toggleApi = {} -- label -> { set = function(bool), get = function() }
VXSession.toggleApi = toggleApi -- o botao Fechar usa esta lista
local tileByLabel = {}

for order, def in ipairs(TOGGLE_DEFS) do
    local tile = Instance.new("TextButton")
    tile.Name = def.label
    tile.LayoutOrder = order
    tile.BackgroundColor3 = CARD_BG
    tile.AutoButtonColor = false
    tile.Text = ""
    tile.ZIndex = 44
    tile.Parent = tileGrid
    homeCorner(tile, 14)
    local tileStroke = homeStroke(tile, HOME_COLORS.PurpleDark, 1.2, 1)

    local tileBg = Instance.new("ImageLabel")
    tileBg.Name = "CardImage"
    tileBg.Size = UDim2.fromScale(1, 1)
    tileBg.BackgroundTransparency = 1
    tileBg.ScaleType = Enum.ScaleType.Stretch
    tileBg.ZIndex = 44
    tileBg.Parent = tile
    applyIcon(tileBg, HOME_ASSETS.Card)
    Theme.hook(function(natal)
        tile.BackgroundTransparency = natal and 1 or 0
        tileBg.Visible = natal
    end)

    local orb = Instance.new("Frame")
    orb.Size = UDim2.fromOffset(54, 54)
    orb.AnchorPoint = Vector2.new(0.5, 0)
    orb.Position = UDim2.new(0.5, 0, 0, 12)
    orb.BackgroundColor3 = Color3.fromRGB(44, 32, 68)
    orb.BorderSizePixel = 0
    orb.ZIndex = 45
    orb.Parent = tile
    homeCorner(orb, 27)
    local orbStroke = homeStroke(orb, Color3.new(1, 1, 1), 1, 0.82)

    local tileIcon = Instance.new("ImageLabel")
    tileIcon.Size = UDim2.fromOffset(28, 28)
    tileIcon.AnchorPoint = Vector2.new(0.5, 0.5)
    tileIcon.Position = UDim2.fromScale(0.5, 0.5)
    tileIcon.BackgroundTransparency = 1
    tileIcon.ScaleType = Enum.ScaleType.Fit
    tileIcon.ImageColor3 = HOME_MUTED
    tileIcon.ZIndex = 46
    tileIcon.Parent = orb
    applyIcon(tileIcon, def.icon)

    local function cardText(y, size, font, text)
        local label = Instance.new("TextLabel")
        label.Size = UDim2.new(1, -8, 0, 14)
        label.Position = UDim2.fromOffset(4, y)
        label.BackgroundTransparency = 1
        label.FontFace = font
        label.Text = text
        label.TextColor3 = HOME_MUTED
        label.TextSize = size
        label.ZIndex = 45
        label.Parent = tile
        return label
    end
    local tileText = cardText(76, 13, VXFont.Bold, def.label)
    tileText.TextColor3 = HOME_COLORS.White
    cardText(93, 10, VXFont.Regular, def.desc)
    local tileState = cardText(114, 9, VXFont.ExtraBold, "DESLIGADO")

    local bar = Instance.new("Frame")
    bar.Size = UDim2.fromOffset(48, 4)
    bar.AnchorPoint = Vector2.new(0.5, 0)
    bar.Position = UDim2.new(0.5, 0, 0, 133)
    bar.BackgroundColor3 = Color3.fromRGB(62, 50, 88)
    bar.BorderSizePixel = 0
    bar.ZIndex = 45
    bar.Parent = tile
    homeCorner(bar, 2)

    local on = false
    local function paint()
        local gold = Color3.fromRGB(255, 217, 138)
        homeTween(tile, 0.14, { BackgroundColor3 = on and Color3.fromRGB(66, 31, 122) or CARD_BG })
        homeTween(tileStroke, 0.14, { Color = on and HOME_COLORS.PurpleBright or HOME_COLORS.PurpleDark })
        homeTween(orb, 0.14, { BackgroundColor3 = on and HOME_COLORS.Purple or Color3.fromRGB(44, 32, 68) })
        homeTween(orbStroke, 0.14, { Thickness = on and 3 or 1 })
        tileIcon.ImageColor3 = on and HOME_COLORS.White or HOME_MUTED
        tileState.TextColor3 = on and gold or HOME_MUTED
        tileState.Text = on and "ATIVO" or "DESLIGADO"
        bar.BackgroundColor3 = on and gold or Color3.fromRGB(62, 50, 88)
    end

    local function setState(target)
        if target == on then return end
        local ok, err = pcall(def.fn, target)
        if ok then
            on = target
        else
            warn("[VisionX] Falha ao alternar " .. def.label .. ": " .. tostring(err))
        end
        paint()
    end

    toggleApi[def.label] = { set = setState, get = function() return on end }
    tileByLabel[def.label] = tile
    tile.MouseButton1Click:Connect(function()
        setState(not on)
    end)
end

-- Busca: filtra os Quick Toggles pelo nome
searchInput:GetPropertyChangedSignal("Text"):Connect(function()
    local query = string.lower(searchInput.Text)
    for label, tile in pairs(tileByLabel) do
        tile.Visible = query == "" or string.find(string.lower(label), query, 1, true) ~= nil
    end
end)

----------------------------------------------------------------
-- PRESETS (salvam o estado dos toggles)
----------------------------------------------------------------
sectionLabel("PRESETS", 326)

local PRESET_FILE = "VisionX_Presets.json"
local presets = {}

local function loadPresets()
    local ok, data = pcall(function()
        if readfile and isfile and isfile(PRESET_FILE) then
            return HttpService:JSONDecode(readfile(PRESET_FILE))
        end
        return nil
    end)
    if ok and type(data) == "table" then
        presets = data
    end
end

local function savePresets()
    pcall(function()
        if writefile then
            writefile(PRESET_FILE, HttpService:JSONEncode(presets))
        end
    end)
end

local presetRow = Instance.new("ScrollingFrame")
presetRow.Name = "PresetRow"
presetRow.Size = UDim2.new(1, -18, 0, 68)
presetRow.Position = UDim2.fromOffset(4, 350)
presetRow.BackgroundTransparency = 1
presetRow.BorderSizePixel = 0
presetRow.ScrollBarThickness = 0
presetRow.ScrollingDirection = Enum.ScrollingDirection.X
presetRow.CanvasSize = UDim2.new(0, 0, 0, 0)
presetRow.AutomaticCanvasSize = Enum.AutomaticSize.X
presetRow.ZIndex = 43
presetRow.Parent = homePage

local presetPadding = Instance.new("UIPadding")
presetPadding.PaddingTop = UDim.new(0, 4)
presetPadding.PaddingBottom = UDim.new(0, 4)
presetPadding.PaddingLeft = UDim.new(0, 4)
presetPadding.PaddingRight = UDim.new(0, 4)
presetPadding.Parent = presetRow

local presetLayout = Instance.new("UIListLayout")
presetLayout.FillDirection = Enum.FillDirection.Horizontal
presetLayout.Padding = UDim.new(0, 8)
presetLayout.SortOrder = Enum.SortOrder.LayoutOrder
presetLayout.Parent = presetRow

local function applyPreset(preset)
    for label, api in pairs(toggleApi) do
        api.set(preset.states and preset.states[label] == true)
    end
end

local function countOn(preset)
    local n = 0
    for _, v in pairs(preset.states or {}) do
        if v then n += 1 end
    end
    return n
end

local renderPresets

local function refreshWelcomeSub()
    local last = presets[#presets]
    welcomeSub.Text = last and ("Último preset: " .. last.name) or "Nenhum preset salvo"
end

renderPresets = function()
    for _, child in ipairs(presetRow:GetChildren()) do
        if child:IsA("GuiObject") then child:Destroy() end
    end

    for index, preset in ipairs(presets) do
        local card = Instance.new("TextButton")
        card.LayoutOrder = index
        card.Size = UDim2.fromOffset(170, 58)
        card.BackgroundColor3 = CARD_BG
        card.AutoButtonColor = false
        card.Text = ""
        card.ZIndex = 44
        card.Parent = presetRow
        homeCorner(card, 14)
        homeStroke(card, HOME_COLORS.PurpleDark, 1.2, 1)

        local badge = Instance.new("TextLabel")
        badge.Size = UDim2.fromOffset(32, 32)
        badge.Position = UDim2.new(0, 10, 0.5, 0)
        badge.AnchorPoint = Vector2.new(0, 0.5)
        badge.BackgroundColor3 = HOME_COLORS.PurpleDark
        badge.FontFace = VXFont.Bold
        badge.Text = string.upper(string.sub(preset.name, 1, 2))
        badge.TextColor3 = HOME_COLORS.White
        badge.TextSize = 11
        badge.ZIndex = 45
        badge.Parent = card
        homeCorner(badge, 16)
        homeStroke(badge, HOME_COLORS.PurpleBright, 1.4, 0)

        local nameLabel = Instance.new("TextLabel")
        nameLabel.Size = UDim2.new(1, -100, 0, 16)
        nameLabel.Position = UDim2.fromOffset(50, 11)
        nameLabel.BackgroundTransparency = 1
        nameLabel.FontFace = VXFont.Bold
        nameLabel.Text = preset.name
        nameLabel.TextColor3 = HOME_COLORS.White
        nameLabel.TextSize = 12
        nameLabel.TextXAlignment = Enum.TextXAlignment.Left
        nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
        nameLabel.ZIndex = 45
        nameLabel.Parent = card

        local countLabel = Instance.new("TextLabel")
        countLabel.Size = UDim2.new(1, -100, 0, 14)
        countLabel.Position = UDim2.fromOffset(50, 30)
        countLabel.BackgroundTransparency = 1
        countLabel.FontFace = VXFont.Medium
        countLabel.Text = countOn(preset) .. " on"
        countLabel.TextColor3 = HOME_MUTED
        countLabel.TextSize = 10
        countLabel.TextXAlignment = Enum.TextXAlignment.Left
        countLabel.ZIndex = 45
        countLabel.Parent = card

        local deleteButton = Instance.new("TextButton")
        deleteButton.Size = UDim2.fromOffset(26, 26)
        deleteButton.AnchorPoint = Vector2.new(1, 0.5)
        deleteButton.Position = UDim2.new(1, -8, 0.5, 0)
        deleteButton.BackgroundTransparency = 1
        deleteButton.Text = "×"
        deleteButton.FontFace = VXFont.Medium
        deleteButton.TextSize = 20
        deleteButton.TextColor3 = HOME_MUTED
        deleteButton.ZIndex = 46
        deleteButton.Parent = card

        card.MouseButton1Click:Connect(function()
            applyPreset(preset)
        end)
        deleteButton.MouseButton1Click:Connect(function()
            table.remove(presets, index)
            savePresets()
            refreshWelcomeSub()
            renderPresets()
        end)
    end

    local addButton = Instance.new("TextButton")
    addButton.LayoutOrder = #presets + 1
    addButton.Size = UDim2.fromOffset(58, 58)
    addButton.BackgroundColor3 = CARD_BG
    addButton.AutoButtonColor = false
    addButton.Text = "+"
    addButton.FontFace = VXFont.Medium
    addButton.TextSize = 26
    addButton.TextColor3 = HOME_COLORS.PurpleBright
    addButton.ZIndex = 44
    addButton.Parent = presetRow
    homeCorner(addButton, 14)
    homeStroke(addButton, HOME_COLORS.Purple, 1.4, 1)

    addButton.MouseButton1Click:Connect(function()
        local states = {}
        for label, api in pairs(toggleApi) do
            states[label] = api.get()
        end
        table.insert(presets, { name = "Preset " .. (#presets + 1), states = states })
        savePresets()
        refreshWelcomeSub()
        renderPresets()
    end)
end

loadPresets()
refreshWelcomeSub()
renderPresets()

loadLastButton.MouseButton1Click:Connect(function()
    local last = presets[#presets]
    if last then applyPreset(last) end
end)


local VX = (getgenv and getgenv()) or _G
VX.VisionXMenu = {
    Players = Players,
    RunService = RunService,
    UserInputService = UserInputService,
    Stats = Stats,
    playerGui = playerGui,
    COLORS = COLORS,
    screenGui = screenGui,
    hideAll = hideAll,
    HOME_COLORS = HOME_COLORS,
    homeCorner = homeCorner,
    homeStroke = homeStroke,
    homeTween = homeTween,
    homeWindow = homeWindow,
    HttpService = HttpService,
    HOME_MUTED = HOME_MUTED,
    CARD_BG = CARD_BG,
    newPage = newPage,
    FpsBoost = FpsBoost,
    toggleApi = toggleApi,
    pageFrames = pageFrames,
    Theme = Theme,
}

for _, def in ipairs(TAB_DEFS) do
    if def.name ~= "Home" and not pageFrames[def.name] then
        local page = newPage(def.name)
        local soon = Instance.new("TextLabel")
        soon.Size = UDim2.fromScale(1, 1)
        soon.BackgroundTransparency = 1
        soon.FontFace = VXFont.Bold
        soon.Text = def.name .. "\nem breve"
        soon.TextColor3 = HOME_MUTED
        soon.TextSize = 16
        soon.ZIndex = 44
        soon.Parent = page
    end
end

----------------------------------------------------------------
-- Botoes das abas
----------------------------------------------------------------
local tabButtons = {}

local pageBase = {} -- posicao original de cada pagina (para a animacao)
local function setActiveTab(name)
    for tabName, refs in pairs(tabButtons) do
        local active = tabName == name
        homeTween(refs.button, 0.14, {
            BackgroundTransparency = (active and not Theme.natal) and 0 or 1,
        })
        refs.indicator.Visible = active and not Theme.natal and not Theme.mono
        refs.selected.Visible = active and Theme.natal
        if active then Theme.tab = name end
        refs.icon.ImageColor3 = active and HOME_COLORS.White or HOME_MUTED
        refs.label.TextColor3 = active and HOME_COLORS.White or HOME_MUTED
        local page = pageFrames[tabName]
        pageBase[page] = pageBase[page] or page.Position
        if active and not page.Visible then
            page.Position = pageBase[page] + UDim2.fromOffset(0, 10)
            homeTween(page, 0.18, { Position = pageBase[page] }, Enum.EasingStyle.Quart)
        end
        page.Visible = active
    end
end

for order, def in ipairs(TAB_DEFS) do
    local button = Instance.new("TextButton")
    button.Name = def.name .. "Tab"
    button.LayoutOrder = order
    button.Size = UDim2.new(1, -8, 0, 33) -- folga: a selecao nao e cortada na lateral
    button.BackgroundColor3 = HOME_COLORS.Purple
    button.BackgroundTransparency = 1
    button.AutoButtonColor = false
    button.Text = ""
    button.ZIndex = 44
    button.Parent = tabList
    homeCorner(button, 12)
    local activeFade = Instance.new("UIGradient")
    activeFade.Transparency = NumberSequence.new(0, 0.85)
    activeFade.Parent = button
    Theme.hook(function(natal)
        activeFade.Transparency = NumberSequence.new(Theme.mono and 0 or (natal and 0.45 or 0.85))
    end)

    local indicator = Instance.new("Frame")
    indicator.Size = UDim2.fromOffset(3, 18)
    indicator.Position = UDim2.new(0, 0, 0.5, 0)
    indicator.AnchorPoint = Vector2.new(0, 0.5)
    indicator.BackgroundColor3 = Color3.fromRGB(255, 217, 138)
    indicator.BorderSizePixel = 0
    indicator.Visible = false
    indicator.ZIndex = 46
    indicator.Parent = button
    homeCorner(indicator, 2)

    local selected = Instance.new("ImageLabel")
    selected.Name = "Selected"
    selected.Size = UDim2.new(1, 0, 1, 6) -- 6px a mais: a neve
    selected.Position = UDim2.fromOffset(0, -6)
    selected.BackgroundTransparency = 1
    selected.ScaleType = Enum.ScaleType.Stretch
    selected.Visible = false
    selected.ZIndex = 44
    selected.Parent = button
    applyIcon(selected, HOME_ASSETS.Tab)

    local icon = Instance.new("ImageLabel")
    icon.Size = UDim2.fromOffset(20, 20)
    icon.Position = UDim2.new(0, 12, 0.5, 0)
    icon.AnchorPoint = Vector2.new(0, 0.5)
    icon.BackgroundTransparency = 1
    icon.ScaleType = Enum.ScaleType.Fit
    icon.ImageColor3 = HOME_MUTED
    icon.ZIndex = 45
    icon.Parent = button
    applyIcon(icon, def.icon)

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, -48, 1, 0)
    label.Position = UDim2.fromOffset(44, 0)
    label.BackgroundTransparency = 1
    label.FontFace = VXFont.SemiBold
    label.Text = def.name
    label.TextColor3 = HOME_MUTED
    label.TextSize = 13
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.ZIndex = 45
    label.Parent = button

    tabButtons[def.name] = { button = button, indicator = indicator, selected = selected, icon = icon, label = label }
    button.MouseButton1Click:Connect(function()
        setActiveTab(def.name)
    end)
end

setActiveTab("Home")
Theme.hook(function() setActiveTab(Theme.tab or "Home") end)
end

--========================================================
-- ALÇAS INFERIORES: ARRASTAR E REDIMENSIONAR
-- A barra reta move a janela; a alça do canto altera largura e altura.
--========================================================

-- A janela precisa permitir que as alças apareçam alguns pixels para fora.
homeWindow.ClipsDescendants = false

local moveHandle = Instance.new("TextButton")
moveHandle.Name = "MoveHandle"
moveHandle.Size = UDim2.fromOffset(112, 18)
moveHandle.AnchorPoint = Vector2.new(0.5, 0)
moveHandle.Position = UDim2.new(0.5, 0, 1, 8)
moveHandle.BackgroundTransparency = 1
moveHandle.Text = ""
moveHandle.AutoButtonColor = false
moveHandle.Active = true
moveHandle.ZIndex = 60
moveHandle.Parent = homeWindow

local moveLine = Instance.new("Frame")
moveLine.Name = "MoveLine"
moveLine.Size = UDim2.fromOffset(94, 4)
moveLine.AnchorPoint = Vector2.new(0.5, 0.5)
moveLine.Position = UDim2.fromScale(0.5, 0.5)
moveLine.BackgroundColor3 = Color3.fromRGB(164, 91, 215)
moveLine.BorderSizePixel = 0
moveLine.ZIndex = 61
moveLine.Parent = moveHandle
homeCorner(moveLine, 4)

local resizeHandle = Instance.new("TextButton")
resizeHandle.Name = "ResizeHandle"
resizeHandle.Size = UDim2.fromOffset(34, 34)
resizeHandle.AnchorPoint = Vector2.new(0, 0)
resizeHandle.Position = UDim2.new(1, -22, 1, -22) -- em cima do canto arredondado (raio 22)
resizeHandle.BackgroundTransparency = 1
resizeHandle.Text = ""
resizeHandle.AutoButtonColor = false
resizeHandle.Active = true
resizeHandle.ZIndex = 60
resizeHandle.Parent = homeWindow

-- Imagem da única linha curva no canto inferior direito.
-- O botão transparente continua recebendo o toque/arraste para redimensionar.
local resizeCurve = Instance.new("ImageLabel")
resizeCurve.Name = "ResizeCurve"
resizeCurve.Size = UDim2.fromOffset(42, 42)
resizeCurve.AnchorPoint = Vector2.new(0, 0)
resizeCurve.Position = UDim2.fromOffset(-7, -7)
resizeCurve.BackgroundTransparency = 1
resizeCurve.BorderSizePixel = 0
resizeCurve.ScaleType = Enum.ScaleType.Fit
resizeCurve.ImageColor3 = Color3.new(1, 1, 1) -- a imagem ja vem colorida
resizeCurve.ZIndex = 61
resizeCurve.Parent = resizeHandle

-- curva de redimensionar por tema
Theme.hook(function(natal)
    resizeCurve.Image = "rbxthumb://type=Asset&id=" .. (natal and "82051702511272" or "133654688245544") .. "&w=420&h=420"
    resizeCurve.ImageTransparency = Theme.mono and 1 or 0
    local grip = resizeCurve:FindFirstChild("MonoGrip")
    if not grip then
        grip = Instance.new("TextLabel")
        grip.Name = "MonoGrip"
        grip.Size = UDim2.fromScale(1, 1)
        grip.BackgroundTransparency = 1
        grip.Text = "◢"
        grip.TextSize = 14
        grip.TextColor3 = Color3.fromRGB(150, 150, 150)
        grip.ZIndex = resizeCurve.ZIndex + 1
        grip.Parent = resizeCurve
    end
    grip.Visible = Theme.mono
end)

local homeMenuOpen = false
local homeAnimating = false
local homeWasMoved = false
local homeWasResized = false

local activeHandleInput = nil
local activeHandleMode = nil
local handleStartInput = nil
local handleStartPosition = nil
local handleStartSize = nil

local MIN_HOME_W, MIN_HOME_H = 600, 380

local function getViewportSize()
    local camera = workspace.CurrentCamera
    return camera and camera.ViewportSize or Vector2.new(1280, 720)
end

-- Posicao do menu: AnchorPoint (0.5, 0.5) em coordenadas da tela.
-- O tamanho visual = Size * UIScale (o Position NAO e afetado pela escala).
local function visualHalfSize()
    local scale = homeScale.Scale
    return homeWindow.Size.X.Offset * scale / 2, homeWindow.Size.Y.Offset * scale / 2
end

-- Mantem o menu dentro da tela. Se nao couber, centraliza so aquele eixo.
local function clampHomeAxis(value, halfSize, viewportSize)
    local margin = 4
    local minValue = halfSize + margin
    local maxValue = viewportSize - halfSize - margin

    if maxValue < minValue then
        return viewportSize / 2
    end

    return math.clamp(value, minValue, maxValue)
end

local function clampHomePosition()
    local viewport = getViewportSize()
    local halfW, halfH = visualHalfSize()
    local x = clampHomeAxis(homeWindow.Position.X.Offset, halfW, viewport.X)
    local y = clampHomeAxis(homeWindow.Position.Y.Offset, halfH, viewport.Y)
    homeWindow.Position = UDim2.fromOffset(x, y)
end

local handleDragging = false
local DRAG_START_DISTANCE = 4 -- toque simples nao move o menu

local function beginHandleDrag(input, mode)
    if input.UserInputType ~= Enum.UserInputType.MouseButton1
        and input.UserInputType ~= Enum.UserInputType.Touch then
        return
    end

    activeHandleInput = input
    activeHandleMode = mode
    handleStartInput = input.Position
    handleStartPosition = homeWindow.Position
    handleStartSize = homeWindow.Size
    handleDragging = false
end

moveHandle.InputBegan:Connect(function(input)
    beginHandleDrag(input, "move")
end)

-- Cantos invisiveis (superior esquerdo/direito e inferior esquerdo) tambem arrastam o menu.
for _, c in ipairs({ { 0, 0 }, { 1, 0 }, { 0, 1 } }) do
    local h = Instance.new("TextButton")
    h.Name = "CornerMove"
    h.Size = UDim2.fromOffset(30, 30)
    h.AnchorPoint = Vector2.new(0.5, 0.5)
    h.Position = UDim2.new(c[1], c[1] == 0 and 4 or -4, c[2], c[2] == 0 and 4 or -4)
    if c[1] == 1 and c[2] == 0 then h.Position = UDim2.new(1, 8, 0, -8) end -- nao cobrir o X
    h.BackgroundTransparency = 1
    h.Text = ""
    h.AutoButtonColor = false
    h.Active = true
    h.ZIndex = 60
    h.Parent = homeWindow
    h.InputBegan:Connect(function(input)
        beginHandleDrag(input, "move")
    end)
end

-- Borda inteira: faixas invisiveis que ficam quase todas para fora do menu
-- (so 6px para dentro, para nao cobrir botoes). O canto do redimensionar fica livre.
for _, e in ipairs({
    { "Top",    UDim2.fromOffset(-16, -16),       UDim2.new(1, 32, 0, 22) },
    { "Bottom", UDim2.new(0, -16, 1, -6),         UDim2.new(1, -8, 0, 22) },
    { "Left",   UDim2.fromOffset(-16, 6),         UDim2.new(0, 22, 1, -12) },
    { "Right",  UDim2.new(1, -6, 0, 6),           UDim2.new(0, 22, 1, -6) },
}) do
    local h = Instance.new("TextButton")
    h.Name = "EdgeMove" .. e[1]
    h.Position = e[2]
    h.Size = e[3]
    h.BackgroundTransparency = 1
    h.Text = ""
    h.AutoButtonColor = false
    h.Active = true
    h.ZIndex = 59
    h.Parent = homeWindow
    h.InputBegan:Connect(function(input)
        beginHandleDrag(input, "move")
    end)
end

resizeHandle.InputBegan:Connect(function(input)
    beginHandleDrag(input, "resize")
end)

VXC(UserInputService.InputChanged, function(input)
    if not activeHandleInput or not activeHandleMode then return end

    local isMouseMove = activeHandleInput.UserInputType == Enum.UserInputType.MouseButton1
        and input.UserInputType == Enum.UserInputType.MouseMovement
    local isTouchMove = activeHandleInput.UserInputType == Enum.UserInputType.Touch
        and input == activeHandleInput

    if not isMouseMove and not isTouchMove then return end

    local delta = input.Position - handleStartInput

    if not handleDragging then
        if delta.Magnitude < DRAG_START_DISTANCE then return end
        handleDragging = true
    end

    local viewport = getViewportSize()
    local scale = math.max(homeScale.Scale, 0.01)

    if activeHandleMode == "move" then
        local halfW, halfH = visualHalfSize()
        local newX = clampHomeAxis(handleStartPosition.X.Offset + delta.X, halfW, viewport.X)
        local newY = clampHomeAxis(handleStartPosition.Y.Offset + delta.Y, halfH, viewport.Y)

        homeWindow.Position = UDim2.fromOffset(newX, newY)
        homeWasMoved = true
    elseif activeHandleMode == "resize" then
        local maxW = math.max(MIN_HOME_W, (viewport.X - 32) / scale)
        local maxH = math.max(MIN_HOME_H, (viewport.Y - 32) / scale)
        local newW = math.clamp(handleStartSize.X.Offset + delta.X / scale, MIN_HOME_W, maxW)
        local newH = math.clamp(handleStartSize.Y.Offset + delta.Y / scale, MIN_HOME_H, maxH)

        homeWindow.Size = UDim2.fromOffset(newW, newH)

        -- Mantem o canto superior esquerdo parado (so o canto inferior direito se move).
        local shiftX = (newW - handleStartSize.X.Offset) * scale / 2
        local shiftY = (newH - handleStartSize.Y.Offset) * scale / 2
        homeWindow.Position = UDim2.fromOffset(
            handleStartPosition.X.Offset + shiftX,
            handleStartPosition.Y.Offset + shiftY
        )
        homeWasMoved = true
        homeWasResized = true
        clampHomePosition()
    end
end)

VXC(UserInputService.InputEnded, function(input)
    if not activeHandleInput then return end
    local endedMouse = activeHandleInput.UserInputType == Enum.UserInputType.MouseButton1
        and input.UserInputType == Enum.UserInputType.MouseButton1
    local endedTouch = activeHandleInput.UserInputType == Enum.UserInputType.Touch
        and input == activeHandleInput

    if endedMouse or endedTouch then
        activeHandleInput = nil
        activeHandleMode = nil
        handleStartInput = nil
        handleStartPosition = nil
        handleStartSize = nil
        handleDragging = false
    end
end)

-- Calcula posição e escala antes de abrir.
-- Esta função estava ausente na versão anterior, causando:
-- "attempt to call a nil value" ao clicar na coroa.
local HOME_DEFAULT_SCALE = 0.8 -- tamanho visual do menu (1 = tamanho cheio)

local function updateHomeLayout()
    local viewport = getViewportSize()
    local margin = 16
    local currentW = homeWindow.Size.X.Offset
    local currentH = homeWindow.Size.Y.Offset

    local availableWidth = math.max(180, viewport.X - margin * 2)
    local availableHeight = math.max(150, viewport.Y - margin * 2)
    local scaleX = availableWidth / math.max(currentW, 1)
    local scaleY = availableHeight / math.max(currentH, 1)
    homeScale.Scale = math.min(HOME_DEFAULT_SCALE, scaleX, scaleY)

    homeWindow.AnchorPoint = Vector2.new(0.5, 0.5)
    if not homeWasMoved then
        homeWindow.Position = UDim2.fromOffset(viewport.X / 2, viewport.Y / 2)
    else
        clampHomePosition()
    end
end

-- usados pela aba Settings dos modulos
do
    local api = ((getgenv and getgenv()) or _G).VisionXMenu
    api.setScale = function(value)
        HOME_DEFAULT_SCALE = math.clamp(tonumber(value) or 0.8, 0.5, 1)
        updateHomeLayout()
    end
    api.centerMenu = function()
        homeWasMoved = false
        updateHomeLayout()
    end
end

local function openVisionXHome()
    if homeMenuOpen or homeAnimating then return end
    homeMenuOpen = true
    homeAnimating = true
    updateHomeLayout()
    local finalPosition = homeWindow.Position
    homeWindow.Position = finalPosition + UDim2.fromOffset(0, 8)
    homeWindow.GroupTransparency = 1
    homeWindow.Visible = true
    local opening = homeTween(homeWindow, 0.18, { Position = finalPosition, GroupTransparency = 0 },
        Enum.EasingStyle.Sine)
    opening.Completed:Connect(function()
        homeAnimating = false
    end)
    homeTween(crownStroke, 0.18, {Thickness = 2.8})
end

local function closeVisionXHome()
    if not homeMenuOpen or homeAnimating then return end
    homeMenuOpen = false
    homeAnimating = true
    local basePosition = homeWindow.Position
    local closing = homeTween(homeWindow, 0.14, {
        Position = basePosition + UDim2.fromOffset(0, 8),
        GroupTransparency = 1,
    }, Enum.EasingStyle.Sine)
    closing.Completed:Connect(function()
        if not homeMenuOpen then
            homeWindow.Visible = false
            homeWindow.Position = basePosition
            homeWindow.GroupTransparency = 0
        end
        homeAnimating = false
    end)
    homeTween(crownStroke, 0.18, {Thickness = 1.5})
end

local function toggleHomeMenu(onlyOpen)
    if homeMenuOpen then
        if not onlyOpen then closeVisionXHome() end
    else
        openVisionXHome()
    end
end

toggleVisionXHome = toggleHomeMenu

-- Mantém o menu ajustado se o jogador girar o celular ou redimensionar a janela.
local viewportConnection
local function bindViewportResize()
    if viewportConnection then
        viewportConnection:Disconnect()
        viewportConnection = nil
    end

    local camera = workspace.CurrentCamera
    if camera then
        viewportConnection = VXC(camera:GetPropertyChangedSignal("ViewportSize"), function()
            if homeWindow.Visible then
                updateHomeLayout()
            end
        end)
    end
end

bindViewportResize()
Theme.start(screenGui)
VXC(workspace:GetPropertyChangedSignal("CurrentCamera"), bindViewportResize)

-- Botoes da barra: minimizar, expandir/restaurar e fechar tudo
do
    local ICON = {
        min = "107436786051759", max = "125656917782892",
        restore = "92686196511560", close = "77554038602734",
    }
    local function thumb(id) return "rbxthumb://type=Asset&id=" .. id .. "&w=150&h=150" end
    local function addIcon(button, id)
        local image = Instance.new("ImageLabel")
        image.Name = "Icon"
        image.AnchorPoint = Vector2.new(0.5, 0.5)
        image.Position = UDim2.fromScale(0.5, 0.5)
        image.Size = UDim2.fromOffset(22, 22)
        image.BackgroundTransparency = 1
        image.Image = thumb(id)
        image.ZIndex = 45
        image.Parent = button
        return image
    end
    local function addButton(name, order, id)
        local b = Instance.new("TextButton")
        b.Name = name
        b.LayoutOrder = order
        b.Size = UDim2.fromOffset(34, 40)
        b.BackgroundTransparency = 1
        b.BorderSizePixel = 0
        b.AutoButtonColor = false
        b.Text = ""
        b.ZIndex = 44
        b.Parent = homeClose.Parent
        return b, addIcon(b, id)
    end

    local minimize = addButton("MinimizeButton", 3, ICON.min)
    local expand, expandIcon = addButton("ExpandButton", 4, ICON.max)
    addIcon(homeClose, ICON.close)

    minimize.MouseButton1Click:Connect(closeVisionXHome)

    local saved
    local resizing = false
    expand.MouseButton1Click:Connect(function()
        if resizing or homeAnimating then return end
        resizing = true
        homeAnimating = true -- impede minimizar no meio da animacao
        local fromSize, fromPosition, fromScale = homeWindow.Size, homeWindow.Position, homeScale.Scale
        -- calcula o destino e volta ao ponto atual antes de animar
        if saved then
            homeWindow.Size = saved.size
            homeWindow.Position = saved.position
            homeWasMoved = saved.moved
            saved = nil
            expandIcon.Image = thumb(ICON.max)
            updateHomeLayout()
        else
            saved = { size = fromSize, position = fromPosition, moved = homeWasMoved }
            local viewport = getViewportSize()
            local scale = math.max(fromScale, 0.01)
            local w, h = fromSize.X.Offset, fromSize.Y.Offset
            homeWindow.Size = UDim2.fromOffset(
                math.max(w, math.min(w * 1.3, (viewport.X - 32) / scale)),
                math.max(h, math.min(h * 1.3, (viewport.Y - 32) / scale))
            )
            expandIcon.Image = thumb(ICON.restore)
            clampHomePosition()
        end
        local toSize, toPosition, toScale = homeWindow.Size, homeWindow.Position, homeScale.Scale
        homeWindow.Position = fromPosition
        homeScale.Scale = fromScale * fromSize.X.Offset / math.max(toSize.X.Offset, 1)
        homeTween(homeScale, 0.24, { Scale = toScale }, Enum.EasingStyle.Quart)
        local tween = homeTween(homeWindow, 0.24, { Position = toPosition }, Enum.EasingStyle.Quart)
        tween.Completed:Connect(function()
            resizing = false
            homeAnimating = false
        end)
    end)

    -- os icones encolhem um pouco ao tocar
    for _, button in ipairs({ minimize, expand, homeClose }) do
        local icon = button:FindFirstChild("Icon")
        button.MouseButton1Down:Connect(function()
            homeTween(icon, 0.08, { Size = UDim2.fromOffset(17, 17) })
        end)
        local function release()
            homeTween(icon, 0.22, { Size = UDim2.fromOffset(22, 22) }, Enum.EasingStyle.Back)
        end
        button.MouseButton1Up:Connect(release)
        button.MouseLeave:Connect(release)
    end

    local session = VXSession
    local function sweep()
        for _, c in ipairs(session.conns) do pcall(function() c:Disconnect() end) end
        for name, service in pairs(session.binds) do
            pcall(function() service:UnbindFromRenderStep(name) end)
        end
        for _, d in ipairs(session.drawings) do pcall(function() d:Remove() end) end
        for _, o in ipairs(session.objs) do pcall(function() o:Destroy() end) end
        session.conns, session.drawings, session.objs, session.binds = {}, {}, {}, {}
        pcall(function() screenGui:Destroy() end)
    end

    local function closeAll()
        if session.dead then return end
        session.dead = true
        pcall(function() screenGui.Enabled = false end) -- some da tela na hora
        -- desliga as funcoes, para o jogo voltar ao original (cada uma separada: uma nao trava a outra)
        for _, clean in ipairs(session.cleaners) do
            task.spawn(function() pcall(clean) end)
        end
        for _, api in pairs(session.toggleApi or {}) do
            task.spawn(function()
                if api.get() then pcall(api.set, false) end
            end)
        end
        sweep()
        task.delay(1, sweep)
        -- varredura final: espera as tarefas atrasadas e apaga as globais
        task.delay(5, function()
            sweep()
            if VXSession ~= session then return end -- o script foi carregado de novo
            local G = (getgenv and getgenv()) or _G
            G.VisionXMenu, G.__vxOrganize = nil, nil
            VXFont, VXRefresh, VXCardSub, VXNewCard, VXRefreshCards = nil, nil, nil, nil, nil
            VXStripCount, VXStrip, VXTabSelect, VXMk, VXKit, VXTabBar = nil, nil, nil, nil, nil, nil
            Combat, Visuals, Survivor, Killer, Misc = nil, nil, nil, nil, nil
            toggleVisionXHome, renderPresets = nil, nil
            VXC, VXI, VXDraw, VXBind, VXSession = nil, nil, nil, nil, nil
        end)
    end

    -- aviso de confirmacao no meio do menu
    local prompt
    local function closePrompt()
        local old = prompt
        if not old then return end
        prompt = nil
        local box = old:FindFirstChild("Box")
        if box then
            homeTween(box:FindFirstChildOfClass("UIScale"), 0.14, { Scale = 0.9 }, Enum.EasingStyle.Quad)
        end
        homeTween(old, 0.16, { BackgroundTransparency = 1 })
        task.delay(0.15, function() old:Destroy() end)
    end

    local function make(class, props, parent)
        local o = Instance.new(class)
        for k, v in pairs(props) do o[k] = v end
        o.Parent = parent
        return o
    end

    local function round(o, r) make("UICorner", { CornerRadius = UDim.new(0, r) }, o) end

    local function askClose()
        if prompt or session.dead then return end
        -- fundo escurecido que bloqueia os toques no menu enquanto o aviso esta aberto
        prompt = make("TextButton", {
            Name = "ConfirmClose", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(0, 0, 0),
            BackgroundTransparency = 0.45, BorderSizePixel = 0, AutoButtonColor = false, Text = "",
            Active = true, ZIndex = 80,
        }, homeWindow)
        round(prompt, 18)
        local box = make("Frame", {
            Name = "Box", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(260, 118), BackgroundColor3 = Color3.fromRGB(24, 12, 44),
            BorderSizePixel = 0, Active = true, ZIndex = 81,
        }, prompt)
        round(box, 14)
        local boxScale = make("UIScale", { Scale = 0.9 }, box)
        prompt.BackgroundTransparency = 1
        homeTween(prompt, 0.2, { BackgroundTransparency = 0.45 })
        homeTween(boxScale, 0.2, { Scale = 1 }, Enum.EasingStyle.Quart)
        make("UIStroke", { Color = HOME_COLORS.Purple, Thickness = 1.2, Transparency = 0.3 }, box)
        make("TextLabel", {
            Position = UDim2.fromOffset(12, 14), Size = UDim2.new(1, -24, 0, 20), BackgroundTransparency = 1,
            FontFace = VXFont.Bold, Text = "Fechar o VisionX?", TextSize = 15,
            TextColor3 = HOME_COLORS.White, ZIndex = 82,
        }, box)
        make("TextLabel", {
            Position = UDim2.fromOffset(12, 36), Size = UDim2.new(1, -24, 0, 16), BackgroundTransparency = 1,
            FontFace = VXFont.Regular, Text = "Todas as funções serão desligadas.", TextSize = 11,
            TextColor3 = Color3.fromRGB(190, 170, 225), ZIndex = 82,
        }, box)
        local function option(text, x, color)
            local b = make("TextButton", {
                Position = UDim2.new(x, x == 0 and 12 or 4, 1, -46), Size = UDim2.new(0.5, -16, 0, 34),
                BackgroundColor3 = color, BorderSizePixel = 0, FontFace = VXFont.Bold, Text = text,
                TextSize = 13, TextColor3 = HOME_COLORS.White, ZIndex = 82,
            }, box)
            round(b, 9)
            return b
        end
        option("Cancelar", 0, Color3.fromRGB(60, 45, 90)).MouseButton1Click:Connect(closePrompt)
        option("Confirmar", 0.5, Color3.fromRGB(200, 45, 80)).MouseButton1Click:Connect(function()
            closePrompt()
            homeTween(homeWindow, 0.16, { GroupTransparency = 1 }, Enum.EasingStyle.Sine)
            task.delay(0.18, closeAll)
        end)
    end

    homeClose.MouseButton1Click:Connect(askClose)
    minimize.MouseButton1Click:Connect(closePrompt)
end

print("[VisionX] Barra Neon Stats integrada com a janela Home. Use a coroa da barra superior para abrir/fechar.")
