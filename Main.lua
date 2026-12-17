--[[ SpectreHub main — loads UI from GitHub, runs all features ]]
print("[SpectreMain] starting")

local UI_URL = "https://raw.githubusercontent.com/phasma000/RO/refs/heads/main/ui.lua"

local ok, err = pcall(function()
    loadstring(game:HttpGet(UI_URL))()
end)
if not ok then
    warn("[SpectreMain] UI load failed: " .. tostring(err))
    return
end

task.wait(0.3)

local Config = _G.SpectreConfig
if not Config then
    warn("[SpectreMain] _G.SpectreConfig not set by UI. Abort.")
    return
end
print("[SpectreMain] UI loaded, Config ready")

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local RS = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local VU = game:GetService("VirtualUser")
local CS = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local HS = game:GetService("HttpService")
local LP = Players.LocalPlayer
local CG = game:FindFirstChild("CoreGui") or LP:WaitForChild("PlayerGui")

local CF = RS:FindFirstChild("Combat")
local BodyIndex, Rules
pcall(function() BodyIndex = require(CF:WaitForChild("BodyIndex", 2)) end)
pcall(function() Rules = require(CF:WaitForChild("Rules", 2)) end)

local isTouch = UIS.TouchEnabled
local isGamepad = UIS.GamepadEnabled
local MODE = (_G.SpectreUI and _G.SpectreUI.mode) or "FFA"
local function isRanked() return MODE == "Ranked" end

-- TEAM
local teamCache = {}
local function getTeamSet(side)
    if side ~= 1 and side ~= 2 then return nil end
    local c = teamCache[side]
    local raw = workspace:GetAttribute("OV_T" .. side)
    if c and c.raw == raw then return c.set end
    local set = nil
    if type(raw) == "string" then
        local ok, arr = pcall(HS.JSONDecode, HS, raw)
        if ok and type(arr) == "table" then
            set = {}
            for k, v in pairs(arr) do
                local n = tonumber(k) or (type(v) == "number" and v or tonumber(v))
                if n then set[n] = true end
            end
        end
    end
    teamCache[side] = {raw = raw, set = set}
    return set
end
local function getMySide()
    local s = LP:GetAttribute("OVSide")
    if s == 1 or s == 2 then return s end
    if s == "1" then return 1 end
    if s == "2" then return 2 end
    for side = 1, 2 do
        local set = getTeamSet(side)
        if set and set[LP.UserId] then return side end
    end
    return nil
end
local function isTeammate(player)
    if not player or player == LP then return false end
    local mySide = getMySide()
    if mySide then
        local set = getTeamSet(mySide)
        return set and set[player.UserId] == true or false
    end
    local a = LP:GetAttribute("TeamId")
    local b = player:GetAttribute("TeamId")
    return a and b and a == b
end

local SoftMaterials = {
    [Enum.Material.Wood] = true, [Enum.Material.WoodPlanks] = true,
    [Enum.Material.Plaster] = true, [Enum.Material.Cardboard] = true,
    [Enum.Material.Fabric] = true, [Enum.Material.Carpet] = true,
    [Enum.Material.Leather] = true, [Enum.Material.Glass] = true,
}

local function getCam()
    local c = workspace.CurrentCamera
    if c and c:IsA("Camera") then return c end
    return nil
end

local function getRealHead(model)
    if not model then return nil end
    if Rules and Rules.Head then
        local ok, h = pcall(Rules.Head, model)
        if ok and h and h:IsA("BasePart") then return h end
    end
    local hn = model:GetAttribute("HN")
    if hn then
        local h = model:FindFirstChild(hn, true)
        if h and h:IsA("BasePart") then return h end
    end
    return model:FindFirstChild("Head")
end

local function getMaxHealth(hum)
    if not hum then return 100 end
    if Rules and Rules.HealthFor then
        local ok, hp = pcall(Rules.HealthFor, hum)
        if ok and type(hp) == "number" and hp > 0 then return hp end
    end
    return math.max(hum.MaxHealth, 1)
end

local useBI = false
local function getBodyFolder()
    if BodyIndex and BodyIndex.folder then
        local ok, f = pcall(BodyIndex.folder)
        if ok and f and f.Parent then useBI = true; return f end
    end
    useBI = false
    return nil
end

local function canonical_uid(model)
    if BodyIndex and BodyIndex.idOf then
        local ok, id = pcall(BodyIndex.idOf, model)
        if ok and type(id) == "number" and id > 0 then return id end
    end
    local a = model:GetAttribute("UserId")
    return type(a) == "number" and a or nil
end

local function bodyOwnerOf(model)
    if useBI and BodyIndex and BodyIndex.ownerOf then
        local ok, o = pcall(BodyIndex.ownerOf, model)
        if ok and o then return o end
    end
    local uid = canonical_uid(model)
    if uid then return Players:GetPlayerByUserId(uid) end
    return nil
end

local function hasLOS(cam, pos, model)
    local origin = cam.CFrame.Position
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.RespectCanCollide = true
    local ignore = {cam}
    if LP.Character then table.insert(ignore, LP.Character) end
    for _ = 1, 8 do
        params.FilterDescendantsInstances = ignore
        local hit = workspace:Raycast(origin, pos - origin, params)
        if not hit then return true end
        local inst = hit.Instance
        if model and inst:IsDescendantOf(model) then return true end
        if SoftMaterials[inst.Material] then table.insert(ignore, inst) else return false end
    end
    return false
end

local function is_finite(v)
    return v.X == v.X and v.Y == v.Y and v.Z == v.Z
        and math.abs(v.X) < 1e6 and math.abs(v.Y) < 1e6 and math.abs(v.Z) < 1e6
end

-- TRACKED MODELS
local trackedModels = {}
for _, m in ipairs(CS:GetTagged("Animated3P")) do
    if m:IsA("Model") then trackedModels[m] = true end
end
CS:GetInstanceAddedSignal("Animated3P"):Connect(function(m)
    if m:IsA("Model") then trackedModels[m] = true end
end)
CS:GetInstanceRemovedSignal("Animated3P"):Connect(function(m) trackedModels[m] = nil end)

local function getModelForUser(uid)
    local folder = getBodyFolder()
    if folder then
        for _, m in ipairs(folder:GetChildren()) do
            if m:IsA("Model") then
                local o = bodyOwnerOf(m)
                if o and o.UserId == uid then return m end
            end
        end
    end
    for m in pairs(trackedModels) do
        if canonical_uid(m) == uid then return m end
    end
    return nil
end

local function plausible(cam, p)
    if not is_finite(p) then return false end
    local c = cam.CFrame.Position
    return (p - c).Magnitude < 1500 and math.abs(p.Y - c.Y) < 300
end

local function getAimPoint(model, partName)
    if not model then return nil end
    if partName == "Head" then
        local h = getRealHead(model)
        return h and h:IsA("BasePart") and h.Position or nil
    elseif partName == "Torso" then
        local t = model:FindFirstChild("Torso") or model:FindFirstChild("UpperTorso")
            or model.PrimaryPart or model:FindFirstChild("HumanoidRootPart")
        return t and t:IsA("BasePart") and t.Position or nil
    else
        local r = model.PrimaryPart or model:FindFirstChild("HumanoidRootPart")
        return r and r:IsA("BasePart") and r.Position or nil
    end
