--// SYMBIOTE / VENOM ULTIMATE V2 (DOC OCK TENTACLE WALK + BUILDING FROG SWING + HULK TREMOR + MOBILE/PC)
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer
local Camera = Workspace.CurrentCamera

--// STATE VARIABLES
local Character, Humanoid, HRP, UpperTorso, RigType
local Motors = {}
local DefaultC0 = {}
local DefaultHipHeight = 2

-- Wall Walk & Upside-Down Hang
local AutoWallWalk = true
local AutoWallCooldown = 0
local WallMode = "None" -- "None", "Crawl", "Hang"
local WallNormal = Vector3.new(0, 1, 0)
local HangAnchorPart, HangBeam, HangBeamCore, HangAttach0, HangAttach1

-- Swinging & Building Frog Perch
local IsSwinging = false
local SwingHandRight = true
local SwingAnchorPos = nil
local SwingAnchor, SwingRope, SwingBeam, SwingBeamCore, SwingAttach0, SwingAttach1
local SwingRecentTimer = 0
local KeepCrouchDuringSwing = false

local IsWallPerched = false -- Pose jongkok mirip kodok & miring saat kena bangunan
local PerchNormal = Vector3.new(0, 0, 1)
local PerchCooldown = 0

-- Web Zip
local IsAimingZip = false
local IsZipping = false
local ZipTargetPos = nil
local ZipAnchor, ZipBeam, ZipBeamCore, ZipAttach0, ZipAttach1
local ZipTimer = 0

-- Charged Jump & Hulk Tremor Landing
local IsChargingJump = false
local JumpCharge = 0
local MaxJumpCharge = 1.4
local PendingHulkLanding = false
local HulkImpactScale = 0
local JumpAirborneTimer = 0
local HulkLandPoseTimer = 0
local ScreenShakeTime = 0
local ScreenShakeIntensity = 0

-- Rapid & Slow Web Shooting
local IsRapidFiring = false
local RapidCooldown = 0
local RapidHandToggle = false
local ShootAnimTimer = 0

-- Back Symbiote Grab
local BackGrabTarget = nil
local BackTendrils = {}
local BackGrabMover = nil

-- Doc Ock 4 Symbiote Tentacle Legs
local DocOckFolder = nil
local Tentacles = {}
local TentacleStepCycle = 0

local AnimTime = 0

--// TEMA WARNA
local SYMBIOTE_BLACK = Color3.fromRGB(10, 10, 14)
local SYMBIOTE_DARK_METAL = Color3.fromRGB(22, 22, 30)
local SYMBIOTE_HIGHLIGHT = Color3.fromRGB(58, 62, 78)
local BTN_BG = Color3.fromRGB(16, 16, 22)
local BTN_ACTIVE = Color3.fromRGB(58, 62, 84)
local STROKE_IDLE = Color3.fromRGB(90, 95, 120)
local STROKE_ACTIVE = Color3.fromRGB(230, 235, 255)

--// EFEK SUARA SPIDER-MAN TOBEY MAGUIRE & HULK SLAM
local SOUND_IDS = {
    Thwip1 = "rbxassetid://9114224731",
    Thwip2 = "rbxassetid://4612375233",
    WebHit = "rbxassetid://169380525",
    Symbiote = "rbxassetid://5852470908",
    HulkSlam = "rbxassetid://138186576"
}

local function PlayWebSound(soundType, pitchBase, volOverride)
    if not HRP then return end
    local sound = Instance.new("Sound")
    sound.SoundId = SOUND_IDS[soundType] or SOUND_IDS.Thwip1
    sound.Volume = volOverride or ((soundType == "Symbiote" or soundType == "HulkSlam") and 0.9 or 0.78)
    sound.PlaybackSpeed = (pitchBase or 1.05) + (math.random(-5, 5) / 100)
    sound.Parent = HRP
    sound:Play()
    Debris:AddItem(sound, 3)

    if soundType == "Thwip1" or soundType == "Thwip2" then
        local layer = Instance.new("Sound")
        layer.SoundId = SOUND_IDS.Thwip2
        layer.Volume = 0.48
        layer.PlaybackSpeed = 1.35 + (math.random(-5, 5) / 100)
        layer.Parent = HRP
        layer:Play()
        Debris:AddItem(layer, 2)
    end
end

--// RAYCAST FILTER HELPER (MENGABAIKAN KARAKTER & TENTAKEL DOC OCK)
local function GetCharacterFilter()
    local list = {}
    if Character then table.insert(list, Character) end
    if DocOckFolder then table.insert(list, DocOckFolder) end
    local params = RaycastParams.new()
    params.FilterDescendantsInstances = list
    params.FilterType = Enum.RaycastFilterType.Exclude
    return params
end

--// FUNGSI BIDIK TENGAH LAYAR (SPHERECAST + RAYCAST)
local function GetAimTarget(maxDistance, radius)
    local viewport = Camera.ViewportSize
    local ray = Camera:ViewportPointToRay(viewport.X / 2, viewport.Y / 2)
    local origin = ray.Origin
    local direction = ray.Direction * (maxDistance or 300)
    local params = GetCharacterFilter()

    if radius and radius > 0 then
        local sphereHit = Workspace:Spherecast(origin, radius, direction, params)
        if sphereHit then
            return sphereHit.Position, sphereHit
        end
    end

    local rayHit = Workspace:Raycast(origin, direction, params)
    if rayHit then
        return rayHit.Position, rayHit
    end

    return origin + direction, nil
end

--// PENCARI TITIK AYUNAN OTOMATIS KE BANGUNAN/DESA DI DEPAN (AGAR MENGAYUN 1-1 MULUS)
local function FindSwingAnchor()
    local params = GetCharacterFilter()

    -- 1. Cek bidikan crosshair terlebih dahulu
    local _, aimHit = GetAimTarget(310, 3.0)
    if aimHit and aimHit.Instance and aimHit.Instance.CanCollide then
        -- Pastikan titik jaring cukup tinggi atau berada di bangunan depan (bukan lantai tepat di bawah kaki)
        if aimHit.Position.Y > HRP.Position.Y - 4 then
            return aimHit.Position, aimHit.Instance
        end
    end

    -- 2. Jika crosshair mengarah ke langit kosong, cari bangunan/atap tinggi di arah depan kamera
    local camLook = Camera.CFrame.LookVector
    local flatLook = Vector3.new(camLook.X, 0, camLook.Z)
    if flatLook.Magnitude < 0.05 then
        flatLook = HRP.CFrame.LookVector
    else
        flatLook = flatLook.Unit
    end
    local rightVec = flatLook:Cross(Vector3.new(0, 1, 0)).Unit

    local candidateDirs = {
        (flatLook * 0.85 + Vector3.new(0, 0.55, 0)).Unit,
        (flatLook * 0.70 + Vector3.new(0, 0.72, 0)).Unit,
        (flatLook * 0.80 + rightVec * 0.35 + Vector3.new(0, 0.50, 0)).Unit,
        (flatLook * 0.80 - rightVec * 0.35 + Vector3.new(0, 0.50, 0)).Unit,
        (flatLook * 0.95 + Vector3.new(0, 0.25, 0)).Unit,
        (flatLook * 0.55 + rightVec * 0.55 + Vector3.new(0, 0.60, 0)).Unit,
        (flatLook * 0.55 - rightVec * 0.55 + Vector3.new(0, 0.60, 0)).Unit,
    }

    local bestPos = nil
    local bestInst = nil
    local bestScore = -math.huge

    for _, dir in ipairs(candidateDirs) do
        local hit = Workspace:Spherecast(HRP.Position + Vector3.new(0, 2, 0), 3.5, dir * 270, params)
        if hit and hit.Instance and hit.Instance.CanCollide then
            local dist = (hit.Position - HRP.Position).Magnitude
            local heightGain = hit.Position.Y - HRP.Position.Y
            if dist >= 16 and heightGain >= 2 then
                local score = heightGain * 2.2 - math.abs(dist - 95) * 0.35
                if score > bestScore then
                    bestScore = score
                    bestPos = hit.Position
                    bestInst = hit.Instance
                end
            end
        end
    end

    return bestPos, bestInst
end

--// FORWARD DECLARATIONS
local ToggleWallWalkButton, ToggleUpsideDownHang, StartZipAim, ReleaseZip
local StartSwing, StopSwing, FireSingleSlowWeb, HandleBackSymbioteGrab

--// PEMBUAT LOGO / IKON PROSEDURAL UNTUK TOMBOL
local function BuildButtonIcon(parent, iconType)
    local holder = Instance.new("Frame")
    holder.Name = "IconHolder"
    holder.Size = UDim2.new(0, 28, 0, 28)
    holder.Position = UDim2.new(0.5, -14, 0, 6)
    holder.BackgroundTransparency = 1
    holder.Parent = parent

    local function Line(w, h, x, y, rot, col)
        local f = Instance.new("Frame")
        f.Size = UDim2.new(0, w, 0, h)
        f.Position = UDim2.new(0.5, x - w/2, 0.5, y - h/2)
        f.Rotation = rot or 0
        f.BackgroundColor3 = col or Color3.fromRGB(240, 242, 255)
        f.BorderSizePixel = 0
        f.Parent = holder
        Instance.new("UICorner", f).CornerRadius = UDim.new(1, 0)
        return f
    end

    local function Circle(size, x, y, hollow)
        local f = Instance.new("Frame")
        f.Size = UDim2.new(0, size, 0, size)
        f.Position = UDim2.new(0.5, x - size/2, 0.5, y - size/2)
        f.BackgroundColor3 = Color3.fromRGB(240, 242, 255)
        f.BackgroundTransparency = hollow and 1 or 0
        f.BorderSizePixel = 0
        f.Parent = holder
        Instance.new("UICorner", f).CornerRadius = UDim.new(1, 0)
        if hollow then
            local s = Instance.new("UIStroke")
            s.Color = Color3.fromRGB(240, 242, 255)
            s.Thickness = 2
            s.Parent = f
        end
        return f
    end

    if iconType == "WALLWALK" then
        Line(3, 22, 7, 0, 0)
        Circle(8, -2, 0, false)
        Line(12, 2, -2, -4, 25)
        Line(12, 2, -2, -4, -25)
        Line(12, 2, -2, 4, -25)
        Line(12, 2, -2, 4, 25)
    elseif iconType == "HANG" then
        Line(20, 2.5, 0, -10, 0)
        Line(2, 14, 0, -2, 0)
        Circle(9, 0, 7, false)
    elseif iconType == "ZIP" then
        Circle(8, 7, -7, true)
        Line(16, 2.5, -1, 1, -45)
        Line(8, 2.5, 4, -7, 0)
        Line(2.5, 8, 7, -4, 0)
    elseif iconType == "SWING" then
        Circle(6, 7, -8, false)
        Line(18, 2.5, 1, -1, -55)
        Circle(10, -5, 6, true)
    elseif iconType == "RAPID" then
        Line(14, 2.5, 2, -6, -30)
        Line(16, 2.5, 0, 0, -30)
        Line(14, 2.5, -2, 6, -30)
    elseif iconType == "WEB" then
        Circle(18, 0, 0, true)
        Line(20, 2, 0, 0, 45)
        Line(20, 2, 0, 0, -45)
        Circle(6, 0, 0, false)
    elseif iconType == "VENOM" then
        Circle(7, 0, 6, false)
        Line(2.5, 14, -7, -2, -25)
        Line(2.5, 16, -2.5, -3, -8)
        Line(2.5, 16, 2.5, -3, 8)
        Line(2.5, 14, 7, -2, 25)
    elseif iconType == "JUMP" then
        Line(10, 2.5, -3, -3, -45)
        Line(10, 2.5, 3, -3, 45)
        Line(10, 2.5, -3, 4, -45)
        Line(10, 2.5, 3, 4, 45)
    end
end

--// SETUP UI MODERN (POSISI TOMBOL DEKAT TENGAH TAPI TIDAK TERLALU DEKAT)
local StatusLabel, ChargeBar
local Buttons = {}

local function SetButtonHighlight(id, active)
    local btn = Buttons[id]
    if not btn then return end
    btn.BackgroundColor3 = active and BTN_ACTIVE or BTN_BG
    local stroke = btn:FindFirstChild("BorderStroke")
    if stroke then
        stroke.Color = active and STROKE_ACTIVE or STROKE_IDLE
    end
end

