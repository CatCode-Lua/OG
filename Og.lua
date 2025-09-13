-- KetexHub final - LocalScript (StarterPlayerScripts)
-- Requisitos: pegar como LocalScript en StarterPlayerScripts

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local player = Players.LocalPlayer

-- ====== CONFIG ======
local ASCEND_HEIGHT = 50
local ASCEND_SPEED = 26 -- studs/s (usar para calcular tiempo del tween)
local PLATFORM_SIZE = Vector3.new(12,1,12)
local PLATFORM_APPEAR_OFFSET = 2 -- studs por encima para detener el ascenso y dejar caer
local MESSAGE_TIME = 2.5 -- segundos aviso
local DEFAULT_WALKSPEED = 16
local DEFAULT_JUMPPOWER = 50
-- ====================

-- Estado
local platform = nil
local platformOriginalPos = nil
local stealing = false          -- true mientras se hace Steal (ascenso)
local followingActive = true    -- la plataforma sigue en X cuando true
local moveToggle = false        -- toggle user (no necesario, usamos followingActive)
local onPlatform = false

-- referencias del personaje
local humanoid, hrp

-- Helpers
local function refreshCharacter()
    local char = player.Character or player.CharacterAdded:Wait()
    humanoid = char:WaitForChild("Humanoid")
    hrp = char:WaitForChild("HumanoidRootPart")
    return humanoid and hrp
end

refreshCharacter()
player.CharacterAdded:Connect(function()
    wait(0.3)
    refreshCharacter()
end)

local function freeze(state)
    if not humanoid then return end
    if state then
        humanoid.WalkSpeed = 0
        humanoid.JumpPower = 0
        humanoid.AutoRotate = false
    else
        humanoid.WalkSpeed = DEFAULT_WALKSPEED
        humanoid.JumpPower = DEFAULT_JUMPPOWER
        humanoid.AutoRotate = true
    end
end

-- Crear plataforma (si no existe). La guarda original.
local function createPlatform()
    if platform and platform.Parent then return platform end
    platform = Instance.new("Part")
    platform.Name = "KetexHubPlatform"
    platform.Size = PLATFORM_SIZE
    platform.Anchored = true
    platform.CanCollide = true
    platform.Color = Color3.fromRGB(220,40,40)
    -- posición inicial relativa al jugador
    platform.Position = hrp.Position + Vector3.new(0, ASCEND_HEIGHT, 0)
    platform.Parent = workspace
    platformOriginalPos = platform.Position
    return platform
end

-- UI
local gui = Instance.new("ScreenGui", player:WaitForChild("PlayerGui"))
gui.Name = "KetexHubUI"

local frame = Instance.new("Frame", gui)
frame.Size = UDim2.new(0, 280, 0, 300)
frame.Position = UDim2.new(0.5, -140, 0.5, -150)
frame.AnchorPoint = Vector2.new(0.5, 0.5)
frame.BackgroundColor3 = Color3.fromRGB(30,30,30)
frame.Active = true
frame.Draggable = true

local title = Instance.new("TextLabel", frame)
title.Size = UDim2.new(1,0,0,40)
title.Position = UDim2.new(0,0,0,0)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 26
title.TextColor3 = Color3.new(1,1,1)
title.Text = "KetexHub"

local byLabel = Instance.new("TextLabel", frame)
byLabel.Size = UDim2.new(1,0,0,24)
byLabel.Position = UDim2.new(0,0,0,40)
byLabel.BackgroundTransparency = 1
byLabel.Font = Enum.Font.Gotham
byLabel.TextSize = 14
byLabel.TextColor3 = Color3.fromRGB(180,180,180)
byLabel.Text = "By NexStudio"

local function createButtonWithStatus(parent, text, posY, color)
    local holder = Instance.new("Frame", parent)
    holder.Size = UDim2.new(0.9,0,0,44)
    holder.Position = UDim2.new(0.05,0,0,posY)
    holder.BackgroundTransparency = 1

    local btn = Instance.new("TextButton", holder)
    btn.Size = UDim2.new(0.75,0,1,0)
    btn.Position = UDim2.new(0,0,0,0)
    btn.BackgroundColor3 = color
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 18
    btn.TextColor3 = Color3.new(1,1,1)
    btn.Text = text

    local status = Instance.new("TextLabel", holder)
    status.Size = UDim2.new(0.22,0,1,0)
    status.Position = UDim2.new(0.78,0,0,0)
    status.BackgroundTransparency = 1
    status.Font = Enum.Font.GothamBold
    status.TextSize = 16
    status.Text = "OFF"
    status.TextColor3 = Color3.fromRGB(255,80,80)

    return btn, status