end

local function iterateBodies(cb)
    local folder = getBodyFolder()
    if folder then
        for _, m in ipairs(folder:GetChildren()) do
            if m:IsA("Model") then cb(m) end
        end
    else
        for m in pairs(trackedModels) do
            if m:IsA("Model") and m:IsDescendantOf(workspace) then cb(m) end
        end
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LP and p.Character then cb(p.Character) end
        end
    end
end

-- FOG DB
local FogDB = {}
task.defer(function()
    local Combat = RS:WaitForChild("Combat", 10)
    if not Combat then return end
    local FU = Combat:WaitForChild("FogUpdate", 5)
    if FU then
        FU.OnClientEvent:Connect(function(...)
            local a = table.pack(...)
            local uid, cf, _, vel = a[1], a[2], a[3], a[4]
            if type(uid) == "number" and typeof(cf) == "CFrame" then
                FogDB[uid] = {pos = cf.Position,
                    vel = typeof(vel) == "Vector3" and vel or Vector3.zero,
                    time = workspace.DistributedGameTime, lastSeen = tick()}
            end
        end)
    end
end)
task.defer(function()
    while task.wait(0.5) do
        for uid, d in pairs(FogDB) do
            if tick() - d.lastSeen > 5 then FogDB[uid] = nil end
        end
    end
end)

local function get_targets(allow_fog)
    local cam = getCam()
    local list, seen = {}, {}
    if not cam then return list end
    local function add(uid, model, player, from_fog)
        if not uid or seen[uid] or uid == LP.UserId then return end
        if model and not model:IsDescendantOf(workspace) then model = nil end
        local hum = model and model:FindFirstChildOfClass("Humanoid")
        if hum and hum.Health <= 0 then return end
        local aim
        if model then
            aim = getAimPoint(model, Config.AimPart)
            if aim and not plausible(cam, aim) then aim = nil end
            if not aim then aim = getAimPoint(model, "Head") end
        end
        if not aim and from_fog then
            local d = FogDB[uid]
            if d and tick() - d.lastSeen < 4 then
                local el = math.clamp(workspace.DistributedGameTime - d.time, 0, 0.4)
                local p = d.pos + d.vel * el + Vector3.new(0, 1.5, 0)
                if plausible(cam, p) then aim = p end
            end
        end
        if aim then
            seen[uid] = true
            table.insert(list, {uid = uid, aim = aim, model = model,
                teammate = isTeammate(player), player = player, from_fog = from_fog})
        end
    end
    iterateBodies(function(m)
        local uid = canonical_uid(m)
        local o = bodyOwnerOf(m)
        if not uid and o then uid = o.UserId end
        if uid then add(uid, m, o or Players:GetPlayerByUserId(uid), false) end
    end)
    if allow_fog ~= false then
        for uid in pairs(FogDB) do
            if not seen[uid] then
                add(uid, getModelForUser(uid), Players:GetPlayerByUserId(uid), true)
            end
        end
    end
    return list
end

local function filter_team(list, tc)
    if not tc then return list end
    local out = {}
    for _, t in ipairs(list) do if not t.teammate then table.insert(out, t) end end
    return out
end

-- SHOT HOOK + TRACERS
local silent_redirect, ShotLineRef
local function classify(args, cam)
    local o, d = args[1], args[2]
    if typeof(o) ~= "CFrame" or typeof(d) ~= "Vector3" then return nil end
    if d.Magnitude < 1e-3 or not is_finite(d) then return nil end
    local look = cam.CFrame.LookVector
    local dw = d.Unit:Dot(look)
    local dl = o:VectorToWorldSpace(d).Unit:Dot(look)
    local dc = o.LookVector:Dot(look)
    local mode, best = nil, 0.7
    if dw > best then mode, best = "world", dw end
    if dl > best then mode, best = "local", dl end
    if dc > best then mode, best = "cframe", dc end
    return mode
end

local function drawTracer(origin, endPos)
    if not origin or not endPos then return end
    local cam = getCam()
    local start = origin
    if cam then
        local cf = cam.CFrame
        start = origin + cf.RightVector * 0.6 - cf.UpVector * 0.5 + cf.LookVector * 1.5
    end
    local dist = (endPos - start).Magnitude
    if dist < 1 then return end
    if dist > 1500 then endPos = start + (endPos - start).Unit * 1500; dist = 1500 end
    local part = Instance.new("Part")
    part.Anchored = true; part.CanCollide = false; part.CanQuery = false; part.CanTouch = false
    part.Material = Enum.Material.Neon
    part.Color = Config.BulletTracerColor
    part.Transparency = 0.2
    part.Size = Vector3.new(0.2, 0.2, dist)
    part.CFrame = CFrame.lookAt(start, endPos) * CFrame.new(0, 0, -dist / 2)
    part.Parent = workspace
    TweenService:Create(part, TweenInfo.new(Config.TracerDuration), {Transparency = 1}):Play()
    Debris:AddItem(part, Config.TracerDuration + 0.1)
end

task.defer(function()
    local ok, SL = pcall(function()
        local fp = RS:WaitForChild("FirstPerson", 5)
        if not fp then return nil end
        local sl = fp:WaitForChild("ShotLine", 5)
        return sl and require(sl)
    end)
    if not (ok and type(SL) == "table" and type(SL.fire) == "function") then return end
    ShotLineRef = SL
    local old
    local function wrap(...)
        local args = table.pack(...)
        local cam = getCam()
        local mode = cam and classify(args, cam) or nil
        local aimed = nil
        if Config.SilentAim and silent_redirect then
            local ok_s, r = pcall(silent_redirect, args)
            if ok_s then aimed = r end
        end
        local res = table.pack(old(table.unpack(args, 1, args.n)))
        if Config.BulletTracers then
            local o = typeof(args[1]) == "CFrame" and args[1].Position or (typeof(args[1]) == "Vector3" and args[1])
            if o then
                local ep = aimed
                if not ep then
                    local d = args[2]
                    if typeof(d) == "Vector3" then
                        if mode == "local" and typeof(args[1]) == "CFrame" then
                            ep = o + args[1]:VectorToWorldSpace(d).Unit * 500
                        else
                            ep = o + d.Unit * 500
                        end
                    elseif cam then
                        ep = o + cam.CFrame.LookVector * 500
                    end
                end
                task.spawn(drawTracer, o, ep)
            end
        end
        return table.unpack(res, 1, res.n)
    end
    if hookfunction then old = hookfunction(SL.fire, wrap)
    else old = SL.fire; SL.fire = wrap end
    print("[SpectreMain] ShotLine hooked")
end)

-- SOUND ESP
local SoundRings = {}
local sound_counter = 0
local function addRing(pos, uid, label)
    if not pos then return end
    for _, r in pairs(SoundRings) do
        if tick() - r.time < 0.3 and (r.pos - pos).Magnitude < 3 then
            r.time = tick(); return
        end
    end
    local key = (uid and ("u" .. uid)) or ("n" .. tostring(sound_counter))
    if not uid then sound_counter = sound_counter + 1 end
    SoundRings[key] = {pos = pos, time = tick(), uid = uid, label = label or "Sound"}
