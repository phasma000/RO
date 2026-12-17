    if inp.KeyCode == Enum.KeyCode.Escape then
        setVisible(not Frame.Visible)
    elseif inp.KeyCode == Enum.KeyCode.ButtonB and isGamepad then
        setVisible(not Frame.Visible)
    end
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

-- TAB SYSTEM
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
    table.insert(Tabs, {Tab, tabcall})

    clickOver(Btn).MouseButton1Click:Connect(function()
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
            clickOver(Row).MouseButton1Click:Connect(function()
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

            local drag = false
            local function upd(inp)
                local pct = math.clamp((inp.Position.X - Track.AbsolutePosition.X)
                    / math.max(Track.AbsoluteSize.X, 1), 0, 1)
                local v = math.floor(min + (max - min) * pct + 0.5)
                VT.Text = tostring(v)
                Fill.Size = UDim2.new(pct, 0, 1, 0)
                cb(v)
            end
            Track.InputBegan:Connect(function(inp)
                if inp.UserInputType == Enum.UserInputType.MouseButton1
                    or inp.UserInputType == Enum.UserInputType.Touch then
                    drag = true; upd(inp)
                end
            end)
            UIS.InputChanged:Connect(function(inp)
                if drag and (inp.UserInputType == Enum.UserInputType.MouseMovement
                    or inp.UserInputType == Enum.UserInputType.Touch) then upd(inp) end
            end)
            UIS.InputEnded:Connect(function(inp)
                if inp.UserInputType == Enum.UserInputType.MouseButton1
                    or inp.UserInputType == Enum.UserInputType.Touch then drag = false end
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

-- FOV CIRCLES
local function makeFOV(radiusKey, colorKey, showKey, offsetKey, enabledChk)
    local circle = Instance.new("Frame")
    circle.AnchorPoint = Vector2.new(0.5, 0.5)
    circle.BackgroundTransparency = 1
    circle.BorderSizePixel = 0
    circle.ZIndex = 20
    circle.Parent = ScreenGui
    corner(circle, 9999)
    local st = Instance.new("UIStroke", circle)
    st.Thickness = 2
    st.Transparency = 0.2

    local hit = Instance.new("TextButton")
    hit.Size = UDim2.new(1, 0, 1, 0)
    hit.BackgroundTransparency = 1
    hit.Text = ""
    hit.TextTransparency = 1
    hit.ZIndex = 21
    hit.AutoButtonColor = false
    hit.Parent = circle
    corner(hit, 9999)

    local function refresh()
        local off = Config[offsetKey]
        circle.Position = UDim2.new(0.5, off.X, 0.5, off.Y)
        local r = Config[radiusKey]
        circle.Size = UDim2.new(0, r * 2, 0, r * 2)
        st.Color = Config[colorKey]
        circle.Visible = enabledChk() and Config[showKey]
    end

    local drag, lastT = false, nil
    hit.InputBegan:Connect(function(inp)
        if not Config.FOVMoveable then return end
        if inp.UserInputType == Enum.UserInputType.MouseButton1
            or inp.UserInputType == Enum.UserInputType.Touch then
            drag = true
            if inp.UserInputType == Enum.UserInputType.Touch then lastT = inp.Position end
            inp.Changed:Connect(function()
                if inp.UserInputState == Enum.UserInputState.End then
                    drag = false; lastT = nil
                end
            end)
        end
    end)
    UIS.InputChanged:Connect(function(inp)
        if not drag then return end
        if inp.UserInputType == Enum.UserInputType.MouseMovement then
            local d = inp.Delta
            if d.X ~= 0 or d.Y ~= 0 then
                Config[offsetKey] = Config[offsetKey] + Vector2.new(d.X, d.Y)
            end
        elseif inp.UserInputType == Enum.UserInputType.Touch then
            if lastT then
                local d = inp.Position - lastT
                Config[offsetKey] = Config[offsetKey] + Vector2.new(d.X, d.Y)
            end
            lastT = inp.Position
        end
    end)
    return refresh
end

local refreshAF = makeFOV("AimbotFOV", "AimbotFOVColor", "AimbotShowFOV",
    "AimbotFOVOffset", function() return Config.Aimbot end)
local refreshSF = makeFOV("SilentFOV", "SilentFOVColor", "SilentShowFOV",
    "SilentFOVOffset", function() return Config.SilentAim end)

local function makeStatus()
    local l = Instance.new("TextLabel")
    l.Size = UDim2.new(0, 240, 0, 18)
    l.AnchorPoint = Vector2.new(0.5, 1)
    l.BackgroundTransparency = 1
    l.TextColor3 = Color3.fromRGB(200, 220, 255)
    l.TextSize = 12
    l.Font = Enum.Font.GothamBold
    l.TextStrokeTransparency = 0.3
    l.TextStrokeColor3 = Color3.new(0, 0, 0)
    l.Visible = false
    l.ZIndex = 30
    l.Parent = ScreenGui
    return l
end
local aimStat = makeStatus()
local silStat = makeStatus()

_G.SpectreStatus = {aimbot = "No target", silent = "No target"}

RunService:BindToRenderStep("SpectreFOV", 999, function()
    refreshAF()
    refreshSF()

    local st = _G.SpectreStatus
    if Config.AimbotFollowTarget then
        aimStat.Text = st.aimbot
        aimStat.TextColor3 = Config.AimbotFOVColor
        aimStat.Visible = Config.AimbotShowFOV and Config.Aimbot
    else
        aimStat.Visible = false
    end
    aimStat.Position = UDim2.new(0.5, Config.AimbotFOVOffset.X,
        0.5, Config.AimbotFOVOffset.Y - Config.AimbotFOV - 6)

    if Config.SilentFollowTarget then
        silStat.Text = st.silent
        silStat.TextColor3 = Config.SilentFOVColor
        silStat.Visible = Config.SilentShowFOV and Config.SilentAim
    else
        silStat.Visible = false
    end
    silStat.Position = UDim2.new(0.5, Config.SilentFOVOffset.X,
        0.5, Config.SilentFOVOffset.Y - Config.SilentFOV - 6)
end)

-- CONFIG SAVE / LOAD
local function serV(v)
    local t = typeof(v)
    if t == "Color3" then return {__t = "C3", r = v.R, g = v.G, b = v.B}
    elseif t == "Vector2" then return {__t = "V2", x = v.X, y = v.Y}
    else return v end
end
local function deserV(v)
    if type(v) == "table" and v.__t == "C3" then return Color3.new(v.r, v.g, v.b)
    elseif type(v) == "table" and v.__t == "V2" then return Vector2.new(v.x, v.y)
    else return v end
end
local function saveCfg()
    if not writefile then return end
    local out = {}
    for k, v in pairs(Config) do out[k] = serV(v) end
    pcall(function() writefile(CONFIG_FILE, HS:JSONEncode(out)) end)
end
local function loadCfg()
    if not isfile or not readfile then return false end
    if not isfile(CONFIG_FILE) then return false end
    local ok, data = pcall(function() return HS:JSONDecode(readfile(CONFIG_FILE)) end)
    if not ok or type(data) ~= "table" then return false end
    for k, v in pairs(data) do
        if Config[k] ~= nil then
            local ok2, val = pcall(deserV, v)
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

-- BUILD TABS
local CT = WindowFunctions:AddTab("Combat")
local CL = CT:AddSection("Aimbot", "left")
local CR = CT:AddSection("Silent Aim", "right")
local AL = CT:AddSection("Auto-Shoot", "left")
local TR = CT:AddSection("Triggerbot", "right")

CL:AddToggle("Enable Aimbot", Config.Aimbot, function(v) Config.Aimbot = v end)
CL:AddToggle("Always Aim", Config.AlwaysAim, function(v) Config.AlwaysAim = v end)
CL:AddToggle("Wall Check", Config.WallCheck, function(v) Config.WallCheck = v end)
CL:AddToggle("Team Check", Config.TeamCheck, function(v) Config.TeamCheck = v end)
CL:AddDropdown("Aim Part", {"Head", "Torso", "Root"}, Config.AimPart, function(v) Config.AimPart = v end)
CL:AddDropdown("Priority", {"Crosshair", "Distance"}, Config.AimPriority, function(v) Config.AimPriority = v end)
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
AL:AddDropdown("Auto Method", {"remote", "auto", "tool", "firebutton", "virtualuser", "vim"},
    Config.AutoShootMethod, function(v) Config.AutoShootMethod = v end)

TR:AddToggle("Enable Triggerbot", Config.Triggerbot, function(v) Config.Triggerbot = v end)
TR:AddDropdown("Mode", {"Hold", "Tap"}, Config.TriggerMode, function(v) Config.TriggerMode = v end)
TR:AddDropdown("Target Part", {"Head", "Torso", "Nearest"}, Config.TriggerPart, function(v) Config.TriggerPart = v end)
TR:AddSlider("Activation FOV", 2, 80, Config.TriggerFOV, function(v) Config.TriggerFOV = v end)
TR:AddSlider("Reaction min ms", 0, 400, Config.TriggerDelayMin, function(v) Config.TriggerDelayMin = v end)
TR:AddSlider("Reaction max ms", 0, 400, Config.TriggerDelayMax, function(v) Config.TriggerDelayMax = v end)
TR:AddSlider("Tap Cooldown ms", 30, 1000, Config.TriggerTapCooldown, function(v) Config.TriggerTapCooldown = v end)

local VT = WindowFunctions:AddTab("Visual")
local VL = VT:AddSection("ESP", "left")
local VR = VT:AddSection("Chams + Tracers", "right")
local EL = VT:AddSection("Extras", "left")
local ER = VT:AddSection("Sound ESP", "right")

VL:AddToggle("ESP Boxes", Config.ESP, function(v) Config.ESP = v end)
VL:AddToggle("Show Name", Config.ESPName, function(v) Config.ESPName = v end)
VL:AddToggle("Show Distance", Config.ESPDistance, function(v) Config.ESPDistance = v end)
VL:AddToggle("Show Health", Config.ESPHealth, function(v) Config.ESPHealth = v end)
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
ER:AddSlider("Sound Duration s", 1, 10, Config.SoundDuration, function(v) Config.SoundDuration = v end)
ER:AddToggle("Include Fog-Muted", Config.SoundThroughFog, function(v) Config.SoundThroughFog = v end)

local MT = WindowFunctions:AddTab("Misc")
local ML = MT:AddSection("Mode", "left")
local MR = MT:AddSection("Session", "right")
local LLT = MT:AddSection("Lighting", "left")
local VMR = MT:AddSection("Viewmodel", "right")

ML:AddToggle("Strict Ranked ESP", Config.ModeStrict, function(v) Config.ModeStrict = v end)
ML:AddToggle("Device Spoofer", Config.DeviceSpoof, function(v) Config.DeviceSpoof = v end)
ML:AddDropdown("Device", {"PC", "Mobile", "Console"}, Config.Device, function(v) Config.Device = v end)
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
SKL:AddDropdown("Weapon", {"Auto", "M590A1", "AK12", "C9VIPER", "MP7", "R4C", "F2", "KRV12", "P57", "P12", "SHIELD", "SMG12", "M4"},
    Config.SkinWeaponSel, function(v) Config.SkinWeaponSel = v end)
do
    local names = {"None"}
    local WS = ReplicatedStorage:FindFirstChild("Lobby")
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

-- EXPORT GLOBALS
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