local function CreateCustomUI()
    local playerGui = LocalPlayer:WaitForChild("PlayerGui")
    local existing = playerGui:FindFirstChild("SymbioteUltimateHUD")
    if existing then existing:Destroy() end

    local gui = Instance.new("ScreenGui")
    gui.Name = "SymbioteUltimateHUD"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.Parent = playerGui

    -- 1. Crosshair Dinamis di Tengah Layar
    local chOuter = Instance.new("Frame")
    chOuter.Name = "Crosshair"
    chOuter.Size = UDim2.new(0, 18, 0, 18)
    chOuter.Position = UDim2.new(0.5, -9, 0.5, -9)
    chOuter.BackgroundTransparency = 1
    chOuter.Parent = gui

    local chStroke = Instance.new("UIStroke")
    chStroke.Color = Color3.fromRGB(240, 245, 255)
    chStroke.Thickness = 1.5
    chStroke.Transparency = 0.25
    chStroke.Parent = chOuter
    Instance.new("UICorner", chOuter).CornerRadius = UDim.new(1, 0)

    local chDot = Instance.new("Frame")
    chDot.Size = UDim2.new(0, 4, 0, 4)
    chDot.Position = UDim2.new(0.5, -2, 0.5, -2)
    chDot.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    chDot.BorderSizePixel = 0
    chDot.Parent = chOuter
    Instance.new("UICorner", chDot).CornerRadius = UDim.new(1, 0)

    -- 2. Status Bar Ringkas di Atas Tengah
    local topBar = Instance.new("Frame")
    topBar.Size = UDim2.new(0, 210, 0, 34)
    topBar.Position = UDim2.new(0.5, -105, 0.05, 0)
    topBar.BackgroundColor3 = BTN_BG
    topBar.BackgroundTransparency = 0.22
    topBar.BorderSizePixel = 0
    topBar.Parent = gui
    Instance.new("UICorner", topBar).CornerRadius = UDim.new(0, 10)

    local topStroke = Instance.new("UIStroke")
    topStroke.Color = STROKE_IDLE
    topStroke.Thickness = 1
    topStroke.Parent = topBar

    local statusLbl = Instance.new("TextLabel")
    statusLbl.Size = UDim2.new(1, -12, 0, 18)
    statusLbl.Position = UDim2.new(0, 6, 0, 2)
    statusLbl.BackgroundTransparency = 1
    statusLbl.Text = "WALL WALK: AUTO"
    statusLbl.TextColor3 = Color3.fromRGB(235, 240, 255)
    statusLbl.Font = Enum.Font.GothamBold
    statusLbl.TextSize = 10
    statusLbl.Parent = topBar

    local barBg = Instance.new("Frame")
    barBg.Size = UDim2.new(1, -16, 0, 5)
    barBg.Position = UDim2.new(0, 8, 1, -9)
    barBg.BackgroundColor3 = Color3.fromRGB(35, 38, 50)
    barBg.BorderSizePixel = 0
    barBg.Parent = topBar
    Instance.new("UICorner", barBg).CornerRadius = UDim.new(1, 0)

    local barFill = Instance.new("Frame")
    barFill.Size = UDim2.new(0, 0, 1, 0)
    barFill.BackgroundColor3 = Color3.fromRGB(230, 235, 255)
    barFill.BorderSizePixel = 0
    barFill.Parent = barBg
    Instance.new("UICorner", barFill).CornerRadius = UDim.new(1, 0)

    -- 3. Fungsi Pembuat Tombol Premium (Logo di Atas + Nama Kecil di Bawah)
    local function CreatePremiumButton(id, labelText, posUDim2, isHold, onDown, onUp)
        local btn = Instance.new("TextButton")
        btn.Name = id
        btn.Size = UDim2.new(0, 54, 0, 54)
        btn.Position = posUDim2
        btn.BackgroundColor3 = BTN_BG
        btn.BackgroundTransparency = 0.16
        btn.Text = ""
        btn.AutoButtonColor = false
        btn.Parent = gui

        Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 14)

        local stroke = Instance.new("UIStroke")
        stroke.Name = "BorderStroke"
        stroke.Color = STROKE_IDLE
        stroke.Thickness = 1.4
        stroke.Parent = btn

        local grad = Instance.new("UIGradient")
        grad.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(38, 40, 54)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(12, 12, 18))
        })
        grad.Rotation = 45
        grad.Parent = btn

        BuildButtonIcon(btn, id)

        local nameLbl = Instance.new("TextLabel")
        nameLbl.Name = "SmallLabel"
        nameLbl.Size = UDim2.new(1, -4, 0, 14)
        nameLbl.Position = UDim2.new(0, 2, 1, -16)
        nameLbl.BackgroundTransparency = 1
        nameLbl.Text = labelText
        nameLbl.TextColor3 = Color3.fromRGB(205, 210, 230)
        nameLbl.Font = Enum.Font.GothamBold
        nameLbl.TextSize = 8
        nameLbl.Parent = btn

        local activeInput = nil

        btn.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
                activeInput = input
                TweenService:Create(btn, TweenInfo.new(0.1), {Size = UDim2.new(0, 50, 0, 50)}):Play()
                if isHold then
                    btn.BackgroundColor3 = BTN_ACTIVE
                    stroke.Color = STROKE_ACTIVE
                end
                if onDown then onDown() end
            end
        end)

        UserInputService.InputEnded:Connect(function(input)
            if activeInput and (input == activeInput or input.UserInputType == Enum.UserInputType.MouseButton1) then
                activeInput = nil
                TweenService:Create(btn, TweenInfo.new(0.12), {Size = UDim2.new(0, 54, 0, 54)}):Play()
                if isHold then
                    btn.BackgroundColor3 = BTN_BG
                    stroke.Color = STROKE_IDLE
                    if onUp then onUp() end
                end
            end
        end)

        Buttons[id] = btn
        return btn
    end

    --// PENEMPATAN TOMBOL: DIGESER MASUK DARI POJOK AGAR DEKAT TENGAH TAPI TIDAK TERLALU DEKAT
    -- A. Sisi Kiri-Tengah (WALL WALK & TERBALIK)
    CreatePremiumButton("WALLWALK", "WALL WALK", UDim2.new(0.16, 0, 0.38, 0), false, function()
        ToggleWallWalkButton()
    end)

    CreatePremiumButton("HANG", "TERBALIK", UDim2.new(0.16, 0, 0.38, 66), false, function()
        ToggleUpsideDownHang()
    end)

    -- B. Sisi Bawah-Tengah (Terangkat dari pojok bawah, jarak rapi & nyaman untuk jempol)
    CreatePremiumButton("JUMP", "LOMPAT", UDim2.new(0.5, -104, 0.85, -27), true, function()
        IsChargingJump = true
        JumpCharge = 0
    end, function()
        if IsChargingJump then
            IsChargingJump = false
            if HRP then
                local power = math.clamp(JumpCharge / MaxJumpCharge, 0.38, 1)
                if WallMode ~= "None" or IsWallPerched then
                    WallMode = "None"
                    IsWallPerched = false
                    AutoWallCooldown = 0.85
                    if Humanoid then
                        Humanoid.PlatformStand = false
                        Humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
                    end
                    for _, v in ipairs(HRP:GetChildren()) do
                        if v.Name == "WallPhysics" then v:Destroy() end
                    end
                    if HangAnchorPart then HangAnchorPart:Destroy() HangAnchorPart = nil end
                    if HangBeam then HangBeam:Destroy() HangBeam = nil end
                    if HangBeamCore then HangBeamCore:Destroy() HangBeamCore = nil end
                    SetButtonHighlight("HANG", false)
                end

                -- Jika lompat dari medium (0.48) sampai pucuk (1.0), aktifkan efek genteran Hulk saat mendarat!
                if power >= 0.48 then
                    PendingHulkLanding = true
                    HulkImpactScale = power
                    JumpAirborneTimer = 0
                else
                    PendingHulkLanding = false
                end

                PlayWebSound("Thwip1", 0.9)
                local jumpDir = (Camera.CFrame.LookVector * (85 + 100 * power)) + Vector3.new(0, 75 + 95 * power, 0)
                HRP.AssemblyLinearVelocity = jumpDir
            end
            JumpCharge = 0
            if ChargeBar then ChargeBar.Size = UDim2.new(0, 0, 1, 0) end
        end
    end)

    CreatePremiumButton("ZIP", "JARING ZIP", UDim2.new(0.5, -27, 0.85, -27), true, function()
        StartZipAim()
    end, function()
        ReleaseZip()
    end)

    CreatePremiumButton("SWING", "AYUN", UDim2.new(0.5, 50, 0.85, -27), true, function()
        StartSwing()
    end, function()
        StopSwing()
    end)

    -- C. Sisi Kanan-Tengah (TEMBAK, SLOW WEB, GRAB)
    CreatePremiumButton("RAPID", "TEMBAK", UDim2.new(0.84, -54, 0.30, 0), true, function()
        IsRapidFiring = true
    end, function()
        IsRapidFiring = false
    end)

    CreatePremiumButton("WEB", "SLOW WEB", UDim2.new(0.84, -54, 0.30, 66), false, function()
        FireSingleSlowWeb(true)
    end)

    CreatePremiumButton("VENOM", "GRAB", UDim2.new(0.84, -54, 0.30, 132), false, function()
        HandleBackSymbioteGrab()
    end)

    SetButtonHighlight("WALLWALK", AutoWallWalk)

    return statusLbl, barFill
end

StatusLabel, ChargeBar = CreateCustomUI()

--// VISUAL JARING HITAM TEBAL (DOUBLE-LAYERED THICK SYMBIOTE WEB)
local function CreateThickSymbioteWeb(attach0, attach1, thickness, curve0, curve1)
    local w = thickness or 0.65

    -- Layer 1: Jaring Utama Tebal Hitam Pekat
    local beamOuter = Instance.new("Beam")
    beamOuter.Attachment0 = attach0
    beamOuter.Attachment1 = attach1
    beamOuter.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, SYMBIOTE_BLACK),
        ColorSequenceKeypoint.new(0.5, Color3.fromRGB(22, 22, 30)),
        ColorSequenceKeypoint.new(1, SYMBIOTE_BLACK)
    })
    beamOuter.Width0 = w
    beamOuter.Width1 = w * 0.72
    beamOuter.CurveSize0 = curve0 or 0
    beamOuter.CurveSize1 = curve1 or 0
    beamOuter.FaceCamera = true
    beamOuter.Texture = "rbxassetid://446111271"
    beamOuter.TextureMode = Enum.TextureMode.Wrap
    beamOuter.TextureSpeed = 4
    beamOuter.Parent = attach0.Parent

    -- Layer 2: Inti Urat Symbiote untuk Kedalaman 3D Tebal
    local beamCore = Instance.new("Beam")
    beamCore.Attachment0 = attach0
    beamCore.Attachment1 = attach1
    beamCore.Color = ColorSequence.new(Color3.fromRGB(45, 48, 62))
    beamCore.Width0 = w * 0.42
    beamCore.Width1 = w * 0.30
    beamCore.CurveSize0 = curve0 or 0
    beamCore.CurveSize1 = curve1 or 0
    beamCore.FaceCamera = true
    beamCore.Parent = attach0.Parent

    return beamOuter, beamCore
end