end

task.defer(function()
    local Combat = RS:WaitForChild("Combat", 10)
    if not Combat then return end
    local FN = Combat:WaitForChild("FogNoise", 5)
    if FN then
        FN.OnClientEvent:Connect(function(...)
            local a = table.pack(...)
            if not Config.SoundESP then return end
            local uid, pos
            for i = 1, a.n do
                local v = a[i]
                if not uid and type(v) == "number" and v > 0 and v == math.floor(v)
                    and Players:GetPlayerByUserId(v) then uid = v
                elseif not pos then
                    local t = typeof(v)
                    if t == "CFrame" then pos = v.Position
                    elseif t == "Vector3" then pos = v end
                end
            end
            if uid == LP.UserId then return end
            if not pos and uid then
                local d = FogDB[uid]
                local p = Players:GetPlayerByUserId(uid)
                local root = p and p.Character and p.Character.PrimaryPart
                pos = (root and root.Position) or (d and d.pos)
            end
            if not pos then return end
            if isRanked() and uid and Config.ModeStrict then
                if not getModelForUser(uid) then return end
            end
            addRing(pos, uid, "Gunshot")
        end)
    end
end)

local soundWatch = {}
local soundLast = setmetatable({}, {__mode = "k"})
local function sndLabel(n)
    n = n:lower()
    if n:find("running") or n:find("footstep") then return "Steps" end
    if n:find("gunfx") or n:find("shot") then return "Shot" end
    if n:find("climb") then return "Climb" end
    if n:find("died") then return "Death" end
    return n:sub(1, 12)
end
local function recSnd(s, gap)
    if not s.Playing then return end
    if s.Volume < 0.05 and not Config.SoundThroughFog then return end
    local p = s.Parent
    local pos
    if p and p:IsA("BasePart") then pos = p.Position
    elseif p and p:IsA("Attachment") then pos = p.WorldPosition
    elseif p and p:IsA("Model") then
        local pp = p.PrimaryPart or p:FindFirstChildWhichIsA("BasePart")
        pos = pp and pp.Position
    end
    if not pos then return end
    local now = os.clock()
    if soundLast[s] and (now - soundLast[s]) < (gap or 0.75) then return end
    soundLast[s] = now
    addRing(pos, nil, sndLabel(s.Name))
end
local function watchSnd(s)
    if soundWatch[s] then return end
    local c = {}
    pcall(function()
        c[1] = s:GetPropertyChangedSignal("Playing"):Connect(function() pcall(recSnd, s) end)
        c[2] = s:GetPropertyChangedSignal("Volume"):Connect(function() pcall(recSnd, s) end)
    end)
    soundWatch[s] = c
end
task.defer(function()
    task.wait(0.5)
    local ok, list = pcall(function() return workspace:GetDescendants() end)
    if not ok or not list then return end
    for i = 1, #list do
        if list[i]:IsA("Sound") then pcall(watchSnd, list[i]) end
        if i % 1000 == 0 then task.wait() end
    end
end)
workspace.DescendantAdded:Connect(function(d)
    if d:IsA("Sound") then pcall(watchSnd, d) end
end)

-- DEVICE / TINT / RECOIL / ANTIAFK
task.defer(function()
    while task.wait(5) do
        if Config.DeviceSpoof then
            pcall(function()
                LP:SetAttribute("Platform", Config.Device)
                local C = RS:FindFirstChild("Combat")
                if C then
                    local r = C:FindFirstChild("BhZa9UETwm")
                    if r and r:IsA("RemoteEvent") then
                        local osS = Config.Device == "PC" and "Windows"
                            or (Config.Device == "Mobile" and "Android" or "Xbox")
                        r:FireServer("Device", Config.Device, osS)
                    end
                end
            end)
        end
    end
end)
task.defer(function()
    while task.wait(1) do
        if Config.ClearTint then
            pcall(function()
                Lighting.FogEnd = 100000; Lighting.FogStart = 0
                for _, v in ipairs(Lighting:GetChildren()) do
                    if v:IsA("ColorCorrectionEffect") or v:IsA("BlurEffect") then v:Destroy() end
                end
            end)
        end
    end
end)
task.defer(function()
    local ok, R = pcall(function()
        local fp = RS:WaitForChild("FirstPerson", 5)
        if not fp then return nil end
        local r = fp:WaitForChild("Recoil", 5)
        return r and require(r)
    end)
    if not (ok and R and hookfunction) then return end
    local o = {}
    o.Angles = hookfunction(R.Angles, function(self, t)
        if Config.NoRecoil then return 0, 0, 1 end
        return o.Angles(self, t)
    end)
    o.Value = hookfunction(R.Value, function(self, t)
        if Config.NoRecoil then return 0, 0, 0, 1, 0, 0 end
        return o.Value(self, t)
    end)
    o.Shot = hookfunction(R.Shot, function(self, t)
        if Config.NoRecoil then return 0 end
        return o.Shot(self, t)
    end)
end)
LP.Idled:Connect(function()
    if Config.AntiAFK then
        VU:CaptureController()
        VU:ClickButton2(Vector2.new())
    end
end)

-- ESP GUI
local ESPGui = Instance.new("ScreenGui")
ESPGui.Name = "SpectreHub_ESP"
ESPGui.ResetOnSpawn = false
ESPGui.IgnoreGuiInset = true
local okp = pcall(function() ESPGui.Parent = CG end)
if not okp or not ESPGui.Parent then ESPGui.Parent = LP:WaitForChild("PlayerGui") end
local espFolder = Instance.new("Folder", ESPGui)
local soundFolder = Instance.new("Folder", ESPGui)
local espCache = {}

local function destroyESP(uid)
    local c = espCache[uid]
    if not c then return end
    if c.holder then c.holder:Destroy() end
    if c.cham then c.cham:Destroy() end
    espCache[uid] = nil
end
local function createESP(uid)
    local holder = Instance.new("Frame")
    holder.BackgroundTransparency = 1
    holder.Visible = false
    holder.Parent = espFolder
    local box = Instance.new("Frame")
    box.BackgroundTransparency = 0.8
    box.BorderSizePixel = 1
    box.Parent = holder
    local name = Instance.new("TextLabel")
    name.Size = UDim2.new(1, 0, 0, 15)
    name.Position = UDim2.new(0, 0, 0, -16)
    name.BackgroundTransparency = 1
    name.TextStrokeTransparency = 0
    name.TextSize = 12
    name.Font = Enum.Font.Code
    name.Parent = holder
    local dist = Instance.new("TextLabel")
    dist.Size = UDim2.new(1, 0, 0, 15)
    dist.Position = UDim2.new(0, 0, 1, 0)
    dist.BackgroundTransparency = 1
    dist.Text = "0m"
    dist.TextStrokeTransparency = 0
    dist.TextSize = 12
    dist.Font = Enum.Font.Code
    dist.Parent = holder
    local hpBg = Instance.new("Frame")
    hpBg.Size = UDim2.new(0, 3, 1, 0)
    hpBg.Position = UDim2.new(0, -5, 0, 0)
    hpBg.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
    hpBg.BorderSizePixel = 0
    hpBg.Parent = holder
    local hp = Instance.new("Frame")
    hp.Size = UDim2.new(1, 0, 1, 0)
    hp.Position = UDim2.new(0, 0, 1, 0)
    hp.AnchorPoint = Vector2.new(0, 1)
    hp.BackgroundColor3 = Color3.fromRGB(120, 240, 120)
    hp.BorderSizePixel = 0
    hp.Parent = hpBg
    local cham = Instance.new("Highlight")
    cham.Enabled = false
    cham.OutlineColor = Color3.fromRGB(255, 255, 255)
    cham.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    cham.Parent = espFolder
    espCache[uid] = {holder = holder, box = box, name = name, dist = dist, hp = hp,
        cham = cham, lastSeen = tick()}
