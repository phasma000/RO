--[[ SpectreHub UI — v80.1 (v76 base UI + all extra ESP/FOV/Follow/Slider fixes) ]]
print("[SpectreUI] starting")

local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local HS = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local LP = Players.LocalPlayer
local CG = game:FindFirstChild("CoreGui") or LP:WaitForChild("PlayerGui")

local ProtectGui = function() end
do
    local ok, v = pcall(function() return protectgui end)
    if ok and type(v) == "function" then ProtectGui = v end
end
do
    local ok, v = pcall(function()
        if type(syn) == "table" then return syn.protect_gui end
    end)
    if ok and type(v) == "function" then ProtectGui = v end
end

local isTouch = UIS.TouchEnabled
local isGamepad = UIS.GamepadEnabled
local CONFIG_FILE = "SpectreHub_config.json"

-- ==========================================
-- CONFIG
-- ==========================================
local Config = {
    -- Aim
    Aimbot = true, AlwaysAim = isTouch or isGamepad,
    AimPart = "Head", AimPriority = "Crosshair",
    WallCheck = true, TeamCheck = true, AutoShoot = false,
    AimbotFOV = 250, Smoothness = 100,
    AimbotShowFOV = true,
    AimbotFOVColor = Color3.fromRGB(180, 220, 255),
    AimbotFOVOffset = Vector2.new(0, 0),
    FOVMoveable = true,
    AimbotFollowTarget = false,
    -- Silent
    SilentAim = true, SilentFOV = 180,
    SilentWallCheck = true, SilentTeamCheck = true,
    SilentShowFOV = true,
    SilentFOVColor = Color3.fromRGB(255, 180, 100),
    SilentFOVOffset = Vector2.new(0, 0),
    SilentFollowTarget = false,
    -- ESP (v76 working base + extras)
    ESP = true, ESPName = true, ESPDistance = true, ESPHealth = true, ESPWeapon = true,
    ESPTracers = false, BoxStyle = "Full", -- "Full" | "Corner"
    Chams = true, ChamsTransparency = 0.5,
    Warnings = true, ProximityDist = 50,
    ESPColor = Color3.fromRGB(231, 80, 74),
    ChamsColor = Color3.fromRGB(231, 80, 74),
    AllyColor = Color3.fromRGB(86, 148, 240),
    ShowAllies = false,
    ESPMaxDist = 5000,
    ModeStrict = true,
    -- Extra ESP
    Skeleton = false, SkeletonColor = Color3.fromRGB(255, 255, 255), SkeletonThickness = 1,
    OffscreenArrows = false, ArrowColor = Color3.fromRGB(255, 230, 120),
    LKL = false, LKLDuration = 4, LKLColor = Color3.fromRGB(255, 200, 60),
    -- Tracers / Sound
    BulletTracers = true, TracerDuration = 1.5,
    BulletTracerColor = Color3.fromRGB(255, 200, 50),
    SoundESP = true, SoundColor = Color3.fromRGB(100, 255, 255),
    SoundDuration = 1.5,
    SoundThroughFog = true,
    -- Triggerbot
    Triggerbot = false, TriggerMode = "Hold", TriggerPart = "Head",
    TriggerFOV = 12, TriggerDelayMin = 30, TriggerDelayMax = 120, TriggerTapCooldown = 150,
    -- Lighting / Viewmodel / Skins
    Fullbright = false, NoShadows = false, NoFog = false, NoTextures = false, NoWalkAnim = false,
    VMNeon = false, VMNeonColor = Color3.fromRGB(120, 220, 255),
    VMOffset = false, VMOffX = 0, VMOffY = 0, VMOffZ = 0,
    SkinChanger = false, SkinWeaponSel = "Auto", SkinSel = nil,
    -- Misc
    DeviceSpoof = true, Device = "PC", ClearTint = true, AntiAFK = true,
    NoRecoil = true,
    AutoShootMethod = "remote",
    -- UI
    UIScale = 1.0, UIOpacity = 1.0,
    AccentColor = Color3.fromRGB(0, 172, 255),
}
_G.SpectreConfig = Config

local DEFAULT_CONFIG = {}
for k, v in pairs(Config) do
    if typeof(v) == "Color3" then DEFAULT_CONFIG[k] = Color3.new(v.R, v.G, v.B)
    elseif typeof(v) == "Vector2" then DEFAULT_CONFIG[k] = Vector2.new(v.X, v.Y)
    else DEFAULT_CONFIG[k] = v end
end

local MODE = "FFA"
do
    local c = {}
    pcall(function() table.insert(c, LP:GetAttribute("GameMode")) end)
    pcall(function() table.insert(c, LP:GetAttribute("Mode")) end)
    pcall(function() table.insert(c, workspace:GetAttribute("GameMode")) end)
    pcall(function() table.insert(c, workspace:GetAttribute("Mode")) end)
    for _, m in ipairs(c) do
        if type(m) == "string" then
            local low = m:lower()
            if low:find("rank") or low:find("comp") or low:find("rgl") then MODE = "Ranked"; break end
            if low:find("ffa") or low:find("free") or low:find("casual") then MODE = "FFA"; break end
        end
    end
end

local NL = {
    bg = Color3.fromRGB(14, 14, 17), panel = Color3.fromRGB(20, 20, 24),
    row = Color3.fromRGB(26, 26, 31), section = Color3.fromRGB(17, 17, 21),
    accent = Config.AccentColor, stroke = Color3.fromRGB(40, 42, 48),
    text = Color3.fromRGB(230, 232, 238), dim = Color3.fromRGB(140, 145, 155),
    green = Color3.fromRGB(90, 200, 130), black = Color3.fromRGB(8, 8, 10),
}
local accentRefs = {}
local function regAccent(inst, prop)
    inst[prop] = NL.accent
    accentRefs[#accentRefs + 1] = { inst = inst, prop = prop }
    return inst
end
local function refreshAccent(newColor)
    NL.accent = newColor
    for _, ref in ipairs(accentRefs) do
        pcall(function() ref.inst[ref.prop] = newColor end)
    end
end
local function corner(inst, r)
    local c = Instance.new("UICorner", inst)
    c.CornerRadius = UDim.new(0, r or 6)
    return c
end
local function stroke(inst, col, t, tr)
    local s = Instance.new("UIStroke", inst)
    s.Color = col or NL.stroke
    s.Thickness = t or 1
    s.Transparency = tr or 0
    return s
end
local function click_overlay(parent)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(1, 0, 1, 0)
    b.BackgroundTransparency = 1
    b.TextTransparency = 1
    b.Text = ""
    b.ZIndex = 200
    b.Parent = parent
    return b
end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "SpectreHub"
ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = true
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Global
local okpar = pcall(function() ScreenGui.Parent = CG end)
if not okpar or not ScreenGui.Parent then ScreenGui.Parent = LP:WaitForChild("PlayerGui") end
pcall(ProtectGui, ScreenGui)
local oldSG = CG:FindFirstChild("SpectreHub")
if oldSG and oldSG ~= ScreenGui then oldSG:Destroy(); ScreenGui.Parent = CG end

-- ==========================================
-- COLOR PICKER MODAL
-- ==========================================
local cmOverlay = Instance.new("TextButton")
cmOverlay.Size = UDim2.new(1, 0, 1, 0)
cmOverlay.BackgroundColor3 = Color3.new(0, 0, 0)
cmOverlay.BackgroundTransparency = 0.5
cmOverlay.BorderSizePixel = 0
cmOverlay.Text = ""
cmOverlay.AutoButtonColor = false
cmOverlay.Visible = false
cmOverlay.ZIndex = 990
cmOverlay.Parent = ScreenGui

local colorModal = Instance.new("Frame")
colorModal.Size = UDim2.new(0, 280, 0, 320)
colorModal.Position = UDim2.new(0.5, -140, 0.5, -160)
colorModal.BackgroundColor3 = NL.panel
colorModal.BorderSizePixel = 0
colorModal.Visible = false
colorModal.ZIndex = 1000
colorModal.Active = true
colorModal.Parent = ScreenGui
corner(colorModal, 10)
stroke(colorModal, NL.stroke, 1, 0)

local CMH = Instance.new("TextLabel")
CMH.Size = UDim2.new(1, -50, 0, 32); CMH.Position = UDim2.new(0, 14, 0, 0)
CMH.BackgroundTransparency = 1; CMH.Text = "COLOR PICKER"; CMH.TextColor3 = NL.text
CMH.TextSize = 12; CMH.Font = Enum.Font.GothamBold
CMH.TextXAlignment = Enum.TextXAlignment.Left; CMH.ZIndex = 1001; CMH.Parent = colorModal

local CMX = Instance.new("TextButton")
CMX.Size = UDim2.new(0, 24, 0, 24); CMX.Position = UDim2.new(1, -32, 0, 4)
CMX.BackgroundColor3 = NL.row; CMX.BorderSizePixel = 0; CMX.Text = "x"
CMX.TextColor3 = NL.text; CMX.TextSize = 16; CMX.Font = Enum.Font.GothamBold
CMX.AutoButtonColor = false; CMX.ZIndex = 1001; CMX.Parent = colorModal
corner(CMX, 6)

local SV = Instance.new("Frame")
SV.Position = UDim2.new(0, 14, 0, 40); SV.Size = UDim2.new(0, 160, 0, 160)
SV.BackgroundColor3 = Color3.new(1, 0, 0); SV.BorderSizePixel = 0; SV.ZIndex = 1001
SV.Active = true; SV.Parent = colorModal
corner(SV, 6); stroke(SV, NL.stroke, 1, 0)

local SVSat = Instance.new("Frame")
SVSat.Size = UDim2.new(1, 0, 1, 0); SVSat.BackgroundColor3 = Color3.new(1, 1, 1)
SVSat.BorderSizePixel = 0; SVSat.ZIndex = 1002; SVSat.Parent = SV
corner(SVSat, 6)
local SVSatGrad = Instance.new("UIGradient", SVSat)
SVSatGrad.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(1, 1, 1))