local function ApplyWebSlowEffect(targetModel)
    if not targetModel or targetModel == Character then return end
    local hum = targetModel:FindFirstChildOfClass("Humanoid")
    local targetHRP = targetModel:FindFirstChild("HumanoidRootPart") or targetModel:FindFirstChildWhichIsA("BasePart")
    if not hum or not targetHRP then return end

    PlayWebSound("WebHit", 1.1)

    if not targetModel:GetAttribute("IsWebSlowed") then
        targetModel:SetAttribute("IsWebSlowed", true)
        local origWalk = hum.WalkSpeed
        local origJump = hum.JumpPower
        hum.WalkSpeed = math.max(3.5, origWalk * 0.25)
        hum.JumpPower = 8

        local webWrap = Instance.new("Part")
        webWrap.Name = "SymbioteWebWrap"
        webWrap.Size = Vector3.new(4.4, 5.0, 4.4)
        webWrap.CFrame = targetHRP.CFrame
        webWrap.Color = SYMBIOTE_BLACK
        webWrap.Material = Enum.Material.SmoothPlastic
        webWrap.Transparency = 0.22
        webWrap.CanCollide = false
        webWrap.Massless = true
        webWrap.Parent = targetModel

        local weld = Instance.new("WeldConstraint")
        weld.Part0 = targetHRP
        weld.Part1 = webWrap
        weld.Parent = webWrap

        local floorAnchor = Instance.new("Part")
        floorAnchor.Size = Vector3.new(4.0, 0.25, 4.0)
        floorAnchor.Position = targetHRP.Position - Vector3.new(0, 2.8, 0)
        floorAnchor.Anchored = true
        floorAnchor.CanCollide = false
        floorAnchor.Color = SYMBIOTE_BLACK
        floorAnchor.Material = Enum.Material.Neon
        floorAnchor.Parent = Workspace

        local a0 = Instance.new("Attachment", targetHRP)
        local a1 = Instance.new("Attachment", floorAnchor)
        local tether1, tether2 = CreateThickSymbioteWeb(a0, a1, 0.65)

        task.delay(4, function()
            if hum and hum.Parent then
                hum.WalkSpeed = origWalk
                hum.JumpPower = origJump
            end
            if targetModel and targetModel.Parent then
                targetModel:SetAttribute("IsWebSlowed", nil)
            end
            if webWrap then webWrap:Destroy() end
            if tether1 then tether1:Destroy() end
            if tether2 then tether2:Destroy() end
            if a0 then a0:Destroy() end
            if floorAnchor then floorAnchor:Destroy() end
        end)
    end
end

local function SpawnWebSplat(position, normal)
    local splat = Instance.new("Part")
    splat.Size = Vector3.new(0.18, 6.2, 6.2)
    splat.Shape = Enum.PartType.Cylinder
    splat.CFrame = CFrame.lookAt(position, position + normal) * CFrame.Angles(0, math.rad(90), 0)
    splat.Anchored = true
    splat.CanCollide = false
    splat.Material = Enum.Material.SmoothPlastic
    splat.Color = SYMBIOTE_BLACK
    splat.Parent = Workspace
    Debris:AddItem(splat, 4)
end

--// EFEK VISUAL HULK GROUND SLAM / GENTERAN SAAT MENDARAT DARI LOMPAT TINGGI
local function TriggerHulkLandingEffect(landPos, scale)
    local power = math.clamp(scale or 0.7, 0.48, 1.0)
    PlayWebSound("HulkSlam", 0.85, 0.95)
    HulkLandPoseTimer = 0.45

    -- Aktifkan genteran kamera (Screen Tremor)
    ScreenShakeTime = 0.55 + power * 0.35
    ScreenShakeIntensity = 0.65 + power * 1.15

    -- 1. Kawah Retakan Symbiote & Tanah di Titik Mendarat
    local crater = Instance.new("Part")
    crater.Shape = Enum.PartType.Cylinder
    local craterRadius = 10 + power * 14
    crater.Size = Vector3.new(0.25, craterRadius, craterRadius)
    crater.CFrame = CFrame.new(landPos - Vector3.new(0, 2.7, 0)) * CFrame.Angles(0, 0, math.rad(90))
    crater.Anchored = true
    crater.CanCollide = false
    crater.Color = SYMBIOTE_BLACK
    crater.Material = Enum.Material.Slate
    crater.Transparency = 0.15
    crater.Parent = Workspace
    TweenService:Create(crater, TweenInfo.new(3.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {Transparency = 1}):Play()
    Debris:AddItem(crater, 3.6)

    -- 2. Dua Gelombang Kejut (Shockwave Rings) Mengembang Cepat
    for ringIdx = 1, 2 do
        local ring = Instance.new("Part")
        ring.Shape = Enum.PartType.Cylinder
        ring.Size = Vector3.new(0.5, 3, 3)
        ring.CFrame = CFrame.new(landPos - Vector3.new(0, 2.5, 0)) * CFrame.Angles(0, 0, math.rad(90))
        ring.Anchored = true
        ring.CanCollide = false
        ring.Material = Enum.Material.Neon
        ring.Color = (ringIdx == 1) and Color3.fromRGB(210, 215, 235) or SYMBIOTE_BLACK
        ring.Transparency = 0.2
        ring.Parent = Workspace

        local targetDiam = (24 + power * 32) * (ringIdx == 1 and 1 or 0.75)
        local dur = 0.45 + ringIdx * 0.12
        TweenService:Create(ring, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
            Size = Vector3.new(0.15, targetDiam, targetDiam),
            Transparency = 1
        }):Play()
        Debris:AddItem(ring, dur + 0.05)
    end

    -- 3. Bongkahan Tanah & Symbiote Terlempar ke Udara (Debris Chunks)
    local chunkCount = math.floor(10 + power * 10)
    for i = 1, chunkCount do
        local angle = (math.pi * 2 / chunkCount) * i + (math.random(-20, 20) / 100)
        local radialDir = Vector3.new(math.cos(angle), 0, math.sin(angle))

        local chunk = Instance.new("Part")
        local sz = math.random(12, 24) / 10 * (0.8 + power * 0.5)
        chunk.Size = Vector3.new(sz, sz * 0.7, sz)
        chunk.Position = landPos + radialDir * 2.5 - Vector3.new(0, 1.8, 0)
        chunk.CFrame = CFrame.new(chunk.Position) * CFrame.Angles(math.random(), math.random(), math.random())
        chunk.Color = (i % 2 == 0) and SYMBIOTE_BLACK or Color3.fromRGB(65, 62, 68)
        chunk.Material = Enum.Material.Slate
        chunk.CanCollide = true
        chunk.Anchored = false
        chunk.Parent = Workspace

        chunk.AssemblyLinearVelocity = radialDir * (22 + power * 28) + Vector3.new(0, 28 + power * 34, 0)
        chunk.AssemblyAngularVelocity = Vector3.new(math.random(-8, 8), math.random(-8, 8), math.random(-8, 8))
        Debris:AddItem(chunk, 2.6)
    end
end

--// SISTEM 4 TENTAKEL SYMBIOTE DOCTOR OCTOPUS UNTUK IDLE / WALK / RUN
local function DestroyDocOckTentacles()
    if DocOckFolder then
        DocOckFolder:Destroy()
        DocOckFolder = nil
    end
    Tentacles = {}
end

local function CreateDocOckTentacles()
    DestroyDocOckTentacles()
    if not Character or not UpperTorso or not HRP then return end

    DocOckFolder = Instance.new("Folder")
    DocOckFolder.Name = "SymbioteDocOckLegs"
    DocOckFolder.Parent = Character

    -- 4 Posisi Kaki Tentakel: Depan-Kiri, Depan-Kanan, Belakang-Kiri, Belakang-Kanan
    local configs = {
        {name = "FL", backOffset = Vector3.new(-0.75, 0.45, 0.5),  standOffset = Vector3.new(-3.2, -3.5, -2.6), poleOffset = Vector3.new(-4.5, 4.2, -1.2), pair = 1},
        {name = "FR", backOffset = Vector3.new(0.75, 0.45, 0.5),   standOffset = Vector3.new(3.2, -3.5, -2.6),  poleOffset = Vector3.new(4.5, 4.2, -1.2),  pair = 2},
        {name = "BL", backOffset = Vector3.new(-0.65, -0.15, 0.5), standOffset = Vector3.new(-3.6, -3.5, 2.8),  poleOffset = Vector3.new(-4.8, 4.5, 2.5),  pair = 2},
        {name = "BR", backOffset = Vector3.new(0.65, -0.15, 0.5),  standOffset = Vector3.new(3.6, -3.5, 2.8),   poleOffset = Vector3.new(4.8, 4.5, 2.5),   pair = 1},
    }

    local function MakeSegmentPart(diameter, isJoint)
        local p = Instance.new("Part")
        p.Shape = isJoint and Enum.PartType.Ball or Enum.PartType.Cylinder
        p.Size = isJoint and Vector3.new(diameter, diameter, diameter) or Vector3.new(1, diameter, diameter)
        p.Color = isJoint and SYMBIOTE_DARK_METAL or SYMBIOTE_BLACK
        p.Material = Enum.Material.SmoothPlastic
        p.Anchored = true
        p.CanCollide = false
        p.CastShadow = true
        p.Parent = DocOckFolder
        return p
    end

    for _, cfg in ipairs(configs) do
        local startWorld = HRP.CFrame:PointToWorldSpace(cfg.standOffset)
        local upperSeg = MakeSegmentPart(0.62, false)
        local elbowOrb = MakeSegmentPart(0.76, true)
        local lowerSeg = MakeSegmentPart(0.46, false)
        local footClaw = MakeSegmentPart(0.64, true)

        table.insert(Tentacles, {
            Config = cfg,
            Upper = upperSeg,
            Elbow = elbowOrb,
            Lower = lowerSeg,
            Claw = footClaw,
            CurrentFoot = startWorld,
            StartStepFoot = startWorld,
            TargetFoot = startWorld,
            StepProgress = 1,
            IsStepping = false,
            ScaleAlpha = 1
        })
    end
end

-- Helper menempatkan silinder di antara 2 titik 3D
local function PositionCylinderBetween(part, pA, pB, thickness)
    local diff = pB - pA
    local dist = diff.Magnitude
    if dist < 0.05 then dist = 0.05 end
    local mid = (pA + pB) * 0.5
    -- Cylinder di Roblox memanjang pada sumbu X lokal
    local look = CFrame.lookAt(mid, pB)
    part.Size = Vector3.new(dist, thickness, thickness)
    part.CFrame = look * CFrame.Angles(0, math.rad(90), 0)
end

-- Analytic 2-Bone IK untuk menekuk lengan robot Doc Ock symbiote dengan mulus
local function SolveTwoBoneIK(p0, p2, polePoint, len1, len2)
    local toTarget = p2 - p0
    local dist = toTarget.Magnitude
    local maxReach = (len1 + len2) - 0.15
    if dist > maxReach then
        p2 = p0 + toTarget.Unit * maxReach
        dist = maxReach
    elseif dist < 0.4 then
        dist = 0.4
    end

    local dir = (p2 - p0).Unit
    local cosAngle = math.clamp((len1 * len1 + dist * dist - len2 * len2) / (2 * len1 * dist), -1, 1)
    local sinAngle = math.sqrt(math.max(0, 1 - cosAngle * cosAngle))

    local toPole = polePoint - p0
    local bendDir = toPole - dir * toPole:Dot(dir)
    if bendDir.Magnitude < 0.01 then
        bendDir = Vector3.new(0, 1, 0)
    else
        bendDir = bendDir.Unit
    end

    local p1 = p0 + dir * (len1 * cosAngle) + bendDir * (len1 * sinAngle)
    return p1, p2
end