end

local function renderESP(cam)
    local active = {}
    local v = cam.ViewportSize
    local ranked = isRanked()
    local targets = filter_team(get_targets(not ranked), Config.TeamCheck)
    local SPM = (Rules and Rules.StudsPerMetre) or 4
    for _, t in ipairs(targets) do
        local model = t.model
        local hasM = model ~= nil
        active[t.uid] = true
        if not espCache[t.uid] then createESP(t.uid) end
        local c = espCache[t.uid]
        c.lastSeen = tick()
        if c.cham then
            if hasM then
                c.cham.Enabled = Config.Chams
                c.cham.FillColor = t.teammate and Config.AllyColor or Config.ChamsColor
                c.cham.FillTransparency = Config.ChamsTransparency
                if c.cham.Adornee ~= model then c.cham.Adornee = model end
            else c.cham.Enabled = false end
        end
        if not Config.ESP or (ranked and Config.ModeStrict and not hasM) then
            c.holder.Visible = false; continue
        end
        if not model then c.holder.Visible = false; continue end
        local root = model.PrimaryPart or model:FindFirstChild("HumanoidRootPart")
        local head = getRealHead(model)
        if not (root and head) then c.holder.Visible = false; continue end
        local dd = math.floor((cam.CFrame.Position - root.Position).Magnitude / SPM)
        if dd > Config.ESPMaxDist then c.holder.Visible = false; continue end
        local hh = head.Position.Y - root.Position.Y
        if hh < 0.3 or hh > 4 then c.holder.Visible = false; continue end
        local topW = head.Position + Vector3.new(0, hh * 0.25, 0)
        local botW = root.Position - Vector3.new(0, hh * 1.1, 0)
        local spT, onT = cam:WorldToViewportPoint(topW)
        local spB, onB = cam:WorldToViewportPoint(botW)
        if onT and onB and spT.Z > 0 and spB.Z > 0 then
            local h = math.abs(spT.Y - spB.Y)
            local w = h * 0.55
            local x, y = spT.X - w / 2, spT.Y
            if x + w > 0 and x < v.X and y + h > 0 and y < v.Y then
                c.holder.Visible = true
                c.holder.Position = UDim2.new(0, x, 0, y)
                c.holder.Size = UDim2.new(0, w, 0, h)
                c.box.Size = UDim2.new(1, 0, 1, 0)
                c.box.BackgroundColor3 = t.teammate and Config.AllyColor or Config.ESPColor
                c.name.Visible = Config.ESPName
                c.name.Text = (t.player and t.player.DisplayName) or model.Name
                c.dist.Visible = Config.ESPDistance
                c.dist.Text = dd .. "m"
                local hum = model:FindFirstChildOfClass("Humanoid")
                c.hp.Parent.Visible = Config.ESPHealth and hum ~= nil
                if hum then
                    local mx = getMaxHealth(hum)
                    local fr = math.clamp(hum.Health / mx, 0, 1)
                    c.hp.Size = UDim2.new(1, 0, fr, 0)
                    c.hp.BackgroundColor3 = fr > 0.5 and Color3.fromRGB(120,240,120)
                        or (fr > 0.25 and Color3.fromRGB(240,200,60) or Color3.fromRGB(240,60,60))
                end
                local warn = Config.Warnings and dd <= Config.ProximityDist
                local col = warn and Color3.fromRGB(255,0,0)
                    or (t.teammate and Config.AllyColor or Config.ESPColor)
                c.box.BorderColor3 = col
                c.dist.TextColor3 = warn and col or Color3.fromRGB(255,255,255)
                c.name.TextColor3 = warn and col or Color3.fromRGB(255,255,255)
            else c.holder.Visible = false end
        else c.holder.Visible = false end
    end
    for uid, c in pairs(espCache) do
        if not active[uid] then
            if tick() - c.lastSeen > 1 then destroyESP(uid)
            else c.holder.Visible = false; if c.cham then c.cham.Enabled = false end end
        end
    end
end

Players.PlayerRemoving:Connect(function(p)
    local uid = p.UserId
    FogDB[uid] = nil
    destroyESP(uid)
end)

RunService:BindToRenderStep("SpectreESP", 1001, function()
    local cam = getCam()
    if cam then pcall(renderESP, cam) end
end)