local SVHue = Instance.new("Frame")
SVHue.Size = UDim2.new(1, 0, 1, 0); SVHue.BorderSizePixel = 0
SVHue.ZIndex = 1002; SVHue.Parent = SV
corner(SVHue, 6)
local SVHueGrad = Instance.new("UIGradient", SVHue)
SVHueGrad.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(1, 1, 1))
SVHueGrad.Rotation = 90

local SVDark = Instance.new("Frame")
SVDark.Size = UDim2.new(1, 0, 1, 0); SVDark.BackgroundColor3 = Color3.new(0, 0, 0)
SVDark.BorderSizePixel = 0; SVDark.ZIndex = 1003; SVDark.Parent = SV
corner(SVDark, 6)
local SVDarkGrad = Instance.new("UIGradient", SVDark)
SVDarkGrad.Transparency = NumberSequence.new({
    NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0) })
SVDarkGrad.Rotation = 90

local SVCursor = Instance.new("Frame")
SVCursor.AnchorPoint = Vector2.new(0.5, 0.5); SVCursor.Size = UDim2.new(0, 14, 0, 14)
SVCursor.BackgroundTransparency = 1; SVCursor.ZIndex = 1004; SVCursor.Parent = SV
corner(SVCursor, 7)
local SVCS = Instance.new("UIStroke", SVCursor)
SVCS.Color = Color3.new(1, 1, 1); SVCS.Thickness = 2

local HueBar = Instance.new("Frame")
HueBar.Position = UDim2.new(0, 186, 0, 40); HueBar.Size = UDim2.new(0, 24, 0, 160)
HueBar.BackgroundColor3 = Color3.new(1, 0, 0); HueBar.BorderSizePixel = 0
HueBar.ZIndex = 1001; HueBar.Active = true; HueBar.Parent = colorModal
corner(HueBar, 6); stroke(HueBar, NL.stroke, 1, 0)
local HG = Instance.new("UIGradient", HueBar)
HG.Color = ColorSequence.new({
    ColorSequenceKeypoint.new(0 / 6, Color3.fromRGB(255, 0, 0)),
    ColorSequenceKeypoint.new(1 / 6, Color3.fromRGB(255, 255, 0)),
    ColorSequenceKeypoint.new(2 / 6, Color3.fromRGB(0, 255, 0)),
    ColorSequenceKeypoint.new(3 / 6, Color3.fromRGB(0, 255, 255)),
    ColorSequenceKeypoint.new(4 / 6, Color3.fromRGB(0, 0, 255)),
    ColorSequenceKeypoint.new(5 / 6, Color3.fromRGB(255, 0, 255)),
    ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 0, 0)),
})
HG.Rotation = 90

local HueCursor = Instance.new("Frame")
HueCursor.AnchorPoint = Vector2.new(0.5, 0.5); HueCursor.Size = UDim2.new(1, 4, 0, 6)
HueCursor.BackgroundColor3 = Color3.new(1, 1, 1); HueCursor.BorderSizePixel = 0
HueCursor.ZIndex = 1004; HueCursor.Parent = HueBar
corner(HueCursor, 3)

local HexLabel = Instance.new("TextLabel")
HexLabel.Position = UDim2.new(0, 14, 1, -36); HexLabel.Size = UDim2.new(1, -28, 0, 22)
HexLabel.BackgroundColor3 = NL.row; HexLabel.Text = "#FFFFFF"
HexLabel.TextColor3 = NL.text; HexLabel.TextSize = 12
HexLabel.Font = Enum.Font.GothamBold; HexLabel.ZIndex = 1001; HexLabel.Parent = colorModal
corner(HexLabel, 5)