local function UpdateDocOckTentacles(dt, isActiveOnGround)
    if not Character or not HRP or not UpperTorso or #Tentacles == 0 then return end

    local params = GetCharacterFilter()
    local moveVel = HRP.AssemblyLinearVelocity
    local flatVel = Vector3.new(moveVel.X, 0, moveVel.Z)
    local speed = flatVel.Magnitude
    local isMoving = isActiveOnGround and speed > 1.2

    -- Kecepatan siklus langkah berganti-gantian (Walk vs Run)
    local cycleRate = isMoving and math.clamp(speed * 0.16, 1.8, 4.6) or 0.65
    TentacleStepCycle = (TentacleStepCycle + dt * cycleRate) % 1

    for idx, t in ipairs(Tentacles) do
        local cfg = t.Config
        local socketPos = UpperTorso.CFrame:PointToWorldSpace(cfg.backOffset)

        -- Target ScaleAlpha: 1 jika berjalan/idle di darat, 0 jika sedang ayunan/nempel tembok/terbang
        local targetAlpha = isActiveOnGround and 1 or 0
        t.ScaleAlpha = t.ScaleAlpha + (targetAlpha - t.ScaleAlpha) * math.clamp(dt * 10, 0, 1)

        if t.ScaleAlpha < 0.05 then
            -- Lipat tentakel rapi ke punggung saat sedang swing/wall-crawl
            local tucked = socketPos + UpperTorso.CFrame.LookVector * -0.4
            PositionCylinderBetween(t.Upper, socketPos, tucked, 0.05)
            PositionCylinderBetween(t.Lower, tucked, tucked, 0.05)
            t.Elbow.CFrame = CFrame.new(tucked)
            t.Elbow.Size = Vector3.new(0.05, 0.05, 0.05)
            t.Claw.CFrame = CFrame.new(tucked)
            t.Claw.Size = Vector3.new(0.05, 0.05, 0.05)
            t.CurrentFoot = HRP.CFrame:PointToWorldSpace(cfg.standOffset)
        else
            -- Hitung titik pijakan lantai ideal di depan arah gerak
            local leadVec = isMoving and (flatVel.Unit * math.clamp(speed * 0.18, 1.5, 4.2)) or Vector3.zero
            local desiredWorldXZ = HRP.CFrame:PointToWorldSpace(cfg.standOffset) + leadVec

            -- Raycast ke lantai untuk menempelkan cakar tentakel ke tanah/tangga
            local rayOrigin = Vector3.new(desiredWorldXZ.X, HRP.Position.Y + 3.0, desiredWorldXZ.Z)
            local floorHit = Workspace:Raycast(rayOrigin, Vector3.new(0, -11, 0), params)
            local idealGroundPos = floorHit and floorHit.Position or Vector3.new(desiredWorldXZ.X, HRP.Position.Y - DefaultHipHeight - 1.35, desiredWorldXZ.Z)

            -- Cek giliran langkah berganti-gantian (Pair 1 vs Pair 2)
            local myTurn = (cfg.pair == 1 and TentacleStepCycle < 0.5) or (cfg.pair == 2 and TentacleStepCycle >= 0.5)
            local distFromIdeal = (t.CurrentFoot - idealGroundPos).Magnitude

            if not t.IsStepping and myTurn and (distFromIdeal > (isMoving and 1.35 or 1.8)) then
                t.IsStepping = true
                t.StepProgress = 0
                t.StartStepFoot = t.CurrentFoot
                t.TargetFoot = idealGroundPos
            end

            if t.IsStepping then
                local stepSpeed = isMoving and math.clamp(speed * 0.42, 4.5, 11.5) or 3.2
                t.StepProgress = math.min(1, t.StepProgress + dt * stepSpeed)
                local p = t.StepProgress
                local arcHeight = math.sin(p * math.pi) * (isMoving and 1.65 or 0.75)
                t.CurrentFoot = t.StartStepFoot:Lerp(t.TargetFoot, p) + Vector3.new(0, arcHeight, 0)
                if p >= 1 then
                    t.IsStepping = false
                    t.CurrentFoot = t.TargetFoot
                end
            else
                -- Saat diam, tentakel tetap menapak kokoh di tanah (tidak meluncur!)
                if distFromIdeal > 7.5 then
                    t.CurrentFoot = idealGroundPos
                end
            end

            -- Hitung siku tentakel Doc Ock dengan 2-Bone IK
            local breathe = math.sin(AnimTime * 2.5 + idx) * 0.25
            local poleWorld = HRP.CFrame:PointToWorldSpace(cfg.poleOffset + Vector3.new(0, breathe, 0))
            local elbowPos, finalFoot = SolveTwoBoneIK(socketPos, t.CurrentFoot, poleWorld, 4.4 * t.ScaleAlpha, 4.8 * t.ScaleAlpha)

            local s = t.ScaleAlpha
            PositionCylinderBetween(t.Upper, socketPos, elbowPos, 0.62 * s)
            PositionCylinderBetween(t.Lower, elbowPos, finalFoot, 0.44 * s)
            t.Elbow.Size = Vector3.new(0.78 * s, 0.78 * s, 0.78 * s)
            t.Elbow.CFrame = CFrame.new(elbowPos)
            t.Claw.Size = Vector3.new(0.65 * s, 0.65 * s, 0.65 * s)
            t.Claw.CFrame = CFrame.new(finalFoot)
        end
    end
end

--// INISIALISASI KARAKTER & ANTI-RAGDOLL
local function SetupCharacter(char)
    Character = char
    Humanoid = char:WaitForChild("Humanoid")
    HRP = char:WaitForChild("HumanoidRootPart")
    UpperTorso = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso") or HRP
    RigType = Humanoid.RigType
    DefaultHipHeight = Humanoid.HipHeight

    Humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
    Humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)

    Motors = {}
    DefaultC0 = {}
    for _, obj in ipairs(char:GetDescendants()) do
        if obj:IsA("Motor6D") then
            Motors[obj.Name] = obj
            DefaultC0[obj.Name] = obj.C0
        end
    end

    WallMode = "None"
    AutoWallCooldown = 0
    IsSwinging = false
    SwingAnchorPos = nil
    KeepCrouchDuringSwing = false
    IsWallPerched = false
    PerchCooldown = 0
    IsAimingZip = false
    IsZipping = false
    IsChargingJump = false
    PendingHulkLanding = false
    HulkLandPoseTimer = 0
    IsRapidFiring = false
    BackGrabTarget = nil
    BackTendrils = {}

    CreateDocOckTentacles()

    if StatusLabel then
        StatusLabel.Text = AutoWallWalk and "WALL WALK: AUTO" or "WALL WALK: OFF"
    end
    for id, _ in pairs(Buttons) do
        SetButtonHighlight(id, false)
    end
    SetButtonHighlight("WALLWALK", AutoWallWalk)
end

if LocalPlayer.Character then
    SetupCharacter(LocalPlayer.Character)
end
LocalPlayer.CharacterAdded:Connect(SetupCharacter)

--// LOGIKA WALL WALK & BUILDING FROG PERCH
local WallBodyVel, WallBodyGyro

local function CleanupAllWallAndPerch()
    if WallBodyVel then WallBodyVel:Destroy() WallBodyVel = nil end
    if WallBodyGyro then WallBodyGyro:Destroy() WallBodyGyro = nil end
    if HangBeam then HangBeam:Destroy() HangBeam = nil end
    if HangBeamCore then HangBeamCore:Destroy() HangBeamCore = nil end
    if HangAttach0 then HangAttach0:Destroy() HangAttach0 = nil end
    if HangAttach1 then HangAttach1:Destroy() HangAttach1 = nil end
    if HangAnchorPart then HangAnchorPart:Destroy() HangAnchorPart = nil end

    IsWallPerched = false
    if Humanoid then
        Humanoid.PlatformStand = false
        Humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
    end
    if HRP then
        HRP.AssemblyAngularVelocity = Vector3.zero
    end
    SetButtonHighlight("HANG", false)
end

local function EnableWallPhysics()
    if not HRP then return end
    Humanoid.PlatformStand = true

    if not WallBodyVel then
        WallBodyVel = Instance.new("BodyVelocity")
        WallBodyVel.Name = "WallPhysics"
        WallBodyVel.MaxForce = Vector3.new(1e5, 1e5, 1e5)
        WallBodyVel.Velocity = Vector3.zero
        WallBodyVel.Parent = HRP
    end

    if not WallBodyGyro then
        WallBodyGyro = Instance.new("BodyGyro")
        WallBodyGyro.Name = "WallPhysics"
        WallBodyGyro.MaxTorque = Vector3.new(1e5, 1e5, 1e5)
        WallBodyGyro.P = 15000
        WallBodyGyro.D = 500
        WallBodyGyro.CFrame = HRP.CFrame
        WallBodyGyro.Parent = HRP
    end
end

local function AttachToWallCrawl(normal)
    if WallMode == "Crawl" then return end
    CleanupAllWallAndPerch()
    WallMode = "Crawl"
    WallNormal = normal
    EnableWallPhysics()
    SetButtonHighlight("WALLWALK", true)
    if StatusLabel then
        StatusLabel.Text = "WALL WALK [NEMPEL]"
    end
end

-- Menempel pada bangunan setelah mengayun dengan pose miring & jongkok mirip kodok
local function LatchBuildingFrogPerch(hitPos, normal)
    if IsSwinging then
        StopSwing(true)
    end
    CleanupAllWallAndPerch()
    WallMode = "None"
    IsWallPerched = true
    PerchNormal = normal
    AutoWallCooldown = 0.8

    EnableWallPhysics()
    HRP.CFrame = CFrame.new(hitPos + normal * 1.65)
    WallBodyVel.Velocity = Vector3.zero

    -- Karakter miring menempel di sisi bangunan
    local worldUp = Vector3.new(0, 1, 0)
    local wallRight = worldUp:Cross(normal)
    if wallRight.Magnitude < 0.01 then wallRight = Vector3.new(1, 0, 0) else wallRight = wallRight.Unit end
    local wallUp = normal:Cross(wallRight).Unit
    local tiltedCF = CFrame.fromMatrix(HRP.Position, wallRight, wallUp, normal) * CFrame.Angles(math.rad(-18), 0, math.rad(28))
    WallBodyGyro.CFrame = tiltedCF

    PlayWebSound("WebHit", 1.25, 0.55)
    if StatusLabel then
        StatusLabel.Text = "NEMPEL BANGUNAN (AYUN!)"
    end
end

ToggleWallWalkButton = function()
    if WallMode == "Crawl" or IsWallPerched then
        WallMode = "None"
        AutoWallWalk = false
        AutoWallCooldown = 0.85
        CleanupAllWallAndPerch()
        SetButtonHighlight("WALLWALK", false)
        if StatusLabel then StatusLabel.Text = "WALL WALK: OFF" end
        return
    end

    AutoWallWalk = not AutoWallWalk
    SetButtonHighlight("WALLWALK", AutoWallWalk)

    if AutoWallWalk then
        if StatusLabel then StatusLabel.Text = "WALL WALK: AUTO" end
        if HRP then
            local params = GetCharacterFilter()
            local hit = Workspace:Raycast(HRP.Position, HRP.CFrame.LookVector * 5.5, params)
            if hit and hit.Instance and hit.Instance.CanCollide and math.abs(hit.Normal.Y) < 0.78 then
                AttachToWallCrawl(hit.Normal)
            end
        end
    else
        if StatusLabel then StatusLabel.Text = "WALL WALK: OFF" end
    end
end

UserInputService.JumpRequest:Connect(function()
    if (WallMode ~= "None" or IsWallPerched) and HRP then
        local pushNormal = IsWallPerched and PerchNormal or WallNormal
        WallMode = "None"
        AutoWallCooldown = 0.75
        PerchCooldown = 0.75
        CleanupAllWallAndPerch()
        SetButtonHighlight("WALLWALK", AutoWallWalk)
        if StatusLabel then
            StatusLabel.Text = AutoWallWalk and "WALL WALK: AUTO" or "WALL WALK: OFF"
        end
        HRP.AssemblyLinearVelocity = (pushNormal * 38) + Vector3.new(0, 56, 0)
    end
end)

--// FITUR GLANTUNGAN TERBALIK (UPSIDE DOWN HANG)
ToggleUpsideDownHang = function()
    if WallMode == "Hang" then
        WallMode = "None"
        AutoWallCooldown = 0.75
        CleanupAllWallAndPerch()
        SetButtonHighlight("WALLWALK", AutoWallWalk)
        if StatusLabel then
            StatusLabel.Text = AutoWallWalk and "WALL WALK: AUTO" or "WALL WALK: OFF"
        end
        return
    end

    CleanupAllWallAndPerch()
    local params = GetCharacterFilter()
    local ceilingHit = Workspace:Raycast(HRP.Position, Vector3.new(0, 38, 0), params)
    local wallHit = Workspace:Raycast(HRP.Position, HRP.CFrame.LookVector * 8.5, params)

    if ceilingHit or wallHit then
        WallMode = "Hang"
        EnableWallPhysics()
        SetButtonHighlight("HANG", true)
        PlayWebSound("Thwip1", 1.15)

        local anchorPos
        if ceilingHit then
            WallNormal = Vector3.new(0, -1, 0)
            anchorPos = ceilingHit.Position
            HRP.CFrame = CFrame.new(anchorPos - Vector3.new(0, 6.5, 0))
        else
            WallNormal = wallHit.Normal
            anchorPos = wallHit.Position + Vector3.new(0, 4.5, 0)
            HRP.CFrame = CFrame.new(wallHit.Position + WallNormal * 1.8)
        end

        HangAnchorPart = Instance.new("Part")
        HangAnchorPart.Size = Vector3.new(0.4, 0.4, 0.4)
        HangAnchorPart.Position = anchorPos
        HangAnchorPart.Anchored = true
        HangAnchorPart.CanCollide = false
        HangAnchorPart.Transparency = 1
        HangAnchorPart.Parent = Workspace

        local footPart = Character:FindFirstChild("RightFoot") or Character:FindFirstChild("Right Leg") or HRP
        HangAttach0 = Instance.new("Attachment", footPart)
        HangAttach1 = Instance.new("Attachment", HangAnchorPart)
        HangBeam, HangBeamCore = CreateThickSymbioteWeb(HangAttach0, HangAttach1, 0.48)

        if StatusLabel then StatusLabel.Text = "GLANTUNGAN TERBALIK" end
    else
        if StatusLabel then StatusLabel.Text = "DEKATI TEMBOK / ATAP!" end
    end
