--[[ SpectreHub Main — v80.1
  - Restores v76 working ESP (Frame boxes, Highlight chams, FogNoise Sound ESP)
  - Adds: Weapon ESP, Corner box style, Tracers, Skeleton, Off-screen arrows, LKL,
    Ally colors/Show All, Rules.Health/Head, Viewmodel chams/offset, Skins, Lighting,
    Triggerbot, FOV follow target, nil-safe everything
]]

print("[SpectreMain] starting")

local UI_URL = "https://raw.githubusercontent.com/phasma000/RO/refs/heads/main/ui.lua"

local ok, err = pcall(function()
    local src = game:HttpGet(UI_URL)
    if type(src) ~= "string" then error("HttpGet returned: " .. type(src)) end
    local chunk, loadErr = loadstring(src)
    if not chunk then error("loadstring failed: " .. tostring(loadErr)) end
    chunk()
end)
if not ok then
    warn("[SpectreMain] UI load failed: " .. tostring(err))
    return
end

task.wait(0.3)
local Config = _G.SpectreConfig
if not Config then
    warn("[SpectreMain] _G.SpectreConfig not set. Abort.")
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

local CombatFolder = RS:FindFirstChild("Combat")
local BodyIndex, Rules
pcall(function()
    if CombatFolder then BodyIndex = require(CombatFolder:WaitForChild("BodyIndex", 2)) end
end)
pcall(function()
    if CombatFolder then Rules = require(CombatFolder:WaitForChild("Rules", 2)) end
end)

local isTouch = UIS.TouchEnabled
local isGamepad = UIS.GamepadEnabled
local MODE = (_G.SpectreUI and _G.SpectreUI.mode) or "FFA"
local function isRanked() return MODE == "Ranked" end

-- ==========================================
-- TEAM DETECTION (OVSide / OV_T1 / OV_T2 + TeamId fallback)
-- ==========================================
local teamCache = {}
local function getTeamSet(side)
    if side ~= 1 and side ~= 2 then return nil end
    local cached = teamCache[side]
    local raw = workspace:GetAttribute("OV_T" .. side)
    if cached and cached.raw == raw then return cached.set end
    local set = nil
    if type(raw) == "string" then
        local okJ, arr = pcall(HS.JSONDecode, HS, raw)
        if okJ and type(arr) == "table" then
            set = {}
            if #arr > 0 then
                for _, v in ipairs(arr) do
                    local n = tonumber(v)
                    if n then set[n] = true end
                end
            else
                for k in pairs(arr) do
                    local n = tonumber(k)
                    if n then set[n] = true end
                end
            end
        end
    end
    teamCache[side] = { raw = raw, set = set }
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
    local myTeam = LP:GetAttribute("TeamId")
    local theirTeam = player:GetAttribute("TeamId")
    return myTeam and theirTeam and myTeam == theirTeam
end

-- ==========================================
-- CORE HELPERS (nil-safe)
-- ==========================================
local SoftMaterials = {
    [Enum.Material.Wood] = true, [Enum.Material.WoodPlanks] = true, [Enum.Material.Plaster] = true,
    [Enum.Material.Cardboard] = true, [Enum.Material.Fabric] = true, [Enum.Material.Carpet] = true,
    [Enum.Material.Leather] = true, [Enum.Material.Glass] = true
}

local isAiming, lockedTarget, lastShot = false, nil, 0
local function getCam()
    local c = workspace.CurrentCamera
    if c and c:IsA("Camera") then return c end
    return nil
end

local function getRealHead(model)
    if not model then return nil end
    if Rules and Rules.Head then
        local okH, h = pcall(Rules.Head, model)
        if okH and h and h:IsA("BasePart") then return h end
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
        local okH, hp = pcall(Rules.HealthFor, hum)
        if okH and type(hp) == "number" and hp > 0 then return hp end
    end
    return math.max(hum.MaxHealth or 100, 1)
end

local function hasLineOfSight(cam, targetPos, targetModel)
    if not cam or not targetPos then return false end
    local origin = cam.CFrame.Position
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.RespectCanCollide = true
    local ignore = { cam }
    if LP.Character then table.insert(ignore, LP.Character) end
    for _ = 1, 8 do
        params.FilterDescendantsInstances = ignore
        local result = workspace:Raycast(origin, targetPos - origin, params)
        if not result then return true end
        local inst = result.Instance
        if targetModel and inst:IsDescendantOf(targetModel) then return true end
        if SoftMaterials[inst.Material] then table.insert(ignore, inst)
        else return false end
    end
    return false
end

local function to_pos(v)
    local t = typeof(v)
    if t == "CFrame" then return v.Position end
    if t == "Vector3" then return v end
    return nil
end
local function hit_pos(hit)
    if hit == nil then return nil end
    if typeof(hit) == "Vector3" then return hit end
    local okP, p = pcall(function() return hit.Position end)
    if okP and typeof(p) == "Vector3" then return p end
    return nil
end
local function is_finite_v3(v)
    return v and v.X == v.X and v.Y == v.Y and v.Z == v.Z
        and math.abs(v.X) < 1e6 and math.abs(v.Y) < 1e6 and math.abs(v.Z) < 1e6
end

-- ==========================================
-- MODULES / TRACKED MODELS / BODY INDEX
-- ==========================================
local function canonical_uid(model)
    if not model then return nil end
    if BodyIndex and BodyIndex.idOf then
        local okI, id = pcall(BodyIndex.idOf, model)
        if okI and type(id) == "number" and id > 0 then return id end
    end
    local attr = model:GetAttribute("UserId")
    return type(attr) == "number" and attr or nil
end

local trackedModels = {}
for _, m in ipairs(CS:GetTagged("Animated3P")) do
    if m:IsA("Model") then trackedModels[m] = true end
end
CS:GetInstanceAddedSignal("Animated3P"):Connect(function(m)
    if m:IsA("Model") then trackedModels[m] = true end
end)
CS:GetInstanceRemovedSignal("Animated3P"):Connect(function(m)
    trackedModels[m] = nil
end)

local function getBodyFolder()
    if BodyIndex and BodyIndex.folder then
        local okF, f = pcall(BodyIndex.folder)
        if okF and f and f.Parent then return f end
    end
    return nil
end

local function bodyOwnerOf(model)
    if not model then return nil end
    if BodyIndex and BodyIndex.ownerOf then
        local okO, o = pcall(BodyIndex.ownerOf, model)
        if okO and o then return o end
    end
    local uid = canonical_uid(model)
    if uid then return Players:GetPlayerByUserId(uid) end
    return nil
end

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
    local p = Players:GetPlayerByUserId(uid)
    if p and p.Character then return p.Character end
    return nil
end

local function plausible_pos(cam, p)
    if not cam or not is_finite_v3(p) then return false end
    local c = cam.CFrame.Position
    return (p - c).Magnitude < 1500 and math.abs(p.Y - c.Y) < 300
end