local cmState = { h = 0, s = 0, v = 1, callback = nil }
local function cmUpdate()
    SVHue.BackgroundColor3 = Color3.fromHSV(cmState.h / 360, 1, 1)
    SVCursor.Position = UDim2.new(cmState.s, 0, 1 - cmState.v, 0)
    HueCursor.Position = UDim2.new(0.5, 0, cmState.h / 360, 0)
    local c = Color3.fromHSV(cmState.h / 360, cmState.s, cmState.v)
    HexLabel.Text = string.format("#%02X%02X%02X",
        math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
    if cmState.callback then cmState.callback(c) end
end
local function cmOpen(color, cb)
    local h, s, v = Color3.toHSV(color)
    cmState.h = h * 360; cmState.s = s; cmState.v = v; cmState.callback = cb
    cmUpdate()
    colorModal.Visible = true; cmOverlay.Visible = true
end
local function cmClose()
    colorModal.Visible = false; cmOverlay.Visible = false; cmState.callback = nil
end
cmOverlay.MouseButton1Click:Connect(cmClose)
CMX.MouseButton1Click:Connect(cmClose)

local svDrag = false
local function svUpd(inp)
    cmState.s = math.clamp((inp.Position.X - SV.AbsolutePosition.X) / math.max(SV.AbsoluteSize.X, 1), 0, 1)
    cmState.v = 1 - math.clamp((inp.Position.Y - SV.AbsolutePosition.Y) / math.max(SV.AbsoluteSize.Y, 1), 0, 1)
    cmUpdate()
end
SV.InputBegan:Connect(function(inp)
    if inp.UserInputType == Enum.UserInputType.MouseButton1
        or inp.UserInputType == Enum.UserInputType.Touch then
        svDrag = true; svUpd(inp)
    end
end)
UIS.InputChanged:Connect(function(inp)
    if svDrag and (inp.UserInputType == Enum.UserInputType.MouseMovement
        or inp.UserInputType == Enum.UserInputType.Touch) then svUpd(inp) end
end)
UIS.InputEnded:Connect(function(inp)
    if inp.UserInputType == Enum.UserInputType.MouseButton1
        or inp.UserInputType == Enum.UserInputType.Touch then svDrag = false end
end)

local hueDrag = false
local function hueUpd(inp)
    cmState.h = math.clamp((inp.Position.Y - HueBar.AbsolutePosition.Y) / math.max(HueBar.AbsoluteSize.Y, 1), 0, 1) * 360
    cmUpdate()
end
HueBar.InputBegan:Connect(function(inp)
    if inp.UserInputType == Enum.UserInputType.MouseButton1
        or inp.UserInputType == Enum.UserInputType.Touch then
        hueDrag = true; hueUpd(inp)
    end
end)
UIS.InputChanged:Connect(function(inp)
    if hueDrag and (inp.UserInputType == Enum.UserInputType.MouseMovement
        or inp.UserInputType == Enum.UserInputType.Touch) then hueUpd(inp) end
end)
UIS.InputEnded:Connect(function(inp)
    if inp.UserInputType == Enum.UserInputType.MouseButton1
        or inp.UserInputType == Enum.UserInputType.Touch then hueDrag = false end
end)

-- ==========================================
-- MAIN WINDOW
-- ==========================================
local cam0 = workspace.CurrentCamera
local vp0 = cam0 and cam0.ViewportSize or Vector2.new(1280, 720)
local FW = math.min(560, vp0.X - 40)
local FH = math.min(440, vp0.Y - 80)

local Frame = Instance.new("Frame")
Frame.Active = true
Frame.BackgroundColor3 = NL.bg
Frame.BackgroundTransparency = 0.05
Frame.BorderSizePixel = 0
Frame.AnchorPoint = Vector2.new(0.5, 0.5)
Frame.Position = UDim2.new(0.5, 0, 0.5, 0)
Frame.Size = UDim2.new(0, FW, 0, FH)
Frame.ZIndex = 2
Frame.ClipsDescendants = true
Frame.Parent = ScreenGui
corner(Frame, 10); stroke(Frame, NL.stroke, 1, 0)

local UIScale = Instance.new("UIScale", Frame)
UIScale.Scale = Config.UIScale

local Header = Instance.new("Frame")
Header.Size = UDim2.new(1, 0, 0, 40)
Header.BackgroundColor3 = NL.black
Header.BackgroundTransparency = 0.3
Header.BorderSizePixel = 0
Header.ZIndex = 3
Header.Parent = Frame
corner(Header, 10)

local LogoDot = Instance.new("Frame")
LogoDot.Size = UDim2.new(0, 8, 0, 8)
LogoDot.Position = UDim2.new(0, 14, 0.5, -4)
LogoDot.BorderSizePixel = 0
LogoDot.Parent = Header
corner(LogoDot, 4)
regAccent(LogoDot, "BackgroundColor3")

local Title = Instance.new("TextLabel")
Title.Position = UDim2.new(0, 30, 0, 6)
Title.Size = UDim2.new(0, 200, 0, 16)
Title.BackgroundTransparency = 1
Title.Text = "SPECTREHUB"
Title.TextColor3 = NL.text
Title.TextSize = 14
Title.Font = Enum.Font.GothamBold
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.Parent = Header

local Version = Instance.new("TextLabel")
Version.Position = UDim2.new(0, 30, 0.5, 2)
Version.Size = UDim2.new(0, 200, 0, 12)
Version.BackgroundTransparency = 1
Version.Text = "v80.1 · " .. MODE
Version.TextColor3 = NL.dim
Version.TextSize = 9
Version.Font = Enum.Font.Gotham
Version.TextXAlignment = Enum.TextXAlignment.Left
Version.Parent = Header

local CloseX = Instance.new("TextButton")
CloseX.Size = UDim2.new(0, 28, 0, 28)
CloseX.Position = UDim2.new(1, -36, 0.5, -14)
CloseX.BackgroundColor3 = NL.row
CloseX.BorderSizePixel = 0
CloseX.Text = "x"
CloseX.TextColor3 = NL.text
CloseX.TextSize = 18
CloseX.Font = Enum.Font.GothamBold
CloseX.AutoButtonColor = false
CloseX.ZIndex = 4
CloseX.Parent = Header
corner(CloseX, 6); stroke(CloseX, NL.stroke, 1, 0.3)

local Divider = Instance.new("Frame")
Divider.Size = UDim2.new(1, 0, 0, 1)
Divider.Position = UDim2.new(0, 0, 0, 40)
Divider.BackgroundColor3 = NL.stroke
Divider.BackgroundTransparency = 0.5
Divider.BorderSizePixel = 0
Divider.ZIndex = 3
Divider.Parent = Frame

local TabButtons = Instance.new("ScrollingFrame")
TabButtons.Position = UDim2.new(0, 10, 0, 48)
TabButtons.Size = UDim2.new(0, 120, 0, FH - 100)
TabButtons.BackgroundTransparency = 1
TabButtons.BorderSizePixel = 0
TabButtons.ScrollBarThickness = 0
TabButtons.AutomaticCanvasSize = Enum.AutomaticSize.Y
TabButtons.CanvasSize = UDim2.new(0, 0, 0, 0)
TabButtons.ZIndex = 3
TabButtons.Parent = Frame
local TL = Instance.new("UIListLayout", TabButtons)
TL.SortOrder = Enum.SortOrder.LayoutOrder
TL.Padding = UDim.new(0, 6)

local UserPanel = Instance.new("Frame")
UserPanel.Position = UDim2.new(0, 10, 1, -42)
UserPanel.Size = UDim2.new(0, 120, 0, 32)
UserPanel.BackgroundColor3 = NL.panel
UserPanel.BackgroundTransparency = 0.5
UserPanel.BorderSizePixel = 0
UserPanel.ZIndex = 3
UserPanel.Parent = Frame
corner(UserPanel, 6)

local UserAvatar = Instance.new("ImageLabel")
UserAvatar.Size = UDim2.new(0, 26, 0, 26)
UserAvatar.Position = UDim2.new(0, 3, 0.5, -13)
UserAvatar.BackgroundTransparency = 1
UserAvatar.ZIndex = 4
pcall(function()
    UserAvatar.Image = Players:GetUserThumbnailAsync(LP.UserId,
        Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
end)
UserAvatar.Parent = UserPanel
corner(UserAvatar, 13)

local UserName = Instance.new("TextLabel")
UserName.Position = UDim2.new(0, 34, 0, 4)
UserName.Size = UDim2.new(1, -38, 0, 12)
UserName.BackgroundTransparency = 1
UserName.Text = LP.DisplayName or "Player"
UserName.TextColor3 = NL.text
UserName.TextSize = 10
UserName.Font = Enum.Font.GothamBold
UserName.TextXAlignment = Enum.TextXAlignment.Left
UserName.TextTruncate = Enum.TextTruncate.AtEnd
UserName.ZIndex = 4
UserName.Parent = UserPanel

local UserMode = Instance.new("TextLabel")
UserMode.Position = UDim2.new(0, 34, 0, 16)
UserMode.Size = UDim2.new(1, -38, 0, 12)
UserMode.BackgroundTransparency = 1
UserMode.Text = MODE
UserMode.TextSize = 9
UserMode.Font = Enum.Font.GothamBold
UserMode.TextXAlignment = Enum.TextXAlignment.Left
UserMode.ZIndex = 4
UserMode.Parent = UserPanel
regAccent(UserMode, "TextColor3")

local TabHose = Instance.new("Frame")
TabHose.Position = UDim2.new(0, 140, 0, 48)
TabHose.Size = UDim2.new(1, -150, 1, -58)
TabHose.BackgroundColor3 = NL.panel
TabHose.BackgroundTransparency = 0.2
TabHose.BorderSizePixel = 0
TabHose.ZIndex = 2
TabHose.Parent = Frame
corner(TabHose, 8)

local dragToggle, dragStart, startPos = false, nil, nil
Header.InputBegan:Connect(function(inp)
    if inp.UserInputType == Enum.UserInputType.MouseButton1
        or inp.UserInputType == Enum.UserInputType.Touch then
        dragToggle = true
        dragStart = inp.Position
        startPos = Frame.Position
        inp.Changed:Connect(function()
            if inp.UserInputState == Enum.UserInputState.End then dragToggle = false end
        end)
    end
end)
UIS.InputChanged:Connect(function(inp)
    if dragToggle and (inp.UserInputType == Enum.UserInputType.MouseMovement
        or inp.UserInputType == Enum.UserInputType.Touch) then
        local d = inp.Position - dragStart
        Frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X,
            startPos.Y.Scale, startPos.Y.Offset + d.Y)
    end
end)

local function setVisible(v)
    Frame.Visible = v
    if v then Frame.Position = UDim2.new(0.5, 0, 0.5, 0) end
end
CloseX.MouseButton1Click:Connect(function() setVisible(false) end)
UIS.InputBegan:Connect(function(inp, gp)
    if gp then return end
    if inp.KeyCode == Enum.KeyCode.Escape then setVisible(not Frame.Visible)
    elseif inp.KeyCode == Enum.KeyCode.ButtonB and isGamepad then setVisible(not Frame.Visible) end
end)

local ToggleBtn = Instance.new("TextButton")
ToggleBtn.Size = UDim2.new(0, 46, 0, 46)
ToggleBtn.Position = UDim2.new(0, 10, 1, -56)
ToggleBtn.BackgroundColor3 = NL.bg
ToggleBtn.BackgroundTransparency = 0.15
ToggleBtn.BorderSizePixel = 0
ToggleBtn.Text = "S"
ToggleBtn.TextSize = 22
ToggleBtn.Font = Enum.Font.GothamBlack
ToggleBtn.AutoButtonColor = false
ToggleBtn.ZIndex = 500
ToggleBtn.Parent = ScreenGui
corner(ToggleBtn, 23)
stroke(ToggleBtn, NL.accent, 2, 0.4)
regAccent(ToggleBtn, "TextColor3")
ToggleBtn.MouseButton1Click:Connect(function() setVisible(not Frame.Visible) end)

local function applyOpacity(o)
    Frame.BackgroundTransparency = 0.05 + (1 - o) * 0.85
    Header.BackgroundTransparency = 0.3 + (1 - o) * 0.6
    TabHose.BackgroundTransparency = 0.2 + (1 - o) * 0.7
    ToggleBtn.BackgroundTransparency = 0.15 + (1 - o) * 0.75
    UserPanel.BackgroundTransparency = 0.5 + (1 - o) * 0.45
end

-- ==========================================
-- TAB / SECTION SYSTEM
-- ==========================================
local Tabs = {}
local WindowFunctions = {}

function WindowFunctions:AddTab(TabName)
    local TabF = {}
    local Btn = Instance.new("Frame")
    Btn.Size = UDim2.new(1, 0, 0, 42)
    Btn.BackgroundTransparency = 1
    Btn.BorderSizePixel = 0
    Btn.ZIndex = 3
    Btn.Parent = TabButtons
    corner(Btn, 7)

    local Ind = Instance.new("Frame")
    Ind.Size = UDim2.new(0, 3, 0, 24)
    Ind.Position = UDim2.new(0, 0, 0.5, -12)
    Ind.BorderSizePixel = 0
    Ind.ZIndex = 6
    Ind.Visible = false
    Ind.Parent = Btn
    corner(Ind, 2)
    regAccent(Ind, "BackgroundColor3")

    local Lbl = Instance.new("TextLabel")
    Lbl.Position = UDim2.new(0, 14, 0, 0)
    Lbl.Size = UDim2.new(1, -14, 1, 0)
    Lbl.BackgroundTransparency = 1
    Lbl.Text = TabName or "Tab"
    Lbl.TextColor3 = NL.dim
    Lbl.TextSize = 15
    Lbl.Font = Enum.Font.GothamBold
    Lbl.TextXAlignment = Enum.TextXAlignment.Left
    Lbl.ZIndex = 5
    Lbl.Parent = Btn

    local Tab = Instance.new("ScrollingFrame")
    Tab.Name = TabName
    Tab.Parent = TabHose
    Tab.BackgroundTransparency = 1
    Tab.BorderSizePixel = 0
    Tab.Position = UDim2.new(0, 0, 0, 0)
    Tab.Size = UDim2.new(1, 0, 1, 0)
    Tab.ZIndex = 4
    Tab.ScrollBarThickness = 3
    Tab.AutomaticCanvasSize = Enum.AutomaticSize.Y
    Tab.CanvasSize = UDim2.new(0, 0, 0, 0)
    Tab.ClipsDescendants = true
    local TP = Instance.new("UIPadding", Tab)
    TP.PaddingLeft = UDim.new(0, 8); TP.PaddingRight = UDim.new(0, 8)
    TP.PaddingTop = UDim.new(0, 8); TP.PaddingBottom = UDim.new(0, 12)

    local Left = Instance.new("Frame")
    Left.BackgroundTransparency = 1
    Left.Position = UDim2.new(0, 0, 0, 0)
    Left.Size = UDim2.new(0.49, 0, 0, 0)
    Left.AutomaticSize = Enum.AutomaticSize.Y
    Left.ZIndex = 5
    Left.Parent = Tab
    local LL = Instance.new("UIListLayout", Left)
    LL.SortOrder = Enum.SortOrder.LayoutOrder
    LL.Padding = UDim.new(0, 8)

    local Right = Instance.new("Frame")
    Right.BackgroundTransparency = 1
    Right.Position = UDim2.new(0.51, 0, 0, 0)
    Right.Size = UDim2.new(0.49, 0, 0, 0)
    Right.AutomaticSize = Enum.AutomaticSize.Y
    Right.ZIndex = 5
    Right.Parent = Tab
    local RL = Instance.new("UIListLayout", Right)
    RL.SortOrder = Enum.SortOrder.LayoutOrder
    RL.Padding = UDim.new(0, 8)

    local function tabcall(val)
        if val then
            Tab.Visible = true
            Btn.BackgroundTransparency = 0.15
            Btn.BackgroundColor3 = NL.accent
            Lbl.TextColor3 = NL.text
            Ind.Visible = true
        else
            Tab.Visible = false
            Btn.BackgroundTransparency = 1
            Btn.BackgroundColor3 = NL.row
            Lbl.TextColor3 = NL.dim
            Ind.Visible = false
        end
    end
    if #Tabs == 0 then tabcall(true) else tabcall(false) end
    table.insert(Tabs, { Tab, tabcall })

    click_overlay(Btn).MouseButton1Click:Connect(function()
        for _, t in ipairs(Tabs) do t[2](t[1] == Tab) end
    end)

    function TabF:AddSection(SectionName, side)
        side = side or "left"
        local parent = (side == "left" and Left) or Right

        local SH = Instance.new("Frame")
        SH.Size = UDim2.new(1, 0, 0, 0)
        SH.BackgroundTransparency = 1
        SH.BorderSizePixel = 0
        SH.ZIndex = 5
        SH.AutomaticSize = Enum.AutomaticSize.Y
        SH.Parent = parent
        local SHL = Instance.new("UIListLayout", SH)
        SHL.SortOrder = Enum.SortOrder.LayoutOrder
        SHL.Padding = UDim.new(0, 4)

        local H = Instance.new("TextLabel")
        H.Size = UDim2.new(1, 0, 0, 14)
        H.BackgroundTransparency = 1
        H.Text = SectionName or "Section"
        H.TextSize = 10
        H.Font = Enum.Font.GothamBold
        H.TextXAlignment = Enum.TextXAlignment.Left
        H.LayoutOrder = 1
        H.Parent = SH
        regAccent(H, "TextColor3")

        local S = Instance.new("Frame")
        S.BackgroundColor3 = NL.section
        S.BorderSizePixel = 0
        S.Size = UDim2.new(1, 0, 0, 0)
        S.ZIndex = 5
        S.AutomaticSize = Enum.AutomaticSize.Y
        S.LayoutOrder = 2
        S.Parent = SH
        corner(S, 8); stroke(S, NL.stroke, 1, 0.4)

        local SL = Instance.new("UIListLayout", S)
        SL.SortOrder = Enum.SortOrder.LayoutOrder
        SL.Padding = UDim.new(0, 0)
        local SP = Instance.new("UIPadding", S)
        SP.PaddingTop = UDim.new(0, 4)
        SP.PaddingBottom = UDim.new(0, 4)

        local sf = {}

        function sf:AddToggle(name, default, cb)
            cb = cb or function() end
            local Row = Instance.new("Frame")
            Row.Size = UDim2.new(1, 0, 0, 32)
            Row.BackgroundTransparency = 1
            Row.ZIndex = 5
            Row.Parent = S

            local L = Instance.new("TextLabel")
            L.AnchorPoint = Vector2.new(0, 0.5)
            L.Position = UDim2.new(0, 12, 0.5, 0)
            L.Size = UDim2.new(1, -60, 0, 16)
            L.BackgroundTransparency = 1
            L.Text = name
            L.TextColor3 = NL.text
            L.TextSize = 13
            L.Font = Enum.Font.GothamMedium
            L.TextXAlignment = Enum.TextXAlignment.Left
            L.ZIndex = 6
            L.Parent = Row

            local Sw = Instance.new("Frame")
            Sw.AnchorPoint = Vector2.new(1, 0.5)
            Sw.Position = UDim2.new(1, -10, 0.5, 0)
            Sw.Size = UDim2.new(0, 32, 0, 16)
            Sw.BackgroundColor3 = NL.row
            Sw.BorderSizePixel = 0
            Sw.ZIndex = 6
            Sw.Parent = Row
            corner(Sw, 8)
            regAccent(Sw, "BackgroundColor3")

            local Kn = Instance.new("Frame")
            Kn.AnchorPoint = Vector2.new(0.5, 0.5)
            Kn.Size = UDim2.new(0, 12, 0, 12)
            Kn.BackgroundColor3 = NL.dim
            Kn.BorderSizePixel = 0
            Kn.ZIndex = 7
            Kn.Parent = Sw
            corner(Kn, 6)

            local function setv(v)
                if v then
                    Kn.Position = UDim2.new(1, -6, 0.5, 0)
                    Kn.BackgroundColor3 = Color3.new(1, 1, 1)
                    Sw.BackgroundColor3 = NL.accent
                else
                    Kn.Position = UDim2.new(0, 6, 0.5, 0)
                    Kn.BackgroundColor3 = NL.dim
                    Sw.BackgroundColor3 = NL.row
                end
            end
            setv(default)
            click_overlay(Row).MouseButton1Click:Connect(function()
                default = not default
                setv(default)
                cb(default)
            end)
        end

        function sf:AddSlider(name, min, max, default, cb)
            min, max, default = min or 0, max or 100, default or 0
            cb = cb or function() end
            local Row = Instance.new("Frame")
            Row.Size = UDim2.new(1, 0, 0, 44)
            Row.BackgroundTransparency = 1
            Row.ZIndex = 5
            Row.Parent = S

            local L = Instance.new("TextLabel")
            L.Position = UDim2.new(0, 12, 0, 4)
            L.Size = UDim2.new(1, -70, 0, 16)
            L.BackgroundTransparency = 1
            L.Text = name
            L.TextColor3 = NL.text
            L.TextSize = 13
            L.Font = Enum.Font.GothamMedium
            L.TextXAlignment = Enum.TextXAlignment.Left
            L.ZIndex = 6
            L.Parent = Row

            local VB = Instance.new("Frame")
            VB.AnchorPoint = Vector2.new(1, 0)
            VB.Position = UDim2.new(1, -10, 0, 4)
            VB.Size = UDim2.new(0, 48, 0, 16)
            VB.BackgroundColor3 = NL.row
            VB.BorderSizePixel = 0
            VB.ZIndex = 6
            VB.Parent = Row
            corner(VB, 4)

            local VT = Instance.new("TextLabel")
            VT.Size = UDim2.new(1, 0, 1, 0)
            VT.BackgroundTransparency = 1
            VT.Text = tostring(default)
            VT.TextSize = 11
            VT.Font = Enum.Font.GothamBold
            VT.ZIndex = 7
            VT.Parent = VB
            regAccent(VT, "TextColor3")

            local Track = Instance.new("Frame")
            Track.AnchorPoint = Vector2.new(0, 1)
            Track.Position = UDim2.new(0, 12, 1, -6)
            Track.Size = UDim2.new(1, -24, 0, 6)
            Track.BackgroundColor3 = NL.row
            Track.BorderSizePixel = 0
            Track.ZIndex = 5
            Track.Parent = Row
            corner(Track, 3)

            local Fill = Instance.new("Frame")
            Fill.Size = UDim2.new(math.clamp((default - min) / math.max(max - min, 1), 0, 1), 0, 1, 0)
            Fill.BorderSizePixel = 0
            Fill.ZIndex = 6
            Fill.Parent = Track
            corner(Fill, 3)
            regAccent(Fill, "BackgroundColor3")

            -- invisible button overlay so mobile touch drags work
            local Btn = Instance.new("TextButton")
            Btn.Size = UDim2.new(1, 0, 2, 0)
            Btn.Position = UDim2.new(0, 0, -0.5, 0)
            Btn.BackgroundTransparency = 1
            Btn.Text = ""
            Btn.AutoButtonColor = false
            Btn.ZIndex = 40
            Btn.Active = true
            Btn.Parent = Track

            local drag = false
            local function upd(inp)
                local pct = math.clamp((inp.Position.X - Track.AbsolutePosition.X)
                    / math.max(Track.AbsoluteSize.X, 1), 0, 1)
                local v = math.floor(min + (max - min) * pct + 0.5)
                VT.Text = tostring(v)
                Fill.Size = UDim2.new(pct, 0, 1, 0)
                cb(v)
            end
            Btn.InputBegan:Connect(function(inp)
                if inp.UserInputType == Enum.UserInputType.MouseButton1
                    or inp.UserInputType == Enum.UserInputType.Touch then
                    drag = true
                    Tab.ScrollingEnabled = false
                    upd(inp)
                end
            end)
            UIS.InputChanged:Connect(function(inp)
                if drag and (inp.UserInputType == Enum.UserInputType.MouseMovement
                    or inp.UserInputType == Enum.UserInputType.Touch) then upd(inp) end
            end)
            UIS.InputEnded:Connect(function(inp)
                if inp.UserInputType == Enum.UserInputType.MouseButton1
                    or inp.UserInputType == Enum.UserInputType.Touch then
                    if drag then
                        drag = false
                        Tab.ScrollingEnabled = true
                    end
                end
            end)
        end

        function sf:AddDropdown(name, data, default, cb)
            data = data or {}
            default = default or data[1]
            cb = cb or function() end
            local Row = Instance.new("Frame")
            Row.Size = UDim2.new(1, 0, 0, 32)
            Row.BackgroundTransparency = 1
            Row.ZIndex = 5
            Row.Parent = S

            local L = Instance.new("TextLabel")
            L.AnchorPoint = Vector2.new(0, 0.5)
            L.Position = UDim2.new(0, 12, 0.5, 0)
            L.Size = UDim2.new(0.5, 0, 0, 16)
            L.BackgroundTransparency = 1
            L.Text = name
            L.TextColor3 = NL.text
            L.TextSize = 13
            L.Font = Enum.Font.GothamMedium
            L.TextXAlignment = Enum.TextXAlignment.Left
            L.ZIndex = 6
            L.Parent = Row

            local TB = Instance.new("TextButton")
            TB.AnchorPoint = Vector2.new(1, 0.5)
            TB.Position = UDim2.new(1, -10, 0.5, 0)
            TB.Size = UDim2.new(0.46, 0, 0, 22)
            TB.BackgroundColor3 = NL.row
            TB.BorderSizePixel = 0
            TB.Text = tostring(default)
            TB.TextSize = 11
            TB.Font = Enum.Font.GothamBold
            TB.AutoButtonColor = false
            TB.ZIndex = 6
            TB.Parent = Row
            corner(TB, 4)
            regAccent(TB, "TextColor3")

            local List = Instance.new("Frame")
            List.AnchorPoint = Vector2.new(1, 0)
            List.Position = UDim2.new(1, 0, 1, 2)
            List.Size = UDim2.new(1, 0, 0, 0)
            List.BackgroundColor3 = NL.panel
            List.BorderSizePixel = 0
            List.ClipsDescendants = true
            List.Visible = false
            List.ZIndex = 20
            List.Parent = TB
            corner(List, 4); stroke(List, NL.stroke, 1, 0)

            local LL2 = Instance.new("UIListLayout", List)
            LL2.SortOrder = Enum.SortOrder.LayoutOrder

            for i, opt in ipairs(data) do
                local B = Instance.new("TextButton")
                B.Size = UDim2.new(1, 0, 0, 22)
                B.BackgroundTransparency = 1
                B.Text = tostring(opt)
                B.TextColor3 = NL.text
                B.TextSize = 11
                B.Font = Enum.Font.Gotham
                B.TextXAlignment = Enum.TextXAlignment.Left
                B.ZIndex = 21
                B.LayoutOrder = i
                B.Parent = List
                B.MouseButton1Click:Connect(function()
                    TB.Text = tostring(opt)
                    default = opt
                    cb(opt)
                    List.Visible = false
                    List.Size = UDim2.new(1, 0, 0, 0)
                end)
            end
            TB.MouseButton1Click:Connect(function()
                if List.Visible then
                    List.Visible = false; List.Size = UDim2.new(1, 0, 0, 0)
                else
                    List.Visible = true; List.Size = UDim2.new(1, 0, 0, 22 * #data)
                end
            end)
        end

        function sf:AddColorpicker(name, color, cb)
            cb = cb or function() end
            local Row = Instance.new("Frame")
            Row.Size = UDim2.new(1, 0, 0, 32)
            Row.BackgroundTransparency = 1
            Row.ZIndex = 5
            Row.Parent = S

            local L = Instance.new("TextLabel")
            L.AnchorPoint = Vector2.new(0, 0.5)
            L.Position = UDim2.new(0, 12, 0.5, 0)
            L.Size = UDim2.new(1, -60, 0, 16)
            L.BackgroundTransparency = 1
            L.Text = name
            L.TextColor3 = NL.text
            L.TextSize = 13
            L.Font = Enum.Font.GothamMedium
            L.TextXAlignment = Enum.TextXAlignment.Left
            L.ZIndex = 6
            L.Parent = Row

            local Sw = Instance.new("TextButton")
            Sw.AnchorPoint = Vector2.new(1, 0.5)
            Sw.Position = UDim2.new(1, -10, 0.5, 0)
            Sw.Size = UDim2.new(0, 30, 0, 18)
            Sw.BackgroundColor3 = color
            Sw.BorderSizePixel = 0
            Sw.Text = ""
            Sw.AutoButtonColor = false
            Sw.ZIndex = 6
            Sw.Parent = Row
            corner(Sw, 4); stroke(Sw, Color3.new(1, 1, 1), 1, 0.7)
            Sw.MouseButton1Click:Connect(function()
                cmOpen(color, function(c)
                    color = c
                    Sw.BackgroundColor3 = c
                    cb(c)
                end)
            end)
        end

        function sf:AddButton(name, cb)
            cb = cb or function() end
            local B = Instance.new("TextButton")
            B.Size = UDim2.new(1, 0, 0, 28)
            B.BorderSizePixel = 0
            B.Text = name or "Button"
            B.TextColor3 = Color3.new(1, 1, 1)
            B.TextSize = 12
            B.Font = Enum.Font.GothamBold
            B.AutoButtonColor = false
            B.ZIndex = 5
            B.Parent = S
            corner(B, 5)
            regAccent(B, "BackgroundColor3")
            B.MouseButton1Click:Connect(function() cb() end)
        end

        function sf:AddLabel(txt)
            local L = Instance.new("TextLabel")
            L.Size = UDim2.new(1, 0, 0, 20)
            L.BackgroundTransparency = 1
            L.Text = txt or "Label"
            L.TextColor3 = NL.dim
            L.TextSize = 11
            L.Font = Enum.Font.Gotham
            L.TextXAlignment = Enum.TextXAlignment.Left
            L.Parent = S
        end

        return sf
    end
    return TabF
end

-- ==========================================
-- FOV CIRCLES (v76 style Frames + no input blocking)
-- ==========================================
local function makeFOVCircle(radiusKey, colorKey, showKey, offsetKey, enabledCheck)
    local circle = Instance.new("Frame")
    circle.AnchorPoint = Vector2.new(0.5, 0.5)
    circle.BackgroundTransparency = 1
    circle.BorderSizePixel = 0
    circle.Active = false
    circle.ZIndex = 20
    circle.Parent = ScreenGui
    corner(circle, 9999)
    local strokeObj = Instance.new("UIStroke", circle)
    strokeObj.Thickness = 2
    strokeObj.Transparency = 0.2

    local function refresh()
        local c = workspace.CurrentCamera
        if c and c:IsA("Camera") then
            local offset = Config[offsetKey]
            circle.Position = UDim2.new(0.5, offset.X, 0.5, offset.Y)
            local r = Config[radiusKey]
            circle.Size = UDim2.new(0, r * 2, 0, r * 2)
        end
        strokeObj.Color = Config[colorKey]
        circle.Visible = enabledCheck() and Config[showKey]
    end
    refresh()
    return refresh
end

local refreshAimbotFOV = makeFOVCircle("AimbotFOV", "AimbotFOVColor", "AimbotShowFOV",
    "AimbotFOVOffset", function() return Config.Aimbot end)
local refreshSilentFOV = makeFOVCircle("SilentFOV", "SilentFOVColor", "SilentShowFOV",
    "SilentFOVOffset", function() return Config.SilentAim end)

-- Status labels
local function makeStatusLabel()
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(0, 240, 0, 18)
    lbl.AnchorPoint = Vector2.new(0.5, 1)
    lbl.BackgroundTransparency = 1
    lbl.TextColor3 = Color3.fromRGB(200, 220, 255)
    lbl.TextSize = 12
    lbl.Font = Enum.Font.GothamBold
    lbl.TextStrokeTransparency = 0.3
    lbl.TextStrokeColor3 = Color3.new(0, 0, 0)
    lbl.Visible = false
    lbl.ZIndex = 30
    lbl.Parent = ScreenGui
    return lbl
end
local aimbotStatus = makeStatusLabel()
local silentStatus = makeStatusLabel()
_G.SpectreStatus = { aimbot = "No target", silent = "No target" }

-- Global FOV drag detection: only when clicking near the ring edge!
local fovDrag = nil
local lastTouchPos = nil
UIS.InputBegan:Connect(function(inp, gp)
    if gp or not Config.FOVMoveable then return end
    if inp.UserInputType ~= Enum.UserInputType.Touch
        and inp.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
    local c = workspace.CurrentCamera
    if not c or not c:IsA("Camera") then return end
    local center = c.ViewportSize / 2
    local p = Vector2.new(inp.Position.X, inp.Position.Y)
    local function nearRing(offset, radius)
        local ringCenter = center + offset
        local dist = (p - ringCenter).Magnitude
        return math.abs(dist - radius) <= 28
    end
    if Config.Aimbot and Config.AimbotShowFOV and nearRing(Config.AimbotFOVOffset, Config.AimbotFOV) then
        fovDrag = "Aimbot"
        lastTouchPos = p
        return
    end
    if Config.SilentAim and Config.SilentShowFOV and nearRing(Config.SilentFOVOffset, Config.SilentFOV) then
        fovDrag = "Silent"
        lastTouchPos = p
    end
end)
UIS.InputChanged:Connect(function(inp)
    if not fovDrag then return end
    local delta
    if inp.UserInputType == Enum.UserInputType.MouseMovement then
        delta = inp.Delta
    elseif inp.UserInputType == Enum.UserInputType.Touch then
        local cur = Vector2.new(inp.Position.X, inp.Position.Y)
        if lastTouchPos then delta = cur - lastTouchPos end
        lastTouchPos = cur
    end
    if delta and (delta.X ~= 0 or delta.Y ~= 0) then
        local dv = Vector2.new(delta.X, delta.Y)
        if fovDrag == "Aimbot" then
            Config.AimbotFOVOffset = Config.AimbotFOVOffset + dv
        else
            Config.SilentFOVOffset = Config.SilentFOVOffset + dv
        end
    end
end)
UIS.InputEnded:Connect(function(inp)
    if inp.UserInputType == Enum.UserInputType.Touch
        or inp.UserInputType == Enum.UserInputType.MouseButton1 then
        fovDrag = nil
        lastTouchPos = nil
    end
end)

RunService:BindToRenderStep("SpectreFOV", 999, function()
    refreshAimbotFOV()
    refreshSilentFOV()

    local st = _G.SpectreStatus
    if Config.AimbotFollowTarget and Config.Aimbot then
        aimbotStatus.Text = st.aimbot
        aimbotStatus.TextColor3 = Config.AimbotFOVColor
        aimbotStatus.Visible = Config.AimbotShowFOV
    else
        aimbotStatus.Visible = false
    end
    aimbotStatus.Position = UDim2.new(0.5, Config.AimbotFOVOffset.X,
        0.5, Config.AimbotFOVOffset.Y - Config.AimbotFOV - 6)

    if Config.SilentFollowTarget and Config.SilentAim then
        silentStatus.Text = st.silent
        silentStatus.TextColor3 = Config.SilentFOVColor
        silentStatus.Visible = Config.SilentShowFOV
    else
        silentStatus.Visible = false
    end
    silentStatus.Position = UDim2.new(0.5, Config.SilentFOVOffset.X,
        0.5, Config.SilentFOVOffset.Y - Config.SilentFOV - 6)
end)

-- ==========================================
-- CONFIG PERSISTENCE
-- ==========================================
local function serVal(v)
    local t = typeof(v)
    if t == "Color3" then return { __t = "C3", r = v.R, g = v.G, b = v.B }
    elseif t == "Vector2" then return { __t = "V2", x = v.X, y = v.Y }
    else return v end
end
local function deserVal(v)
    if type(v) == "table" and v.__t == "C3" then return Color3.new(v.r, v.g, v.b)
    elseif type(v) == "table" and v.__t == "V2" then return Vector2.new(v.x, v.y)
    else return v end
end
local function saveCfg()
    if not writefile then return end
    local out = {}
    for k, v in pairs(Config) do out[k] = serVal(v) end
    pcall(function() writefile(CONFIG_FILE, HS:JSONEncode(out)) end)
end
local function loadCfg()
    if not isfile or not readfile then return false end
    if not isfile(CONFIG_FILE) then return false end
    local ok, data = pcall(function() return HS:JSONDecode(readfile(CONFIG_FILE)) end)
    if not ok or type(data) ~= "table" then return false end
    for k, v in pairs(data) do
        if Config[k] ~= nil then
            local ok2, val = pcall(deserVal, v)
            if ok2 then Config[k] = val end
        end
    end
    return true
end
local function resetCfg()
    for k, v in pairs(DEFAULT_CONFIG) do
        if typeof(v) == "Color3" then Config[k] = Color3.new(v.R, v.G, v.B)
        elseif typeof(v) == "Vector2" then Config[k] = Vector2.new(v.X, v.Y)
        else Config[k] = v end
    end
end

if loadCfg() then
    NL.accent = Config.AccentColor
    refreshAccent(Config.AccentColor)
    UIScale.Scale = Config.UIScale
    applyOpacity(Config.UIOpacity)
end

-- ==========================================
-- BUILD TABS
-- ==========================================
local CombatTab = WindowFunctions:AddTab("Combat")
local CL = CombatTab:AddSection("Aimbot", "left")
local CR = CombatTab:AddSection("Silent Aim", "right")
local AL = CombatTab:AddSection("Auto-Shoot", "left")
local TR = CombatTab:AddSection("Triggerbot", "right")

CL:AddToggle("Enable Aimbot", Config.Aimbot, function(v) Config.Aimbot = v end)
CL:AddToggle("Always Aim", Config.AlwaysAim, function(v) Config.AlwaysAim = v end)
CL:AddToggle("Wall Check", Config.WallCheck, function(v) Config.WallCheck = v end)
CL:AddToggle("Team Check", Config.TeamCheck, function(v) Config.TeamCheck = v end)
CL:AddDropdown("Aim Part", { "Head", "Torso", "Root" }, Config.AimPart, function(v) Config.AimPart = v end)
CL:AddDropdown("Priority", { "Crosshair", "Distance" }, Config.AimPriority, function(v) Config.AimPriority = v end)
CL:AddSlider("FOV Radius", 20, 800, Config.AimbotFOV, function(v) Config.AimbotFOV = v end)
CL:AddSlider("Smoothness %", 1, 100, Config.Smoothness, function(v) Config.Smoothness = v end)
CL:AddToggle("Show Aimbot FOV", Config.AimbotShowFOV, function(v) Config.AimbotShowFOV = v end)
CL:AddColorpicker("Aimbot FOV Color", Config.AimbotFOVColor, function(v) Config.AimbotFOVColor = v end)
CL:AddToggle("Move FOV Circles", Config.FOVMoveable, function(v) Config.FOVMoveable = v end)
CL:AddToggle("Aimbot FOV Follows Target", Config.AimbotFollowTarget, function(v) Config.AimbotFollowTarget = v end)

CR:AddToggle("Enable Silent Aim", Config.SilentAim, function(v) Config.SilentAim = v end)
CR:AddSlider("Silent FOV", 5, 800, Config.SilentFOV, function(v) Config.SilentFOV = v end)
CR:AddToggle("Silent Wall Check", Config.SilentWallCheck, function(v) Config.SilentWallCheck = v end)
CR:AddToggle("Silent Team Check", Config.SilentTeamCheck, function(v) Config.SilentTeamCheck = v end)
CR:AddToggle("Show Silent FOV", Config.SilentShowFOV, function(v) Config.SilentShowFOV = v end)
CR:AddColorpicker("Silent FOV Color", Config.SilentFOVColor, function(v) Config.SilentFOVColor = v end)
CR:AddToggle("Silent FOV Follows Target", Config.SilentFollowTarget, function(v) Config.SilentFollowTarget = v end)

AL:AddToggle("Auto Shoot", Config.AutoShoot, function(v) Config.AutoShoot = v end)
AL:AddDropdown("Auto Method",
    { "remote", "auto", "tool", "firebutton", "virtualuser", "vim" },
    Config.AutoShootMethod, function(v) Config.AutoShootMethod = v end)

TR:AddToggle("Enable Triggerbot", Config.Triggerbot, function(v) Config.Triggerbot = v end)
TR:AddDropdown("Mode", { "Hold", "Tap" }, Config.TriggerMode, function(v) Config.TriggerMode = v end)
TR:AddDropdown("Target Part", { "Head", "Torso", "Nearest" }, Config.TriggerPart, function(v) Config.TriggerPart = v end)
TR:AddSlider("Activation FOV", 2, 80, Config.TriggerFOV, function(v) Config.TriggerFOV = v end)
TR:AddSlider("Reaction min ms", 0, 400, Config.TriggerDelayMin, function(v) Config.TriggerDelayMin = v end)
TR:AddSlider("Reaction max ms", 0, 400, Config.TriggerDelayMax, function(v) Config.TriggerDelayMax = v end)
TR:AddSlider("Tap Cooldown ms", 30, 1000, Config.TriggerTapCooldown, function(v) Config.TriggerTapCooldown = v end)

local VisualTab = WindowFunctions:AddTab("Visual")
local VL = VisualTab:AddSection("ESP", "left")
local VR = VisualTab:AddSection("Chams + Sound", "right")
local EL = VisualTab:AddSection("Extras ESP", "left")
local ER = VisualTab:AddSection("Sound ESP", "right")

VL:AddToggle("ESP Boxes", Config.ESP, function(v) Config.ESP = v end)
VL:AddToggle("Show Name", Config.ESPName, function(v) Config.ESPName = v end)
VL:AddToggle("Show Distance", Config.ESPDistance, function(v) Config.ESPDistance = v end)
VL:AddToggle("Show Health", Config.ESPHealth, function(v) Config.ESPHealth = v end)
VL:AddToggle("Show Weapon", Config.ESPWeapon, function(v) Config.ESPWeapon = v end)
VL:AddDropdown("Box Style", { "Full", "Corner" }, Config.BoxStyle, function(v) Config.BoxStyle = v end)
VL:AddToggle("ESP Tracers", Config.ESPTracers, function(v) Config.ESPTracers = v end)
VL:AddToggle("Show Teammates", Config.ShowAllies, function(v) Config.ShowAllies = v end)
VL:AddToggle("Prox Warnings", Config.Warnings, function(v) Config.Warnings = v end)
VL:AddSlider("Prox Dist", 10, 500, Config.ProximityDist, function(v) Config.ProximityDist = v end)
VL:AddSlider("Max Dist", 10, 500, Config.ESPMaxDist, function(v) Config.ESPMaxDist = v end)
VL:AddColorpicker("ESP Color", Config.ESPColor, function(v) Config.ESPColor = v end)
VL:AddColorpicker("Ally Color", Config.AllyColor, function(v) Config.AllyColor = v end)

VR:AddToggle("Chams", Config.Chams, function(v) Config.Chams = v end)
VR:AddSlider("Chams Opacity %", 0, 100, math.floor(Config.ChamsTransparency * 100),
    function(v) Config.ChamsTransparency = v / 100 end)
VR:AddColorpicker("Chams Color", Config.ChamsColor, function(v) Config.ChamsColor = v end)
VR:AddToggle("Bullet Tracers", Config.BulletTracers, function(v) Config.BulletTracers = v end)
VR:AddColorpicker("Tracer Color", Config.BulletTracerColor, function(v) Config.BulletTracerColor = v end)

EL:AddToggle("Skeleton", Config.Skeleton, function(v) Config.Skeleton = v end)
EL:AddColorpicker("Skeleton Color", Config.SkeletonColor, function(v) Config.SkeletonColor = v end)
EL:AddSlider("Skeleton Thick", 1, 4, Config.SkeletonThickness, function(v) Config.SkeletonThickness = v end)
EL:AddToggle("Off-screen Arrows", Config.OffscreenArrows, function(v) Config.OffscreenArrows = v end)
EL:AddColorpicker("Arrow Color", Config.ArrowColor, function(v) Config.ArrowColor = v end)
EL:AddToggle("Last Known Location", Config.LKL, function(v) Config.LKL = v end)
EL:AddColorpicker("LKL Color", Config.LKLColor, function(v) Config.LKLColor = v end)
EL:AddSlider("LKL Duration s", 1, 10, Config.LKLDuration, function(v) Config.LKLDuration = v end)

ER:AddToggle("Sound ESP", Config.SoundESP, function(v) Config.SoundESP = v end)
ER:AddColorpicker("Sound Color", Config.SoundColor, function(v) Config.SoundColor = v end)
ER:AddSlider("Sound Duration s", 1, 10, math.floor(Config.SoundDuration), function(v) Config.SoundDuration = v end)
ER:AddToggle("Include Fog-Muted", Config.SoundThroughFog, function(v) Config.SoundThroughFog = v end)

local MiscTab = WindowFunctions:AddTab("Misc")
local ML = MiscTab:AddSection("Mode", "left")
local MR = MiscTab:AddSection("Session", "right")
local LLT = MiscTab:AddSection("Lighting", "left")
local VMR = MiscTab:AddSection("Viewmodel", "right")

ML:AddToggle("Strict Ranked ESP", Config.ModeStrict, function(v) Config.ModeStrict = v end)
ML:AddToggle("Device Spoofer", Config.DeviceSpoof, function(v) Config.DeviceSpoof = v end)
ML:AddDropdown("Device", { "PC", "Mobile", "Console" }, Config.Device, function(v) Config.Device = v end)
ML:AddToggle("Clear Fog / Tint", Config.ClearTint, function(v) Config.ClearTint = v end)
ML:AddToggle("No Recoil", Config.NoRecoil, function(v) Config.NoRecoil = v end)
MR:AddToggle("Anti-AFK", Config.AntiAFK, function(v) Config.AntiAFK = v end)

LLT:AddToggle("Fullbright", Config.Fullbright, function(v) Config.Fullbright = v end)
LLT:AddToggle("No Shadows", Config.NoShadows, function(v) Config.NoShadows = v end)
LLT:AddToggle("No Fog", Config.NoFog, function(v) Config.NoFog = v end)
LLT:AddToggle("No Textures", Config.NoTextures, function(v) Config.NoTextures = v end)
LLT:AddToggle("No Walk Anim", Config.NoWalkAnim, function(v) Config.NoWalkAnim = v end)

VMR:AddToggle("Viewmodel Neon", Config.VMNeon, function(v) Config.VMNeon = v end)
VMR:AddColorpicker("VM Neon Color", Config.VMNeonColor, function(v) Config.VMNeonColor = v end)
VMR:AddToggle("Viewmodel Offset", Config.VMOffset, function(v) Config.VMOffset = v end)
VMR:AddSlider("Offset X", -1, 1, Config.VMOffX, function(v) Config.VMOffX = v end)
VMR:AddSlider("Offset Y", -1, 1, Config.VMOffY, function(v) Config.VMOffY = v end)
VMR:AddSlider("Offset Z", -1, 1, Config.VMOffZ, function(v) Config.VMOffZ = v end)

local SKT = WindowFunctions:AddTab("Skins")
local SKL = SKT:AddSection("Skin Changer", "left")
SKL:AddToggle("Enable Skin Changer", Config.SkinChanger, function(v) Config.SkinChanger = v end)
SKL:AddDropdown("Weapon",
    { "Auto", "M590A1", "AK12", "C9VIPER", "MP7", "R4C", "F2", "KRV12", "P57", "P12", "SHIELD", "SMG12", "M4" },
    Config.SkinWeaponSel, function(v) Config.SkinWeaponSel = v end)
do
    local names = { "None" }
    local WS = game:GetService("ReplicatedStorage"):FindFirstChild("Lobby")
    if WS then
        local ok, mod = pcall(function()
            local m = WS:FindFirstChild("WeaponSkins")
            return m and require(m)
        end)
        if ok and type(mod) == "table" then
            for _, s in pairs(mod) do
                if type(s) == "table" and type(s.Id) == "string" then
                    table.insert(names, s.Id)
                end
            end
        end
    end
    SKL:AddDropdown("Skin", names, Config.SkinSel or "None", function(v)
        Config.SkinSel = (v and v ~= "None") and v or nil
    end)
end

local UT = WindowFunctions:AddTab("UI")
local UL = UT:AddSection("Customization", "left")
local UR = UT:AddSection("Colors", "right")
UL:AddSlider("UI Scale %", 60, 140, math.floor(Config.UIScale * 100), function(v)
    Config.UIScale = v / 100
    UIScale.Scale = Config.UIScale
end)
UL:AddSlider("UI Opacity %", 20, 100, math.floor(Config.UIOpacity * 100), function(v)
    Config.UIOpacity = v / 100
    applyOpacity(Config.UIOpacity)
end)
UR:AddColorpicker("Accent Color", Config.AccentColor, function(v)
    Config.AccentColor = v
    refreshAccent(v)
end)

local CFT = WindowFunctions:AddTab("Configs")
local CFL = CFT:AddSection("Save / Load", "left")
local CFR = CFT:AddSection("Info", "right")
CFL:AddButton("Save Config", function() saveCfg() end)
CFL:AddButton("Load Config", function()
    if loadCfg() then
        NL.accent = Config.AccentColor
        refreshAccent(Config.AccentColor)
        UIScale.Scale = Config.UIScale
        applyOpacity(Config.UIOpacity)
    end
end)
CFL:AddButton("Reset Defaults", function()
    resetCfg()
    NL.accent = Config.AccentColor
    refreshAccent(Config.AccentColor)
    UIScale.Scale = Config.UIScale
    applyOpacity(Config.UIOpacity)
end)
CFR:AddLabel("File: " .. CONFIG_FILE)
CFR:AddLabel("Auto-loads on start.")

_G.SpectreUI = {
    setVisible = setVisible,
    frame = Frame,
    screenGui = ScreenGui,
    refreshAccent = refreshAccent,
    applyOpacity = applyOpacity,
    UIScale = UIScale,
    mode = MODE,
}

print("[SpectreUI] loaded. mode=" .. MODE .. " parent=" .. tostring(ScreenGui.Parent))