-- DRAWING ESP (skeleton, arrows, LKL)
local hasDrawing = pcall(function() return Drawing and Drawing.new end)
local lklEntries, arrowPool, skelPool = {}, {}, {}
if hasDrawing then
    local function newLine()
        local ok, l = pcall(function() return Drawing.new("Line") end)
        if ok and l then l.Thickness = 1; l.Visible = false; return l end
        return nil
    end
    local function newTri()
        local ok, t = pcall(function() return Drawing.new("Triangle") end)
        if ok and t then t.Thickness = 1; t.Filled = true; t.Visible = false; return t end
        return nil
    end
    local R6 = {"Head", "Torso", "Right Arm", "Left Arm", "Right Leg", "Left Leg"}
    local function getBounds(model)
        local minY, maxY = math.huge, -math.huge
        for _, n in ipairs(R6) do
            local p = model:FindFirstChild(n)
            if p and p:IsA("BasePart") then
                minY = math.min(minY, p.Position.Y - p.Size.Y * 0.5)
                maxY = math.max(maxY, p.Position.Y + p.Size.Y * 0.5)
            end
        end
        if minY == math.huge then return nil end
        return minY, maxY
    end
    local function skel(model)
        local head = getRealHead(model)
        local torso = model:FindFirstChild("Torso")
        if not head or not torso then return nil end
        local j = {{head.Position, torso.Position}}
        for _, n in ipairs({"Right Arm", "Left Arm", "Right Leg", "Left Leg"}) do
            local p = model:FindFirstChild(n)
            if p and p:IsA("BasePart") then
                local up = p.CFrame.UpVector
                local half = p.Size.Y * 0.5
                local t1 = p.Position + up * half
                local b1 = p.Position - up * half
                j[#j + 1] = {torso.Position, t1}
                j[#j + 1] = {t1, b1}
            end
        end
        return j
    end
    local function arrow(tri, cam, worldPos, col, vp, ctr)
        local sp = cam:WorldToViewportPoint(worldPos)
        if sp.Z <= 0 then tri.Visible = false; return end
        if sp.X > 0 and sp.X < vp.X and sp.Y > 0 and sp.Y < vp.Y then
            tri.Visible = false; return
        end
        local dir = Vector2.new(sp.X, sp.Y) - ctr
        local dx, dy = dir.X, dir.Y
        if math.abs(dx) < 1 then dx = 1 end
        if math.abs(dy) < 1 then dy = 1 end
        local m = 46
        local sc = math.min((ctr.X - m) / math.abs(dx), (ctr.Y - m) / math.abs(dy))
        local tx, ty = ctr.X + dx * sc, ctr.Y + dy * sc
        local ang = math.atan2(dy, dx)
        local sz = 11
        local a1, a2 = ang + math.rad(150), ang - math.rad(150)
        tri.PointA = Vector2.new(tx, ty)
        tri.PointB = Vector2.new(tx + math.cos(a1) * sz, ty + math.sin(a1) * sz)
        tri.PointC = Vector2.new(tx + math.cos(a2) * sz, ty + math.sin(a2) * sz)
        tri.Color = col
        tri.Visible = true
    end
    RunService:BindToRenderStep("SpectreDrawESP", 1003, function()
        local cam = getCam()
        if not cam then return end
        local vp = cam.ViewportSize
        local ctr = vp / 2
        local now = os.clock()
        local alive = {}
        iterateBodies(function(model)
            local hum = model:FindFirstChildOfClass("Humanoid")
            if not hum or hum.Health <= 0 then return end
            local owner = bodyOwnerOf(model)
            if owner == LP then return end
            local ally = isTeammate(owner)
            if ally and not Config.ShowAllies then return end
            local hrp = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
            if not hrp then return end
            local _, onS = cam:WorldToViewportPoint(hrp.Position)
            alive[model] = true
            local e = lklEntries[model]
            if not e then
                e = {pos = hrp.Position, at = now, name = (owner and owner.DisplayName) or model.Name}
                lklEntries[model] = e
            end
            e.pos = hrp.Position; e.at = now
            local mn, mx = getBounds(model)
            if mn then e.botY, e.topY = mn, mx end
            if Config.Skeleton then e.joints = skel(model) end
            if Config.Skeleton then
                local j = skel(model)
                local lines = skelPool[model]
                if not lines then lines = {}; skelPool[model] = lines end
                local col = ally and Config.AllyColor or Config.SkeletonColor
                if j then
                    for i = #lines + 1, #j do
                        local nl = newLine(); if nl then lines[i] = nl end
                    end
                    for i = 1, #j do
                        local ln = lines[i]
                        if ln then
                            local a = cam:WorldToViewportPoint(j[i][1])
                            local b = cam:WorldToViewportPoint(j[i][2])
                            if a.Z > 0 or b.Z > 0 then
                                ln.From = Vector2.new(a.X, a.Y)
                                ln.To = Vector2.new(b.X, b.Y)
                                ln.Color = col
                                ln.Thickness = Config.SkeletonThickness
                                ln.Visible = true
                            else ln.Visible = false end
                        end
                    end
                    for i = #j + 1, #lines do
                        if lines[i] then lines[i].Visible = false end
                    end
                end
            end
            local ar = arrowPool[model]
            if not ar then ar = newTri(); if ar then arrowPool[model] = ar end end
            if ar then
                if Config.OffscreenArrows and not onS then
                    arrow(ar, cam, hrp.Position, ally and Config.AllyColor or Config.ArrowColor, vp, ctr)
                else ar.Visible = false end
            end
        end)
        for m, ar in pairs(arrowPool) do
            if not m.Parent then pcall(function() ar:Remove() end); arrowPool[m] = nil end
        end
        for m, lines in pairs(skelPool) do
            if not m.Parent then
                for _, ln in ipairs(lines) do pcall(function() ln:Remove() end) end
                skelPool[m] = nil
            end
        end
        for model, e in pairs(lklEntries) do
            if (now - e.at) > Config.LKLDuration then
                lklEntries[model] = nil
            elseif Config.LKL and not alive[model] and Config.Skeleton and e.joints then
                local lines = skelPool[model]
                if not lines then lines = {}; skelPool[model] = lines end
                for i = #lines + 1, #e.joints do
                    local nl = newLine(); if nl then lines[i] = nl end
                end
                for i = 1, #e.joints do
                    local ln = lines[i]
                    if ln then
                        local a = cam:WorldToViewportPoint(e.joints[i][1])
                        local b = cam:WorldToViewportPoint(e.joints[i][2])
                        if a.Z > 0 or b.Z > 0 then
                            ln.From = Vector2.new(a.X, a.Y)
                            ln.To = Vector2.new(b.X, b.Y)
                            ln.Color = Config.LKLColor
                            ln.Thickness = Config.SkeletonThickness
                            ln.Visible = true
                        else ln.Visible = false end
                    end
                end
            end
        end
    end)
end

-- LIGHTING
local savedL = {done = false}
local function storeL()
    if savedL.done then return end
    savedL.done = true
    savedL.Brightness = Lighting.Brightness
    savedL.Ambient = Lighting.Ambient
    savedL.OutdoorAmbient = Lighting.OutdoorAmbient
    savedL.GlobalShadows = Lighting.GlobalShadows
    savedL.FogEnd = Lighting.FogEnd
    savedL.FogStart = Lighting.FogStart
    savedL.atmos = {}
    for _, d in ipairs(Lighting:GetChildren()) do
        if d:IsA("Atmosphere") then savedL.atmos[d] = d.Density end
    end
end
local function restoreL()
    if not savedL.done then return end
    if savedL.Brightness then Lighting.Brightness = savedL.Brightness end
    if savedL.Ambient then Lighting.Ambient = savedL.Ambient end
    if savedL.OutdoorAmbient then Lighting.OutdoorAmbient = savedL.OutdoorAmbient end
    if savedL.GlobalShadows ~= nil then Lighting.GlobalShadows = savedL.GlobalShadows end
    if savedL.FogEnd then Lighting.FogEnd = savedL.FogEnd end
    if savedL.FogStart then Lighting.FogStart = savedL.FogStart end
    for a, d in pairs(savedL.atmos) do
        if a.Parent then pcall(function() a.Density = d end) end
    end
    savedL = {done = false}
end
RunService.Heartbeat:Connect(function()
    if Config.Fullbright or Config.NoShadows or Config.NoFog then
        storeL()
        if Config.Fullbright then
            Lighting.Brightness = 3
            Lighting.Ambient = Color3.fromRGB(190,190,190)
            Lighting.OutdoorAmbient = Color3.fromRGB(190,190,190)
        end
        if Config.NoShadows then Lighting.GlobalShadows = false end
        if Config.NoFog then
            Lighting.FogEnd = 100000
            Lighting.FogStart = 100000
            for _, d in ipairs(Lighting:GetChildren()) do
                if d:IsA("Atmosphere") then d.Density = 0 end
            end
        end
    end
end)

local texSaved = {}
local texProcessed = setmetatable({}, {__mode = "k"})
local function stripTextures()
    for _, d in ipairs(workspace:GetDescendants()) do
        if not texProcessed[d] then
            texProcessed[d] = true
            if d:IsA("SurfaceAppearance") then
                texSaved[d] = {sa = d:Clone(), parent = d.Parent}
                pcall(function() d:Destroy() end)
            elseif d:IsA("Decal") then
                texSaved[d] = {transparency = d.Transparency}
                pcall(function() d.Transparency = 1 end)
            elseif d:IsA("MeshPart") then
                local e = {}
                if d.TextureID ~= "" then e.textureId = d.TextureID end
                if d.Material ~= Enum.Material.SmoothPlastic then e.material = d.Material end
                if next(e) then
                    texSaved[d] = e
                    if e.textureId then pcall(function() d.TextureID = "" end) end
                    if e.material then pcall(function() d.Material = Enum.Material.SmoothPlastic end) end
                end
            elseif d:IsA("BasePart") and d.Material ~= Enum.Material.SmoothPlastic then
                texSaved[d] = {material = d.Material}
                pcall(function() d.Material = Enum.Material.SmoothPlastic end)
            end
        end
    end
end
local function restoreTextures()
    for obj, orig in pairs(texSaved) do
        if orig.sa then
            if orig.parent and orig.parent.Parent then
                pcall(function() orig.sa:Clone().Parent = orig.parent end)
            end
        elseif orig.transparency ~= nil then
            pcall(function() obj.Transparency = orig.transparency end)
        else
            if orig.textureId then pcall(function() obj.TextureID = orig.textureId end) end
            if orig.material then pcall(function() obj.Material = orig.material end) end
        end
    end
    table.clear(texSaved)
    table.clear(texProcessed)
end
task.defer(function()
    while task.wait(1.5) do
        if Config.NoTextures then pcall(stripTextures) end
    end
end)

RunService.RenderStepped:Connect(function()
    if not Config.NoWalkAnim then return end
    iterateBodies(function(model)
        for _, m in ipairs(model:GetDescendants()) do
            if m:IsA("Motor6D") then m.Transform = CFrame.new() end
        end
    end)
end)

-- VIEWMODEL
local vmSaved = {}
local function findVM()
    local pg = LP:FindFirstChild("PlayerGui")
    if pg then
        for _, gui in ipairs(pg:GetChildren()) do
            if gui:IsA("ScreenGui") and gui.Enabled then
                for _, d in ipairs(gui:GetDescendants()) do
                    if d:IsA("WorldModel") then
                        for _, m in ipairs(d:GetChildren()) do
                            if m:IsA("Model") and (m.Name:find("Viewmodel", 1, true) or m.Name:find("ViewModel", 1, true)) then
                                return m
                            end
                        end
                    end
                end
            end
        end
    end
    local cam = workspace.CurrentCamera
    if cam then
        for _, d in ipairs(cam:GetChildren()) do
            if d:IsA("Model") and (d.Name:find("ViewModel", 1, true) or d.Name:find("Viewmodel", 1, true)) then
                return d
            end
        end
    end
    return nil
end
local function restoreVM(m)
    local s = vmSaved[m]
    if not s then return end
    for p, o in pairs(s) do
        if p and p.Parent then pcall(function() p.Material = o.mat; p.Color = o.col end) end
    end
    vmSaved[m] = nil
end
task.defer(function()
    while task.wait(0.3) do
        if Config.VMNeon then
            local vm = findVM()
            if vm then
                local s = vmSaved[vm]
                if not s then s = {}; vmSaved[vm] = s end
                for _, p in ipairs(vm:GetDescendants()) do
                    if p:IsA("BasePart") then
                        if not s[p] then s[p] = {mat = p.Material, col = p.Color} end
                        pcall(function() p.Material = Enum.Material.Neon; p.Color = Config.VMNeonColor end)
                    end
                end
            end
        else
            for m in pairs(vmSaved) do restoreVM(m) end
        end
    end
end)

local vmBase, vmApplied, vmRoot
RunService:BindToRenderStep("SpectreVMOff", Enum.RenderPriority.Last.Value + 2, function()
    if not Config.VMOffset then
        if vmApplied and vmBase and vmRoot and vmRoot.Parent then
            pcall(function() vmRoot.CFrame = vmBase end)
        end
        vmBase, vmApplied, vmRoot = nil, nil, nil
        return
    end
    local vm = findVM()
    if not vm then return end
    local root = vm.PrimaryPart
    if not root then
        for _, p in ipairs(vm:GetDescendants()) do
            if p:IsA("BasePart") and p.Name:find("Root", 1, true) then root = p; break end
        end
    end
    if not root then return end
    if root ~= vmRoot then vmRoot = root; vmBase = nil; vmApplied = nil end
    local cf = root.CFrame
    if vmApplied and (cf.Position - vmApplied.Position).Magnitude < 0.001 then cf = vmBase
    else vmBase = cf end
    local ncf = cf * CFrame.new(Config.VMOffX, Config.VMOffY, Config.VMOffZ)
    root.CFrame = ncf
    vmApplied = ncf
end)

-- SKINS
local KNOWN = {"M590A1","AK12","C9VIPER","MP7","R4C","F2","KRV12","P57","P12","SHIELD","SMG12","M4"}
local WeaponSkins = {}
pcall(function()
    local L = RS:FindFirstChild("Lobby")
    if L then
        local m = L:WaitForChild("WeaponSkins", 2)
        if m then WeaponSkins = require(m) end
    end
end)
if type(WeaponSkins) ~= "table" then WeaponSkins = {} end
local skinSaved, currentWeapon = {}, nil
local function wKey(n)
    for _, w in ipairs(KNOWN) do
        if #n >= #w and n:sub(-#w) == w then return w end
    end
    return nil
end
local function detectWeapon()
    local pg = LP:FindFirstChild("PlayerGui")
    if pg then
        for _, gui in ipairs(pg:GetChildren()) do
            if gui:IsA("ScreenGui") and gui.Name:find("FirstPersonView", 1, true) and gui.Enabled then
                for _, m in ipairs(gui:GetDescendants()) do
                    if m:IsA("Model") then
                        for _, w in ipairs(KNOWN) do
                            if m.Name == w then return w end
                        end
                    end
                end
            end
        end
    end
    local fp = RS:FindFirstChild("FirstPerson")
    if fp then
        for _, d in ipairs(fp:GetChildren()) do
            if d:IsA("ModuleScript") then
                local w = wKey(d.Name)
                if w then return w end
            end
        end
    end
    return nil
end
local function skinRestore(model)
    local s = skinSaved[model]
    if not s then return end
    for p, o in pairs(s.parts) do
        if p and p.Parent then
            pcall(function()
                p.Color = o.col
                if o.sa then o.sa:Clone().Parent = p end
            end)
        end
    end
    skinSaved[model] = nil
end
local function skinRestoreAll()
    for m in pairs(skinSaved) do skinRestore(m) end
end
local function skinFind(weapon)
    if not weapon or not Config.SkinSel or type(WeaponSkins) ~= "table" then return nil end
    for _, s in pairs(WeaponSkins) do
        if type(s) == "table" and s.Id == Config.SkinSel then
            for _, w in ipairs(s.Fits or {}) do
                if w == weapon then return s end
            end
        end
    end
    return nil
end
local DARK = {Mag = true, Grip = true, Trigger = true, Stock = true, Bolt = true}
local GEN = {Magazine = true, ChargingHandle = true}
local function skinApply(model, skin, prefix)
    local s = skinSaved[model]
    if s and s.skinId == skin.Id then return end
    if s then skinRestore(model) end
    s = {skinId = skin.Id, parts = {}}
    skinSaved[model] = s
    local pl = prefix and prefix:lower() or nil
    for _, p in ipairs(model:GetDescendants()) do
        if p:IsA("BasePart") then
            local low = p.Name:lower()
            if not (low:find("arm", 1, true) or low:find("hand", 1, true)) then
                if not pl or low:find(pl, 1, true) or GEN[p.Name] then
                    local e = {col = p.Color, sa = nil}
                    local sa = p:FindFirstChildOfClass("SurfaceAppearance")
                    if sa then e.sa = sa:Clone(); sa:Destroy() end
                    s.parts[p] = e
                    pcall(function() p.Color = DARK[p.Name] and skin.B or skin.A end)
                end
            end
        end
    end
end
task.defer(function()
    while task.wait(0.4) do
        currentWeapon = detectWeapon()
        for m in pairs(skinSaved) do if not m.Parent then skinSaved[m] = nil end end
        if not Config.SkinChanger or not Config.SkinSel then skinRestoreAll(); continue end
        local w = Config.SkinWeaponSel == "Auto" and currentWeapon or Config.SkinWeaponSel
        local sk = skinFind(w)
        if not sk then skinRestoreAll(); continue end
        local vm = findVM()
        if vm then skinApply(vm, sk, w) end
        iterateBodies(function(b)
            local g = b:FindFirstChild(w)
            if g and g:IsA("Model") then skinApply(g, sk) end
        end)
    end
end)

-- AIMBOT + SILENT
local isAiming, lockedTarget, lastShot = false, nil, 0
UIS.InputBegan:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton2 then isAiming = true
    elseif i.UserInputType == Enum.UserInputType.Gamepad1
        and (i.KeyCode == Enum.KeyCode.ButtonL2 or i.KeyCode == Enum.KeyCode.ButtonR1) then
        isAiming = true
    end
end)
UIS.InputEnded:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton2 then isAiming = false
    elseif i.UserInputType == Enum.UserInputType.Gamepad1
        and (i.KeyCode == Enum.KeyCode.ButtonL2 or i.KeyCode == Enum.KeyCode.ButtonR1) then
        isAiming = false
    end
end)