end

--// FITUR WEB ZIP (TAHAN UNTUK KAITKAN -> LEPAS LANGSUNG MELUNCUR KE JARING)
local function CleanupZipVisuals()
    if ZipBeam then ZipBeam:Destroy() ZipBeam = nil end
    if ZipBeamCore then ZipBeamCore:Destroy() ZipBeamCore = nil end
    if ZipAttach0 then ZipAttach0:Destroy() ZipAttach0 = nil end
    if ZipAttach1 then ZipAttach1:Destroy() ZipAttach1 = nil end
    if ZipAnchor then ZipAnchor:Destroy() ZipAnchor = nil end
end

StartZipAim = function()
    if not HRP or IsAimingZip then return end
    local _, result = GetAimTarget(310, 2.0)

    if result then
        IsAimingZip = true
        IsZipping = false
        ZipTargetPos = result.Position

        if WallMode ~= "None" or IsWallPerched then
            WallMode = "None"
            AutoWallCooldown = 0.7
            CleanupAllWallAndPerch()
        end

        PlayWebSound("Thwip1", 1.1)

        CleanupZipVisuals()
        ZipAnchor = Instance.new("Part")
        ZipAnchor.Size = Vector3.new(0.6, 0.6, 0.6)
        ZipAnchor.Position = ZipTargetPos
        ZipAnchor.Anchored = true
        ZipAnchor.CanCollide = false
        ZipAnchor.Transparency = 1
        ZipAnchor.Parent = Workspace

        local handPart = Character:FindFirstChild("RightHand") or Character:FindFirstChild("Right Arm") or HRP
        ZipAttach0 = Instance.new("Attachment", handPart)
        ZipAttach1 = Instance.new("Attachment", ZipAnchor)
        ZipBeam, ZipBeamCore = CreateThickSymbioteWeb(ZipAttach0, ZipAttach1, 0.62)

        if StatusLabel then StatusLabel.Text = "JARING TERKAIT (LEPAS!)" end
    end
end

ReleaseZip = function()
    if not IsAimingZip then return end
    IsAimingZip = false

    if ZipTargetPos and HRP then
        IsZipping = true
        ZipTimer = 0
        AutoWallCooldown = 0.65
        PlayWebSound("Thwip2", 1.35)
        if StatusLabel then StatusLabel.Text = "MELUNCUR KE JARING!" end

        local flatLook = Vector3.new(ZipTargetPos.X, HRP.Position.Y, ZipTargetPos.Z)
        if (flatLook - HRP.Position).Magnitude > 0.5 then
            HRP.CFrame = CFrame.lookAt(HRP.Position, flatLook)
        end
    else
        CleanupZipVisuals()
    end
end

--// FITUR AYUNAN KELILING BANGUNAN (SPIDER-MAN SWINGING 1-BY-1)
local function CleanupSwingVisuals()
    if SwingRope then SwingRope:Destroy() SwingRope = nil end
    if SwingBeam then SwingBeam:Destroy() SwingBeam = nil end
    if SwingBeamCore then SwingBeamCore:Destroy() SwingBeamCore = nil end
    if SwingAttach0 then SwingAttach0:Destroy() SwingAttach0 = nil end
    if SwingAttach1 then SwingAttach1:Destroy() SwingAttach1 = nil end
    if SwingAnchor then SwingAnchor:Destroy() SwingAnchor = nil end
end

StartSwing = function()
    if IsSwinging or not HRP then return end

    -- Cari titik bangunan dulu SEBELUM memasang gaya/animasi ayunan (anti bug gaya duluan)
    local anchorPos, anchorInst = FindSwingAnchor()
    if not anchorPos then
        if StatusLabel then
            StatusLabel.Text = "ARAHKAN KE BANGUNAN!"
        end
        return
    end

    -- Jika sebelumnya nempel jongkok kodok di bangunan, pertahankan pose jongkok sambil 1 tangan mengarah ke bangunan!
    local wasPerched = IsWallPerched
    if WallMode ~= "None" or IsWallPerched then
        WallMode = "None"
        AutoWallCooldown = 0.8
        PerchCooldown = 0.45
        CleanupAllWallAndPerch()
    end

    KeepCrouchDuringSwing = wasPerched
    SwingHandRight = not SwingHandRight
    SwingAnchorPos = anchorPos

    PlayWebSound("Thwip1", 1.02)

    CleanupSwingVisuals()
    SwingAnchor = Instance.new("Part")
    SwingAnchor.Size = Vector3.new(0.6, 0.6, 0.6)
    SwingAnchor.Position = anchorPos
    SwingAnchor.Anchored = true
    SwingAnchor.CanCollide = false
    SwingAnchor.Transparency = 1
    SwingAnchor.Parent = Workspace

    local handPart
    if SwingHandRight then
        handPart = Character:FindFirstChild("RightHand") or Character:FindFirstChild("Right Arm") or HRP
    else
        handPart = Character:FindFirstChild("LeftHand") or Character:FindFirstChild("Left Arm") or HRP
    end

    SwingAttach0 = Instance.new("Attachment", handPart)
    SwingAttach1 = Instance.new("Attachment", SwingAnchor)

    local currentDist = (handPart.Position - anchorPos).Magnitude
    SwingRope = Instance.new("RopeConstraint")
    SwingRope.Attachment0 = SwingAttach0
    SwingRope.Attachment1 = SwingAttach1
    SwingRope.Length = math.clamp(currentDist * 0.86, 14, 185)
    SwingRope.Visible = false
    SwingRope.Parent = HRP

    -- Buat jaring tebal!
    SwingBeam, SwingBeamCore = CreateThickSymbioteWeb(SwingAttach0, SwingAttach1, 0.68)

    -- Aktifkan state swing SETELAH jaring benar-benar terpasang
    IsSwinging = true
    SwingRecentTimer = 1.5

    -- Beri dorongan ayunan melengkung ke depan ke arah bangunan
    local toAnchor = (anchorPos - HRP.Position).Unit
    local camForward = Camera.CFrame.LookVector
    local swingBoostDir = (camForward * 0.75 + toAnchor * 0.45).Unit
    local currentHorizSpeed = Vector3.new(HRP.AssemblyLinearVelocity.X, 0, HRP.AssemblyLinearVelocity.Z).Magnitude
    local launchSpeed = math.max(58, currentHorizSpeed + 22)

    HRP.AssemblyLinearVelocity = Vector3.new(swingBoostDir.X * launchSpeed, math.max(16, HRP.AssemblyLinearVelocity.Y + 14), swingBoostDir.Z * launchSpeed)

    if StatusLabel then
        StatusLabel.Text = wasPerched and "JONGKOK SWING!" or "WEB SWINGING"
    end
end

StopSwing = function(noBoost)
    if not IsSwinging then return end
    IsSwinging = false
    KeepCrouchDuringSwing = false
    SwingRecentTimer = 1.2
    CleanupSwingVisuals()

    if HRP and not noBoost then
        HRP.AssemblyAngularVelocity = Vector3.zero
        local camLook = Camera.CFrame.LookVector
        HRP.AssemblyLinearVelocity = HRP.AssemblyLinearVelocity + Vector3.new(camLook.X * 42, 42, camLook.Z * 42)
    end
    if StatusLabel and not IsWallPerched then
        StatusLabel.Text = AutoWallWalk and "WALL WALK: AUTO" or "WALL WALK: OFF"
    end
end

--// FITUR TEMBAKAN JARING PELAMBAT (SINGLE & RAPID BARRAGE)
FireSingleSlowWeb = function(isHeavy)
    if not HRP then return end
    RapidHandToggle = not RapidHandToggle
    ShootAnimTimer = 0.22

    PlayWebSound(isHeavy and "Thwip1" or "Thwip2", isHeavy and 1.05 or 1.35)

    local handPart
    if RapidHandToggle then
        handPart = Character:FindFirstChild("RightHand") or Character:FindFirstChild("Right Arm") or HRP
    else
        handPart = Character:FindFirstChild("LeftHand") or Character:FindFirstChild("Left Arm") or HRP
    end

    local aimPos, sphereResult = GetAimTarget(230, isHeavy and 4.0 or 3.0)
    local direction = (aimPos - handPart.Position).Unit

    local directModel = sphereResult and sphereResult.Instance and sphereResult.Instance:FindFirstAncestorOfClass("Model")
    if directModel and directModel ~= Character and directModel:FindFirstChildOfClass("Humanoid") then
        ApplyWebSlowEffect(directModel)
    end

    local proj = Instance.new("Part")
    proj.Size = isHeavy and Vector3.new(2.0, 2.0, 2.0) or Vector3.new(1.3, 1.3, 1.3)
    proj.Shape = Enum.PartType.Ball
    proj.Color = SYMBIOTE_BLACK
    proj.Material = Enum.Material.Neon
    proj.CanCollide = false
    proj.CFrame = CFrame.new(handPart.Position + direction * 2)
    proj.Parent = Workspace

    local t0 = Instance.new("Attachment", proj)
    t0.Position = Vector3.new(0, 0.65, 0)
    local t1 = Instance.new("Attachment", proj)
    t1.Position = Vector3.new(0, -0.65, 0)

    local trail = Instance.new("Trail")
    trail.Attachment0 = t0
    trail.Attachment1 = t1
    trail.Color = ColorSequence.new(SYMBIOTE_BLACK)
    trail.Lifetime = 0.24
    trail.Parent = proj

    local bv = Instance.new("BodyVelocity")
    bv.MaxForce = Vector3.new(1e5, 1e5, 1e5)
    bv.Velocity = direction * 215
    bv.Parent = proj

    local hitOnce = false
    proj.Touched:Connect(function(hit)
        if hitOnce or hit:IsDescendantOf(Character) then return end
        hitOnce = true
        SpawnWebSplat(proj.Position, -direction)
        local model = hit:FindFirstAncestorOfClass("Model")
        if model and model:FindFirstChildOfClass("Humanoid") then
            ApplyWebSlowEffect(model)
        end
        proj:Destroy()
    end)

    Debris:AddItem(proj, 2.5)
end

--// FITUR GRAB SYMBIOTE VENOM DARI PUNGGUNG (4 TENTAKEL PUNGGUNG TEBAL)
local function ClearBackTendrils()
    for _, data in ipairs(BackTendrils) do
        if data.Beam1 then data.Beam1:Destroy() end
        if data.Beam2 then data.Beam2:Destroy() end
        if data.A0 then data.A0:Destroy() end
        if data.A1 then data.A1:Destroy() end
    end
    BackTendrils = {}
    if BackGrabMover then BackGrabMover:Destroy() BackGrabMover = nil end
    BackGrabTarget = nil
    SetButtonHighlight("VENOM", false)
end