end

local stealBtn, stealStatus = createButtonWithStatus(frame, "Steal", 70, Color3.fromRGB(220,40,40))
local moveBtn, moveStatus   = createButtonWithStatus(frame, "Move", 130, Color3.fromRGB(40,100,220))
local fallBtn, fallStatus   = createButtonWithStatus(frame, "Fall", 190, Color3.fromRGB(90,90,90))

-- Warning (debajo de la UI) - semi transparente rojo
local function showWarning()
    -- si ya existe, reinicia destrucción
    for _,v in ipairs(frame:GetChildren()) do
        if v.Name == "KetexWarn" then v:Destroy() end
    end

    local warn = Instance.new("Frame", frame)
    warn.Name = "KetexWarn"
    warn.Size = UDim2.new(1,0,0,54)
    warn.Position = UDim2.new(0,0,1,6)
    warn.BackgroundColor3 = Color3.fromRGB(200,30,30)
    warn.BackgroundTransparency = 0.25
    warn.BorderSizePixel = 0

    local t1 = Instance.new("TextLabel", warn)
    t1.Size = UDim2.new(1,0,0,26)
    t1.Position = UDim2.new(0,0,0,0)
    t1.BackgroundTransparency = 1
    t1.Font = Enum.Font.GothamBold
    t1.TextSize = 18
    t1.Text = "Steal Active"
    t1.TextColor3 = Color3.fromRGB(0,0,0)
    t1.TextStrokeTransparency = 0.6

    local t2 = Instance.new("TextLabel", warn)
    t2.Size = UDim2.new(1,0,0,26)
    t2.Position = UDim2.new(0,0,0,26)
    t2.BackgroundTransparency = 1
    t2.Font = Enum.Font.GothamBold
    t2.TextSize = 16
    t2.Text = "Active Steal"
    t2.TextColor3 = Color3.new(1,1,1)

    delay(MESSAGE_TIME, function()
        if warn and warn.Parent then pcall(function() warn:Destroy() end) end
    end)
end

-- Actualiza indicadores UI
local function updateIndicators()
    -- move
    if followingActive then
        moveStatus.Text = "ON"
        moveStatus.TextColor3 = Color3.fromRGB(100,255,120)
    else
        moveStatus.Text = "OFF"
        moveStatus.TextColor3 = Color3.fromRGB(255,80,80)
    end
    -- steal -> ON cuando estás sobre la plataforma
    if onPlatform then
        stealStatus.Text = "ON"
        stealStatus.TextColor3 = Color3.fromRGB(100,255,120)
    else
        stealStatus.Text = "OFF"
        stealStatus.TextColor3 = Color3.fromRGB(255,80,80)
    end
end

-- STEAL: sube, plataforma se oculta temporalmente, reaparece y dejas caer
local function startSteal()
    if stealing or not refreshCharacter() then return end
    stealing = true
    -- Steal fuerza que la plataforma deje de seguir
    followingActive = false
    updateIndicators()

    freeze(true)
    createPlatform()

    -- oculta temporal
    platform.Transparency = 1
    platform.CanCollide = false

    -- calcular target (2 studs por encima de la plataforma)
    local targetPos = Vector3.new(platform.Position.X, platform.Position.Y + PLATFORM_APPEAR_OFFSET, platform.Position.Z)
    local distance = (hrp.Position - targetPos).Magnitude
    local tweenTime = math.max(0.05, distance / ASCEND_SPEED)
    local tween = TweenService:Create(hrp, TweenInfo.new(tweenTime, Enum.EasingStyle.Linear), {CFrame = CFrame.new(targetPos)})
    tween:Play()
    tween.Completed:Wait()

    -- reaparece plataforma y permitir caer
    platform.Transparency = 0
    platform.CanCollide = true

    -- esperar a que el jugador caiga y pise la plataforma (o hasta timeout)
    local timeout = 5
    local elapsed = 0
    while elapsed < timeout do
        RunService.RenderStepped:Wait()
        elapsed = elapsed + RunService.RenderStepped:Wait()
        -- si estamos sobre algo y ese objeto es la plataforma -> listo
        if humanoid and hrp and platform then
            local rayParams = RaycastParams.new()
            rayParams.FilterDescendantsInstances = {player.Character}
            rayParams.FilterType = Enum.RaycastFilterType.Blacklist
            local ray = workspace:Raycast(hrp.Position, Vector3.new(0,-4,0), rayParams)
            if ray and ray.Instance == platform then
                break
            end
        end
        -- nota: si cae a otra parte, igualmente seguirá
    end

    stealing = false
    onPlatform = true
    freeze(false)
    updateIndicators()