local function getClosest(cam)
    local ctr = cam.ViewportSize / 2 + Config.AimbotFOVOffset
    local best, bestD, locked
    local ts = filter_team(get_targets(not isRanked()), Config.TeamCheck)
    for _, t in ipairs(ts) do
        local sp, on = cam:WorldToViewportPoint(t.aim)
        if on and sp.Z > 0 then
            local d = (Vector2.new(sp.X, sp.Y) - ctr).Magnitude
            if d <= Config.AimbotFOV and (not Config.WallCheck or hasLOS(cam, t.aim, t.model)) then
                local sc = d
                if Config.AimPriority == "Distance" then
                    sc = (cam.CFrame.Position - t.aim).Magnitude
                end
                if t.uid == lockedTarget then
                    locked = {pos = t.aim, uid = t.uid, score = sc, model = t.model, player = t.player}
                end
                if not best or sc < bestD then
                    bestD, best = sc, {pos = t.aim, uid = t.uid, score = sc, model = t.model, player = t.player}
                end
            end
        end
    end
    local pick = locked or best
    lockedTarget = pick and pick.uid or nil
    return pick
end

local function silentPick(cam)
    local ctr = cam.ViewportSize / 2 + Config.SilentFOVOffset
    local best, bestD
    local ts = filter_team(get_targets(not isRanked()), Config.SilentTeamCheck)
    for _, t in ipairs(ts) do
        local sp, on = cam:WorldToViewportPoint(t.aim)
        if on and sp.Z > 0 then
            local d = (Vector2.new(sp.X, sp.Y) - ctr).Magnitude
            if d <= Config.SilentFOV and (not Config.SilentWallCheck or hasLOS(cam, t.aim, t.model)) then
                if not best or d < bestD then best, bestD = t.aim, d end
            end
        end
    end
    return best