HandleBackSymbioteGrab = function()
    if not HRP then return end

    if BackGrabTarget and BackGrabTarget.Parent then
        local targetHRP = BackGrabTarget:FindFirstChild("HumanoidRootPart") or BackGrabTarget:FindFirstChildWhichIsA("BasePart")
        if targetHRP then
            PlayWebSound("Symbiote", 0.85)
            local slamDir = (Camera.CFrame.LookVector + Vector3.new(0, 0.2, 0)).Unit
            if BackGrabMover then BackGrabMover:Destroy() BackGrabMover = nil end
            targetHRP.AssemblyLinearVelocity = slamDir * 145
            ApplyWebSlowEffect(BackGrabTarget)
            SpawnWebSplat(targetHRP.Position, -slamDir)
        end
        ClearBackTendrils()
        if StatusLabel then StatusLabel.Text = "VENOM SLAM!" end
        return
    end

    local _, result = GetAimTarget(115, 4.5)
    if result and result.Instance then
        local model = result.Instance:FindFirstAncestorOfClass("Model")
        local hum = model and model:FindFirstChildOfClass("Humanoid")
        local targetHRP = model and (model:FindFirstChild("HumanoidRootPart") or result.Instance)

        if hum and targetHRP and model ~= Character then
            BackGrabTarget = model
            SetButtonHighlight("VENOM", true)
            PlayWebSound("Symbiote", 1.0)
            if StatusLabel then StatusLabel.Text = "VENOM GRAB [AKTIF]" end

            local backOffsets = {
                {pos = Vector3.new(-0.7, 0.6, 0.55), c0 = -4, c1 = 2},
                {pos = Vector3.new(0.7, 0.6, 0.55),  c0 = 4,  c1 = -2},
                {pos = Vector3.new(-0.5, -0.1, 0.55), c0 = -3, c1 = 1.5},
                {pos = Vector3.new(0.5, -0.1, 0.55),  c0 = 3,  c1 = -1.5}
            }

            local targetOffsets = {
                Vector3.new(-0.8, 0.8, 0),
                Vector3.new(0.8, 0.8, 0),
                Vector3.new(-0.6, -0.5, 0),
                Vector3.new(0.6, -0.5, 0)
            }

            for i = 1, 4 do
                local a0 = Instance.new("Attachment", UpperTorso)
                a0.Position = backOffsets[i].pos

                local a1 = Instance.new("Attachment", targetHRP)
                a1.Position = targetOffsets[i]

                local b1, b2 = CreateThickSymbioteWeb(a0, a1, 0.65, backOffsets[i].c0, backOffsets[i].c1)
                table.insert(BackTendrils, {
                    Beam1 = b1,
                    Beam2 = b2,
                    A0 = a0,
                    A1 = a1,
                    BaseC0 = backOffsets[i].c0
                })
            end

            BackGrabMover = Instance.new("BodyPosition")
            BackGrabMover.MaxForce = Vector3.new(1e5, 1e5, 1e5)
            BackGrabMover.P = 9000
            BackGrabMover.D = 450
            BackGrabMover.Position = HRP.Position + HRP.CFrame.LookVector * 6.5 + Vector3.new(0, 3, 0)
            BackGrabMover.Parent = targetHRP
        else
            if StatusLabel then StatusLabel.Text = "ARAHKAN KE TARGET!" end
        end
    end
end

--// KEYBOARD SHORTCUTS UNTUK PC
UserInputService.InputBegan:Connect(function(input, gp)
    if gp or not Character or not HRP then return end
    if input.KeyCode == Enum.KeyCode.C then ToggleWallWalkButton()
    elseif input.KeyCode == Enum.KeyCode.V then ToggleUpsideDownHang()
    elseif input.KeyCode == Enum.KeyCode.Q then StartZipAim()
    elseif input.KeyCode == Enum.KeyCode.E then StartSwing()
    elseif input.KeyCode == Enum.KeyCode.R then IsRapidFiring = true
    elseif input.KeyCode == Enum.KeyCode.X then FireSingleSlowWeb(true)
    elseif input.KeyCode == Enum.KeyCode.G then HandleBackSymbioteGrab()
    elseif input.KeyCode == Enum.KeyCode.Z then IsChargingJump = true JumpCharge = 0
    end
end)

UserInputService.InputEnded:Connect(function(input)
    if input.KeyCode == Enum.KeyCode.Q then ReleaseZip()
    elseif input.KeyCode == Enum.KeyCode.E then StopSwing()
    elseif input.KeyCode == Enum.KeyCode.R then IsRapidFiring = false
    elseif input.KeyCode == Enum.KeyCode.Z and IsChargingJump then
        IsChargingJump = false
        if HRP then
            local power = math.clamp(JumpCharge / MaxJumpCharge, 0.38, 1)
            if power >= 0.48 then
                PendingHulkLanding = true
                HulkImpactScale = power
                JumpAirborneTimer = 0
            else
                PendingHulkLanding = false
            end
            PlayWebSound("Thwip1", 0.9)
            HRP.AssemblyLinearVelocity = (Camera.CFrame.LookVector * (85 + 100 * power)) + Vector3.new(0, 75 + 95 * power, 0)
        end
        JumpCharge = 0
        if ChargeBar then ChargeBar.Size = UDim2.new(0, 0, 1, 0) end
    end
end)

--// HELPER POSE MOTOR6D HALUS
local function SetMotor(name, offsetCFrame, alpha)
    local motor = Motors[name]
    local def = DefaultC0[name]
    if motor and def then
        motor.Transform = CFrame.new()
        motor.C0 = motor.C0:Lerp(def * offsetCFrame, alpha or 0.28)
    end
end

local function ResetAllMotors(alpha)
    for name, motor in pairs(Motors) do
        if DefaultC0[name] then
            motor.C0 = motor.C0:Lerp(DefaultC0[name], alpha or 0.22)
        end
    end
end

--// POSE JONGKOK KODOK (DIGUNAKAN SAAT NEMPEL BANGUNAN & SAAT AYUNAN DARI BANGUNAN)
local function ApplyFrogCrouchPose(oneArmAimToBuilding, armRight)
    if RigType == Enum.HumanoidRigType.R15 then
        SetMotor("Root", CFrame.new(0, -1.15, 0) * CFrame.Angles(math.rad(-32), 0, 0), 0.3)
        SetMotor("Waist", CFrame.Angles(math.rad(-18), 0, 0), 0.3)
        SetMotor("Neck", CFrame.Angles(math.rad(36), 0, 0), 0.3)

        -- Kaki terbuka lebar menekuk tajam seperti kodok
        SetMotor("RightHip", CFrame.Angles(math.rad(92), math.rad(28), math.rad(52)), 0.3)
        SetMotor("LeftHip", CFrame.Angles(math.rad(92), math.rad(-28), math.rad(-52)), 0.3)
        SetMotor("RightKnee", CFrame.Angles(math.rad(-122), 0, 0), 0.3)
        SetMotor("LeftKnee", CFrame.Angles(math.rad(-122), 0, 0), 0.3)

        if oneArmAimToBuilding then
            -- 1 tangan mengarah ke bangunan mengeluarkan jaring tebal, 1 tangan menjaga keseimbangan jongkok
            if armRight then
                SetMotor("RightShoulder", CFrame.Angles(math.rad(158), math.rad(15), math.rad(18)), 0.35)
                SetMotor("RightElbow", CFrame.Angles(math.rad(-10), 0, 0), 0.35)
                SetMotor("LeftShoulder", CFrame.Angles(math.rad(35), 0, math.rad(-42)), 0.3)
                SetMotor("LeftElbow", CFrame.Angles(math.rad(-45), 0, 0), 0.3)
            else
                SetMotor("LeftShoulder", CFrame.Angles(math.rad(158), math.rad(-15), math.rad(-18)), 0.35)
                SetMotor("LeftElbow", CFrame.Angles(math.rad(-10), 0, 0), 0.35)
                SetMotor("RightShoulder", CFrame.Angles(math.rad(35), 0, math.rad(42)), 0.3)
                SetMotor("RightElbow", CFrame.Angles(math.rad(-45), 0, 0), 0.3)
            end
        else
            -- Kedua tangan menapak bertumpu di sisi bangunan seperti kodok
            SetMotor("RightShoulder", CFrame.Angles(math.rad(68), math.rad(-18), math.rad(32)), 0.3)
            SetMotor("LeftShoulder", CFrame.Angles(math.rad(68), math.rad(18), math.rad(-32)), 0.3)
            SetMotor("RightElbow", CFrame.Angles(math.rad(-35), 0, 0), 0.3)
            SetMotor("LeftElbow", CFrame.Angles(math.rad(-35), 0, 0), 0.3)
        end
    else
        SetMotor("RootJoint", CFrame.new(0, -1.1, 0) * CFrame.Angles(math.rad(-32), 0, 0), 0.3)
        SetMotor("Right Hip", CFrame.Angles(math.rad(88), 0, math.rad(48)), 0.3)
        SetMotor("Left Hip", CFrame.Angles(math.rad(88), 0, math.rad(-48)), 0.3)
        if oneArmAimToBuilding then
            if armRight then
                SetMotor("Right Shoulder", CFrame.Angles(math.rad(158), 0, math.rad(15)), 0.35)
                SetMotor("Left Shoulder", CFrame.Angles(math.rad(35), 0, math.rad(-38)), 0.3)
            else
                SetMotor("Left Shoulder", CFrame.Angles(math.rad(158), 0, math.rad(-15)), 0.35)
                SetMotor("Right Shoulder", CFrame.Angles(math.rad(35), 0, math.rad(38)), 0.3)
            end
        else
            SetMotor("Right Shoulder", CFrame.Angles(math.rad(68), 0, math.rad(28)), 0.3)
            SetMotor("Left Shoulder", CFrame.Angles(math.rad(68), 0, math.rad(-28)), 0.3)
        end
    end
end