end

-- FALL: hacer que el jugador caiga y plataforma vuelva a su posición original y empiece a seguir
local function fall()
    if not platform then return end
    if not onPlatform then
        -- si no estás en la plataforma, mostrar aviso
        showWarning()
        return
    end

    -- dejar que caiga: quitar colisión temporalmente para que se separe
    platform.CanCollide = false
    onPlatform = false
    updateIndicators()

    -- activar seguimiento otra vez
    followingActive = true
    updateIndicators()

    -- esperar hasta que toque suelo (o timeout)
    local tmax = 5
    local t = 0
    while t < tmax do
        RunService.RenderStepped:Wait()
        t = t + RunService.RenderStepped:Wait()
        if humanoid and humanoid.FloorMaterial ~= Enum.Material.Air then
            break
        end
    end

    -- restaurar plataforma a posición original y reactivar colisión
    if platformOriginalPos then
        platform.CFrame = CFrame.new(platformOriginalPos)
    end
    platform.CanCollide = true

    -- actualizar estados
    onPlatform = false
    freeze(false)
    updateIndicators()
end

-- Move toggle: si pulsas desactiva/activa seguimiento
local function toggleMove()
    -- si pulsas antes de haber creado platform -> warning (no debería pasar porque creamos platform en init)
    if not platform then
        showWarning()
        return
    end

    -- Si estás en mitad de Steal no permitir toggle
    if stealing then
        showWarning()
        return
    end

    followingActive = not followingActive
    updateIndicators()
end

-- Conexiones UI
stealBtn.MouseButton1Click:Connect(function()
    -- Si ya tienes la plataforma encima no permitimos re-activar Steal (evita glitches)
    if onPlatform then
        showWarning()
        return
    end
    startSteal()
end)

moveBtn.MouseButton1Click:Connect(function()
    -- Si no has hecho Steal y quieres forzar usar Move antes -> permitir, pero nuestro diseño inicial permite Move siempre
    -- Mostrar advertencia si quieres que no se use antes de Steal (opcional). Aquí lo permitimos.
    toggleMove()
end)

fallBtn.MouseButton1Click:Connect(function()
    fall()
    -- mostrar breve ON/OFF visual en el botón
    fallStatus.Text = "ON"
    fallStatus.TextColor3 = Color3.fromRGB(100,255,120)
    delay(0.8, function()
        if fallStatus then
            fallStatus.Text = "OFF"
            fallStatus.TextColor3 = Color3.fromRGB(255,80,80)
        end
    end)
end)

-- Inicial: crear plataforma y estados
createPlatform()
platformOriginalPos = platform and platform.Position or nil
followingActive = true
updateIndicators()

-- LOOP PRINCIPAL: seguir en X (si allowed) y detectar si estás sobre la plataforma
RunService.RenderStepped:Connect(function(dt)
    if not hrp or not humanoid then
        refreshCharacter()
        return
    end

    -- Si la plataforma existe y está permitida, seguir solamente en X
    if platform and followingActive and not stealing then
        local ppos = platform.Position
        platform.Position = Vector3.new(hrp.Position.X, ppos.Y, ppos.Z)
    end

    -- Detectar si el jugador está sobre la plataforma: raycast corto hacia abajo y comparar instancia
    local isNowOnPlatform = false
    if platform and hrp and humanoid then
        local rayParams = RaycastParams.new()
        rayParams.FilterDescendantsInstances = {player.Character}
        rayParams.FilterType = Enum.RaycastFilterType.Blacklist
        local ray = workspace:Raycast(hrp.Position, Vector3.new(0, -4.5, 0), rayParams)
        if ray and ray.Instance == platform then
            isNowOnPlatform = true
        end
    end

    if isNowOnPlatform ~= onPlatform then
        onPlatform = isNowOnPlatform
        updateIndicators()
    end
end)