end

silent_redirect = function(args)
    local o, d = args[1], args[2]
    if typeof(o) ~= "CFrame" or typeof(d) ~= "Vector3" then return nil end
    local cam = getCam()
    if not cam then return nil end
    if (o.Position - cam.CFrame.Position).Magnitude > 200 then return nil end
    local aim = silentPick(cam)
    if not aim then return nil end
    local to = aim - o.Position
    if to.Magnitude < 1e-3 then return nil end
    local u = to.Unit
    local m = math.max(d.Magnitude, 1)
    args[1] = CFrame.lookAt(o.Position, aim)
    args[2] = u * m
    return aim
end

-- AUTO-SHOOT
local AS = {busy = false, fails = {}, cooldown = 0}
local function findFire()
    local pg = LP:FindFirstChild("PlayerGui")
    if not pg then return nil end
    for _, d in ipairs(pg:GetDescendants()) do
        if d:IsA("GuiButton") then
            local n = d.Name:lower()
            if n:find("fire") or n:find("shoot") or n:find("attack") or n:find("trigger") then
                return d
            end
        end
    end
    return nil
end
local function clickFire(b)
    if not b then return false end
    if b.Activate then
        local ok = pcall(function() b:Activate() end)
        if ok then return true end
    end
    return pcall(function() b.MouseButton1Click:Fire() end)
end
local function m_remote()
    if not ShotLineRef or not ShotLineRef.fire then return false end
    local cam = getCam()
    if not cam then return false end
    local cf = cam.CFrame
    return pcall(function() ShotLineRef.fire(cf * CFrame.new(0.6, -0.5, 1.5), cf.LookVector * 500) end)
end
local function m_tool()
    local ch = LP.Character
    if not ch then return false end
    local t = ch:FindFirstChildOfClass("Tool")
    if not t then return false end
    return pcall(function() t:Activate() end)
end
local function m_fb() return clickFire(findFire()) end
local function m_vu()
    return pcall(function()
        local c = workspace.CurrentCamera.ViewportSize / 2
        VU:ClickButton1(Vector2.new(c.X, c.Y))
    end)
end
local VIM = select(2, pcall(game.GetService, game, "VirtualInputManager"))
local function m_vim()
    if typeof(VIM) ~= "Instance" then return false end
    return pcall(function()
        local c = workspace.CurrentCamera.ViewportSize / 2
        VIM:SendMouseButtonEvent(c.X, c.Y, 0, true, game, 0)
        task.wait(0.03)
        VIM:SendMouseButtonEvent(c.X, c.Y, 0, false, game, 0)
    end)
end
local METHODS = {remote = m_remote, tool = m_tool, firebutton = m_fb,
    virtualuser = m_vu, vim = m_vim}