--// MAIN RENDER LOOP
RunService:BindToRenderStep("SymbioteUltimateLoop", Enum.RenderPriority.Character.Value + 1, function(dt)
    if not Character or not HRP or not Humanoid or Humanoid.Health <= 0 then return end
    AnimTime += dt

    if AutoWallCooldown > 0 then AutoWallCooldown -= dt end
    if PerchCooldown > 0 then PerchCooldown -= dt end
    if SwingRecentTimer > 0 then SwingRecentTimer -= dt end
    if ShootAnimTimer > 0 then ShootAnimTimer -= dt end
    if HulkLandPoseTimer > 0 then HulkLandPoseTimer -= dt end

    -- Anti-Ragdoll Stabilizer
    HRP.AssemblyAngularVelocity = Vector3.zero

    --// EFEK GENTERAN KAMERA HULK (SCREEN TREMOR)
    if ScreenShakeTime > 0 then
        ScreenShakeTime -= dt
        local mag = ScreenShakeIntensity * math.clamp(ScreenShakeTime / 0.6, 0, 1)
        local shakeOffset = Vector3.new(
            (math.random(-100, 100) / 100) * mag,
            (math.random(-100, 100) / 100) * mag,
            (math.random(-100, 100) / 100) * mag * 0.5
        )
        Camera.CFrame = Camera.CFrame * CFrame.new(shakeOffset)
    end

    --// DETEKSI MENDARAT DARI LOMPAT TINGGI -> PICU EFEK HULK TREMOR
    if PendingHulkLanding then
        JumpAirborneTimer += dt
        local isGrounded = (Humanoid.FloorMaterial ~= Enum.Material.Air) and (HRP.AssemblyLinearVelocity.Y <= 2)
        if JumpAirborneTimer > 0.25 and isGrounded then
            PendingHulkLanding = false
            TriggerHulkLandingEffect(HRP.Position, HulkImpactScale)
        elseif WallMode ~= "None" or IsSwinging or IsWallPerched then
            PendingHulkLanding = false
        end
    end

    --// DETEKSI KENA BANGUNAN SAAT MENGAYUN -> TEMPEL MIRING & JONGKOK KODOK!
    if (IsSwinging or SwingRecentTimer > 0) and not IsWallPerched and PerchCooldown <= 0 and WallMode == "None" then
        local vel = HRP.AssemblyLinearVelocity
        if vel.Magnitude > 14 then
            local params = GetCharacterFilter()
            local buildingHit = Workspace:Spherecast(HRP.Position, 1.8, vel.Unit * 3.8, params)
            if buildingHit and buildingHit.Instance and buildingHit.Instance.CanCollide and math.abs(buildingHit.Normal.Y) < 0.62 then
                LatchBuildingFrogPerch(buildingHit.Position, buildingHit.Normal)
            end
        end
    end

    --// AUTO-DETECT TEMBOK BIASA (AUTO WALL-WALK)
    if AutoWallWalk and WallMode == "None" and not IsWallPerched and AutoWallCooldown <= 0 and not IsSwinging and SwingRecentTimer <= 0 and not IsZipping and not IsChargingJump then
        local moveDir = Humanoid.MoveDirection
        if moveDir.Magnitude > 0.15 then
            local params = GetCharacterFilter()
            local checkDir = (moveDir.Unit + HRP.CFrame.LookVector).Unit
            local hit = Workspace:Raycast(HRP.Position, checkDir * 4.5, params)
            if not hit then
                hit = Workspace:Raycast(HRP.Position, moveDir.Unit * 4.5, params)
            end
            if hit and hit.Instance and hit.Instance.CanCollide and math.abs(hit.Normal.Y) < 0.78 then
                AttachToWallCrawl(hit.Normal)
            end
        end
    end

    -- Rapid Web Barrage Loop
    if IsRapidFiring then
        RapidCooldown -= dt
        if RapidCooldown <= 0 then
            RapidCooldown = 0.14
            FireSingleSlowWeb(false)
        end
    end

    -- Update Animasi Tentakel Punggung Venom Grab
    if BackGrabTarget and BackGrabMover and BackGrabMover.Parent then
        BackGrabMover.Position = HRP.Position + HRP.CFrame.LookVector * 6.5 + Vector3.new(0, 3.2 + math.sin(AnimTime * 3) * 0.4, 0)
        for idx, data in ipairs(BackTendrils) do
            if data.Beam1 then data.Beam1.CurveSize0 = data.BaseC0 + math.sin(AnimTime * 6 + idx) * 1.4 end
            if data.Beam2 then data.Beam2.CurveSize0 = data.BaseC0 + math.sin(AnimTime * 6 + idx) * 1.4 end
        end
    elseif BackGrabTarget and not BackGrabTarget.Parent then
        ClearBackTendrils()
    end

    -- Update Jump Charge Bar
    if IsChargingJump then
        JumpCharge = math.min(JumpCharge + dt, MaxJumpCharge)
        if ChargeBar then
            ChargeBar.Size = UDim2.new(JumpCharge / MaxJumpCharge, 0, 1, 0)
        end
    end

    --// LOGIKA MELUNCUR KE JARING (WEB ZIP SETELAH TOMBOL DILEPAS)
    if IsZipping and ZipTargetPos then
        ZipTimer += dt
        local toTarget = ZipTargetPos - HRP.Position
        local dist = toTarget.Magnitude

        if dist < 6.5 or ZipTimer > 0.85 then
            IsZipping = false
            CleanupZipVisuals()
            HRP.AssemblyLinearVelocity = Vector3.new(0, 32, 0) + Camera.CFrame.LookVector * 18
            if StatusLabel then
                StatusLabel.Text = AutoWallWalk and "WALL WALK: AUTO" or "WALL WALK: OFF"
            end
        else
            HRP.AssemblyLinearVelocity = toTarget.Unit * 145
        end
    end

    --// FISIKA AYUNAN KELILING BANGUNAN (SPIDER-MAN ARC SWING)
    if IsSwinging and SwingAnchorPos and SwingBeam then
        local toAnchor = SwingAnchorPos - HRP.Position
        local dist = toAnchor.Magnitude
        local radialDir = toAnchor.Unit

        -- Arah gerak melingkar tangensial (keliling kotak/bangunan) mengikuti arah kamera & analog
        local camLook = Camera.CFrame.LookVector
        local tangentForward = camLook - radialDir * camLook:Dot(radialDir)
        if tangentForward.Magnitude < 0.05 then
            tangentForward = HRP.CFrame.LookVector
        else
            tangentForward = tangentForward.Unit
        end

        local curVel = HRP.AssemblyLinearVelocity
        -- Pertahankan momentum ayunan melingkar yang kencang dan mulus
        local swingSpeed = math.clamp(curVel.Magnitude, 62, 105)
        local targetVel = tangentForward * swingSpeed + Vector3.new(0, 8, 0)

        -- Tarik lembut ke arah panjang tali agar membentuk busur ayunan lingkaran
        if SwingRope and dist > SwingRope.Length then
            targetVel = targetVel + radialDir * ((dist - SwingRope.Length) * 6.5)
        end

        HRP.AssemblyLinearVelocity = curVel:Lerp(targetVel, math.clamp(dt * 4.5, 0, 1))

        -- Arahkan badan menghadap arah ayunan (atau ke bangunan jika dalam mode jongkok kodok)
        local flatVel = Vector3.new(HRP.AssemblyLinearVelocity.X, 0, HRP.AssemblyLinearVelocity.Z)
        if flatVel.Magnitude > 1 then
            local targetLookCF = CFrame.lookAt(HRP.Position, HRP.Position + flatVel.Unit)
            HRP.CFrame = HRP.CFrame:Lerp(targetLookCF, 0.22)
        end
    end

    --// CEK APAKAH KARAKTER SEDANG DALAM MODE JALAN/IDLE/RUN DOC OCK DI DARAT
    local isDocOckGroundActive = (WallMode == "None") and (not IsWallPerched) and (not IsSwinging) and (not IsZipping) and (Humanoid.FloorMaterial ~= Enum.Material.Air)
    if isDocOckGroundActive then
        Humanoid.HipHeight = DefaultHipHeight + 1.35
    else
        Humanoid.HipHeight = DefaultHipHeight
    end
    UpdateDocOckTentacles(dt, isDocOckGroundActive)

    --// 1. LOGIKA MODE TEMBOK & BUILDING FROG PERCH
    if IsWallPerched and WallBodyVel and WallBodyGyro then
        WallBodyVel.Velocity = Vector3.zero
        local worldUp = Vector3.new(0, 1, 0)
        local wallRight = worldUp:Cross(PerchNormal)
        if wallRight.Magnitude < 0.01 then wallRight = Vector3.new(1, 0, 0) else wallRight = wallRight.Unit end
        local wallUp = PerchNormal:Cross(wallRight).Unit
        -- Karakter miring & jongkok kodok di dinding bangunan
        local tiltedCF = CFrame.fromMatrix(HRP.Position, wallRight, wallUp, PerchNormal) * CFrame.Angles(math.rad(-18), 0, math.rad(28))
        WallBodyGyro.CFrame = WallBodyGyro.CFrame:Lerp(tiltedCF, 0.25)

        ApplyFrogCrouchPose(false, SwingHandRight)

    elseif WallMode == "Crawl" and WallBodyVel and WallBodyGyro then
        local params = GetCharacterFilter()
        local wallHit = Workspace:Raycast(HRP.Position, -HRP.CFrame.UpVector * 6.5, params)
        if wallHit then
            WallNormal = WallNormal:Lerp(wallHit.Normal, 0.35)
        else
            WallMode = "None"
            AutoWallCooldown = 0.5
            CleanupAllWallAndPerch()
            SetButtonHighlight("WALLWALK", AutoWallWalk)
            if StatusLabel then
                StatusLabel.Text = AutoWallWalk and "WALL WALK: AUTO" or "WALL WALK: OFF"
            end
            HRP.AssemblyLinearVelocity = Vector3.new(0, 26, 0) + Camera.CFrame.LookVector * 16
            return
        end

        local moveDir = Humanoid.MoveDirection
        local camCF = Camera.CFrame
        local flatLook = Vector3.new(camCF.LookVector.X, 0, camCF.LookVector.Z)
        if flatLook.Magnitude < 0.01 then flatLook = Vector3.new(camCF.UpVector.X, 0, camCF.UpVector.Z) end
        flatLook = flatLook.Unit
        local flatRight = Vector3.new(camCF.RightVector.X, 0, camCF.RightVector.Z).Unit

        local inputForward = moveDir:Dot(flatLook)
        local inputRight = moveDir:Dot(flatRight)

        local projectedForward = (camCF.LookVector - WallNormal * camCF.LookVector:Dot(WallNormal))
        projectedForward = (projectedForward.Magnitude < 0.01) and HRP.CFrame.LookVector or projectedForward.Unit
        local projectedRight = projectedForward:Cross(WallNormal).Unit
        projectedForward = WallNormal:Cross(projectedRight).Unit

        local moveVec = (projectedForward * inputForward + projectedRight * inputRight)
        if moveVec.Magnitude > 0.05 then
            moveVec = moveVec.Unit
            WallBodyGyro.CFrame = WallBodyGyro.CFrame:Lerp(CFrame.fromMatrix(HRP.Position, moveVec:Cross(WallNormal).Unit, WallNormal, -moveVec), 0.25)
            local cornerHit = Workspace:Raycast(HRP.Position, moveVec * 3.5, params)
            if cornerHit then WallNormal = WallNormal:Lerp(cornerHit.Normal, 0.4) end
        else
            moveVec = Vector3.zero
            WallBodyGyro.CFrame = WallBodyGyro.CFrame:Lerp(CFrame.fromMatrix(HRP.Position, projectedRight, WallNormal, -projectedForward), 0.2)
        end

        local stickForce = -WallNormal * 6
        WallBodyVel.Velocity = (moveVec * 30) + stickForce

        local isMoving = moveVec.Magnitude > 0.1
        local cycle = isMoving and (AnimTime * 15) or (AnimTime * 2.2)
        local swing = isMoving and math.sin(cycle) or math.sin(cycle) * 0.08
        local cosSwing = isMoving and math.cos(cycle) or 0

        if RigType == Enum.HumanoidRigType.R15 then
            SetMotor("Root", CFrame.new(0, -1.2, 0) * CFrame.Angles(math.rad(-72), 0, swing * 0.18), 0.3)
            SetMotor("Waist", CFrame.Angles(math.rad(18), swing * 0.25, 0), 0.3)
            SetMotor("Neck", CFrame.Angles(math.rad(60), -swing * 0.2, 0), 0.3)
            SetMotor("RightShoulder", CFrame.Angles(math.rad(115 + swing * 50), math.rad(-25), math.rad(38)), 0.3)
            SetMotor("LeftShoulder", CFrame.Angles(math.rad(115 - swing * 50), math.rad(25), math.rad(-38)), 0.3)
            SetMotor("RightElbow", CFrame.Angles(math.rad(-50 + cosSwing * 25), 0, 0), 0.3)
            SetMotor("LeftElbow", CFrame.Angles(math.rad(-50 - cosSwing * 25), 0, 0), 0.3)
            SetMotor("RightHip", CFrame.Angles(math.rad(80 - swing * 50), math.rad(25), math.rad(48)), 0.3)
            SetMotor("LeftHip", CFrame.Angles(math.rad(80 + swing * 50), math.rad(-25), math.rad(-48)), 0.3)
            SetMotor("RightKnee", CFrame.Angles(math.rad(-90 + cosSwing * 25), 0, 0), 0.3)
            SetMotor("LeftKnee", CFrame.Angles(math.rad(-90 - cosSwing * 25), 0, 0), 0.3)
        else
            SetMotor("RootJoint", CFrame.new(0, -1.15, 0) * CFrame.Angles(math.rad(-72), 0, swing * 0.18), 0.3)
            SetMotor("Neck", CFrame.Angles(math.rad(58), 0, 0), 0.3)
            SetMotor("Right Shoulder", CFrame.Angles(math.rad(115 + swing * 50), 0, math.rad(35)), 0.3)
            SetMotor("Left Shoulder", CFrame.Angles(math.rad(115 - swing * 50), 0, math.rad(-35)), 0.3)
            SetMotor("Right Hip", CFrame.Angles(math.rad(80 - swing * 50), 0, math.rad(42)), 0.3)
            SetMotor("Left Hip", CFrame.Angles(math.rad(80 + swing * 50), 0, math.rad(-42)), 0.3)
        end

    elseif WallMode == "Hang" and WallBodyVel and WallBodyGyro then
        WallBodyVel.Velocity = Vector3.zero
        local sway = math.sin(AnimTime * 1.8) * 0.06
        local camYaw = select(2, Camera.CFrame:ToEulerAnglesYXZ())
        local invertedCFrame = CFrame.new(HRP.Position) * CFrame.Angles(0, camYaw, 0) * CFrame.Angles(math.rad(180 + math.deg(sway)), 0, math.rad(math.deg(sway) * 0.5))
        WallBodyGyro.CFrame = WallBodyGyro.CFrame:Lerp(invertedCFrame, 0.2)

        if RigType == Enum.HumanoidRigType.R15 then
            SetMotor("Root", CFrame.Angles(math.rad(8), 0, 0), 0.25)
            SetMotor("Neck", CFrame.Angles(math.rad(-25), math.sin(AnimTime) * 0.15, 0), 0.25)
            SetMotor("RightShoulder", CFrame.Angles(math.rad(45), math.rad(35), math.rad(-45)), 0.25)
            SetMotor("LeftShoulder", CFrame.Angles(math.rad(45), math.rad(-35), math.rad(45)), 0.25)
            SetMotor("RightElbow", CFrame.Angles(math.rad(-95), 0, 0), 0.25)
            SetMotor("LeftElbow", CFrame.Angles(math.rad(-95), 0, 0), 0.25)
            SetMotor("RightHip", CFrame.Angles(math.rad(15), 0, math.rad(6)), 0.25)
            SetMotor("LeftHip", CFrame.Angles(math.rad(-10), 0, math.rad(-6)), 0.25)
            SetMotor("RightKnee", CFrame.Angles(math.rad(-25), 0, 0), 0.25)
            SetMotor("LeftKnee", CFrame.Angles(math.rad(-10), 0, 0), 0.25)
        else
            SetMotor("RootJoint", CFrame.Angles(math.rad(8), 0, 0), 0.25)
            SetMotor("Right Shoulder", CFrame.Angles(math.rad(55), math.rad(40), math.rad(-40)), 0.25)
            SetMotor("Left Shoulder", CFrame.Angles(math.rad(55), math.rad(-40), math.rad(40)), 0.25)
        end

    --// 2. POSE MELUNCUR KE JARING (WEB ZIP)
    elseif IsZipping and ZipBeam then
        local spin = math.min(ZipTimer * 18, math.pi * 2)
        if RigType == Enum.HumanoidRigType.R15 then
            SetMotor("Root", CFrame.Angles(math.rad(-55) + spin, 0, 0), 0.35)
            SetMotor("RightShoulder", CFrame.Angles(math.rad(165), 0, math.rad(10)), 0.35)
            SetMotor("LeftShoulder", CFrame.Angles(math.rad(-35), 0, math.rad(-25)), 0.35)
            SetMotor("RightHip", CFrame.Angles(math.rad(65), 0, 0), 0.35)
            SetMotor("LeftHip", CFrame.Angles(math.rad(35), 0, 0), 0.35)
            SetMotor("RightKnee", CFrame.Angles(math.rad(-85), 0, 0), 0.35)
            SetMotor("LeftKnee", CFrame.Angles(math.rad(-55), 0, 0), 0.35)
        else
            SetMotor("RootJoint", CFrame.Angles(math.rad(-55) + spin, 0, 0), 0.35)
            SetMotor("Right Shoulder", CFrame.Angles(math.rad(165), 0, 0), 0.35)
        end

    --// 3. POSE MEMBIDIK JARING (TAHAN TOMBOL ZIP)
    elseif IsAimingZip and ZipBeam then
        if RigType == Enum.HumanoidRigType.R15 then
            SetMotor("Root", CFrame.Angles(math.rad(-15), math.rad(-20), 0), 0.3)
            SetMotor("RightShoulder", CFrame.Angles(math.rad(105), math.rad(15), math.rad(15)), 0.35)
            SetMotor("LeftShoulder", CFrame.Angles(math.rad(-40), 0, math.rad(-35)), 0.35)
            SetMotor("RightHip", CFrame.Angles(math.rad(30), 0, math.rad(10)), 0.3)
            SetMotor("LeftHip", CFrame.Angles(math.rad(-15), 0, math.rad(-10)), 0.3)
        else
            SetMotor("RootJoint", CFrame.Angles(math.rad(-15), math.rad(-20), 0), 0.3)
            SetMotor("Right Shoulder", CFrame.Angles(math.rad(105), 0, 0), 0.35)
        end

    --// 4. POSE GLANTUNGAN AYUNAN (HANYA AKTIF JIKA JARING SUDAH KELUAR!)
    elseif IsSwinging and SwingBeam then
        if KeepCrouchDuringSwing then
            -- Masih tetap jongkok kodok tapi 1 tangan mengarah ke bangunan yang mengeluarkan web!
            ApplyFrogCrouchPose(true, SwingHandRight)
        else
            local side = SwingHandRight and 1 or -1
            if RigType == Enum.HumanoidRigType.R15 then
                SetMotor("Root", CFrame.Angles(math.rad(-28), math.rad(-12 * side), math.rad(8 * side)), 0.25)
                SetMotor("Waist", CFrame.Angles(math.rad(12), math.rad(15 * side), 0), 0.25)
                if SwingHandRight then
                    SetMotor("RightShoulder", CFrame.Angles(math.rad(172), 0, math.rad(12)), 0.3)
                    SetMotor("LeftShoulder", CFrame.Angles(math.rad(-45), 0, math.rad(-40)), 0.3)
                else
                    SetMotor("LeftShoulder", CFrame.Angles(math.rad(172), 0, math.rad(-12)), 0.3)
                    SetMotor("RightShoulder", CFrame.Angles(math.rad(-45), 0, math.rad(40)), 0.3)
                end
                SetMotor("RightHip", CFrame.Angles(math.rad(75), 0, math.rad(15)), 0.25)
                SetMotor("LeftHip", CFrame.Angles(math.rad(-20), 0, math.rad(-12)), 0.25)
                SetMotor("RightKnee", CFrame.Angles(math.rad(-95), 0, 0), 0.25)
                SetMotor("LeftKnee", CFrame.Angles(math.rad(-25), 0, 0), 0.25)
            else
                SetMotor("RootJoint", CFrame.Angles(math.rad(-28), 0, 0), 0.25)
                if SwingHandRight then
                    SetMotor("Right Shoulder", CFrame.Angles(math.rad(172), 0, 0), 0.3)
                    SetMotor("Left Shoulder", CFrame.Angles(math.rad(-45), 0, math.rad(-35)), 0.3)
                else
                    SetMotor("Left Shoulder", CFrame.Angles(math.rad(172), 0, 0), 0.3)
                    SetMotor("Right Shoulder", CFrame.Angles(math.rad(-45), 0, math.rad(35)), 0.3)
                end
            end
        end

    --// 5. POSE NEMBAK JARING
    elseif ShootAnimTimer > 0 then
        local side = RapidHandToggle and 1 or -1
        if RigType == Enum.HumanoidRigType.R15 then
            SetMotor("Waist", CFrame.Angles(0, math.rad(22 * side), 0), 0.45)
            if RapidHandToggle then
                SetMotor("RightShoulder", CFrame.Angles(math.rad(95), math.rad(-15), math.rad(10)), 0.45)
                SetMotor("LeftShoulder", CFrame.Angles(math.rad(-25), 0, math.rad(-25)), 0.45)
            else
                SetMotor("LeftShoulder", CFrame.Angles(math.rad(95), math.rad(15), math.rad(-10)), 0.45)
                SetMotor("RightShoulder", CFrame.Angles(math.rad(-25), 0, math.rad(25)), 0.45)
            end
        else
            if RapidHandToggle then
                SetMotor("Right Shoulder", CFrame.Angles(math.rad(95), 0, 0), 0.45)
            else
                SetMotor("Left Shoulder", CFrame.Angles(math.rad(95), 0, 0), 0.45)
            end
        end

    --// 6. POSE DOMINASI VENOM BACK GRAB
    elseif BackGrabTarget then
        if RigType == Enum.HumanoidRigType.R15 then
            SetMotor("Waist", CFrame.Angles(math.rad(-12), 0, 0), 0.25)
            SetMotor("RightShoulder", CFrame.Angles(math.rad(-18), 0, math.rad(42)), 0.25)
            SetMotor("LeftShoulder", CFrame.Angles(math.rad(-18), 0, math.rad(-42)), 0.25)
            SetMotor("RightElbow", CFrame.Angles(math.rad(-25), 0, 0), 0.25)
            SetMotor("LeftElbow", CFrame.Angles(math.rad(-25), 0, 0), 0.25)
        else
            SetMotor("Right Shoulder", CFrame.Angles(0, 0, math.rad(42)), 0.25)
            SetMotor("Left Shoulder", CFrame.Angles(0, 0, math.rad(-42)), 0.25)
        end

    --// 7. POSE ANCANG-ANCANG LOMPAT
    elseif IsChargingJump then
        local c = math.clamp(JumpCharge / MaxJumpCharge, 0, 1)
        if RigType == Enum.HumanoidRigType.R15 then
            SetMotor("Root", CFrame.new(0, -1.25 * c, 0) * CFrame.Angles(math.rad(-38 * c), 0, 0), 0.3)
            SetMotor("Waist", CFrame.Angles(math.rad(-25 * c), 0, 0), 0.3)
            SetMotor("Neck", CFrame.Angles(math.rad(42 * c), 0, 0), 0.3)
            SetMotor("RightShoulder", CFrame.Angles(math.rad(-60 * c), 0, math.rad(38 * c)), 0.3)
            SetMotor("LeftShoulder", CFrame.Angles(math.rad(-60 * c), 0, math.rad(-38 * c)), 0.3)
            SetMotor("RightHip", CFrame.Angles(math.rad(88 * c), 0, math.rad(22 * c)), 0.3)
            SetMotor("LeftHip", CFrame.Angles(math.rad(88 * c), 0, math.rad(-22 * c)), 0.3)
            SetMotor("RightKnee", CFrame.Angles(math.rad(-110 * c), 0, 0), 0.3)
            SetMotor("LeftKnee", CFrame.Angles(math.rad(-110 * c), 0, 0), 0.3)
        else
            SetMotor("RootJoint", CFrame.new(0, -1.15 * c, 0) * CFrame.Angles(math.rad(-38 * c), 0, 0), 0.3)
            SetMotor("Right Shoulder", CFrame.Angles(math.rad(-60 * c), 0, math.rad(32 * c)), 0.3)
            SetMotor("Left Shoulder", CFrame.Angles(math.rad(-60 * c), 0, math.rad(-32 * c)), 0.3)
        end

    --// 8. POSE MENDARAT HULK SLAM (SUPERHERO LANDING)
    elseif HulkLandPoseTimer > 0 then
        if RigType == Enum.HumanoidRigType.R15 then
            SetMotor("Root", CFrame.new(0, -1.35, 0) * CFrame.Angles(math.rad(-42), 0, 0), 0.35)
            SetMotor("Waist", CFrame.Angles(math.rad(-28), 0, 0), 0.35)
            SetMotor("Neck", CFrame.Angles(math.rad(45), 0, 0), 0.35)
            SetMotor("RightShoulder", CFrame.Angles(math.rad(85), 0, math.rad(20)), 0.35)
            SetMotor("LeftShoulder", CFrame.Angles(math.rad(-45), 0, math.rad(-38)), 0.35)
            SetMotor("RightHip", CFrame.Angles(math.rad(95), 0, math.rad(18)), 0.35)
            SetMotor("LeftHip", CFrame.Angles(math.rad(75), 0, math.rad(-18)), 0.35)
            SetMotor("RightKnee", CFrame.Angles(math.rad(-115), 0, 0), 0.35)
            SetMotor("LeftKnee", CFrame.Angles(math.rad(-95), 0, 0), 0.35)
        else
            SetMotor("RootJoint", CFrame.new(0, -1.25, 0) * CFrame.Angles(math.rad(-42), 0, 0), 0.35)
            SetMotor("Right Shoulder", CFrame.Angles(math.rad(85), 0, 0), 0.35)
        end

    --// 9. POSE IDLE / WALK / RUN DI ATAS 4 TENTAKEL SYMBIOTE DOC OCK (KARAKTER DIAM, SYMBIOTE YANG JALAN)
    elseif isDocOckGroundActive then
        local floatBob = math.sin(AnimTime * 2.4) * 0.08
        if RigType == Enum.HumanoidRigType.R15 then
            -- Badan melayang tenang, kaki karakter diam lurus tidak berjalan
            SetMotor("Root", CFrame.new(0, floatBob, 0) * CFrame.Angles(math.rad(-6), 0, 0), 0.25)
            SetMotor("Waist", CFrame.Angles(math.rad(-4), 0, 0), 0.25)
            SetMotor("Neck", CFrame.Angles(math.rad(6), 0, 0), 0.25)
            SetMotor("RightShoulder", CFrame.Angles(math.rad(-8), 0, math.rad(16)), 0.25)
            SetMotor("LeftShoulder", CFrame.Angles(math.rad(-8), 0, math.rad(-16)), 0.25)
            SetMotor("RightElbow", CFrame.Angles(math.rad(-18), 0, 0), 0.25)
            SetMotor("LeftElbow", CFrame.Angles(math.rad(-18), 0, 0), 0.25)
            SetMotor("RightHip", CFrame.Angles(math.rad(-8), 0, math.rad(5)), 0.25)
            SetMotor("LeftHip", CFrame.Angles(math.rad(-12), 0, math.rad(-5)), 0.25)
            SetMotor("RightKnee", CFrame.Angles(math.rad(-12), 0, 0), 0.25)
            SetMotor("LeftKnee", CFrame.Angles(math.rad(-18), 0, 0), 0.25)
        else
            SetMotor("RootJoint", CFrame.new(0, floatBob, 0) * CFrame.Angles(math.rad(-6), 0, 0), 0.25)
            SetMotor("Right Shoulder", CFrame.Angles(0, 0, math.rad(16)), 0.25)
            SetMotor("Left Shoulder", CFrame.Angles(0, 0, math.rad(-16)), 0.25)
            SetMotor("Right Hip", CFrame.Angles(math.rad(-6), 0, 0), 0.25)
            SetMotor("Left Hip", CFrame.Angles(math.rad(-10), 0, 0), 0.25)
        end
    else
        ResetAllMotors(0.25)
    end
end)