local function getAimPoint(model, partName)
    if not model then return nil end
    if partName == "Head" then
        local h = getRealHead(model)
        return h and h:IsA("BasePart") and h.Position or nil
    elseif partName == "Torso" then
        local t = model:FindFirstChild("UpperTorso") or model:FindFirstChild("Torso")
            or model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
        return t and t:IsA("BasePart") and t.Position or nil
    else
        local r = model.PrimaryPart or model:FindFirstChild("HumanoidRootPart")
        return r and r:IsA("BasePart") and r.Position or nil
    end
end

-- ==========================================
-- FOG DB + SOUND ESP (v76 working FogNoise + FogUpdate)
-- ==========================================
local FogDB, SoundRings = {}, {}
local sound_counter = 0

local function parse_sound_payload(a)
    local uid, pos
    for i = 1, a.n do
        local v = a[i]
        if not uid and type(v) == "number" and v > 0 and v == math.floor(v)
            and Players:GetPlayerByUserId(v) then uid = v
        elseif not pos then
            local p = to_pos(v)
            if p then pos = p end
        end
    end
    return uid, pos
end

task.defer(function()
    local Combat = RS:WaitForChild("Combat", 10)
    if not Combat then return end
    local FogUpdate = Combat:WaitForChild("FogUpdate", 5)
    if FogUpdate then
        FogUpdate.OnClientEvent:Connect(function(...)
            local a = table.pack(...)
            local userId, cf, _, vel = a[1], a[2], a[3], a[4]
            if type(userId) == "number" and typeof(cf) == "CFrame" then
                FogDB[userId] = {
                    pos = cf.Position,
                    vel = typeof(vel) == "Vector3" and vel or Vector3.zero,
                    time = workspace.DistributedGameTime,
                    lastSeen = tick()
                }
            end
        end)
    end
    local FogNoise = Combat:WaitForChild("FogNoise", 5)
    if FogNoise then
        FogNoise.OnClientEvent:Connect(function(...)
            local a = table.pack(...)
            if not Config.SoundESP then return end
            local uid, pos = parse_sound_payload(a)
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
            local key = uid and ("u" .. tostring(uid)) or ("n" .. tostring(sound_counter))
            if not uid then sound_counter = sound_counter + 1 end
            local ring = SoundRings[key]
            if ring then
                ring.pos = pos
                ring.time = tick()
            else
                SoundRings[key] = { pos = pos, time = tick(), uid = uid }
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

-- ==========================================
-- TARGET LIST (v76 sources + BodyIndex)
-- ==========================================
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
            if aim and not plausible_pos(cam, aim) then aim = nil end
            if not aim then aim = getAimPoint(model, "Head") end
        end
        if not aim and from_fog then
            local d = FogDB[uid]
            if d and tick() - d.lastSeen < 4 then
                local el = math.clamp(workspace.DistributedGameTime - d.time, 0, 0.4)
                local p = d.pos + d.vel * el + Vector3.new(0, 1.5, 0)
                if plausible_pos(cam, p) then aim = p end
            end
        end
        if aim then
            seen[uid] = true
            table.insert(list, {
                uid = uid, aim = aim, model = model,
                teammate = isTeammate(player), player = player, from_fog = from_fog
            })
        end
    end

    -- 1. Tracked models
    for m in pairs(trackedModels) do
        if m:IsA("Model") then
            local uid = canonical_uid(m)
            local owner = bodyOwnerOf(m)
            if not uid and owner then uid = owner.UserId end
            if uid then add(uid, m, owner or Players:GetPlayerByUserId(uid), false) end
        end
    end
    -- 2. BodyIndex folder
    local folder = getBodyFolder()
    if folder then
        for _, m in ipairs(folder:GetChildren()) do
            if m:IsA("Model") then
                local uid = canonical_uid(m)
                local owner = bodyOwnerOf(m)
                if not uid and owner then uid = owner.UserId end
                if uid then add(uid, m, owner or Players:GetPlayerByUserId(uid), false) end
            end
        end
    end
    -- 3. Players characters
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LP then
            add(p.UserId, getModelForUser(p.UserId) or p.Character, p, false)
        end
    end
    -- 4. FogDB
    if allow_fog ~= false then
        for uid in pairs(FogDB) do
            if not seen[uid] then
                add(uid, getModelForUser(uid), Players:GetPlayerByUserId(uid), true)
            end
        end
    end
    return list
end

local function filter_team(list, teamCheck)
    if not teamCheck then return list end
    local out = {}
    for _, t in ipairs(list) do
        if not t.teammate then table.insert(out, t) end
    end
    return out
end

-- ==========================================
-- SHOT HOOK + TRACERS + RECOIL
-- ==========================================
local silent_redirect, ShotLineRef

local function classify_shot(args, cam)
    local origin, dir = args[1], args[2]
    if typeof(origin) ~= "CFrame" or typeof(dir) ~= "Vector3" then return nil end
    if dir.Magnitude < 1e-3 or not is_finite_v3(dir) then return nil end
    local look = cam.CFrame.LookVector
    local d_world = dir.Unit:Dot(look)
    local d_local = origin:VectorToWorldSpace(dir).Unit:Dot(look)
    local d_cf = origin.LookVector:Dot(look)
    local mode, best = nil, 0.7
    if d_world > best then mode, best = "world", d_world end
    if d_local > best then mode, best = "local", d_local end
    if d_cf > best then mode, best = "cframe", d_cf end
    return mode
end

local function shot_direction(args, mode)
    local origin, dir = args[1], args[2]
    if mode == "world" then return dir.Unit end
    if mode == "local" then return origin:VectorToWorldSpace(dir).Unit end
    if mode == "cframe" then return origin.LookVector end
    return nil
end

local function draw_tracer(args, res, mode, aimed)
    local origin = to_pos(args[1])
    if not origin then return end
    local cam = getCam()
    local end_pos = hit_pos(res[1])
    if not end_pos then
        local d = mode and shot_direction(args, mode)
        if aimed then end_pos = aimed
        elseif d then end_pos = origin + d * 500
        elseif cam then end_pos = origin + cam.CFrame.LookVector * 500
        else return end
    end
    local start = origin
    if cam then
        local cf = cam.CFrame
        start = origin + cf.RightVector * 0.6 - cf.UpVector * 0.5 + cf.LookVector * 1.5
    end
    local dist = (end_pos - start).Magnitude
    if dist < 1 then return end
    if dist > 1500 then end_pos = start + (end_pos - start).Unit * 1500; dist = 1500 end
    local part = Instance.new("Part")
    part.Anchored = true; part.CanCollide = false; part.CanQuery = false; part.CanTouch = false
    part.Material = Enum.Material.Neon
    part.Color = Config.BulletTracerColor
    part.Transparency = 0.2
    part.Size = Vector3.new(0.2, 0.2, dist)
    part.CFrame = CFrame.lookAt(start, end_pos) * CFrame.new(0, 0, -dist / 2)
    part.Parent = workspace
    TweenService:Create(part, TweenInfo.new(Config.TracerDuration), { Transparency = 1 }):Play()
    Debris:AddItem(part, Config.TracerDuration + 0.1)
end

task.defer(function()
    local okS, ShotLine = pcall(function()
        local fp = RS:WaitForChild("FirstPerson", 5)
        if not fp then return nil end
        local sl = fp:WaitForChild("ShotLine", 5)
        return sl and require(sl)
    end)
    if not (okS and type(ShotLine) == "table" and type(ShotLine.fire) == "function") then
        warn("[Spectre] ShotLine module not found")
        return
    end
    ShotLineRef = ShotLine
    local old_fire
    local function wrapped(...)
        local args = table.pack(...)
        local cam = getCam()
        local mode = cam and classify_shot(args, cam) or nil
        local aimed = nil
        if Config.SilentAim and silent_redirect then
            local ok_s, r = pcall(silent_redirect, args, mode)
            if ok_s then aimed = r end
        end
        local res = table.pack(old_fire(table.unpack(args, 1, args.n)))
        if Config.BulletTracers then
            task.spawn(pcall, draw_tracer, args, res, mode, aimed)
        end
        return table.unpack(res, 1, res.n)
    end
    if hookfunction then old_fire = hookfunction(ShotLine.fire, wrapped)
    else old_fire = ShotLine.fire; ShotLine.fire = wrapped end
    print("[SpectreMain] ShotLine hooked")
end)

task.defer(function()
    local okR, Rec = pcall(function()
        local fp = RS:WaitForChild("FirstPerson", 5)
        if not fp then return nil end
        local r = fp:WaitForChild("Recoil", 5)
        return r and require(r)
    end)
    if not (okR and Rec and hookfunction) then return end
    local orig = {}
    orig.Angles = hookfunction(Rec.Angles, function(self, t)
        if Config.NoRecoil then return 0, 0, 1 end
        return orig.Angles(self, t)
    end)
    orig.Value = hookfunction(Rec.Value, function(self, t)
        if Config.NoRecoil then return 0, 0, 0, 1, 0, 0 end
        return orig.Value(self, t)
    end)
    orig.Shot = hookfunction(Rec.Shot, function(self, t)
        if Config.NoRecoil then return 0 end
        return orig.Shot(self, t)
    end)
end)

-- DEVICE / TINT / ANTIAFK
local function applyDevice()
    task.defer(function()
        pcall(function()
            LP:SetAttribute("Platform", Config.Device)
            local Combat = RS:FindFirstChild("Combat")
            if Combat then
                local DeviceRemote = Combat:FindFirstChild("BhZa9UETwm")
                if DeviceRemote and DeviceRemote:IsA("RemoteEvent") then
                    local osStr = Config.Device == "PC" and "Windows"
                        or (Config.Device == "Mobile" and "Android" or "Xbox")
                    DeviceRemote:FireServer("Device", Config.Device, osStr)
                end
            end
        end)
    end)
end
task.defer(function() while task.wait(5) do if Config.DeviceSpoof then applyDevice() end end end)
task.defer(function()
    while task.wait(1) do
        if Config.ClearTint then
            pcall(function()
                Lighting.FogEnd = 100000; Lighting.FogStart = 0
                local cam = workspace.CurrentCamera
                if cam then
                    for _, v in ipairs(cam:GetChildren()) do
                        if v:IsA("ColorCorrectionEffect") or v:IsA("BlurEffect") then v:Destroy() end
                    end
                end
                for _, v in ipairs(Lighting:GetChildren()) do
                    if v:IsA("ColorCorrectionEffect") or v:IsA("BlurEffect") then v:Destroy() end
                end
            end)
        end
    end
end)
LP.Idled:Connect(function()
    if Config.AntiAFK then
        VU:CaptureController()
        VU:ClickButton2(Vector2.new())
    end
end)

-- ==========================================
-- ESP + CHAMS + LKL + SKELETON + ARROWS (v76 working base + extras)
-- ==========================================
local ScreenGuiESP = Instance.new("ScreenGui")
ScreenGuiESP.Name = "SpectreHub_ESP"
ScreenGuiESP.ResetOnSpawn = false
ScreenGuiESP.IgnoreGuiInset = true
local okp = pcall(function() ScreenGuiESP.Parent = CG end)
if not okp or not ScreenGuiESP.Parent then ScreenGuiESP.Parent = LP:WaitForChild("PlayerGui") end

local espFolder = Instance.new("Folder", ScreenGuiESP)
local soundFolder = Instance.new("Folder", ScreenGuiESP)
local espCache = {}
local lklCache = {}
local lklEntries = {}
local arrowCache = {}

local hasDrawing = pcall(function() return Drawing and Drawing.new end)
local function newDrawing(kind, props)
    if not hasDrawing then return nil end
    local okD, d = pcall(function() return Drawing.new(kind) end)
    if not okD or not d then return nil end
    if props then
        for k, v in pairs(props) do pcall(function() d[k] = v end) end
    end
    return d
end

local R6_PARTS = { "Head", "Torso", "Right Arm", "Left Arm", "Right Leg", "Left Leg" }
local function bodyBounds(model)
    if not model then return nil end
    local minY, maxY = math.huge, -math.huge
    for _, name in ipairs(R6_PARTS) do
        local p = model:FindFirstChild(name)
        if p and p:IsA("BasePart") then
            minY = math.min(minY, p.Position.Y - p.Size.Y * 0.5)
            maxY = math.max(maxY, p.Position.Y + p.Size.Y * 0.5)
        end
    end
    if minY == math.huge then return nil end
    return minY, maxY
end

local function skeletonJoints(model)
    if not model then return nil end
    local head = getRealHead(model)
    local torso = model:FindFirstChild("Torso") or model:FindFirstChild("UpperTorso")
    if not head or not torso then return nil end
    local joints = { { head.Position, torso.Position } }
    for _, name in ipairs({ "Right Arm", "Left Arm", "Right Leg", "Left Leg" }) do
        local p = model:FindFirstChild(name)
        if p and p:IsA("BasePart") then
            local up = p.CFrame.UpVector
            local half = p.Size.Y * 0.5
            local top = p.Position + up * half
            local bottom = p.Position - up * half
            joints[#joints + 1] = { torso.Position, top }
            joints[#joints + 1] = { top, bottom }
        end
    end
    return joints
end

local function destroyESP(uid)
    local c = espCache[uid]
    if c then
        if c.holder then c.holder:Destroy() end
        if c.cham then c.cham:Destroy() end
        if c.skelLines then
            for _, ln in ipairs(c.skelLines) do pcall(function() ln:Remove() end) end
        end
        if c.arrow and c.arrow.Remove then pcall(function() c.arrow:Remove() end) end
        espCache[uid] = nil
    end
    local lk = lklCache[uid]
    if lk then
        if lk.holder then lk.holder:Destroy() end
        if lk.skelLines then
            for _, ln in ipairs(lk.skelLines) do pcall(function() ln:Remove() end) end
        end
        lklCache[uid] = nil
    end
    local ar = arrowCache[uid]
    if ar and ar.Remove then pcall(function() ar:Remove() end) end
    arrowCache[uid] = nil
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

    -- 8 corner lines for Corner style
    local corners = {}
    for i = 1, 8 do
        local cf = Instance.new("Frame")
        cf.BackgroundTransparency = 0
        cf.BorderSizePixel = 0
        cf.Visible = false
        cf.ZIndex = 5
        cf.Parent = holder
        corners[i] = cf
    end

    local name = Instance.new("TextLabel")
    name.Size = UDim2.new(1, 0, 0, 15)
    name.Position = UDim2.new(0, 0, 0, -16)
    name.BackgroundTransparency = 1
    name.TextStrokeTransparency = 0
    name.TextSize = 12
    name.Font = Enum.Font.Code
    name.Parent = holder

    local wpn = Instance.new("TextLabel")
    wpn.Size = UDim2.new(1, 0, 0, 15)
    wpn.Position = UDim2.new(0, 0, 0, -31)
    wpn.BackgroundTransparency = 1
    wpn.TextStrokeTransparency = 0
    wpn.TextSize = 11
    wpn.Font = Enum.Font.Code
    wpn.Parent = holder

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

    -- Tracer line (Frame rotated)
    local tracer = Instance.new("Frame")
    tracer.AnchorPoint = Vector2.new(0, 0.5)
    tracer.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    tracer.BorderSizePixel = 0
    tracer.Height = 1
    tracer.ZIndex = 4
    tracer.Visible = false
    tracer.Parent = espFolder

    local cham = Instance.new("Highlight")
    cham.Enabled = false
    cham.OutlineColor = Color3.fromRGB(255, 255, 255)
    cham.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    cham.Parent = espFolder

    espCache[uid] = {
        holder = holder, box = box, corners = corners, name = name, wpn = wpn,
        dist = dist, hpBg = hpBg, hp = hp, tracer = tracer, cham = cham,
        skelLines = {}, lastSeen = tick()
    }
end

local function createLKL(uid)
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
    hp.BackgroundColor3 = Color3.fromRGB(255, 200, 60)
    hp.BorderSizePixel = 0
    hp.Parent = hpBg

    lklCache[uid] = {
        holder = holder, box = box, name = name, dist = dist,
        hpBg = hpBg, hp = hp, skelLines = {}
    }
end

local function drawArrow(uid, worldPos, color, vp, center)
    local ar = arrowCache[uid]
    if not ar then
        ar = newDrawing("Triangle", { Thickness = 1, Filled = true, Visible = false })
        if ar then arrowCache[uid] = ar end
    end
    if not ar then return end
    local sp = workspace.CurrentCamera:WorldToViewportPoint(worldPos)
    if sp.Z <= 0 then
        ar.Visible = false
        return
    end
    if sp.X > 0 and sp.X < vp.X and sp.Y > 0 and sp.Y < vp.Y then
        ar.Visible = false
        return
    end
    local dir = Vector2.new(sp.X, sp.Y) - center
    local dx, dy = dir.X, dir.Y
    if math.abs(dx) < 1 then dx = 1 end
    if math.abs(dy) < 1 then dy = 1 end
    local margin = 46
    local scale = math.min((center.X - margin) / math.abs(dx), (center.Y - margin) / math.abs(dy))
    local tipX, tipY = center.X + dx * scale, center.Y + dy * scale
    local ang = math.atan2(dy, dx)
    local size = 11
    local a1, a2 = ang + math.rad(150), ang - math.rad(150)
    ar.PointA = Vector2.new(tipX, tipY)
    ar.PointB = Vector2.new(tipX + math.cos(a1) * size, tipY + math.sin(a1) * size)
    ar.PointC = Vector2.new(tipX + math.cos(a2) * size, tipY + math.sin(a2) * size)
    ar.Color = color
    ar.Visible = true
end

local function updateTracerFrame(tracer, vp, targetX, targetY, color)
    if not tracer then return end
    local fromX, fromY = vp.X / 2, vp.Y
    local dx = targetX - fromX
    local dy = targetY - fromY
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 1 then
        tracer.Visible = false
        return
    end
    tracer.Visible = true
    tracer.BackgroundColor3 = color
    tracer.Position = UDim2.fromOffset(fromX, fromY)
    tracer.Size = UDim2.new(0, len, 0, 1)
    tracer.Rotation = math.deg(math.atan2(dy, dx))
end

local function renderESP(cam)
    local activeUIDs = {}
    local v = cam.ViewportSize
    local center = v / 2
    local ranked = isRanked()
    local targets = filter_team(get_targets(not ranked), Config.TeamCheck)
    local SPM = (Rules and Rules.StudsPerMetre) or 4
    local now = os.clock()

    for _, t in ipairs(targets) do
        local model = t.model
        local has_model = model ~= nil
        activeUIDs[t.uid] = true
        if not espCache[t.uid] then createESP(t.uid) end
        local c = espCache[t.uid]
        c.lastSeen = tick()

        -- CHAMS (v76 Highlight — works even if ESP boxes off)
        if c.cham then
            if has_model and Config.Chams then
                c.cham.Enabled = true
                c.cham.FillColor = t.teammate and Config.AllyColor or Config.ChamsColor
                c.cham.FillTransparency = Config.ChamsTransparency
                if c.cham.Adornee ~= model then c.cham.Adornee = model end
            else
                c.cham.Enabled = false
            end
        end

        -- LKL record while visible
        if has_model then
            local rootPart = model.PrimaryPart or model:FindFirstChild("HumanoidRootPart")
            local headPart = getRealHead(model)
            if rootPart and headPart then
                local hum = model:FindFirstChildOfClass("Humanoid")
                local hpFrac = 1
                if hum then
                    hpFrac = math.clamp(hum.Health / getMaxHealth(hum), 0, 1)
                end
                local minY, maxY = bodyBounds(model)
                local e = lklEntries[t.uid]
                if not e then
                    e = { name = (t.player and t.player.DisplayName) or model.Name }
                    lklEntries[t.uid] = e
                end
                e.pos = rootPart.Position
                e.at = now
                e.hpFrac = hpFrac
                if minY then
                    e.botY = minY
                    e.topY = maxY
                end
                if Config.Skeleton then e.joints = skeletonJoints(model) end
                e.teammate = t.teammate
            end
        end

        if not Config.ESP or (ranked and Config.ModeStrict and not has_model) then
            c.holder.Visible = false
            if c.tracer then c.tracer.Visible = false end
            c.hpBg.Visible = false
            if c.cham then c.cham.Enabled = false end
            continue
        end
        if not model then
            c.holder.Visible = false
            if c.tracer then c.tracer.Visible = false end
            continue
        end

        local root = model.PrimaryPart or model:FindFirstChild("HumanoidRootPart")
        local head = getRealHead(model)
        if not (root and head) then
            c.holder.Visible = false
            if c.tracer then c.tracer.Visible = false end
            continue
        end

        local dd = math.floor((cam.CFrame.Position - root.Position).Magnitude / SPM)
        if dd > Config.ESPMaxDist then
            c.holder.Visible = false
            if c.tracer then c.tracer.Visible = false end
            continue
        end

        local headHeight = head.Position.Y - root.Position.Y
        if headHeight < 0.3 or headHeight > 4 then
            c.holder.Visible = false
            if c.tracer then c.tracer.Visible = false end
            continue
        end
        local topWorld = head.Position + Vector3.new(0, headHeight * 0.25, 0)
        local botWorld = root.Position - Vector3.new(0, headHeight * 1.1, 0)
        local spTop, onTop = cam:WorldToViewportPoint(topWorld)
        local spBot, onBot = cam:WorldToViewportPoint(botWorld)

        if onTop and onBot and spTop.Z > 0 and spBot.Z > 0 then
            local h = math.abs(spTop.Y - spBot.Y)
            local w = h * 0.55
            local x, y = spTop.X - w / 2, spTop.Y
            local onscreen = x + w > 0 and x < v.X and y + h > 0 and y < v.Y
            if onscreen then
                c.holder.Visible = true
                c.holder.Position = UDim2.new(0, x, 0, y)
                c.holder.Size = UDim2.new(0, w, 0, h)

                local baseCol = t.teammate and Config.AllyColor or Config.ESPColor
                local warn = Config.Warnings and dd <= Config.ProximityDist
                local col = warn and Color3.fromRGB(255, 0, 0) or baseCol

                -- Box Style
                if Config.BoxStyle == "Corner" then
                    c.box.Visible = false
                    local cl = math.min(w, h) * 0.25
                    local tSize = 2
                    local rects = {
                        { 0, 0, cl, tSize }, { 0, 0, tSize, cl },
                        { w - cl, 0, cl, tSize }, { w - tSize, 0, tSize, cl },
                        { 0, h - tSize, cl, tSize }, { 0, h - cl, tSize, cl },
                        { w - cl, h - tSize, cl, tSize }, { w - tSize, h - cl, tSize, cl },
                    }
                    for i = 1, 8 do
                        local cf = c.corners[i]
                        if cf then
                            local r = rects[i]
                            cf.Visible = true
                            cf.BackgroundColor3 = col
                            cf.Size = UDim2.new(0, r[3], 0, r[4])
                            cf.Position = UDim2.new(0, r[1], 0, r[2])
                        end
                    end
                else
                    for i = 1, 8 do
                        if c.corners[i] then c.corners[i].Visible = false end
                    end
                    c.box.Visible = true
                    c.box.Size = UDim2.new(1, 0, 1, 0)
                    c.box.BackgroundColor3 = col
                    c.box.BorderColor3 = col
                end

                c.name.Visible = Config.ESPName
                c.name.Text = (t.player and t.player.DisplayName) or model.Name
                c.name.TextColor3 = col

                c.wpn.Visible = Config.ESPWeapon
                local wpnAttr = model:GetAttribute("Weapon3P") or model:GetAttribute("Weapon")
                c.wpn.Text = wpnAttr and tostring(wpnAttr) or ""
                c.wpn.TextColor3 = col

                c.dist.Visible = Config.ESPDistance
                c.dist.Text = dd .. "m"
                c.dist.TextColor3 = col

                local hum = model:FindFirstChildOfClass("Humanoid")
                c.hpBg.Visible = Config.ESPHealth and hum ~= nil
                if hum then
                    local frac = math.clamp(hum.Health / getMaxHealth(hum), 0, 1)
                    c.hp.Size = UDim2.new(1, 0, frac, 0)
                    c.hp.BackgroundColor3 = frac > 0.5 and Color3.fromRGB(120, 240, 120)
                        or (frac > 0.25 and Color3.fromRGB(240, 200, 60) or Color3.fromRGB(240, 60, 60))
                end

                if Config.ESPTracers then
                    updateTracerFrame(c.tracer, v, spBot.X, y + h, col)
                elseif c.tracer then
                    c.tracer.Visible = false
                end

                -- Skeleton (Drawing)
                if Config.Skeleton and hasDrawing then
                    local joints = skeletonJoints(model)
                    local lines = c.skelLines
                    if joints then
                        while #lines < #joints do
                            lines[#lines + 1] = newDrawing("Line", { Thickness = Config.SkeletonThickness, Visible = false })
                        end
                        for i = 1, #joints do
                            local ln = lines[i]
                            if ln then
                                local a = cam:WorldToViewportPoint(joints[i][1])
                                local b = cam:WorldToViewportPoint(joints[i][2])
                                if a.Z > 0 or b.Z > 0 then
                                    ln.From = Vector2.new(a.X, a.Y)
                                    ln.To = Vector2.new(b.X, b.Y)
                                    ln.Color = col
                                    ln.Thickness = Config.SkeletonThickness
                                    ln.Visible = true
                                else
                                    ln.Visible = false
                                end
                            end
                        end
                        for i = #joints + 1, #lines do
                            if lines[i] then lines[i].Visible = false end
                        end
                    else
                        for _, ln in ipairs(lines) do ln.Visible = false end
                    end
                else
                    for _, ln in ipairs(c.skelLines) do ln.Visible = false end
                end
            else
                c.holder.Visible = false
                if c.tracer then c.tracer.Visible = false end
                for _, ln in ipairs(c.skelLines) do ln.Visible = false end
            end
        else
            c.holder.Visible = false
            if c.tracer then c.tracer.Visible = false end
            for _, ln in ipairs(c.skelLines) do ln.Visible = false end
        end
    end

    -- Cleanup ESP cache for missing uids
    for uid, c in pairs(espCache) do
        if not activeUIDs[uid] then
            if tick() - c.lastSeen > 1 then
                destroyESP(uid)
            else
                c.holder.Visible = false
                if c.tracer then c.tracer.Visible = false end
                if c.cham then c.cham.Enabled = false end
                for _, ln in ipairs(c.skelLines) do ln.Visible = false end
            end
        end
    end

    -- LKL (Last Known Location) + Offscreen arrows
    for uid, e in pairs(lklEntries) do
        local seenNow = activeUIDs[uid]
        local age = now - e.at
        local expired = age > Config.LKLDuration
        if Config.LKL and not seenNow and not expired and e.pos and e.topY then
            if not lklCache[uid] then createLKL(uid) end
            local lk = lklCache[uid]
            local topVp = cam:WorldToViewportPoint(Vector3.new(e.pos.X, e.topY, e.pos.Z))
            local botVp = cam:WorldToViewportPoint(Vector3.new(e.pos.X, e.botY, e.pos.Z))
            local h = math.abs(botVp.Y - topVp.Y)
            if h >= 4 and (topVp.Z > 0 or botVp.Z > 0) then
                local w = h * 0.55
                local x, y = ((topVp.X + botVp.X) / 2) - w / 2, topVp.Y
                lk.holder.Visible = true
                lk.holder.Position = UDim2.new(0, x, 0, y)
                lk.holder.Size = UDim2.new(0, w, 0, h)
                lk.box.Size = UDim2.new(1, 0, 1, 0)
                lk.box.BackgroundColor3 = Config.LKLColor
                lk.box.BorderColor3 = Config.LKLColor
                lk.name.Visible = Config.ESPName
                lk.name.Text = string.format("%s %.0fs", e.name or "?", age)
                lk.name.TextColor3 = Config.LKLColor
                lk.dist.Visible = Config.ESPDistance
                lk.dist.Text = math.floor((cam.CFrame.Position - e.pos).Magnitude / SPM) .. "m"
                lk.dist.TextColor3 = Config.LKLColor
                lk.hpBg.Visible = Config.ESPHealth
                lk.hp.Size = UDim2.new(1, 0, e.hpFrac or 1, 0)
                lk.hp.BackgroundColor3 = Config.LKLColor

                if Config.Skeleton and e.joints and hasDrawing then
                    local lines = lk.skelLines
                    while #lines < #e.joints do
                        lines[#lines + 1] = newDrawing("Line", { Thickness = Config.SkeletonThickness, Visible = false })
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
                            else
                                ln.Visible = false
                            end
                        end
                    end
                else
                    for _, ln in ipairs(lk.skelLines) do ln.Visible = false end
                end
            else
                lk.holder.Visible = false
                for _, ln in ipairs(lk.skelLines) do ln.Visible = false end
            end
        else
            local lk = lklCache[uid]
            if lk then
                lk.holder.Visible = false
                for _, ln in ipairs(lk.skelLines) do ln.Visible = false end
            end
            if expired then
                lklEntries[uid] = nil
                destroyESP(uid)
            end
        end

        -- Offscreen arrows (live or LKL)
        if Config.OffscreenArrows and hasDrawing and e.pos then
            local isOff = false
            if seenNow then
                local sp = cam:WorldToViewportPoint(e.pos)
                isOff = sp.Z > 0 and (sp.X < 0 or sp.X > v.X or sp.Y < 0 or sp.Y > v.Y)
            elseif Config.LKL and not expired then
                local sp = cam:WorldToViewportPoint(e.pos)
                isOff = sp.Z ~= 0 and (sp.X < 0 or sp.X > v.X or sp.Y < 0 or sp.Y > v.Y)
            end
            if isOff then
                local col = seenNow and (e.teammate and Config.AllyColor or Config.ArrowColor) or Config.LKLColor
                drawArrow(uid, e.pos, col, v, center)
            else
                local ar = arrowCache[uid]
                if ar then ar.Visible = false end
            end
        else
            local ar = arrowCache[uid]
            if ar then ar.Visible = false end
        end
    end
end

Players.PlayerRemoving:Connect(function(p)
    local uid = p.UserId
    FogDB[uid] = nil
    local s = SoundRings[uid]
    if s then
        if s.frame then s.frame:Destroy() end
        SoundRings[uid] = nil
    end
    if lockedTarget == uid then lockedTarget = nil end
    destroyESP(uid)
    lklEntries[uid] = nil
end)

RunService:BindToRenderStep("SpectreESP", 1001, function()
    local cam = getCam()
    if not cam then return end
    pcall(renderESP, cam)
end)

-- ==========================================
-- SOUND ESP RENDER (v76 exact working)
-- ==========================================
RunService:BindToRenderStep("SpectreSound", 1002, function()
    local cam = getCam()
    if not cam then return end
    local now = tick()
    local life = math.max(Config.SoundDuration or 1.5, 0.1)
    for key, s in pairs(SoundRings) do
        local age = now - s.time
        if age > life or not Config.SoundESP then
            if s.frame then s.frame:Destroy() end
            SoundRings[key] = nil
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
                local sz = 16 + 60 * (age / life)
                s.frame.Size = UDim2.fromOffset(sz, sz)
                s.frame.Position = UDim2.fromOffset(sp.X, sp.Y)
                s.stroke.Color = Config.SoundColor
                s.stroke.Transparency = age / life
                s.frame.Visible = true
            else
                s.frame.Visible = false
            end
        end
    end
end)

-- ==========================================
-- AIMBOT + SILENT + FOV FOLLOW
-- ==========================================
local function getClosestTarget(cam)
    if not cam then return nil end
    local center = cam.ViewportSize / 2 + Config.AimbotFOVOffset
    local best, best_d, locked = nil, Config.AimbotFOV, nil
    local targets = filter_team(get_targets(not isRanked()), Config.TeamCheck)
    for _, t in ipairs(targets) do
        local sp, on = cam:WorldToViewportPoint(t.aim)
        if on and sp.Z > 0 then
            local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
            local losOk = true
            if Config.WallCheck then
                if t.model then
                    losOk = hasLineOfSight(cam, t.aim, t.model)
                end
            end
            if d <= Config.AimbotFOV and losOk then
                local score = d
                if Config.AimPriority == "Distance" then
                    score = (cam.CFrame.Position - t.aim).Magnitude
                end
                if t.uid == lockedTarget then
                    locked = { pos = t.aim, uid = t.uid, score = score, model = t.model, player = t.player }
                end
                if not best or score < best_d then
                    best_d, best = score, { pos = t.aim, uid = t.uid, score = score, model = t.model, player = t.player }
                end
            end
        end
    end
    local pick = locked or best
    lockedTarget = pick and pick.uid or nil
    return pick
end

local function silent_pick(cam)
    if not cam then return nil end
    local center = cam.ViewportSize / 2 + Config.SilentFOVOffset
    local best, best_d = nil, Config.SilentFOV
    local targets = filter_team(get_targets(not isRanked()), Config.SilentTeamCheck)
    for _, t in ipairs(targets) do
        local sp, on = cam:WorldToViewportPoint(t.aim)
        if on and sp.Z > 0 then
            local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
            local losOk = true
            if Config.SilentWallCheck and t.model then
                losOk = hasLineOfSight(cam, t.aim, t.model)
            end
            if d <= Config.SilentFOV and losOk then
                if not best or d < best_d then
                    best, best_d = t.aim, d
                end
            end
        end
    end
    return best
end

silent_redirect = function(args, mode)
    local origin, dir = args[1], args[2]
    if typeof(origin) ~= "CFrame" or typeof(dir) ~= "Vector3" then return nil end
    local cam = getCam()
    if not cam then return nil end
    if (origin.Position - cam.CFrame.Position).Magnitude > 200 then return nil end
    local aim = silent_pick(cam)
    if not aim then return nil end
    local to = aim - origin.Position
    if to.Magnitude < 1e-3 then return nil end
    local unit = to.Unit
    local mag = dir.Magnitude
    if mag < 1e-3 then mag = 1 end
    if mode == "local" then
        args[2] = origin:VectorToObjectSpace(unit) * mag
    else
        args[1] = CFrame.lookAt(origin.Position, aim)
        args[2] = unit * mag
    end
    return aim
end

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

-- AUTO-SHOOT
local AutoShoot = { busy = false, lastMethod = nil, fails = {}, cooldown = 0 }
local function findFireButton()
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
local function clickFireButton(btn)
    if not btn then return false end
    if btn.Activate then
        local okA = pcall(function() btn:Activate() end)
        if okA then return true end
    end
    return pcall(function() btn.MouseButton1Click:Fire() end)
end
local function method_remote()
    if not ShotLineRef or not ShotLineRef.fire then return false end
    local cam = getCam()
    if not cam then return false end
    local cf = cam.CFrame
    local origin = cf * CFrame.new(0.6, -0.5, 1.5)
    local dir = cf.LookVector * 500
    return pcall(function() ShotLineRef.fire(origin, dir) end)
end
local function method_tool()
    local char = LP.Character
    if not char then return false end
    local tool = char:FindFirstChildOfClass("Tool")
    if not tool then return false end
    return pcall(function() tool:Activate() end)
end
local function method_firebutton() return clickFireButton(findFireButton()) end
local function method_virtualuser()
    return pcall(function()
        local c = workspace.CurrentCamera.ViewportSize / 2
        VU:ClickButton1(Vector2.new(c.X, c.Y))
    end)
end
local VIM = select(2, pcall(game.GetService, game, "VirtualInputManager"))
local function method_vim()
    if typeof(VIM) ~= "Instance" then return false end
    return pcall(function()
        local c = workspace.CurrentCamera.ViewportSize / 2
        VIM:SendMouseButtonEvent(c.X, c.Y, 0, true, game, 0)
        task.wait(0.03)
        VIM:SendMouseButtonEvent(c.X, c.Y, 0, false, game, 0)
    end)
end
local METHODS = {
    remote = method_remote, tool = method_tool,
    firebutton = method_firebutton, virtualuser = method_virtualuser, vim = method_vim
}
local ORDER_AUTO = { "remote", "tool", "firebutton", "virtualuser", "vim" }

local function try_method(name)
    local fn = METHODS[name]
    if not fn then return false end
    local okM, res = pcall(fn)
    if not okM then return false end
    if res then AutoShoot.fails[name] = 0; return true end
    AutoShoot.fails[name] = (AutoShoot.fails[name] or 0) + 1
    return false
end
local function try_autoshoot()
    if AutoShoot.busy then return end
    if tick() < AutoShoot.cooldown then return end
    AutoShoot.busy = true
    local used = nil
    local m = Config.AutoShootMethod
    if m == "auto" then
        for _, name in ipairs(ORDER_AUTO) do
            if (AutoShoot.fails[name] or 0) < 2 and try_method(name) then used = name; break end
        end
    else
        if try_method(m) then used = m
        else
            for _, name in ipairs(ORDER_AUTO) do
                if (AutoShoot.fails[name] or 0) < 2 and try_method(name) then used = name; break end
            end
        end
    end
    AutoShoot.lastMethod = used
    AutoShoot.cooldown = tick() + 0.1
    AutoShoot.busy = false
end

RunService:BindToRenderStep("SpectreAimbot", Enum.RenderPriority.Camera.Value + 2, function(dt)
    local cam = getCam()
    if not cam then return end

    -- FOV Follow Target update (for UI)
    if Config.AimbotFollowTarget or Config.SilentFollowTarget then
        local followT = getClosestTarget(cam)
        local center = cam.ViewportSize / 2
        if followT then
            local sp, on = cam:WorldToViewportPoint(followT.pos)
            if on then
                local off = Vector2.new(sp.X - center.X, sp.Y - center.Y)
                local pn = (followT.player and followT.player.DisplayName)
                    or (followT.model and followT.model.Name) or "target"
                if Config.AimbotFollowTarget then
                    Config.AimbotFOVOffset = off
                    _G.SpectreStatus.aimbot = "Following: " .. pn
                end
                if Config.SilentFollowTarget then
                    Config.SilentFOVOffset = off
                    _G.SpectreStatus.silent = "Following: " .. pn
                end
            else
                if Config.AimbotFollowTarget then _G.SpectreStatus.aimbot = "No target" end
                if Config.SilentFollowTarget then _G.SpectreStatus.silent = "No target" end
            end
        else
            if Config.AimbotFollowTarget then _G.SpectreStatus.aimbot = "No target" end
            if Config.SilentFollowTarget then _G.SpectreStatus.silent = "No target" end
        end
    end

    if not Config.Aimbot or (not isAiming and not Config.AlwaysAim) then return end
    local target = getClosestTarget(cam)
    if not target then return end
    local look = CFrame.lookAt(cam.CFrame.Position, target.pos)
    local alpha = math.clamp((Config.Smoothness / 100) * 30 * dt, 0, 1)
    cam.CFrame = cam.CFrame:Lerp(look, alpha)
    if Config.AutoShoot and not AutoShoot.busy and tick() - lastShot > 0.12 then
        local sp, on = cam:WorldToViewportPoint(target.pos)
        if on then
            local d = (Vector2.new(sp.X, sp.Y) - (cam.ViewportSize / 2 + Config.AimbotFOVOffset)).Magnitude
            if d < 20 then
                lastShot = tick()
                task.spawn(try_autoshoot)
            end
        end
    end
end)

-- ==========================================
-- TRIGGERBOT
-- ==========================================
local trigHeld, trigTarget, trigAcquireAt, trigLastTap = false, nil, nil, 0
local function trigger_press()
    if trigHeld then return end
    trigHeld = true
    if not isTouch then pcall(mouse1press) end
end
local function trigger_release()
    if not trigHeld then return end
    trigHeld = false
    if not isTouch then pcall(mouse1release) end
end

local function findTriggerTarget()
    local cam = getCam()
    if not cam then return nil end
    local center = cam.ViewportSize / 2
    local best, bestScore
    local targets = filter_team(get_targets(not isRanked()), Config.TeamCheck)
    for _, t in ipairs(targets) do
        if t.model then
            local part = getAimPoint(t.model, Config.TriggerPart)
            if part then
                local vp, on = cam:WorldToViewportPoint(part)
                if on and vp.Z > 0 then
                    local d = (Vector2.new(vp.X, vp.Y) - center).Magnitude
                    if d <= Config.TriggerFOV and hasLineOfSight(cam, part, t.model) then
                        if not bestScore or d < bestScore then
                            best, bestScore = t, d
                        end
                    end
                end
            end
        end
    end
    return best
end

RunService:BindToRenderStep("SpectreTrigger", Enum.RenderPriority.Input.Value + 2, function()
    if not Config.Triggerbot or UIS.MouseBehavior ~= Enum.MouseBehavior.LockCenter then
        trigger_release()
        trigTarget = nil
        return
    end
    local target = findTriggerTarget()
    local now = os.clock()
    if not target then
        trigTarget = nil
        if Config.TriggerMode == "Hold" then trigger_release() end
        return
    end
    if not trigTarget or trigTarget.uid ~= target.uid then
        trigTarget = target
        local lo = math.min(Config.TriggerDelayMin, Config.TriggerDelayMax) / 1000
        local hi = math.max(Config.TriggerDelayMin, Config.TriggerDelayMax) / 1000
        trigAcquireAt = now + lo + math.random() * (hi - lo)
    end
    if now < trigAcquireAt then return end
    if Config.TriggerMode == "Hold" then
        if isTouch then task.spawn(try_autoshoot) else trigger_press() end
    else
        if (now - trigLastTap) >= Config.TriggerTapCooldown / 1000 then
            trigLastTap = now
            if isTouch then task.spawn(try_autoshoot) else pcall(mouse1click) end
        end
    end
end)

-- ==========================================
-- VIEWMODEL NEON + OFFSET
-- ==========================================
local vmNeonSaved = {}
local function findViewmodel(weaponPrefix)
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
                        if weaponPrefix then
                            for _, m in ipairs(d:GetChildren()) do
                                if m:IsA("Model") and m:FindFirstChild(weaponPrefix .. "_Root") then
                                    return m
                                end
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

local function restoreVmNeon(model)
    local saved = vmNeonSaved[model]
    if not saved then return end
    for part, orig in pairs(saved) do
        if part and part.Parent then
            pcall(function() part.Material = orig.mat; part.Color = orig.col end)
        end
    end
    vmNeonSaved[model] = nil
end

task.defer(function()
    while task.wait(0.3) do
        if Config.VMNeon then
            local vm = findViewmodel()
            if vm then
                local saved = vmNeonSaved[vm]
                if not saved then saved = {}; vmNeonSaved[vm] = saved end
                for _, p in ipairs(vm:GetDescendants()) do
                    if p:IsA("BasePart") then
                        local orig = saved[p]
                        if not orig then
                            orig = { mat = p.Material, col = p.Color }
                            saved[p] = orig
                        end
                        pcall(function()
                            p.Material = Enum.Material.Neon
                            p.Color = Config.VMNeonColor
                        end)
                    end
                end
            end
        else
            for m in pairs(vmNeonSaved) do restoreVmNeon(m) end
        end
    end
end)

local currentWeapon = nil
local vmOffBase, vmOffApplied, vmOffRoot = nil, nil, nil
local function findVmRoot(vm, weaponPrefix)
    if not vm then return nil end
    if weaponPrefix then
        local named = vm:FindFirstChild(weaponPrefix .. "_Root")
        if named and named:IsA("BasePart") then return named end
    end
    for _, p in ipairs(vm:GetDescendants()) do
        if p:IsA("BasePart") and p.Name:find("Root", 1, true) then return p end
    end
    return vm.PrimaryPart
end

RunService:BindToRenderStep("SpectreVMOff", Enum.RenderPriority.Last.Value + 2, function()
    if not Config.VMOffset then
        if vmOffApplied and vmOffBase and vmOffRoot and vmOffRoot.Parent then
            pcall(function() vmOffRoot.CFrame = vmOffBase end)
        end
        vmOffBase, vmOffApplied, vmOffRoot = nil, nil, nil
        return
    end
    local vm = findViewmodel(currentWeapon)
    if not vm then
        vmOffBase, vmOffApplied, vmOffRoot = nil, nil, nil
        return
    end
    local root = findVmRoot(vm, currentWeapon)
    if not root then
        vmOffBase, vmOffApplied, vmOffRoot = nil, nil, nil
        return
    end
    if root ~= vmOffRoot then
        vmOffRoot = root
        vmOffBase = nil
        vmOffApplied = nil
    end
    local cf = root.CFrame
    if vmOffApplied and (cf.Position - vmOffApplied.Position).Magnitude < 0.001 then
        cf = vmOffBase
    else
        vmOffBase = cf
    end
    local newCf = cf * CFrame.new(Config.VMOffX, Config.VMOffY, Config.VMOffZ)
    root.CFrame = newCf
    vmOffApplied = newCf
end)

-- ==========================================
-- SKIN CHANGER
-- ==========================================
local KNOWN_WEAPONS = { "M590A1", "AK12", "C9VIPER", "MP7", "R4C", "F2", "KRV12", "P57", "P12", "SHIELD", "SMG12", "M4" }
local WeaponSkins = {}
pcall(function()
    local L = RS:FindFirstChild("Lobby")
    if L then
        local m = L:WaitForChild("WeaponSkins", 2)
        if m then WeaponSkins = require(m) end
    end
end)
if type(WeaponSkins) ~= "table" then WeaponSkins = {} end

local skinSaved = {}
local function weaponKeyOf(name)
    for _, w in ipairs(KNOWN_WEAPONS) do
        if #name >= #w and name:sub(-#w) == w then return w end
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
                        for _, w in ipairs(KNOWN_WEAPONS) do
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
                local w = weaponKeyOf(d.Name)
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
local DARK = { Mag = true, Grip = true, Trigger = true, Stock = true, Bolt = true }
local GEN = { Magazine = true, ChargingHandle = true }
local function skinApply(model, skin, prefix)
    local s = skinSaved[model]
    if s and s.skinId == skin.Id then return end
    if s then skinRestore(model) end
    s = { skinId = skin.Id, parts = {} }
    skinSaved[model] = s
    local pl = prefix and prefix:lower() or nil
    for _, p in ipairs(model:GetDescendants()) do
        if p:IsA("BasePart") then
            local low = p.Name:lower()
            if not (low:find("arm", 1, true) or low:find("hand", 1, true)) then
                if not pl or low:find(pl, 1, true) or GEN[p.Name] then
                    local e = { col = p.Color, sa = nil }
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
        local vm = findViewmodel(w)
        if vm then skinApply(vm, sk, w) end
        local folder = getBodyFolder()
        if folder then
            for _, b in ipairs(folder:GetChildren()) do
                if b:IsA("Model") then
                    local g = b:FindFirstChild(w)
                    if g and g:IsA("Model") then skinApply(g, sk) end
                end
            end
        end
    end
end)

-- ==========================================
-- LIGHTING / NO TEXTURES / NO WALK ANIM
-- ==========================================
local savedL = { done = false }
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
    savedL = { done = false }
end
RunService.Heartbeat:Connect(function()
    if Config.Fullbright or Config.NoShadows or Config.NoFog then
        storeL()
        if Config.Fullbright then
            Lighting.Brightness = 3
            Lighting.Ambient = Color3.fromRGB(190, 190, 190)
            Lighting.OutdoorAmbient = Color3.fromRGB(190, 190, 190)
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

RunService.RenderStepped:Connect(function()
    if not Config.NoWalkAnim then return end
    local folder = getBodyFolder()
    if not folder then return end
    for _, model in ipairs(folder:GetChildren()) do
        if model:IsA("Model") then
            for _, m in ipairs(model:GetDescendants()) do
                if m:IsA("Motor6D") then m.Transform = CFrame.new() end
            end
        end
    end
end)

local texSaved = {}
local texProcessed = setmetatable({}, { __mode = "k" })
local function stripTextures()
    for _, d in ipairs(workspace:GetDescendants()) do
        if not texProcessed[d] then
            texProcessed[d] = true
            if d:IsA("SurfaceAppearance") then
                texSaved[d] = { sa = d:Clone(), parent = d.Parent }
                pcall(function() d:Destroy() end)
            elseif d:IsA("Decal") then
                texSaved[d] = { transparency = d.Transparency }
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
                texSaved[d] = { material = d.Material }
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

print("[SpectreMain] loaded. mode=" .. MODE .. " Drawing=" .. tostring(hasDrawing))