local ORDER = {"remote", "tool", "firebutton", "virtualuser", "vim"}
local function tryM(n)
    local f = METHODS[n]
    if not f then return false end
    local ok, r = pcall(f)
    if not ok then return false end
    if r then AS.fails[n] = 0; return true end
    AS.fails[n] = (AS.fails[n] or 0) + 1
    return false
end
local function tryAuto()
    if AS.busy or tick() < AS.cooldown then return end
    AS.busy = true
    local m = Config.AutoShootMethod
    if m == "auto" then
        for _, n in ipairs(ORDER) do
            if (AS.fails[n] or 0) < 2 and tryM(n) then break end
        end
    else
        if not tryM(m) then
            for _, n in ipairs(ORDER) do
                if (AS.fails[n] or 0) < 2 and tryM(n) then break end
            end
        end
    end
    AS.cooldown = tick() + 0.1
    AS.busy = false
end

local function toScreenOffset(target, cam)
    if not target or not cam then return nil end
    local sp, on = cam:WorldToViewportPoint(target.pos)
    if not on then return nil end
    local v = cam.ViewportSize
    return Vector2.new(sp.X - v.X / 2, sp.Y - v.Y / 2)
end

RunService:BindToRenderStep("SpectreAim", Enum.RenderPriority.Camera.Value + 2, function(dt)
    local cam = getCam()
    if not cam then return end

    local followT = nil
    if Config.AimbotFollowTarget or Config.SilentFollowTarget then
        followT = getClosest(cam)
    end
    if Config.AimbotFollowTarget then
        local off = toScreenOffset(followT, cam)
        if off then
            Config.AimbotFOVOffset = off
            local pn = (followT.player and followT.player.DisplayName)
                or (followT.model and followT.model.Name) or "target"
            _G.SpectreStatus.aimbot = "Following: " .. pn
        else
            _G.SpectreStatus.aimbot = "No target"
        end
    end
    if Config.SilentFollowTarget then
        local off = toScreenOffset(followT, cam)
        if off then
            Config.SilentFOVOffset = off
            local pn = (followT.player and followT.player.DisplayName)
                or (followT.model and followT.model.Name) or "target"
            _G.SpectreStatus.silent = "Following: " .. pn
        else
            _G.SpectreStatus.silent = "No target"
        end
    end

    if not Config.Aimbot or (not isAiming and not Config.AlwaysAim) then return end
    local t = getClosest(cam)
    if not t then return end
    local look = CFrame.lookAt(cam.CFrame.Position, t.pos)
    local a = math.clamp((Config.Smoothness / 100) * 30 * dt, 0, 1)
    cam.CFrame = cam.CFrame:Lerp(look, a)
    if Config.AutoShoot and not AS.busy and tick() - lastShot > 0.12 then
        local sp, on = cam:WorldToViewportPoint(t.pos)
        if on then
            local d = (Vector2.new(sp.X, sp.Y) - (cam.ViewportSize / 2 + Config.AimbotFOVOffset)).Magnitude
            if d < 20 then lastShot = tick(); task.spawn(tryAuto) end
        end
    end
end)

-- TRIGGERBOT
local trigHeld, trigTarget, trigAcquire, trigLastTap = false, nil, nil, 0
local function trigPress()
    if trigHeld then return end
    trigHeld = true
    if not isTouch then pcall(mouse1press) end
end
local function trigRelease()
    if not trigHeld then return end
    trigHeld = false
    if not isTouch then pcall(mouse1release) end
end
local function findTrig()
    local cam = getCam()
    if not cam then return nil end
    local ctr = cam.ViewportSize / 2
    local best, bestS
    local ts = filter_team(get_targets(not isRanked()), Config.TeamCheck)
    for _, t in ipairs(ts) do
        local part
        if Config.TriggerPart == "Head" then part = getRealHead(t.model)
        elseif Config.TriggerPart == "Torso" then
            part = t.model and (t.model:FindFirstChild("Torso") or t.model:FindFirstChild("UpperTorso"))
        else part = t.model and t.model:FindFirstChild("Head") end
        if part and part:IsA("BasePart") then
            local vp, on = cam:WorldToViewportPoint(part.Position)
            if on and vp.Z > 0 then
                local d = (Vector2.new(vp.X, vp.Y) - ctr).Magnitude
                if d <= Config.TriggerFOV and hasLOS(cam, part.Position, t.model) then
                    if not bestS or d < bestS then best, bestS = t, d end
                end
            end
        end
    end
    return best
end
RunService:BindToRenderStep("SpectreTrig", Enum.RenderPriority.Input.Value + 2, function()
    if not Config.Triggerbot or UIS.MouseBehavior ~= Enum.MouseBehavior.LockCenter then
        trigRelease(); trigTarget = nil; return
    end
    local t = findTrig()
    local now = os.clock()
    if not t then
        trigTarget = nil
        if Config.TriggerMode == "Hold" then trigRelease() end
        return
    end
    if not trigTarget or trigTarget.uid ~= t.uid then
        trigTarget = t
        local lo = math.min(Config.TriggerDelayMin, Config.TriggerDelayMax) / 1000
        local hi = math.max(Config.TriggerDelayMin, Config.TriggerDelayMax) / 1000
        trigAcquire = now + lo + math.random() * (hi - lo)
    end
    if now < trigAcquire then return end
    if Config.TriggerMode == "Hold" then
        if isTouch then task.spawn(tryAuto) else trigPress() end
    else
        if (now - trigLastTap) >= Config.TriggerTapCooldown / 1000 then
            trigLastTap = now
            if isTouch then task.spawn(tryAuto) else pcall(mouse1click) end
        end
    end
end)

-- SOUND RENDER
RunService:BindToRenderStep("SpectreSound", 1002, function()
    local cam = getCam()
    if not cam then return end
    local now = tick()
    for k, s in pairs(SoundRings) do
        local age = now - s.time
        if age > Config.SoundDuration or not Config.SoundESP then
            if s.frame then s.frame:Destroy() end
            SoundRings[k] = nil
        else
            if not s.frame then
                local f = Instance.new("Frame")
                f.AnchorPoint = Vector2.new(0.5, 0.5)
                f.BackgroundTransparency = 1
                f.ZIndex = 3
                f.Parent = soundFolder
                Instance.new("UICorner", f).CornerRadius = UDim.new(1, 0)
                s.stroke = Instance.new("UIStroke", f)
                s.stroke.Thickness = 2
                s.frame = f
            end
            local sp, on = cam:WorldToViewportPoint(s.pos)
            if on and sp.Z > 0 then
                local sz = 16 + 60 * (age / math.max(Config.SoundDuration, 0.1))
                s.frame.Size = UDim2.fromOffset(sz, sz)
                s.frame.Position = UDim2.fromOffset(sp.X, sp.Y)
                s.stroke.Color = Config.SoundColor
                s.stroke.Transparency = age / math.max(Config.SoundDuration, 0.1)
                s.frame.Visible = true
            else s.frame.Visible = false end
        end
    end
end)

print("[SpectreMain] loaded. mode=" .. MODE .. " Drawing=" .. tostring(hasDrawing))